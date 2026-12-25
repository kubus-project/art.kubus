import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../widgets/navigation/kubus_family_header.dart';
import '../../../widgets/inline_loading.dart';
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
import '../../../utils/app_color_utils.dart';
import '../../../utils/profile_showcase_normalizer.dart';
import '../../../community/community_interactions.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/app_refresh_provider.dart';
import '../../../providers/artwork_provider.dart';
import '../../../providers/community_interactions_provider.dart';
import '../../../providers/saved_items_provider.dart';
import '../../../providers/profile_package_controller.dart';
import '../../../providers/pending_action_provider.dart';
import '../../../providers/public_entity_takeover_provider.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/user_activity_status_line.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../../widgets/empty_state_card.dart';
import '../../../widgets/profile_artist_info_fields.dart';
import '../../../screens/community/post_detail_screen.dart';
import '../../../widgets/profile/profile_posts_preview_section.dart';
import '../../community/profile_posts_screen.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../services/socket_service.dart';
import '../../../screens/community/profile_screen_methods.dart';
import '../../../widgets/detail/expandable_detail_text.dart';
import '../../../widgets/detail/profile_relationship_actions.dart';
import '../../../widgets/profile/profile_gone_body.dart';
import '../../../widgets/profile/profile_identity_hero.dart';
import '../../../utils/kubus_entity_semantics.dart';
import '../../../widgets/common/kubus_entity_card.dart';
import '../../../widgets/detail/profile_identity_block.dart';
import '../../../widgets/detail/profile_utility_actions.dart';
import '../../../utils/app_animations.dart';
import '../../../utils/user_profile_navigation.dart';
import '../components/desktop_widgets.dart';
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
import '../../../widgets/common/kubus_account_watch.dart';

const double _kProfileOverlayMaxWidth = 920.0;

/// Desktop user profile screen - viewing another user's profile
/// Clean card-based layout with follow/message actions
class UserProfileScreen extends StatefulWidget {
  final String userId;
  final String? username;
  final String? heroTag;
  final ProfilePackage? initialPackage;
  final Future<ProfilePackage?>? initialPackageFuture;
  final ProfileCriticalPackage? initialCriticalPackage;
  final Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>?
      initialCriticalPackageFuture;
  final Future<ProfileExtendedPackage?>? initialExtendedPackageFuture;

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
  });

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late ScrollController _scrollController;

  User? user;
  late final ProfilePackageController _profileController;
  bool isLoading = true;
  List<CommunityPost> _posts = [];
  bool _postsLoading = true;
  String? _postsError;

  bool _artistDataLoading = false;
  bool _artistDataLoaded = false;
  bool _isFollowMutationInFlight = false;
  PendingActionProvider? _pendingActions;
  int _lastHandledPendingRevision = 0;

  /// Takes the focus after Retry, whose button is gone once loading starts.
  final _pageFocus = FocusNode(debugLabel: 'profile page');
  int _publicStreetArtAddedCount = 0;
  List<Map<String, dynamic>> _artistArtworks = [];
  List<Map<String, dynamic>> _documentedArtworks = const [];
  int? _authoredArtworksTotal;
  int? _authoredArtworksCounter;
  bool _authoredArtworksUnavailable = false;
  List<Map<String, dynamic>> _artistCollections = [];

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
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    // No scroll-driven paging here. The profile shows a bounded post preview
    // so the later achievements and owner tools stay reachable; the dedicated post-history
    // screen owns paging.
    _scrollController = RestoringScrollController();

    _animationController.forward();
    _profileController = ProfilePackageController(
      walletAddress: widget.userId,
      username: widget.username,
      initialCriticalPackage: widget.initialCriticalPackage,
      initialCriticalPackageFuture: widget.initialCriticalPackageFuture,
      initialExtendedPackageFuture: widget.initialExtendedPackageFuture,
      initialPackage: widget.initialPackage,
      initialPackageFuture: widget.initialPackageFuture,
    );
    _profileController.addListener(_syncProfileControllerState);
    _syncProfileControllerState();
    unawaited(_profileController.load());

    // The try/catch must live *inside* the async closure: wrapping the
    // invocation instead only guards the synchronous act of starting the
    // Future, so a connect() failure would escape as an uncaught zone error.
    (() async {
      try {
        await SocketService().connect();
        if (!mounted) return;
        SocketService().addPostListener(_handleIncomingPost);
      } catch (_) {}
    })();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final wp = Provider.of<WalletProvider>(context, listen: false);
        wp.addListener(_onWalletChanged);
      } catch (_) {}
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _profileController.removeListener(_syncProfileControllerState);
    _profileController.dispose();
    _animationController.dispose();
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
    if (!mounted) return;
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
    if (!mounted) return;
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
      _publicStreetArtAddedCount = _profileController.publicArtDocumentedCount;
      _artistArtworks = _profileController.artistArtworks;
      _documentedArtworks = _profileController.documentedArtworks;
      _authoredArtworksTotal = _profileController.authoredArtworksTotal;
      _authoredArtworksCounter =
          _profileController.package?.publicStats['authoredArtworks'];
      _authoredArtworksUnavailable =
          _profileController.package?.extended?.authoredArtworksUnavailable ??
              false;
      _artistCollections = _profileController.artistCollections;
      _artistDataLoaded = _profileController.artistDataLoaded;
      _artistDataLoading = _profileController.artistDataLoading;
    });
    _onPendingActionsChanged();
  }

  void _handleIncomingPost(Map<String, dynamic> data) async {
    await _profileController.handleIncomingPostData(data);
  }

  void _onWalletChanged() async {
    try {
      final interactionsProvider =
          context.read<CommunityInteractionsProvider>();
      final savedItemsProvider = context.read<SavedItemsProvider>();
      await _profileController.refreshFollowStateFromServer();
      await _profileController.refreshPostInteractions(
        interactionsProvider: interactionsProvider,
        savedItemsProvider: savedItemsProvider,
      );
    } catch (e) {
      debugPrint('Failed to refresh post interactions on wallet change: $e');
    }
  }

  @override
  Widget build(BuildContext context) => GalleryHostScope(
        type: GalleryHostType.profile,
        hostId: user?.profileId,
        builder: (context) => Focus(
          focusNode: _pageFocus,
          skipTraversal: true,
          includeSemantics: false,
          child: _buildProfileWithGallery(context),
        ),
      );

  Widget _buildProfileWithGallery(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final l10n = AppLocalizations.of(context)!;
    final animationTheme = context.animationTheme;
    final isCommunityOverlay =
        DesktopProfilePresentationScope.maybeOf(context) ==
            DesktopProfilePresentation.communityOverlay;
    final isPublicEntityView = isCanonicalPublicEntityView(
      context,
      type: 'profile',
      id: widget.userId,
    );
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktopPane = !isCommunityOverlay && screenWidth >= 1200;
    // Frozen standalone public-profile boards use a 390 px reading pane. The
    // host canvas does not turn that pane into a two-column content grid.
    final isLarge = screenWidth >= 1200 && !isDesktopPane;

    if (isLoading) return _unreadyPage(const KubusPageLoading.reading());

    if (user == null) {
      // The lookup may have failed while the profile exists: offer a retry
      // instead of reporting it as not found.
      return _unreadyPage(
        _profileController.criticalLoadFailedTransiently
            ? KubusStateView.reading(
                kind: KubusFailureKind.unknown,
                title: l10n.stateReadFailedTitle,
                description: l10n.userProfileLoadFailedBody,
                onRetry: _retryCriticalLoad,
              )
            : const ProfileGoneBody(),
      );
    }

    final isArtist = user!.isArtist;
    final isInstitution = user!.isInstitution;

    final content = Scaffold(
      backgroundColor: Colors.transparent,
      body: CommunityMediaViewport(
          child: AnimatedBuilder(
        animation: _animationController,
        builder: (context, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: _animationController,
              curve: animationTheme.fadeCurve,
            ),
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              color: KubusColorRoles.of(context).active,
              child: SingleChildScrollView(
                key: PageStorageKey<String>('profile:${widget.userId}'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  isCommunityOverlay
                      ? KubusSpacing.xl
                      : (isDesktopPane ? 20 : KubusSpacing.lg),
                  isCommunityOverlay ? KubusSpacing.lg : KubusSpacing.none,
                  isCommunityOverlay
                      ? KubusSpacing.xl
                      : (isDesktopPane ? 20 : KubusSpacing.lg),
                  isCommunityOverlay ? KubusSpacing.xl : KubusSpacing.lg,
                ),
                child: Align(
                  alignment:
                      isDesktopPane ? Alignment.topLeft : Alignment.topCenter,
                  child: SizedBox(
                    width: isDesktopPane ? 350 : null,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        // Reading measure: work grids and prose stay legible
                        // on 1920 px screens instead of stretching to 1600.
                        maxWidth: isCommunityOverlay
                            ? _kProfileOverlayMaxWidth
                            : 1200,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isCommunityOverlay)
                            _buildOverlayHeader(l10n)
                          else ...[
                            SizedBox(
                              height: isDesktopPane
                                  ? KubusSpacing.md
                                  : KubusSpacing.lg,
                            ),
                            _buildHeader(l10n),
                          ],
                          SizedBox(
                            height: isCommunityOverlay
                                ? KubusSpacing.md
                                : isDesktopPane
                                    ? KubusSpacing.sm + KubusSpacing.xs
                                    : isPublicEntityView
                                        ? KubusSpacing.xl
                                        : KubusSpacing.lg,
                          ),
                          if (isPublicEntityView)
                            _buildPublicEntryProfileHero(
                              isArtist: isArtist,
                              isInstitution: isInstitution,
                              l10n: l10n,
                              isWide: isLarge,
                            ),
                          if (!isPublicEntityView)
                            _buildProfileCard(
                              themeProvider,
                              isArtist,
                              isInstitution,
                              l10n,
                            ),
                          // Relationship actions live inside the identity hero
                          // on every non-canonical surface, so they are not
                          // repeated as a band of their own here. The canonical
                          // public-entry hero keeps its own editorial order and
                          // still renders them explicitly.
                          if (isPublicEntityView) ...[
                            const SizedBox(height: KubusSpacing.md),
                            _buildActionButtons(
                              themeProvider,
                              l10n,
                              isCommunityOverlay: isCommunityOverlay,
                            ),
                          ],
                          SizedBox(
                            height: isCommunityOverlay
                                ? KubusSpacing.lg
                                : KubusSpacing.xl,
                          ),
                          if (GalleryHostScope.maybeOf(context)
                                  ?.published
                                  ?.automatic ==
                              false)
                            ...composeProfileSections<Widget>(
                              order: gallerySectionOrder(
                                      context, publicProfileSections)
                                  .where(
                                (section) => section != ProfileSection.identity,
                              ),
                              gap: (_, __) =>
                                  const SizedBox(height: KubusSpacing.md),
                              build: (section) => section ==
                                      ProfileSection.stats
                                  ? [
                                      _buildStatsCards(
                                          themeProvider, isLarge, l10n,
                                          isCommunityOverlay:
                                              isCommunityOverlay)
                                    ]
                                  : _contentSectionWidgets(section,
                                      themeProvider: themeProvider,
                                      isArtist: isArtist,
                                      isInstitution: isInstitution,
                                      isPublicEntityView: isPublicEntityView,
                                      l10n: l10n),
                            )
                          else ...[
                            if (isPublicEntityView)
                              _buildStatsCards(themeProvider, isLarge, l10n)
                            else
                              _buildStatsCards(
                                themeProvider,
                                isLarge,
                                l10n,
                                isCommunityOverlay: isCommunityOverlay,
                              ),
                            const SizedBox(height: KubusSpacing.xl),
                            // Wide two-column content begins at ~1200px so
                            // intermediate desktop widths do not inherit the mobile
                            // single-column layout.
                            if (!isPublicEntityView && isLarge)
                              _buildTwoColumnLayout(
                                themeProvider: themeProvider,
                                isArtist: isArtist,
                                isInstitution: isInstitution,
                                l10n: l10n,
                              )
                            else
                              _buildSingleColumnContent(
                                themeProvider: themeProvider,
                                isArtist: isArtist,
                                isInstitution: isInstitution,
                                isPublicEntityView: isPublicEntityView,
                                l10n: l10n,
                              ),
                          ],
                          const SizedBox(height: KubusSpacing.lg),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      )),
    );
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: widget.userId,
      child: content,
    );
  }

  Widget _holdProfileUrl(Widget child) => PublicEntityTakeoverReady(
        type: ShareEntityType.profile,
        entityId: widget.userId,
        signalReady: false,
        child: child,
      );

  /// What one [ProfileSection] contributes to the content column(s); empty when
  /// the section does not apply to this profile or surface. Identity and the
  /// statistics are laid out full width by [build], not here.
  List<Widget> _contentSectionWidgets(
    ProfileSection section, {
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
    required bool isPublicEntityView,
    required AppLocalizations l10n,
  }) {
    switch (section) {
      case ProfileSection.work:
        // Authored works and public collections are public content, not an
        // artist privilege. The artist title and the institution programme
        // stay on their roles; a non-artist sees only the bands with content.
        if (isInstitution && !isArtist) {
          return [_buildInstitutionHighlightsSection(themeProvider, l10n)];
        }
        final contentOnly = !isArtist;
        final bands = <Widget>[
          if (!contentOnly ||
              _artistArtworks.isNotEmpty ||
              _authoredArtworksUnavailable)
            GalleryPanel(
                fallback: _buildArtistPortfolioSection(
              themeProvider,
              l10n,
              isArtist: isArtist,
            )),
          if (_documentedArtworks.isNotEmpty)
            _buildArtistDocumentedSection(l10n),
          if (!contentOnly || _artistCollections.isNotEmpty)
            _buildArtistCollectionsSection(themeProvider, l10n),
        ];
        return [
          for (var i = 0; i < bands.length; i++) ...[
            if (i > 0) const SizedBox(height: KubusSpacing.md),
            bands[i],
          ],
        ];
      case ProfileSection.publicArt:
        // The canonical artist hero already carries the added-art count.
        return [
          if (!(isPublicEntityView && isArtist))
            _buildAddedPublicArtSection(themeProvider, l10n),
        ];
      case ProfileSection.activity:
        return [_buildPostsSection(themeProvider, l10n)];
      case ProfileSection.recognition:
        return [
          if (user?.showAchievements ?? true)
            _buildAchievementsSection(themeProvider, l10n),
        ];
      case ProfileSection.identity:
      case ProfileSection.stats:
      case ProfileSection.ownerTools:
        return const <Widget>[];
    }
  }

  /// A column of the shared hierarchy: [sections] in canonical order, with the
  /// ones that do not apply left out.
  Widget _contentColumn(
    Iterable<ProfileSection> sections, {
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
    required bool isPublicEntityView,
    required AppLocalizations l10n,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: composeProfileSections<Widget>(
        order: sections,
        gap: (previous, next) => const SizedBox(height: KubusSpacing.md),
        build: (section) => _contentSectionWidgets(
          section,
          themeProvider: themeProvider,
          isArtist: isArtist,
          isInstitution: isInstitution,
          isPublicEntityView: isPublicEntityView,
          l10n: l10n,
        ),
      ),
    );
  }

  /// The sections that read as the person's narrative between the identity and
  /// the statistics and the owner's tools, in canonical order.
  static final List<ProfileSection> _narrativeSections = publicProfileSections
      .where(
        (section) =>
            section != ProfileSection.identity &&
            section != ProfileSection.stats,
      )
      .toList(growable: false);

  /// Two-column layout for wide, non-canonical desktop screens (>=1400px).
  /// Work, public art and posts read first in the main column; recognition sits
  /// in a trailing side column. The relative order is still the shared one.
  Widget _buildTwoColumnLayout({
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
    required AppLocalizations l10n,
  }) {
    final main = _contentColumn(
      _narrativeSections.where(
        (section) => section != ProfileSection.recognition,
      ),
      themeProvider: themeProvider,
      isArtist: isArtist,
      isInstitution: isInstitution,
      isPublicEntityView: false,
      l10n: l10n,
    );
    if (!(user?.showAchievements ?? true)) return main;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: main),
        const SizedBox(width: KubusSpacing.lg),
        SizedBox(
          width: 380,
          child: _buildAchievementsSection(themeProvider, l10n),
        ),
      ],
    );
  }

  /// Single column layout (canonical public entry, and screens narrower than
  /// 1400px): the whole narrative in the shared order.
  Widget _buildSingleColumnContent({
    required ThemeProvider themeProvider,
    required bool isArtist,
    required bool isInstitution,
    required bool isPublicEntityView,
    required AppLocalizations l10n,
  }) {
    return _contentColumn(
      _narrativeSections,
      themeProvider: themeProvider,
      isArtist: isArtist,
      isInstitution: isInstitution,
      isPublicEntityView: isPublicEntityView,
      l10n: l10n,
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

  /// Share / Analytics / More, shared verbatim by the full-page header and the
  /// community overlay so the two surfaces cannot drift apart.
  List<ProfileUtilityAction> _profileUtilityActions(AppLocalizations l10n) {
    return <ProfileUtilityAction>[
      ProfileUtilityAction(
        icon: Icons.share_outlined,
        tooltip: l10n.userProfileShareTooltip,
        onPressed: _handleShare,
      ),
      if (_analyticsAvailable)
        ProfileUtilityAction(
          icon: Icons.analytics_outlined,
          tooltip: l10n.navigationScreenAnalytics,
          onPressed: _handleAnalytics,
        ),
      ProfileUtilityAction(
        icon: Icons.more_horiz,
        tooltip: l10n.userProfileMoreTooltip,
        onPressed: _showMoreOptions,
      ),
    ];
  }

  /// Full-page desktop chrome: Back on the left, Share / Analytics / More on
  /// the right.
  ///
  /// Identity-free for the same reason as the overlay chrome: the profile card
  /// directly below renders the canonical [ProfileIdentityBlock] exactly once,
  /// so the name and handle never repeat within one viewport and the handle
  /// never shares horizontal space with an action control.
  Widget _buildHeader(AppLocalizations l10n) {
    final isPublicEntityView = isCanonicalPublicEntityView(
      context,
      type: 'profile',
      id: widget.userId,
    );
    return Row(
      children: [
        if (!KubusIslandScope.railHasBackOf(context))
          ProfileUtilityActions(
            alignment: WrapAlignment.start,
            actions: [
              ProfileUtilityAction(
                icon: Icons.arrow_back,
                tooltip: l10n.commonBack,
                onPressed: _handleBack,
              ),
            ],
          ),
        const Spacer(),
        ProfileUtilityActions(
          actions: isPublicEntityView
              ? [
                  ProfileUtilityAction(
                    icon: Icons.share_outlined,
                    tooltip: l10n.commonShare,
                    onPressed: _handleShare,
                  ),
                ]
              : _profileUtilityActions(l10n),
        ),
      ],
    );
  }

  Widget _buildPublicEntryProfileHero({
    required bool isArtist,
    required bool isInstitution,
    required AppLocalizations l10n,
    required bool isWide,
  }) {
    final profile = user!;
    final roles = KubusColorRoles.of(context);
    final placeLabel = _publicEntryPlaceLabel();
    final media = ProfileCover.visitor(profile);
    final titleStyle = KubusTextStyles.responsiveTitleStyle(
      context,
      KubusTypography.content(fontSize: 64, fontWeight: FontWeight.w700),
      availableWidth: MediaQuery.sizeOf(context).width,
    ).copyWith(height: 1.02, letterSpacing: -0.65);
    const avatarRadius = 44.0;

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileAvatarMount(
              radius: avatarRadius,
              isVerified: profile.isVerified,
              isArtist: isArtist,
              isInstitution: isInstitution,
              child: AvatarWidget(
                subjectId: media.subjectId,
                isInstitution: isInstitution,
                wallet: profile.id,
                displayName: profile.name,
                avatarUrl: profile.profileImageUrl,
                radius: avatarRadius,
                borderWidth: 0,
                borderColor: Colors.transparent,
                enableProfileNavigation: false,
                heroTag: widget.heroTag,
              ),
            ),
            const SizedBox(width: KubusSpacing.md),
            Expanded(
              child: ProfileIdentityBlock(
                displayName: profile.name,
                handle: profile.username,
                isVerified: profile.isVerified,
                isArtist: isArtist,
                isInstitution: isInstitution,
                density: ProfileIdentityDensity.spacious,
                nameStyle: titleStyle,
                handleStyle: KubusTextStyles.metadataRegister,
                nameColor: roles.foreground,
                handleColor: roles.foregroundMuted,
              ),
            ),
          ],
        ),
        if (placeLabel != null) ...[
          const SizedBox(height: KubusSpacing.sm),
          _buildPublicEntryPlaceLine(placeLabel),
        ],
        if (isArtist) ...[
          const SizedBox(height: KubusSpacing.lg),
          _buildPublicEntryArtCount(l10n),
        ],
        Container(
          height: KubusSizes.hairline,
          margin: const EdgeInsets.symmetric(vertical: KubusSpacing.lg),
          color: roles.rule,
        ),
        if (profile.bio.trim().isNotEmpty)
          ExpandableDetailText(
            text: profile.bio.trim(),
            collapsedMaxLines: 5,
            style: KubusTextStyles.lede.copyWith(color: roles.foreground),
          ),
        if (isArtist) ...[
          const SizedBox(height: KubusSpacing.md),
          ProfileArtistInfoFields(
            fieldOfWork: profile.fieldOfWork,
            yearsActive: profile.yearsActive,
            textAlign: TextAlign.left,
          ),
        ],
      ],
    );

    if (!media.hasMedia) {
      return identity;
    }

    final cover = ProfileCoverMedia(
      cover: media,
      semanticLabel: profile.name,
      imageAspectRatio: 0.73,
    );
    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 7, child: identity),
          const SizedBox(width: KubusSpacing.xl),
          Expanded(flex: 5, child: cover),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        identity,
        const SizedBox(height: KubusSpacing.md),
        cover,
      ],
    );
  }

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

  Widget _buildPublicEntryPlaceLine(String label) {
    final roles = KubusColorRoles.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            Icons.place_outlined,
            size: 18,
            color: roles.foregroundMuted,
          ),
        ),
        const SizedBox(width: KubusSpacing.xs),
        Expanded(
          child: Text(
            label,
            style: KubusTextStyles.bodySmall.copyWith(
              color: roles.foregroundMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPublicEntryArtCount(AppLocalizations l10n) {
    final roles = KubusColorRoles.of(context);
    return Row(
      children: [
        Text(
          _formatCount(_publicStreetArtAddedCount),
          style: KubusTypography.content(
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ).copyWith(color: roles.foreground),
        ),
        const SizedBox(width: KubusSpacing.md),
        Text(
          l10n.profilePerformancePublicStreetArtAddedTitle,
          style: KubusTextStyles.metadataRegister.copyWith(
            color: roles.foregroundMuted,
          ),
        ),
      ],
    );
  }

  /// Community-overlay chrome: Share / Analytics / More / Close.
  ///
  /// Deliberately identity-free. The overlay's identity (avatar, name, badges,
  /// handle) and its activity status render exactly once, in the profile card
  /// directly below — previously both were duplicated here. Keeping this row to
  /// pure chrome is also what guarantees the handle never shares horizontal
  /// space with an action control, at any overlay width and with Analytics
  /// enabled or disabled, while Close stays immediately discoverable in the
  /// overlay's top-right corner.
  /// The states without a profile (loading, failed, not found) keep the way
  /// out the page was opened with: Close in the overlay, Back when pushed.
  Widget _unreadyPage(Widget body) {
    final overlay = DesktopProfilePresentationScope.maybeOf(context) ==
        DesktopProfilePresentation.communityOverlay;
    final pushed = !KubusIslandScope.railHasBackOf(context) &&
        ((DesktopShellScope.of(context)?.canPop ?? false) ||
            (ModalRoute.of(context)?.canPop ?? false));
    return _holdProfileUrl(Scaffold(
      backgroundColor:
          overlay ? Colors.transparent : KubusFamilyColors.of(context).ground,
      body: Column(
        children: [
          if (overlay)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KubusSpacing.lg,
                KubusSpacing.lg,
                KubusSpacing.lg,
                KubusSpacing.none,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ProfileUtilityActions(
                  actions: [
                    ProfileUtilityAction(
                      icon: Icons.close,
                      tooltip:
                          MaterialLocalizations.of(context).closeButtonTooltip,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
            )
          else if (pushed)
            Padding(
              // Where every family page has its Back.
              padding: EdgeInsets.only(
                left:
                    KubusGrid.forWidth(MediaQuery.sizeOf(context).width).gutter,
                top: KubusFamilySquare.top,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: KubusBackSquare(onPressed: _handleBack),
              ),
            ),
          Expanded(child: body),
        ],
      ),
    ));
  }

  Widget _buildOverlayHeader(AppLocalizations l10n) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: ProfileUtilityActions(
        actions: [
          ..._profileUtilityActions(l10n),
          ProfileUtilityAction(
            icon: Icons.close,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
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
  /// the same authored system the mobile profile and the community overlay use.
  ///
  /// There is deliberately no outer card around it. Wrapping a cover in a
  /// bordered surface produced the card-in-card look that made the old header
  /// read as four unrelated bands.
  Widget _buildProfileCard(
    ThemeProvider themeProvider,
    bool isArtist,
    bool isInstitution,
    AppLocalizations l10n,
  ) {
    final isDesktopBoardPane = MediaQuery.sizeOf(context).width >= 1440 &&
        DesktopProfilePresentationScope.maybeOf(context) !=
            DesktopProfilePresentation.communityOverlay;
    final media = ProfileCover.visitor(user!);
    final artworksCount = _authoredArtworksUnavailable
        ? l10n.commonNotAvailable
        : _formatCount(
            _authoredArtworksTotal ??
                _authoredArtworksCounter ??
                _artistArtworks.length,
          );
    final avatarRadius = isDesktopBoardPane ? 67.0 : 44.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileIdentityHero(
          displayName: user!.name,
          handle: user!.username,
          isVerified: user!.isVerified,
          isArtist: isArtist,
          isInstitution: isInstitution,
          roleLabel: _profileRoleLabel(
            l10n,
            isArtist: isArtist,
            isInstitution: isInstitution,
          ),
          density: ProfileIdentityDensity.spacious,
          avatarRadius: avatarRadius,
          boardLayout: true,
          publicDesktopPane: isDesktopBoardPane,
          details: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPracticeBlock(l10n),
            ],
          ),
          summary: ProfileIdentityStatsSummary(
            items: [
              ProfileIdentityStat(
                value: artworksCount,
                label: l10n.userProfileArtworksTitle,
              ),
              ProfileIdentityStat(
                value: _formatCount(user!.postsCount),
                label: l10n.userProfilePostsStatLabel,
              ),
              ProfileIdentityStat(
                value: _formatCount(user!.followersCount),
                label: l10n.userProfileFollowersStatLabel,
              ),
              ProfileIdentityStat(
                value: _formatCount(user!.followingCount),
                label: l10n.userProfileFollowingStatLabel,
              ),
            ],
          ),
          avatar: AvatarWidget(
            subjectId: media.subjectId,
            isInstitution: isInstitution,
            wallet: user!.id,
            displayName: user!.name,
            avatarUrl: user!.profileImageUrl,
            radius: avatarRadius,
            borderWidth: 0,
            borderColor: Colors.transparent,
            enableProfileNavigation: false,
            heroTag: widget.heroTag,
          ),
          actions: _viewerIsSubject
              ? null
              : ProfileRelationshipActions(
                  isFollowing: user!.isFollowing,
                  isFollowLoading: _isFollowMutationInFlight,
                  isFollowPending: _profileController.isFollowPending,
                  onFollow: () => unawaited(_toggleFollow()),
                  onMessage: () => unawaited(_openConversation()),
                  followLabel: l10n.userProfileFollowButton,
                  followingLabel: l10n.userProfileFollowingButton,
                  messageLabel: l10n.userProfileMessageButtonLabel,
                  showMessage: user!.supportsMessaging,
                ),
        ),
        const SizedBox(height: KubusSpacing.md),
        ProfileCoverMedia(
          cover: media,
          semanticLabel: user!.name,
        ),
      ],
    );
  }

  String? _profileRoleLabel(
    AppLocalizations l10n, {
    required bool isArtist,
    required bool isInstitution,
  }) {
    if (isInstitution) return l10n.settingsRoleInstitutionTitle;
    if (isArtist) return l10n.settingsRoleArtistTitle;
    return null;
  }

  /// Practice before paperwork: the biography carries the weight, the practice
  /// fields support it, and activity and the join date are one quiet caption
  /// line rather than metadata cards of equal weight.
  Widget _buildPracticeBlock(AppLocalizations l10n) {
    final roles = KubusColorRoles.of(context);
    final bio = user!.bio.trim();
    final hasPracticeFields =
        user!.fieldOfWork.isNotEmpty || user!.yearsActive > 0;

    return ConstrainedBox(
      // Reading measure: prose does not run the full 1200 px column.
      constraints: const BoxConstraints(maxWidth: 760),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bio.isNotEmpty) ...[
            ExpandableDetailText(
              text: bio,
              collapsedMaxLines: 4,
              style: KubusTextStyles.lede.copyWith(color: roles.foreground),
            ),
            const SizedBox(height: KubusSpacing.md),
          ],
          if (hasPracticeFields) ...[
            ProfileArtistInfoFields(
              fieldOfWork: user!.fieldOfWork,
              yearsActive: user!.yearsActive,
              textAlign: TextAlign.left,
            ),
            const SizedBox(height: KubusSpacing.sm),
          ],
          Wrap(
            spacing: KubusSpacing.md,
            runSpacing: KubusSpacing.xs,
            children: [
              UserActivityStatusLine(
                walletAddress: user!.id,
                textAlign: TextAlign.start,
                textStyle: KubusTextStyles.detailCaption.copyWith(
                  color: roles.foregroundSubtle,
                ),
              ),
              Text(
                _formatJoinedLabel(l10n, user!.joinedDate),
                style: KubusTextStyles.detailCaption.copyWith(
                  color: roles.foregroundSubtle,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatJoinedLabel(AppLocalizations l10n, String rawJoinedDate) {
    final trimmed = rawJoinedDate.trim();
    if (trimmed.isEmpty) {
      return l10n.userProfileJoinedLabel('');
    }

    final joinedPrefixRegex = RegExp(r'^joined\s+', caseSensitive: false);
    final normalizedDate = trimmed.replaceFirst(joinedPrefixRegex, '').trim();
    return l10n.userProfileJoinedLabel(
      normalizedDate.isEmpty ? trimmed : normalizedDate,
    );
  }

  Widget _buildStatsCards(
    ThemeProvider themeProvider,
    bool isLarge,
    AppLocalizations l10n, {
    bool isCommunityOverlay = false,
  }) {
    final screenWidth = MediaQuery.of(context).size.width;
    final maxCols =
        isCommunityOverlay ? 2 : (screenWidth >= 1400 ? 4 : (isLarge ? 4 : 2));
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: user?.walletAddress,
      profileId: user?.profileId,
    );
    final localArtworksCount = authorKey == null
        ? 0
        : Provider.of<ArtworkProvider>(context, listen: true)
            .artworksForAuthor(authorKey)
            .length;
    final artworksCount = _authoredArtworksUnavailable
        ? null
        : _authoredArtworksTotal ??
            _authoredArtworksCounter ??
            localArtworksCount;

    return DesktopGrid(
      minCrossAxisCount: 2,
      maxCrossAxisCount: maxCols,
      mainAxisExtent: DesktopStatCard.extentOf(context),
      spacing: KubusSpacing.md,
      children: [
        DesktopStatCard(
          label: l10n.userProfilePostsStatLabel,
          value: _formatCount(user!.postsCount),
          icon: Icons.article_outlined,
          color: _profileStatAccentForIcon(Icons.article_outlined),
        ),
        DesktopStatCard(
          label: l10n.userProfileFollowersStatLabel,
          value: _formatCount(user!.followersCount),
          icon: Icons.people_outline,
          color: _profileStatAccentForIcon(Icons.people_outline),
          onTap: () {
            ProfileScreenMethods.showFollowers(
              context,
              walletAddress: user!.id,
            );
          },
        ),
        DesktopStatCard(
          label: l10n.userProfileFollowingStatLabel,
          value: _formatCount(user!.followingCount),
          icon: Icons.person_add_outlined,
          color: _profileStatAccentForIcon(Icons.person_add_outlined),
          onTap: () {
            ProfileScreenMethods.showFollowing(
              context,
              walletAddress: user!.id,
            );
          },
        ),
        DesktopStatCard(
          label: l10n.userProfileArtworksTitle,
          value: artworksCount == null
              ? l10n.commonNotAvailable
              : _formatCount(artworksCount),
          icon: Icons.palette_outlined,
          color: _profileStatAccentForIcon(Icons.palette_outlined),
          onTap: authorKey == null
              ? null
              : () => ProfileScreenMethods.showArtworks(
                    context,
                    authorKey: authorKey,
                  ),
        ),
      ],
    );
  }

  Color _profileStatAccentForIcon(IconData icon) {
    final roles = KubusColorRoles.of(context);
    final codePoint = icon.codePoint;

    if (codePoint == Icons.palette.codePoint ||
        codePoint == Icons.palette_outlined.codePoint) {
      return roles.web3ArtistStudioAccent;
    }
    if (codePoint == Icons.article.codePoint ||
        codePoint == Icons.article_outlined.codePoint) {
      return roles.statBlue;
    }
    if (codePoint == Icons.people.codePoint ||
        codePoint == Icons.people_outline.codePoint) {
      return roles.statCoral;
    }
    if (codePoint == Icons.person_add.codePoint ||
        codePoint == Icons.person_add_outlined.codePoint) {
      return roles.statTeal;
    }

    return Theme.of(context).colorScheme.primary;
  }

  bool get _viewerIsSubject =>
      UserProfileNavigation.isCurrentUser(context, widget.userId) ||
      UserProfileNavigation.isCurrentUser(context, user?.id);

  Widget _buildActionButtons(
    ThemeProvider themeProvider,
    AppLocalizations l10n, {
    required bool isCommunityOverlay,
  }) {
    // Canonical relationship actions shared with mobile — same button
    // vocabulary, sizing and states, no separate DesktopActionButton utility
    // card. Auth gating and conversation navigation live in the callbacks.
    if (_viewerIsSubject) return const SizedBox.shrink();
    final actions = ProfileRelationshipActions(
      isFollowing: user!.isFollowing,
      isFollowLoading: _isFollowMutationInFlight,
      isFollowPending: _profileController.isFollowPending,
      onFollow: () => unawaited(_toggleFollow()),
      onMessage: () => unawaited(_openConversation()),
      followLabel: l10n.userProfileFollowButton,
      followingLabel: l10n.userProfileFollowingButton,
      messageLabel: l10n.userProfileMessageButtonLabel,
      showMessage: user!.supportsMessaging,
    );

    if (isCommunityOverlay) {
      return actions;
    }

    // Keep the actions visually connected to the identity and restrained in
    // width rather than stretching across the full content column.
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: actions,
      ),
    );
  }

  Widget _buildAddedPublicArtSection(
    ThemeProvider themeProvider,
    AppLocalizations l10n,
  ) {
    return DesktopCard(
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              AppColorUtils.streetArtIcon,
              color: KubusColorRoles.of(context).foregroundMuted,
            ),
          ),
          const SizedBox(width: KubusSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.profilePerformancePublicStreetArtAddedTitle,
                  style: KubusTextStyles.detailCardTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: KubusSpacing.xs),
                Text(
                  l10n.userProfileArtistHighlightsSubtitle(user!.name),
                  style: KubusTextStyles.detailCaption.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          Text(
            _formatCount(_publicStreetArtAddedCount),
            style: KubusTextStyles.statValue.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArtistPortfolioSection(
    ThemeProvider themeProvider,
    AppLocalizations l10n, {
    required bool isArtist,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: isArtist
              ? l10n.userProfileArtistPortfolioTitle
              : l10n.userProfileArtworksTitle,
          subtitle: l10n.userProfileArtistPortfolioDesktopSubtitle,
        ),
        const SizedBox(height: KubusSpacing.md),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 200,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_authoredArtworksUnavailable)
          Column(
            children: [
              Text(l10n.commonNotAvailable),
              TextButton(
                onPressed: _handleRefresh,
                child: Text(l10n.commonRetry),
              ),
            ],
          )
        else if (_artistArtworks.isEmpty)
          EmptyStateCard(
            icon: Icons.image_outlined,
            title: l10n.userProfileNoCreatorContentTitle,
            description: l10n.userProfileNoArtistContentDescription,
          )
        else
          SizedBox(
            height: 280,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _artistArtworks.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: KubusSpacing.md),
              itemBuilder: (context, index) =>
                  _buildArtworkShowcaseCard(_artistArtworks[index], l10n),
            ),
          ),
      ],
    );
  }

  Widget _buildArtistCollectionsSection(
    ThemeProvider themeProvider,
    AppLocalizations l10n,
  ) {
    final name = (user?.name ?? '').trim();
    final labelName = name.isEmpty ? widget.userId.trim() : name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.userProfileCollectionsTitle,
          subtitle: l10n.userProfileCollectionsDesktopSubtitle,
        ),
        const SizedBox(height: 16),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 180,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_artistCollections.isEmpty)
          EmptyStateCard(
            icon: Icons.collections_outlined,
            title: l10n.userProfileNoCollectionsTitle,
            description: l10n.userProfileNoCollectionsYetLabel(labelName),
          )
        else
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _artistCollections.length,
              separatorBuilder: (_, __) => const SizedBox(width: 16),
              itemBuilder: (context, index) =>
                  _buildCollectionShowcaseCard(_artistCollections[index], l10n),
            ),
          ),
      ],
    );
  }

  Widget _buildInstitutionHighlightsSection(
    ThemeProvider themeProvider,
    AppLocalizations l10n,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.userProfileInstitutionHighlightsTitle,
          subtitle: l10n.userProfileInstitutionHighlightsDesktopSubtitle,
        ),
        const SizedBox(height: 16),
        if (_artistDataLoading && !_artistDataLoaded)
          DesktopCard(
            child: Container(
              height: 200,
              alignment: Alignment.center,
              child: const InlineLoading(width: 40, height: 40),
            ),
          )
        else if (_artistArtworks.isEmpty && _artistCollections.isEmpty)
          EmptyStateCard(
            icon: Icons.museum_outlined,
            title: l10n.userProfileNoCreatorContentTitle,
            description: l10n.userProfileNoInstitutionContentDescription,
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_artistArtworks.isNotEmpty) ...[
                Text(
                  'Featured Works',
                  style: KubusTypography.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 260,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _artistArtworks.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 16),
                    itemBuilder: (context, index) =>
                        _buildArtworkShowcaseCard(_artistArtworks[index], l10n),
                  ),
                ),
                const SizedBox(height: 24),
              ],
              if (_artistCollections.isNotEmpty) ...[
                Text(
                  'Collections',
                  style: KubusTypography.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 220,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _artistCollections.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 16),
                    itemBuilder: (context, index) =>
                        _buildCollectionShowcaseCard(
                      _artistCollections[index],
                      l10n,
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }

  Widget _buildArtistDocumentedSection(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.profilePublicArtAddedTitle,
          subtitle: l10n.profilePublicArtAddedSubtitle,
        ),
        const SizedBox(height: KubusSpacing.md),
        SizedBox(
          height: 280,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _documentedArtworks.length,
            separatorBuilder: (_, __) => const SizedBox(width: KubusSpacing.md),
            itemBuilder: (context, index) =>
                _buildArtworkShowcaseCard(_documentedArtworks[index], l10n),
          ),
        ),
      ],
    );
  }

  Widget _buildArtworkShowcaseCard(
    Map<String, dynamic> data,
    AppLocalizations l10n,
  ) {
    final card = ProfileArtworkShowcaseData.fromMap(
      data,
      fallbackTitle: l10n.commonUntitled,
      fallbackSubtitle: l10n.commonArtwork,
    );

    return KubusEntityCard(
      variant: KubusEntityCardVariant.media,
      kind: KubusEntityKind.artwork,
      imageUrl: card.imageUrl,
      title: card.title,
      subtitle: card.subtitle,
      meta: l10n.userProfileLikesLabel(card.likesCount),
      onTap: card.id != null
          ? () => openArtwork(context, card.id!, source: 'desktop_user_profile')
          : null,
      width: 220,
    );
  }

  Widget _buildCollectionShowcaseCard(
    Map<String, dynamic> data,
    AppLocalizations l10n,
  ) {
    final card = ProfileCollectionShowcaseData.fromMap(
      data,
      fallbackTitle: l10n.userProfileCollectionFallbackTitle,
    );

    return KubusEntityCard(
      variant: KubusEntityCardVariant.media,
      kind: KubusEntityKind.collection,
      imageUrl: card.imageUrl,
      title: card.title,
      subtitle: l10n.userProfileArtworksCountLabel(card.artworkCount),
      meta: card.description,
      onTap: (card.id != null && card.id!.isNotEmpty)
          ? () => _openDesktopShellAwareScreen(
                CollectionDetailScreen(collectionId: card.id!),
              )
          : null,
      width: 200,
    );
  }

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesktopSectionHeader(
          title: l10n.userProfilePostsTitle,
          subtitle: l10n.userProfileRecentActivitySubtitle(user!.name),
        ),
        const SizedBox(height: KubusSpacing.md),
        ProfilePostsPreviewSection(
          showHeading: false,
          posts: _posts,
          isLoading: _postsLoading,
          error: _postsError,
          onRetry: _loadPosts,
          totalCount: user?.postsCount,
          accentColor: themeProvider.accentColor,
          emptyDescription: l10n.userProfileNoPostsDescription(user!.name),
          onOpenPost: (target) =>
              _openDesktopShellAwareScreen(PostDetailScreen(post: target)),
          onViewAll: () {
            final shellScope = DesktopShellScope.of(context);
            final postsScreen = ProfilePostsScreen(
              userId: widget.userId,
              username: user?.username,
              displayName: user?.name,
              embedded: shellScope != null,
            );
            // The profile name heads the list. Only Back belongs to the host.
            _openDesktopShellAwareScreen(
              shellScope == null
                  ? postsScreen
                  : DesktopSubScreen(
                      title: l10n.userProfilePostsTitle,
                      child: postsScreen,
                    ),
            );
          },
        ),
      ],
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

  Future<void> _loadPosts() async {
    final l10n = AppLocalizations.of(context)!;
    await _profileController.loadPosts(
      interactionsProvider: context.read<CommunityInteractionsProvider>(),
      savedItemsProvider: context.read<SavedItemsProvider>(),
      errorMessage: l10n.userProfilePostsLoadFailedDescription,
    );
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
    final l10n = AppLocalizations.of(context)!;
    final shareTarget = _shareTarget;
    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KubusRadius.xl),
        ),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(KubusSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: const Icon(Icons.block),
              title: Text(l10n.userProfileMoreOptionsBlockUser),
              onTap: () {
                Navigator.pop(context);
                _confirmBlockUser();
              },
            ),
            ListTile(
              leading: const Icon(Icons.report),
              title: Text(l10n.userProfileMoreOptionsReportUser),
              onTap: () {
                Navigator.pop(context);
                _showReportDialog();
              },
            ),
            if (shareTarget != null)
              ListTile(
                leading: const Icon(Icons.copy),
                title: Text(l10n.userProfileMoreOptionsCopyLink),
                onTap: () {
                  Navigator.pop(context);
                  unawaited(_copyProfileLink(shareTarget));
                },
              ),
          ],
        ),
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
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KubusRadius.lg),
        ),
        title: Text(
          l10n.userProfileBlockDialogTitle(user?.name ?? targetId),
          style: KubusTypography.inter(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: Text(
          l10n.userProfileBlockDialogDescription,
          style: KubusTypography.inter(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.8),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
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
