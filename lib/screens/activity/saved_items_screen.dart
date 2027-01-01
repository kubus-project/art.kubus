import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/page_address.dart';
import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../community/community_timeline.dart';
import '../../features/map/detail/work_category_label.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/art_marker.dart';
import '../../models/collection_record.dart';
import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../models/saved_item.dart';
import '../../models/user.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/block_list_service.dart';
import '../../services/map_data_controller.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/public_fallback_service.dart';
import '../../services/settings_service.dart';
import '../../services/user_service.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/collections_provider.dart';
import '../../providers/events_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/institution_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_kind_square.dart';
import '../../widgets/common/artwork_cover_fallback.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/artwork_wall.dart';
import '../../widgets/common/kubus_empty_state.dart';
import '../../widgets/common/kubus_personal_page.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/programme_cover_fallback.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/search/kubus_search_result_list.dart';
import '../../widgets/search/kubus_search_result_row.dart';
import '../../utils/media_url_resolver.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import '../../widgets/institution/institution_logo_mark.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../community/post_detail_screen.dart';
import '../desktop/desktop_shell_scope.dart';

/// The day a thing was saved: a date, never a clock time.
String _formatDay(AppLocalizations l10n, DateTime time) =>
    KubusDateFormat.dMMMy(l10n.localeName).format(time.toLocal());

enum _Lookup { loading, gone, hidden, failed, done }

class _QueuedSavedPostLookup {
  _QueuedSavedPostLookup({
    required this.id,
    required this.account,
    required this.generation,
  });

  final String id;
  final String account;
  final int generation;
  final Completer<void> completer = Completer<void>();
  bool started = false;
}

class _SavedPostPresentation {
  const _SavedPostPresentation({
    required this.content,
    required this.linkedTitle,
    required this.authorName,
    required this.sharedByName,
    required this.imageUrl,
    required this.hasVideo,
  });

  final String content;
  final String? linkedTitle;
  final String authorName;
  final String sharedByName;
  final String? imageUrl;
  final bool hasVideo;

  String titleOr(String fallback) => content.isNotEmpty
      ? content
      : linkedTitle ?? (authorName.isNotEmpty ? authorName : fallback);

  String subtitle(
    AppLocalizations l10n,
    DateTime timestamp,
    String title,
  ) {
    final attribution = <String>[
      if (authorName.isNotEmpty && authorName != title)
        l10n.savedItemsPostByAuthor(authorName),
      if (sharedByName.isNotEmpty && sharedByName != title)
        l10n.savedItemsPostSharedBy(sharedByName),
    ];
    if (sharedByName.isNotEmpty && attribution.isNotEmpty) {
      return attribution.join(' · ');
    }
    if (content.isNotEmpty) {
      final name = sharedByName.isNotEmpty ? sharedByName : authorName;
      return '${l10n.commonPost} · '
          '${name.isNotEmpty && name != title ? name : _formatDay(l10n, timestamp)}';
    }
    return attribution.isEmpty
        ? '${l10n.commonPost} · ${_formatDay(l10n, timestamp)}'
        : attribution.join(' · ');
  }
}

class SavedItemsScreen extends StatefulWidget implements DesktopStripTitle {
  const SavedItemsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  String desktopStripTitle(BuildContext context) =>
      AppLocalizations.of(context)!.islandSaved;

  @override
  State<SavedItemsScreen> createState() => _SavedItemsScreenState();
}

class _SavedItemsScreenState extends State<SavedItemsScreen>
    with KubusPageAddress<SavedItemsScreen> {
  @override
  String get pageAddress => '/saved';

  final Set<SavedItemType> _expandedTypes = Set<SavedItemType>.from(
    SavedItemType.values,
  );
  final Map<SavedItemType, int> _visibleLimitByType = {
    for (final type in SavedItemType.values) type: 50,
  };
  bool _prefetching = false;
  int? _prefetchGeneration;
  String? _prefetchAccount;
  Future<void>? _prefetchFuture;
  bool _prefetchPrimaryForce = false;
  bool _forceAfterCurrentPrefetch = false;
  bool _forcedPrefetchStarted = false;
  String? _refreshAccount;
  int? _refreshGeneration;
  Future<void>? _refreshFuture;
  final Map<String, _Lookup> _lookups = <String, _Lookup>{};
  final Map<String, CommunityPost> _posts = <String, CommunityPost>{};
  final Queue<_QueuedSavedPostLookup> _postLookupQueue =
      Queue<_QueuedSavedPostLookup>();
  final Map<String, _QueuedSavedPostLookup> _postLookupRequests =
      <String, _QueuedSavedPostLookup>{};
  final Set<_QueuedSavedPostLookup> _activePostLookups =
      <_QueuedSavedPostLookup>{};

  /// Posts by people this account has blocked: never shown, and back in their
  /// place when the block is taken back.
  final Map<String, CommunityPost> _blockedPosts = <String, CommunityPost>{};
  final Map<String, User> _artists = <String, User>{};
  final Map<String, ArtMarker> _markers = <String, ArtMarker>{};

  /// The account the answers in [_lookups] belong to.
  String _account = AccountIdentity.accountKey;
  bool _starting = false;
  bool _startFailed = false;
  int _accountGeneration = 0;
  bool _showAnimalsReady = false;
  bool _kiwiBlinked = false;

  /// The first kind of the chosen tab; null is everything.
  SavedItemType? _desktopTab;

  @override
  void initState() {
    super.initState();
    SettingsService.showAnimals.addListener(_onShowAnimalsChanged);
    BlockListService().addListener(_onBlockedPeopleChanged);
    unawaited(_loadShowAnimals());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_prefetchMissingEntities());
    });
  }

  Future<void> _loadShowAnimals() async {
    await SettingsService.loadShowAnimals();
    if (mounted) setState(() => _showAnimalsReady = true);
  }

  void _onShowAnimalsChanged() {
    if (mounted) setState(() {});
  }

  void _onBlockedPeopleChanged() {
    var changed = false;
    for (final MapEntry(key: id, value: post)
        in {..._posts, ..._blockedPosts}.entries.toList(growable: false)) {
      final blocked = CommunityTimeline.isBlocked(post);
      if (blocked == _blockedPosts.containsKey(id)) continue;
      changed = true;
      (blocked ? _posts : _blockedPosts).remove(id);
      (blocked ? _blockedPosts : _posts)[id] = post;
      _lookups['${SavedItemType.communityPost.name}:$id'] =
          blocked ? _Lookup.hidden : _Lookup.done;
    }
    if (changed && mounted) setState(() {});
  }

  @override
  void dispose() {
    SettingsService.showAnimals.removeListener(_onShowAnimalsChanged);
    BlockListService().removeListener(_onBlockedPeopleChanged);
    _dropQueuedPostLookups();
    super.dispose();
  }

  /// A change of account leaves the list unread; nothing else reads it again.
  Future<void> _start() async {
    if (_starting || !mounted) return;
    final account = AccountIdentity.accountKey;
    final generation = _accountGeneration;
    final saved = context.read<SavedItemsProvider>();
    if (saved.isInitialized) return;
    _starting = true;
    try {
      await saved.initialize();
    } catch (_) {
      if (mounted &&
          generation == _accountGeneration &&
          account == AccountIdentity.accountKey) {
        setState(() => _startFailed = true);
      }
    } finally {
      if (generation == _accountGeneration) _starting = false;
      // A read overtaken by an account change notifies nobody: build again so
      // that the new account's list is asked for.
      if (mounted &&
          generation == _accountGeneration &&
          account == AccountIdentity.accountKey) {
        setState(() {});
      }
    }
  }

  void _retry() {
    final saved = context.read<SavedItemsProvider>();
    setState(() {
      _startFailed = false;
      _lookups.removeWhere((_, state) => _unread(state));
    });
    if (saved.syncFailed) unawaited(saved.refreshFromBackend());
    unawaited(_prefetchMissingEntities());
  }

  Future<void> _refresh() {
    final account = AccountIdentity.accountKey;
    final generation = _accountGeneration;
    final inFlight = _refreshFuture;
    if (inFlight != null &&
        account == _refreshAccount &&
        generation == _refreshGeneration) {
      return inFlight;
    }
    _refreshAccount = account;
    _refreshGeneration = generation;
    final refresh = _refreshFor(account, generation);
    _refreshFuture = refresh;
    return refresh.whenComplete(() {
      if (identical(_refreshFuture, refresh)) {
        _refreshFuture = null;
        _refreshAccount = null;
        _refreshGeneration = null;
      }
    });
  }

  Future<void> _refreshFor(String account, int generation) async {
    final savedProvider = context.read<SavedItemsProvider>();
    await savedProvider.reloadFromDisk();
    if (!mounted ||
        account != AccountIdentity.accountKey ||
        generation != _accountGeneration) {
      return;
    }
    // A pull asks again for what did not arrive.
    _lookups.removeWhere(
      (_, state) => state != _Lookup.loading && state != _Lookup.hidden,
    );
    await _prefetchMissingEntities(refreshHeld: true);
  }

  /// The record itself, once it is here.
  Object? _record(SavedItemType type, String id) => switch (type) {
        SavedItemType.artwork =>
          context.read<ArtworkProvider>().getArtworkById(id),
        SavedItemType.event => context.read<EventsProvider>().eventById(id),
        SavedItemType.collection =>
          context.read<CollectionsProvider>().getCollectionById(id),
        SavedItemType.exhibition =>
          context.read<ExhibitionsProvider>().exhibitionById(id),
        SavedItemType.institution =>
          context.read<InstitutionProvider>().getInstitutionById(id),
        SavedItemType.communityPost => _posts[id],
        SavedItemType.artist => _artists[id],
        SavedItemType.marker => _markers[id],
        _ => null,
      };

  Future<Object?> _fetch(
    SavedItemType type,
    String id, {
    bool refresh = false,
  }) =>
      switch (type) {
        SavedItemType.artwork =>
          context.read<ArtworkProvider>().fetchArtworkIfNeeded(id),
        SavedItemType.event => context.read<EventsProvider>().fetchEvent(id),
        SavedItemType.collection =>
          context.read<CollectionsProvider>().fetchCollection(id),
        SavedItemType.exhibition =>
          context.read<ExhibitionsProvider>().fetchExhibition(id),
        SavedItemType.institution =>
          context.read<InstitutionProvider>().fetchInstitution(id),
        SavedItemType.communityPost =>
          BackendApiService().getCommunityPostById(id),
        SavedItemType.artist => UserService.getUserById(
            id,
            forceRefresh: refresh,
            includeAchievements: false,
            includeFollowState: false,
            rethrowErrors: true,
          ),
        SavedItemType.marker =>
          MapDataController().getArtMarkerForDirectTarget(id),
        _ => Future<Object?>.value(null),
      };

  /// Every post read, including the ones rows ask for as they appear, shares
  /// the same three request slots.
  Future<void> _lookUp(
    SavedItemType type,
    String id, {
    bool force = false,
  }) {
    if (type == SavedItemType.communityPost) {
      return _queuePostLookup(id, force: force);
    }
    return _readLookup(type, id, force: force);
  }

  Future<void> _queuePostLookup(String id, {bool force = false}) {
    final key = '${SavedItemType.communityPost.name}:$id';
    final account = AccountIdentity.accountKey;
    final generation = _accountGeneration;
    final existing = _postLookupRequests[key];
    if (existing != null && existing.generation == generation) {
      return existing.completer.future;
    }
    if (existing != null) {
      _postLookupQueue.remove(existing);
      if (!existing.completer.isCompleted && !existing.started) {
        existing.completer.complete();
      }
      _postLookupRequests.remove(key);
    }
    if (_lookups[key] == _Lookup.loading ||
        (!force &&
            (_lookups.containsKey(key) ||
                _record(SavedItemType.communityPost, id) != null))) {
      return Future<void>.value();
    }
    final request = _QueuedSavedPostLookup(
      id: id,
      account: account,
      generation: generation,
    );
    _postLookupRequests[key] = request;
    // Keep an already blocked answer hidden until its fresh block check lands.
    if (_lookups[key] != _Lookup.hidden) _lookups[key] = _Lookup.loading;
    _postLookupQueue.addLast(request);
    _pumpPostLookupQueue();
    return request.completer.future;
  }

  void _pumpPostLookupQueue() {
    while (mounted &&
        _activePostLookups.length < 3 &&
        _postLookupQueue.isNotEmpty) {
      final request = _postLookupQueue.removeFirst();
      if (request.account != AccountIdentity.accountKey ||
          request.generation != _accountGeneration) {
        final key = '${SavedItemType.communityPost.name}:${request.id}';
        if (identical(_postLookupRequests[key], request)) {
          _postLookupRequests.remove(key);
        }
        if (!request.completer.isCompleted) request.completer.complete();
        continue;
      }
      request.started = true;
      _activePostLookups.add(request);
      unawaited(_runQueuedPostLookup(request));
    }
  }

  Future<void> _runQueuedPostLookup(_QueuedSavedPostLookup request) async {
    final key = '${SavedItemType.communityPost.name}:${request.id}';
    try {
      await _readLookup(
        SavedItemType.communityPost,
        request.id,
        force: true,
        loadingAlreadySet: true,
        accountOverride: request.account,
        generationOverride: request.generation,
      );
    } finally {
      _activePostLookups.remove(request);
      if (identical(_postLookupRequests[key], request)) {
        _postLookupRequests.remove(key);
      }
      if (!request.completer.isCompleted) request.completer.complete();
      _pumpPostLookupQueue();
    }
  }

  void _dropQueuedPostLookups() {
    while (_postLookupQueue.isNotEmpty) {
      final request = _postLookupQueue.removeFirst();
      final key = '${SavedItemType.communityPost.name}:${request.id}';
      if (identical(_postLookupRequests[key], request)) {
        _postLookupRequests.remove(key);
      }
      if (!request.completer.isCompleted) request.completer.complete();
    }
    _postLookupRequests.clear();
  }

  Future<void> _readLookup(
    SavedItemType type,
    String id, {
    bool force = false,
    bool loadingAlreadySet = false,
    String? accountOverride,
    int? generationOverride,
  }) async {
    final key = '${type.name}:$id';
    final account = accountOverride ?? AccountIdentity.accountKey;
    final generation = generationOverride ?? _accountGeneration;
    final preserveHiddenPost = type == SavedItemType.communityPost &&
        loadingAlreadySet &&
        _lookups[key] == _Lookup.hidden;
    if (!loadingAlreadySet) {
      if (_lookups[key] == _Lookup.loading ||
          (!force &&
              (_lookups.containsKey(key) || _record(type, id) != null))) {
        return;
      }
      if (type == SavedItemType.institution &&
          !InstitutionNavigation.looksLikeInstitutionRecordId(id)) {
        return;
      }
      _lookups[key] = _Lookup.loading;
    }
    var outcome = _Lookup.done;
    try {
      // 404/410 are gone, as is a collection's 403 (private). Null is also
      // gone only for services whose contract uses it for an absent record;
      // elsewhere it means no answer and is counted as a failure.
      // While the app reads its public copy, a single place on the map is not
      // asked for at all.
      final service = PublicFallbackService();
      final wasOut = service.isIpfsFallbackMode;
      final fetched = await _fetch(type, id, refresh: force);
      if (!mounted ||
          account != AccountIdentity.accountKey ||
          generation != _accountGeneration) {
        return;
      }
      if (fetched == null) {
        outcome = switch (type) {
          SavedItemType.institution || SavedItemType.artist => _Lookup.gone,
          SavedItemType.marker when !wasOut && !service.isIpfsFallbackMode =>
            _Lookup.gone,
          _ => _Lookup.failed,
        };
      } else if (type == SavedItemType.communityPost &&
          fetched is CommunityPost) {
        await BlockListService().readBlockedWallets();
        if (!mounted ||
            account != AccountIdentity.accountKey ||
            generation != _accountGeneration) {
          return;
        }
        if (CommunityTimeline.isBlocked(fetched)) {
          outcome = _Lookup.hidden;
          _posts.remove(id);
          _blockedPosts[id] = fetched;
        } else {
          _blockedPosts.remove(id);
          _posts[id] = fetched;
        }
      } else if (type == SavedItemType.artist && fetched is User) {
        _artists[id] = fetched;
      } else if (type == SavedItemType.marker && fetched is ArtMarker) {
        _markers[id] = fetched;
      }
    } catch (error) {
      final gone = isEntityNotFoundError(error) ||
          (type == SavedItemType.collection && isEntityForbiddenError(error));
      outcome = gone ? _Lookup.gone : _Lookup.failed;
    }
    // Exceptions can arrive after this screen started showing a different
    // account's answer. Check before any body is removed or marked gone.
    if (!mounted ||
        account != AccountIdentity.accountKey ||
        generation != _accountGeneration) {
      return;
    }
    if (preserveHiddenPost && outcome == _Lookup.failed) {
      outcome = _Lookup.hidden;
    }
    if (outcome == _Lookup.gone) {
      switch (type) {
        case SavedItemType.communityPost:
          _posts.remove(id);
          _blockedPosts.remove(id);
          break;
        case SavedItemType.artist:
          _artists.remove(id);
          break;
        case SavedItemType.marker:
          _markers.remove(id);
          break;
        default:
          break;
      }
    }
    // An answer asked for by another account says nothing to this one.
    if (mounted &&
        account == AccountIdentity.accountKey &&
        generation == _accountGeneration) {
      setState(() => _lookups[key] = outcome);
    }
  }

  Future<void> _prefetchMissingEntities({bool refreshHeld = false}) {
    final account = AccountIdentity.accountKey;
    final generation = _accountGeneration;
    if (_prefetching &&
        _prefetchGeneration == generation &&
        _prefetchAccount == account) {
      if (refreshHeld && !_prefetchPrimaryForce && !_forcedPrefetchStarted) {
        _forceAfterCurrentPrefetch = true;
      }
      return _prefetchFuture ?? Future<void>.value();
    }
    _prefetching = true;
    _prefetchGeneration = generation;
    _prefetchAccount = account;
    _prefetchPrimaryForce = refreshHeld;
    _forceAfterCurrentPrefetch = false;
    _forcedPrefetchStarted = false;
    final future = _runSavedPrefetch(account, generation, refreshHeld);
    _prefetchFuture = future;
    return future;
  }

  Future<void> _runSavedPrefetch(
    String account,
    int generation,
    bool refreshHeld,
  ) async {
    Future<void> readSavedItems({required bool forceHeld}) async {
      if (!mounted ||
          account != AccountIdentity.accountKey ||
          generation != _accountGeneration) {
        return;
      }
      final saved = context.read<SavedItemsProvider>();
      await Future.wait<void>([
        for (final record in <SavedItemRecord>[
          ...saved.savedArtworkItems,
          ...saved.savedEventItems,
          ...saved.savedCollectionItems,
          ...saved.savedExhibitionItems,
          ...saved.savedInstitutionItems,
          ...saved.savedPostItems,
          ...saved.savedArtistItems,
          ...saved.savedMarkerItems,
        ])
          _lookUp(
            record.type,
            record.id,
            force: forceHeld &&
                (record.type == SavedItemType.communityPost ||
                    record.type == SavedItemType.artist ||
                    record.type == SavedItemType.marker),
          ),
      ]);
    }

    try {
      await readSavedItems(forceHeld: refreshHeld);
      if (mounted &&
          account == AccountIdentity.accountKey &&
          generation == _accountGeneration &&
          _forceAfterCurrentPrefetch) {
        _forcedPrefetchStarted = true;
        _forceAfterCurrentPrefetch = false;
        await readSavedItems(forceHeld: true);
      }
    } finally {
      if (_prefetchGeneration == generation && _prefetchAccount == account) {
        _prefetching = false;
        _prefetchGeneration = null;
        _prefetchAccount = null;
        _prefetchFuture = null;
        _prefetchPrimaryForce = false;
        _forceAfterCurrentPrefetch = false;
        _forcedPrefetchStarted = false;
      }
    }
  }

  static bool _unread(_Lookup? state) =>
      state == _Lookup.failed || state == _Lookup.done;

  /// Whether some record could not be read, so the list says so once.
  bool _readFailed(SavedItemsProvider saved) => [
        ...saved.savedArtworkItems,
        ...saved.savedEventItems,
        ...saved.savedCollectionItems,
        ...saved.savedExhibitionItems,
        ...saved.savedInstitutionItems,
        ...saved.savedArtistItems,
        ...saved.savedMarkerItems,
        ...saved.savedPostItems,
      ].any((record) =>
          _unread(_lookups['${record.type.name}:${record.id}']) &&
          _record(record.type, record.id) == null);

  /// What a row says while its record is not here. A record that could not be
  /// read says nothing: only one that is gone is called so.
  String? _missingLine(AppLocalizations l10n, SavedItemRecord record) {
    final state = _lookups['${record.type.name}:${record.id}'];
    // A record saved after the page opened has not been asked for yet.
    if (state == null) {
      scheduleMicrotask(() {
        if (mounted) unawaited(_lookUp(record.type, record.id));
      });
    }
    return switch (state) {
      _Lookup.gone => l10n.savedItemsGone,
      _Lookup.hidden => null,
      _Lookup.failed || _Lookup.done => null,
      _ => l10n.commonLoading,
    };
  }

  /// The name kept when it was saved, or else its kind.
  String _keptTitle(AppLocalizations l10n, SavedItemRecord record) {
    final kept = (record.title ?? '').trim();
    return kept.isNotEmpty ? kept : _kindName(l10n, record.type);
  }

  /// Until a post is read and its author passes the block check, saved words
  /// and pictures stay hidden because the bookmark does not identify authors.
  String _unreadPostTitle(AppLocalizations l10n) {
    return l10n.commonPost;
  }

  String _savedEntityTitle(AppLocalizations l10n, SavedItemRecord record) {
    final state = _lookups['${record.type.name}:${record.id}'];
    if (state == null && _record(record.type, record.id) == null) {
      scheduleMicrotask(() {
        if (mounted) unawaited(_lookUp(record.type, record.id));
      });
    }
    final kept = (record.title ?? '').trim();
    if (kept.isNotEmpty) return kept;
    return switch (state) {
      _Lookup.gone => l10n.savedItemsGone,
      _Lookup.failed || _Lookup.done => l10n.commonDidNotLoad,
      _ => l10n.commonLoading,
    };
  }

  void _toggleSection(SavedItemType type) {
    setState(() {
      if (_expandedTypes.contains(type)) {
        _expandedTypes.remove(type);
      } else {
        _expandedTypes.add(type);
      }
    });
  }

  bool _isExpanded(SavedItemType type) => _expandedTypes.contains(type);

  int _visibleLimit(SavedItemType type) => _visibleLimitByType[type] ?? 50;

  Future<void> _loadMore(
    SavedItemsProvider savedProvider,
    SavedItemType type, {
    required int totalVisible,
    required int totalKnown,
  }) async {
    if (savedProvider.isRefreshInFlight) return;
    if (totalVisible < totalKnown && !savedProvider.hasMore(type)) {
      _increaseVisibleLimit(type);
      return;
    }
    final started = await savedProvider.loadMore(type);
    if (!mounted || !started) return;
    _increaseVisibleLimit(type);
  }

  void _increaseVisibleLimit(SavedItemType type) {
    if (!mounted) return;
    setState(() {
      _visibleLimitByType[type] = _visibleLimit(type) + 50;
    });
  }

  /// A heading is only the kind.
  String _heading(AppLocalizations l10n, SavedItemType type) {
    return switch (type) {
      SavedItemType.artwork => l10n.homeRailArtworksTitle,
      SavedItemType.event => l10n.homeRailEventsTitle,
      SavedItemType.collection => l10n.communitySearchTypeCollections,
      SavedItemType.exhibition => l10n.homeRailExhibitionsTitle,
      SavedItemType.communityPost => l10n.communitySearchTypePosts,
      SavedItemType.artist => l10n.homeRailArtistsTitle,
      SavedItemType.institution => l10n.homeRailInstitutionsTitle,
      SavedItemType.group => l10n.communityGroupsTab,
      SavedItemType.marker => l10n.savedMarkersHeading,
    };
  }

  String _localizedTypeLabel(AppLocalizations l10n, SavedItemType type) {
    return switch (type) {
      SavedItemType.artwork => l10n.savedItemsArtworkLabel,
      SavedItemType.event => l10n.savedItemsEventLabel,
      SavedItemType.collection => l10n.savedItemsCollectionLabel,
      SavedItemType.exhibition => l10n.savedItemsExhibitionLabel,
      SavedItemType.communityPost => l10n.savedItemsPostLabel,
      SavedItemType.artist => l10n.savedItemsArtistLabel,
      SavedItemType.institution => l10n.savedItemsInstitutionLabel,
      SavedItemType.group => l10n.savedItemsGroupLabel,
      SavedItemType.marker => l10n.savedItemsMarkerLabel,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final savedProvider = context.watch<SavedItemsProvider>();
    final artworkProvider = context.watch<ArtworkProvider>();
    final eventsProvider = context.watch<EventsProvider>();
    final collectionsProvider = context.watch<CollectionsProvider>();
    final exhibitionsProvider = context.watch<ExhibitionsProvider>();
    final institutionProvider = context.watch<InstitutionProvider>();

    if (_account != AccountIdentity.accountKey) {
      _account = AccountIdentity.accountKey;
      _accountGeneration++;
      _dropQueuedPostLookups();
      _starting = false;
      _startFailed = false;
      _lookups.clear();
      _posts.clear();
      _blockedPosts.clear();
      _artists.clear();
      _markers.clear();
    }
    final totalCount = savedProvider.totalSavedCount;
    // Only an empty list is read here: with records it is left as it is, so
    // what was saved a moment ago is not replaced by an older copy.
    if (!savedProvider.isInitialized &&
        totalCount == 0 &&
        !_starting &&
        !_startFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
    }
    // "Nothing saved" is said only after a read that answered (R61.1).
    final reading = totalCount == 0 &&
        ((!savedProvider.isInitialized && !_startFailed) ||
            savedProvider.isInitializationInFlight ||
            savedProvider.isRefreshInFlight);
    final failed = !reading &&
        (savedProvider.syncFailed ||
            _startFailed ||
            (totalCount > 0 && _readFailed(savedProvider)));
    final lastSaved = savedProvider.mostRecentSave;
    final desktopContent = _buildDesktopContent(
      context: context,
      l10n: l10n,
      savedProvider: savedProvider,
      artworkProvider: artworkProvider,
      eventsProvider: eventsProvider,
      collectionsProvider: collectionsProvider,
      exhibitionsProvider: exhibitionsProvider,
      institutionProvider: institutionProvider,
      totalCount: totalCount,
      reading: reading,
      failed: failed,
    );

    _SavedItemsSection section(
            SavedItemType type, String title, int count, Widget child) =>
        _SavedItemsSection(
          title: title,
          expanded: _isExpanded(type),
          onToggle: () => _toggleSection(type),
          count: count,
          child: child,
        );
    Widget snapshot(SavedItemType type, List<SavedItemRecord> records) =>
        _buildSnapshotSection(
          context: context,
          l10n: l10n,
          savedProvider: savedProvider,
          type: type,
          records: records,
        );

    return KubusPersonalPage(
      title: l10n.islandSaved,
      place: KubusPlace.saved,
      embedded: widget.embedded,
      onRefresh: _refresh,
      desktopContent: desktopContent,
      children: [
        // One sentence and one action instead of nine empty sections.
        if (reading)
          const KubusSearchLoading()
        else if (totalCount == 0 && !failed)
          _savedEmptyState(context, l10n, desktop: false)
        else if (totalCount > 0)
          _SavedLibraryHeader(
            count: totalCount,
            title: l10n.savedItemsLibraryNotion,
            countLabel: l10n.savedItemsSummaryCount(totalCount),
            subtitle: lastSaved != null
                ? l10n.savedItemsSummarySubtitleLastSaved(
                    _formatDay(l10n, lastSaved),
                  )
                : null,
            clearLabel: l10n.savedItemsClearAllDialogAction,
            clearTooltip: l10n.savedItemsClearAllTooltip,
            onClear: _showClearAllDialog,
          ),
        if (failed) ...[
          if (totalCount > 0) const SizedBox(height: KubusSpace.s13),
          HomeMessage(l10n.commonDidNotLoad, retry: _retry),
        ],
        if (savedProvider.savedArtworksCount > 0)
          section(
              SavedItemType.artwork,
              _heading(l10n, SavedItemType.artwork),
              savedProvider.savedArtworksCount,
              _buildArtworkSection(
                context: context,
                l10n: l10n,
                savedProvider: savedProvider,
                artworkProvider: artworkProvider,
              )),
        if (savedProvider.savedEventsCount > 0)
          section(
              SavedItemType.event,
              _heading(l10n, SavedItemType.event),
              savedProvider.savedEventsCount,
              _buildEventSection(
                context: context,
                l10n: l10n,
                savedProvider: savedProvider,
                eventsProvider: eventsProvider,
              )),
        if (savedProvider.savedCollectionsCount > 0)
          section(
              SavedItemType.collection,
              _heading(l10n, SavedItemType.collection),
              savedProvider.savedCollectionsCount,
              _buildCollectionSection(
                context: context,
                l10n: l10n,
                savedProvider: savedProvider,
                collectionsProvider: collectionsProvider,
              )),
        if (savedProvider.savedExhibitionsCount > 0)
          section(
              SavedItemType.exhibition,
              _heading(l10n, SavedItemType.exhibition),
              savedProvider.savedExhibitionsCount,
              _buildExhibitionSection(
                context: context,
                l10n: l10n,
                savedProvider: savedProvider,
                exhibitionsProvider: exhibitionsProvider,
              )),
        if (savedProvider.savedPostsCount > 0)
          section(
              SavedItemType.communityPost,
              _heading(l10n, SavedItemType.communityPost),
              savedProvider.savedPostsCount,
              _buildPostSection(
                context: context,
                l10n: l10n,
                savedProvider: savedProvider,
              )),
        if (savedProvider.savedArtistsCount > 0)
          section(
              SavedItemType.artist,
              _heading(l10n, SavedItemType.artist),
              savedProvider.savedArtistsCount,
              snapshot(SavedItemType.artist, savedProvider.savedArtistItems)),
        if (savedProvider.savedInstitutionsCount > 0)
          section(
              SavedItemType.institution,
              _heading(l10n, SavedItemType.institution),
              savedProvider.savedInstitutionsCount,
              _buildInstitutionSection(
                context: context,
                l10n: l10n,
                savedProvider: savedProvider,
                institutionProvider: institutionProvider,
              )),
        if (savedProvider.savedGroupsCount > 0)
          section(
              SavedItemType.group,
              _heading(l10n, SavedItemType.group),
              savedProvider.savedGroupsCount,
              snapshot(SavedItemType.group, savedProvider.savedGroupItems)),
        if (savedProvider.savedMarkersCount > 0)
          section(
              SavedItemType.marker,
              _heading(l10n, SavedItemType.marker),
              savedProvider.savedMarkersCount,
              snapshot(SavedItemType.marker, savedProvider.savedMarkerItems)),
      ],
    );
  }

  Widget _buildArtworkSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required ArtworkProvider artworkProvider,
  }) {
    final records = savedProvider.savedArtworkItems;
    if (records.isEmpty) {
      return _buildEmptySection(
        context: context,
        l10n: l10n,
        itemTypeLabel: l10n.savedItemsArtworkLabel,
      );
    }

    final visibleRecords =
        records.take(_visibleLimit(SavedItemType.artwork)).toList();
    return _buildTileGrid(
      context: context,
      children: [
        for (final record in visibleRecords)
          _ArtworkSavedTile(
            l10n: l10n,
            record: record,
            artwork: artworkProvider.getArtworkById(record.id),
            keptTitle: _keptTitle(l10n, record),
            missing: artworkProvider.getArtworkById(record.id) == null
                ? _missingLine(l10n, record)
                : null,
            onTap: () => openArtwork(context, record.id, source: 'saved_items'),
            onRemove: () => _removeSavedItem(record: record),
          ),
      ],
      footer: _buildLoadMoreButton(
        l10n: l10n,
        savedProvider: savedProvider,
        type: SavedItemType.artwork,
        totalVisible: visibleRecords.length,
        totalKnown: records.length,
      ),
    );
  }

  Widget _savedEmptyState(
    BuildContext context,
    AppLocalizations l10n, {
    required bool desktop,
  }) {
    final showKiwi = _showAnimalsReady && SettingsService.showAnimals.value;
    final message = showKiwi
        ? '${l10n.savedItemsSummarySubtitleEmpty} ${l10n.savedKiwiLine}'
        : l10n.savedItemsSummarySubtitleEmpty;
    return KubusEmptyState(
      message: message,
      // With no room for the drawing the sentence does not speak of the cat.
      messageWithoutCube: l10n.savedItemsSummarySubtitleEmpty,
      actionLabel: l10n.homeIntroExploreMapAction,
      onAction: () => openMapDiscovery(context),
      decoration: showKiwi
          ? _SavedKiwi(
              width: desktop ? 224 : 112,
              height: desktop ? 288 : 144,
              reducedMotion: MediaQuery.of(context).disableAnimations,
              blinks: !_kiwiBlinked,
              onBlinked: () => _kiwiBlinked = true,
            )
          : null,
    );
  }

  Widget _buildDesktopContent({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required ArtworkProvider artworkProvider,
    required EventsProvider eventsProvider,
    required CollectionsProvider collectionsProvider,
    required ExhibitionsProvider exhibitionsProvider,
    required InstitutionProvider institutionProvider,
    required int totalCount,
    required bool reading,
    required bool failed,
  }) {
    if (reading) return const KubusSearchLoading();
    if (totalCount == 0 && !failed) {
      return _savedEmptyState(context, l10n, desktop: true);
    }
    if (totalCount == 0 && failed) {
      return HomeMessage(l10n.commonDidNotLoad, retry: _retry);
    }

    int countOf(SavedItemType type) =>
        savedProvider.getSavedItems(type: type).length;
    // Nothing in the app saves an artist or a group today: those two tabs
    // appear only for an older list that still holds one.
    final tabs = <(String, List<SavedItemType>)>[
      (l10n.mapFilterAll, SavedItemType.values),
      (l10n.homeRailArtworksTitle, const [SavedItemType.artwork]),
      (
        l10n.savedItemsFilterPlaces,
        const [SavedItemType.institution, SavedItemType.marker]
      ),
      (l10n.homeRailEventsTitle, const [SavedItemType.event]),
      (l10n.homeRailExhibitionsTitle, const [SavedItemType.exhibition]),
      for (final type in const [
        SavedItemType.collection,
        SavedItemType.communityPost,
      ])
        (_heading(l10n, type), [type]),
      for (final type in const [SavedItemType.artist, SavedItemType.group])
        if (countOf(type) > 0) (_heading(l10n, type), [type]),
    ];
    final found = _desktopTab == null
        ? 0
        : tabs.indexWhere((tab) => tab.$2.first == _desktopTab, 1);
    final chosen = found < 0 ? 0 : found;
    final all = savedProvider.getSavedItems();
    final types = tabs[chosen].$2;
    final items = chosen == 0
        ? all
        : all.where((record) => types.contains(record.type)).toList();
    final names = [for (final tab in tabs) tab.$1];
    final counts = [
      totalCount,
      for (final tab in tabs.skip(1))
        tab.$2.fold<int>(0, (sum, type) => sum + countOf(type)),
    ];
    final choices = HomeChoices(
      [for (var i = 0; i < names.length; i++) '${names[i]} ${counts[i]}'],
      chosen,
      (index) => setState(
          () => _desktopTab = index == 0 ? null : tabs[index].$2.first),
      gap: KubusSpace.s13,
      choiceKeyPrefix: 'saved-filter',
    );
    final clear = Tooltip(
      message: l10n.savedItemsClearAllTooltip,
      child: HomeLink(
        l10n.savedItemsClearAllDialogAction,
        _showClearAllDialog,
        destructive: true,
      ),
    );
    final more = [
      for (final type in types)
        if (savedProvider.hasMore(type)) type,
    ];

    return LayoutBuilder(builder: (context, constraints) {
      final large = MediaQuery.textScalerOf(context).scale(15) > 19;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (constraints.maxWidth >= 700 && !large)
            Row(children: [
              Expanded(child: choices),
              const SizedBox(width: KubusSpace.s21),
              clear,
            ])
          else ...[
            choices,
            Align(alignment: AlignmentDirectional.centerEnd, child: clear),
          ],
          if (failed) ...[
            const SizedBox(height: KubusSpace.s21),
            HomeMessage(l10n.commonDidNotLoad, retry: _retry),
          ],
          const SizedBox(height: KubusSpace.s34),
          // A failed read says nothing about what is empty.
          if (items.isEmpty && failed)
            const SizedBox.shrink()
          else if (items.isEmpty)
            Text(
              l10n.savedItemsEmptySectionTitle(names[chosen]),
              style: KubusFamilyType.of(context).rowTitle,
            )
          else
            ArtworkWall(
              maxColumns: 3,
              step: KubusSpace.s34,
              rowGap: KubusSpace.s34,
              tileRatio: 4 / 5,
              items: [
                for (final record in items)
                  _desktopWallItem(
                    context,
                    l10n,
                    record,
                    artworkProvider,
                    eventsProvider,
                    collectionsProvider,
                    exhibitionsProvider,
                    institutionProvider,
                  ),
              ],
            ),
          // One wall, one way to the rest of it. A read that brought nothing is
          // answered by its own Retry.
          if (!(failed && items.isEmpty) && more.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s21),
            if (more.any(savedProvider.loadMoreFailed))
              HomeMessage(
                l10n.commonDidNotLoad,
                retry: savedProvider.isRefreshInFlight
                    ? null
                    : () {
                        for (final type in more) {
                          if (savedProvider.loadMoreFailed(type)) {
                            unawaited(savedProvider.loadMore(type));
                          }
                        }
                      },
              )
            else
              _LoadMore(
                label: l10n.savedItemsLoadMoreButton,
                onPressed: savedProvider.isRefreshInFlight
                    ? null
                    : () {
                        for (final type in more) {
                          unawaited(savedProvider.loadMore(type));
                        }
                      },
              ),
          ],
        ],
      );
    });
  }

  ArtworkWallItem _desktopWallItem(
    BuildContext context,
    AppLocalizations l10n,
    SavedItemRecord record,
    ArtworkProvider artworkProvider,
    EventsProvider eventsProvider,
    CollectionsProvider collectionsProvider,
    ExhibitionsProvider exhibitionsProvider,
    InstitutionProvider institutionProvider,
  ) {
    var title = switch (record.type) {
      SavedItemType.communityPost => _unreadPostTitle(l10n),
      SavedItemType.artist ||
      SavedItemType.marker =>
        _savedEntityTitle(l10n, record),
      _ => _keptTitle(l10n, record),
    };
    String? removeName;
    // One fact from what is already loaded, or why the record cannot be read.
    // Without either, the kind's own name.
    var fact = '';
    String? imageUrl =
        record.type == SavedItemType.communityPost ? null : record.imageUrl;
    ProgrammeCoverKind? programme;
    var artworkImage = false;
    var postFilmWithoutStill = false;
    String? words;
    Widget? drawing;
    var postWithoutAnswer = false;
    switch (record.type) {
      case SavedItemType.artwork:
        final artwork = artworkProvider.getArtworkById(record.id);
        if (artwork == null) fact = _missingLine(l10n, record) ?? fact;
        if ((artwork?.title ?? '').trim().isNotEmpty) {
          title = artwork!.title.trim();
        }
        if (artwork != null) {
          fact = localizedArtworkWorkCategory(l10n: l10n, artwork: artwork) ??
              fact;
        }
        imageUrl = artwork == null
            ? record.imageUrl
            : ArtworkMediaResolver.resolveCover(artwork: artwork);
        artworkImage = true;
        break;
      case SavedItemType.event:
        final event = eventsProvider.eventById(record.id);
        if (event == null) fact = _missingLine(l10n, record) ?? fact;
        if ((event?.title ?? '').trim().isNotEmpty) title = event!.title.trim();
        imageUrl =
            MediaUrlResolver.resolveDisplayUrl(event?.coverUrl) ?? imageUrl;
        programme = ProgrammeCoverKind.event;
        if (event?.startWall case final starts?) {
          fact = KubusDateFormat.eeeeDMMMM(l10n.localeName).format(starts);
        }
        break;
      case SavedItemType.collection:
        final collection = collectionsProvider.getCollectionById(record.id);
        if (collection == null) fact = _missingLine(l10n, record) ?? fact;
        if ((collection?.name ?? '').trim().isNotEmpty) {
          title = collection!.name.trim();
        }
        imageUrl =
            MediaUrlResolver.resolveDisplayUrl(collection?.thumbnailUrl) ??
                imageUrl;
        if (collection != null && collection.artworkCount > 0) {
          fact = l10n.userProfileArtworksCountLabel(collection.artworkCount);
        }
        break;
      case SavedItemType.exhibition:
        final exhibition = exhibitionsProvider.exhibitionById(record.id);
        if (exhibition == null) fact = _missingLine(l10n, record) ?? fact;
        if ((exhibition?.title ?? '').trim().isNotEmpty) {
          title = exhibition!.title.trim();
        }
        imageUrl = MediaUrlResolver.resolveDisplayUrl(exhibition?.coverUrl) ??
            imageUrl;
        programme = ProgrammeCoverKind.exhibition;
        if (exhibition?.endWall case final ends?) {
          fact = l10n.savedItemsFactUntil(
              KubusDateFormat.dayMonth(ends, locale: l10n.localeName));
        } else if (exhibition?.startWall case final starts?) {
          fact = KubusDateFormat.dMMMM(l10n.localeName).format(starts);
        }
        break;
      case SavedItemType.institution:
        final institution = institutionProvider.getInstitutionById(record.id);
        if (institution == null) fact = _missingLine(l10n, record) ?? fact;
        if ((institution?.name ?? '').trim().isNotEmpty) {
          title = institution!.name.trim();
        }
        // Only a photograph fills the tile; a logo stands whole on it.
        drawing = _SavedPlaceDrawing(
          institutionId: record.id,
          title: title,
          markUrl: MediaUrlResolver.resolveDisplayUrl(institution?.logoUrl ??
              (institution == null ? record.imageUrl : null)),
        );
        imageUrl =
            MediaUrlResolver.resolveDisplayUrl(institution?.heroImageRef);
        break;
      case SavedItemType.communityPost:
        final post = _record(record.type, record.id) as CommunityPost?;
        if (post == null) {
          postWithoutAnswer = true;
          removeName = l10n.commonPost;
          fact = _missingLine(l10n, record) ?? '';
          break;
        }
        final display = _savedPostPresentation(post);
        final content = display.content;
        final postTitle = display.titleOr(l10n.commonPost);
        removeName = _savedPostRemovalName(post, postTitle);
        imageUrl = display.imageUrl;
        final hasPicture = MediaUrlResolver.resolveDisplayUrl(imageUrl) != null;
        if (hasPicture) {
          title = postTitle;
          fact = display.subtitle(l10n, post.timestamp, title);
          // The words stand under the picture; never twice in one tile.
          drawing = null;
        } else {
          final previewText = content.isNotEmpty ? content : postTitle;
          title = content.isNotEmpty
              ? display.authorName.isNotEmpty
                  ? display.authorName
                  : l10n.commonPost
              : postTitle;
          fact = display.subtitle(l10n, post.timestamp, title);
          postFilmWithoutStill = display.hasVideo;
          drawing = _SavedPostTextPreview(
            text: previewText,
            hasVideo: postFilmWithoutStill,
          );
          if (previewText != title) words = previewText;
        }
        break;
      case SavedItemType.artist:
        final artist = _artists[record.id];
        if (artist == null) {
          fact = _missingLine(l10n, record) ?? fact;
        } else {
          final name = artist.name.trim();
          if (name.isNotEmpty && name != 'Unknown artist') title = name;
          imageUrl = MediaUrlResolver.resolveDisplayUrl(
                artist.profileImageUrl,
              ) ??
              imageUrl;
          if (artist.username.trim().isNotEmpty) fact = artist.username.trim();
        }
        break;
      case SavedItemType.group:
        break;
      case SavedItemType.marker:
        final marker = _markers[record.id];
        if (marker == null) {
          fact = _missingLine(l10n, record) ?? fact;
        } else {
          if (marker.name.trim().isNotEmpty) title = marker.name.trim();
          imageUrl = MediaUrlResolver.resolveDisplayUrl(marker.coverImageUrl) ??
              imageUrl;
          // What stands at the place says more than the point itself, which
          // is "General" when nobody named its kind.
          final kind = [marker.subjectCategory, marker.category]
              .map((value) => (value ?? '').trim())
              .where((value) => !const {'', 'general', 'unknown', 'n/a'}
                  .contains(value.toLowerCase()))
              .followedBy([
            if (marker.type == ArtMarkerType.institution) 'institution',
            if (marker.type == ArtMarkerType.artwork) 'artwork',
          ]).firstOrNull;
          if (kind != null) fact = markerCategoryLabel(l10n, marker, kind);
        }
        break;
    }
    if (fact.isEmpty && !postWithoutAnswer) {
      fact = _kindName(l10n, record.type);
    }
    return ArtworkWallItem(
      id: '${record.type.name}:${record.id}',
      title: title,
      imageUrl: imageUrl,
      aspectRatio: 4 / 5,
      contentBuilder: (context, _) => _SavedDesktopTile(
        title: title,
        kind: _kindName(l10n, record.type),
        entityKind: _entityKind(record.type),
        fact: fact,
        words: words,
        imageUrl: imageUrl,
        artwork: artworkImage,
        programme: programme,
        drawing: drawing,
        recordId: record.id,
        glyph:
            postFilmWithoutStill ? KubusGlyph.video : _savedGlyph(record.type),
        onOpen: _opensDesktopRecord(record.type)
            ? () => _openDesktopSavedRecord(record, title)
            : null,
        onRemove: () => _removeSavedItem(record: record),
        removeLabel: l10n.savedItemsRemoveNamed(
          removeName ??
              _savedRemovalName(l10n, title, _kindName(l10n, record.type)),
        ),
      ),
    );
  }

  _SavedPostPresentation _savedPostPresentation(CommunityPost post) {
    final type = (post.postType ?? '').trim().toLowerCase();
    final plainRepost = (type == 'repost' || type == 'shared_post') &&
        post.content.trim().isEmpty;
    final source = plainRepost ? post.originalPost ?? post : post;
    final author = _postAuthorName(source);
    final sharedBy = plainRepost ? _postAuthorName(post) : '';
    return _SavedPostPresentation(
      content: source.content.trim(),
      linkedTitle: _postLinkedTitle(source),
      authorName: author,
      sharedByName: sharedBy == author ? '' : sharedBy,
      imageUrl: _postPreviewUrl(source),
      hasVideo: _postHasVideo(source),
    );
  }

  String _savedPostRemovalName(CommunityPost? post, String fallback) {
    if (post == null) return fallback;
    final words = _savedPostPresentation(post).content;
    if (words.isEmpty) return fallback;
    final runes = words.trim().runes.toList(growable: false);
    if (runes.length <= 60) return words.trim();
    final prefix = String.fromCharCodes(runes.take(60));
    final boundary = prefix.lastIndexOf(RegExp(r'\s'));
    final excerpt = boundary > 0
        ? prefix.substring(0, boundary).trimRight()
        : prefix.trimRight();
    return '$excerpt…';
  }

  String _postAuthorName(CommunityPost post) {
    final name = post.authorName.trim();
    return name.toLowerCase() == 'unknown author' ? '' : name;
  }

  String? _postLinkedTitle(CommunityPost post) {
    final artworkTitle = post.artwork?.title.trim() ?? '';
    if (artworkTitle.isNotEmpty) return artworkTitle;
    for (final subject in post.subjects) {
      final title = subject.title?.trim() ?? '';
      if (title.isNotEmpty) return title;
    }
    final place = post.location?.name?.trim() ?? '';
    return place.isEmpty ? null : place;
  }

  String? _postPreviewUrl(CommunityPost post) {
    final media = communityPostPreviewImageUrl(post);
    if (media != null && media.trim().isNotEmpty) return media;
    final artworkImage = post.artwork?.imageUrl?.trim() ?? '';
    if (artworkImage.isNotEmpty) return artworkImage;
    for (final subject in post.subjects) {
      final image = subject.imageUrl?.trim() ?? '';
      if (image.isNotEmpty) return image;
    }
    return null;
  }

  bool _postHasVideo(CommunityPost post) =>
      communityPostMediaUrls(post).any(communityMediaUrlIsVideo);

  String _kindName(AppLocalizations l10n, SavedItemType type) => switch (type) {
        SavedItemType.artwork => l10n.commonArtwork,
        SavedItemType.event => l10n.commonEvent,
        SavedItemType.collection => l10n.commonCollection,
        SavedItemType.exhibition => l10n.commonExhibition,
        SavedItemType.communityPost => l10n.commonPost,
        SavedItemType.artist => l10n.peopleRoleArtist,
        SavedItemType.institution => l10n.commonInstitution,
        SavedItemType.group => l10n.commonGroup,
        SavedItemType.marker => l10n.spatialLibraryMarkerLabel,
      };

  KubusEntityKind _entityKind(SavedItemType type) => switch (type) {
        SavedItemType.artwork ||
        SavedItemType.marker =>
          KubusEntityKind.artwork,
        SavedItemType.event => KubusEntityKind.event,
        SavedItemType.collection => KubusEntityKind.collection,
        SavedItemType.exhibition => KubusEntityKind.exhibition,
        SavedItemType.institution => KubusEntityKind.institution,
        SavedItemType.communityPost ||
        SavedItemType.artist ||
        SavedItemType.group =>
          KubusEntityKind.profile,
      };

  KubusGlyph _savedGlyph(SavedItemType type) => switch (type) {
        SavedItemType.artwork => KubusGlyph.artwork,
        SavedItemType.communityPost => KubusGlyph.community,
        SavedItemType.event => KubusGlyph.event,
        SavedItemType.collection => KubusGlyph.folder,
        SavedItemType.exhibition => KubusGlyph.exhibition,
        SavedItemType.artist => KubusGlyph.profile,
        SavedItemType.institution => KubusGlyph.institution,
        SavedItemType.group => KubusGlyph.community,
        SavedItemType.marker => KubusGlyph.map,
      };

  /// A saved group has no page that opens from its id alone.
  bool _opensDesktopRecord(SavedItemType type) => type != SavedItemType.group;

  void _openDesktopSavedRecord(SavedItemRecord record, String title) {
    switch (record.type) {
      case SavedItemType.artwork:
        openArtwork(context, record.id, source: 'saved_items');
        break;
      case SavedItemType.event:
        unawaited(CreatorShellNavigation.openEventDetailWorkspace(
          context,
          eventId: record.id,
          initialEvent: context.read<EventsProvider>().eventById(record.id),
        ));
        break;
      case SavedItemType.collection:
        unawaited(CreatorShellNavigation.openCollectionDetailWorkspace(
          context,
          collectionId: record.id,
        ));
        break;
      case SavedItemType.exhibition:
        unawaited(CreatorShellNavigation.openExhibitionDetailWorkspace(
          context,
          exhibitionId: record.id,
          initialExhibition:
              context.read<ExhibitionsProvider>().exhibitionById(record.id),
        ));
        break;
      case SavedItemType.communityPost:
        unawaited(PostDetailScreen.openById(context, record.id));
        break;
      case SavedItemType.institution:
        _openInstitutionRecord(record, title);
        break;
      case SavedItemType.artist:
        unawaited(UserProfileNavigation.open(context, userId: record.id));
        break;
      case SavedItemType.marker:
        unawaited(ShareDeepLinkNavigation.open(
          context,
          ShareDeepLinkTarget(type: ShareEntityType.marker, id: record.id),
        ));
        break;
      case SavedItemType.group:
        break;
    }
  }

  Widget _buildEventSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required EventsProvider eventsProvider,
  }) {
    final records = savedProvider.savedEventItems;
    if (records.isEmpty) {
      return _buildEmptySection(
        context: context,
        l10n: l10n,
        itemTypeLabel: l10n.savedItemsEventLabel,
      );
    }

    final visibleRecords =
        records.take(_visibleLimit(SavedItemType.event)).toList();
    return _buildTileGrid(
      context: context,
      children: [
        for (final record in visibleRecords)
          _EventSavedTile(
            l10n: l10n,
            record: record,
            event: eventsProvider.eventById(record.id),
            keptTitle: _keptTitle(l10n, record),
            missing: eventsProvider.eventById(record.id) == null
                ? _missingLine(l10n, record)
                : null,
            onTap: () {
              final event = eventsProvider.eventById(record.id);
              unawaited(
                CreatorShellNavigation.openEventDetailWorkspace(
                  context,
                  eventId: record.id,
                  initialEvent: event,
                ),
              );
            },
            onRemove: () => _removeSavedItem(record: record),
          ),
      ],
      footer: _buildLoadMoreButton(
        l10n: l10n,
        savedProvider: savedProvider,
        type: SavedItemType.event,
        totalVisible: visibleRecords.length,
        totalKnown: records.length,
      ),
    );
  }

  Widget _buildCollectionSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required CollectionsProvider collectionsProvider,
  }) {
    final records = savedProvider.savedCollectionItems;
    if (records.isEmpty) {
      return _buildEmptySection(
        context: context,
        l10n: l10n,
        itemTypeLabel: l10n.savedItemsCollectionLabel,
      );
    }

    final visibleRecords =
        records.take(_visibleLimit(SavedItemType.collection)).toList();
    return _buildTileGrid(
      context: context,
      children: [
        for (final record in visibleRecords)
          _CollectionSavedTile(
            l10n: l10n,
            record: record,
            collection: collectionsProvider.getCollectionById(record.id),
            keptTitle: _keptTitle(l10n, record),
            missing: collectionsProvider.getCollectionById(record.id) == null
                ? _missingLine(l10n, record)
                : null,
            onTap: () => unawaited(
              CreatorShellNavigation.openCollectionDetailWorkspace(
                context,
                collectionId: record.id,
              ),
            ),
            onRemove: () => _removeSavedItem(record: record),
          ),
      ],
      footer: _buildLoadMoreButton(
        l10n: l10n,
        savedProvider: savedProvider,
        type: SavedItemType.collection,
        totalVisible: visibleRecords.length,
        totalKnown: records.length,
      ),
    );
  }

  Widget _buildExhibitionSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required ExhibitionsProvider exhibitionsProvider,
  }) {
    final records = savedProvider.savedExhibitionItems;
    if (records.isEmpty) {
      return _buildEmptySection(
        context: context,
        l10n: l10n,
        itemTypeLabel: l10n.savedItemsExhibitionLabel,
      );
    }

    final visibleRecords =
        records.take(_visibleLimit(SavedItemType.exhibition)).toList();
    return _buildTileGrid(
      context: context,
      children: [
        for (final record in visibleRecords)
          _ExhibitionSavedTile(
            l10n: l10n,
            record: record,
            exhibition: exhibitionsProvider.exhibitionById(record.id),
            keptTitle: _keptTitle(l10n, record),
            missing: exhibitionsProvider.exhibitionById(record.id) == null
                ? _missingLine(l10n, record)
                : null,
            onTap: () {
              final exhibition = exhibitionsProvider.exhibitionById(record.id);
              unawaited(
                CreatorShellNavigation.openExhibitionDetailWorkspace(
                  context,
                  exhibitionId: record.id,
                  initialExhibition: exhibition,
                ),
              );
            },
            onRemove: () => _removeSavedItem(record: record),
          ),
      ],
      footer: _buildLoadMoreButton(
        l10n: l10n,
        savedProvider: savedProvider,
        type: SavedItemType.exhibition,
        totalVisible: visibleRecords.length,
        totalKnown: records.length,
      ),
    );
  }

  Widget _buildPostSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
  }) {
    final records = savedProvider.savedPostItems;
    if (records.isEmpty) {
      return _buildEmptySection(
        context: context,
        l10n: l10n,
        itemTypeLabel: l10n.savedItemsPostLabel,
      );
    }

    final visibleRecords =
        records.take(_visibleLimit(SavedItemType.communityPost)).toList();
    return _buildTileGrid(
      context: context,
      children: [
        for (final record in visibleRecords)
          _postSavedTile(context, l10n, record),
      ],
      footer: _buildLoadMoreButton(
        l10n: l10n,
        savedProvider: savedProvider,
        type: SavedItemType.communityPost,
        totalVisible: visibleRecords.length,
        totalKnown: records.length,
      ),
    );
  }

  Widget _postSavedTile(
    BuildContext context,
    AppLocalizations l10n,
    SavedItemRecord record,
  ) {
    final post = _record(record.type, record.id) as CommunityPost?;
    final display = post == null ? null : _savedPostPresentation(post);
    final missing = post == null ? _missingLine(l10n, record) : null;
    final title = display?.titleOr(l10n.commonPost) ?? _unreadPostTitle(l10n);
    return _PostSavedTile(
      l10n: l10n,
      record: record,
      post: post,
      title: title,
      subtitle: display == null
          ? missing ?? ''
          : display.subtitle(l10n, post!.timestamp, title),
      imageUrl: display?.imageUrl,
      hasVideo: display?.hasVideo ?? false,
      onTap: () {
        unawaited(PostDetailScreen.openById(context, record.id));
      },
      onRemove: () => _removeSavedItem(record: record),
      removeLabel: l10n.savedItemsRemoveNamed(
        _savedPostRemovalName(post, title),
      ),
    );
  }

  Widget _buildSnapshotSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required SavedItemType type,
    required List<SavedItemRecord> records,
  }) {
    if (records.isEmpty) {
      return _buildEmptySection(
        context: context,
        l10n: l10n,
        itemTypeLabel: _localizedTypeLabel(l10n, type),
        type: type,
      );
    }

    final visibleRecords = records.take(_visibleLimit(type)).toList();
    return _buildTileGrid(
      context: context,
      children: [
        for (final record in visibleRecords)
          _buildSnapshotTile(l10n, type, record),
      ],
      footer: _buildLoadMoreButton(
        l10n: l10n,
        savedProvider: savedProvider,
        type: type,
        totalVisible: visibleRecords.length,
        totalKnown: records.length,
      ),
    );
  }

  Widget _buildSnapshotTile(
    AppLocalizations l10n,
    SavedItemType type,
    SavedItemRecord record,
  ) {
    final entity = _record(type, record.id);
    final isNamedEntity =
        type == SavedItemType.artist || type == SavedItemType.marker;
    final resolvedTitle = switch (entity) {
      User artist when artist.name.trim() != 'Unknown artist' =>
        artist.name.trim(),
      ArtMarker marker => marker.name.trim(),
      _ => null,
    };
    final resolvedImageUrl = switch (entity) {
      User artist => artist.profileImageUrl,
      ArtMarker marker => marker.coverImageUrl,
      _ => null,
    };
    return _SnapshotSavedTile(
      l10n: l10n,
      record: record,
      removalKind: _kindName(l10n, type),
      typeLabel: isNamedEntity
          ? _savedEntityTitle(l10n, record)
          : _kindName(l10n, type),
      resolvedTitle: resolvedTitle,
      resolvedImageUrl: resolvedImageUrl,
      onTap: () => _openSnapshotRecord(record),
      onRemove: () => _removeSavedItem(record: record),
    );
  }

  Widget _buildInstitutionSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required InstitutionProvider institutionProvider,
  }) {
    const type = SavedItemType.institution;
    final records = savedProvider.savedInstitutionItems;
    if (records.isEmpty) {
      return _buildEmptySection(
        context: context,
        l10n: l10n,
        itemTypeLabel: _localizedTypeLabel(l10n, type),
        type: type,
      );
    }

    final visibleRecords = records.take(_visibleLimit(type)).toList();
    return _buildTileGrid(
      context: context,
      children: [
        for (final record in visibleRecords)
          _buildInstitutionSavedTile(
            context: context,
            l10n: l10n,
            record: record,
            institutionProvider: institutionProvider,
          ),
      ],
      footer: _buildLoadMoreButton(
        l10n: l10n,
        savedProvider: savedProvider,
        type: type,
        totalVisible: visibleRecords.length,
        totalKnown: records.length,
      ),
    );
  }

  Widget _buildInstitutionSavedTile({
    required BuildContext context,
    required AppLocalizations l10n,
    required SavedItemRecord record,
    required InstitutionProvider institutionProvider,
  }) {
    final institution = institutionProvider.getInstitutionById(record.id);
    final institutionName = institution?.name.trim();
    final title = institutionName?.isNotEmpty == true
        ? institutionName!
        : (record.title ?? '').trim().isNotEmpty
            ? record.title!.trim()
            : _kindName(l10n, record.type);
    final address = institution?.address.trim();
    final subtitle = address?.isNotEmpty == true
        ? address!
        : (record.subtitle ?? '').trim().isNotEmpty
            ? record.subtitle!.trim()
            : l10n.commonInstitution;
    return _InstitutionSavedTile(
      institutionId: record.id,
      l10n: l10n,
      removalKind: _kindName(l10n, record.type),
      title: title,
      subtitle: subtitle,
      photoUrl: MediaUrlResolver.resolveDisplayUrl(institution?.heroImageRef),
      markUrl: MediaUrlResolver.resolveDisplayUrl(institution?.logoUrl ??
          (institution == null ? record.imageUrl : null)),
      savedAt: _formatDay(l10n, record.savedAt),
      onTap: () => _openInstitutionRecord(record, title),
      onRemove: () => _removeSavedItem(record: record),
    );
  }

  Widget _buildTileGrid({
    required BuildContext context,
    required List<Widget> children,
    Widget? footer,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: KubusSpace.s13,
      children: [
        ...children,
        if (footer != null)
          Align(alignment: Alignment.centerLeft, child: footer),
      ],
    );
  }

  Widget? _buildLoadMoreButton({
    required AppLocalizations l10n,
    required SavedItemsProvider savedProvider,
    required SavedItemType type,
    required int totalVisible,
    required int totalKnown,
  }) {
    if (totalVisible >= totalKnown && !savedProvider.hasMore(type)) {
      return null;
    }
    if (savedProvider.loadMoreFailed(type)) {
      return HomeMessage(
        l10n.commonDidNotLoad,
        retry: savedProvider.isRefreshInFlight
            ? null
            : () => unawaited(
                  _loadMore(
                    savedProvider,
                    type,
                    totalVisible: totalVisible,
                    totalKnown: totalKnown,
                  ),
                ),
      );
    }
    return _LoadMore(
      label: l10n.savedItemsLoadMoreButton,
      onPressed: savedProvider.isRefreshInFlight
          ? null
          : () => _loadMore(
                savedProvider,
                type,
                totalVisible: totalVisible,
                totalKnown: totalKnown,
              ),
    );
  }

  void _openSnapshotRecord(SavedItemRecord record) {
    if (record.type == SavedItemType.communityPost) {
      unawaited(PostDetailScreen.openById(context, record.id));
    } else if (record.type == SavedItemType.institution) {
      _openInstitutionRecord(
        record,
        _keptTitle(AppLocalizations.of(context)!, record),
      );
    }
  }

  Future<void> _openInstitutionRecord(SavedItemRecord record, String title) {
    return InstitutionNavigation.open(
      context,
      institutionId: record.id,
      title: title,
    );
  }

  Widget _buildEmptySection({
    required BuildContext context,
    required AppLocalizations l10n,
    required String itemTypeLabel,
    SavedItemType? type,
  }) {
    final style = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            type == SavedItemType.institution
                ? l10n.savedItemsEmptyInstitutionsTitle
                : l10n.savedItemsEmptySectionTitle(itemTypeLabel),
            style: style.rowTitle),
        Text(
            type == SavedItemType.institution
                ? l10n.savedItemsEmptyInstitutionsDescription
                : l10n.savedItemsEmptySectionDescription(itemTypeLabel),
            style: style.small),
      ],
    );
  }

  Future<void> _removeSavedItem({required SavedItemRecord record}) =>
      _removeRecord(context.read<SavedItemsProvider>(), record);

  Future<void> _removeRecord(
    SavedItemsProvider savedProvider,
    SavedItemRecord record,
  ) async {
    final account = AccountIdentity.accountKey;
    try {
      var removed = true;
      if (record.type == SavedItemType.institution) {
        removed = await savedProvider.removeInstitutionItemWithResult(
          record.id,
        );
      } else {
        await savedProvider.removeItem(record.type, record.id);
      }
      if (!removed) return;

      if (!mounted || account != AccountIdentity.accountKey) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.savedItemsRemovedToast),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: l10n.commonUndo,
            onPressed: () => unawaited(
              _restoreRemovedItem(savedProvider, record, account),
            ),
          ),
        ),
      );
    } catch (_) {
      // A removal the account change cancelled is nobody's failure.
      if (!mounted || account != AccountIdentity.accountKey) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _restoreRemovedItem(
    SavedItemsProvider savedProvider,
    SavedItemRecord record,
    String account,
  ) async {
    if (!mounted || account != AccountIdentity.accountKey) return;
    try {
      await savedProvider.saveItem(record);
    } catch (_) {
      if (!mounted || account != AccountIdentity.accountKey) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
          duration: const Duration(seconds: 2),
        ),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  void _showClearAllDialog() {
    unawaited(showSavedItemsClearAllDialog(context));
  }
}

Future<void> showSavedItemsClearAllDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final savedProvider = context.read<SavedItemsProvider>();

  await showKubusDialog<void>(
    context: context,
    builder: (dialogContext) => KubusAlertDialog(
      size: KubusDialogSize.compact,
      title: Text(l10n.savedItemsClearAllDialogTitle),
      content: Text(l10n.savedItemsClearAllDialogMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          style: kubusDestructiveStyle(dialogContext),
          onPressed: () async {
            Navigator.of(dialogContext).pop();
            try {
              await savedProvider.clearAll();
            } on SavedItemsOperationCancelled {
              return;
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showKubusSnackBar(
                SnackBar(content: Text(l10n.commonActionFailedToast)),
              );
              return;
            }
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showKubusSnackBar(
              SnackBar(
                content: Text(l10n.savedItemsClearedToast),
                duration: const Duration(seconds: 2),
              ),
            );
          },
          child: Text(l10n.savedItemsClearAllDialogAction),
        ),
      ],
    ),
  );
}

/// How much is saved, when last, and the one action for the whole library.
class _SavedLibraryHeader extends StatelessWidget {
  const _SavedLibraryHeader({
    required this.count,
    required this.title,
    required this.countLabel,
    required this.subtitle,
    required this.clearLabel,
    required this.clearTooltip,
    required this.onClear,
  });

  final int count;
  final String title, countLabel, clearLabel, clearTooltip;
  final String? subtitle;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    // Large text leaves no room for the action beside the words.
    final large = MediaQuery.textScalerOf(context).scale(15) > 19;
    final action = Tooltip(
        message: clearTooltip,
        child: HomeLink(clearLabel, onClear, destructive: true));
    final facts = Row(
      children: [
        Text('$count', semanticsLabel: countLabel, style: type.numeral),
        const SizedBox(width: KubusSpace.s21),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: type.rowTitle),
              if (subtitle != null) Text(subtitle!, style: type.small),
            ],
          ),
        ),
        if (!large) ...[const SizedBox(width: KubusSpace.s13), action],
      ],
    );
    if (!large) return facts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [facts, action],
    );
  }
}

/// One kind in the library: its name, which opens and closes it, then its
/// items. Empty kinds are not rendered by the screen.
class _SavedItemsSection extends StatelessWidget {
  const _SavedItemsSection({
    required this.title,
    required this.expanded,
    required this.onToggle,
    required this.count,
    required this.child,
  });

  final String title;
  final bool expanded;
  final VoidCallback onToggle;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            label: '$title, $count',
            onTap: onToggle,
            child: ExcludeSemantics(
              child: KubusPressable(
                label: title,
                onPressed: onToggle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(title,
                            style: KubusFamilyType.of(context).subheading),
                      ),
                      SizedBox(
                        width: 48,
                        child: Center(
                          child: KubusIcon(
                              expanded ? KubusGlyph.minus : KubusGlyph.add,
                              size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.only(top: KubusSpace.s8),
              child: child,
            ),
        ],
      ),
    );
  }
}

/// Uses the record kind when a saved title is only a loading or missing line.
String _savedRemovalName(
  AppLocalizations l10n,
  String title,
  String kind,
) {
  if (title == l10n.commonDidNotLoad ||
      title == l10n.commonLoading ||
      title == l10n.savedItemsGone) {
    return kind;
  }
  return title;
}

/// The family's result row with its own remove control beside it.
class _SavedItemTile extends StatelessWidget {
  const _SavedItemTile({
    required this.l10n,
    required this.title,
    required this.subtitle,
    required this.leadingBuilder,
    required this.onTap,
    required this.onRemove,
    required this.removalKind,
    this.removeLabel,
    this.savedAt,
    this.dates,
  });

  final AppLocalizations l10n;
  final String title;
  final String subtitle;

  /// The record's days, on lines of their own: they wrap and are never cut.
  final String? dates;
  final Widget Function(double size) leadingBuilder;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final String removalKind;
  final String? removeLabel;
  final String? savedAt;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final saved =
        savedAt == null ? null : l10n.savedItemsSavedAtLabel(savedAt!);
    final spoken = [
      if (subtitle.isNotEmpty) subtitle,
      if (dates != null) dates,
      if (saved != null) saved,
    ].join(', ');
    final lines = [
      if (subtitle.isNotEmpty)
        Text(subtitle,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: type.small),
      if (dates case final days?) Text(days, style: type.small),
      if (saved != null) Text(saved, style: type.small),
    ];
    final remove = IconButton(
      // Saved is the bookmark in the active colour, as on the artwork page.
      icon: KubusIcon(KubusGlyph.saved,
          color: KubusFamilyColors.of(context).active),
      onPressed: onRemove,
      tooltip: removeLabel ??
          l10n.savedItemsRemoveNamed(
            _savedRemovalName(l10n, title, removalKind),
          ),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    );
    return LayoutBuilder(builder: (context, box) {
      // Large text on a narrow page: the words take the full width below.
      final stacked =
          MediaQuery.textScalerOf(context).scale(15) > 19 && box.maxWidth < 560;
      if (!stacked) {
        return Row(
          children: [
            Expanded(
              child: KubusSearchResultRow(
                title: title,
                detail: spoken,
                byline: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: lines),
                person: true,
                size: kubusSearchPagePicture,
                leading: leadingBuilder(kubusSearchPagePicture),
                onTap: onTap,
              ),
            ),
            const SizedBox(width: KubusSpace.s8),
            remove,
          ],
        );
      }
      return Stack(
        children: [
          KubusPressable(
            label: [title, spoken].where((part) => part.isNotEmpty).join(', '),
            onPressed: onTap,
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox.square(
                      dimension: kubusSearchPagePicture,
                      child: leadingBuilder(kubusSearchPagePicture)),
                  const SizedBox(height: KubusSpace.s8),
                  KubusFamilyBrandText(title, style: type.rowTitle),
                  ...lines,
                ],
              ),
            ),
          ),
          Positioned(
            top: (kubusSearchPagePicture - 48) / 2,
            right: 0,
            child: remove,
          ),
        ],
      );
    });
  }
}

/// The rest of a long kind: words and the chevron, no button box.
class _LoadMore extends StatelessWidget {
  const _LoadMore({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final color = onPressed == null ? colors.secondary : colors.ink;
    return KubusPressable(
      label: label,
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
              child: Text(label, style: type.control.copyWith(color: color))),
          const SizedBox(width: KubusSpace.s8),
          KubusIcon(KubusGlyph.chevron, size: 16, color: color),
        ]),
      ),
    );
  }
}

class _ArtworkSavedTile extends StatelessWidget {
  const _ArtworkSavedTile({
    required this.l10n,
    required this.record,
    required this.artwork,
    required this.onTap,
    required this.onRemove,
    required this.keptTitle,
    this.missing,
  });

  final AppLocalizations l10n;
  final SavedItemRecord record;
  final Artwork? artwork;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final String keptTitle;

  /// The line that stands in while the record is not here.
  final String? missing;

  @override
  Widget build(BuildContext context) {
    final resolvedArtwork = artwork;
    final savedAt = record.savedAt;
    final coverUrl = ArtworkMediaResolver.resolveCover(
      artwork: resolvedArtwork,
    );
    final artworkTitle = (resolvedArtwork?.title ?? '').trim();
    final title = artworkTitle.isNotEmpty ? artworkTitle : keptTitle;
    final artworkArtist = (resolvedArtwork?.artist ?? '').trim();
    final subtitle = missing ?? artworkArtist;

    return _SavedItemTile(
      l10n: l10n,
      title: title,
      subtitle: subtitle,
      removalKind: l10n.commonArtwork,
      savedAt: _formatDay(l10n, savedAt),
      onTap: onTap,
      onRemove: onRemove,
      leadingBuilder: (size) => _MediaThumbnail(
        imageUrl: coverUrl,
        glyph: KubusGlyph.artwork,
        artworkId: record.id,
        size: size,
      ),
    );
  }
}

class _EventSavedTile extends StatelessWidget {
  const _EventSavedTile({
    required this.l10n,
    required this.record,
    required this.event,
    required this.onTap,
    required this.onRemove,
    required this.keptTitle,
    this.missing,
  });

  final AppLocalizations l10n;
  final SavedItemRecord record;
  final KubusEvent? event;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final String keptTitle;

  /// The line that stands in while the record is not here.
  final String? missing;

  @override
  Widget build(BuildContext context) {
    final resolvedEvent = event;
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      resolvedEvent?.coverUrl,
    );
    final eventTitle = (resolvedEvent?.title ?? '').trim();
    final title = eventTitle.isNotEmpty ? eventTitle : keptTitle;
    final days = resolvedEvent == null
        ? null
        : KubusDateFormat.range(resolvedEvent.startWall, resolvedEvent.endWall,
            locale: l10n.localeName);
    final subtitle = _subtitle(context, resolvedEvent, days);

    return _SavedItemTile(
      l10n: l10n,
      title: title,
      subtitle: subtitle,
      removalKind: l10n.commonEvent,
      dates: days,
      savedAt: _formatDay(l10n, record.savedAt),
      onTap: onTap,
      onRemove: onRemove,
      leadingBuilder: (size) => _MediaThumbnail(
        imageUrl: coverUrl,
        glyph: KubusGlyph.event,
        programme: ProgrammeCoverKind.event,
        programmeId: record.id,
        size: size,
      ),
    );
  }

  String _subtitle(BuildContext context, KubusEvent? event, String? days) {
    if (event == null) {
      return missing ?? '';
    }
    final place = (event.locationName ?? '').trim();
    return place.isEmpty && days == null ? l10n.commonEvent : place;
  }
}

class _CollectionSavedTile extends StatelessWidget {
  const _CollectionSavedTile({
    required this.l10n,
    required this.record,
    required this.collection,
    required this.onTap,
    required this.onRemove,
    required this.keptTitle,
    this.missing,
  });

  final AppLocalizations l10n;
  final SavedItemRecord record;
  final CollectionRecord? collection;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final String keptTitle;

  /// The line that stands in while the record is not here.
  final String? missing;

  @override
  Widget build(BuildContext context) {
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      collection?.thumbnailUrl,
    );
    final collectionRecord = collection;
    final collectionName = (collectionRecord?.name ?? '').trim();
    final title = collectionName.isNotEmpty ? collectionName : keptTitle;
    final subtitle = collectionRecord == null
        ? missing ?? ''
        : l10n.userProfileArtworksCountLabel(collectionRecord.artworkCount);

    return _SavedItemTile(
      l10n: l10n,
      title: title,
      subtitle: subtitle,
      removalKind: l10n.commonCollection,
      savedAt: _formatDay(l10n, record.savedAt),
      onTap: onTap,
      onRemove: onRemove,
      leadingBuilder: (size) => _MediaThumbnail(
        imageUrl: coverUrl,
        glyph: KubusGlyph.folder,
        size: size,
      ),
    );
  }
}

class _ExhibitionSavedTile extends StatelessWidget {
  const _ExhibitionSavedTile({
    required this.l10n,
    required this.record,
    required this.exhibition,
    required this.onTap,
    required this.onRemove,
    required this.keptTitle,
    this.missing,
  });

  final AppLocalizations l10n;
  final SavedItemRecord record;
  final Exhibition? exhibition;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final String keptTitle;

  /// The line that stands in while the record is not here.
  final String? missing;

  @override
  Widget build(BuildContext context) {
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(exhibition?.coverUrl);
    final exhibitionTitle = (exhibition?.title ?? '').trim();
    final title = exhibitionTitle.isNotEmpty ? exhibitionTitle : keptTitle;
    final days = exhibition == null
        ? null
        : KubusDateFormat.range(exhibition!.startWall, exhibition!.endWall,
            locale: AppLocalizations.of(context)!.localeName);
    final subtitle = _subtitle(context, exhibition, days);

    return _SavedItemTile(
      l10n: l10n,
      title: title,
      subtitle: subtitle,
      removalKind: l10n.commonExhibition,
      dates: days,
      savedAt: _formatDay(l10n, record.savedAt),
      onTap: onTap,
      onRemove: onRemove,
      leadingBuilder: (size) => _MediaThumbnail(
        imageUrl: coverUrl,
        glyph: KubusGlyph.exhibition,
        programme: ProgrammeCoverKind.exhibition,
        programmeId: record.id,
        size: size,
      ),
    );
  }

  String _subtitle(BuildContext context, Exhibition? exhibition, String? days) {
    if (exhibition == null) {
      return missing ?? '';
    }
    final place = (exhibition.locationName ?? '').trim();
    return place.isEmpty && days == null ? l10n.commonExhibition : place;
  }
}

class _PostSavedTile extends StatelessWidget {
  const _PostSavedTile({
    required this.l10n,
    required this.record,
    required this.post,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.hasVideo,
    required this.onTap,
    required this.onRemove,
    required this.removeLabel,
  });

  final AppLocalizations l10n;
  final SavedItemRecord record;
  final CommunityPost? post;
  final String title;
  final String subtitle;
  final String? imageUrl;
  final bool hasVideo;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final String removeLabel;

  @override
  Widget build(BuildContext context) {
    final resolvedImageUrl = MediaUrlResolver.resolveDisplayUrl(imageUrl);

    return _SavedItemTile(
      l10n: l10n,
      title: title,
      subtitle: subtitle,
      removalKind: l10n.commonPost,
      savedAt: _formatDay(l10n, record.savedAt),
      onTap: onTap,
      onRemove: onRemove,
      removeLabel: removeLabel,
      leadingBuilder: (size) {
        if (resolvedImageUrl != null) {
          return _MediaThumbnail(
            imageUrl: resolvedImageUrl,
            glyph: hasVideo ? KubusGlyph.video : KubusGlyph.community,
            size: size,
          );
        }
        if (hasVideo) {
          return _MediaThumbnail(
            imageUrl: null,
            glyph: KubusGlyph.video,
            size: size,
          );
        }
        if (post != null) {
          return HomeIdentityPortrait.fromIdentity(
            post!.authorIdentityData,
            radius: size / 2,
          );
        }
        return _MediaThumbnail(
          imageUrl: null,
          glyph: KubusGlyph.community,
          size: size,
        );
      },
    );
  }
}

class _SnapshotSavedTile extends StatelessWidget {
  const _SnapshotSavedTile({
    required this.l10n,
    required this.record,
    required this.removalKind,
    required this.typeLabel,
    required this.onTap,
    required this.onRemove,
    this.resolvedTitle,
    this.resolvedImageUrl,
  });

  final AppLocalizations l10n;
  final SavedItemRecord record;
  final String removalKind;
  final String typeLabel;
  final String? resolvedTitle;
  final String? resolvedImageUrl;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final resolved = (resolvedTitle ?? '').trim();
    final kept = (record.title ?? '').trim();
    final title = resolved.isNotEmpty
        ? resolved
        : kept.isNotEmpty
            ? kept
            : typeLabel;
    // The heading already names the kind.
    final subtitle = (record.subtitle ?? '').trim();
    final imageUrl = MediaUrlResolver.resolveDisplayUrl(
      resolvedImageUrl ?? record.imageUrl,
    );

    return _SavedItemTile(
      l10n: l10n,
      title: title,
      subtitle: subtitle,
      removalKind: removalKind,
      savedAt: _formatDay(l10n, record.savedAt),
      onTap: onTap,
      onRemove: onRemove,
      leadingBuilder: (size) => _MediaThumbnail(
        imageUrl: imageUrl,
        glyph: KubusGlyph.info,
        avatarLabel: title,
        size: size,
      ),
    );
  }
}

class _InstitutionSavedTile extends StatelessWidget {
  final String institutionId;

  const _InstitutionSavedTile({
    required this.institutionId,
    required this.l10n,
    required this.removalKind,
    required this.title,
    required this.subtitle,
    required this.photoUrl,
    required this.markUrl,
    required this.savedAt,
    required this.onTap,
    required this.onRemove,
  });

  final AppLocalizations l10n;
  final String removalKind;
  final String title;
  final String subtitle;

  /// Only a photograph fills the square; a logo stands whole on it.
  final String? photoUrl;
  final String? markUrl;
  final String savedAt;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return _SavedItemTile(
      l10n: l10n,
      title: title,
      subtitle: subtitle,
      removalKind: removalKind,
      savedAt: savedAt,
      onTap: onTap,
      onRemove: onRemove,
      leadingBuilder: (size) {
        final portrait = _placePortrait(institutionId, size);
        final mark = markUrl;
        final drawing = mark == null || mark.isEmpty
            ? portrait
            : InstitutionLogoMark(
                imageUrl: mark,
                size: size,
                semanticLabel: title,
                plain: true,
                fill: true,
                fallback: portrait,
              );
        final photo = photoUrl;
        if (photo == null || photo.isEmpty) return drawing;
        return SizedBox.square(
          dimension: size,
          child: Image.network(
            photo,
            fit: BoxFit.cover,
            errorBuilder: (context, _, __) => drawing,
          ),
        );
      },
    );
  }
}

class _MediaThumbnail extends StatelessWidget {
  const _MediaThumbnail({
    required this.imageUrl,
    required this.glyph,
    required this.size,
    this.avatarLabel,
    this.artworkId,
    this.programme,
    this.programmeId,
  });

  final String? imageUrl;
  final KubusGlyph glyph;
  final double size;
  final String? avatarLabel;
  final String? artworkId;
  final ProgrammeCoverKind? programme;
  final String? programmeId;

  @override
  Widget build(BuildContext context) {
    final image = imageUrl?.trim() ?? '';
    return SizedBox.square(
      dimension: size,
      child: image.isEmpty
          ? _blank(context)
          : Image.network(
              image,
              fit: BoxFit.cover,
              errorBuilder: (context, _, __) => _blank(context),
            ),
    );
  }

  /// The drawing of the record's own page, else its initial or kind.
  Widget _blank(BuildContext context) {
    if (artworkId != null) {
      return ArtworkCoverFallback(recordId: artworkId, small: true);
    }
    if (programme case final kind?) {
      // The full drawing, scaled: the small cut is a bare black shape.
      return FittedBox(
        child: SizedBox.square(
          dimension: 96,
          child: ProgrammeCoverFallback(kind: kind, recordId: programmeId),
        ),
      );
    }
    final colors = KubusFamilyColors.of(context);
    final initial = avatarLabel?.trim() ?? '';
    return ColoredBox(
      color: colors.panel,
      child: Center(
        child: initial.isNotEmpty
            ? Text(initial.characters.first.toUpperCase(),
                style: KubusFamilyType.of(context).subheading)
            : KubusIcon(glyph, color: colors.ink),
      ),
    );
  }
}

class _SavedKiwi extends StatefulWidget {
  const _SavedKiwi({
    required this.width,
    required this.height,
    required this.reducedMotion,
    required this.blinks,
    required this.onBlinked,
  });

  final double width, height;
  final bool reducedMotion;
  final bool blinks;
  final VoidCallback onBlinked;

  @override
  State<_SavedKiwi> createState() => _SavedKiwiState();
}

class _SavedKiwiState extends State<_SavedKiwi> {
  Timer? _timer;
  bool _eyesClosed = false;

  @override
  void initState() {
    super.initState();
    if (widget.blinks && !widget.reducedMotion) {
      widget.onBlinked();
      _timer = Timer(const Duration(milliseconds: 1100), _blink);
    }
  }

  void _blink() {
    if (!mounted || widget.reducedMotion) return;
    setState(() => _eyesClosed = true);
    _timer = Timer(const Duration(milliseconds: 240), () {
      if (mounted) setState(() => _eyesClosed = false);
    });
  }

  @override
  void didUpdateWidget(covariant _SavedKiwi oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reducedMotion && !oldWidget.reducedMotion) {
      _timer?.cancel();
      _timer = null;
      _eyesClosed = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        // 8x on a wide page, 4x on a phone, less over a smaller cube: whole
        // pixels of the 28 x 36 drawing, no smoothing.
        final most = math.min(widget.width, room.maxWidth) / 28;
        final high = math.min(widget.height, room.maxHeight) / 36;
        final k = math.max(1, math.min(most, high).floor());
        final width = 28.0 * k, height = 36.0 * k;
        return SizedBox(
          width: width,
          height: height,
          child: ExcludeSemantics(
            child: Image.asset(
              _eyesClosed
                  ? 'assets/gang/kiwi-blink.png'
                  : 'assets/gang/kiwi-sit.png',
              width: width,
              height: height,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
              gaplessPlayback: true,
            ),
          ),
        );
      });
}

Widget _placePortrait(String institutionId, double size) => AvatarWidget(
      wallet: '',
      subjectId: institutionId,
      isInstitution: true,
      radius: size / 2,
      cornerRadiusFactor: 0,
      fetchMissingAvatar: false,
      enableProfileNavigation: false,
      showStatusIndicator: false,
    );

/// A place without a photograph: its logo, or the drawing the app gives it.
class _SavedPlaceDrawing extends StatelessWidget {
  const _SavedPlaceDrawing({
    required this.institutionId,
    required this.title,
    required this.markUrl,
  });

  final String institutionId, title;
  final String? markUrl;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusFamilyColors.of(context).ground,
        child: LayoutBuilder(builder: (context, box) {
          final size = box.biggest.shortestSide;
          final portrait = _placePortrait(institutionId, size);
          final mark = markUrl;
          return Center(
            child: mark == null || mark.isEmpty
                ? portrait
                : InstitutionLogoMark(
                    imageUrl: mark,
                    size: size,
                    semanticLabel: title,
                    fallback: portrait,
                  ),
          );
        }),
      );
}

/// A post without a still uses its own words as the desktop preview.
class _SavedPostTextPreview extends StatelessWidget {
  const _SavedPostTextPreview({
    required this.text,
    required this.hasVideo,
  });

  final String text;
  final bool hasVideo;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusFamilyColors.of(context).offset,
        child: Padding(
          key: const ValueKey<String>('saved-post-text-preview'),
          padding: const EdgeInsets.all(KubusSpace.s21),
          child: LayoutBuilder(builder: (context, box) {
            final colors = KubusFamilyColors.of(context);
            final fontSize = box.maxWidth >= 240 ? 21.0 : 17.0;
            final style = KubusFamilyType.of(context).lede.copyWith(
                  fontSize: fontSize,
                  height: 1.35,
                  color: colors.ink,
                );
            final scaledLineHeight =
                MediaQuery.textScalerOf(context).scale(fontSize) *
                    (style.height ?? 1);
            final iconRoom = hasVideo ? 32.0 : 0.0;
            final maxLines = math.max(
              1,
              ((box.maxHeight - iconRoom) / scaledLineHeight).floor(),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: KubusFamilyBrandText(
                      text,
                      style: style,
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      softWrap: true,
                    ),
                  ),
                ),
                if (hasVideo) ...[
                  const SizedBox(height: KubusSpace.s8),
                  const Align(
                    alignment: AlignmentDirectional.bottomEnd,
                    child: KubusIcon(KubusGlyph.video, size: 24),
                  ),
                ],
              ],
            );
          }),
        ),
      );
}

/// A desktop wall item keeps its artwork, kind, fact and bookmark together.
class _SavedDesktopTile extends StatelessWidget {
  const _SavedDesktopTile({
    required this.title,
    required this.kind,
    required this.entityKind,
    required this.fact,
    required this.words,
    required this.imageUrl,
    required this.artwork,
    required this.programme,
    required this.drawing,
    required this.recordId,
    required this.glyph,
    required this.onOpen,
    required this.onRemove,
    required this.removeLabel,
  });

  final String title, kind, fact, recordId, removeLabel;

  /// What stands as text in the picture's place; spoken with the title.
  final String? words;
  final KubusEntityKind entityKind;
  final String? imageUrl;
  final bool artwork;
  final ProgrammeCoverKind? programme;
  final Widget? drawing;
  final KubusGlyph glyph;
  final VoidCallback? onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    // The kind is said once where it is also the fact.
    final spoken =
        {title, kind, fact, words ?? ''}.where((p) => p.isNotEmpty).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The picture opens the record too; the words stay the one stop for the
        // keyboard and the spoken page.
        ExcludeSemantics(
          child: ExcludeFocus(
            child: KubusPressable(
              label: spoken,
              onPressed: onOpen,
              child: AspectRatio(
                aspectRatio: 4 / 5,
                child: HomePhoto(
                  imageUrl,
                  programme: programme,
                  recordId: recordId,
                  artwork: artwork,
                  glyph: glyph,
                  drawing: drawing,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: KubusPressable(
                label: spoken,
                onPressed: onOpen,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KubusFamilyBrandText(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type.rowTitle,
                    ),
                    const SizedBox(height: KubusSpace.s8),
                    Row(
                      children: [
                        KubusKindSquare(kind: entityKind),
                        const SizedBox(width: KubusSpace.s8),
                        Expanded(
                          child: Text(
                            fact,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.small,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              tooltip: removeLabel,
              onPressed: onRemove,
              icon: KubusIcon(KubusGlyph.saved, color: colors.active),
            ),
          ],
        ),
      ],
    );
  }
}
