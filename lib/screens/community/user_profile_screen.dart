import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'profile_section_order.dart';
import '../../utils/kubus_count_format.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/artwork_author_key.dart';
import '../../widgets/states/kubus_product_states.dart';
import 'package:provider/provider.dart';
import '../../models/profile_package.dart';
import '../../models/user.dart';
import '../../services/pending_action_executor.dart';
import '../../services/user_service.dart';
import '../../services/block_list_service.dart';
import '../../services/account_cache_store.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../widgets/community/community_block_dialog.dart';
import '../../utils/user_profile_navigation.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/profile_showcase_normalizer.dart';
import '../../community/community_interactions.dart';
import '../../providers/themeprovider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/stats_provider.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/profile_package_controller.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import '../../widgets/profile/profile_page_body.dart';
import '../../widgets/profile/profile_facts.dart';
import '../../widgets/profile/profile_opening.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/home/home_parts.dart';
import 'profile_posts_screen.dart';
import 'post_detail_screen.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../art/collection_detail_screen.dart';
import '../../providers/wallet_provider.dart';
import '../../services/socket_service.dart';
import 'profile_screen_methods.dart';
import '../../widgets/report_content_dialog.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/profile/profile_achievements_preview_section.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/navigation/kubus_island.dart' show KubusIslandScope;
import '../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/navigation/kubus_rail_ground.dart';
import '../../widgets/common/kubus_sheet.dart';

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
  User? user;
  late final ProfilePackageController _profileController;
  bool isLoading = true;
  List<CommunityPost> _posts = [];
  bool _postsLoading = true;
  String? _postsError;
  late ScrollController _scrollController;
  bool _artistDataLoaded = false;
  int? _publicStreetArtAddedCount;
  List<Map<String, dynamic>> _artistArtworks = [];
  List<Map<String, dynamic>> _documentedArtworks = const [];
  int? _authoredArtworksTotal;
  int? _authoredArtworksCounter;
  bool _authoredArtworksUnavailable = false;
  List<Map<String, dynamic>> _artistCollections = [];
  List<Map<String, dynamic>> _artistEvents = [];
  bool _isFollowMutationInFlight = false;
  PendingActionProvider? _pendingActions;
  int _lastHandledPendingRevision = 0;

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
    _profileController.addListener(_syncProfileControllerState);
    _syncProfileControllerState();
    unawaited(_profileController.load(forceRefresh: widget.publicPreview));
    // Listen for incoming posts via socket to update profile feed in real-time.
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
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _profileController.removeListener(_syncProfileControllerState);
    _profileController.dispose();
    try {
      Provider.of<WalletProvider>(
        context,
        listen: false,
      ).removeListener(_onWalletChanged);
    } catch (_) {}
    try {
      SocketService().removePostListener(_handleIncomingPost);
    } catch (_) {}
    _scrollController.dispose();
    _pageFocus.dispose();
    super.dispose();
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
    } catch (_) {}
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
    bool isCurrentTarget() {
      final current = mounted &&
          scope.isCurrent &&
          user?.stableProfileKey == profile.stableProfileKey;
      if (!current && mounted) {
        setState(() => _isFollowMutationInFlight = false);
      }
      return current;
    }

    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonFollow.toLowerCase(),
      returnRoute: UserProfileNavigation.profileReturnRoute(
        context,
        requestedId: widget.userId,
        resolvedId: profile.stableProfileKey,
      ),
      actionType: PendingActionType.follow,
      targetType: PendingActionTargetType.user,
      targetId: profile.followTargetId ?? profile.id,
      targetLabel: profile.name,
      sourceScreen: 'user_profile',
    );
    if (!mounted || !isCurrentTarget() || !authenticated) return;
    final messenger = ScaffoldMessenger.of(context);
    final theme = Theme.of(context);
    final requestedIsFollowing = !profile.isFollowing;

    setState(() => _isFollowMutationInFlight = true);

    UserFollowMutationResult mutation;
    try {
      mutation = await _profileController.toggleFollow() ??
          (throw StateError('The profile is unavailable for following.'));
    } catch (e) {
      if (!isCurrentTarget()) return;
      debugPrint(
        'UserProfileScreen: failed to toggle follow for ${profile.id}: $e',
      );
      final confirmedState =
          await _reconcileUncertainFollow(profile, isCurrentTarget);
      if (!isCurrentTarget()) return;
      if (confirmedState == requestedIsFollowing) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(requestedIsFollowing
                ? l10n.userProfileNowFollowingToast(profile.name)
                : l10n.userProfileUnfollowedToast(profile.name)),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        _triggerCommunityRefresh();
      } else {
        final message = e.toString().contains('401')
            ? l10n.userProfileSignInToFollowToast
            : l10n.userProfileFollowUpdateFailedToast;
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 3),
            backgroundColor: theme.colorScheme.error,
          ),
        );
      }
      if (mounted) {
        setState(() => _isFollowMutationInFlight = false);
      }
      return;
    }

    if (!isCurrentTarget()) return;

    if (mutation.pending) {
      if (mounted) {
        setState(() => _isFollowMutationInFlight = false);
      }
      return;
    }

    if (mutation.isFollowing != requestedIsFollowing) {
      final requestedTarget =
          mutation.requestedIsFollowing ?? requestedIsFollowing;
      final confirmedState =
          await _reconcileUncertainFollow(profile, isCurrentTarget);
      if (!isCurrentTarget()) return;
      if (confirmedState == requestedTarget) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(requestedTarget
                ? l10n.userProfileNowFollowingToast(profile.name)
                : l10n.userProfileUnfollowedToast(profile.name)),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        _triggerCommunityRefresh();
      } else {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.userProfileFollowUpdateFailedToast),
            duration: const Duration(seconds: 3),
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

    if (!isCurrentTarget()) return;

    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(
          (user?.isFollowing ?? mutation.isFollowing)
              ? l10n.userProfileNowFollowingToast(profile.name)
              : l10n.userProfileUnfollowedToast(profile.name),
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );

    _triggerCommunityRefresh();

    await _loadUserStats(forceRefresh: true);
    if (!mounted || !isCurrentTarget()) return;

    try {
      unawaited(
        ProfileScreenMethods.prefetchOtherUserProfileData(
          context,
          walletAddress: profile.id,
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

  Future<bool?> _reconcileUncertainFollow(
    User profile,
    bool Function() isCurrentTarget,
  ) async {
    final state = await _profileController.reconcileFollowState();
    if (!mounted || !isCurrentTarget()) return null;
    if (profile.walletAddress != null) {
      await _loadUserStats(skipFollowersOverwrite: true, forceRefresh: true);
    }
    if (!mounted || !isCurrentTarget()) return null;
    return state;
  }

  void _triggerCommunityRefresh() {
    try {
      context.read<AppRefreshProvider>().triggerCommunity();
      context.read<AppRefreshProvider>().triggerProfile();
    } catch (_) {}
  }

  /// The states without a profile. One head (R11): the state names the page,
  /// so there is no title above it, only the way back.
  /// The page while its person is read: Back where the loaded page has it, and
  /// the family's mark under it.
  Widget _waitingPage({required bool canonical}) => _holdProfileUrl(Scaffold(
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
      ));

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
    final page = _holdProfileUrl(UnavailableEntityScaffold(
      reason: _profileController.criticalLoadFailedTransiently
          ? UnavailableEntityReason.loadFailed
          : UnavailableEntityReason.notFound,
      onRetry: _retryCriticalLoad,
      place: KubusPlace.community,
      island: !widget.publicPreview,
    ));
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
    final facts = _buildProfileFacts(isPublicEntityView);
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
          onPressed: _showMoreOptions,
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

  Widget _holdProfileUrl(Widget child) {
    if (widget.publicPreview) return child;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.profile,
      entityId: widget.userId,
      signalReady: false,
      child: child,
    );
  }

  Future<void> _showMoreOptions() async {
    if (_viewerIsSubject) return;
    final shareTarget = _shareTarget;
    await showKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.profileMoreOptionsTitle,
      builder: (sheetContext) => ProfileMoreActionsSheet(
        onBlock: () {
          Navigator.of(sheetContext).pop();
          _showBlockConfirmation();
        },
        onUnblock: _isBlocked
            ? () {
                Navigator.of(sheetContext).pop();
                unawaited(_unblock());
              }
            : null,
        onReport: () {
          Navigator.of(sheetContext).pop();
          _showReportDialog();
        },
        onCopyLink: shareTarget == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                unawaited(
                    ProfileScreenMethods.copyProfileLink(context, shareTarget));
              },
      ),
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
          return [_buildProfileWorksSection()];
        }
        return const <Widget>[];
      case ProfileSection.publicArt:
        final sections = <Widget>[];
        final publicArtCount = _publicStreetArtAddedCount;
        final documentedProfileKey = _documentedArtworksProfileKey;
        if (_profileController.isLoadingExtended ||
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
              isLoading: _profileController.isLoadingExtended,
              loadFailed: _profileController.publicArtLoadFailed,
              onRetry: _retryExtendedLoad,
              onViewAll: documentedProfileKey == null
                  ? null
                  : () => ProfileScreenMethods.showDocumentedArtworks(
                        context,
                        profileKey: documentedProfileKey,
                        knownTotal: _profileController.documentedArtworksTotal,
                      ),
              onOpen: (id) => openArtwork(context, id, source: 'user_profile'),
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
    final wallet = profile.messagingWallet;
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
    final publicArtCount = _documentedArtworksTotalOrPublic(publicStats);
    final hasPublicWork = (worksCount != null && worksCount > 0) ||
        _documentedArtworks.isNotEmpty;
    final storedPostsCount = publicStats['posts'] ??
        (profile.postsCount > 0 ? profile.postsCount : null);
    final postsCount = _profileController.postsReadSucceeded
        ? ownerPostsTotal(_profileController.postsReadCount, storedPostsCount,
            complete: _profileController.postsReadAll)
        : storedPostsCount;

    return ProfileFacts(
      user: profile,
      isOwn: _viewerIsSubject,
      postsCount: postsCount,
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
      // The server finds both lists by wallet only.
      onFollowers: wallet == null
          ? null
          : () => ProfileScreenMethods.showFollowers(
                context,
                walletAddress: wallet,
              ),
      onFollowing: wallet == null
          ? null
          : () => ProfileScreenMethods.showFollowing(
                context,
                walletAddress: wallet,
              ),
      onWorks: authorKey == null
          ? null
          : () => ProfileScreenMethods.showArtworks(
                context,
                authorKey: authorKey,
              ),
    );
  }

  int? _documentedArtworksTotalOrPublic(Map<String, int> publicStats) =>
      _profileController.documentedArtworksTotal ??
      publicStats['documentedArtworks'] ??
      publicStats['publicStreetArtAdded'];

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
      ownWorks: !(user?.isInstitution ?? false),
      totalCount: workCount,
      onViewAll: facts.onWorks,
      isLoading: _profileController.isLoadingExtended,
      loadFailed: _profileController.worksLoadFailed,
      onRetry: _retryExtendedLoad,
      onOpen: (id) => openArtwork(context, id, source: 'user_profile'),
    );
    return GalleryPanel(
      worksWall: true,
      titleSquare: 8,
      hideWhenEmpty: true,
      topGap: 0,
      ownWorks: !(user?.isInstitution ?? false),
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
              : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          CollectionDetailScreen(collectionId: collection.id!),
                    ),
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
    if (!authenticated || !mounted) return;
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
        _buildProfileFacts(false).postsCount,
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

  Future<void> _showReportDialog() async {
    final submitted = await showReportContentDialog(
      context,
      targetType: 'user',
      targetId: user?.id ?? widget.userId,
      subject: user?.name,
      detailsFallback: user?.name,
      returnRoute: UserProfileNavigation.profileReturnRoute(
        context,
        requestedId: widget.userId,
        resolvedId: user?.id ?? '',
      ),
    );
    if (submitted != true || !mounted) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content:
            Text(AppLocalizations.of(context)!.userProfileReportSubmittedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatCount(int count) {
    return formatCompactCount(
      count,
      locale: Localizations.localeOf(context).toLanguageTag(),
    );
  }
}
