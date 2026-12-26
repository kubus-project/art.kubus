import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../widgets/navigation/kubus_place.dart';
import 'package:flutter/services.dart';
import '../../../core/public_entry_navigation.dart';
import '../../../widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../community/profile_section_order.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_count_format.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/wallet_utils.dart';
import '../../../utils/artwork_author_key.dart';
import '../../../widgets/states/kubus_product_states.dart';
import 'package:provider/provider.dart';
import '../../../models/profile_package.dart';
import '../../../models/user.dart';
import '../../../services/pending_action_executor.dart';
import '../../../services/user_service.dart';
import '../../../services/account_cache_store.dart';
import '../../../services/share/share_service.dart';
import '../../../services/public_entity_load_outcome.dart';
import '../../../services/share/share_types.dart';
import '../../../services/block_list_service.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../utils/artwork_navigation.dart';
import '../../../utils/profile_showcase_normalizer.dart';
import '../../../community/community_interactions.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/app_refresh_provider.dart';
import '../../../providers/community_interactions_provider.dart';
import '../../../providers/saved_items_provider.dart';
import '../../../providers/profile_package_controller.dart';
import '../../../providers/pending_action_provider.dart';
import '../../../providers/public_entity_takeover_provider.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../../screens/community/post_detail_screen.dart';
import '../../community/profile_posts_screen.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../services/socket_service.dart';
import '../../../screens/community/profile_screen_methods.dart';
import '../../../widgets/profile/profile_gone_body.dart';
import '../../../widgets/profile/profile_page_body.dart';
import '../../../widgets/profile/profile_facts.dart';
import '../../../widgets/profile/profile_opening.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../utils/user_profile_navigation.dart';
import '../../art/collection_detail_screen.dart';
import '../desktop_shell.dart';
import '../../../config/config.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../activity/advanced_analytics_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/report_content_dialog.dart';
import 'package:art_kubus/services/content_report_service.dart';
import '../../../widgets/profile/profile_achievements_preview_section.dart';
import '../../../widgets/public_entity_takeover_ready.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/community/community_post_media_carousel.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_sheet.dart';

/// Desktop user profile screen - viewing another user's profile
/// Clean card-based layout with follow/message actions
class UserProfileScreen extends StatefulWidget
    with
        DesktopPageHead
    // The cover runs under the menu to the window's edge.
    implements
        KubusIslandAware {
  final String userId;
  final String? username;
  final String? heroTag;
  final ProfilePackage? initialPackage;
  final Future<ProfilePackage?>? initialPackageFuture;
  final ProfileCriticalPackage? initialCriticalPackage;
  final Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>?
      initialCriticalPackageFuture;
  final Future<ProfileExtendedPackage?>? initialExtendedPackageFuture;
  final bool publicPreview;

  /// Another person belongs to Community; one's own preview to Profile.
  @override
  KubusPlace? get desktopPlace => publicPreview ? null : KubusPlace.community;

  @override
  DesktopHeadOwner desktopHeadOwner(double availableWidth) =>
      DesktopHeadOwner.shell;

  const UserProfileScreen({
    super.key,
    required this.userId,
    this.username,
    this.heroTag,
    this.initialPackage,
    this.initialPackageFuture,
    this.initialCriticalPackage,
    this.initialCriticalPackageFuture,
    this.initialExtendedPackageFuture,
    this.publicPreview = false,
  });

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  late ScrollController _scrollController;

  User? user;
  late final ProfilePackageController _profileController;
  bool isLoading = true;
  List<CommunityPost> _posts = [];
  bool _postsLoading = true;
  String? _postsError;

  bool _artistDataLoaded = false;
  bool _isFollowMutationInFlight = false;
  PendingActionProvider? _pendingActions;
  int _lastHandledPendingRevision = 0;

  /// Takes the focus after Retry, whose button is gone once loading starts.
  final _pageFocus = FocusNode(debugLabel: 'profile page');
  int? _publicStreetArtAddedCount;
  List<Map<String, dynamic>> _artistArtworks = [];
  List<Map<String, dynamic>> _documentedArtworks = const [];
  int? _authoredArtworksTotal;
  int? _authoredArtworksCounter;
  bool _authoredArtworksUnavailable = false;
  List<Map<String, dynamic>> _artistCollections = [];
  List<Map<String, dynamic>> _artistEvents = [];
  Object? _addressClaim;
  Object? _pendingAddressClaimRelease;
  String? _pageAddress;
  bool _pageAddressVisible = true;

  bool _canOpenAnalyticsForViewedUser() {
    final viewedId = user?.id.trim() ?? '';
    return viewedId.isNotEmpty &&
        Provider.of<ProfileProvider>(context, listen: false)
            .isCurrentAccount(viewedId);
  }

  void _openDesktopShellAwareScreen(Widget screen) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  void initState() {
    super.initState();
    // No scroll-driven paging here. The profile shows a bounded post preview
    // so the later achievements and owner tools stay reachable; the dedicated post-history
    // screen owns paging.
    _scrollController = RestoringScrollController();

    _profileController = ProfilePackageController(
      walletAddress: widget.userId,
      username: widget.username,
      initialCriticalPackage: widget.initialCriticalPackage,
      initialCriticalPackageFuture: widget.initialCriticalPackageFuture,
      initialExtendedPackageFuture: widget.initialExtendedPackageFuture,
      initialPackage: widget.initialPackage,
      initialPackageFuture: widget.initialPackageFuture,
      resolveFollowState: !widget.publicPreview,
    );
    _profileController.addListener(_syncProfileControllerState);
    _syncProfileControllerState();
    unawaited(_profileController.load(forceRefresh: widget.publicPreview));

    // The try/catch must live *inside* the async closure: wrapping the
    // invocation instead only guards the synchronous act of starting the
    // Future, so a connect() failure would escape as an uncaught zone error.
    if (!widget.publicPreview) {
      (() async {
        try {
          await SocketService().connect();
          if (!mounted) return;
          SocketService().addPostListener(_handleIncomingPost);
        } catch (_) {}
      })();
    }

    if (!widget.publicPreview) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          final wp = Provider.of<WalletProvider>(context, listen: false);
          wp.addListener(_onWalletChanged);
        } catch (_) {}
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.publicPreview) return;
    PendingActionProvider? pending;
    try {
      pending = context.read<PendingActionProvider>();
    } catch (_) {}
    if (identical(pending, _pendingActions)) return;
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _pendingActions = pending;
    _lastHandledPendingRevision = 0;
    pending?.addListener(_onPendingActionsChanged);
    _onPendingActionsChanged();
  }

  void _onPendingActionsChanged() {
    if (widget.publicPreview) return;
    final pending = _pendingActions;
    if (pending == null ||
        pending.settledRevision <= _lastHandledPendingRevision) {
      return;
    }
    final intent = pending.lastSettled;
    final target = user;
    if (target == null) return;
    _lastHandledPendingRevision = pending.settledRevision;
    if (intent == null ||
        intent.actionType != PendingActionType.follow ||
        pending.lastSettledResult?.outcome != PendingActionOutcome.completed ||
        !_matchesSettledFollowTarget(intent.targetId, target)) {
      return;
    }
    unawaited(_refreshSettledFollow());
  }

  bool _matchesSettledFollowTarget(String targetId, User profile) {
    final settledTarget = targetId.trim();
    final candidates = <String?>[profile.followTargetId, profile.id];
    return candidates.any((candidate) {
      final value = candidate?.trim() ?? '';
      return value.isNotEmpty &&
          (value == settledTarget || WalletUtils.equals(value, settledTarget));
    });
  }

  Future<void> _refreshSettledFollow() async {
    if (widget.publicPreview) return;
    final scope = AccountCacheScope.capture();
    final statsProvider = context.read<StatsProvider>();
    await _profileController.refreshFollowStateFromServer();
    if (!mounted || !scope.isCurrent) return;
    await _profileController.loadStats(
      statsProvider: statsProvider,
      forceRefresh: true,
    );
  }

  @override
  void dispose() {
    PublicEntryNavigation.instance.releasePageAddress(_addressClaim);
    PublicEntryNavigation.instance.releasePageAddress(
      _pendingAddressClaimRelease,
    );
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _profileController.removeListener(_syncProfileControllerState);
    _profileController.dispose();
    _scrollController.dispose();
    _pageFocus.dispose();
    try {
      Provider.of<WalletProvider>(
        context,
        listen: false,
      ).removeListener(_onWalletChanged);
    } catch (_) {}
    try {
      SocketService().removePostListener(_handleIncomingPost);
    } catch (_) {}
    super.dispose();
  }

  /// A critical load that failed without an answer. During a public takeover
  /// the web host shows its failed state (provider no-ops otherwise); the
  /// screen's own retry stays available in every case.
  void _signalPublicTakeoverFailed() {
    if (!mounted || widget.publicPreview) return;
    try {
      unawaited(
        context.read<PublicEntityTakeoverProvider>().markEntityFailed(
              ShareEntityType.profile,
              widget.userId,
            ),
      );
    } catch (_) {}
  }

  /// The profile does not exist. Its not-found state is on screen after this
  /// frame, so a pending public takeover can hand the page over to the app. It
  /// is an answer, not a failure: no Refresh, and the entity URL stays.
  void _signalPublicTakeoverResolved() {
    if (!mounted || widget.publicPreview) return;
    try {
      unawaited(
        context.read<PublicEntityTakeoverProvider>().markEntityResolvedNotFound(
              ShareEntityType.profile,
              widget.userId,
            ),
      );
    } catch (_) {}
  }

  void _retryCriticalLoad() {
    unawaited(_profileController.load(forceRefresh: true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pageFocus.requestFocus();
    });
  }

  void _retryExtendedLoad() {
    unawaited(_profileController.loadExtended(forceRefresh: true));
  }

  void _syncProfileControllerState() {
    if (!mounted) return;
    if (_profileController.criticalLoadFailedTransiently) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _signalPublicTakeoverFailed());
    } else if (_profileController.criticalLoadNotFound) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _signalPublicTakeoverResolved());
    }
    setState(() {
      user = _profileController.user;
      isLoading = _profileController.isLoadingCritical;
      _posts = _profileController.posts;
      _postsLoading = _profileController.postsLoading;
      _postsError = _profileController.postsError;
      final publicStats =
          _profileController.package?.publicStats ?? const <String, int>{};
      _publicStreetArtAddedCount = _profileController.documentedArtworksTotal ??
          publicStats['documentedArtworks'] ??
          publicStats['publicStreetArtAdded'];
      _artistArtworks = _profileController.artistArtworks;
      _documentedArtworks = _profileController.documentedArtworks;
      _authoredArtworksTotal = _profileController.authoredArtworksTotal;
      _authoredArtworksCounter =
          _profileController.package?.publicStats['authoredArtworks'];
      _authoredArtworksUnavailable = _profileController.worksLoadFailed;
      _artistCollections = _profileController.artistCollections;
      _artistEvents = _profileController.artistEvents;
      _artistDataLoaded = _profileController.artistDataLoaded;
    });
    _onPendingActionsChanged();
  }

  void _handleIncomingPost(Map<String, dynamic> data) async {
    if (widget.publicPreview) return;
    await _profileController.handleIncomingPostData(data);
  }

  void _onWalletChanged() async {
    try {
      final interactionsProvider =
          context.read<CommunityInteractionsProvider>();
      final savedItemsProvider = context.read<SavedItemsProvider>();
      if (!widget.publicPreview) {
        await _profileController.refreshFollowStateFromServer();
      }
      await _profileController.refreshPostInteractions(
        interactionsProvider: interactionsProvider,
        savedItemsProvider: savedItemsProvider,
      );
    } catch (e) {
      debugPrint('Failed to refresh post interactions on wallet change: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.publicPreview) _syncPageAddress();
    return GalleryHostScope(
      type: GalleryHostType.profile,
      hostId: user?.profileId,
      builder: (context) => Focus(
        focusNode: _pageFocus,
        autofocus: widget.publicPreview,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: (node, event) {
          if (widget.publicPreview &&
              event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _handleBack();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: _buildProfileWithGallery(context),
      ),
    );
  }

  Widget _buildProfileWithGallery(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final l10n = AppLocalizations.of(context)!;
    final isPublicEntityView = isCanonicalPublicEntityView(
      context,
      type: 'profile',
      id: widget.userId,
    );
    if (isLoading) return _unreadyPage(const KubusPageLoading.reading());

    if (user == null) {
      // The lookup may have failed while the profile exists: offer a retry
      // instead of reporting it as not found.
      return _unreadyPage(
        _profileController.criticalLoadFailedTransiently
            ? KubusStateView.reading(
                kind: KubusFailureKind.unknown,
                title: l10n.stateReadFailedTitle,
                onRetry: _retryCriticalLoad,
              )
            : const ProfileGoneBody(),
      );
    }

    final facts = _buildProfileFacts(isPublicEntityView);
    final sections = <ProfileSection, List<Widget>>{
      for (final section in publicProfileSections)
        section: _profileSectionWidgets(
          section,
          themeProvider: themeProvider,
          l10n: l10n,
        ),
    };
    final toolbarActions = <ProfileHeadAction>[
      if (_shareTarget != null)
        ProfileHeadAction(
          glyph: KubusGlyph.share,
          tooltip: l10n.userProfileShareTooltip,
          onPressed: _handleShare,
        ),
      if (!widget.publicPreview && _analyticsAvailable)
        ProfileHeadAction(
          glyph: KubusGlyph.chart,
          tooltip: l10n.navigationScreenAnalytics,
          onPressed: _handleAnalytics,
        ),
      if (!_viewerIsSubject && !widget.publicPreview)
        ProfileHeadAction(
          glyph: KubusGlyph.more,
          tooltip: l10n.userProfileMoreTooltip,
          onPressed: _showMoreOptions,
        ),
    ];
    final content = Scaffold(
      backgroundColor: isPublicEntityView
          ? KubusColorRoles.of(context).surface
          : Colors.transparent,
      body: CommunityMediaViewport(
        child: Stack(
          children: [
            Positioned.fill(
              child: ProfilePageBody(
                facts: facts,
                sectionOrder:
                    gallerySectionOrder(context, publicProfileSections)
                        .toList(growable: false),
                sectionWidgets: sections,
                scrollController: _scrollController,
                onRefresh: _handleRefresh,
                refreshColor: KubusColorRoles.of(context).active,
                desktopSurface: true,
                railOwnsBack: KubusIslandScope.railHasBackOf(context),
                viewerIsSubject: _viewerIsSubject,
                isFollowing: user!.isFollowing,
                isFollowLoading: _isFollowMutationInFlight,
                isFollowPending: _profileController.isFollowPending,
                showFollow:
                    widget.publicPreview || user!.followTargetId != null,
                showMessage: widget.publicPreview || user!.supportsMessaging,
                onFollow: () => unawaited(_toggleFollow()),
                onMessage: () => unawaited(_openConversation()),
                toolbarActions: toolbarActions,
                onBack: _handleBack,
                heroTag: widget.heroTag,
                publicPreview: widget.publicPreview,
              ),
            ),
            if (widget.publicPreview)
              Positioned(
                right: 40,
                bottom: KubusSpace.s34,
                child: ProfilePreviewBar(onExit: _handleBack),
              ),
          ],
        ),
      ),
    );
    if (widget.publicPreview) return content;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: widget.userId,
      child: content,
    );
  }

  String? get _documentedArtworksProfileKey {
    final profile = user;
    if (profile == null) return null;
    final wallet = profile.walletAddress?.trim() ?? '';
    if (wallet.isNotEmpty) return wallet;
    final profileId = profile.profileId?.trim() ?? '';
    return profileId.isNotEmpty ? profileId : profile.id;
  }

  ProfileFacts _buildProfileFacts(bool isPublicEntityView) {
    final profile = user!;
    final publicStats =
        _profileController.package?.publicStats ?? const <String, int>{};
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: profile.walletAddress,
      profileId: profile.profileId,
    );
    final worksCount = _authoredArtworksTotal ??
        _authoredArtworksCounter ??
        publicStats['authoredArtworks'] ??
        (!_profileController.worksLoadFailed && _artistDataLoaded
            ? _artistArtworks.length
            : null);
    final publicArtCount = _profileController.documentedArtworksTotal ??
        publicStats['documentedArtworks'] ??
        publicStats['publicStreetArtAdded'];
    final hasPublicWork = (worksCount != null && worksCount > 0) ||
        _documentedArtworks.isNotEmpty;

    return ProfileFacts(
      user: profile,
      postsCount: publicStats['posts'] ??
          (profile.postsCount > 0 ? profile.postsCount : null),
      followersCount: publicStats['followers'] ??
          (profile.followersCount > 0 ? profile.followersCount : null),
      followingCount: publicStats['following'] ??
          (profile.followingCount > 0 ? profile.followingCount : null),
      worksCount: worksCount,
      publicArtCount: publicArtCount,
      hasPublicWork: hasPublicWork,
      workAvailabilityKnown: !_profileController.worksLoadFailed &&
          (_artistDataLoaded ||
              worksCount != null ||
              publicStats.containsKey('authoredArtworks')),
      placeLabel: isPublicEntityView ? _publicEntryPlaceLabel() : null,
      onFollowers: () => ProfileScreenMethods.showFollowers(
        context,
        walletAddress: profile.id,
      ),
      onFollowing: () => ProfileScreenMethods.showFollowing(
        context,
        walletAddress: profile.id,
      ),
      onWorks: authorKey == null
          ? null
          : () => ProfileScreenMethods.showArtworks(
                context,
                authorKey: authorKey,
              ),
    );
  }

  List<Widget> _profileSectionWidgets(
    ProfileSection section, {
    required ThemeProvider themeProvider,
    required AppLocalizations l10n,
  }) {
    final profile = user!;
    final isArtist = profile.isArtist;
    final isInstitution = profile.isInstitution;
    final loading = _profileController.isLoadingExtended;
    final firstFailureSection = isArtist || isInstitution
        ? ProfileSection.work
        : ProfileSection.activity;
    if (_profileController.extendedReadFailedWithoutData) {
      if (section != firstFailureSection) return const <Widget>[];
      if (!loading) {
        return [
          HomeMessage(l10n.commonDidNotLoad, retry: _retryExtendedLoad),
        ];
      }
    }
    switch (section) {
      case ProfileSection.work:
        if (isInstitution && !isArtist) {
          final showEvents = loading ||
              _profileController.eventsLoadFailed ||
              _artistEvents.isNotEmpty;
          final showCollections = loading ||
              _profileController.collectionsLoadFailed ||
              _artistCollections.isNotEmpty;
          return [
            if (showEvents) _buildProfileEventsSection(l10n),
            if (showEvents && showCollections)
              const SizedBox(height: KubusSpace.s55),
            if (showCollections) _buildProfileCollectionsSection(l10n),
          ];
        }
        if ((isArtist && _hasProfileWorks) ||
            _profileController.worksLoadFailed ||
            _artistArtworks.isNotEmpty ||
            (_authoredArtworksTotal ?? _authoredArtworksCounter ?? 0) > 0) {
          return [_buildProfileWorksSection()];
        }
        return const <Widget>[];
      case ProfileSection.publicArt:
        final sections = <Widget>[];
        final publicArtCount = _publicStreetArtAddedCount;
        final documentedProfileKey = _documentedArtworksProfileKey;
        if (loading ||
            _profileController.publicArtLoadFailed ||
            _documentedArtworks.isNotEmpty ||
            (publicArtCount != null && publicArtCount > 0)) {
          sections.add(
            ProfileArtworkWallSection(
              title: l10n.profilePublicArtAddedTitle,
              items: _documentedArtworks,
              totalCount: _profileController.documentedArtworksTotal,
              countLabel:
                  publicArtCount == null ? null : _formatCount(publicArtCount),
              slantedTitle: false,
              isLoading: loading,
              loadFailed: _profileController.publicArtLoadFailed,
              onRetry: _retryExtendedLoad,
              onViewAll: documentedProfileKey == null
                  ? null
                  : () => ProfileScreenMethods.showDocumentedArtworks(
                        context,
                        profileKey: documentedProfileKey,
                        knownTotal: _profileController.documentedArtworksTotal,
                      ),
              onOpen: (id) => openArtwork(
                context,
                id,
                source: 'desktop_user_profile',
              ),
            ),
          );
        }
        if (isArtist ||
            (!isInstitution &&
                (loading ||
                    _profileController.collectionsLoadFailed ||
                    _artistCollections.isNotEmpty))) {
          if (loading ||
              _profileController.collectionsLoadFailed ||
              _artistCollections.isNotEmpty) {
            sections.addAll([
              const SizedBox(height: KubusSpace.s55),
              _buildProfileCollectionsSection(l10n),
            ]);
          }
          if (isArtist &&
              (loading ||
                  _profileController.eventsLoadFailed ||
                  _artistEvents.isNotEmpty)) {
            sections.addAll([
              const SizedBox(height: KubusSpace.s55),
              _buildProfileEventsSection(l10n),
            ]);
          }
        }
        return sections;
      case ProfileSection.activity:
        return [_buildPostsSection(themeProvider, l10n)];
      case ProfileSection.recognition:
        return [
          if (profile.showAchievements)
            _buildAchievementsSection(themeProvider, l10n),
        ];
      case ProfileSection.identity:
      case ProfileSection.stats:
      case ProfileSection.ownerTools:
        return const <Widget>[];
    }
  }

  bool get _hasProfileWorks {
    final galleryHasWorks =
        GalleryHostScope.maybeOf(context)?.published?.artworkIds.isNotEmpty ==
            true;
    return galleryHasWorks ||
        _artistArtworks.isNotEmpty ||
        (_authoredArtworksTotal ?? _authoredArtworksCounter ?? 0) > 0 ||
        !_artistDataLoaded ||
        _authoredArtworksUnavailable;
  }

  Widget _buildProfileWorksSection() {
    final facts = _buildProfileFacts(false);
    final workCount = facts.worksCount;
    final countLabel =
        workCount != null && workCount > 0 ? _formatCount(workCount) : null;
    final fallback = ProfileArtworkWallSection(
      items: _artistArtworks,
      countLabel: countLabel,
      isLoading: _profileController.isLoadingExtended,
      loadFailed: _profileController.worksLoadFailed,
      onRetry: _retryExtendedLoad,
      onOpen: (id) => openArtwork(
        context,
        id,
        source: 'desktop_user_profile',
      ),
    );
    return GalleryPanel(
      worksWall: true,
      titleSquare: 8,
      hideWhenEmpty: true,
      topGap: 0,
      worksCount: countLabel == null
          ? null
          : Text(countLabel, style: KubusFamilyType.of(context).small),
      onRetry: _profileController.worksLoadFailed ? _retryExtendedLoad : null,
      fallback: fallback,
    );
  }

  Widget _buildProfileCollectionsSection(AppLocalizations l10n) {
    final rows = <Widget>[];
    for (final data in _artistCollections) {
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
              : () => _openDesktopShellAwareScreen(
                    CollectionDetailScreen(collectionId: collection.id!),
                  ),
        ),
      );
    }
    return ProfileRelationSection(
      title: l10n.userProfileCollectionsTitle,
      rows: rows,
      isLoading: _profileController.isLoadingExtended,
      loadFailed: _profileController.collectionsLoadFailed,
      onRetry: _retryExtendedLoad,
    );
  }

  Widget _buildProfileEventsSection(AppLocalizations l10n) {
    final rows = <Widget>[];
    for (final data in _artistEvents) {
      final event = ProfileEventShowcaseData.fromMap(
        data,
        fallbackTitle: l10n.userProfileEventFallbackTitle,
        fallbackLocation: '',
      );
      if (event.id == null || event.id!.isEmpty) continue;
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
          recordId: event.id,
          imageUrl: event.imageUrl,
          onOpen: () => unawaited(
            CreatorShellNavigation.openEventDetailWorkspace(
              context,
              eventId: event.id!,
              titleOverride: event.title,
            ),
          ),
        ),
      );
    }
    return ProfileRelationSection(
      title: l10n.userProfileEventsTitle,
      rows: rows,
      isLoading: _profileController.isLoadingExtended,
      loadFailed: _profileController.eventsLoadFailed,
      onRetry: _retryExtendedLoad,
    );
  }

  Widget _holdProfileUrl(Widget child) {
    if (widget.publicPreview) return child;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: widget.userId,
      signalReady: false,
      child: child,
    );
  }

  void _handleBack() {
    // When this screen is shown inside DesktopShellScope (in-shell stack),
    // we must pop the shell stack instead of the app Navigator.
    final shellScope = DesktopShellScope.of(context);
    if (shellScope?.canPop ?? false) {
      shellScope!.popScreen();
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      // A link opened on this page: there is nothing behind it.
      navigator.pushReplacementNamed('/main');
    }
  }

  /// The public address of the viewed profile, when it has one.
  ShareTarget? get _shareTarget {
    final wallet = user?.walletAddress?.trim() ?? '';
    final profileId = user?.profileId?.trim() ?? '';
    if (wallet.isEmpty && profileId.isEmpty) return null;
    return ShareTarget.profile(
      walletAddress: wallet.isEmpty ? null : wallet,
      profileId: wallet.isEmpty ? profileId : null,
      title: user?.name,
    );
  }

  void _syncPageAddress() {
    final target = _shareTarget;
    final nextAddress = target == null
        ? null
        : ShareService()
            .buildShareUrl(
              target,
              locale: Localizations.localeOf(context).languageCode,
            )
            .path;
    final shell = DesktopShellScope.of(context);
    final visible = shell?.isCurrentScreen?.call(widget) ?? true;
    final changed =
        nextAddress != _pageAddress || visible != _pageAddressVisible;

    _pageAddress = nextAddress;
    _pageAddressVisible = visible;
    if (nextAddress == null) {
      final claim = _addressClaim;
      if (claim != null) {
        _addressClaim = null;
        _pendingAddressClaimRelease = claim;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          PublicEntryNavigation.instance.releasePageAddress(claim);
          if (identical(_pendingAddressClaimRelease, claim)) {
            _pendingAddressClaimRelease = null;
          }
        });
      }
      return;
    }

    _addressClaim ??= PublicEntryNavigation.instance.claimPageAddress(
      context,
      address: () => _pageAddressVisible ? _pageAddress : null,
      restore: (_) => false,
    );
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) PublicEntryNavigation.instance.visibilityChanged();
      });
    }
  }

  void _handleShare() {
    final target = _shareTarget;
    if (target == null) return;
    ShareService().showShareSheet(
      context,
      target: target,
      sourceScreen: 'desktop_user_profile',
    );
  }

  Future<void> _copyProfileLink(ShareTarget target) async {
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
      debugPrint('DesktopUserProfileScreen: failed to copy link: $e');
      copied = false;
    }
    if (!mounted) return;
    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(copied
            ? l10n.userProfileLinkCopiedToast
            : l10n.commonActionFailedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _handleAnalytics() {
    final wallet = user?.id.toString().trim() ?? '';
    if (wallet.isEmpty) return;
    _openAnalyticsDialog(wallet);
  }

  bool get _analyticsAvailable =>
      AppConfig.isFeatureEnabled('analytics') &&
      _canOpenAnalyticsForViewedUser();

  String? _publicEntryPlaceLabel() {
    try {
      return context
          .read<PublicEntityTakeoverProvider>()
          .publicPlaceLabelForCanonicalPath(
            type: 'profile',
            id: widget.userId,
            pathname: Uri.base.path,
          );
    } catch (_) {
      return null;
    }
  }

  bool get _viewerIsSubject =>
      UserProfileNavigation.isCurrentUser(context, widget.userId) ||
      UserProfileNavigation.isCurrentUser(context, user?.id);

  Widget _unreadyPage(Widget body) {
    final pushed = !KubusIslandScope.railHasBackOf(context) &&
        ((DesktopShellScope.of(context)?.canPop ?? false) ||
            (ModalRoute.of(context)?.canPop ?? false));
    return _holdProfileUrl(Scaffold(
      backgroundColor: KubusFamilyColors.of(context).ground,
      body: Column(
        children: [
          if (pushed)
            Padding(
              // Where every family page has its Back.
              padding: EdgeInsets.only(
                left:
                    KubusGrid.forWidth(MediaQuery.sizeOf(context).width).gutter,
                top: KubusFamilySquare.top,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: HomeSquare(
                  KubusGlyph.back,
                  AppLocalizations.of(context)!.commonBack,
                  _handleBack,
                  key: const Key('page_back'),
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: KubusIslandScope.maybeOf(context)?.uprightInset ?? 0,
              ),
              child: body,
            ),
          ),
          // Public view keeps its way out while the page is read, or failed.
          if (widget.publicPreview)
            Padding(
              padding: const EdgeInsets.only(right: 40, bottom: KubusSpace.s34),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ProfilePreviewBar(onExit: _handleBack),
              ),
            ),
        ],
      ),
    ));
  }

  void _openAnalyticsDialog(String wallet) {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog<void>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return KubusAlertDialog(
          backgroundColor: scheme.surface,
          title: Text(
            l10n.navigationScreenAnalytics,
            style: KubusTypography.inter(fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Open the unified analytics experience and choose the context to land on first.',
                style: KubusTypography.inter(
                  fontSize: 13,
                  color: scheme.onSurface.withValues(alpha: 0.75),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.person_outline, color: scheme.primary),
                title: Text(
                  l10n.profileAnalyticsProfileTitle,
                  style: KubusTypography.inter(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Profile reach, follower growth, views, and public signals.',
                  style: KubusTypography.inter(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(dialogContext);
                  _openDesktopShellAwareScreen(
                    AdvancedAnalyticsScreen(
                      statType: '',
                      walletAddress: wallet,
                      initialContext: AnalyticsExperienceContext.profile,
                      contexts: const <AnalyticsExperienceContext>[
                        AnalyticsExperienceContext.profile,
                        AnalyticsExperienceContext.community,
                      ],
                    ),
                  );
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.forum_outlined, color: scheme.secondary),
                title: Text(
                  l10n.profileAnalyticsCommunityTitle,
                  style: KubusTypography.inter(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Community posting and engagement metrics in the same analytics surface.',
                  style: KubusTypography.inter(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(dialogContext);
                  _openDesktopShellAwareScreen(
                    AdvancedAnalyticsScreen(
                      statType: '',
                      walletAddress: wallet,
                      initialContext: AnalyticsExperienceContext.community,
                      contexts: const <AnalyticsExperienceContext>[
                        AnalyticsExperienceContext.profile,
                        AnalyticsExperienceContext.community,
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.commonClose),
            ),
          ],
        );
      },
    );
  }

  /// Identity hero: the cover is the canvas, the avatar and the glass identity
  /// plate sit on it, and Follow/Message belong to the same composition —
  /// the same authored system the mobile profile uses.
  ///
  /// There is deliberately no outer card around it. Wrapping a cover in a
  /// bordered surface produced the card-in-card look that made the old header
  /// read as four unrelated bands.
  Widget _buildAchievementsSection(
    ThemeProvider themeProvider,
    AppLocalizations l10n,
  ) {
    if (!(user?.showAchievements ?? true)) {
      return const SizedBox.shrink();
    }

    return ProfileAchievementsPreviewSection(
      mode: ProfileAchievementsPreviewMode.publicProfile,
      compact: true,
      dataState: _profileController.achievementPreviewDataState,
      publicProgress: _profileController.package?.achievementProgress,
      publicDefinitions: _profileController.package?.achievementDefinitions,
      onRetry: _retryExtendedLoad,
      // Visitors should not scroll past an empty-state card for a
      // section the profile owner has no content in.
      showWhenEmpty: false,
    );
  }

  /// A bounded preview, never a feed: the complete history has its own screen,
  /// so the later achievements and owner tools stay reachable.
  Widget _buildPostsSection(
    ThemeProvider themeProvider,
    AppLocalizations l10n,
  ) {
    return ProfilePostsPreviewBlock(
      desktop: true,
      posts: _posts,
      isLoading: _postsLoading,
      error: _profileController.postsLoadFailed
          ? l10n.commonDidNotLoad
          : _postsError,
      totalCount: _buildProfileFacts(false).postsCount,
      accentColor: themeProvider.accentColor,
      onRetry: () async => _retryExtendedLoad(),
      onOpenPost: (target) =>
          _openDesktopShellAwareScreen(PostDetailScreen(post: target)),
      onViewAll: () {
        final shellScope = DesktopShellScope.of(context);
        final postsScreen = ProfilePostsScreen(
          userId: widget.userId,
          username: user?.username,
          displayName: user?.name,
          publicOnly: true,
          embedded: shellScope != null,
        );
        _openDesktopShellAwareScreen(
          shellScope == null
              ? postsScreen
              : DesktopSubScreen(
                  title: l10n.userProfilePostsTitle,
                  child: postsScreen,
                ),
        );
      },
    );
  }

  // Helper methods
  Future<void> _handleRefresh() async {
    await _profileController.refresh();
    final profile = user;
    if (!mounted || profile == null) return;
    try {
      await ProfileScreenMethods.prefetchOtherUserProfileData(
        context,
        walletAddress: profile.id,
        force: true,
        prefetchStatsSnapshot: false,
      );
    } catch (_) {}
  }

  Future<void> _loadUserStats({
    bool skipFollowersOverwrite = false,
    bool forceRefresh = false,
  }) async {
    await _profileController.loadStats(
      statsProvider: context.read<StatsProvider>(),
      skipFollowersOverwrite: skipFollowersOverwrite,
      forceRefresh: forceRefresh,
    );
  }

  Future<void> _toggleFollow() async {
    if (widget.publicPreview) return;
    final profile = user;
    if (profile == null ||
        _isFollowMutationInFlight ||
        _profileController.isFollowPending) {
      return;
    }

    final scope = AccountCacheScope.capture();
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonFollow.toLowerCase(),
      returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
        context,
        ShareEntityType.profile,
        widget.userId,
        '/u/${Uri.encodeComponent(widget.userId)}',
      ),
      actionType: PendingActionType.follow,
      targetType: PendingActionTargetType.user,
      targetId: profile.followTargetId ?? profile.id,
      targetLabel: profile.name,
      sourceScreen: 'desktop_user_profile',
    );
    if (!authenticated || !mounted || !scope.isCurrent) return;
    final messenger = ScaffoldMessenger.of(context);
    final theme = Theme.of(context);
    final requestedIsFollowing = !profile.isFollowing;

    setState(() => _isFollowMutationInFlight = true);

    UserFollowMutationResult mutation;
    try {
      mutation = await _profileController.toggleFollow() ??
          (throw StateError('The profile is unavailable for following.'));
    } catch (e) {
      if (!scope.isCurrent) {
        if (mounted) setState(() => _isFollowMutationInFlight = false);
        return;
      }
      debugPrint('Failed to toggle follow: $e');
      if (!mounted) return;

      final confirmedState = await _reconcileUncertainFollow(profile);
      if (!mounted || !scope.isCurrent) {
        if (mounted) setState(() => _isFollowMutationInFlight = false);
        return;
      }
      if (confirmedState == requestedIsFollowing) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(requestedIsFollowing
                ? l10n.userProfileNowFollowingToast(profile.name)
                : l10n.userProfileUnfollowedToast(profile.name)),
            duration: const Duration(seconds: 2),
          ),
        );
        _triggerCommunityRefresh();
      } else {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              e.toString().contains('401')
                  ? l10n.userProfileSignInToFollowToast
                  : l10n.userProfileFollowUpdateFailedToast,
            ),
            backgroundColor: theme.colorScheme.error,
          ),
        );
      }

      if (mounted) {
        setState(() => _isFollowMutationInFlight = false);
      }
      return;
    }

    if (!mounted || !scope.isCurrent) {
      if (mounted) setState(() => _isFollowMutationInFlight = false);
      return;
    }

    if (mutation.pending) {
      if (mounted) {
        setState(() => _isFollowMutationInFlight = false);
      }
      return;
    }

    if (mutation.isFollowing != requestedIsFollowing) {
      final requestedTarget =
          mutation.requestedIsFollowing ?? requestedIsFollowing;
      final confirmedState = await _reconcileUncertainFollow(profile);
      if (!mounted || !scope.isCurrent) {
        if (mounted) setState(() => _isFollowMutationInFlight = false);
        return;
      }
      if (confirmedState == requestedTarget) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(requestedTarget
                ? l10n.userProfileNowFollowingToast(profile.name)
                : l10n.userProfileUnfollowedToast(profile.name)),
            duration: const Duration(seconds: 2),
          ),
        );
        _triggerCommunityRefresh();
      } else {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.userProfileFollowUpdateFailedToast),
            backgroundColor: theme.colorScheme.error,
          ),
        );
      }
      if (mounted) {
        setState(() => _isFollowMutationInFlight = false);
      }
      return;
    }

    if (!mutation.hasCanonicalCounters) {
      await _refreshFollowStateFromServer();
    }

    if (!mounted || !scope.isCurrent) {
      if (mounted) setState(() => _isFollowMutationInFlight = false);
      return;
    }

    final effectiveFollowState = user?.isFollowing ?? mutation.isFollowing;

    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(
          effectiveFollowState
              ? l10n.userProfileNowFollowingToast(user!.name)
              : l10n.userProfileUnfollowedToast(user!.name),
        ),
        duration: const Duration(seconds: 2),
      ),
    );

    _triggerCommunityRefresh();

    await _loadUserStats(forceRefresh: true);
    if (!mounted || !scope.isCurrent) {
      if (mounted) setState(() => _isFollowMutationInFlight = false);
      return;
    }

    try {
      unawaited(
        ProfileScreenMethods.prefetchOtherUserProfileData(
          context,
          walletAddress: user!.id,
          force: true,
          prefetchStatsSnapshot: false,
        ),
      );
    } catch (_) {}

    if (mounted) {
      setState(() => _isFollowMutationInFlight = false);
    }
  }

  Future<void> _refreshFollowStateFromServer() async {
    await _profileController.refreshFollowStateFromServer();
  }

  Future<bool?> _reconcileUncertainFollow(User profile) async {
    final state = await _profileController.reconcileFollowState();
    if (profile.walletAddress != null) {
      await _loadUserStats(skipFollowersOverwrite: true, forceRefresh: true);
    }
    return state;
  }

  void _triggerCommunityRefresh() {
    try {
      context.read<AppRefreshProvider>().triggerCommunity();
      context.read<AppRefreshProvider>().triggerProfile();
    } catch (_) {}
  }

  Future<void> _openConversation() async {
    // A conversation is addressed to the wallet, or to the account UUID of a
    // walletless account. With neither there is no target, so nothing is sent.
    final messageTarget = user?.messageTargetId;
    if (user?.supportsMessaging != true || messageTarget == null) return;
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.participant,
      context,
      actionLabel: l10n.userProfileMessageButtonLabel.toLowerCase(),
      returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
        context,
        ShareEntityType.profile,
        widget.userId,
        '/u/${Uri.encodeComponent(widget.userId)}',
      ),
    );
    if (!authenticated || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final chatAuth =
        Provider.of<ProfileProvider>(context, listen: false).isSignedIn;

    try {
      final outcome = await ProfilePackageController.openConversation(
        context: context,
        targetId: messageTarget,
        displayName: user!.name,
        avatarUrl: user!.profileImageUrl,
      );
      if (!mounted) return;
      if (outcome == null) return;
      if (outcome.recipientUnavailable) {
        if (mounted) {
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.messagingRecipientUnavailableToast)),
          );
        }
        return;
      }
      if (outcome.conversation == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(chatAuth
                ? l10n.userProfileConversationOpenFailedToast
                : l10n.userProfileMessageLoginRequiredToast),
          ),
        );
      }
    } catch (e) {
      debugPrint('DesktopUserProfileScreen: failed to open conversation: $e');
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.userProfileConversationOpenGenericErrorToast),
        ),
      );
    }
  }

  void _showMoreOptions() {
    if (_viewerIsSubject) return;
    final shareTarget = _shareTarget;
    showKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.profileMoreOptionsTitle,
      builder: (sheetContext) => ProfileMoreActionsSheet(
        onBlock: () {
          Navigator.of(sheetContext).pop();
          _confirmBlockUser();
        },
        onReport: () {
          Navigator.of(sheetContext).pop();
          _showReportDialog();
        },
        onCopyLink: shareTarget == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                unawaited(_copyProfileLink(shareTarget));
              },
      ),
    );
  }

  void _confirmBlockUser() {
    final l10n = AppLocalizations.of(context)!;
    // The wallet when the account has one, else its account UUID. The profile
    // row id is never a block key: feeds match blocks against authorWallet or
    // authorUserId.
    final targetId = WalletUtils.canonical(user?.messageTargetId ?? '');
    if (targetId.isEmpty) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.userProfileUnableToBlockToast)),
      );
      return;
    }

    showKubusDialog(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.userProfileBlockDialogTitle(user?.name ?? targetId)),
        content: Text(l10n.userProfileBlockDialogDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            style: kubusDestructiveStyle(dialogContext),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final stillSame = kubusSameAccount(context);
              try {
                await BlockListService().blockWallet(targetId);
              } catch (e) {
                debugPrint(
                  'DesktopUserProfileScreen: failed to block user: $e',
                );
                // The answer is said even when the dialog is already gone.
                if (!mounted || !stillSame()) return;
                if (dialogContext.mounted) closeKubusRoute(dialogContext);
                messenger.showKubusSnackBar(
                  SnackBar(content: Text(l10n.userProfileBlockFailedToast)),
                );
                return;
              }

              // The answer is said even when the dialog is already gone.
              if (!mounted || !stillSame()) return;
              if (dialogContext.mounted) closeKubusRoute(dialogContext);
              messenger.showKubusSnackBar(
                SnackBar(
                  content: Text(
                    l10n.userProfileBlockedToast(user?.name ?? targetId),
                  ),
                  action: SnackBarAction(
                    label: l10n.commonUndo,
                    onPressed: () => BlockListService().unblockWallet(targetId),
                  ),
                ),
              );
            },
            child: Text(l10n.userProfileBlockButtonLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _showReportDialog() async {
    final draft = await showReportContentDialog(
      context,
      subject: user?.name,
    );
    if (draft == null || !mounted) return;
    await _submitReport(draft);
  }

  Future<void> _submitReport(ContentReportDraft draft) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final targetWallet = WalletUtils.canonical(user?.id ?? widget.userId);

    if (targetWallet.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    try {
      await CommunityService.reportUser(
        targetWallet,
        draft,
        subjectName: user?.name,
      );
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.userProfileReportSubmittedToast),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.commonActionFailedToast),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  String _formatCount(int count) {
    return formatCompactCount(
      count,
      locale: Localizations.localeOf(context).toLanguageTag(),
    );
  }
}
