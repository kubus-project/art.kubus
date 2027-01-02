import 'dart:math' as math;

import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../core/public_entry_navigation.dart';
import '../../../widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../community/profile_section_order.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/states/kubus_product_states.dart';
import 'package:provider/provider.dart';
import '../../../models/profile_package.dart';
import '../../../models/user.dart';
import '../../../services/share/share_service.dart';
import '../../../services/public_entity_load_outcome.dart';
import '../../../services/share/share_types.dart';
import '../../../services/block_list_service.dart';
import '../../../widgets/community/community_block_dialog.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../community/community_interactions.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/profile_package_controller.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../../screens/community/post_detail_screen.dart';
import '../../community/profile_posts_screen.dart';
import '../../../providers/profile_provider.dart';
import '../../../screens/community/profile_screen_methods.dart';
import '../../../widgets/profile/profile_page_body.dart';
import '../../../widgets/profile/profile_opening.dart';
import '../../../widgets/profile/profile_opening_geometry.dart';
import '../../../widgets/detail/record_columns.dart';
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
import '../../../widgets/profile/profile_achievements_preview_section.dart';
import '../../../widgets/public_entity_takeover_ready.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/community/community_post_media_carousel.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/unavailable_entity_scaffold.dart';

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

  late final ProfilePackageController _profileController;
  User? get user => _profileController.user;
  bool get isLoading => _profileController.isLoadingCritical;
  List<CommunityPost> get _posts => _profileController.posts;
  bool get _postsLoading => _profileController.postsLoading;
  String? get _postsError => _profileController.postsError;
  bool get _artistDataLoaded => _profileController.artistDataLoaded;
  int? get _publicStreetArtAddedCount =>
      ProfileScreenMethods.documentedArtworkCount(_profileController);
  List<Map<String, dynamic>> get _artistArtworks =>
      _profileController.artistArtworks;
  List<Map<String, dynamic>> get _documentedArtworks =>
      _profileController.documentedArtworks;
  int? get _authoredArtworksTotal => _profileController.authoredArtworksTotal;
  int? get _authoredArtworksCounter =>
      _profileController.package?.publicStats['authoredArtworks'];
  bool get _authoredArtworksUnavailable => _profileController.worksLoadFailed;
  List<Map<String, dynamic>> get _artistCollections =>
      _profileController.artistCollections;
  List<Map<String, dynamic>> get _artistEvents =>
      _profileController.artistEvents;
  bool _isFollowMutationInFlight = false;
  late final VisitorProfileBinding _visitor;

  /// Takes the focus after Retry, whose button is gone once loading starts.
  final _pageFocus = FocusNode(debugLabel: 'profile page');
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
    _scrollController = RestoringScrollController('person:${widget.userId}');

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
    _visitor = VisitorProfileBinding(
      this,
      controller: _profileController,
      publicPreview: widget.publicPreview,
      userId: widget.userId,
      onChanged: () => setState(() {}),
    );
    unawaited(_profileController.load(forceRefresh: widget.publicPreview));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visitor.bind();
  }

  @override
  void dispose() {
    PublicEntryNavigation.instance.releasePageAddress(_addressClaim);
    PublicEntryNavigation.instance.releasePageAddress(
      _pendingAddressClaimRelease,
    );
    _visitor.dispose();
    _profileController.dispose();
    _scrollController.dispose();
    _pageFocus.dispose();
    super.dispose();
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
      final page = ProfileScreenMethods.holdProfileUrl(
        child: UnavailableEntityScaffold(
          reason: _profileController.criticalLoadFailedTransiently
              ? UnavailableEntityReason.loadFailed
              : UnavailableEntityReason.notFound,
          onRetry: _retryCriticalLoad,
          place: KubusPlace.community,
          embedded: DesktopShellScope.of(context) != null,
          onBack: _pushed ? _handleBack : null,
          island: !widget.publicPreview,
        ),
        publicPreview: widget.publicPreview,
        userId: widget.userId,
      );
      if (!widget.publicPreview) return page;
      // Public view keeps its way out.
      return Stack(
        children: [
          Positioned.fill(child: page),
          Positioned(
            right: KubusGrid.outside(MediaQuery.sizeOf(context).width) + 40,
            bottom: KubusSpace.s34,
            child: ProfilePreviewBar(onExit: _handleBack),
          ),
        ],
      );
    }

    final facts = ProfileScreenMethods.facts(
      context,
      profile: user!,
      controller: _profileController,
      isOwn: _viewerIsSubject,
      publicEntityView: isPublicEntityView,
      requestedId: widget.userId,
    );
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
          onPressed: () => unawaited(
            ProfileScreenMethods.more(
              context,
              viewerIsSubject: _viewerIsSubject,
              isBlocked: _isBlocked,
              shareTarget: _shareTarget,
              onBlock: _confirmBlockUser,
              onUnblock: () => unawaited(_unblock()),
              onReport: () {
                ProfileScreenMethods.report(
                  context,
                  profile: user,
                  requestedId: widget.userId,
                );
              },
            ),
          ),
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
                right: KubusGrid.outside(MediaQuery.sizeOf(context).width) + 40,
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
          return [
            ProfileScreenMethods.userWorksGallery(
              context,
              profile: user!,
              controller: _profileController,
              items: _artistArtworks,
              isOwn: _viewerIsSubject,
              source: 'desktop_user_profile',
              onRetry: _retryExtendedLoad,
            ),
          ];
        }
        return const <Widget>[];
      case ProfileSection.publicArt:
        final sections = <Widget>[];
        final publicArtCount = _publicStreetArtAddedCount;
        if (loading ||
            _profileController.publicArtLoadFailed ||
            _documentedArtworks.isNotEmpty ||
            (publicArtCount != null && publicArtCount > 0)) {
          sections.add(
            ProfileScreenMethods.documentedWorksWall(
              context,
              profile: profile,
              controller: _profileController,
              source: 'desktop_user_profile',
              onRetry: _retryExtendedLoad,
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

  Widget _buildProfileCollectionsSection(AppLocalizations l10n) {
    return ProfileScreenMethods.collections(
      context,
      entries: _artistCollections,
      title: l10n.userProfileCollectionsTitle,
      isLoading: _profileController.isLoadingExtended,
      loadFailed: _profileController.collectionsLoadFailed,
      onRetry: _retryExtendedLoad,
      openCollection: (id) => _openDesktopShellAwareScreen(
          CollectionDetailScreen(collectionId: id)),
    );
  }

  Widget _buildProfileEventsSection(AppLocalizations l10n) {
    return ProfileScreenMethods.events(
      context,
      entries: _artistEvents,
      title: l10n.userProfileEventsTitle,
      isLoading: _profileController.isLoadingExtended,
      loadFailed: _profileController.eventsLoadFailed,
      onRetry: _retryExtendedLoad,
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
    if (wallet.isEmpty && !WalletUtils.isAccountUuid(profileId)) return null;
    return ShareTarget.profile(
      walletAddress: wallet.isEmpty ? null : wallet,
      profileId: WalletUtils.isAccountUuid(profileId) ? profileId : null,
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

  void _handleAnalytics() {
    final wallet = user?.id.toString().trim() ?? '';
    if (wallet.isEmpty) return;
    _openAnalyticsDialog(wallet);
  }

  bool get _analyticsAvailable =>
      AppConfig.isFeatureEnabled('analytics') &&
      _canOpenAnalyticsForViewedUser();

  bool get _viewerIsSubject =>
      UserProfileNavigation.isCurrentUser(context, widget.userId) ||
      UserProfileNavigation.isCurrentUser(context, user?.id);

  bool get _pushed =>
      !KubusIslandScope.railHasBackOf(context) &&
      ((DesktopShellScope.of(context)?.canPop ?? false) ||
          (ModalRoute.of(context)?.canPop ?? false));

  Widget _unreadyPage(Widget body) {
    final pushed = _pushed;
    final window = MediaQuery.sizeOf(context).width;
    final outside = KubusGrid.outside(window);
    final inset = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0.0;
    return ProfileScreenMethods.holdProfileUrl(
      child: Scaffold(
        backgroundColor: KubusFamilyColors.of(context).ground,
        body: Column(
          children: [
            if (pushed)
              Padding(
                // Where every family page has its Back.
                padding: EdgeInsets.only(
                  left: outside + KubusGrid.forWidth(window).gutter,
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
              child: LayoutBuilder(
                builder: (context, box) {
                  // The edge the loaded profile has in this room. It runs under
                  // the rail; these states stand beside it, on the same edge.
                  final width = box.maxWidth;
                  final edge = width >= KubusGrid.desktopFrom
                      ? KubusGrid.outside(width) +
                          ProfileOpeningGeometry.desktop(width: width)
                              .contentLeft
                      : (width - math.min(width, 534)) / 2 + KubusSpace.s21;
                  return Padding(
                    padding: EdgeInsets.only(left: inset),
                    child: RecordColumns(
                      contentEdge:
                          edge - inset - KubusGrid.outside(width - inset),
                      child: body,
                    ),
                  );
                },
              ),
            ),
            // Public view keeps its way out while the page is read, or failed.
            if (widget.publicPreview)
              Padding(
                padding: EdgeInsets.only(
                    right: outside + 40, bottom: KubusSpace.s34),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: ProfilePreviewBar(onExit: _handleBack),
                ),
              ),
          ],
        ),
      ),
      publicPreview: widget.publicPreview,
      userId: widget.userId,
    );
  }

  void _openAnalyticsDialog(String wallet) {
    final l10n = AppLocalizations.of(context)!;
    unawaited(showKubusSheet<void>(
      context: context,
      title: l10n.navigationScreenAnalytics,
      builder: (sheetContext) {
        void open(AnalyticsExperienceContext start) {
          Navigator.pop(sheetContext);
          _openDesktopShellAwareScreen(
            AdvancedAnalyticsScreen(
              statType: '',
              walletAddress: wallet,
              initialContext: start,
              contexts: const <AnalyticsExperienceContext>[
                AnalyticsExperienceContext.profile,
                AnalyticsExperienceContext.community,
              ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KubusOptionRow(
              label: l10n.profileAnalyticsProfileTitle,
              subtitle: Text(l10n.desktopProfileAnalyticsProfileSubtitle),
              onTap: () => open(AnalyticsExperienceContext.profile),
            ),
            KubusOptionRow(
              label: l10n.profileAnalyticsCommunityTitle,
              subtitle: Text(l10n.desktopProfileAnalyticsCommunitySubtitle),
              onTap: () => open(AnalyticsExperienceContext.community),
            ),
          ],
        );
      },
    ));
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
      totalCount: ownerPostsTotal(
        _profileController.postsReadCount,
        ProfileScreenMethods.facts(
          context,
          profile: user!,
          controller: _profileController,
          isOwn: _viewerIsSubject,
          publicEntityView: false,
          requestedId: widget.userId,
        ).postsCount,
        complete: _profileController.postsReadAll,
      ),
      emptyText: l10n.profilePostsEmptySentence,
      accentColor: themeProvider.accentColor,
      onRetry: () async => _retryExtendedLoad(),
      onOpenPost: (target) =>
          _openDesktopShellAwareScreen(PostDetailScreen(post: target)),
      onViewAll: () {
        final profile = user;
        if (profile == null) return;
        final shellScope = DesktopShellScope.of(context);
        final postsScreen = ProfilePostsScreen(
          userId: profile.stableProfileKey,
          displayName: profile.name,
          publicOnly: true,
          embedded: shellScope != null,
          initialCriticalPackage: _profileController.package?.critical,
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
    final read = await _profileController.refresh();
    if (!mounted) return;
    if (!read) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonDidNotLoad),
        ),
      );
      return;
    }
    final profile = user;
    if (profile == null) return;
    try {
      await ProfileScreenMethods.prefetchOtherUserProfileData(
        context,
        walletAddress: profile.id,
        force: true,
        prefetchStatsSnapshot: false,
      );
    } catch (_) {
      // Refreshing cached profile lists is best-effort after the critical load.
    }
  }

  Future<void> _toggleFollow() async {
    if (widget.publicPreview) return;
    await ProfileScreenMethods.follow(
      context,
      controller: _profileController,
      requestedId: widget.userId,
      sourceScreen: 'desktop_user_profile',
      isCurrentTarget: (target) {
        final current =
            mounted && user?.stableProfileKey == target.stableProfileKey;
        if (!current && mounted) {
          setState(() => _isFollowMutationInFlight = false);
        }
        return current;
      },
      setBusy: (isBusy) {
        if (mounted) setState(() => _isFollowMutationInFlight = isBusy);
      },
    );
  }

  Future<void> _openConversation() async {
    // A conversation is addressed to the wallet, or to the account UUID of a
    // walletless account. With neither there is no target, so nothing is sent.
    final profile = user;
    final messageTarget = profile?.messageTargetId;
    if (profile == null ||
        !profile.supportsMessaging ||
        messageTarget == null) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.participant,
      context,
      actionLabel: l10n.userProfileMessageButtonLabel.toLowerCase(),
      body: l10n.messagesGuestDescription,
      returnRoute: UserProfileNavigation.profileReturnRoute(
        context,
        requestedId: widget.userId,
        resolvedId: profile.stableProfileKey,
      ),
    );
    if (!authenticated) return;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final chatAuth =
        Provider.of<ProfileProvider>(context, listen: false).isSignedIn;

    try {
      final outcome = await ProfilePackageController.openConversation(
        context: context,
        targetId: messageTarget,
        displayName: profile.name,
        avatarUrl: profile.profileImageUrl,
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

  bool get _isBlocked => BlockListService().currentlyBlocks(
      wallet: user?.messageTargetId, accountId: user?.messageTargetId);

  Future<void> _unblock() async {
    final profile = user;
    if (profile == null) return;
    await unblockCommunityPerson(context,
        name: profile.name, targetId: profile.messageTargetId ?? '');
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
        content: Text(context.read<ProfileProvider>().isSignedIn
            ? l10n.userProfileBlockDialogAccountDescription
            : l10n.userProfileBlockDialogDescription),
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
                if (!mounted) return;
                if (!stillSame()) return;
                if (dialogContext.mounted) closeKubusRoute(dialogContext);
                messenger.showKubusSnackBar(
                  SnackBar(content: Text(l10n.userProfileBlockFailedToast)),
                );
                return;
              }

              // The answer is said even when the dialog is already gone.
              if (!mounted) return;
              if (!stillSame()) return;
              if (dialogContext.mounted) closeKubusRoute(dialogContext);
              messenger.showKubusSnackBar(
                SnackBar(
                  content: Text(
                    l10n.userProfileBlockedToast(user?.name ?? targetId),
                  ),
                  action: SnackBarAction(
                    label: l10n.commonUndo,
                    onPressed: () async {
                      if (!mounted) return;
                      if (!stillSame()) return;
                      try {
                        await BlockListService().unblockWallet(targetId);
                      } catch (_) {
                        if (!mounted) return;
                        if (!stillSame()) return;
                        messenger.showKubusSnackBar(
                          SnackBar(
                            content: Text(l10n.commonActionFailedToast),
                          ),
                        );
                      }
                    },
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
}
