import 'dart:async';

import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart';
import '../models/community_group.dart';
import '../models/community_subject.dart';
import 'community_session.dart';
import '../services/backend_api_service.dart';
import '../services/account_identity.dart';
import '../utils/page_progress.dart';
import '../services/profile_package_mutation_tracker.dart';
import 'community_interactions_provider.dart';
import 'community_subject_provider.dart';

class CommunityPostDraft {
  final String category;
  final List<String> tags;
  final List<String> mentions;
  final CommunityGroupSummary? targetGroup;
  final CommunityArtworkReference? artwork;
  final String? subjectType;
  final String? subjectId;
  final List<CommunitySubjectRef> subjects;
  final CommunityLocation? location;
  final String? locationLabel;

  const CommunityPostDraft({
    this.category = 'post',
    this.tags = const [],
    this.mentions = const [],
    this.targetGroup,
    this.artwork,
    this.subjectType,
    this.subjectId,
    this.subjects = const <CommunitySubjectRef>[],
    this.location,
    this.locationLabel,
  });

  CommunityPostDraft copyWith({
    String? category,
    List<String>? tags,
    List<String>? mentions,
    CommunityGroupSummary? targetGroup,
    bool clearGroup = false,
    CommunityArtworkReference? artwork,
    bool clearArtwork = false,
    String? subjectType,
    String? subjectId,
    List<CommunitySubjectRef>? subjects,
    bool clearSubject = false,
    CommunityLocation? location,
    bool clearLocation = false,
    String? locationLabel,
    bool clearLocationLabel = false,
  }) {
    return CommunityPostDraft(
      category: category ?? this.category,
      tags:
          tags != null ? List<String>.from(tags) : List<String>.from(this.tags),
      mentions: mentions != null
          ? List<String>.from(mentions)
          : List<String>.from(this.mentions),
      targetGroup: clearGroup ? null : (targetGroup ?? this.targetGroup),
      artwork: clearArtwork ? null : (artwork ?? this.artwork),
      subjectType: clearSubject ? null : (subjectType ?? this.subjectType),
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      subjects: clearSubject
          ? const <CommunitySubjectRef>[]
          : (subjects != null
              ? List<CommunitySubjectRef>.from(subjects)
              : List<CommunitySubjectRef>.from(this.subjects)),
      location: clearLocation ? null : (location ?? this.location),
      locationLabel:
          clearLocationLabel ? null : (locationLabel ?? this.locationLabel),
    );
  }
}

@immutable
class CommunityCommentDraftForAuth {
  const CommunityCommentDraftForAuth({
    required this.text,
    this.replyToCommentId,
    this.replyToAuthorName,
  });

  final String text;
  final String? replyToCommentId;
  final String? replyToAuthorName;
}

class _Pages<T> {
  List<T> rows = [];
  String query = '', requested = '';
  String? error;
  int next = 1;
  bool loaded = false, more = true, pending = false;
  int consecutiveFullyDroppedPages = 0;
  Future<void>? request;
  int? page;
  bool dispatched = false;
  bool get loading => request != null;
}

class CommunityHubProvider extends CommunitySession {
  CommunityHubProvider({BackendApiService? apiService})
      : _apiService = apiService ?? BackendApiService() {
    AccountIdentity.addAnotherAccountListener(_forgetDraft);
  }

  @override
  void dispose() {
    _artFeedSession.start();
    _artFeedRequest = null;
    _artFeedRequestPage = null;
    AccountIdentity.removeAnotherAccountListener(_forgetDraft);
    super.dispose();
  }

  void _forgetDraft() {
    if (!isDisposed) resetDraft();
  }

  final BackendApiService _apiService;
  CommunitySubjectProvider? _subjectProvider;
  int get _accountEpoch => session;
  final _deletedPostIds = <String>{};

  VoidCallback listenForAccountReset(VoidCallback reset) {
    if (isDisposed) return () {};
    var epoch = session;
    void listener() {
      if (epoch == session) return;
      epoch = session;
      reset();
    }

    addListener(listener);
    return () => removeListener(listener);
  }

  CommunityInteractionsProvider? _interactions;
  var _directory = _Pages<CommunityGroupSummary>();
  final _threads = <String, _Pages<CommunityPost>>{};
  List<CommunityGroupSummary> get _groups => _directory.rows;
  List<CommunityGroupSummary> get groups => List.unmodifiable(_groups);
  bool get groupsLoading => _directory.loading;
  bool get groupsInitialized => _directory.loaded || groupsError != null;
  bool get hasMoreGroups => _directory.more;
  String? get groupsError => _directory.error;
  String get currentGroupSearchQuery => _directory.query;
  String get requestedGroupSearchQuery => _directory.requested;
  Future<void> retryGroups() => loadGroups(loadMore: _directory.next > 1);

  List<CommunityGroupSummary> get joinedGroups =>
      _groups.where((g) => g.isMember || g.isOwner).toList(growable: false);
  List<CommunityGroupSummary> get discoverableGroups => _groups
      .where((g) => g.isPublic && !g.isMember && !g.isOwner)
      .toList(growable: false);

  bool _groupsAsked = false;

  /// Community opens at its groups the next time it is opened.
  void requestGroupsTab() => _groupsAsked = true;
  bool takeGroupsRequest() {
    final asked = _groupsAsked;
    _groupsAsked = false;
    return asked;
  }

  void showDirectory() =>
      _demand(_directory, () => loadGroups(loadMore: false, refresh: true));

  void _demand<T>(_Pages<T> list, Future<void> Function() load) {
    loadWhenMissing(
        () => list.request == null && !list.loaded && list.error == null, load);
  }

  Future<void> loadGroups(
      {required bool loadMore, bool refresh = false, String? search}) {
    if (isDisposed) return Future<void>.value();
    final query = search?.trim() ?? _directory.requested;
    return _load(
        _directory,
        20,
        loadMore,
        refresh,
        query,
        (g) => g.id,
        (page, dispatch) => _apiService.listCommunityGroups(
            page: page,
            search: query.isEmpty ? null : query,
            onDispatch: dispatch));
  }

  List<CommunityPost> visibleGroupPosts(String id,
      {CommunityInteractionsProvider? interactions}) {
    _interactions = interactions ?? _interactions;
    showDirectory();
    _demand(_threads.putIfAbsent(id, _Pages.new),
        () => loadGroupPosts(id, loadMore: false, refresh: true));
    return groupPosts(id);
  }

  List<CommunityPost> groupPosts(String id) {
    final rows = _threads[id]?.rows ?? const <CommunityPost>[];
    return List.unmodifiable(_interactions?.withoutDeletedPosts(rows) ?? rows);
  }

  bool groupPostsLoading(String id) => _threads[id]?.loading ?? false;
  bool groupPostsHasMore(String id) => _threads[id]?.more ?? true;
  String? groupPostsError(String id) => _threads[id]?.error;

  Future<void> loadGroupPosts(String id,
      {required bool loadMore, bool refresh = false}) {
    if (isDisposed) return Future<void>.value();
    final list = _threads.putIfAbsent(id, _Pages.new);
    var rawPageCount = -1;
    return _load(
        list,
        30,
        loadMore,
        refresh,
        '',
        (p) => p.id,
        (page, dispatch) => _apiService.getGroupPosts(
              id,
              page: page,
              limit: 30,
              onDispatch: dispatch,
              onRawPageCount: (count) => rawPageCount = count,
            ),
        rawPageCount: () => rawPageCount < 0 ? null : rawPageCount,
        prepare: (posts) async {
          await _interactions?.refreshPostStates(posts, force: true);
        },
        prime: (rows) => _subjectProvider?.primeFromPosts(rows));
  }

  // Read into a separate list. Neither the old cursor nor any partial page
  // escapes if the viewer changes or a later page fails.
  Future<void> _load<T>(
      _Pages<T> list,
      int size,
      bool more,
      bool refresh,
      String query,
      String Function(T) id,
      Future<List<T>> Function(int, VoidCallback) fetch,
      {Future<void> Function(List<T>)? prepare,
      int? Function()? rawPageCount,
      void Function(List<T>)? prime}) {
    if (isDisposed) return Future<void>.value();
    final first = refresh || query != list.requested;
    final page = first ? 1 : list.next;
    if (list.request != null && list.page == page && list.requested == query) {
      if (more && !first && page == 1) list.pending = true;
      return list.request!;
    }
    if (!first && !list.more) return Future.value();
    var person = session;
    list.requested = query;
    list.page = page;
    list.pending = false;
    list.error = null;
    list.dispatched = false;
    if (first) {
      list.next = 1;
      list.more = true;
      list.consecutiveFullyDroppedPages = 0;
    }
    late final Future<void> work;
    // A closed page answers to nobody. The request may be sent (and the person
    // read again) only after the provider has been disposed.
    bool current() =>
        !isDisposed && person == session && identical(list.request, work);
    Future<void> run() async {
      var rows = page == 1 ? <T>[] : [...list.rows];
      bool deleted(T row) =>
          row is CommunityPost &&
          (_deletedPostIds.contains(row.id) ||
              _interactions?.isPostDeleted(row.id) == true);
      rows.removeWhere(deleted);
      final keys = rows.map(id).toSet();
      var cursor = page;
      bool next;
      try {
        final result = await fetch(cursor, () {
          list.dispatched = true;
          person = session;
        });
        if (!current()) return;
        final rawCount = rawPageCount?.call();
        final returnedCount = rawCount ?? result.length;
        final droppedCount = rawCount == null ? 0 : rawCount - result.length;
        final visible = result.where((row) => !deleted(row)).toList();
        if (page > 1) {
          rows = [...list.rows];
          rows.removeWhere(deleted);
          keys
            ..clear()
            ..addAll(rows.map(id));
        }
        final length = rows.length;
        for (final row in visible) {
          final key = id(row);
          if (key.isNotEmpty && keys.add(key)) rows.add(row);
        }
        final onlyDeleted = result.isNotEmpty &&
            visible.isEmpty &&
            result.every((row) => row is CommunityPost && deleted(row));
        final newItemCount = rows.length - length;
        final fullyDroppedPage = newItemCount == 0 &&
            returnedCount > 0 &&
            droppedCount == returnedCount &&
            returnedCount >= size;
        final consecutiveFullyDroppedPages =
            fullyDroppedPage ? list.consecutiveFullyDroppedPages + 1 : 0;
        final boundedDroppedProgress = fullyDroppedPage &&
            consecutiveFullyDroppedPages <= maxConsecutiveDroppedPages;
        next = returnedCount >= size &&
            (newItemCount > 0 || onlyDeleted || boundedDroppedProgress);
        if (next) cursor++;
        if (prepare != null) {
          await prepare(
              page == 1 ? rows : rows.skip(list.rows.length).toList());
        }
        if (!current()) return;
        rows.removeWhere(deleted);
        list.rows = rows;
        prime?.call(rows);
        list.loaded = true;
        list.more = next;
        list.next = cursor;
        list.consecutiveFullyDroppedPages = consecutiveFullyDroppedPages;
        list.query = query;
        list.error = null;
      } catch (e) {
        if (current()) list.error = e.toString();
      } finally {
        if (current()) {
          list.request = null;
          notifyListeners();
        }
      }
      if (list.pending &&
          list.more &&
          list.error == null &&
          list.request == null) {
        await _load(list, size, true, false, query, id, fetch,
            prepare: prepare, prime: prime);
      }
    }

    list.request = work = run();
    notifyListeners();
    return work;
  }

  void _replaceGroupSummary(CommunityGroupSummary summary) {
    final idx = _groups.indexWhere((g) => g.id == summary.id);
    if (idx != -1) {
      _groups[idx] = summary;
    } else {
      _groups.insert(0, summary);
    }
    notifyListeners();
  }

  Future<CommunityGroupSummary?> createGroup({
    required String name,
    String? description,
    bool isPublic = true,
    String? coverImage,
  }) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final epoch = _accountEpoch;
    final CommunityGroupSummary? summary;
    try {
      summary = await _apiService.createCommunityGroup(
        name: name,
        description: description,
        isPublic: isPublic,
        coverImage: coverImage,
      );
    } catch (_) {
      if (epoch != _accountEpoch) return null;
      rethrow;
    }
    if (epoch != _accountEpoch) return null;
    if (summary == null) return null;
    if (_directory.request != null ||
        requestedGroupSearchQuery.isNotEmpty ||
        currentGroupSearchQuery.isNotEmpty) {
      // Only the directory can tell whether a new group matches this search.
      // A GET started before creation cannot answer that question.
      _directory.request = null;
      unawaited(loadGroups(refresh: true, loadMore: false));
    } else {
      _replaceGroupSummary(summary);
    }
    return summary;
  }

  /// A successful join always leaves the caller a member, even when the
  /// response carries no group row to replace the cached one with.
  Future<void> joinGroup(String groupId) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final epoch = _accountEpoch;
    final summary = await _apiService.joinCommunityGroup(groupId);
    if (epoch != _accountEpoch) throw const CommunitySessionChanged();
    if (summary != null) {
      _replaceGroupSummary(summary.copyWith(isMember: true));
      return;
    }
    final idx = _groups.indexWhere((g) => g.id == groupId);
    if (idx != -1 && !_groups[idx].isMember) {
      _groups[idx] = _groups[idx].copyWith(
        isMember: true,
        memberCount: _groups[idx].memberCount + 1,
      );
      notifyListeners();
    }
  }

  Future<void> leaveGroup(String groupId) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final epoch = _accountEpoch;
    final summary = await _apiService.leaveCommunityGroup(groupId);
    if (epoch != _accountEpoch) throw const CommunitySessionChanged();
    if (summary != null) {
      _replaceGroupSummary(summary);
    } else {
      final idx = _groups.indexWhere((g) => g.id == groupId);
      if (idx != -1) {
        _groups[idx] = _groups[idx].copyWith(isMember: false);
        notifyListeners();
      }
    }
  }

  @override
  void clearAccount() {
    if (isDisposed) return;
    _deletedPostIds.clear();
    AccountIdentity.whenLeavingOnPurpose(_forgetDraft);
    final nextAccountKey = AccountIdentity.accountKey;
    if ((_pendingCommentDraftAccountKey ?? '').isEmpty &&
        nextAccountKey.isNotEmpty &&
        _pendingCommentDraftPostId != null) {
      // Keep only the guest draft's first account transition. A later
      // account-to-account change clears every private draft field.
      _pendingCommentDraftAccountKey = nextAccountKey;
      _pendingCommentDraftAt = DateTime.now();
    } else {
      _pendingCommentDraftPostId = null;
      _pendingCommentDraft = null;
      _pendingCommentDraftAt = null;
      _pendingCommentDraftAccountKey = null;
      _pendingCommentReplyToCommentId = null;
      _pendingCommentReplyToAuthorName = null;
    }
    final pendingDirectory = _directory.request != null &&
        !_directory.dispatched &&
        _directory.page == 1 &&
        _directory.rows.isEmpty &&
        _directory.requested.isEmpty;
    if (pendingDirectory) {
      _directory
        ..query = ''
        ..requested = ''
        ..error = null
        ..next = 1
        ..consecutiveFullyDroppedPages = 0
        ..loaded = false
        ..more = true
        ..pending = false;
    } else {
      _directory = _Pages();
    }
    _threads.clear();
    _artFeedSession.start();
    _artFeedRequest = null;
    _artFeedRequestPage = null;
    _artFeed = const <CommunityPost>[];
    _artFeedLoading = false;
    _artFeedError = null;
    _artFeedCenter = null;
    _artFeedRadiusKm = 3;
    _artFeedProgress = const PageProgress();
    _nextArtFeedPage = 1;
    _artFeedPageSize = 20;
    _requestedArtFeedCenter = null;
    _requestedArtFeedRadiusKm = 3;
    _requestedArtFeedPageSize = 20;
    _requestedArtFeedSort = 'hybrid';
    _hasRequestedArtFeedFilters = false;
  }

  Future<CommunityPost?> submitGroupPost(
    String groupId, {
    required String content,
    String? idempotencyKey,
    String? imageUrl,
    List<String>? mediaUrls,
    List<String>? mediaCids,
    String? artworkId,
    String? subjectType,
    String? subjectId,
    List<CommunitySubjectRef>? subjects,
    String? postType,
    String category = 'post',
    List<String>? tags,
    List<String>? mentions,
    CommunityLocation? location,
    String? locationLabel,
  }) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final epoch = session;
    final created = await _apiService.createGroupPost(
      groupId,
      content: content,
      idempotencyKey: idempotencyKey,
      imageUrl: imageUrl,
      mediaUrls: mediaUrls,
      mediaCids: mediaCids,
      artworkId: artworkId,
      subjectType: subjectType,
      subjectId: subjectId,
      subjects: subjects ??
          (subjectType != null && subjectId != null
              ? <CommunitySubjectRef>[
                  CommunitySubjectRef(type: subjectType, id: subjectId),
                ]
              : null),
      postType: postType,
      category: category,
      tags: tags,
      mentions: mentions,
      location: location,
      locationName: locationLabel ?? location?.name,
    );
    if (epoch != session) return null;
    final list = _threads.putIfAbsent(groupId, _Pages.new);
    final restart = !list.loaded && list.request != null;
    if (restart) {
      _restartFirstGroupRead(list);
    } else {
      list.rows = [created, ...list.rows.where((row) => row.id != created.id)];
      list.request = null;
    }
    ProfilePackageMutationTracker.postCreated(post: created);
    _subjectProvider?.primeFromPosts([created]);
    final preview = GroupPostPreview(
      id: created.id,
      content: created.content,
      createdAt: created.timestamp,
    );
    final idx = _groups.indexWhere((g) => g.id == groupId);
    if (idx != -1) {
      _groups[idx] = _groups[idx].copyWith(latestPost: preview);
    }
    notifyListeners();
    if (restart) {
      unawaited(loadGroupPosts(groupId, loadMore: false, refresh: true));
    }
    return created;
  }

  void removeGroupPost(String groupId, String postId) {
    if (isDisposed) return;
    _deletedPostIds.add(postId);
    _interactions?.markPostDeleted(postId);
    final list = _threads[groupId];
    if (list != null && !list.loaded && list.request != null) {
      _restartFirstGroupRead(list);
      unawaited(loadGroupPosts(groupId, loadMore: false, refresh: true));
    }
    final existing = list?.rows;
    if (existing == null || existing.isEmpty) return;
    final updated = existing.where((post) => post.id != postId).toList();
    if (updated.length == existing.length) return;
    _threads[groupId]!.rows = updated;
    CommunityPost? removed;
    for (final post in existing) {
      if (post.id == postId) {
        removed = post;
        break;
      }
    }
    if (removed != null) {
      ProfilePackageMutationTracker.postDeleted(
        authorWallet: removed.authorWallet ?? removed.authorId,
      );
    }
    notifyListeners();
  }

  void _restartFirstGroupRead(_Pages<CommunityPost> list) {
    list.rows = [];
    list.request = null;
    list.loaded = false;
    list.next = 1;
    list.more = true;
    list.consecutiveFullyDroppedPages = 0;
    list.error = null;
    list.pending = false;
  }

  // ---------- Art feed state ----------
  List<CommunityPost> _artFeed = const [];
  bool _artFeedLoading = false;
  String? _artFeedError;
  CommunityLocation? _artFeedCenter;
  double _artFeedRadiusKm = 3;
  PageProgress _artFeedProgress = const PageProgress();
  final PageSession _artFeedSession = PageSession();
  Future<void>? _artFeedRequest;
  int? _artFeedRequestPage;
  CommunityLocation? _requestedArtFeedCenter;
  double _requestedArtFeedRadiusKm = 3;
  int _requestedArtFeedPageSize = 20;
  String _requestedArtFeedSort = 'hybrid';
  bool _hasRequestedArtFeedFilters = false;
  int _nextArtFeedPage = 1;
  int _artFeedPageSize = 20;

  List<CommunityPost> get artFeedPosts => _artFeed;
  bool get artFeedLoading => _artFeedLoading;
  String? get artFeedError => _artFeedError;
  CommunityLocation? get artFeedCenter => _artFeedCenter;
  double get artFeedRadiusKm => _artFeedRadiusKm;
  bool get artFeedHasMore => _artFeedProgress.hasMore;
  int get artFeedPageSize => _artFeedPageSize;

  void removeArtFeedPost(String postId) {
    if (isDisposed) return;
    if (_artFeed.isEmpty) return;
    final updated = _artFeed.where((post) => post.id != postId).toList();
    if (updated.length == _artFeed.length) return;
    _artFeed = updated;
    notifyListeners();
  }

  /// Loads an art-feed page; [loadMore] is true only for pagination intent.
  Future<void> loadArtFeed({
    required double latitude,
    required double longitude,
    double radiusKm = 3,
    int limit = 20,
    String sort = 'hybrid',
    required bool loadMore,
    bool refresh = false,
  }) {
    if (isDisposed) return Future<void>.value();
    final pageSize = limit > 0 ? limit : _artFeedPageSize;
    final filtersChanged = !_hasRequestedArtFeedFilters ||
        _requestedArtFeedCenter?.lat != latitude ||
        _requestedArtFeedCenter?.lng != longitude ||
        _requestedArtFeedRadiusKm != radiusKm ||
        _requestedArtFeedPageSize != pageSize ||
        _requestedArtFeedSort != sort;
    final shouldReset = refresh || filtersChanged;
    final targetPage = shouldReset ? 1 : _nextArtFeedPage;
    final running = _artFeedRequest;
    if (running != null &&
        _artFeedRequestPage == targetPage &&
        !filtersChanged) {
      if (loadMore && !refresh && targetPage == 1) {
        _artFeedSession.markLoadMorePending();
      }
      return running;
    }
    if (!shouldReset && !_artFeedProgress.hasMore) {
      return Future<void>.value();
    }
    final session =
        shouldReset ? _artFeedSession.start() : _artFeedSession.current;
    if (shouldReset) {
      _artFeedProgress = const PageProgress();
      _nextArtFeedPage = 1;
    }
    _requestedArtFeedCenter = CommunityLocation(lat: latitude, lng: longitude);
    _requestedArtFeedRadiusKm = radiusKm;
    _requestedArtFeedPageSize = pageSize;
    _requestedArtFeedSort = sort;
    _hasRequestedArtFeedFilters = true;
    _artFeedLoading = true;
    _artFeedError = null;
    notifyListeners();

    late final Future<void> request;
    request = _fetchArtFeed(
      latitude: latitude,
      longitude: longitude,
      radiusKm: radiusKm,
      pageSize: pageSize,
      sort: sort,
      targetPage: targetPage,
      session: session,
    ).then((_) async {
      if (identical(_artFeedRequest, request)) {
        _artFeedRequest = null;
        _artFeedRequestPage = null;
      }
      if (!_artFeedSession.isCurrent(session) || targetPage != 1) return;
      final pending = _artFeedSession.takePendingLoadMore();
      if (pending && _artFeedError == null && _artFeedProgress.hasMore) {
        await loadArtFeed(
          latitude: latitude,
          longitude: longitude,
          radiusKm: radiusKm,
          limit: pageSize,
          sort: sort,
          loadMore: true,
        );
      }
    });
    _artFeedRequest = request;
    _artFeedRequestPage = targetPage;
    return request;
  }

  Future<void> _fetchArtFeed({
    required double latitude,
    required double longitude,
    required double radiusKm,
    required int pageSize,
    required String sort,
    required int targetPage,
    required int session,
  }) async {
    final epoch = _accountEpoch;
    try {
      var rawPageCount = -1;
      final incoming = await _apiService.getCommunityArtFeed(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
        limit: pageSize,
        page: targetPage,
        sort: sort,
        onRawPageCount: (count) => rawPageCount = count,
      );
      if (epoch != _accountEpoch || !_artFeedSession.isCurrent(session)) return;

      final merged =
          targetPage == 1 ? <CommunityPost>[] : <CommunityPost>[..._artFeed];
      final existingIds = merged.map((post) => post.id).toSet();
      var newPostCount = 0;
      for (final post in incoming) {
        if (post.id.isEmpty || !existingIds.add(post.id)) continue;
        merged.add(post);
        newPostCount++;
      }
      _artFeed = merged;
      _subjectProvider?.primeFromPosts(_artFeed);

      _artFeedCenter = CommunityLocation(lat: latitude, lng: longitude);
      _artFeedRadiusKm = radiusKm;

      _artFeedProgress = _artFeedProgress.afterPage(
        succeeded: true,
        returnedCount: rawPageCount < 0 ? incoming.length : rawPageCount,
        newItemCount: newPostCount,
        droppedCount: rawPageCount < 0 ? 0 : rawPageCount - incoming.length,
        pageSize: pageSize,
        shortPageEndsList: false,
      );
      _nextArtFeedPage = _artFeedProgress.hasMore ? targetPage + 1 : targetPage;
      _artFeedPageSize = pageSize;
    } catch (e) {
      if (epoch != _accountEpoch || !_artFeedSession.isCurrent(session)) return;
      _artFeedError = e.toString();
      if (kDebugMode) {
        debugPrint('CommunityHubProvider.loadArtFeed failed: $e');
      }
    } finally {
      if (epoch == _accountEpoch && _artFeedSession.isCurrent(session)) {
        _artFeedLoading = false;
        notifyListeners();
      }
    }
  }

  // ---------- Composer draft state ----------
  CommunityPostDraft _draft = const CommunityPostDraft();
  int _draftRevision = 0;
  String _draftBody = '';

  /// The words typed in a composer, kept while its page is away. Not notified:
  /// the composer is the only reader.
  String get draftBody => _draftBody;

  set draftBody(String value) {
    if (_draftBody == value) return;
    _draftBody = value;
    _draftRevision++;
  }

  CommunityPostDraft get draft => _draft;
  int get draftRevision => _draftRevision;

  int _composerOpenNonce = 0;
  int get composerOpenNonce => _composerOpenNonce;

  /// The last composer request a feed page has answered. A new page starts
  /// from it, so it opens only for a request still waiting.
  int answeredComposerNonce = 0;

  void resetDraft() {
    if (isDisposed) return;
    _draft = const CommunityPostDraft();
    _draftBody = '';
    _draftRevision++;
    notifyListeners();
  }

  /// Clears only the draft that was submitted at [revision].
  bool resetDraftIfRevision(int revision) {
    if (isDisposed || revision != _draftRevision) return false;
    resetDraft();
    return true;
  }

  void _replaceDraft(CommunityPostDraft next) {
    _draft = next;
    _draftRevision++;
  }

  void bindSubjectProvider(CommunitySubjectProvider? provider) {
    if (isDisposed) return;
    if (_subjectProvider == provider) return;
    _subjectProvider = provider;
  }

  void setDraftCategory(String category) {
    if (isDisposed) return;
    if (category.trim().isEmpty) return;
    if (_draft.category == category) return;
    _replaceDraft(_draft.copyWith(category: category));
    notifyListeners();
  }

  void setDraftGroup(CommunityGroupSummary? group) {
    if (isDisposed) return;
    _replaceDraft(
        _draft.copyWith(targetGroup: group, clearGroup: group == null));
    notifyListeners();
  }

  void setDraftArtwork(CommunityArtworkReference? artwork) {
    if (isDisposed) return;
    _replaceDraft(
        _draft.copyWith(artwork: artwork, clearArtwork: artwork == null));
    notifyListeners();
  }

  void setDraftSubject({String? type, String? id}) {
    if (isDisposed) return;
    final nextType = type?.trim();
    final nextId = id?.trim();
    if ((nextType == null || nextType.isEmpty) ||
        (nextId == null || nextId.isEmpty)) {
      _replaceDraft(_draft.copyWith(clearSubject: true));
      notifyListeners();
      return;
    }
    final ref = CommunitySubjectRef(type: nextType, id: nextId);
    final subjects = <CommunitySubjectRef>[..._draft.subjects];
    final existingIndex =
        subjects.indexWhere((subject) => subject.key == ref.key);
    if (existingIndex == -1) {
      subjects.add(ref);
    } else {
      subjects[existingIndex] = ref;
    }
    _replaceDraft(_draft.copyWith(
      subjectType: _draft.subjectType ?? nextType,
      subjectId: _draft.subjectId ?? nextId,
      subjects: subjects,
      clearSubject: false,
    ));
    notifyListeners();
  }

  void removeDraftSubject(CommunitySubjectRef ref) {
    if (isDisposed) return;
    final subjects =
        _draft.subjects.where((subject) => subject.key != ref.key).toList();
    _replaceDraft(_draft.copyWith(
      subjectType: subjects.isEmpty ? null : subjects.first.normalizedType,
      subjectId: subjects.isEmpty ? null : subjects.first.id,
      subjects: subjects,
      clearSubject: subjects.isEmpty,
    ));
    notifyListeners();
  }

  void setDraftLocation(CommunityLocation? location, {String? label}) {
    if (isDisposed) return;
    _replaceDraft(_draft.copyWith(
      location: location,
      clearLocation: location == null,
      locationLabel: label,
      clearLocationLabel: label == null,
    ));
    notifyListeners();
  }

  void addTag(String tag) {
    if (isDisposed) return;
    final normalized = tag.trim();
    if (normalized.isEmpty) return;
    if (_draft.tags.contains(normalized)) return;
    final updated = [..._draft.tags, normalized];
    _replaceDraft(_draft.copyWith(tags: updated));
    notifyListeners();
  }

  void removeTag(String tag) {
    if (isDisposed) return;
    final updated = _draft.tags.where((t) => t != tag).toList();
    _replaceDraft(_draft.copyWith(tags: updated));
    notifyListeners();
  }

  void addMention(String handle) {
    if (isDisposed) return;
    final normalized = handle.trim();
    if (normalized.isEmpty) return;
    if (_draft.mentions.contains(normalized)) return;
    final updated = [..._draft.mentions, normalized];
    _replaceDraft(_draft.copyWith(mentions: updated));
    notifyListeners();
  }

  void removeMention(String handle) {
    if (isDisposed) return;
    final updated = _draft.mentions.where((m) => m != handle).toList();
    _replaceDraft(_draft.copyWith(mentions: updated));
    notifyListeners();
  }

  CommunityComposeIntent? _pendingComposeIntent;
  DateTime? _pendingComposeIntentAt;

  /// Remember which creation surface a guest asked for before they went
  /// through sign-in, so Community can reopen it once they are signed in.
  void rememberComposeIntentForAuth(CommunityComposeIntent intent) {
    if (isDisposed) return;
    _pendingComposeIntent = intent;
    _pendingComposeIntentAt = DateTime.now();
  }

  /// Returns and clears a remembered creation surface. Intents older than
  /// [maxAge] are dropped so an abandoned sign-in never opens a composer
  /// much later.
  CommunityComposeIntent? takeComposeIntent({
    Duration maxAge = const Duration(minutes: 30),
  }) {
    if (isDisposed) return null;
    final intent = _pendingComposeIntent;
    final at = _pendingComposeIntentAt;
    _pendingComposeIntent = null;
    _pendingComposeIntentAt = null;
    if (intent == null || at == null) return null;
    if (DateTime.now().difference(at) >= maxAge) return null;
    return intent;
  }

  bool get hasPendingComposeIntent => _pendingComposeIntent != null;

  String? _pendingCommentDraftPostId;
  String? _pendingCommentDraft;
  DateTime? _pendingCommentDraftAt;
  String? _pendingCommentDraftAccountKey;
  String? _pendingCommentReplyToCommentId;
  String? _pendingCommentReplyToAuthorName;

  /// Keeps a comment the guest typed on [postId] while they go through
  /// sign-in. A sign-in route can replace the feed the comment was typed in,
  /// so the text is held here until the post's composer picks it up.
  void rememberCommentDraftForAuth(
    String postId,
    String text, {
    String? replyToCommentId,
    String? replyToAuthorName,
  }) {
    if (isDisposed) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _pendingCommentDraftPostId = postId;
    _pendingCommentDraft =
        trimmed.length > 2000 ? trimmed.substring(0, 2000) : trimmed;
    _pendingCommentDraftAt = DateTime.now();
    _pendingCommentDraftAccountKey = AccountIdentity.accountKey;
    _pendingCommentReplyToCommentId = replyToCommentId?.trim();
    _pendingCommentReplyToAuthorName = replyToAuthorName?.trim();
  }

  /// Returns and clears the comment kept for [postId]. A draft for another
  /// post stays put; an abandoned one expires after [maxAge].
  String? takeCommentDraftForAuth(
    String postId, {
    Duration? maxAge,
  }) {
    return takeCommentDraftContextForAuth(postId, maxAge: maxAge)?.text;
  }

  CommunityCommentDraftForAuth? takeCommentDraftContextForAuth(
    String postId, {
    Duration? maxAge,
  }) {
    if (isDisposed) return null;
    if (_pendingCommentDraftPostId != postId) return null;
    final draft = _pendingCommentDraft;
    final at = _pendingCommentDraftAt;
    final owner = _pendingCommentDraftAccountKey;
    final replyId = _pendingCommentReplyToCommentId;
    final replyName = _pendingCommentReplyToAuthorName;
    if ((owner ?? '') != AccountIdentity.accountKey) return null;
    _pendingCommentDraftPostId = null;
    _pendingCommentDraft = null;
    _pendingCommentDraftAt = null;
    _pendingCommentDraftAccountKey = null;
    _pendingCommentReplyToCommentId = null;
    _pendingCommentReplyToAuthorName = null;
    if (draft == null || at == null) return null;
    final lifetime = maxAge ??
        (owner == null || owner.isEmpty
            ? const Duration(hours: 24)
            : const Duration(days: 30));
    if (DateTime.now().difference(at) >= lifetime) return null;
    return CommunityCommentDraftForAuth(
      text: draft,
      replyToCommentId: replyId,
      replyToAuthorName: replyName,
    );
  }

  /// Request that a community composer opens (mobile sheet or desktop inline),
  /// optionally pre-seeded with a linked subject.
  void requestComposerOpen({
    String? presetCategory,
    CommunityGroupSummary? presetGroup,
    CommunityArtworkReference? presetArtwork,
    String? subjectType,
    String? subjectId,
  }) {
    if (isDisposed) return;
    final nextCategory = presetCategory?.trim();
    if (nextCategory != null && nextCategory.isNotEmpty) {
      _replaceDraft(_draft.copyWith(category: nextCategory));
    }
    if (presetGroup != null) {
      _replaceDraft(
          _draft.copyWith(targetGroup: presetGroup, clearGroup: false));
    }
    if (presetArtwork != null) {
      _replaceDraft(
          _draft.copyWith(artwork: presetArtwork, clearArtwork: false));
    }
    final nextSubjectType = subjectType?.trim();
    final nextSubjectId = subjectId?.trim();
    if (nextSubjectType != null &&
        nextSubjectType.isNotEmpty &&
        nextSubjectId != null &&
        nextSubjectId.isNotEmpty) {
      _replaceDraft(_draft.copyWith(
        subjectType: nextSubjectType,
        subjectId: nextSubjectId,
        subjects: <CommunitySubjectRef>[
          CommunitySubjectRef(type: nextSubjectType, id: nextSubjectId),
        ],
        clearSubject: false,
      ));
    }

    _composerOpenNonce++;
    notifyListeners();
  }
}

/// Creation surfaces in Community that a guest can request before signing in.
enum CommunityComposeIntent {
  post,
  groupPost,
  artDrop,
  review,
  createGroup,
  startChat
}
