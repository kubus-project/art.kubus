import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/gallery_presentation.dart';
import '../../models/profile_package.dart';
import '../../models/user.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/profile_package_controller.dart';
import '../../providers/profile_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/stats_provider.dart';
import '../../providers/themeprovider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/account_cache_store.dart';
import '../../services/block_list_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/pending_action_executor.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/socket_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../../utils/user_profile_navigation.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/community/community_block_dialog.dart';
import '../../widgets/detail/gallery_presentation.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_island.dart' show KubusIslandScope;
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/profile/profile_achievements_preview_section.dart';
import '../../widgets/profile/profile_page_body.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/report_content_dialog.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import '../art/collection_detail_screen.dart';
import 'post_detail_screen.dart';
import 'profile_posts_screen.dart';
import 'profile_screen_methods.dart';
import 'profile_section_order.dart';

/// What both pages about another person are opened with.
abstract class VisitorProfileWidget extends StatefulWidget {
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

  const VisitorProfileWidget({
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
}

/// What the phone page and the desktop page about another person do alike:
/// their state, and the members each page gives in its own way.
mixin VisitorProfileBase<T extends VisitorProfileWidget> on State<T> {
  /// Names this page in share and artwork telemetry.
  String get source;
  bool get desktopLayout;
  void openPage(Widget page);
  void leavePage();
  Widget buildProfile(BuildContext context);

  /// Head actions between Share and More.
  List<ProfileHeadAction> get extraActions => const [];

  late final ProfilePackageController profileController = createController();
  late final ScrollController scrollController;

  /// Takes the focus after Retry, whose button is gone once loading starts.
  final pageFocus = FocusNode(debugLabel: 'profile page');
  bool _isFollowMutationInFlight = false;
  PendingActionProvider? _pendingActions;
  WalletProvider? _wallet;
  int _handledPendingRevision = 0;

  User? get user => profileController.user;

  @visibleForTesting
  ProfilePackageController createController() => ProfilePackageController(
        walletAddress: widget.userId,
        username: widget.username,
        initialCriticalPackage: widget.initialCriticalPackage,
        initialCriticalPackageFuture: widget.initialCriticalPackageFuture,
        initialExtendedPackageFuture: widget.initialExtendedPackageFuture,
        initialPackage: widget.initialPackage,
        initialPackageFuture: widget.initialPackageFuture,
        resolveFollowState: !widget.publicPreview,
      );

  @override
  void initState() {
    super.initState();
    // No scroll-driven paging here. The profile shows a bounded post preview
    // so the parts after it stay reachable; the dedicated post-history screen
    // owns paging.
    scrollController = RestoringScrollController('person:${widget.userId}');
    profileController.addListener(_onProfileChanged);
    _onProfileChanged();
    if (!widget.publicPreview) unawaited(_listenForPosts());
    unawaited(profileController.load(forceRefresh: widget.publicPreview));
  }

  /// Follows the providers of the page's current place in the tree.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.publicPreview) return;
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

  @override
  void dispose() {
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _wallet?.removeListener(_onWalletChanged);
    _wallet = null;
    profileController.removeListener(_onProfileChanged);
    try {
      SocketService().removePostListener(_onPost);
    } catch (_) {
      // A route without an active post socket has nothing to detach.
    }
    profileController.dispose();
    scrollController.dispose();
    pageFocus.dispose();
    super.dispose();
  }

  Future<void> _listenForPosts() async {
    try {
      await SocketService().connect();
      if (!mounted) return;
      SocketService().addPostListener(_onPost);
    } catch (_) {
      // A profile can render without its optional post socket.
    }
  }

  void _onPost(Map<String, dynamic> data) =>
      unawaited(profileController.handleIncomingPostData(data));

  void _onProfileChanged() {
    if (!mounted) return;
    final failed = profileController.criticalLoadFailedTransiently;
    if (failed || profileController.criticalLoadNotFound) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _endPublicTakeover(failed: failed);
      });
    }
    setState(() {});
    _onPendingActionsChanged();
  }

  /// Tells the page the visitor came from that no profile will be shown.
  void _endPublicTakeover({required bool failed}) {
    if (widget.publicPreview) return;
    try {
      final takeover = context.read<PublicEntityTakeoverProvider>();
      unawaited(
        (failed
            ? takeover.markEntityFailed
            : takeover.markEntityResolvedNotFound)(
          ShareEntityType.profile,
          widget.userId,
        ),
      );
    } catch (_) {
      // A standalone app profile has no browser takeover to notify.
    }
  }

  void _onPendingActionsChanged() {
    final pending = _pendingActions;
    if (pending == null || pending.settledRevision <= _handledPendingRevision) {
      return;
    }
    final intent = pending.lastSettled;
    final target = user;
    if (target == null) return;
    _handledPendingRevision = pending.settledRevision;
    if (intent == null ||
        intent.actionType != PendingActionType.follow ||
        pending.lastSettledResult?.outcome != PendingActionOutcome.completed ||
        !profileController.matchesSettledFollowTarget(
            intent.targetId, target)) {
      return;
    }
    unawaited(_refreshSettledFollow());
  }

  Future<void> _refreshSettledFollow() async {
    final scope = AccountCacheScope.capture();
    final statsProvider = context.read<StatsProvider>();
    await profileController.refreshFollowStateFromServer();
    if (!mounted) return;
    if (!scope.isCurrent) return;
    await profileController.loadStats(
      statsProvider: statsProvider,
      forceRefresh: true,
    );
  }

  void _onWalletChanged() async {
    final scope = AccountCacheScope.capture();
    try {
      final interactionsProvider =
          context.read<CommunityInteractionsProvider>();
      final savedItemsProvider = context.read<SavedItemsProvider>();
      await profileController.refreshFollowStateFromServer();
      if (!mounted) return;
      if (!scope.isCurrent) return;
      await profileController.refreshPostInteractions(
        interactionsProvider: interactionsProvider,
        savedItemsProvider: savedItemsProvider,
      );
    } catch (e) {
      debugPrint('Failed to refresh post interactions on wallet change: $e');
    }
  }

  void _retryCriticalLoad() {
    unawaited(profileController.load(forceRefresh: true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) pageFocus.requestFocus();
    });
  }

  void _retryExtendedLoad() {
    unawaited(profileController.loadExtended(forceRefresh: true));
  }

  Future<void> _handleRefresh() async {
    final read = await profileController.refresh();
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
        includeProfilePackage: false,
      );
    } catch (_) {
      // Refreshing cached profile lists is best-effort after the critical load.
    }
  }

  Future<void> _toggleFollow() async {
    if (widget.publicPreview) return;
    await ProfileScreenMethods.follow(
      context,
      controller: profileController,
      requestedId: widget.userId,
      sourceScreen: source,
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
      debugPrint('VisitorProfileBase: failed to open conversation: $e');
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.userProfileConversationOpenGenericErrorToast),
        ),
      );
    }
  }

  /// The public address of the viewed profile, when it has one.
  ShareTarget? get shareTarget {
    final wallet = user?.walletAddress?.trim() ?? '';
    final profileId = user?.profileId?.trim() ?? '';
    if (wallet.isEmpty && !WalletUtils.isAccountUuid(profileId)) return null;
    return ShareTarget.profile(
      walletAddress: wallet.isEmpty ? null : wallet,
      profileId: WalletUtils.isAccountUuid(profileId) ? profileId : null,
      title: user?.name,
    );
  }

  void _share() {
    final target = shareTarget;
    if (target == null) return;
    unawaited(
      ShareService().showShareSheet(
        context,
        target: target,
        sourceScreen: source,
      ),
    );
  }

  bool get viewerIsSubject =>
      UserProfileNavigation.isCurrentUser(context, widget.userId) ||
      UserProfileNavigation.isCurrentUser(context, user?.id);

  Future<void> _showMore() async {
    if (viewerIsSubject) return;
    final isBlocked = BlockListService().currentlyBlocks(
        wallet: user?.messageTargetId, accountId: user?.messageTargetId);
    final target = shareTarget;
    await showKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.profileMoreOptionsTitle,
      builder: (sheetContext) {
        VoidCallback closing(VoidCallback action) => () {
              Navigator.of(sheetContext).pop();
              action();
            };
        return ProfileMoreActionsSheet(
          onBlock: closing(_block),
          onUnblock: isBlocked ? closing(() => unawaited(_unblock())) : null,
          onReport: closing(() => unawaited(_report())),
          onCopyLink: target == null
              ? null
              : closing(() => unawaited(_copyLink(target))),
        );
      },
    );
  }

  Future<void> _unblock() async {
    final profile = user;
    if (profile == null) return;
    await unblockCommunityPerson(context,
        name: profile.name, targetId: profile.messageTargetId ?? '');
  }

  void _block() {
    final profile = user;
    if (profile == null) return;
    confirmCommunityBlock(context,
        name: profile.name, targetId: profile.messageTargetId ?? '');
  }

  Future<void> _report() async {
    final profile = user;
    final submitted = await showReportContentDialog(
      context,
      targetType: 'user',
      targetId: profile?.id ?? widget.userId,
      subject: profile?.name,
      detailsFallback: profile?.name,
      returnRoute: UserProfileNavigation.profileReturnRoute(
        context,
        requestedId: widget.userId,
        resolvedId: profile?.id ?? '',
      ),
    );
    if (!mounted) return;
    if (submitted != true) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content:
            Text(AppLocalizations.of(context)!.userProfileReportSubmittedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _copyLink(ShareTarget target) async {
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
      debugPrint('VisitorProfileBase: failed to copy profile link: $e');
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

  @override
  Widget build(BuildContext context) => GalleryHostScope(
        type: GalleryHostType.profile,
        hostId: user?.profileId,
        builder: (context) => Focus(
          focusNode: pageFocus,
          autofocus: widget.publicPreview,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: (node, event) {
            if (widget.publicPreview &&
                event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              leavePage();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: buildProfile(context),
        ),
      );

  /// Keeps the entry address while the page has no profile to show.
  Widget holdProfileUrl(Widget child) {
    if (widget.publicPreview) return child;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: widget.userId,
      signalReady: false,
      child: child,
    );
  }

  /// The lookup may have failed while the profile exists: offer a retry
  /// instead of reporting it as gone.
  Widget unavailablePage({bool embedded = false, VoidCallback? onBack}) =>
      holdProfileUrl(
        UnavailableEntityScaffold(
          reason: profileController.criticalLoadFailedTransiently
              ? UnavailableEntityReason.loadFailed
              : UnavailableEntityReason.notFound,
          onRetry: _retryCriticalLoad,
          place: KubusPlace.community,
          embedded: embedded,
          onBack: onBack,
          island: !widget.publicPreview,
        ),
      );

  Widget takeoverReady(Widget content) {
    if (widget.publicPreview) return content;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: widget.userId,
      child: content,
    );
  }

  /// The loaded profile. Only called once [user] is there.
  Widget profileBody(
    BuildContext context, {
    required bool publicEntityView,
    required Color refreshColor,
    required VoidCallback? onBack,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final profile = user!;
    final isOwn = viewerIsSubject;
    final facts = ProfileScreenMethods.facts(
      context,
      profile: profile,
      controller: profileController,
      isOwn: isOwn,
      publicEntityView: publicEntityView,
      requestedId: widget.userId,
    );
    final themeProvider = Provider.of<ThemeProvider>(context);
    final hasProfileWorks = _hasProfileWorks(context);
    return ProfilePageBody(
      facts: facts,
      sectionOrder: gallerySectionOrder(context, publicProfileSections)
          .toList(growable: false),
      sectionWidgets: {
        for (final section in publicProfileSections)
          section: _sectionWidgets(
            section,
            themeProvider.accentColor,
            l10n,
            hasProfileWorks: hasProfileWorks,
          ),
      },
      scrollController: scrollController,
      onRefresh: _handleRefresh,
      refreshColor: refreshColor,
      desktopSurface: desktopLayout,
      railOwnsBack: KubusIslandScope.railHasBackOf(context),
      viewerIsSubject: isOwn,
      isFollowing: profile.isFollowing,
      isFollowLoading: _isFollowMutationInFlight,
      isFollowPending: profileController.isFollowPending,
      showFollow: widget.publicPreview || profile.followTargetId != null,
      showMessage: widget.publicPreview || profile.supportsMessaging,
      onFollow: () => unawaited(_toggleFollow()),
      onMessage: () => unawaited(_openConversation()),
      toolbarActions: [
        if (shareTarget != null)
          ProfileHeadAction(
            glyph: KubusGlyph.share,
            tooltip: l10n.userProfileShareTooltip,
            onPressed: _share,
          ),
        ...extraActions,
        if (!isOwn && !widget.publicPreview)
          ProfileHeadAction(
            glyph: KubusGlyph.more,
            tooltip: l10n.commonMore,
            onPressed: () => unawaited(_showMore()),
          ),
      ],
      onBack: onBack,
      heroTag: widget.heroTag,
      publicPreview: widget.publicPreview,
    );
  }

  List<Widget> _sectionWidgets(
    ProfileSection section,
    Color accentColor,
    AppLocalizations l10n, {
    required bool hasProfileWorks,
  }) {
    // Role flags come only from the viewed user's own server-projected profile.
    final profile = user!;
    final isArtist = profile.isArtist;
    final isInstitution = profile.isInstitution;
    final loading = profileController.isLoadingExtended;
    final firstFailureSection = isArtist || isInstitution
        ? ProfileSection.work
        : ProfileSection.activity;
    if (profileController.extendedReadFailedWithoutData) {
      if (section != firstFailureSection) return const <Widget>[];
      if (!loading) {
        return [
          HomeMessage(l10n.commonDidNotLoad, retry: _retryExtendedLoad),
        ];
      }
    }
    final showCollections = loading ||
        profileController.collectionsLoadFailed ||
        profileController.artistCollections.isNotEmpty;
    final showEvents = loading ||
        profileController.eventsLoadFailed ||
        profileController.artistEvents.isNotEmpty;

    switch (section) {
      case ProfileSection.work:
        if (isInstitution && !isArtist) {
          return [
            if (showEvents) _eventsSection(l10n),
            if (showEvents && showCollections)
              const SizedBox(height: KubusSpace.s55),
            if (showCollections) _collectionsSection(l10n),
          ];
        }
        final authored = profileController.authoredArtworksTotal ??
            profileController.package?.publicStats['authoredArtworks'] ??
            0;
        if ((isArtist && hasProfileWorks) ||
            profileController.worksLoadFailed ||
            profileController.artistArtworks.isNotEmpty ||
            authored > 0) {
          return [
            ProfileScreenMethods.userWorksGallery(
              context,
              profile: profile,
              controller: profileController,
              items: profileController.artistArtworks,
              isOwn: viewerIsSubject,
              source: source,
              onRetry: _retryExtendedLoad,
            ),
          ];
        }
        return const <Widget>[];
      case ProfileSection.publicArt:
        final publicArtCount =
            ProfileScreenMethods.documentedArtworkCount(profileController);
        return [
          if (loading ||
              profileController.publicArtLoadFailed ||
              profileController.documentedArtworks.isNotEmpty ||
              (publicArtCount != null && publicArtCount > 0))
            ProfileScreenMethods.documentedWorksWall(
              context,
              profile: profile,
              controller: profileController,
              source: source,
              onRetry: _retryExtendedLoad,
            ),
          if (isArtist || !isInstitution) ...[
            if (showCollections) ...[
              const SizedBox(height: KubusSpace.s55),
              _collectionsSection(l10n),
            ],
            if (isArtist && showEvents) ...[
              const SizedBox(height: KubusSpace.s55),
              _eventsSection(l10n),
            ],
          ],
        ];
      case ProfileSection.activity:
        return [_postsSection(accentColor, l10n)];
      case ProfileSection.recognition:
        return [
          if (profile.showAchievements)
            ProfileAchievementsPreviewSection(
              mode: ProfileAchievementsPreviewMode.publicProfile,
              compact: desktopLayout,
              dataState: profileController.achievementPreviewDataState,
              publicProgress: profileController.package?.achievementProgress,
              publicDefinitions:
                  profileController.package?.achievementDefinitions,
              onRetry: _retryExtendedLoad,
              padding: desktopLayout ? null : EdgeInsets.zero,
              // Visitors should not scroll past an empty-state card for a
              // section the profile owner has no content in.
              showWhenEmpty: false,
            ),
        ];
      case ProfileSection.identity:
      case ProfileSection.stats:
      case ProfileSection.ownerTools:
        return const <Widget>[];
    }
  }

  bool _hasProfileWorks(BuildContext context) {
    final galleryHasWorks =
        GalleryHostScope.maybeOf(context)?.published?.artworkIds.isNotEmpty ==
            true;
    return galleryHasWorks ||
        profileController.artistArtworks.isNotEmpty ||
        (profileController.authoredArtworksTotal ??
                profileController.package?.publicStats['authoredArtworks'] ??
                0) >
            0 ||
        !profileController.artistDataLoaded ||
        profileController.worksLoadFailed;
  }

  Widget _collectionsSection(AppLocalizations l10n) =>
      ProfileScreenMethods.collections(
        context,
        entries: profileController.artistCollections,
        title: l10n.userProfileCollectionsTitle,
        isLoading: profileController.isLoadingExtended,
        loadFailed: profileController.collectionsLoadFailed,
        onRetry: _retryExtendedLoad,
        openCollection: (id) =>
            openPage(CollectionDetailScreen(collectionId: id)),
      );

  Widget _eventsSection(AppLocalizations l10n) => ProfileScreenMethods.events(
        context,
        entries: profileController.artistEvents,
        title: l10n.userProfileEventsTitle,
        isLoading: profileController.isLoadingExtended,
        loadFailed: profileController.eventsLoadFailed,
        onRetry: _retryExtendedLoad,
      );

  /// A bounded preview, never a feed: the complete history has its own screen.
  /// The shared body owns its title and state.
  Widget _postsSection(Color accentColor, AppLocalizations l10n) =>
      ProfilePostsPreviewBlock(
        desktop: desktopLayout,
        posts: profileController.posts,
        isLoading: profileController.postsLoading,
        error: profileController.postsLoadFailed
            ? l10n.commonDidNotLoad
            : profileController.postsError,
        totalCount: ownerPostsTotal(
          profileController.postsReadCount,
          ProfileScreenMethods.facts(
            context,
            profile: user!,
            controller: profileController,
            isOwn: viewerIsSubject,
            publicEntityView: false,
            requestedId: widget.userId,
          ).postsCount,
          complete: profileController.postsReadAll,
        ),
        emptyText: l10n.profilePostsEmptySentence,
        accentColor: accentColor,
        onRetry: () async => _retryExtendedLoad(),
        onOpenPost: (post) => openPage(PostDetailScreen(post: post)),
        onViewAll: () {
          final profile = user;
          if (profile == null) return;
          openPage(
            ProfileScreenMethods.postsHistory(
              context,
              desktop: desktopLayout,
              screen: (embedded) => ProfilePostsScreen(
                userId: profile.stableProfileKey,
                displayName: profile.name,
                publicOnly: true,
                embedded: embedded,
                initialCriticalPackage: profileController.package?.critical,
              ),
            ),
          );
        },
      );
}
