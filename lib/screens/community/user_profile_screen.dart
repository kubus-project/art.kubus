import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'profile_section_order.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/states/kubus_product_states.dart';
import 'package:provider/provider.dart';
import '../../models/profile_package.dart';
import '../../models/user.dart';
import '../../services/block_list_service.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../widgets/community/community_block_dialog.dart';
import '../../utils/user_profile_navigation.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../utils/kubus_color_roles.dart';
import '../../community/community_interactions.dart';
import '../../providers/themeprovider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/profile_package_controller.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import '../../widgets/profile/profile_page_body.dart';
import '../../widgets/profile/profile_opening.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/home/home_parts.dart';
import 'profile_posts_screen.dart';
import 'post_detail_screen.dart';
import '../art/collection_detail_screen.dart';
import 'profile_screen_methods.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/profile/profile_achievements_preview_section.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/navigation/kubus_island.dart' show KubusIslandScope;
import '../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/navigation/kubus_rail_ground.dart';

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
  final bool publicPreview;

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
  late final ProfilePackageController _profileController;
  User? get user => _profileController.user;
  bool get isLoading => _profileController.isLoadingCritical;
  List<CommunityPost> get _posts => _profileController.posts;
  bool get _postsLoading => _profileController.postsLoading;
  String? get _postsError => _profileController.postsError;
  late ScrollController _scrollController;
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

  @override
  void initState() {
    super.initState();
    // No scroll-driven paging here. The profile shows a bounded post preview
    // so the closing statistics stay reachable; the dedicated post-history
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
      sourceScreen: 'user_profile',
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

  /// The states without a profile. One head (R11): the state names the page,
  /// so there is no title above it, only the way back.
  /// The page while its person is read: Back where the loaded page has it, and
  /// the family's mark under it.
  Widget _waitingPage({required bool canonical}) =>
      ProfileScreenMethods.holdProfileUrl(
        child: Scaffold(
          backgroundColor: canonical
              ? KubusColorRoles.of(context).surface
              : KubusFamilyColors.of(context).ground,
          body: LayoutBuilder(
            builder: (context, box) {
              final gutter = KubusGrid.forWidth(box.maxWidth).gutter;
              final top = KubusStatusGround.clear(
                context,
                box.maxWidth >= KubusGrid.tabletFrom ? gutter : KubusSpace.s34,
              );
              return Stack(
                children: [
                  if (Navigator.of(context).canPop() &&
                      !KubusIslandScope.railHasBackOf(context))
                    Positioned(
                      left: gutter,
                      top: top,
                      child: HomeSquare(
                        KubusGlyph.back,
                        AppLocalizations.of(context)!.commonBack,
                        () => unawaited(Navigator.of(context).maybePop()),
                        key: const Key('page_back'),
                      ),
                    ),
                  Positioned(
                    left: gutter,
                    top: top + 48 + KubusSpace.s34,
                    child: const KubusPageLoading.mark(),
                  ),
                ],
              );
            },
          ),
        ),
        publicPreview: widget.publicPreview,
        userId: widget.userId,
      );

  @override
  Widget build(BuildContext context) => GalleryHostScope(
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
              Navigator.of(context).maybePop();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: _buildProfileWithGallery(context),
        ),
      );

  Widget _buildProfileWithGallery(BuildContext context) {
    if (isLoading || user != null) {
      return _withPhoneIsland(context, _buildProfilePage(context));
    }
    // The lookup may have failed while the profile exists: offer a retry
    // instead of reporting it as gone.
    final page = ProfileScreenMethods.holdProfileUrl(
      child: UnavailableEntityScaffold(
        reason: _profileController.criticalLoadFailedTransiently
            ? UnavailableEntityReason.loadFailed
            : UnavailableEntityReason.notFound,
        onRetry: _retryCriticalLoad,
        place: KubusPlace.community,
        island: !widget.publicPreview,
      ),
      publicPreview: widget.publicPreview,
      userId: widget.userId,
    );
    // Public view keeps its way out.
    return widget.publicPreview ? _withPhoneIsland(context, page) : page;
  }

  Widget _withPhoneIsland(BuildContext context, Widget child) {
    return KubusPhoneDetailFrame(
      place: _viewerIsSubject || widget.publicPreview
          ? KubusPlace.profile
          : KubusPlace.community,
      showIsland: !widget.publicPreview,
      bottomBar: widget.publicPreview
          ? ProfilePreviewBar(
              phone: true,
              onExit: () => Navigator.of(context).maybePop(),
            )
          : null,
      child: child,
    );
  }

  Widget _buildProfilePage(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final l10n = AppLocalizations.of(context)!;

    if (isLoading || user == null) {
      final canonical = isCanonicalPublicEntityView(
        context,
        type: 'profile',
        id: widget.userId,
      );
      return _waitingPage(canonical: canonical);
    }

    // Role flags come only from the viewed user's own server-projected profile.
    final isArtist = user!.isArtist;
    final isInstitution = user!.isInstitution;

    final isPublicEntityView = isCanonicalPublicEntityView(
      context,
      type: 'profile',
      id: widget.userId,
    );
    final roles = KubusColorRoles.of(context);
    final facts = ProfileScreenMethods.facts(
      context,
      profile: user!,
      controller: _profileController,
      isOwn: _viewerIsSubject,
      publicEntityView: isPublicEntityView,
      requestedId: widget.userId,
    );
    final toolbarActions = <ProfileHeadAction>[
      if (_shareTarget != null)
        ProfileHeadAction(
          glyph: KubusGlyph.share,
          tooltip: l10n.userProfileShareTooltip,
          onPressed: _shareProfile,
        ),
      if (!_viewerIsSubject && !widget.publicPreview)
        ProfileHeadAction(
          glyph: KubusGlyph.more,
          tooltip: l10n.commonMore,
          onPressed: () => unawaited(
            ProfileScreenMethods.more(
              context,
              viewerIsSubject: _viewerIsSubject,
              isBlocked: _isBlocked,
              shareTarget: _shareTarget,
              onBlock: _showBlockConfirmation,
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
    final sections = <ProfileSection, List<Widget>>{
      for (final section in publicProfileSections)
        section: _publicSectionWidgets(
          section,
          themeProvider: themeProvider,
          l10n: l10n,
          isArtist: isArtist,
          isInstitution: isInstitution,
        ),
    };

    final scaffold = Scaffold(
      backgroundColor: isPublicEntityView ? roles.surface : Colors.transparent,
      body: CommunityMediaViewport(
          child: ProfilePageBody(
        facts: facts,
        sectionOrder: gallerySectionOrder(context, publicProfileSections)
            .toList(growable: false),
        sectionWidgets: sections,
        scrollController: _scrollController,
        onRefresh: _handleRefresh,
        refreshColor:
            isPublicEntityView ? roles.active : themeProvider.accentColor,
        desktopSurface: false,
        railOwnsBack: KubusIslandScope.railHasBackOf(context),
        viewerIsSubject: _viewerIsSubject,
        isFollowing: user!.isFollowing,
        isFollowLoading: _isFollowMutationInFlight,
        isFollowPending: _profileController.isFollowPending,
        showFollow: widget.publicPreview || user!.followTargetId != null,
        showMessage: widget.publicPreview || user!.supportsMessaging,
        onFollow: () => unawaited(_toggleFollow()),
        onMessage: () => unawaited(_openMessageConversation(l10n)),
        toolbarActions: toolbarActions,
        onBack: Navigator.of(context).canPop()
            ? () => Navigator.of(context).maybePop()
            : null,
        heroTag: widget.heroTag,
        publicPreview: widget.publicPreview,
      )),
    );
    final content = isPublicEntityView
        ? scaffold
        : ColoredBox(color: roles.ground, child: scaffold);
    if (widget.publicPreview) return content;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: widget.userId,
      child: content,
    );
  }

  void _shareProfile() {
    final target = _shareTarget;
    if (target == null) return;
    unawaited(
      ShareService().showShareSheet(
        context,
        target: target,
        sourceScreen: 'user_profile',
      ),
    );
  }

  ShareTarget? get _shareTarget {
    final profileWallet = user?.walletAddress?.trim() ?? '';
    final profileId = user?.profileId?.trim() ?? '';
    if (profileWallet.isEmpty && !WalletUtils.isAccountUuid(profileId)) {
      return null;
    }
    return ShareTarget.profile(
      walletAddress: profileWallet.isEmpty ? null : profileWallet,
      profileId: WalletUtils.isAccountUuid(profileId) ? profileId : null,
      title: user?.name,
    );
  }

  bool get _viewerIsSubject =>
      UserProfileNavigation.isCurrentUser(context, widget.userId) ||
      UserProfileNavigation.isCurrentUser(context, user?.id);

  List<Widget> _publicSectionWidgets(
    ProfileSection section, {
    required ThemeProvider themeProvider,
    required AppLocalizations l10n,
    required bool isArtist,
    required bool isInstitution,
  }) {
    final firstFailureSection = isArtist || isInstitution
        ? ProfileSection.work
        : ProfileSection.activity;
    if (_profileController.extendedReadFailedWithoutData) {
      if (section != firstFailureSection) return const <Widget>[];
      if (!_profileController.isLoadingExtended) {
        return [
          HomeMessage(l10n.commonDidNotLoad, retry: _retryExtendedLoad),
        ];
      }
    }

    switch (section) {
      case ProfileSection.identity:
        return const <Widget>[];
      case ProfileSection.work:
        if (isInstitution && !isArtist) {
          final showEvents = _profileController.isLoadingExtended ||
              _profileController.eventsLoadFailed ||
              _artistEvents.isNotEmpty;
          final showCollections = _profileController.isLoadingExtended ||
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
              source: 'user_profile',
              onRetry: _retryExtendedLoad,
            ),
          ];
        }
        return const <Widget>[];
      case ProfileSection.publicArt:
        final sections = <Widget>[];
        final publicArtCount = _publicStreetArtAddedCount;
        if (_profileController.isLoadingExtended ||
            _profileController.publicArtLoadFailed ||
            _documentedArtworks.isNotEmpty ||
            (publicArtCount != null && publicArtCount > 0)) {
          sections.add(
            ProfileScreenMethods.documentedWorksWall(
              context,
              profile: user!,
              controller: _profileController,
              source: 'user_profile',
              onRetry: _retryExtendedLoad,
            ),
          );
        }
        if (isArtist ||
            (!isInstitution &&
                (_profileController.isLoadingExtended ||
                    _profileController.collectionsLoadFailed ||
                    _artistCollections.isNotEmpty))) {
          final collections = _buildProfileCollectionsSection(l10n);
          if (_profileController.isLoadingExtended ||
              _profileController.collectionsLoadFailed ||
              _artistCollections.isNotEmpty) {
            sections.addAll([
              const SizedBox(height: KubusSpace.s55),
              collections,
            ]);
          }
          if (isArtist &&
              (_profileController.isLoadingExtended ||
                  _profileController.eventsLoadFailed ||
                  _artistEvents.isNotEmpty)) {
            final events = _buildProfileEventsSection(l10n);
            sections.addAll([
              const SizedBox(height: KubusSpace.s55),
              events,
            ]);
          }
        }
        return sections;
      case ProfileSection.activity:
        return [_buildPostsSection(l10n)];
      case ProfileSection.recognition:
        return [
          if (user?.showAchievements ?? true)
            _buildAchievements(themeProvider, l10n),
        ];
      case ProfileSection.stats:
        return const <Widget>[];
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
      openCollection: (id) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (context) => CollectionDetailScreen(collectionId: id),
        ),
      ),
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

  Future<void> _openMessageConversation(AppLocalizations l10n) async {
    // A conversation is addressed to the wallet, or to the account UUID of a
    // walletless account. With neither there is no target, so nothing is sent.
    final profile = user;
    if (profile == null || !profile.supportsMessaging) return;
    final messageTarget = profile.messageTargetId;
    if (messageTarget == null) return;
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
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.messagingRecipientUnavailableToast)),
        );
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
      debugPrint('UserProfileScreen: failed to open conversation: $e');
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.userProfileConversationOpenGenericErrorToast),
        ),
      );
    }
  }

  /// Canonical identity followed by the canonical Follow/Message relationship
  Widget _buildAchievements(
    ThemeProvider themeProvider,
    AppLocalizations l10n,
  ) {
    if (!(user?.showAchievements ?? true)) {
      return const SizedBox.shrink();
    }

    return ProfileAchievementsPreviewSection(
      mode: ProfileAchievementsPreviewMode.publicProfile,
      dataState: _profileController.achievementPreviewDataState,
      publicProgress: _profileController.package?.achievementProgress,
      publicDefinitions: _profileController.package?.achievementDefinitions,
      onRetry: _retryExtendedLoad,
      padding: EdgeInsets.zero,
      // Visitors should not scroll past an empty-state card for a
      // section the profile owner has no content in.
      showWhenEmpty: false,
    );
  }

  /// A bounded preview, never a feed. The shared body owns its title and state.
  Widget _buildPostsSection(AppLocalizations l10n) {
    return ProfilePostsPreviewBlock(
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
      accentColor: Provider.of<ThemeProvider>(
        context,
        listen: false,
      ).accentColor,
      onRetry: () async => _retryExtendedLoad(),
      onOpenPost: (post) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (context) => PostDetailScreen(post: post),
        ),
      ),
      onViewAll: () {
        final profile = user;
        if (profile == null) return;
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (context) => ProfilePostsScreen(
              userId: profile.stableProfileKey,
              displayName: profile.name,
              publicOnly: true,
              initialCriticalPackage: _profileController.package?.critical,
            ),
          ),
        );
      },
    );
  }

  bool get _isBlocked => BlockListService().currentlyBlocks(
      wallet: user?.messageTargetId, accountId: user?.messageTargetId);

  Future<void> _unblock() async {
    final profile = user;
    if (profile == null) return;
    await unblockCommunityPerson(context,
        name: profile.name, targetId: profile.messageTargetId ?? '');
  }

  void _showBlockConfirmation() {
    final profile = user;
    if (profile == null) return;
    confirmCommunityBlock(context,
        name: profile.name, targetId: profile.messageTargetId ?? '');
  }
}
