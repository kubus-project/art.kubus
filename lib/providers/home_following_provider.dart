import 'dart:async';

import 'package:flutter/foundation.dart';

import '../community/community_timeline.dart';
import '../community/community_interactions.dart';
import '../config/config.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/block_list_service.dart';
import '../services/profile_package_mutation_tracker.dart';
import 'app_refresh_provider.dart';

enum HomeFollowingStatus { guest, loading, ready, empty, hidden, failure }

class HomeFollowingState<T> {
  const HomeFollowingState(
    this.status, {
    this.items = const <Never>[],
    this.nextCursor,
    this.statusCode,
  });

  final HomeFollowingStatus status;
  final List<T> items;
  final String? nextCursor;
  final int? statusCode;
}

class HomeFollowingProvider extends ChangeNotifier {
  HomeFollowingProvider({
    BackendApiService? api,
    bool? followingEnabled,
  })  : _api = api ?? BackendApiService(),
        _followingEnabled = followingEnabled ?? AppConfig.enableFollowing;

  final BackendApiService _api;
  final bool _followingEnabled;
  final BlockListService _blockList = BlockListService();
  final _posts = _FollowingCollection<CommunityPost>();
  final _events = _FollowingCollection<FollowedInstitutionEventDto>();

  String _account = '';
  int _accountGeneration = 0;
  HomeFollowingEventPeriod _eventPeriod = HomeFollowingEventPeriod.thisWeek;
  bool _eventPeriodChosen = false;
  bool _switching = false;
  bool _initialized = false;
  AppRefreshProvider? _appRefresh;
  int _globalVersion = 0;
  int _communityVersion = 0;
  bool _wasForeground = true;
  bool _refreshQueued = false;
  int _refreshCount = 0;
  int _followingRevision = 0;
  bool _sessionRejected = false;

  HomeFollowingState<CommunityPost> get posts {
    final state = _posts.state;
    final visible = state.items
        .where((post) => !CommunityTimeline.isBlocked(post))
        .toList(growable: false);
    return HomeFollowingState<CommunityPost>(
      state.status == HomeFollowingStatus.ready && visible.isEmpty
          ? HomeFollowingStatus.empty
          : state.status,
      items: visible,
      nextCursor: state.nextCursor,
      statusCode: state.statusCode,
    );
  }

  HomeFollowingState<FollowedInstitutionEventDto> get events => _events.state;
  int get refreshCount => _refreshCount;
  HomeFollowingEventPeriod get eventPeriod => _eventPeriod;

  /// True once this account chose a period itself. Its answer is then shown
  /// also when it is empty, so the choice can be changed again.
  bool get hasChosenEventPeriod => _eventPeriodChosen;
  bool get isFollowingEnabled => _followingEnabled;
  bool get isEventsEnabled => _eventsEnabled;
  bool get isSessionRejected => _sessionRejected;

  bool get _eventsEnabled =>
      _followingEnabled &&
      AppConfig.isFeatureEnabled('institutions') &&
      AppConfig.isFeatureEnabled('events');

  void bindToRefresh(AppRefreshProvider source) {
    if (identical(source, _appRefresh)) return;
    _appRefresh?.removeListener(_onAppRefresh);
    _appRefresh = source;
    _globalVersion = source.globalVersion;
    _communityVersion = source.communityVersion;
    _wasForeground = source.isAppForeground;
    source.addListener(_onAppRefresh);
  }

  void _onAppRefresh() {
    final source = _appRefresh!;
    final changed = _globalVersion != source.globalVersion ||
        _communityVersion != source.communityVersion ||
        !_wasForeground;
    _globalVersion = source.globalVersion;
    _communityVersion = source.communityVersion;
    _wasForeground = source.isAppForeground;
    if (!changed || !_wasForeground || _account.isEmpty || _refreshQueued) {
      return;
    }
    // Resuming can also request a community refresh in the same frame.
    _refreshQueued = true;
    scheduleMicrotask(() {
      _refreshQueued = false;
      if (_appRefresh?.isAppForeground == true && _account.isNotEmpty) {
        unawaited(refresh());
      }
    });
  }

  void initialize() {
    if (_initialized) return;
    _initialized = true;
    _blockList.addListener(_onBlocksChanged);
    AccountIdentity.addListener(_syncAccount);
    AccountIdentity.addSessionStartListener(_syncAccount);
    _followingRevision = ProfilePackageMutationTracker.followingRevision.value;
    ProfilePackageMutationTracker.followingRevision
        .addListener(_onFollowingRevisionChanged);
    _syncAccount();
  }

  void _onBlocksChanged() {
    notifyListeners();
    // A block can hide every post held so far while older ones remain.
    if (_posts.state.status == HomeFollowingStatus.ready &&
        _posts.state.nextCursor != null &&
        posts.items.isEmpty) {
      unawaited(_loadPosts());
    }
  }

  void _onFollowingRevisionChanged() {
    final revision = ProfilePackageMutationTracker.followingRevision.value;
    if (revision == _followingRevision) return;
    _followingRevision = revision;
    if (_account.isNotEmpty && _api.isSessionOfAccount(_account)) {
      unawaited(refresh());
    }
  }

  void _syncAccount() {
    final switching = _api.hasPendingAccountSwitch;
    final account = switching ? '' : _api.authAccountKey;
    if (account == _account && switching == _switching) return;
    _account = account;
    _switching = switching;
    _sessionRejected = false;
    _accountGeneration++;
    _eventPeriod = HomeFollowingEventPeriod.thisWeek;
    _eventPeriodChosen = false;
    unawaited(refresh());
  }

  /// Invalidate both cursors after a confirmed change to the set of follows.
  Future<void> refresh() async {
    _refreshCount++;
    _sessionRejected = false;
    if (!_followingEnabled) {
      _posts.reset(HomeFollowingStatus.hidden);
      _events.reset(HomeFollowingStatus.hidden);
      notifyListeners();
      return;
    }
    final initial = _account.isEmpty && !_switching
        ? HomeFollowingStatus.guest
        : HomeFollowingStatus.loading;
    _posts.reset(initial);
    _events.reset(_eventsEnabled || initial == HomeFollowingStatus.guest
        ? initial
        : HomeFollowingStatus.hidden);
    notifyListeners();
    if (_account.isEmpty) return;

    await Future.wait([
      _loadPosts(firstPage: true),
      if (_eventsEnabled) _loadEvents(firstPage: true),
    ]);
  }

  /// Continues the post cursor or retries its last failed request.
  Future<void> loadMorePosts() =>
      _followingEnabled ? _loadPosts() : Future<void>.value();

  /// Continues the event cursor or retries its last failed request.
  Future<void> loadMoreEvents() => _loadEvents();

  /// Refreshes the Community Following event panel.
  Future<void> refreshEvents() async {
    if (!_followingEnabled) {
      _events.reset(HomeFollowingStatus.hidden);
      notifyListeners();
      return;
    }
    if (_account.isEmpty) return;
    if (!_eventsEnabled) {
      _events.reset(HomeFollowingStatus.hidden);
      notifyListeners();
      return;
    }
    _events.reset(HomeFollowingStatus.loading);
    notifyListeners();
    await _loadEvents(firstPage: true);
  }

  /// The server owns calendar membership and each period's seek cursor.
  Future<void> selectEventPeriod(HomeFollowingEventPeriod period) async {
    if (!_eventsEnabled || !_api.isSessionOfAccount(_account)) return;
    // Taking the period that already stands is a choice as well.
    final wasChosen = _eventPeriodChosen;
    _eventPeriodChosen = true;
    if (_eventPeriod == period) {
      if (!wasChosen) notifyListeners();
      return;
    }
    _eventPeriod = period;
    _events.reset(HomeFollowingStatus.loading);
    notifyListeners();
    await _loadEvents(firstPage: true);
  }

  Future<void> _loadPosts({bool firstPage = false}) => _load(
        _posts,
        (cursor) async {
          return _api.getHomeFollowedPosts(limit: 20, cursor: cursor);
        },
        (post) => post.id,
        firstPage: firstPage,
        isShown: (post) => !CommunityTimeline.isBlocked(post),
      );

  Future<void> _loadEvents({bool firstPage = false}) {
    if (!_eventsEnabled) return Future<void>.value();
    final period = _eventPeriod;
    return _load(
      _events,
      (cursor) async {
        return _api.getHomeFollowedInstitutionEvents(
          cursor: cursor,
          period: period,
        );
      },
      (event) => event.id,
      firstPage: firstPage,
    );
  }

  Future<void> _load<T>(
    _FollowingCollection<T> collection,
    Future<HomeFollowingPageDto<T>> Function(String? cursor) fetch,
    String Function(T item) idOf, {
    required bool firstPage,
    bool Function(T item)? isShown,
  }) async {
    final account = _account;
    if (!_followingEnabled ||
        account.isEmpty ||
        !_api.isSessionOfAccount(account) ||
        collection.pending) {
      if (collection.pending) await collection.waitUntilSettled();
      return;
    }
    final previous = collection.state;
    if (!firstPage &&
        previous.nextCursor == null &&
        previous.status != HomeFollowingStatus.failure &&
        previous.status != HomeFollowingStatus.hidden) {
      return;
    }

    final cursor = firstPage ? null : previous.nextCursor;
    final generation = collection.generation;
    final accountGeneration = _accountGeneration;
    collection.pending = true;
    final settled = collection.settled = Completer<void>();
    collection.state = HomeFollowingState(
      HomeFollowingStatus.loading,
      items: previous.items,
      nextCursor: cursor,
    );
    if (!firstPage) notifyListeners();

    final itemsById = <String, T>{
      for (final item in previous.items) idOf(item): item,
    };
    var next = cursor;

    bool isCurrentAccount() =>
        accountGeneration == _accountGeneration &&
        account == _account &&
        _api.isSessionOfAccount(account);
    bool isCurrent() =>
        generation == collection.generation && isCurrentAccount();

    try {
      if (!isCurrent()) return;
      // The safety list is a prerequisite for the post request, not a filter
      // applied after its rows have already been fetched.
      if (identical(collection, _posts)) {
        await _blockList.readBlockedWallets();
        if (!isCurrent()) return;
      }
      // A page that shows nothing, all of it by blocked people, would leave the
      // reader before an empty list with no way to the older posts: read on.
      bool more;
      do {
        final page = await fetch(next);
        if (!isCurrent()) return;
        if (page.nextCursor != null &&
            !collection.seenCursors.add(page.nextCursor!)) {
          throw const FormatException('Following cursor repeated');
        }
        next = page.nextCursor;
        more = next != null && isShown != null;
        // A rescheduled event can recur beyond the cursor. Keep the first
        // occurrence so its displayed time still matches its position.
        for (final item in page.items) {
          itemsById.putIfAbsent(idOf(item), () {
            if (isShown?.call(item) ?? false) more = false;
            return item;
          });
        }
      } while (more);
      final items = List<T>.unmodifiable(itemsById.values);
      collection.state = HomeFollowingState(
        items.isEmpty ? HomeFollowingStatus.empty : HomeFollowingStatus.ready,
        items: items,
        nextCursor: next,
      );
    } on HomeFollowingFeatureHiddenException {
      if (isCurrent()) {
        collection.state =
            const HomeFollowingState<Never>(HomeFollowingStatus.hidden);
      }
    } catch (error) {
      final code =
          error is BackendApiRequestException ? error.statusCode : null;
      if (code == 401 || error is HomeFollowingSessionRejectedException) {
        if (!isCurrentAccount()) return;
        _sessionRejected = true;
        _accountGeneration++;
        _posts.reset(HomeFollowingStatus.failure, statusCode: code);
        _events.reset(
          _eventsEnabled
              ? HomeFollowingStatus.failure
              : HomeFollowingStatus.hidden,
          statusCode: _eventsEnabled ? code : null,
        );
        notifyListeners();
        return;
      }
      if (!isCurrent()) return;
      final denied = code == 403;
      collection.state = HomeFollowingState(
        HomeFollowingStatus.failure,
        items:
            denied ? const <Never>[] : List<T>.unmodifiable(itemsById.values),
        nextCursor: denied ? null : next,
        statusCode: code,
      );
    } finally {
      if (identical(collection.settled, settled)) {
        collection.pending = false;
        collection.settled = null;
        if (isCurrent()) notifyListeners();
      }
      if (!settled.isCompleted) settled.complete();
    }
  }

  @override
  void dispose() {
    _blockList.removeListener(_onBlocksChanged);
    _appRefresh?.removeListener(_onAppRefresh);
    _appRefresh = null;
    _accountGeneration++;
    AccountIdentity.removeListener(_syncAccount);
    AccountIdentity.removeSessionStartListener(_syncAccount);
    ProfilePackageMutationTracker.followingRevision
        .removeListener(_onFollowingRevisionChanged);
    _posts.reset(HomeFollowingStatus.guest);
    _events.reset(HomeFollowingStatus.guest);
    super.dispose();
  }
}

class _FollowingCollection<T> {
  HomeFollowingState<T> state =
      const HomeFollowingState<Never>(HomeFollowingStatus.guest);
  final Set<String> seenCursors = <String>{};
  int generation = 0;
  bool pending = false;
  Completer<void>? settled;

  Future<void> waitUntilSettled() async {
    while (pending) {
      final current = settled?.future;
      if (current == null) return;
      await current;
    }
  }

  void reset(HomeFollowingStatus status, {int? statusCode}) {
    final pendingRead = settled;
    settled = null;
    if (pendingRead != null && !pendingRead.isCompleted) {
      pendingRead.complete();
    }
    generation++;
    pending = false;
    seenCursors.clear();
    state = HomeFollowingState(status, statusCode: statusCode);
  }
}
