import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../community/community_interactions.dart';
import '../core/conversation_navigator.dart';
import '../models/achievement_preview_data_state.dart';
import '../models/profile_package.dart';
import '../models/stats/stats_models.dart';
import '../models/user.dart';
import '../screens/community/messages_screen.dart';
import '../screens/desktop/desktop_shell_scope.dart';
import '../services/backend_api_service.dart';
import '../services/account_cache_store.dart';
import '../services/account_identity.dart';
import '../services/profile_package_mutation_tracker.dart';
import '../services/profile_package_service.dart';
import '../services/public_action_outbox_service.dart';
import '../services/public_entity_load_outcome.dart';
import '../services/user_service.dart';
import '../utils/wallet_utils.dart';
import '../utils/page_progress.dart';
import 'chat_provider.dart';
import 'community_interactions_provider.dart';
import 'saved_items_provider.dart';
import 'stats_provider.dart';

/// Screen-local state holder for public profile packages.
///
/// The controller applies complete critical packages atomically and lets
/// extended posts/showcase update separately. Profile-affecting writes should
/// go through ProfilePackageMutationTracker so cached achievements stay stable
/// and backend definitions are never synthesized locally.
String _followIdentity(User? value) {
  if (value == null) return '';
  final accountId = UserService.accountIdOrNull(value.userId);
  if (accountId != null) return 'account:$accountId';
  return 'target:${(value.followTargetId ?? value.id).trim().toLowerCase()}';
}

class ProfilePackageController extends ChangeNotifier {
  static final Set<
      ({
        BuildContext page,
        String target,
        String account,
        int accountGeneration,
        int chatGeneration,
      })> _conversationRequestsOpening = {};
  static final Expando<
      ({
        String target,
        String account,
        int accountGeneration,
        int chatGeneration,
      })> _currentConversationTargetByPage = Expando();

  ProfilePackageController({
    required String walletAddress,
    BackendApiService? backendApiService,
    String? username,
    ProfileCriticalPackage? initialCriticalPackage,
    Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>?
        initialCriticalPackageFuture,
    Future<ProfileExtendedPackage?>? initialExtendedPackageFuture,
    ProfilePackage? initialPackage,
    Future<ProfilePackage?>? initialPackageFuture,
    Future<UserFollowMutationResult> Function(User target, bool shouldFollow)?
        followMutation,
    Future<bool?> Function(User target)? followStateResolver,
    bool resolveFollowState = true,
    this.publicPostsOnly = false,
    ProfilePostAuthorFilter? Function()? currentViewerAuthorFilter,
  })  : _walletAddress = walletAddress.trim(),
        _currentViewerAuthorFilter = currentViewerAuthorFilter,
        _backendApiService = backendApiService ?? BackendApiService(),
        _username = username?.trim(),
        _initialCriticalPackage =
            initialCriticalPackage ?? initialPackage?.critical,
        _initialCriticalPackageFuture = initialCriticalPackageFuture ??
            initialPackageFuture?.then(
              (package) => _criticalOutcomeOf(package?.critical),
            ),
        _initialExtendedPackageFuture = initialExtendedPackageFuture ??
            initialPackageFuture?.then((package) => package?.extended),
        _followMutation = followMutation,
        _followStateResolver = followStateResolver,
        _readsFollowState = resolveFollowState {
    _resolvedProfileId = _initialCriticalPackage?.user.stableProfileKey;
    if (_readsFollowState) {
      AccountIdentity.addListener(_clearFollowStateForViewer);
      AccountIdentity.addSessionStartListener(_refreshFollowStateForViewer);
      _followOutbox.addListener(_handleFollowOutboxChanged);
    }
    final package = initialPackage;
    if (package != null && package.isComplete) {
      _package = package;
      _resolvedProfileId = package.user.stableProfileKey;
      _publicStreetArtAddedCount =
          package.publicStats['publicStreetArtAdded'] ?? 0;
      _hydrateExtendedState(package.extended);
      _isLoadingCritical = false;
    }
  }

  final String _walletAddress;
  final BackendApiService _backendApiService;
  final String? _username;
  final ProfilePostAuthorFilter? Function()? _currentViewerAuthorFilter;
  final ProfileCriticalPackage? _initialCriticalPackage;
  final Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>?
      _initialCriticalPackageFuture;

  static PublicEntityLoadOutcome<ProfileCriticalPackage> _criticalOutcomeOf(
    ProfileCriticalPackage? critical,
  ) =>
      critical == null
          ? const PublicEntityNotFound()
          : PublicEntityFound(critical);
  final Future<ProfileExtendedPackage?>? _initialExtendedPackageFuture;
  final Future<UserFollowMutationResult> Function(User, bool)? _followMutation;
  final Future<bool?> Function(User)? _followStateResolver;
  final bool _readsFollowState;

  /// Pages of posts hold only what everybody may see.
  bool publicPostsOnly;
  final PublicActionOutboxService _followOutbox = PublicActionOutboxService();

  ProfilePackage? _package;
  String? _resolvedProfileId;
  bool _isLoadingCritical = true;
  bool _isLoadingExtended = false;
  Object? _error;
  // True when the last critical load failed without an answer (rate limit,
  // outage, transport). The screen then shows a retryable failure instead of
  // "not found", and signals a pending public takeover as failed.
  bool _criticalLoadFailedTransiently = false;
  // True when the last critical load got a definitive answer with no usable
  // profile (the API's not-found), so the screen shows its not-found state. A
  // pending public takeover is then resolved, not failed.
  bool _criticalLoadNotFound = false;
  List<CommunityPost> _posts = <CommunityPost>[];
  bool _postsLoading = true;
  int _currentPage = 1;
  PageProgress _postsProgress = const PageProgress();
  final PageSession _postsSession = PageSession();
  Future<void>? _loadPostsRequest;
  Future<void>? _loadMorePostsRequest;
  SavedItemsProvider? _pendingPostsSavedItemsProvider;
  CommunityInteractionsProvider? _pendingPostsInteractionsProvider;
  String? _pendingPostsErrorMessage;
  final Set<String> _fetchedPostIds = <String>{};
  final Set<String> _livePostIds = <String>{};
  int _livePostScopeRevision = 0;
  bool _loadingMore = false;
  String? _postsError;
  int _publicStreetArtAddedCount = 0;
  bool _artistDataLoaded = false;
  bool _artistDataLoading = false;
  List<Map<String, dynamic>> _artistArtworks = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _documentedArtworks = <Map<String, dynamic>>[];
  int? _authoredArtworksTotal;
  int? _documentedArtworksTotal;
  List<Map<String, dynamic>> _artistCollections = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _artistEvents = <Map<String, dynamic>>[];
  bool _postsLoadFailed = false;
  static const int _postsPageSize = 20;
  bool _postsReadSucceeded = false;
  bool _worksLoadFailed = false;
  bool _publicArtLoadFailed = false;
  bool _collectionsLoadFailed = false;
  bool _eventsLoadFailed = false;
  int _loadEpoch = 0;
  int _extendedLoadEpoch = 0;
  int _followStateRevision = 0;

  /// Moves with a follow, not with a mere status read: only a follow makes the
  /// people counts shown newer than a read that began before it.
  int _followActionRevision = 0;
  final Map<
      ({String account, String target}),
      ({
        AccountCacheScope scope,
        Future<UserFollowMutationResult?> future,
      })> _activeFollowOperations = {};
  UserFollowMutationResult? _pendingFollowMutation;
  String? _pendingFollowTargetId;
  String _pendingFollowIdentity = '';
  AccountCacheScope? _pendingFollowScope;
  int? _pendingFollowCountRevision;
  bool _pendingFollowReconcileInFlight = false;
  bool _pendingFollowReconcileRequested = false;
  String? _followOutboxWatchedTargetId;
  AccountCacheScope? _followOutboxWatchedScope;
  bool _followOutboxSawQueuedTarget = false;
  int _pendingFollowOutboxObservations = 0;
  bool _observingFollowOutbox = false;
  int _followCounterRevision = 0;
  bool _disposed = false;

  ProfilePackage? get package => _package;
  User? get user => _package?.user;
  bool get isFollowPending => _pendingFollowMutation != null;

  /// Posts are read for a loaded profile, or for the signed-in account's own
  /// list, which names its author without one.
  bool get _canReadPosts =>
      user != null || _currentViewerAuthorFilter?.call() != null;

  /// Both page reads and the preview use this same wallet-or-account selector.
  ProfilePostAuthorFilter get _postsAuthorKey =>
      _currentViewerAuthorFilter?.call() ??
      profilePostAuthorFilter(user, fallbackWalletAddress: _walletAddress);

  String _extendedProfileIdentity(User? target) => target == null
      ? ''
      : '${target.id}|${target.userId ?? ''}|${target.profileId ?? ''}|'
              '${target.walletAddress ?? ''}'
          .toLowerCase();

  void _resetExtendedStateForProfileChange() {
    _posts = <CommunityPost>[];
    _postsLoading = false;
    _postsError = null;
    _currentPage = 1;
    _postsProgress = const PageProgress();
    _fetchedPostIds.clear();
    _loadingMore = false;
    _artistDataLoaded = false;
    _artistDataLoading = false;
    _artistArtworks = <Map<String, dynamic>>[];
    _documentedArtworks = <Map<String, dynamic>>[];
    _authoredArtworksTotal = null;
    _documentedArtworksTotal = null;
    _artistCollections = <Map<String, dynamic>>[];
    _artistEvents = <Map<String, dynamic>>[];
    _postsLoadFailed = false;
    _postsReadSucceeded = false;
    _worksLoadFailed = false;
    _publicArtLoadFailed = false;
    _collectionsLoadFailed = false;
    _eventsLoadFailed = false;
    _isLoadingExtended = false;
    _resetPostsForProfileChange();
  }

  /// Posts for this profile. A walletless profile sends `authorUserId` only,
  /// and every returned post is re-checked against that id, so a backend that
  /// ignores the parameter cannot show other authors' posts here.
  List<CommunityPost> _ownPostsOnly(
    List<CommunityPost> posts, {
    required ProfilePostAuthorFilter author,
  }) {
    if (!author.isScoped) return const <CommunityPost>[];
    return posts.where(author.matches).toList(growable: false);
  }

  bool get isLoadingCritical => _isLoadingCritical;
  bool get isLoadingExtended => _isLoadingExtended;

  /// The first page failed, not a further one: only reading it again helps.
  bool get postsRefreshFailed => _postsLoadFailed;

  bool get postsLoadFailed => _postsLoadFailed || _postsError != null;
  bool get postsReadSucceeded => _postsReadSucceeded;
  int get postsReadCount => _posts.length;

  /// Whether the posts read so far are all there are: the last page was short
  /// or empty. A full page may have more behind it.
  bool get postsReadAll =>
      isLastPage || _postsProgress.consumedCount % _postsPageSize != 0;
  bool get worksLoadFailed => _worksLoadFailed;
  bool get publicArtLoadFailed => _publicArtLoadFailed;
  bool get collectionsLoadFailed => _collectionsLoadFailed;
  bool get eventsLoadFailed => _eventsLoadFailed;
  bool get extendedReadFailed {
    final target = user;
    final eventsWereRequested =
        target?.isArtist == true || target?.isInstitution == true;
    return _postsLoadFailed &&
        _worksLoadFailed &&
        _publicArtLoadFailed &&
        _collectionsLoadFailed &&
        (!eventsWereRequested || _eventsLoadFailed);
  }

  bool get hasExtendedListData =>
      _posts.isNotEmpty ||
      _artistArtworks.isNotEmpty ||
      _documentedArtworks.isNotEmpty ||
      _artistCollections.isNotEmpty ||
      _artistEvents.isNotEmpty;
  bool get extendedReadFailedWithoutData =>
      extendedReadFailed && !hasExtendedListData;
  Object? get error => _error;
  bool get criticalLoadFailedTransiently => _criticalLoadFailedTransiently;
  bool get criticalLoadNotFound => _criticalLoadNotFound;
  List<CommunityPost> get posts => List<CommunityPost>.unmodifiable(_posts);
  bool get postsLoading => _postsLoading;
  bool get loadingMore => _loadingMore;
  bool get isLastPage => !_postsProgress.hasMore;
  String? get postsError => _postsError;
  bool get artistDataLoaded => _artistDataLoaded;
  bool get artistDataLoading => _artistDataLoading;
  List<Map<String, dynamic>> get artistArtworks =>
      List<Map<String, dynamic>>.unmodifiable(_artistArtworks);
  List<Map<String, dynamic>> get documentedArtworks =>
      List<Map<String, dynamic>>.unmodifiable(_documentedArtworks);

  /// Full authored total, or null when the backend did not honour the scope.
  int? get authoredArtworksTotal => _authoredArtworksTotal;

  /// Full documented total, or null when the backend did not honour the scope.
  int? get documentedArtworksTotal => _documentedArtworksTotal;

  List<Map<String, dynamic>> get artistCollections =>
      List<Map<String, dynamic>>.unmodifiable(_artistCollections);
  List<Map<String, dynamic>> get artistEvents =>
      List<Map<String, dynamic>>.unmodifiable(_artistEvents);

  @override
  void dispose() {
    _disposed = true;
    if (_readsFollowState) {
      AccountIdentity.removeListener(_clearFollowStateForViewer);
      AccountIdentity.removeSessionStartListener(_refreshFollowStateForViewer);
      _followOutbox.removeListener(_handleFollowOutboxChanged);
    }
    _postsSession.start();
    super.dispose();
  }

  void _clearFollowStateForViewer() {
    if (_disposed) return;
    _clearPendingFollow();
    _resetFollowOutboxWatch();
    final current = _package;
    if (current != null && current.user.isFollowing) {
      _package = current.copyWith(
        user: current.user.copyWith(isFollowing: false),
      );
      _notifyListenersSafe();
    }
    scheduleMicrotask(_refreshFollowStateForViewer);
  }

  void _refreshFollowStateForViewer() {
    if (!_readsFollowState ||
        _disposed ||
        AccountCacheScope.capture().account.isEmpty ||
        _backendApiService.hasPendingAccountSwitch) {
      return;
    }
    unawaited(refreshFollowStateFromServer());
    unawaited(_restoreQueuedFollow());
  }

  AchievementPreviewDataState get achievementPreviewDataState {
    final critical = _package?.critical;
    if (critical == null || !critical.isComplete) {
      return AchievementPreviewDataState.loading;
    }
    if (critical.achievementsUnavailable) {
      return AchievementPreviewDataState.unavailable;
    }
    if (critical.achievementDefinitions.isNotEmpty ||
        critical.achievementProgress.isEmpty) {
      return AchievementPreviewDataState.ready;
    }
    return AchievementPreviewDataState.fallback;
  }

  Future<PublicEntityLoadOutcome<ProfileCriticalPackage>> _askForCritical({
    required bool forceRefresh,
  }) {
    final resolvedId = _resolvedProfileId;
    return ProfilePackageService.loadPublicProfileCriticalOutcome(
      resolvedId ?? _walletAddress,
      forceRefresh: forceRefresh,
      username: resolvedId == null ? _username : null,
      includeFollowState: _readsFollowState,
    );
  }

  Future<void> load({
    bool forceRefresh = false,
    bool includeExtended = true,
  }) async {
    final epoch = ++_loadEpoch;
    var activeScope = AccountCacheScope.capture();
    _error = null;
    _criticalLoadFailedTransiently = false;
    _criticalLoadNotFound = false;
    if (_package == null) {
      _isLoadingCritical = true;
      _postsLoading = true;
      _notifyListenersSafe();
    }

    if (!forceRefresh) {
      final cached = _initialCriticalPackage ??
          ProfilePackageService.getCachedCriticalPackage(
            _walletAddress,
            allowStale: true,
          );
      if (cached != null && cached.isComplete) {
        applyCritical(
          cached,
          isFollowingOverride: _readsFollowState ? null : false,
        );
        if (_readsFollowState) unawaited(_restoreQueuedFollow());
        if (includeExtended) {
          unawaited(loadExtended(forceRefresh: false));
        }
        unawaited(_refreshCriticalInBackground(
          epoch,
          includeExtended: includeExtended,
        ));
        return;
      }
    }

    try {
      var outcome = !forceRefresh && _initialCriticalPackageFuture != null
          ? await _initialCriticalPackageFuture
          : await _askForCritical(forceRefresh: forceRefresh);
      if (epoch != _loadEpoch || _disposed) return;
      if (!activeScope.isCurrent || _isOvertaken(outcome)) {
        // The page is still open: ask once for the session that is here now.
        activeScope = AccountCacheScope.capture();
        outcome = await _askForCritical(forceRefresh: true);
        if (epoch != _loadEpoch || _disposed) return;
        if (!activeScope.isCurrent || _isOvertaken(outcome)) {
          outcome = ProfilePackageService.overtaken;
        }
      }
      final critical = outcome.valueOrNull;
      if (critical == null || !critical.isComplete) {
        _clearForCriticalMiss(outcome);
        return;
      }
      applyCritical(
        critical,
        isFollowingOverride:
            !_readsFollowState || !activeScope.isCurrent ? false : null,
      );
      if (_readsFollowState && !activeScope.isCurrent) {
        scheduleMicrotask(_refreshFollowStateForViewer);
      }
      if (_readsFollowState) unawaited(_restoreQueuedFollow());
      if (includeExtended) {
        unawaited(loadExtended(forceRefresh: forceRefresh));
      }
    } catch (e) {
      if (epoch != _loadEpoch) return;
      _error = e;
      _isLoadingCritical = false;
      if (_package == null) {
        _postsLoading = false;
        // No answer arrived, so the profile is not reported as missing.
        _criticalLoadFailedTransiently = true;
      }
      _notifyListenersSafe();
    }
  }

  static bool _isOvertaken(Object? outcome) =>
      outcome is PublicEntityTransientFailure<ProfileCriticalPackage> &&
      outcome.overtaken;

  /// False when the loaded profile could not be read again. The page keeps
  /// what it shows and its host says so; only a definite answer clears it.
  Future<bool> refresh() async {
    final epoch = ++_loadEpoch;
    final scope = AccountCacheScope.capture();
    final followRevision = _followStateRevision;
    final followActionRevision = _followActionRevision;
    final targetIdentity = _followIdentity(user);
    var outcome = await _askForCritical(forceRefresh: true);
    if (_isOvertaken(outcome) && epoch == _loadEpoch && !_disposed) {
      outcome = await _askForCritical(forceRefresh: true);
    }
    if (epoch != _loadEpoch || _disposed || !scope.isCurrent) return true;
    final critical = outcome.valueOrNull;
    if (_package != null &&
        outcome is PublicEntityTransientFailure<ProfileCriticalPackage>) {
      return false;
    }
    if (critical == null || !critical.isComplete) {
      _clearForCriticalMiss(outcome);
      return true;
    }
    if (!_applyCriticalPreservingFollowState(
      critical,
      followRevision: followRevision,
      followActionRevision: followActionRevision,
      targetIdentity: targetIdentity,
    )) {
      return true;
    }
    await loadExtended(forceRefresh: true);
    if (_readsFollowState) await _reconcilePendingFollow();
    return true;
  }

  bool _applyCriticalPreservingFollowState(
    ProfileCriticalPackage critical, {
    required int followRevision,
    required int followActionRevision,
    required String targetIdentity,
  }) {
    final current = user;
    if (current != null && !WalletUtils.equals(current.id, critical.user.id)) {
      return false;
    }
    if (targetIdentity.isNotEmpty &&
        (_followIdentity(current) != targetIdentity ||
            _followIdentity(critical.user) != targetIdentity)) {
      return false;
    }

    final preserveFollowState = followRevision != _followStateRevision ||
        _pendingFollowMutation != null;
    final keepPeople = followActionRevision != _followActionRevision;
    applyCritical(
      critical,
      isFollowingOverride: _readsFollowState ? null : false,
    );
    if (_readsFollowState && preserveFollowState && current != null) {
      patchUser((latest) => latest.copyWith(
            isFollowing: current.isFollowing,
            followersCount: keepPeople ? current.followersCount : null,
            followingCount: keepPeople ? current.followingCount : null,
          ));
    }
    return true;
  }

  Future<void> loadExtended({bool forceRefresh = false}) async {
    final epoch = ++_extendedLoadEpoch;
    final scope = AccountCacheScope.capture();
    final currentUser = user;
    final profileIdentity = _extendedProfileIdentity(currentUser);
    final wallet = currentUser?.id ?? _walletAddress;
    if (wallet.trim().isEmpty) return;

    final cached = !forceRefresh
        ? ProfilePackageService.getCachedExtendedPackage(
            wallet,
            allowStale: true,
          )
        : null;
    if (cached != null) {
      applyExtended(cached);
      return;
    }

    _isLoadingExtended = true;
    _artistDataLoading = true;
    _postsLoading = true;
    _postsError = null;
    _notifyListenersSafe();

    try {
      final extended = !forceRefresh && _initialExtendedPackageFuture != null
          ? await _initialExtendedPackageFuture
          : await ProfilePackageService.loadPublicProfileExtendedPackage(
              wallet,
              forceRefresh: forceRefresh,
              includePosts: true,
              includeShowcase: true,
              user: currentUser,
            );
      if (epoch != _extendedLoadEpoch ||
          _disposed ||
          profileIdentity != _extendedProfileIdentity(user)) {
        return;
      }
      if (!scope.isCurrent) {
        // Read for the former viewer: this one gets a read of their own.
        await loadExtended(forceRefresh: true);
        return;
      }
      if (extended != null) {
        applyExtended(extended);
      } else {
        _markExtendedReadFailed();
        _notifyListenersSafe();
      }
    } catch (e) {
      if (epoch != _extendedLoadEpoch ||
          _disposed ||
          profileIdentity != _extendedProfileIdentity(user)) {
        return;
      }
      if (!scope.isCurrent) {
        // Read for the former viewer: this one gets a read of their own.
        await loadExtended(forceRefresh: true);
        return;
      }
      _error = e;
      _markExtendedReadFailed();
      _notifyListenersSafe();
    }
  }

  void _markExtendedReadFailed() {
    _isLoadingExtended = false;
    _artistDataLoaded = true;
    _artistDataLoading = false;
    _postsLoading = false;
    _postsLoadFailed = true;
    _worksLoadFailed = true;
    _publicArtLoadFailed = true;
    _collectionsLoadFailed = true;
    _eventsLoadFailed = true;
  }

  void _resetPostsForProfileChange() {
    _livePostScopeRevision++;
    _livePostIds.clear();
    _postsSession.start();
    _loadPostsRequest = null;
    _loadMorePostsRequest = null;
    _posts = <CommunityPost>[];
    _postsLoading = false;
    _currentPage = 1;
    _postsProgress = const PageProgress();
    _fetchedPostIds.clear();
    _loadingMore = false;
    _postsError = null;
  }

  /// Drops rows and invalidates every in-flight page before the current
  /// account reads this profile's public or owner-visible posts.
  void resetPostsForViewerChange({required bool publicOnly}) {
    _resetPostsForProfileChange();
    publicPostsOnly = publicOnly;
    _postsLoadFailed = false;
    _postsReadSucceeded = false;
    _notifyListenersSafe();
  }

  void applyCritical(
    ProfileCriticalPackage critical, {
    bool? isFollowingOverride,
  }) {
    _resolvedProfileId = critical.user.stableProfileKey;
    final current = _package;
    final previousAuthor = _postsAuthorKey;
    final nextUser = isFollowingOverride == null
        ? critical.user
        : critical.user.copyWith(isFollowing: isFollowingOverride);
    final profileChanged = current != null &&
        _extendedProfileIdentity(current.user) !=
            _extendedProfileIdentity(nextUser);
    final nextPackage = ProfilePackage.fromParts(
      critical: critical,
      extended: profileChanged ? null : current?.extended,
    );
    _package = isFollowingOverride == null
        ? nextPackage
        : nextPackage.copyWith(
            user: nextPackage.user.copyWith(
              isFollowing: isFollowingOverride,
            ),
          );
    _followCounterRevision++;
    if (profileChanged) {
      _extendedLoadEpoch++;
      _resetExtendedStateForProfileChange();
    } else if (current != null && previousAuthor != _postsAuthorKey) {
      _resetPostsForProfileChange();
    }
    _isLoadingCritical = false;
    _error = null;
    _criticalLoadFailedTransiently = false;
    _criticalLoadNotFound = false;
    _publicStreetArtAddedCount = critical.publicStats['publicStreetArtAdded'] ??
        _publicStreetArtAddedCount;
    _notifyListenersSafe();
  }

  void applyExtended(ProfileExtendedPackage extended) {
    final critical = _package?.critical;
    if (critical == null) {
      // A failed critical load leaves nothing to attach the extended data to.
      // Clear the loading flags here, or the artwork, collection and post
      // sections spin forever.
      _isLoadingExtended = false;
      _artistDataLoading = false;
      _postsLoading = false;
      _notifyListenersSafe();
      return;
    }
    final previous = _package?.extended;
    final resolved = ProfileExtendedPackage(
      initialPosts: extended.postsUnavailable || extended.initialPosts == null
          ? previous?.initialPosts
          : extended.initialPosts,
      postsUnavailable: extended.postsUnavailable,
      artistArtworks: extended.authoredArtworksUnavailable
          ? previous?.artistArtworks ?? extended.artistArtworks
          : extended.artistArtworks,
      documentedArtworks: extended.documentedArtworksUnavailable
          ? previous?.documentedArtworks ?? extended.documentedArtworks
          : extended.documentedArtworks,
      authoredArtworksTotal: extended.authoredArtworksUnavailable
          ? previous?.authoredArtworksTotal ?? extended.authoredArtworksTotal
          : extended.authoredArtworksTotal,
      documentedArtworksTotal: extended.documentedArtworksUnavailable
          ? previous?.documentedArtworksTotal ??
              extended.documentedArtworksTotal
          : extended.documentedArtworksTotal,
      authoredArtworksUnavailable: extended.authoredArtworksUnavailable,
      documentedArtworksUnavailable: extended.documentedArtworksUnavailable,
      artistCollections: extended.collectionsUnavailable
          ? previous?.artistCollections ?? extended.artistCollections
          : extended.artistCollections,
      collectionsUnavailable: extended.collectionsUnavailable,
      artistEvents: extended.eventsUnavailable
          ? previous?.artistEvents ?? extended.artistEvents
          : extended.artistEvents,
      eventsUnavailable: extended.eventsUnavailable,
      fetchedAt: extended.fetchedAt,
    );
    _package = ProfilePackage.fromParts(critical: critical, extended: resolved);
    _hydrateExtendedState(resolved);
    _isLoadingExtended = false;
    _notifyListenersSafe();
  }

  void patchUser(User Function(User current) patch) {
    final current = _package;
    if (current == null) return;
    final nextUser = patch(current.user);
    if (nextUser.followersCount != current.user.followersCount) {
      _followCounterRevision++;
    }
    _package = current.copyWith(
      critical: current.critical.patched(user: nextUser),
    );
    UserService.setUsersInCache([nextUser]);
    final shown = current.user;
    ProfilePackageMutationTracker.userPatched(
      wallet: nextUser.id,
      // The cache may hold newer counts than the page: it gets those changed.
      patch: (cached) => nextUser.copyWith(
        postsCount:
            nextUser.postsCount == shown.postsCount ? cached.postsCount : null,
        followersCount: nextUser.followersCount == shown.followersCount
            ? cached.followersCount
            : null,
        followingCount: nextUser.followingCount == shown.followingCount
            ? cached.followingCount
            : null,
      ),
    );
    _notifyListenersSafe();
  }

  void patchStats(Map<String, int> patch, {int? sessionEpoch}) {
    if (patch.isEmpty) return;
    final current = _package;
    if (current == null) return;
    if (patch.containsKey('followers')) _followCounterRevision++;
    _package = current.copyWith(
      critical: current.critical.patched(stats: patch),
    );
    final nextUser = _package!.user;
    _publicStreetArtAddedCount =
        patch['publicStreetArtAdded'] ?? _publicStreetArtAddedCount;
    ProfilePackageMutationTracker.publicStatsChanged(
      wallet: nextUser.id,
      patch: patch,
    );
    UserService.setUsersInCache([nextUser], sessionEpoch: sessionEpoch);
    _notifyListenersSafe();
  }

  bool matchesSettledFollowTarget(String targetId, User profile) {
    final settledTarget = targetId.trim();
    final candidates = <String?>[profile.followTargetId, profile.id];
    return candidates.any((candidate) {
      final value = candidate?.trim() ?? '';
      return value.isNotEmpty &&
          (value == settledTarget || WalletUtils.equals(value, settledTarget));
    });
  }

  Future<void> loadStats({
    StatsProvider? statsProvider,
    bool skipFollowersOverwrite = false,
    bool forceRefresh = false,
  }) async {
    final currentUser = user;
    if (currentUser == null || statsProvider == null) return;
    final scope = AccountCacheScope.capture();
    final sessionEpoch = BackendApiService().authSessionEpoch;
    final loadEpoch = _loadEpoch;
    final followActionRevision = _followActionRevision;
    final targetIdentity = _followIdentity(currentUser);
    bool isCurrentRead() =>
        !_disposed &&
        scope.isCurrent &&
        sessionEpoch == BackendApiService().authSessionEpoch &&
        loadEpoch == _loadEpoch &&
        _followIdentity(user) == targetIdentity;
    try {
      final snapshot = await statsProvider.ensureSnapshot(
        entityType: 'user',
        entityId: currentUser.id,
        metrics: const <String>[
          'posts',
          'followers',
          'following',
          'publicStreetArtAdded',
        ],
        scope: 'public',
        forceRefresh: forceRefresh,
      );
      if (!isCurrentRead()) return;
      // Separate request: a backend without the authorship contract rejects
      // unknown metrics, which must not cost the counters above.
      final authorship = await statsProvider.ensureSnapshot(
        entityType: 'user',
        entityId: currentUser.id,
        metrics: const <String>['authoredArtworks', 'documentedArtworks'],
        scope: 'public',
        forceRefresh: forceRefresh,
      );
      if (!isCurrentRead()) return;
      final counters = <String, int>{
        ...?snapshot?.counters,
        ...?authorship?.counters,
      };
      final patch = <String, int>{};
      if (counters.containsKey('posts')) {
        patch['posts'] = counters['posts'] ?? 0;
      }
      // A follow settled meanwhile has newer people counts than this read.
      final keepPeople = skipFollowersOverwrite ||
          followActionRevision != _followActionRevision;
      if (!keepPeople && counters.containsKey('followers')) {
        patch['followers'] = counters['followers'] ?? 0;
      }
      if (!keepPeople && counters.containsKey('following')) {
        patch['following'] = counters['following'] ?? 0;
      }
      if (counters.containsKey('publicStreetArtAdded')) {
        patch['publicStreetArtAdded'] = counters['publicStreetArtAdded'] ?? 0;
      }
      if (counters.containsKey('authoredArtworks')) {
        patch['authoredArtworks'] = counters['authoredArtworks'] ?? 0;
      }
      if (counters.containsKey('documentedArtworks')) {
        patch['documentedArtworks'] = counters['documentedArtworks'] ?? 0;
      }
      patchStats(patch, sessionEpoch: sessionEpoch);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageController.loadStats: $e');
      }
    }
  }

  Future<void> loadPosts({
    SavedItemsProvider? savedItemsProvider,
    CommunityInteractionsProvider? interactionsProvider,
    String? errorMessage,
  }) {
    final currentUser = user;
    if (!_canReadPosts) return Future<void>.value();
    final running = _loadPostsRequest;
    if (running != null) return running;
    final session = _postsSession.start();
    _loadMorePostsRequest = null;
    _pendingPostsSavedItemsProvider = null;
    _pendingPostsInteractionsProvider = null;
    _pendingPostsErrorMessage = null;
    _postsLoading = true;
    _loadingMore = false;
    _postsError = null;
    _currentPage = 1;
    _postsProgress = const PageProgress();
    _fetchedPostIds.clear();
    _notifyListenersSafe();

    late final Future<void> request;
    request = _fetchPosts(
      currentUser: currentUser,
      session: session,
      savedItemsProvider: savedItemsProvider,
      interactionsProvider: interactionsProvider,
      errorMessage: errorMessage,
    ).then((_) async {
      if (identical(_loadPostsRequest, request)) _loadPostsRequest = null;
      if (!_postsSession.isCurrent(session)) return;
      final pendingLoadMore = _postsSession.takePendingLoadMore();
      final pendingSavedItemsProvider = _pendingPostsSavedItemsProvider;
      final pendingInteractionsProvider = _pendingPostsInteractionsProvider;
      final pendingErrorMessage = _pendingPostsErrorMessage;
      _pendingPostsSavedItemsProvider = null;
      _pendingPostsInteractionsProvider = null;
      _pendingPostsErrorMessage = null;
      if (pendingLoadMore && _postsError == null && !isLastPage) {
        await loadMorePosts(
          savedItemsProvider: pendingSavedItemsProvider ?? savedItemsProvider,
          interactionsProvider:
              pendingInteractionsProvider ?? interactionsProvider,
          errorMessage: pendingErrorMessage,
        );
      }
    });
    _loadPostsRequest = request;
    return request;
  }

  Future<void> _fetchPosts({
    required User? currentUser,
    required int session,
    SavedItemsProvider? savedItemsProvider,
    CommunityInteractionsProvider? interactionsProvider,
    String? errorMessage,
  }) async {
    try {
      const pageSize = _postsPageSize;
      final author = _postsAuthorKey;
      var rawPageCount = -1;
      final fetched = !author.isScoped
          ? const <CommunityPost>[]
          : await _backendApiService.getCommunityPosts(
              page: _currentPage,
              limit: pageSize,
              authorWallet: author.authorWallet,
              authorUserId: author.authorUserId,
              publicOnly: publicPostsOnly,
              onRawPageCount: (count) => rawPageCount = count,
            );
      if (!_postsSession.isCurrent(session)) return;
      final posts = _ownPostsOnly(fetched, author: author);
      final uniquePosts = _uniquePosts(posts);
      await _hydratePostInteractions(
        uniquePosts,
        savedItemsProvider: savedItemsProvider,
        interactionsProvider: interactionsProvider,
      );
      if (!_postsSession.isCurrent(session)) return;
      final newFetchedCount = _recordFetchedPosts(fetched);
      _posts = _preserveLivePosts(uniquePosts);
      _postsLoading = false;
      _postsLoadFailed = false;
      _postsReadSucceeded = true;
      _postsProgress = _postsProgress.afterPage(
        returnedCount: rawPageCount < 0 ? fetched.length : rawPageCount,
        newItemCount: newFetchedCount,
        droppedCount: rawPageCount < 0 ? 0 : rawPageCount - fetched.length,
        pageSize: pageSize,
        shortPageEndsList: false,
      );
      _postsError = null;
      // The page length is not the total: counts come from the stats endpoint.
      if (currentUser != null) {
        ProfilePackageMutationTracker.postsPatched(
          wallet: currentUser.id,
          posts: _posts,
        );
      }
      _notifyListenersSafe();
    } catch (e) {
      if (!_postsSession.isCurrent(session)) return;
      if (kDebugMode) {
        debugPrint('ProfilePackageController.loadPosts: $e');
      }
      _postsLoading = false;
      _postsLoadFailed = true;
      _postsError = errorMessage ?? e.toString();
      _notifyListenersSafe();
    }
  }

  Future<void> loadMorePosts({
    SavedItemsProvider? savedItemsProvider,
    CommunityInteractionsProvider? interactionsProvider,
    String? errorMessage,
  }) {
    final currentUser = user;
    if (!_canReadPosts || isLastPage) {
      return Future<void>.value();
    }
    if (_postsLoading || _loadPostsRequest != null) {
      _postsSession.markLoadMorePending();
      _pendingPostsSavedItemsProvider = savedItemsProvider;
      _pendingPostsInteractionsProvider = interactionsProvider;
      _pendingPostsErrorMessage = errorMessage;
      return Future<void>.value();
    }
    final running = _loadMorePostsRequest;
    if (running != null) return running;
    final session = _postsSession.current;
    final targetPage = _currentPage + 1;
    _loadingMore = true;
    _postsError = null;
    _notifyListenersSafe();

    late final Future<void> request;
    request = _fetchMorePosts(
      currentUser: currentUser,
      targetPage: targetPage,
      session: session,
      savedItemsProvider: savedItemsProvider,
      interactionsProvider: interactionsProvider,
      errorMessage: errorMessage,
    ).whenComplete(() {
      if (identical(_loadMorePostsRequest, request)) {
        _loadMorePostsRequest = null;
      }
    });
    _loadMorePostsRequest = request;
    return request;
  }

  Future<void> _fetchMorePosts({
    required User? currentUser,
    required int targetPage,
    required int session,
    SavedItemsProvider? savedItemsProvider,
    CommunityInteractionsProvider? interactionsProvider,
    String? errorMessage,
  }) async {
    try {
      const pageSize = _postsPageSize;
      final author = _postsAuthorKey;
      var rawPageCount = -1;
      final fetched = !author.isScoped
          ? const <CommunityPost>[]
          : await _backendApiService.getCommunityPosts(
              page: targetPage,
              limit: pageSize,
              authorWallet: author.authorWallet,
              authorUserId: author.authorUserId,
              publicOnly: publicPostsOnly,
              onRawPageCount: (count) => rawPageCount = count,
            );
      if (!_postsSession.isCurrent(session)) return;
      final more = _ownPostsOnly(fetched, author: author);
      final visibleIds = _posts.map((post) => post.id).toSet();
      final uniqueMore = more
          .where((post) => post.id.isNotEmpty && visibleIds.add(post.id))
          .toList(growable: false);
      await _hydratePostInteractions(
        uniqueMore,
        savedItemsProvider: savedItemsProvider,
        interactionsProvider: interactionsProvider,
      );
      if (!_postsSession.isCurrent(session)) return;
      final recordedFetchedCount = _recordFetchedPosts(fetched);
      // A new list: the one in hand may be fixed-length or unmodifiable.
      final currentIds = _posts.map((post) => post.id).toSet();
      _posts = <CommunityPost>[
        ..._posts,
        ...uniqueMore.where((post) => currentIds.add(post.id)),
      ];
      _currentPage = targetPage;
      _postsProgress = _postsProgress.afterPage(
        returnedCount: rawPageCount < 0 ? fetched.length : rawPageCount,
        newItemCount: recordedFetchedCount,
        droppedCount: rawPageCount < 0 ? 0 : rawPageCount - fetched.length,
        pageSize: pageSize,
        shortPageEndsList: false,
      );
      if (currentUser != null) {
        ProfilePackageMutationTracker.postsPatched(
          wallet: currentUser.id,
          posts: _posts,
        );
      }
      _notifyListenersSafe();
    } catch (e) {
      if (!_postsSession.isCurrent(session)) return;
      if (kDebugMode) {
        debugPrint('ProfilePackageController.loadMorePosts: $e');
      }
      _postsError = errorMessage ?? e.toString();
    } finally {
      if (_postsSession.isCurrent(session)) {
        _loadingMore = false;
        _notifyListenersSafe();
      }
    }
  }

  Future<void> refreshPostInteractions({
    SavedItemsProvider? savedItemsProvider,
    CommunityInteractionsProvider? interactionsProvider,
  }) async {
    if (_posts.isEmpty) return;
    await _hydratePostInteractions(
      _posts,
      savedItemsProvider: savedItemsProvider,
      interactionsProvider: interactionsProvider,
      refresh: true,
    );
    _notifyListenersSafe();
  }

  int _recordFetchedPosts(List<CommunityPost> fetched) {
    var newCount = 0;
    for (final post in fetched) {
      if (post.id.trim().isNotEmpty && _fetchedPostIds.add(post.id)) {
        newCount++;
      }
    }
    return newCount;
  }

  List<CommunityPost> _preserveLivePosts(List<CommunityPost> fetched) {
    final fetchedIds = fetched.map((post) => post.id).toSet();
    final live = _posts.where(
      (post) => _livePostIds.contains(post.id) && !fetchedIds.contains(post.id),
    );
    _livePostIds.removeAll(fetchedIds);
    return _uniquePosts(<CommunityPost>[...live, ...fetched]);
  }

  List<CommunityPost> _uniquePosts(List<CommunityPost> posts) {
    final ids = <String>{};
    return posts
        .where((post) => post.id.isNotEmpty && ids.add(post.id))
        .toList(growable: false);
  }

  Future<void> handleIncomingPostData(Map<String, dynamic> data) async {
    final currentUser = user;
    if (currentUser == null) return;
    final incomingAuthor =
        (data['walletAddress'] ?? data['author'] ?? data['authorWallet'])
            ?.toString();
    if (incomingAuthor == null ||
        !WalletUtils.equals(incomingAuthor, currentUser.id)) {
      return;
    }
    final id = (data['id'] ?? data['postId'] ?? data['post_id'])?.toString();
    if (id == null || id.trim().isEmpty) return;
    if (_posts.any((post) => post.id == id)) return;

    final scope = AccountCacheScope.capture();
    final sessionEpoch = BackendApiService().authSessionEpoch;
    final profileIdentity = _extendedProfileIdentity(currentUser);
    final scopeRevision = _livePostScopeRevision;
    try {
      final post = await BackendApiService().getCommunityPostById(id);
      // Closing the page, or another person taking it over, ends the session.
      if (_disposed ||
          !scope.isCurrent ||
          sessionEpoch != BackendApiService().authSessionEpoch ||
          scopeRevision != _livePostScopeRevision ||
          profileIdentity != _extendedProfileIdentity(user) ||
          _posts.any((other) => other.id == id)) {
        return;
      }
      // A new list: the one in hand may be fixed-length.
      _livePostIds.add(id);
      _posts = <CommunityPost>[post, ..._posts];
      patchStats(
        <String, int>{'posts': user!.postsCount + 1},
        sessionEpoch: sessionEpoch,
      );
      ProfilePackageMutationTracker.postsPatched(
        wallet: currentUser.id,
        posts: _posts,
      );
      _notifyListenersSafe();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageController.handleIncomingPostData: $e');
      }
    }
  }

  Future<UserFollowMutationResult?> toggleFollow() {
    if (!_readsFollowState) {
      return Future<UserFollowMutationResult?>.value();
    }
    final target = user;
    if (target == null) return Future<UserFollowMutationResult?>.value();
    final targetIdentity = _followIdentity(target);
    final scope = AccountCacheScope.capture();
    final pendingFollow = _pendingFollowMutation;
    if (pendingFollow != null) {
      if (_pendingFollowScope?.isCurrent == true &&
          _pendingFollowIdentity == targetIdentity) {
        return Future<UserFollowMutationResult?>.value(pendingFollow);
      }
      _clearPendingFollow();
    }

    final key = (account: scope.account, target: targetIdentity);
    final active = _activeFollowOperations[key];
    if (active != null && active.scope.isCurrent) return active.future;

    // Reserve the account/target pair before invoking any callback or awaiting
    // authentication, mutation, or status reconciliation.
    final completer = Completer<UserFollowMutationResult?>();
    final operation = completer.future;
    _activeFollowOperations[key] = (scope: scope, future: operation);
    unawaited(_completeFollowOperation(
      key: key,
      target: target,
      targetIdentity: targetIdentity,
      scope: scope,
      completer: completer,
      operation: operation,
    ));
    return operation;
  }

  Future<void> _completeFollowOperation({
    required ({String account, String target}) key,
    required User target,
    required String targetIdentity,
    required AccountCacheScope scope,
    required Completer<UserFollowMutationResult?> completer,
    required Future<UserFollowMutationResult?> operation,
  }) async {
    try {
      completer.complete(await _performFollowToggle(
        target,
        targetIdentity: targetIdentity,
        scope: scope,
      ));
    } catch (error, stackTrace) {
      completer.completeError(error, stackTrace);
    } finally {
      if (identical(_activeFollowOperations[key]?.future, operation)) {
        _activeFollowOperations.remove(key);
      }
      if (_pendingFollowMutation == null &&
          _followOutboxWatchedScope == scope &&
          _followOutboxWatchedTargetId == _followActionTarget(target)) {
        _resetFollowOutboxWatch();
      }
    }
  }

  Future<UserFollowMutationResult?> _performFollowToggle(
    User target, {
    required String targetIdentity,
    required AccountCacheScope scope,
  }) async {
    _followStateRevision++;
    _followActionRevision++;
    final followCounterRevision = _followCounterRevision;
    final requestedIsFollowing = !target.isFollowing;
    final actionTargetId = _followActionTarget(target);
    _followOutboxWatchedTargetId = actionTargetId;
    _followOutboxWatchedScope = scope;
    _followOutboxSawQueuedTarget = false;
    bool isCurrent() =>
        !_disposed &&
        scope.isCurrent &&
        _followIdentity(user) == targetIdentity;

    late UserFollowMutationResult mutation;
    var didReconcile = false;
    try {
      mutation = _followMutation != null
          ? await _followMutation(target, requestedIsFollowing)
          : await _performFollowMutation(
              target,
              requestedIsFollowing,
              scope: scope,
            );
    } catch (error) {
      if (!isCurrent()) return null;
      if (kDebugMode) {
        debugPrint('ProfilePackageController.toggleFollow: $error');
      }
      final confirmed = await _resolveFollowState(target);
      if (!isCurrent()) return null;
      didReconcile = true;
      if (confirmed == null) rethrow;
      mutation = _followResult(
        target: target,
        shouldFollow: requestedIsFollowing,
        confirmed: confirmed,
      );
    }

    if (!didReconcile && !mutation.pending && !mutation.hasCanonicalCounters) {
      final confirmed = await _resolveFollowState(target);
      if (!isCurrent()) return null;
      if (confirmed != null) {
        mutation = _followResult(
          target: target,
          shouldFollow: requestedIsFollowing,
          confirmed: confirmed,
          previous: mutation,
        );
      } else if (!mutation.pending) {
        mutation = _pendingFollowResult(
          mutation,
          requestedIsFollowing,
        );
      }
    }

    if (!isCurrent()) return null;
    if (mutation.pending) {
      try {
        final queued = await hasQueuedFollow(actionTargetId);
        if (!isCurrent()) return null;
        if (queued) _followOutboxSawQueuedTarget = true;
      } catch (error) {
        if (kDebugMode) {
          debugPrint('ProfilePackageController.followOutboxChanged: $error');
        }
      }
      if (!isCurrent()) return null;
    }
    if (!mutation.pending) {
      _followStateRevision++;
      _followActionRevision++;
      _patchFollowResult(mutation);
    } else {
      // Reconcile on a later outbox change or explicit refresh. An immediate
      // status read can race the outbox enqueue and mistake pending for failure.
      _pendingFollowMutation = mutation;
      _pendingFollowTargetId = actionTargetId;
      _pendingFollowIdentity = targetIdentity;
      _pendingFollowScope = scope;
      _pendingFollowCountRevision = followCounterRevision;
      _notifyListenersSafe();
      // The queue may have drained before the first status read, before this
      // pending state was installed. Re-read it now that reconciliation has a
      // pending record to update. A still-queued or unreadable queue remains
      // pending; only a readable empty queue proceeds to server status.
      scheduleMicrotask(() => unawaited(_reconcilePendingFollow()));
    }
    return mutation;
  }

  Future<bool?> reconcileFollowState() async {
    if (!_readsFollowState) return false;
    if (_pendingFollowMutation != null) {
      return _reconcilePendingFollow();
    }
    final target = user;
    if (target == null) return null;
    final scope = AccountCacheScope.capture();
    final epoch = _loadEpoch;
    final followRevision = _followStateRevision;
    final targetIdentity = _followIdentity(target);
    final confirmed = await _resolveFollowState(target);
    if (_disposed ||
        !scope.isCurrent ||
        epoch != _loadEpoch ||
        followRevision != _followStateRevision ||
        _followIdentity(user) != targetIdentity) {
      return null;
    }
    if (confirmed != null) {
      _followStateRevision++;
      patchUser((latest) => latest.copyWith(isFollowing: confirmed));
    }
    return confirmed;
  }

  Future<void> refreshFollowStateFromServer() async {
    if (!_readsFollowState) return;
    await reconcileFollowState();
  }

  String _followActionTarget(User target) =>
      UserService.accountIdOrNull(target.userId) ??
      (target.followTargetId ?? target.id).trim();

  void _handleFollowOutboxChanged() {
    if (_disposed) return;
    final targetId = _pendingFollowTargetId ?? _followOutboxWatchedTargetId;
    final scope = _pendingFollowScope ?? _followOutboxWatchedScope;
    if (targetId == null || scope == null || !scope.isCurrent) return;
    _pendingFollowOutboxObservations++;
    if (_observingFollowOutbox) return;
    unawaited(_observeFollowOutboxChanges(targetId, scope));
  }

  Future<void> _observeFollowOutboxChanges(
    String targetId,
    AccountCacheScope scope,
  ) async {
    _observingFollowOutbox = true;
    try {
      while (_pendingFollowOutboxObservations > 0) {
        _pendingFollowOutboxObservations--;
        if (_disposed ||
            !scope.isCurrent ||
            (targetId != _pendingFollowTargetId &&
                targetId != _followOutboxWatchedTargetId)) {
          return;
        }
        final queued = await hasQueuedFollow(targetId);
        if (_disposed ||
            !scope.isCurrent ||
            (targetId != _pendingFollowTargetId &&
                targetId != _followOutboxWatchedTargetId)) {
          return;
        }
        if (queued) {
          _followOutboxSawQueuedTarget = true;
        } else if (_followOutboxSawQueuedTarget) {
          _followOutboxSawQueuedTarget = false;
          if (_pendingFollowMutation != null &&
              targetId == _pendingFollowTargetId) {
            unawaited(_reconcilePendingFollow());
          }
        }
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint('ProfilePackageController.followOutboxChanged: $error');
      }
    } finally {
      _observingFollowOutbox = false;
      if (_pendingFollowOutboxObservations > 0 && !_disposed) {
        final nextTargetId =
            _pendingFollowTargetId ?? _followOutboxWatchedTargetId;
        final nextScope = _pendingFollowScope ?? _followOutboxWatchedScope;
        if (nextTargetId != null && nextScope != null && nextScope.isCurrent) {
          unawaited(_observeFollowOutboxChanges(nextTargetId, nextScope));
        }
      }
    }
  }

  /// A follow left waiting by an earlier visit is still waiting when the
  /// profile opens again: show it as pending instead of offering a second one.
  Future<void> _restoreQueuedFollow() async {
    final target = user;
    if (!_readsFollowState ||
        _disposed ||
        target == null ||
        _pendingFollowMutation != null) {
      return;
    }
    final scope = AccountCacheScope.capture();
    final identity = _followIdentity(target);
    final targetId = _followActionTarget(target);
    final bool queued;
    try {
      queued = await hasQueuedFollow(targetId);
    } catch (_) {
      return;
    }
    if (!queued ||
        _disposed ||
        !scope.isCurrent ||
        _pendingFollowMutation != null ||
        _activeFollowOperations.values
            .any((operation) => operation.scope.isCurrent) ||
        _followIdentity(user) != identity) {
      return;
    }
    final isFollowing = user?.isFollowing ?? false;
    _pendingFollowMutation = UserFollowMutationResult(
      isFollowing: isFollowing,
      targetWallet: targetId,
      pending: true,
      requestedIsFollowing: !isFollowing,
    );
    _pendingFollowTargetId = targetId;
    _pendingFollowIdentity = identity;
    _pendingFollowScope = scope;
    _pendingFollowCountRevision = _followCounterRevision;
    _followOutboxSawQueuedTarget = true;
    _notifyListenersSafe();
    // The queue may have been sent between the read and this line.
    _handleFollowOutboxChanged();
  }

  Future<bool?> _reconcilePendingFollow() async {
    if (_disposed) return null;
    if (_pendingFollowReconcileInFlight) {
      _pendingFollowReconcileRequested = true;
      return null;
    }
    final pending = _pendingFollowMutation;
    final target = user;
    final targetId = _pendingFollowTargetId;
    final scope = _pendingFollowScope;
    if (pending == null ||
        target == null ||
        targetId == null ||
        scope == null) {
      return null;
    }
    if (!scope.isCurrent || _pendingFollowIdentity != _followIdentity(target)) {
      _clearPendingFollow();
      return null;
    }

    _pendingFollowReconcileInFlight = true;
    try {
      final bool queued;
      try {
        queued = await hasQueuedFollow(targetId);
      } catch (error) {
        if (kDebugMode) {
          debugPrint('ProfilePackageController.followOutboxChanged: $error');
        }
        return null;
      }
      if (_disposed ||
          !scope.isCurrent ||
          _pendingFollowMutation != pending ||
          _pendingFollowIdentity != _followIdentity(user)) {
        return null;
      }
      if (queued) {
        _followOutboxSawQueuedTarget = true;
        return null;
      }
      final confirmed = await _resolveFollowState(target);
      if (_disposed ||
          !scope.isCurrent ||
          _pendingFollowMutation != pending ||
          _pendingFollowIdentity != _followIdentity(user)) {
        return null;
      }
      // An unknown status is not success. It stays waiting, and an explicit
      // refresh reads it again.
      if (confirmed == null) return null;
      final shouldAdjustFollowerCount =
          _pendingFollowCountRevision == _followCounterRevision;
      int? settledFollowersCount;
      if (!shouldAdjustFollowerCount) {
        final countRevision = _followCounterRevision;
        try {
          final snapshot = await _backendApiService.getStatsSnapshot(
            entityType: 'user',
            entityId: target.messagingWallet ?? target.userId ?? target.id,
            metrics: const <String>['followers'],
            scope: 'public',
          );
          if (_disposed ||
              !scope.isCurrent ||
              _pendingFollowMutation != pending ||
              _pendingFollowIdentity != _followIdentity(user) ||
              countRevision != _followCounterRevision) {
            return null;
          }
          settledFollowersCount =
              StatsSnapshot.fromJson(snapshot).countFor('followers');
        } catch (error) {
          if (kDebugMode) {
            debugPrint('ProfilePackageController.followCountRead: $error');
          }
          return null;
        }
        if (settledFollowersCount == null) return null;
      }
      _clearPendingFollow(notify: false);
      _followStateRevision++;
      _followActionRevision++;
      final currentUser = user;
      if (currentUser == null) {
        _notifyListenersSafe();
      } else {
        patchUser((latest) => latest.copyWith(
              isFollowing: confirmed,
              followersCount: shouldAdjustFollowerCount
                  ? currentUser.isFollowing == confirmed
                      ? currentUser.followersCount
                      : confirmed
                          ? currentUser.followersCount + 1
                          : currentUser.followersCount > 0
                              ? currentUser.followersCount - 1
                              : 0
                  : settledFollowersCount,
            ));
      }
      return confirmed;
    } finally {
      _pendingFollowReconcileInFlight = false;
      final retryRequested = _pendingFollowReconcileRequested &&
          !_disposed &&
          _pendingFollowMutation != null;
      _pendingFollowReconcileRequested = false;
      if (retryRequested) {
        scheduleMicrotask(() => unawaited(_reconcilePendingFollow()));
      }
    }
  }

  void _clearPendingFollow({bool notify = true}) {
    if (_pendingFollowMutation == null) return;
    _pendingFollowMutation = null;
    _pendingFollowTargetId = null;
    _pendingFollowIdentity = '';
    _pendingFollowScope = null;
    _pendingFollowCountRevision = null;
    _pendingFollowReconcileRequested = false;
    _resetFollowOutboxWatch();
    if (notify) _notifyListenersSafe();
  }

  void _resetFollowOutboxWatch() {
    _followOutboxWatchedTargetId = null;
    _followOutboxWatchedScope = null;
    _followOutboxSawQueuedTarget = false;
    _pendingFollowOutboxObservations = 0;
  }

  Future<UserFollowMutationResult> _performFollowMutation(
    User target,
    bool shouldFollow, {
    AccountCacheScope? scope,
  }) {
    final accountId = target.userId?.trim();
    if (accountId != null && accountId.isNotEmpty) {
      return UserService.setFollowStateByUserId(
        accountId,
        shouldFollow: shouldFollow,
        scope: scope,
      );
    }
    return UserService.setFollowState(
      target.followTargetId ?? target.id,
      shouldFollow: shouldFollow,
      displayName: target.name,
      username: target.username,
      avatarUrl: target.profileImageUrl,
      scope: scope,
    );
  }

  Future<bool?> _resolveFollowState(User target) async {
    try {
      if (_followStateResolver != null) {
        return await _followStateResolver(target);
      }
      final accountId = target.userId?.trim();
      if (accountId != null && accountId.isNotEmpty) {
        return UserService.fetchAuthoritativeFollowStateByUserId(accountId);
      }
      return UserService.fetchAuthoritativeFollowState(
        target.followTargetId ?? target.id,
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('ProfilePackageController.reconcileFollowState: $error');
      }
      return null;
    }
  }

  void _patchFollowResult(UserFollowMutationResult mutation) {
    patchUser((latest) => latest.copyWith(
          isFollowing: mutation.isFollowing,
          followersCount: mutation.followersCount ?? latest.followersCount,
          followingCount: mutation.followingCount ?? latest.followingCount,
        ));
  }

  static UserFollowMutationResult _followResult({
    required User target,
    required bool shouldFollow,
    required bool confirmed,
    UserFollowMutationResult? previous,
  }) =>
      UserFollowMutationResult(
        isFollowing: confirmed,
        targetWallet:
            previous?.targetWallet ?? target.followTargetId ?? target.id,
        followersCount: previous?.followersCount,
        followingCount: previous?.followingCount,
        actorFollowingCount: previous?.actorFollowingCount,
        changed: previous?.changed,
        followCreated: previous?.followCreated,
        unfollowed: previous?.unfollowed,
        removed: previous?.removed,
        hasCanonicalPayload: previous?.hasCanonicalPayload ?? false,
        pending: false,
        requestedIsFollowing: shouldFollow,
      );

  static UserFollowMutationResult _pendingFollowResult(
    UserFollowMutationResult previous,
    bool shouldFollow,
  ) =>
      UserFollowMutationResult(
        isFollowing: previous.isFollowing,
        targetWallet: previous.targetWallet,
        followersCount: previous.followersCount,
        followingCount: previous.followingCount,
        actorFollowingCount: previous.actorFollowingCount,
        changed: previous.changed,
        followCreated: previous.followCreated,
        unfollowed: previous.unfollowed,
        removed: previous.removed,
        hasCanonicalPayload: previous.hasCanonicalPayload,
        pending: true,
        requestedIsFollowing: shouldFollow,
      );

  static Future<UserFollowMutationResult> setAccountFollowState({
    required String accountUserId,
    required bool shouldFollow,
    AccountCacheScope? scope,
  }) =>
      _setFollowState(
        targetId: accountUserId,
        shouldFollow: shouldFollow,
        isAccount: true,
        scope: scope,
      );

  static Future<bool?> fetchAccountFollowState(String accountUserId) =>
      UserService.fetchAuthoritativeFollowStateByUserId(accountUserId);

  /// Whether the signed-in viewer still has a follow or unfollow of [targetId]
  /// waiting to be sent. The session decides whose queue is read: a signer
  /// kept from an earlier account must not lend its queue to this viewer, and
  /// a locked signer is no proof that the action was sent.
  static Future<bool> hasQueuedFollow(String targetId) {
    final api = BackendApiService();
    return PublicActionOutboxService().hasQueuedFollowForTarget(
      targetId,
      authenticatedWallet:
          api.authAccountKey.isEmpty ? null : api.authWalletAddress,
    );
  }

  /// Follow a linked account's queue without creating a partial user profile.
  /// The first read also covers a replay completed before the listener attached.
  static VoidCallback watchAccountFollowQueue({
    required String accountUserId,
    required AccountCacheScope scope,
    required ValueChanged<bool> onChange,
  }) {
    final api = BackendApiService();
    final wallet = api.authWalletAddress.trim();
    if (wallet.isEmpty || !scope.isCurrent || api.hasPendingAccountSwitch) {
      return () {};
    }

    final outbox = PublicActionOutboxService();
    var revision = 0;
    bool? previous;

    Future<void> read() async {
      final request = ++revision;
      final bool queued;
      try {
        queued = await outbox.hasQueuedFollowForTarget(
          accountUserId,
          authenticatedWallet: wallet,
        );
      } catch (_) {
        // An unreadable queue is no evidence that a pending action drained.
        return;
      }
      if (request != revision ||
          !scope.isCurrent ||
          api.hasPendingAccountSwitch ||
          wallet != api.authWalletAddress.trim() ||
          previous == queued) {
        return;
      }
      previous = queued;
      onChange(queued);
    }

    void changed() => unawaited(read());
    outbox.addListener(changed);
    changed();
    return () {
      revision++;
      outbox.removeListener(changed);
    };
  }

  static Future<bool?> fetchWalletFollowState(String walletAddress) =>
      UserService.fetchAuthoritativeFollowState(walletAddress);

  static Future<UserFollowMutationResult> setWalletFollowState({
    required String walletAddress,
    required bool shouldFollow,
    String? displayName,
    String? username,
    String? avatarUrl,
    AccountCacheScope? scope,
  }) =>
      _setFollowState(
        targetId: walletAddress,
        shouldFollow: shouldFollow,
        isAccount: false,
        displayName: displayName,
        username: username,
        avatarUrl: avatarUrl,
        scope: scope,
      );

  static Future<UserFollowMutationResult> _setFollowState({
    required String targetId,
    required bool shouldFollow,
    required bool isAccount,
    String? displayName,
    String? username,
    String? avatarUrl,
    AccountCacheScope? scope,
  }) async {
    final actionScope = scope ?? AccountCacheScope.capture();
    UserFollowMutationResult staleResult() => UserFollowMutationResult(
          isFollowing: !shouldFollow,
          targetWallet: targetId,
          pending: true,
          requestedIsFollowing: shouldFollow,
        );
    late UserFollowMutationResult mutation;
    try {
      mutation = isAccount
          ? await UserService.setFollowStateByUserId(
              targetId,
              shouldFollow: shouldFollow,
              scope: actionScope,
            )
          : await UserService.setFollowState(
              targetId,
              shouldFollow: shouldFollow,
              displayName: displayName,
              username: username,
              avatarUrl: avatarUrl,
              scope: actionScope,
            );
    } catch (_) {
      if (!actionScope.isCurrent) return staleResult();
      final confirmed = isAccount
          ? await UserService.fetchAuthoritativeFollowStateByUserId(targetId)
          : await UserService.fetchAuthoritativeFollowState(targetId);
      if (!actionScope.isCurrent) return staleResult();
      if (confirmed == null) rethrow;
      return UserFollowMutationResult(
        isFollowing: confirmed,
        targetWallet: targetId,
        pending: false,
        requestedIsFollowing: shouldFollow,
      );
    }

    if (!actionScope.isCurrent) return staleResult();
    if (!mutation.pending && !mutation.hasCanonicalCounters) {
      final confirmed = isAccount
          ? await UserService.fetchAuthoritativeFollowStateByUserId(targetId)
          : await UserService.fetchAuthoritativeFollowState(targetId);
      if (!actionScope.isCurrent) return staleResult();
      if (confirmed != null) {
        return UserFollowMutationResult(
          isFollowing: confirmed,
          targetWallet: mutation.targetWallet,
          followersCount: mutation.followersCount,
          followingCount: mutation.followingCount,
          actorFollowingCount: mutation.actorFollowingCount,
          changed: mutation.changed,
          followCreated: mutation.followCreated,
          unfollowed: mutation.unfollowed,
          removed: mutation.removed,
          hasCanonicalPayload: mutation.hasCanonicalPayload,
          requestedIsFollowing: shouldFollow,
        );
      }
      return _pendingFollowResult(mutation, shouldFollow);
    }
    return mutation;
  }

  static Future<ConversationCreateOutcome?> openConversation({
    required BuildContext context,
    required String targetId,
    required String displayName,
    String? avatarUrl,
  }) async {
    final target = targetId.trim();
    if (target.isEmpty) return null;

    final chat = context.read<ChatProvider>();
    final route = ModalRoute.of(context);
    final scope = AccountCacheScope.capture();
    final generation = chat.sessionGeneration;
    final targetScope = (
      target: target,
      account: scope.account,
      accountGeneration: scope.generation,
      chatGeneration: generation,
    );
    final requestKey = (
      page: context,
      target: targetScope.target,
      account: targetScope.account,
      accountGeneration: targetScope.accountGeneration,
      chatGeneration: targetScope.chatGeneration,
    );
    _currentConversationTargetByPage[context] = targetScope;
    if (!_conversationRequestsOpening.add(requestKey)) return null;
    try {
      final outcome = await chat.createConversationOutcome(
        '',
        false,
        [target],
        openConversationOnCreate: false,
      );
      if (!scope.isCurrent) return null;
      if (!context.mounted) return null;
      if (_currentConversationTargetByPage[context] != targetScope) return null;
      if (route != null && !route.isCurrent) {
        return null;
      }
      if (chat.sessionGeneration != generation) {
        return outcome.conversation == null
            ? outcome
            : const ConversationCreateOutcome();
      }
      if (outcome.recipientUnavailable || outcome.conversation == null) {
        return outcome;
      }

      final conversation = outcome.conversation!;
      final preloaded = chat.getPreloadedProfileMapsForConversation(
        conversation.id,
      );
      final rawMembers = (preloaded['members'] as List<dynamic>?)
              ?.whereType<String>()
              .toList(growable: false) ??
          <String>[];
      final members = rawMembers.isNotEmpty ? rawMembers : <String>[target];
      final avatars = Map<String, String?>.from(
        (preloaded['avatars'] as Map<String, String?>?) ?? <String, String?>{},
      );
      final names = Map<String, String?>.from(
        (preloaded['names'] as Map<String, String?>?) ?? <String, String?>{},
      );
      final primary = members.first;
      if ((avatars[primary] ?? '').isEmpty &&
          (avatarUrl ?? '').trim().isNotEmpty) {
        avatars[primary] = avatarUrl;
      }
      if ((names[primary] ?? '').isEmpty && displayName.trim().isNotEmpty) {
        names[primary] = displayName.trim();
      }

      final shell = DesktopShellScope.of(context);
      if (shell != null) {
        // On a wide window a thread opens beside the list, in the app.
        shell.pushScreen(
          MessagesScreen(initialConversationId: conversation.id),
        );
      } else {
        await ConversationNavigator.openConversationWithPreload(
          context,
          conversation,
          preloadedMembers: members,
          preloadedAvatars: avatars,
          preloadedDisplayNames: names,
        );
      }
      if (!context.mounted) return null;
      if (_currentConversationTargetByPage[context] != targetScope) return null;
      if (!scope.isCurrent) return null;
      return outcome;
    } finally {
      _conversationRequestsOpening.remove(requestKey);
    }
  }

  void _clearForCriticalMiss(
    PublicEntityLoadOutcome<ProfileCriticalPackage> outcome,
  ) {
    final current = user;
    _isLoadingCritical = false;
    final gone = outcome is PublicEntityNotFound<ProfileCriticalPackage> &&
        outcome.isGone;
    if (!gone && current != null) {
      _criticalLoadFailedTransiently = true;
      _notifyListenersSafe();
      return;
    }
    _package = null;
    _resetExtendedStateForProfileChange();
    _criticalLoadFailedTransiently =
        outcome is PublicEntityTransientFailure<ProfileCriticalPackage>;
    _criticalLoadNotFound = !_criticalLoadFailedTransiently;
    _error = StateError('Profile package critical load failed');
    _notifyListenersSafe();
  }

  Future<void> _refreshCriticalInBackground(
    int epoch, {
    required bool includeExtended,
  }) async {
    final scope = AccountCacheScope.capture();
    final profileIdentity = _extendedProfileIdentity(user);
    final followRevision = _followStateRevision;
    final followActionRevision = _followActionRevision;
    final targetIdentity = _followIdentity(user);
    try {
      final outcome = await _askForCritical(forceRefresh: true);
      if (epoch != _loadEpoch || !scope.isCurrent || _disposed) {
        return;
      }
      final fresh = outcome.valueOrNull;
      if (fresh == null || !fresh.isComplete) {
        if (outcome is PublicEntityNotFound<ProfileCriticalPackage> &&
            outcome.isGone) {
          _clearForCriticalMiss(outcome);
        }
        return;
      }
      _applyCriticalPreservingFollowState(
        fresh,
        followRevision: followRevision,
        followActionRevision: followActionRevision,
        targetIdentity: targetIdentity,
      );
      if (includeExtended &&
          profileIdentity != _extendedProfileIdentity(user)) {
        // The lists shown so far were dropped with the former identity.
        unawaited(loadExtended(forceRefresh: true));
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageController._refreshCriticalInBackground: $e');
      }
    }
  }

  Future<void> _hydratePostInteractions(
    List<CommunityPost> posts, {
    SavedItemsProvider? savedItemsProvider,
    CommunityInteractionsProvider? interactionsProvider,
    bool refresh = false,
  }) async {
    try {
      await CommunityService.loadSavedInteractions(
        posts,
        savedItemsProvider: savedItemsProvider,
      );
      if (refresh) {
        await interactionsProvider?.refreshPostStates(posts);
      } else {
        interactionsProvider?.hydratePostsFromServer(posts);
      }
    } catch (_) {
      // Interaction refresh is best-effort; the profile load remains usable.
    }
  }

  void _hydrateExtendedState(ProfileExtendedPackage? extended) {
    if (extended == null) return;
    final posts = extended.initialPosts;
    if (posts != null) {
      _postsSession.start();
      _loadPostsRequest = null;
      _loadMorePostsRequest = null;
      _posts = _preserveLivePosts(posts);
      _postsReadSucceeded = true;
      _postsLoading = false;
      _postsError = null;
      _currentPage = 1;
      _postsProgress = const PageProgress();
      _fetchedPostIds
        ..clear()
        ..addAll(posts.map((post) => post.id).where((id) => id.isNotEmpty));
      _postsProgress = _postsProgress.afterPage(
        returnedCount: posts.length,
        newItemCount: _fetchedPostIds.length,
        pageSize: 20,
      );
      _loadingMore = false;
    } else if (extended.postsUnavailable) {
      _postsLoading = false;
    }
    _artistArtworks = extended.artistArtworks
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
    _documentedArtworks = extended.documentedArtworks
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
    _authoredArtworksTotal = extended.authoredArtworksTotal;
    _documentedArtworksTotal = extended.documentedArtworksTotal;
    _artistCollections = extended.artistCollections
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
    _artistEvents = extended.artistEvents
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
    _artistDataLoaded = true;
    _artistDataLoading = false;
    _isLoadingExtended = false;
    _postsLoadFailed = extended.postsUnavailable;
    _worksLoadFailed = extended.authoredArtworksUnavailable;
    _publicArtLoadFailed = extended.documentedArtworksUnavailable;
    _collectionsLoadFailed = extended.collectionsUnavailable;
    _eventsLoadFailed = extended.eventsUnavailable;
  }

  void _notifyListenersSafe() {
    if (_disposed) return;
    notifyListeners();
  }
}
