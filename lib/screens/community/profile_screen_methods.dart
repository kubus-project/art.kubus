import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../community/community_interactions.dart';
import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/gallery_presentation.dart';
import '../../models/user.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/account_verification_provider.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/profile_package_controller.dart';
import '../../providers/profile_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/stats_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/account_cache_store.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/pending_action_executor.dart';
import '../../services/profile_package_service.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/socket_service.dart';
import '../../services/user_service.dart';
import '../../utils/artwork_author_key.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_count_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_data_key.dart';
import '../../utils/profile_showcase_normalizer.dart';
import '../../utils/user_profile_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/common/artwork_cover_fallback.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/detail/gallery_presentation.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/profile/profile_page_body.dart';
import '../../widgets/profile/profile_facts.dart';
import '../../widgets/profile/profile_owner_identity.dart';
import '../../widgets/profile/profile_owner_roles.dart';
import '../../widgets/report_content_dialog.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../../widgets/kubus_snackbar.dart';
import '../art/ar_sheets.dart';
import '../desktop/desktop_shell_scope.dart';
import 'profile_people_screen.dart';

class _ProfileListCacheEntry {
  final List<Map<String, dynamic>> entries;
  final DateTime fetchedAt;

  const _ProfileListCacheEntry({
    required this.entries,
    required this.fetchedAt,
  });
}

class _ProfileListCache {
  final Map<String, _ProfileListCacheEntry> entries =
      <String, _ProfileListCacheEntry>{};
  final Map<String, Future<List<Map<String, dynamic>>>> inFlight =
      <String, Future<List<Map<String, dynamic>>>>{};
}

class OwnerProfileBinding {
  OwnerProfileBinding({
    required bool Function() isMounted,
    required VoidCallback onChanged,
    this.desktop = false,
  })  : _isMounted = isMounted,
        _onChanged = onChanged;

  final bool Function() _isMounted;
  final VoidCallback _onChanged;

  /// The wide page's rule for an unexpected read failure differs.
  final bool desktop;
  ProfileProvider? _profileProvider;
  String _postsScope = '';
  int _postsRequestSerial = 0;
  int postsReadCount = 0;
  bool postsReadSucceeded = false;
  bool _didScheduleDataFetch = false;
  bool artistDataRequested = false;
  bool artistDataLoading = false;
  bool artistDataLoaded = false;
  List<Map<String, dynamic>> artistArtworks = <Map<String, dynamic>>[];
  int? artistAuthoredTotal;
  List<Map<String, dynamic>> documentedArtworks = <Map<String, dynamic>>[];
  int? documentedArtworksTotal;
  List<Map<String, dynamic>> artistCollections = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> artistEvents = <Map<String, dynamic>>[];
  bool artistAuthorshipUnavailable = false;
  bool documentedArtworksUnavailable = false;
  bool artistCollectionsUnavailable = false;
  bool artistEventsUnavailable = false;
  bool _artistProfileHydrationStarted = false;
  int _artistDataGeneration = 0;
  String _artistDataIdentity = '';

  String get _currentPostsAccountId =>
      _profileProvider?.currentUser?.accountId?.trim() ?? '';

  String get currentPostsScope {
    final user = _profileProvider?.currentUser;
    return '${AccountIdentity.accountKey}|${user?.accountId ?? ''}|'
        '${user?.id ?? ''}|${user?.walletAddress ?? ''}';
  }

  void bind(ProfileProvider provider) {
    if (identical(_profileProvider, provider)) return;
    _profileProvider = provider;
    if (_postsScope.isEmpty) _postsScope = currentPostsScope;
  }

  bool scheduleInitialLoad() {
    if (_didScheduleDataFetch) return false;
    _didScheduleDataFetch = true;
    _postsScope = currentPostsScope;
    return true;
  }

  bool updatePostsScope() {
    if (!_didScheduleDataFetch) return false;
    final nextScope = currentPostsScope;
    if (_postsScope == nextScope) return false;
    _postsScope = nextScope;
    _postsRequestSerial++;
    postsReadCount = 0;
    postsReadSucceeded = false;
    return true;
  }

  Future<List<CommunityPost>> loadUserPosts(BuildContext context) async {
    final api = BackendApiService();
    final wallet = AppConfig.web3Enabled
        ? (_profileProvider?.currentUser?.walletAddress ?? '').trim()
        : '';
    final accountId = wallet.isEmpty ? _currentPostsAccountId : '';
    final scope = currentPostsScope;
    final epoch = api.authSessionEpoch;
    final requestSerial = ++_postsRequestSerial;
    bool isCurrentAccount() =>
        requestSerial == _postsRequestSerial &&
        epoch == api.authSessionEpoch &&
        scope == currentPostsScope;
    if (!_isMounted() || (wallet.isEmpty && accountId.isEmpty)) return [];
    try {
      final savedItemsProvider = context.read<SavedItemsProvider>();
      final posts = wallet.isNotEmpty
          ? await api.getCommunityPosts(
              page: 1,
              limit: 50,
              authorWallet: wallet,
            )
          : await CommunityService.loadAccountPosts(accountId);
      if (!_isMounted() || !isCurrentAccount()) return [];
      await CommunityService.loadSavedInteractions(
        posts,
        savedItemsProvider: savedItemsProvider,
        isCurrentAccount: wallet.isNotEmpty ? null : isCurrentAccount,
      );
      if (!_isMounted() || !isCurrentAccount()) return [];
      if (!context.mounted) return [];
      context
          .read<CommunityInteractionsProvider>()
          .hydratePostsFromServer(posts);
      if (_isMounted() && isCurrentAccount()) {
        postsReadCount = posts.length;
        postsReadSucceeded = true;
        _onChanged();
      }
      return posts;
    } catch (error) {
      if (!_isMounted() || !isCurrentAccount()) return [];
      debugPrint('Error loading user posts: $error');
      rethrow;
    }
  }

  bool resetForIdentity({
    required bool profileConfirmed,
    required bool profileLoading,
  }) {
    final identity = AccountIdentity.accountKey;
    if (identity == _artistDataIdentity) return false;
    _artistDataIdentity = identity;
    _artistDataGeneration++;
    _artistProfileHydrationStarted = !profileConfirmed && profileLoading;
    artistDataRequested = false;
    artistDataLoading = !profileConfirmed;
    artistDataLoaded = false;
    artistArtworks = <Map<String, dynamic>>[];
    artistAuthoredTotal = null;
    documentedArtworks = <Map<String, dynamic>>[];
    documentedArtworksTotal = null;
    artistCollections = <Map<String, dynamic>>[];
    artistEvents = <Map<String, dynamic>>[];
    artistAuthorshipUnavailable = false;
    documentedArtworksUnavailable = false;
    artistCollectionsUnavailable = false;
    artistEventsUnavailable = false;
    _onChanged();
    return true;
  }

  void syncProfileHydration({
    required bool profileConfirmed,
    required bool profileLoading,
  }) {
    var changed = false;
    if (profileConfirmed) {
      if (_artistProfileHydrationStarted) {
        _artistProfileHydrationStarted = false;
      }
      if (artistDataLoading && !artistDataRequested) {
        artistDataLoading = false;
        changed = true;
      }
    } else if (AccountIdentity.accountKey.isNotEmpty) {
      if (profileLoading) {
        _artistProfileHydrationStarted = true;
      } else if (_artistProfileHydrationStarted) {
        _artistProfileHydrationStarted = false;
        artistDataLoading = false;
        artistDataLoaded = true;
        artistAuthorshipUnavailable = true;
        changed = true;
      }
    }
    if (changed) _onChanged();
  }

  bool beginArtistRead({required bool force}) {
    if (!force && (artistDataLoading || artistDataRequested)) return false;
    artistDataRequested = true;
    artistDataLoading = true;
    _artistDataGeneration++;
    _onChanged();
    return true;
  }

  int get artistDataGeneration => _artistDataGeneration;
  String get artistDataIdentity => _artistDataIdentity;

  bool isArtistDataCurrent(int generation, String identity) =>
      _isMounted() &&
      generation == _artistDataGeneration &&
      identity == _artistDataIdentity &&
      identity == AccountIdentity.accountKey;

  void publishArtworks(ProfileArtworkSections? sections) {
    if (sections != null) {
      if (!sections.authoredUnavailable) {
        artistArtworks = sections.authored;
        artistAuthoredTotal = sections.authoredTotal;
      }
      if (!sections.documentedUnavailable) {
        documentedArtworks = sections.documented;
        documentedArtworksTotal = sections.documentedTotal;
      }
    }
    artistDataLoaded = true;
    artistAuthorshipUnavailable =
        sections == null || sections.authoredUnavailable;
    documentedArtworksUnavailable =
        sections == null || sections.documentedUnavailable;
    _onChanged();
  }

  void publishCollections(List<Map<String, dynamic>>? collections) {
    if (collections == null) {
      artistCollectionsUnavailable = true;
    } else {
      artistCollections = collections;
      artistCollectionsUnavailable = false;
    }
    _onChanged();
  }

  void publishEvents(List<Map<String, dynamic>>? events) {
    if (events == null) {
      artistEventsUnavailable = true;
    } else {
      artistEvents = events;
      artistEventsUnavailable = false;
    }
    _onChanged();
  }

  void publishMobileUnexpectedFailure(ProfileArtworkSections? sections) {
    artistDataLoaded = true;
    artistAuthorshipUnavailable = sections == null;
    documentedArtworksUnavailable = sections == null;
    _onChanged();
  }

  void publishDesktopUnexpectedFailure(ProfileArtworkSections? sections) {
    artistAuthorshipUnavailable =
        sections == null || sections.authoredUnavailable;
    documentedArtworksUnavailable =
        sections == null || sections.documentedUnavailable;
    _onChanged();
  }

  void finishArtistRead(int generation, String identity) {
    if (!isArtistDataCurrent(generation, identity)) return;
    artistDataLoading = false;
    _onChanged();
  }

  /// Reads the owner's works, collections and events, each on its own.
  Future<void> loadArtistData(BuildContext context,
      {bool force = false}) async {
    final provider = _profileProvider;
    if (!_isMounted() || provider == null || !provider.isSignedIn) return;
    final user = provider.currentUser;
    // Profile/account id first (wallet only as a legacy fallback), so a
    // walletless artist still loads authored artworks and collections.
    final key = profileArtistDataKey(user);
    if (key.isEmpty) return;
    final eventsKey = profileEventsMatchKey(user);
    final legacyWallet = profileLegacyWalletKey(user);
    final linkedWallet = user?.walletAddress ?? '';
    final (:isArtist, :isInstitution) = ownerProfileRoles(
      user,
      Provider.of<AccountVerificationProvider>(context, listen: false),
    );
    if (!beginArtistRead(force: force)) return;
    final generation = artistDataGeneration;
    final identity = artistDataIdentity;
    bool isCurrent() => isArtistDataCurrent(generation, identity);

    ProfileArtworkSections? sections;
    try {
      final api = BackendApiService();
      try {
        sections = await ProfilePackageService.loadProfileArtworkSections(
          key,
          limit: 6,
          asOwner: provider.preferences.isPrivate,
          authorProfileId: user?.id,
          legacyWalletAddress:
              linkedWallet.isNotEmpty ? linkedWallet : legacyWallet,
        );
      } catch (_) {
        // The artwork section reports its own failure; collections still load.
      }
      if (!isCurrent()) return;
      publishArtworks(sections);

      try {
        final collections = await api.getCollectionsForProfile(
          walletAddress: key,
          legacyWalletAddress: legacyWallet,
          limit: 6,
        );
        if (!isCurrent()) return;
        publishCollections(collections);
      } catch (error) {
        debugPrint('Error loading artist collections: $error');
        if (isCurrent()) publishCollections(null);
      }

      if (isArtist || isInstitution) {
        try {
          final hostUserId = profileEventHostUserId(user?.accountId);
          final eventsResponse = await api.listEventsForProfile(
            limit: 100,
            hostUserId: hostUserId,
          );
          if (!isCurrent()) return;
          publishEvents(
            profileEventShowcase(
              eventsResponse,
              walletAddress: eventsKey,
              hostUserId: hostUserId,
            ),
          );
        } catch (error) {
          debugPrint('Error loading artist events: $error');
          if (isCurrent()) publishEvents(null);
        }
      }
    } catch (error) {
      debugPrint('Error loading artist data: $error');
      if (isCurrent()) {
        (desktop
            ? publishDesktopUnexpectedFailure
            : publishMobileUnexpectedFailure)(sections);
      }
    } finally {
      finishArtistRead(generation, identity);
    }
  }

  void prepareArtistDataRefresh() {
    artistDataRequested = false;
    artistDataLoaded = false;
  }

  void dispose() {
    _postsRequestSerial++;
    _artistDataGeneration++;
    _profileProvider = null;
  }
}

/// What the two pages about another person listen to, and how they let go.
class VisitorProfileBinding {
  VisitorProfileBinding(
    this._page, {
    required this.controller,
    required this.publicPreview,
    required this.userId,
    required VoidCallback onChanged,
  }) : _onChanged = onChanged {
    controller.addListener(_sync);
    _sync();
    if (!publicPreview) unawaited(_listenForPosts());
  }

  final State _page;
  final ProfilePackageController controller;
  final bool publicPreview;
  final String userId;
  final VoidCallback _onChanged;
  PendingActionProvider? _pendingActions;
  WalletProvider? _wallet;
  int _handledPendingRevision = 0;

  Future<void> _listenForPosts() async {
    try {
      await SocketService().connect();
      if (!_page.mounted) return;
      SocketService().addPostListener(_onPost);
    } catch (_) {
      // A profile can render without its optional post socket.
    }
  }

  void _onPost(Map<String, dynamic> data) =>
      unawaited(controller.handleIncomingPostData(data));

  /// Follows the providers of the page's current place in the tree.
  void bind() {
    if (publicPreview) return;
    final context = _page.context;
    WalletProvider? wallet;
    try {
      wallet = context.read<WalletProvider>();
    } catch (_) {
      // A standalone route may not provide the wallet listener.
    }
    if (!identical(wallet, _wallet)) {
      _wallet?.removeListener(_onWalletChanged);
      _wallet = wallet;
      wallet?.addListener(_onWalletChanged);
    }
    PendingActionProvider? pending;
    try {
      pending = context.read<PendingActionProvider>();
    } catch (_) {
      // Pending actions are optional on standalone profile routes.
    }
    if (identical(pending, _pendingActions)) return;
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _pendingActions = pending;
    _handledPendingRevision = 0;
    pending?.addListener(_onPendingActionsChanged);
    _onPendingActionsChanged();
  }

  void dispose() {
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _wallet?.removeListener(_onWalletChanged);
    _wallet = null;
    controller.removeListener(_sync);
    try {
      SocketService().removePostListener(_onPost);
    } catch (_) {
      // A route without an active post socket has nothing to detach.
    }
  }

  void _sync() {
    if (!_page.mounted) return;
    final failed = controller.criticalLoadFailedTransiently;
    if (failed || controller.criticalLoadNotFound) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_page.mounted) return;
        (failed
            ? ProfileScreenMethods.signalPublicTakeoverFailed
            : ProfileScreenMethods.signalPublicTakeoverResolved)(
          _page.context,
          publicPreview: publicPreview,
          userId: userId,
        );
      });
    }
    _onChanged();
    _onPendingActionsChanged();
  }

  void _onPendingActionsChanged() {
    final pending = _pendingActions;
    if (pending == null || pending.settledRevision <= _handledPendingRevision) {
      return;
    }
    final intent = pending.lastSettled;
    final target = controller.user;
    if (target == null) return;
    _handledPendingRevision = pending.settledRevision;
    if (intent == null ||
        intent.actionType != PendingActionType.follow ||
        pending.lastSettledResult?.outcome != PendingActionOutcome.completed ||
        !controller.matchesSettledFollowTarget(intent.targetId, target)) {
      return;
    }
    unawaited(
      ProfileScreenMethods.refreshSettledFollow(
        _page.context,
        controller,
        publicPreview: publicPreview,
      ),
    );
  }

  void _onWalletChanged() async {
    final scope = AccountCacheScope.capture();
    try {
      final interactionsProvider =
          _page.context.read<CommunityInteractionsProvider>();
      final savedItemsProvider = _page.context.read<SavedItemsProvider>();
      await controller.refreshFollowStateFromServer();
      if (!_page.mounted) return;
      if (!scope.isCurrent) return;
      await controller.refreshPostInteractions(
        interactionsProvider: interactionsProvider,
        savedItemsProvider: savedItemsProvider,
      );
    } catch (e) {
      debugPrint('Failed to refresh post interactions on wallet change: $e');
    }
  }
}

// Helper methods for ProfileScreen
class ProfileScreenMethods {
  static const Duration _prefetchCacheTtl = Duration(minutes: 2);

  @visibleForTesting
  static DateTime Function() clockForTesting = DateTime.now;

  static Future<void> copyProfileLink(
    BuildContext context,
    ShareTarget target,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final url = ShareService().buildShareUrl(
      target,
      locale: Localizations.localeOf(context).languageCode,
    );
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: url.toString()));
    } catch (e) {
      debugPrint('ProfileScreenMethods: failed to copy profile link: $e');
      copied = false;
    }
    if (!context.mounted) return;
    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(copied
            ? l10n.userProfileLinkCopiedToast
            : l10n.commonActionFailedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  static final _ProfileListCache _followers = _ProfileListCache();
  static final _ProfileListCache _following = _ProfileListCache();

  static final Map<String, Future<void>> _profilePrefetchInFlight =
      <String, Future<void>>{};
  static final Map<String, DateTime> _profilePrefetchedAt =
      <String, DateTime>{};

  static int? walletlessAuthoredCount(
    String? wallet, {
    required int? serverTotal,
    required int loadedCount,
  }) {
    if ((wallet ?? '').trim().isNotEmpty) return null;
    return ownerAuthoredWorksCount(
      serverTotal: serverTotal,
      loadedCount: loadedCount,
    );
  }

  static int? ownerArtworkCount(
    ProfileProvider profile,
    String? wallet, {
    required int? serverTotal,
    required int loadedCount,
  }) {
    final walletless = walletlessAuthoredCount(
      wallet,
      serverTotal: serverTotal,
      loadedCount: loadedCount,
    );
    if (walletless != null) return walletless;
    final profileCount = profile.knownWorksCount;
    if (profileCount != null && profileCount >= 0) return profileCount;
    if (serverTotal != null && serverTotal >= 0) return serverTotal;
    return null;
  }

  static Widget ownerStatistics(
    BuildContext context,
    ProfileProvider profileProvider, {
    required bool desktop,
    required bool includeWorks,
    required int postsReadCount,
    required bool postsReadSucceeded,
    required int? authoredTotal,
    required int loadedAuthoredCount,
  }) {
    final profile = profileProvider.currentUser;
    final walletAddress = profile?.walletAddress;
    final wallet = (walletAddress ?? '').trim();
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: walletAddress,
      accountId: profile?.accountId,
      profileId: profile?.id,
    );
    return ProfileOwnerStatistics(
      desktop: desktop,
      includeWorks: includeWorks,
      postsCount: postsReadSucceeded
          ? ownerPostsTotal(
              postsReadCount,
              profileProvider.knownPostsCount,
              complete: postsReadCount < ownerPostsPageSize,
            )
          : profileProvider.knownPostsCount,
      followersCount: profileProvider.knownFollowersCount,
      followingCount: profileProvider.knownFollowingCount,
      worksCount: ownerArtworkCount(
        profileProvider,
        walletAddress,
        serverTotal: authoredTotal,
        loadedCount: loadedAuthoredCount,
      ),
      collectionsCount: profileProvider.knownCollectionsCount,
      onFollowers: wallet.isEmpty
          ? null
          : () => showFollowers(context, walletAddress: wallet),
      onFollowing: wallet.isEmpty
          ? null
          : () => showFollowing(context, walletAddress: wallet),
      onWorks: authorKey == null
          ? null
          : () => showArtworks(context, authorKey: authorKey),
      onCollections: () => showCollections(context),
    );
  }

  static List<ProfileOwnerMetric> ownerFigures(
    ProfileProvider profile,
    ArtworkProvider artwork,
    StatsProvider stats,
    AppLocalizations l10n, {
    required int? walletlessAuthoredCount,
  }) {
    final wallet = (profile.currentUser?.walletAddress ?? '').trim();
    const publicMetrics = <String>[
      'artworks',
      'nftsMinted',
      'publicStreetArtAdded',
    ];
    const privateMetrics = <String>['artworksDiscovered'];
    const authorshipMetrics = <String>[
      'authoredArtworks',
      'documentedArtworks',
    ];
    if (wallet.isNotEmpty) {
      stats.ensureSnapshot(
        entityType: 'user',
        entityId: wallet,
        metrics: publicMetrics,
        scope: 'public',
      );
      stats.ensureSnapshot(
        entityType: 'user',
        entityId: wallet,
        metrics: privateMetrics,
        scope: 'private',
      );
      stats.ensureSnapshot(
        entityType: 'user',
        entityId: wallet,
        metrics: authorshipMetrics,
        scope: 'public',
      );
    }
    final publicSnapshot = wallet.isEmpty
        ? null
        : stats.getSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: publicMetrics,
            scope: 'public',
          );
    final privateSnapshot = wallet.isEmpty
        ? null
        : stats.getSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: privateMetrics,
            scope: 'private',
          );
    final authorshipSnapshot = wallet.isEmpty
        ? null
        : stats.getSnapshot(
            entityType: 'user',
            entityId: wallet,
            metrics: authorshipMetrics,
            scope: 'public',
          );
    final publicCounters = publicSnapshot?.counters ?? const <String, int>{};
    final privateCounters = privateSnapshot?.counters ?? const <String, int>{};
    final authorshipCounters =
        authorshipSnapshot?.counters ?? const <String, int>{};
    final created = authorshipCounters['authoredArtworks'] ??
        publicCounters['artworks'] ??
        walletlessAuthoredCount;
    final discoveries = privateCounters['artworksDiscovered'];
    final owned = publicCounters['nftsMinted'];
    final publicArt = authorshipCounters['documentedArtworks'] ??
        publicCounters['publicStreetArtAdded'];
    return <ProfileOwnerMetric>[
      if (artwork.historyLoaded)
        ProfileOwnerMetric(
          label: l10n.profilePerformanceArtworksViewedTitle,
          value: artwork.viewHistoryEntries.length,
        ),
      if (discoveries != null)
        ProfileOwnerMetric(
          label: l10n.profilePerformanceDiscoveriesTitle,
          value: discoveries,
        ),
      if (created != null)
        ProfileOwnerMetric(
          label: l10n.desktopProfilePerformanceCreatedTitle,
          value: created,
        ),
      if (AppConfig.allowsDestination('editions') && owned != null)
        ProfileOwnerMetric(
          label: l10n.desktopProfilePerformanceNftsOwnedTitle,
          value: owned,
        ),
      if (publicArt != null)
        ProfileOwnerMetric(
          label: l10n.profilePerformancePublicStreetArtAddedTitle,
          value: publicArt,
        ),
    ];
  }

  static Future<void> refreshSettledFollow(
    BuildContext context,
    ProfilePackageController controller, {
    required bool publicPreview,
  }) async {
    if (publicPreview) return;
    final scope = AccountCacheScope.capture();
    final statsProvider = context.read<StatsProvider>();
    await controller.refreshFollowStateFromServer();
    if (!context.mounted) return;
    if (!scope.isCurrent) return;
    await controller.loadStats(
      statsProvider: statsProvider,
      forceRefresh: true,
    );
  }

  static Future<bool?> reconcileUncertainFollow(
    BuildContext context,
    ProfilePackageController controller,
    User profile,
    bool Function() isCurrentTarget,
  ) async {
    final state = await controller.reconcileFollowState();
    if (!context.mounted) return null;
    if (!isCurrentTarget()) return null;
    if (profile.walletAddress != null) {
      await controller.loadStats(
        statsProvider: context.read<StatsProvider>(),
        skipFollowersOverwrite: true,
        forceRefresh: true,
      );
    }
    if (!context.mounted) return null;
    if (!isCurrentTarget()) return null;
    return state;
  }

  static Future<void> follow(
    BuildContext context, {
    required ProfilePackageController controller,
    required String requestedId,
    required String sourceScreen,
    required bool Function(User profile) isCurrentTarget,
    required void Function(bool isBusy) setBusy,
  }) async {
    if (!context.mounted) return;
    final profile = controller.user;
    if (profile == null || controller.isFollowPending) return;
    final scope = AccountCacheScope.capture();
    bool isCurrent() {
      if (!context.mounted) return false;
      final targetIsCurrent = isCurrentTarget(profile);
      if (!targetIsCurrent || !scope.isCurrent) setBusy(false);
      return scope.isCurrent && targetIsCurrent;
    }

    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonFollow.toLowerCase(),
      returnRoute: UserProfileNavigation.profileReturnRoute(
        context,
        requestedId: requestedId,
        resolvedId: profile.stableProfileKey,
      ),
      actionType: PendingActionType.follow,
      targetType: PendingActionTargetType.user,
      targetId: profile.followTargetId ?? profile.id,
      targetLabel: profile.name,
      sourceScreen: sourceScreen,
    );
    if (!context.mounted) return;
    if (!isCurrent() || !authenticated) return;
    final messenger = ScaffoldMessenger.of(context);
    final requestedIsFollowing = !profile.isFollowing;
    setBusy(true);

    void showSuccess(bool following) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(following
              ? l10n.userProfileNowFollowingToast(profile.name)
              : l10n.userProfileUnfollowedToast(profile.name)),
          duration: const Duration(seconds: 3),
        ),
      );
    }

    void showFailure(String message) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(message)),
        tone: KubusSnackBarTone.error,
      );
    }

    UserFollowMutationResult mutation;
    try {
      mutation = await controller.toggleFollow() ??
          (throw StateError('The profile is unavailable for following.'));
    } catch (error) {
      if (!context.mounted) return;
      if (!isCurrent()) return;
      debugPrint(
        'ProfileScreenMethods: failed to toggle follow for ${profile.id}: '
        '$error',
      );
      final confirmedState = await reconcileUncertainFollow(
        context,
        controller,
        profile,
        isCurrent,
      );
      if (!context.mounted) return;
      if (!isCurrent()) return;
      if (confirmedState == requestedIsFollowing) {
        showSuccess(requestedIsFollowing);
        triggerCommunityRefresh(context);
      } else {
        showFailure(error.toString().contains('401')
            ? l10n.userProfileSignInToFollowToast
            : l10n.userProfileFollowUpdateFailedToast);
      }
      setBusy(false);
      return;
    }

    if (!context.mounted) return;
    if (!isCurrent()) return;
    if (mutation.pending) {
      setBusy(false);
      return;
    }

    if (mutation.isFollowing != requestedIsFollowing) {
      final requestedTarget =
          mutation.requestedIsFollowing ?? requestedIsFollowing;
      final confirmedState = await reconcileUncertainFollow(
        context,
        controller,
        profile,
        isCurrent,
      );
      if (!context.mounted) return;
      if (!isCurrent()) return;
      if (confirmedState == requestedTarget) {
        showSuccess(requestedTarget);
        triggerCommunityRefresh(context);
      } else {
        showFailure(l10n.userProfileFollowUpdateFailedToast);
      }
      setBusy(false);
      return;
    }

    if (!mutation.hasCanonicalCounters) {
      await controller.refreshFollowStateFromServer();
    }
    if (!context.mounted) return;
    if (!isCurrent()) return;

    showSuccess(controller.user?.isFollowing ?? mutation.isFollowing);
    triggerCommunityRefresh(context);
    await controller.loadStats(
      statsProvider: context.read<StatsProvider>(),
      forceRefresh: true,
    );
    if (!context.mounted) return;
    if (!isCurrent()) return;

    try {
      unawaited(
        prefetchOtherUserProfileData(
          context,
          walletAddress: profile.id,
          force: true,
          prefetchStatsSnapshot: false,
        ),
      );
    } catch (_) {
      // Prefetch failure does not roll back a completed follow action.
    }
    setBusy(false);
  }

  static void triggerCommunityRefresh(BuildContext context) {
    try {
      context.read<AppRefreshProvider>().triggerCommunity();
      context.read<AppRefreshProvider>().triggerProfile();
    } catch (_) {
      // A standalone profile may not have the global refresh provider.
    }
  }

  static Future<void> openSocialUrl(
    BuildContext context,
    String url,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!context.mounted) return;
    if (!opened) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
        ),
      );
    }
  }

  static Widget holdProfileUrl({
    required Widget child,
    required bool publicPreview,
    required String userId,
  }) {
    if (publicPreview) return child;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: userId,
      signalReady: false,
      child: child,
    );
  }

  static String? publicEntryPlaceLabel(
    BuildContext context, {
    required String userId,
  }) {
    try {
      return context
          .read<PublicEntityTakeoverProvider>()
          .publicPlaceLabelForCanonicalPath(
            type: 'profile',
            id: userId,
            pathname: Uri.base.path,
          );
    } catch (_) {
      // The takeover provider is absent outside an app-owned public entry.
      return null;
    }
  }

  static void signalPublicTakeoverFailed(
    BuildContext context, {
    required bool publicPreview,
    required String userId,
  }) {
    if (!context.mounted || publicPreview) return;
    try {
      unawaited(
        context.read<PublicEntityTakeoverProvider>().markEntityFailed(
              ShareEntityType.profile,
              userId,
            ),
      );
    } catch (_) {
      // A standalone app profile has no browser takeover to notify.
    }
  }

  static void signalPublicTakeoverResolved(
    BuildContext context, {
    required bool publicPreview,
    required String userId,
  }) {
    if (!context.mounted || publicPreview) return;
    try {
      unawaited(
        context
            .read<PublicEntityTakeoverProvider>()
            .markEntityResolvedNotFound(ShareEntityType.profile, userId),
      );
    } catch (_) {
      // A standalone app profile has no browser takeover to notify.
    }
  }

  static Future<void> report(
    BuildContext context, {
    required User? profile,
    required String requestedId,
  }) async {
    final submitted = await showReportContentDialog(
      context,
      targetType: 'user',
      targetId: profile?.id ?? requestedId,
      subject: profile?.name,
      detailsFallback: profile?.name,
      returnRoute: UserProfileNavigation.profileReturnRoute(
        context,
        requestedId: requestedId,
        resolvedId: profile?.id ?? '',
      ),
    );
    if (!context.mounted) return;
    if (submitted != true) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content:
            Text(AppLocalizations.of(context)!.userProfileReportSubmittedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  static Future<void> more(
    BuildContext context, {
    required bool viewerIsSubject,
    required bool isBlocked,
    required ShareTarget? shareTarget,
    required VoidCallback onBlock,
    required VoidCallback onUnblock,
    required VoidCallback onReport,
  }) async {
    if (viewerIsSubject) return;
    await showKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.profileMoreOptionsTitle,
      builder: (sheetContext) => ProfileMoreActionsSheet(
        onBlock: () {
          Navigator.of(sheetContext).pop();
          onBlock();
        },
        onUnblock: isBlocked
            ? () {
                Navigator.of(sheetContext).pop();
                onUnblock();
              }
            : null,
        onReport: () {
          Navigator.of(sheetContext).pop();
          onReport();
        },
        onCopyLink: shareTarget == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                unawaited(copyProfileLink(context, shareTarget));
              },
      ),
    );
  }

  static String formatCount(BuildContext context, int count) =>
      formatCompactCount(
        count,
        locale: Localizations.localeOf(context).toLanguageTag(),
      );

  static void showFigures(BuildContext context, BuildContext? target) {
    if (target == null) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
      ),
    );
  }

  static ProfileFacts facts(
    BuildContext context, {
    required User profile,
    required ProfilePackageController controller,
    required bool isOwn,
    required bool publicEntityView,
    required String requestedId,
  }) {
    final wallet = profile.messagingWallet;
    final publicStats =
        controller.package?.publicStats ?? const <String, int>{};
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: profile.walletAddress,
      profileId: profile.profileId,
    );
    final worksCount = controller.authoredArtworksTotal ??
        publicStats['authoredArtworks'] ??
        (!controller.worksLoadFailed && controller.artistDataLoaded
            ? controller.artistArtworks.length
            : null);
    final storedPostsCount = publicStats['posts'] ??
        (profile.postsCount > 0 ? profile.postsCount : null);
    final postsCount = controller.postsReadSucceeded
        ? ownerPostsTotal(
            controller.postsReadCount,
            storedPostsCount,
            complete: controller.postsReadAll,
          )
        : storedPostsCount;
    return ProfileFacts(
      user: profile,
      isOwn: isOwn,
      postsCount: postsCount,
      followersCount: publicStats['followers'] ??
          (profile.followersCount > 0 ? profile.followersCount : null),
      followingCount: publicStats['following'] ??
          (profile.followingCount > 0 ? profile.followingCount : null),
      worksCount: worksCount,
      placeLabel: publicEntityView
          ? publicEntryPlaceLabel(context, userId: requestedId)
          : null,
      onFollowers: wallet == null
          ? null
          : () => showFollowers(context, walletAddress: wallet),
      onFollowing: wallet == null
          ? null
          : () => showFollowing(context, walletAddress: wallet),
      onWorks: authorKey == null
          ? null
          : () => showArtworks(context, authorKey: authorKey),
    );
  }

  static Widget userWorksGallery(
    BuildContext context, {
    required User profile,
    required ProfilePackageController controller,
    required List<Map<String, dynamic>> items,
    required bool isOwn,
    required String source,
    required VoidCallback onRetry,
  }) {
    final profileFacts = facts(
      context,
      profile: profile,
      controller: controller,
      isOwn: isOwn,
      publicEntityView: false,
      requestedId: profile.id,
    );
    final workCount = profileFacts.worksCount;
    final countLabel = workCount != null && workCount > 0
        ? formatCount(context, workCount)
        : null;
    final ownWorks = !profile.isInstitution;
    final fallback = ProfileArtworkWallSection(
      items: items,
      countLabel: countLabel,
      ownWorks: ownWorks,
      totalCount: workCount,
      onViewAll: profileFacts.onWorks,
      isLoading: controller.isLoadingExtended,
      loadFailed: controller.worksLoadFailed,
      onRetry: onRetry,
      onOpen: (id) => openArtwork(context, id, source: source),
    );
    return GalleryPanel(
      worksWall: true,
      titleSquare: 8,
      hideWhenEmpty: true,
      topGap: 0,
      ownWorks: ownWorks,
      onRetry: controller.worksLoadFailed ? onRetry : null,
      fallback: fallback,
    );
  }

  static int? documentedArtworkCount(ProfilePackageController controller) =>
      controller.documentedArtworksTotal ??
      controller.package?.publicStats['documentedArtworks'] ??
      controller.package?.publicStats['publicStreetArtAdded'];

  static String? documentedArtworkProfileKey(User? profile) {
    if (profile == null) return null;
    final wallet = profile.walletAddress?.trim() ?? '';
    if (wallet.isNotEmpty) return wallet;
    final profileId = profile.profileId?.trim() ?? '';
    return profileId.isNotEmpty ? profileId : profile.id;
  }

  static Widget documentedWorksWall(
    BuildContext context, {
    required User profile,
    required ProfilePackageController controller,
    required String source,
    required VoidCallback onRetry,
  }) {
    final count = documentedArtworkCount(controller);
    final profileKey = documentedArtworkProfileKey(profile);
    return ProfileArtworkWallSection(
      title: AppLocalizations.of(context)!.profilePublicArtAddedTitle,
      items: controller.documentedArtworks,
      totalCount: controller.documentedArtworksTotal,
      countLabel: count == null
          ? null
          : ProfileScreenMethods.formatCount(context, count),
      slantedTitle: false,
      isLoading: controller.isLoadingExtended,
      loadFailed: controller.publicArtLoadFailed,
      onRetry: onRetry,
      onViewAll: profileKey == null
          ? null
          : () => showDocumentedArtworks(
                context,
                profileKey: profileKey,
                knownTotal: controller.documentedArtworksTotal,
              ),
      onOpen: (id) => openArtwork(context, id, source: source),
    );
  }

  static Widget ownerGallery(
    BuildContext context,
    WidgetBuilder builder,
  ) =>
      GalleryHostScope(
        type: GalleryHostType.profile,
        hostId: context.watch<ProfileProvider>().currentUser?.id,
        builder: builder,
      );

  static Widget collections(
    BuildContext context, {
    required Iterable<Map<String, dynamic>> entries,
    required String title,
    required bool isLoading,
    required bool loadFailed,
    VoidCallback? onRetry,
    VoidCallback? onViewAll,
    required void Function(String collectionId) openCollection,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final rows = <Widget>[];
    for (final data in entries) {
      final collection = ProfileCollectionShowcaseData.fromMap(
        data,
        fallbackTitle: l10n.userProfileCollectionFallbackTitle,
      );
      rows.add(
        ProfileCollectionRelationRow(
          title: collection.title,
          count: collection.artworkCount,
          recordId: collection.coverRecordId,
          imageUrl: collection.imageUrl,
          onOpen: collection.id == null || collection.id!.isEmpty
              ? null
              : () => openCollection(collection.id!),
        ),
      );
    }
    return ProfileRelationSection(
      title: title,
      rows: rows,
      isLoading: isLoading,
      loadFailed: loadFailed,
      onRetry: onRetry,
      onViewAll: onViewAll,
    );
  }

  static Widget events(
    BuildContext context, {
    required Iterable<Map<String, dynamic>> entries,
    required String title,
    required bool isLoading,
    required bool loadFailed,
    VoidCallback? onRetry,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final rows = <Widget>[];
    for (final data in entries) {
      final event = ProfileEventShowcaseData.fromMap(
        data,
        fallbackTitle: l10n.userProfileEventFallbackTitle,
      );
      final id = event.id;
      if (id == null || id.isEmpty) continue;
      final location = event.location?.trim();
      rows.add(
        ProfileEventRelationRow(
          title: event.title,
          dateLabel: event.startWall == null
              ? null
              : profileEventDayLabel(
                  event.startWall!,
                  Localizations.localeOf(context).toLanguageTag(),
                ),
          location: location == null || location.isEmpty ? null : location,
          recordId: id,
          imageUrl: event.imageUrl,
          onOpen: () => unawaited(
            CreatorShellNavigation.openEventDetailWorkspace(
              context,
              eventId: id,
              titleOverride: event.title,
            ),
          ),
        ),
      );
    }
    return ProfileRelationSection(
      title: title,
      rows: rows,
      isLoading: isLoading,
      loadFailed: loadFailed,
      onRetry: onRetry,
    );
  }

  static String _canonicalWallet(String walletAddress) {
    return WalletUtils.canonical(walletAddress);
  }

  static String _scopeCacheKey(
    String canonicalWallet, {
    AccountCacheScope? scope,
  }) {
    final captured = scope ?? AccountCacheScope.capture();
    return '${captured.account.length}:${captured.account}:'
        '${captured.generation}:$canonicalWallet';
  }

  static bool _isFresh(DateTime fetchedAt) {
    return clockForTesting().difference(fetchedAt) <= _prefetchCacheTtl;
  }

  static List<Map<String, dynamic>> _cloneRows(
    List<Map<String, dynamic>> rows,
  ) {
    return rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  static List<Map<String, dynamic>>? _prefetched(
    String walletAddress,
    _ProfileListCache cache, {
    required bool allowStale,
  }) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return null;
    final cacheKey = _scopeCacheKey(canonicalWallet);
    final cached = cache.entries[cacheKey];
    if (cached == null) return null;
    if (!allowStale && !_isFresh(cached.fetchedAt)) {
      return null;
    }
    return _cloneRows(cached.entries);
  }

  static List<Map<String, dynamic>>? getCachedFollowers(
    String walletAddress, {
    bool allowStale = true,
  }) =>
      _prefetched(
        walletAddress,
        _followers,
        allowStale: allowStale,
      );

  static List<Map<String, dynamic>>? getCachedFollowing(
    String walletAddress, {
    bool allowStale = true,
  }) =>
      _prefetched(
        walletAddress,
        _following,
        allowStale: allowStale,
      );

  static Future<List<Map<String, dynamic>>> fetchFollowersForWallet(
    String walletAddress, {
    bool force = false,
  }) =>
      _fetchProfileList(
        walletAddress,
        cache: _followers,
        force: force,
        load: (wallet) =>
            BackendApiService().getFollowers(walletAddress: wallet),
      );

  static Future<List<Map<String, dynamic>>> fetchFollowingForWallet(
    String walletAddress, {
    bool force = false,
  }) =>
      _fetchProfileList(
        walletAddress,
        cache: _following,
        force: force,
        load: (wallet) =>
            BackendApiService().getFollowing(walletAddress: wallet),
      );

  static Future<List<Map<String, dynamic>>> _fetchProfileList(
    String walletAddress, {
    required _ProfileListCache cache,
    required bool force,
    required Future<List<Map<String, dynamic>>> Function(String wallet) load,
  }) async {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) {
      return const <Map<String, dynamic>>[];
    }

    final scope = AccountCacheScope.capture();
    final cacheKey = _scopeCacheKey(canonicalWallet, scope: scope);
    final cached = cache.entries[cacheKey];
    if (!force && cached != null && _isFresh(cached.fetchedAt)) {
      return _cloneRows(cached.entries);
    }

    final existingInFlight = cache.inFlight[cacheKey];
    if (existingInFlight != null) {
      return existingInFlight;
    }

    final future = (() async {
      try {
        final rows = await load(canonicalWallet);
        if (!scope.isCurrent) {
          throw StateError('Authentication session changed');
        }
        final normalizedRows = _cloneRows(rows);
        cache.entries[cacheKey] = _ProfileListCacheEntry(
          entries: normalizedRows,
          fetchedAt: clockForTesting(),
        );
        return _cloneRows(normalizedRows);
      } finally {
        cache.inFlight.remove(cacheKey);
      }
    })();

    cache.inFlight[cacheKey] = future;
    return future;
  }

  static Future<void> prefetchOtherUserProfileData(
    BuildContext context, {
    required String walletAddress,
    bool force = false,
    bool prefetchStatsSnapshot = true,
  }) async {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return;
    final scope = AccountCacheScope.capture();
    final cacheKey = _scopeCacheKey(canonicalWallet, scope: scope);

    if (!force) {
      final inFlight = _profilePrefetchInFlight[cacheKey];
      if (inFlight != null) {
        await inFlight;
        return;
      }

      final lastPrefetchedAt = _profilePrefetchedAt[cacheKey];
      final followersCached = _followers.entries.containsKey(cacheKey);
      final followingCached = _following.entries.containsKey(cacheKey);
      if (lastPrefetchedAt != null &&
          _isFresh(lastPrefetchedAt) &&
          followersCached &&
          followingCached) {
        return;
      }
    }

    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final artworkProvider =
        Provider.of<ArtworkProvider>(context, listen: false);

    // Private content is the signed-in account's own; a wallet that survived a
    // sign-out is not.
    final includePrivate = profileProvider.isCurrentAccount(canonicalWallet);

    Future<void> runPrefetch() async {
      if (prefetchStatsSnapshot) {
        try {
          await profileProvider.refreshStats(
            forceRefresh: force,
            walletAddress: canonicalWallet,
          );
        } catch (_) {
          // Each cached profile list can still load without this stats snapshot.
        }
        try {
          await UserService.fetchAndUpdateUserStats(canonicalWallet);
        } catch (_) {
          // The profile lists below remain independently useful.
        }
      }

      await Future.wait<void>([
        (() async {
          try {
            await fetchFollowersForWallet(canonicalWallet, force: force);
          } catch (_) {
            // A failed followers prefetch does not block the other lists.
          }
        })(),
        (() async {
          try {
            await fetchFollowingForWallet(canonicalWallet, force: force);
          } catch (_) {
            // A failed following prefetch does not block the other lists.
          }
        })(),
        (() async {
          try {
            await artworkProvider.loadArtworksForWallet(
              canonicalWallet,
              force: force,
              includePrivateForWallet: includePrivate,
            );
          } catch (_) {
            // Profile artwork loading has its own retry path.
          }
        })(),
        (() async {
          try {
            final critical = await ProfilePackageService
                .prefetchPublicProfileCriticalPackage(
              canonicalWallet,
              forceRefresh: force,
            );
            if (critical != null) {
              unawaited(
                ProfilePackageService.prefetchPublicProfileExtendedPackage(
                  critical.user.id,
                  forceRefresh: force,
                  user: critical.user,
                ),
              );
            }
          } catch (_) {
            // Critical profile prefetch may fail without blocking the other reads.
          }
        })(),
      ]);
    }

    final inFlight = runPrefetch();
    _profilePrefetchInFlight[cacheKey] = inFlight;
    try {
      await inFlight;
      if (scope.isCurrent) _profilePrefetchedAt[cacheKey] = clockForTesting();
    } finally {
      _profilePrefetchInFlight.remove(cacheKey);
    }
  }

  static void showFollowers(BuildContext context, {String? walletAddress}) =>
      _openPeople(
        context,
        ProfilePeopleScreenKind.followers,
        walletAddress: walletAddress,
      );

  static void showFollowing(BuildContext context, {String? walletAddress}) =>
      _openPeople(
        context,
        ProfilePeopleScreenKind.following,
        walletAddress: walletAddress,
      );

  static void _openPeople(
    BuildContext context,
    ProfilePeopleScreenKind kind, {
    String? walletAddress,
  }) {
    final targetWallet = walletAddress?.trim();
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final resolvedWallet = (targetWallet != null && targetWallet.isNotEmpty)
        ? targetWallet
        : WalletUtils.coalesce(
            walletAddress: profileProvider.currentUser?.walletAddress,
            wallet: walletProvider.currentWalletAddress,
          );
    if (resolvedWallet.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final wallet = _canonicalWallet(resolvedWallet);
    final followers = kind == ProfilePeopleScreenKind.followers;

    Future<List<Map<String, dynamic>>> load(int page, {required bool force}) {
      if (page == 1) {
        return followers
            ? fetchFollowersForWallet(wallet, force: force)
            : fetchFollowingForWallet(wallet, force: force);
      }
      final api = BackendApiService();
      return followers
          ? api.getFollowers(
              walletAddress: wallet,
              page: page,
              limit: profilePeoplePageSize,
            )
          : api.getFollowing(
              walletAddress: wallet,
              page: page,
              limit: profilePeoplePageSize,
            );
    }

    ProfilePeopleScreen screen({required bool embedded}) => ProfilePeopleScreen(
          walletAddress: wallet,
          kind: kind,
          totalCount: _knownPeopleTotal(
            wallet,
            key: followers ? 'followers' : 'following',
          ),
          initialRows: followers
              ? getCachedFollowers(wallet)
              : getCachedFollowing(wallet),
          pageLoader: load,
          embedded: embedded,
        );

    unawaited(
      openInShell(
        context,
        title: followers
            ? l10n.userProfileFollowersStatLabel
            : l10n.userProfileFollowingStatLabel,
        page: screen(embedded: true),
        phonePage: screen(embedded: false),
      ),
    );
  }

  static int? _knownPeopleTotal(
    String wallet, {
    required String key,
  }) {
    final stats = ProfilePackageService.getCachedPackage(wallet)?.publicStats;
    if (stats == null || !stats.containsKey(key)) return null;
    final total = stats[key];
    return total != null && total >= 0 ? total : null;
  }

  static void showArtworks(
    BuildContext context, {
    required ArtworkAuthorKey authorKey,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final artworkProvider =
        Provider.of<ArtworkProvider>(context, listen: false);
    final activeWallet = Provider.of<ProfileProvider>(context, listen: false)
        .currentUser
        ?.walletAddress;
    final includePrivate = authorKey.isWallet &&
        WalletUtils.equals(activeWallet, authorKey.wallet);
    // Prime the author's artworks cache before modal open (non-blocking).
    try {
      unawaited(
        artworkProvider.loadArtworksForAuthor(
          authorKey,
          force: false,
          includePrivateForWallet: includePrivate,
        ),
      );
    } catch (_) {
      // Starting cache priming must not prevent the artwork sheet from opening.
    }

    showAccountKubusSheet<void>(
      context: context,
      title: l10n.userProfileArtworksTitle,
      titleContent: Consumer<ArtworkProvider>(
        builder: (context, provider, child) => Text(
          '${l10n.userProfileArtworksTitle} '
          '(${provider.publicArtworksForAuthor(authorKey).length})',
          style: KubusFamilyType.of(context).subheading,
        ),
      ),
      builder: (context) => _ArtworksSheet(
        authorKey: authorKey,
        includePrivateForWallet: includePrivate,
      ),
    );
  }

  static void showDocumentedArtworks(
    BuildContext context, {
    required String profileKey,
    required int? knownTotal,
    bool asOwner = false,
  }) {
    final title = AppLocalizations.of(context)!.profilePublicArtAddedTitle;
    showAccountKubusSheet<void>(
      context: context,
      title: title,
      titleContent: knownTotal == null
          ? null
          : Text(
              '$title ($knownTotal)',
              style: KubusFamilyType.of(context).subheading,
            ),
      builder: (context) => _DocumentedArtworksSheet(
        profileKey: profileKey,
        knownTotal: knownTotal,
        asOwner: asOwner,
      ),
    );
  }

  static void showCollections(BuildContext context) {
    showAccountKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.userProfileCollectionsTitle,
      builder: (context) => const _CollectionsSheet(),
    );
  }
}

class _DocumentedArtworksSheet extends StatefulWidget {
  const _DocumentedArtworksSheet({
    required this.profileKey,
    required this.knownTotal,
    required this.asOwner,
  });

  final String profileKey;
  final int? knownTotal;
  final bool asOwner;

  @override
  State<_DocumentedArtworksSheet> createState() =>
      _DocumentedArtworksSheetState();
}

class _DocumentedArtworksSheetState extends State<_DocumentedArtworksSheet> {
  static const int _pageSize = 20;

  late final AccountCacheScope _scope;
  final List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  final GlobalKey _nextPageFailureKey = GlobalKey();
  int _nextOffset = 0;
  int? _totalCount;
  bool _hasMore = true;
  bool _loading = false;
  bool _loaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _scope = AccountCacheScope.capture();
    _totalCount = widget.knownTotal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadPage());
    });
  }

  Future<void> _loadPage() async {
    if (_loading || !_scope.isCurrent) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await BackendApiService().getProfileArtworks(
        widget.profileKey,
        relationship: 'documented',
        limit: _pageSize,
        offset: _nextOffset,
        includeAuth: widget.asOwner,
      );
      if (!mounted || !_scope.isCurrent) return;
      if (!page.relationshipHonoured) {
        throw StateError('Documented artwork relationship was not honoured');
      }
      final visible = ProfilePackageService.publicProfileRecords(page.items);
      final filteredPrivateRecords = visible.length != page.items.length;
      final nextOffset = _nextOffset + page.items.length;
      final totalCount =
          filteredPrivateRecords ? null : page.total ?? _totalCount;
      setState(() {
        final seen = _items.map(_artworkId).whereType<String>().toSet();
        for (final item in visible) {
          final id = _artworkId(item);
          if (id == null) continue;
          if (seen.add(id)) _items.add(item);
        }
        _nextOffset = nextOffset;
        _totalCount = totalCount;
        _hasMore = page.items.isNotEmpty &&
            (totalCount == null
                ? page.items.length >= _pageSize
                : nextOffset < totalCount);
        _loading = false;
        _loaded = true;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || !_scope.isCurrent) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
      if (_items.isNotEmpty) _showNextPageFailure();
    }
  }

  /// The reader is at the end of the list: keep Retry in view there.
  void _showNextPageFailure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _nextPageFailureKey.currentContext;
      if (!mounted || target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  String? _artworkId(Map<String, dynamic> item) {
    for (final key in const <String>['id', 'artworkId', 'artwork_id']) {
      final id = item[key]?.toString().trim() ?? '';
      if (id.isNotEmpty) return id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Column(
      key: const ValueKey<String>('profile-documented-sheet'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_failed && _items.isEmpty) _ProfileSheetFailure(onRetry: _loadPage),
        if (!_loaded && !_failed)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: KubusSpace.s34),
            child: KubusPageLoading(),
          )
        else if (_items.isEmpty && _loaded && !_failed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s34),
            child: Text(
              l10n.artistGalleryEmptyTitle,
              style: type.subheading,
            ),
          )
        else if (_items.isNotEmpty)
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _items.length,
            separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
            itemBuilder: (context, index) =>
                buildProfilePublicArtworkRelationRow(
                  context,
                  _items[index],
                  onOpen: (id) => openArtwork(
                    context,
                    id,
                    source: 'profile_documented_artworks',
                  ),
                ) ??
                const SizedBox.shrink(),
          ),
        // A next page that failed is said where the reader asked for it.
        if (_failed && _items.isNotEmpty)
          KeyedSubtree(
            key: _nextPageFailureKey,
            child: _ProfileSheetFailure(onRetry: _loadPage),
          ),
        if (_loading && _items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
            child: Text(l10n.commonLoading, style: type.body),
          ),
        if (_hasMore && !_failed)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: InkWell(
              onTap: _loading ? null : () => unawaited(_loadPage()),
              focusColor: colors.active.withValues(alpha: 0.16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    l10n.artistPortfolioLoadMore,
                    style: type.link.copyWith(
                      color: colors.active,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ArtworksSheet extends StatelessWidget {
  const _ArtworksSheet({
    required this.authorKey,
    required this.includePrivateForWallet,
  });

  final ArtworkAuthorKey authorKey;
  final bool includePrivateForWallet;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<ArtworkProvider>(
      builder: (context, artworkProvider, child) {
        final artworks = artworkProvider.publicArtworksForAuthor(authorKey);
        final error = artworkProvider.authorListErrorFor(authorKey);
        final loading = artworkProvider.isLoading(authorKey.loadOperationKey);

        Future<void> retry() => artworkProvider.loadArtworksForAuthor(
              authorKey,
              force: true,
              includePrivateForWallet: includePrivateForWallet,
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (error != null && artworks.isNotEmpty)
              _ProfileSheetFailure(onRetry: retry),
            if (loading && artworks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: KubusSpace.s34),
                child: KubusPageLoading(),
              )
            else if (error != null && artworks.isEmpty)
              _ProfileSheetFailure(onRetry: retry)
            else if (artworks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpace.s34),
                child: Text(
                  l10n.artistGalleryEmptyTitle,
                  style: KubusFamilyType.of(context).subheading,
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: artworks.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: KubusSpace.s8),
                itemBuilder: (context, index) => _ArtworkSheetRow(
                  artwork: artworks[index],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ArtworkSheetRow extends StatelessWidget {
  const _ArtworkSheetRow({required this.artwork});

  final Artwork artwork;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final imageUrl = ArtworkMediaResolver.resolveCover(
      artwork: artwork,
      metadata: artwork.metadata,
      additionalUrls: artwork.galleryUrls,
    );
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => openArtwork(
          context,
          artwork.id,
          source: 'profile_methods',
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 55,
                  height: 55,
                  child: imageUrl == null
                      ? ArtworkCoverFallback(recordId: artwork.id, small: true)
                      : KubusCachedImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              ArtworkCoverFallback(
                            recordId: artwork.id,
                            small: true,
                          ),
                        ),
                ),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KubusFamilyBrandText(
                        artwork.title,
                        style: KubusFamilyType.of(context).rowTitle,
                      ),
                      if (artwork.reportedLikesCount != null) ...[
                        const SizedBox(height: KubusSpace.s8),
                        Text(
                          l10n.userProfileLikesLabel(artwork.likesCount),
                          style: KubusFamilyType.of(context).small,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionsSheet extends StatelessWidget {
  const _CollectionsSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.userProfileNoCollectionsTitle,
            style: KubusFamilyType.of(context).subheading,
          ),
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.userProfileNoCollectionsDescription,
            style: KubusFamilyType.of(context).body,
          ),
        ],
      ),
    );
  }
}

class _ProfileSheetFailure extends StatelessWidget {
  const _ProfileSheetFailure({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
        child: HomeMessage(
          AppLocalizations.of(context)!.commonDidNotLoad,
          retry: () => unawaited(onRetry()),
        ),
      );
}
