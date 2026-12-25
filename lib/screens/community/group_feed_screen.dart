import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/community/community_post_delete.dart';
import 'package:flutter/foundation.dart';
import 'package:art_kubus/widgets/glass_components.dart';

import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:provider/provider.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../community/community_interactions.dart';
import '../../community/community_timeline.dart';
import '../../community/community_composer_media.dart';
import '../../community/community_post_text_limits.dart';
import '../../community/community_upload_feedback.dart';
import '../../widgets/community/community_composer_character_counter.dart';
import '../../widgets/community/community_composer_media_tray.dart';
import '../../models/community_group.dart';
import '../../models/community_subject.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/app_mode_provider.dart';
import '../../providers/community_subject_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_session.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/themeprovider.dart';
import '../../services/backend_api_service.dart';
import '../../services/community_post_save_controller.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../utils/app_animations.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/community_screen_utils.dart';
import '../../utils/community_subject_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/search_suggestions.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../widgets/app_loading.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/common/keyboard_inset_padding.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/community/community_post_card.dart';
import '../../widgets/community/community_post_options_sheet.dart';
import '../../widgets/community/community_subject_picker.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/inline_loading.dart';
import 'post_detail_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_island_mount.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/common/kubus_account_watch.dart';

class GroupFeedScreen extends StatefulWidget with DesktopPageHead {
  const GroupFeedScreen({
    super.key,
    required this.group,
    this.embedded = false,
    @visibleForTesting this.composerMediaController,
  }) : _entry = null;

  // A shell entry outlives its State when another screen covers the feed.
  // Never reuse membership flags from a previous account on remount.
  GroupFeedScreen.inShell(BuildContext context, this.group, {super.key})
      : embedded = true,
        composerMediaController = null,
        _entry = CommunitySessionFence(context.read<CommunityHubProvider>());

  final CommunitySessionFence? _entry;

  final CommunityGroupSummary group;
  final bool embedded;
  @visibleForTesting
  final CommunityComposerMediaController? composerMediaController;

  @override
  State<GroupFeedScreen> createState() => _GroupFeedScreenState();
}

class _GroupFeedScreenState extends State<GroupFeedScreen> {
  bool get _embedded =>
      widget.embedded || DesktopPagePresentation.maybeOf(context) != null;

  late CommunityGroupSummary _group;
  VoidCallback? _stopReset;
  bool _membershipInFlight = false;
  final TextEditingController _composerController = TextEditingController();
  bool _posting = false;
  late final CommunityComposerMediaController _composerMedia;
  final Set<String> _deleteDialogOpenPostIds = <String>{};
  final Set<String> _deleteInFlightPostIds = <String>{};

  @override
  void initState() {
    super.initState();
    _group = widget._entry?.isCurrent == false
        ? widget.group.copyWith(isMember: false, isOwner: false)
        : widget.group;
    _composerMedia = widget.composerMediaController ??
        CommunityComposerMediaController(
          maxItems: communityComposerMaxMediaItems(),
        );
    _stopReset = context.read<CommunityHubProvider>().listenForAccountReset(() {
      _group = _group.copyWith(isMember: false, isOwner: false);
      _composerController.clear();
      _composerMedia.clear(accountChanged: true);
      _membershipInFlight = false;
      _posting = false;
    });
  }

  @override
  void dispose() {
    _stopReset?.call();
    _composerController.dispose();
    _composerMedia.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Embedded content still has to honour the shell's actual content
        // width. A narrow shell/resize uses the compact single-column board.
        final desktop = constraints.maxWidth.isFinite &&
            constraints.maxWidth >= KubusGrid.desktopFrom;
        return Scaffold(
          backgroundColor: KubusFamilyColors.of(context).ground,
          extendBody: true,
          body: CommunityMediaViewport(
            child: Consumer<CommunityHubProvider>(
              builder: (context, hub, _) {
                final summary = _resolveGroup(hub);
                final privateWithoutAccess = !summary.isPublic &&
                    !summary.isMember &&
                    !_isGroupOwner(summary);
                if (privateWithoutAccess) {
                  // Keep private details fail-closed while still letting the
                  // provider revalidate the directory after an account or
                  // wallet session reset. Do not request private posts until
                  // that directory response proves membership.
                  hub.showDirectory();
                  return _buildPrivateGate(hub);
                }
                final posts = hub
                    .visibleGroupPosts(summary.id,
                        interactions:
                            context.read<CommunityInteractionsProvider>())
                    .where((post) => !CommunityTimeline.isBlocked(post))
                    .toList(growable: false);
                final loading = hub.groupPostsLoading(summary.id);
                final error = hub.groupPostsError(summary.id);
                if (posts.isEmpty && loading) return const AppLoading();

                final content = desktop
                    ? _buildDesktopBoard(summary, posts, loading, error, hub,
                        KubusGrid.forWidth(constraints.maxWidth))
                    : _buildPhoneBoard(summary, posts, loading, error, hub);
                return RefreshIndicator(
                  onRefresh: () => hub.loadGroupPosts(
                    summary.id,
                    refresh: true,
                    loadMore: false,
                  ),
                  child: content,
                );
              },
            ),
          ),
          bottomNavigationBar:
              desktop || _embedded ? null : _buildPhoneNavigation(),
        );
      },
    );
  }

  Widget? _buildPhoneNavigation() {
    // Product routes provide notifications for unread state. Minimal widget
    // harnesses intentionally omit it; the page remains usable without the
    // optional island rather than throwing during construction.
    try {
      final notifications = context.watch<NotificationProvider?>();
      if (notifications == null) return null;
    } catch (_) {
      return null;
    }
    return KubusPhoneIsland(current: KubusPlace.community);
  }

  // The account may have changed since this route was opened. Mirror the
  // directory's unavailable state without repeating the previous group's
  // name, membership facts or actions.
  Widget _buildPrivateGate(CommunityHubProvider hub) {
    final l10n = AppLocalizations.of(context)!;
    final directoryError = hub.groupsError;
    final directoryLoading = hub.groupsLoading;
    final directoryInitialized = hub.groupsInitialized;
    final waitingForDirectory =
        directoryLoading || (!directoryInitialized && directoryError == null);
    final filtered = hub.currentGroupSearchQuery.trim().isNotEmpty;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(KubusSpace.s21),
        children: [
          if (!_embedded && !KubusIslandScope.railHasBackOf(context))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _groupFeedIconButton(
                glyph: KubusGlyph.back,
                label: l10n.commonBack,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          const SizedBox(height: KubusSpace.s34),
          if (directoryError != null) ...[
            const SizedBox(height: KubusSpace.s21),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.communityGroupsLoadFailed,
                    style: KubusFamilyType.of(context).small,
                  ),
                ),
                TextButton(
                  onPressed: hub.retryGroups,
                  child: Text(l10n.commonRetry),
                ),
              ],
            ),
          ] else if (waitingForDirectory) ...[
            const SizedBox(height: KubusSpace.s21),
            InlineLoading.square(
              size: 32,
              tileSize: 5,
              color: KubusFamilyColors.of(context).active,
            ),
          ] else if (filtered || hub.hasMoreGroups) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => hub.loadGroups(
                  search: '',
                  refresh: filtered,
                  loadMore: !filtered,
                ),
                child: Text(filtered
                    ? l10n.communityClearSearchTooltip
                    : l10n.savedItemsLoadMoreButton),
              ),
            ),
          ] else
            Text(l10n.commonNotAvailable,
                style: KubusFamilyType.of(context).rowTitle),
        ],
      ),
    );
  }

  Widget _buildPhoneBoard(
    CommunityGroupSummary summary,
    List<CommunityPost> posts,
    bool loading,
    Object? error,
    CommunityHubProvider hub,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final isMember = summary.isMember || _isGroupOwner(summary);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + KubusSpace.s8,
        bottom: KubusIslandMetrics.contentClearance(context),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
          child: _buildScreenActions(l10n),
        ),
        const SizedBox(height: KubusSpace.s8),
        _buildPhoneGroupHeader(summary, hub),
        if (isMember) ...[
          const SizedBox(height: KubusSpace.s21),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
            child: _buildComposer(summary, hub),
          ),
        ],
        const SizedBox(height: KubusSpace.s21),
        if (error != null) _buildErrorNotice(error, summary, posts, hub),
        if (posts.isEmpty && !loading && error == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
            child: _emptyGroup(l10n, isMember),
          ),
        for (final post in posts)
          Padding(
            padding: const EdgeInsets.only(left: 1, right: 1),
            child: SizedBox(
              width: MediaQuery.sizeOf(context).width - 2,
              child: _buildGroupPostCard(post, phone: true),
            ),
          ),
        if (loading && posts.isNotEmpty) _buildLoadingNotice(),
      ],
    );
  }

  Widget _buildDesktopBoard(
    CommunityGroupSummary summary,
    List<CommunityPost> posts,
    bool loading,
    Object? error,
    CommunityHubProvider hub,
    KubusGrid grid,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final isMember = summary.isMember || _isGroupOwner(summary);
    final leftWidth = grid.readingX - grid.gutter - grid.gap;
    // Keep portrait posts readable at small desktop widths. The About
    // column folds under the group title when the post would be too narrow.
    final separateAbout = grid.span(5) >= 480;
    final mainWidth =
        grid.span(separateAbout ? 5 : 8) + CommunityPostCard.flatActionReach;
    final rightWidth = grid.span(3);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(
        top: KubusSpace.s34,
        bottom: KubusSpace.s55,
      ),
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: grid.gutter),
          child: _buildScreenActions(l10n),
        ),
        const SizedBox(height: KubusSpace.s8),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: grid.gutter),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: leftWidth,
                child: Padding(
                  padding: EdgeInsets.only(left: grid.titleX - grid.gutter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildDesktopGroupRail(summary, hub),
                      if (!separateAbout) ...[
                        const SizedBox(height: KubusSpace.s34),
                        _buildGroupAbout(summary),
                      ],
                    ],
                  ),
                ),
              ),
              // The card's own reach fills the rest of the 21 px gap.
              const SizedBox(
                width: KubusSpace.s21 - CommunityPostCard.flatActionReach,
              ),
              SizedBox(
                width: mainWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isMember) _buildComposer(summary, hub),
                    if (error != null)
                      _buildErrorNotice(error, summary, posts, hub),
                    if (posts.isEmpty && !loading && error == null)
                      _emptyGroup(l10n, isMember),
                    for (final post in posts) _buildGroupPostCard(post),
                    if (loading && posts.isNotEmpty) _buildLoadingNotice(),
                  ],
                ),
              ),
              if (separateAbout) ...[
                const SizedBox(width: KubusSpace.s21),
                SizedBox(
                  width: rightWidth,
                  child: _buildGroupAbout(summary),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _emptyGroup(AppLocalizations l10n, bool isMember) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s34),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l10n.communityGroupFeedEmptyTitle, style: type.rowTitle),
        if (isMember) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(l10n.communityGroupFeedEmptyDescription, style: type.small),
        ],
      ]),
    );
  }

  Widget _buildScreenActions(AppLocalizations l10n) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (!_embedded && !KubusIslandScope.railHasBackOf(context))
          _groupFeedIconButton(
            glyph: KubusGlyph.back,
            label: l10n.commonBack,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        if (!_embedded) const Spacer(),
        _groupFeedIconButton(
          glyph: KubusGlyph.more,
          label: l10n.commonMore,
          onPressed: () => _showGroupActions(),
        ),
      ],
    );
  }

  Widget _groupFeedIconButton({
    required KubusGlyph glyph,
    required String label,
    required VoidCallback? onPressed,
  }) =>
      IconButton(
        tooltip: label,
        onPressed: onPressed,
        style: const ButtonStyle(
          shape: WidgetStatePropertyAll(RoundedRectangleBorder()),
        ),
        icon: KubusIcon(glyph, color: KubusFamilyColors.of(context).ink),
      );

  Future<void> _showGroupActions() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final hub = context.read<CommunityHubProvider>();
    final session = CommunitySessionFence(hub);
    await showAccountModalBottomSheet<void>(
      context: context,
      backgroundColor: KubusFamilyColors.of(context).ground,
      builder: (sheetContext) => SafeArea(
        child: ListenableBuilder(
          listenable: hub,
          builder: (_, __) {
            if (!mounted || !session.isCurrent) {
              return Text(l10n.commonNotAvailable);
            }
            final group = _resolveGroup(hub);
            if (!group.isPublic && !group.isMember && !_isGroupOwner(group)) {
              return Text(l10n.commonNotAvailable);
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.all(KubusSpace.s21),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _groupFeedIconButton(
                      glyph: KubusGlyph.close,
                      label: l10n.commonClose,
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                  ),
                  _buildGroupAbout(group),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPhoneGroupHeader(
      CommunityGroupSummary summary, CommunityHubProvider hub) {
    final l10n = AppLocalizations.of(context)!;
    final isOwner = _isGroupOwner(summary);
    final isMember = summary.isMember || isOwner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
          child: KubusSquareTitle(
            title: l10n.commonGroup,
            slant: KubusSlant.rising,
            gutter: 0,
            contentGap: 0,
            beside: _buildGroupFacts(summary),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildJoinButton(summary, hub, isOwner, isMember),
              ),
              if (!isMember) ...[
                const SizedBox(width: KubusSpace.s21),
                Expanded(
                    child: Text(l10n.groupFeedJoinToPostLabel,
                        style: KubusFamilyType.of(context).small)),
              ],
            ],
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
          child: Text(
            summary.description?.trim().isNotEmpty == true
                ? summary.description!.trim()
                : l10n.communityGroupNoDescription,
            style: KubusFamilyType.of(context).small,
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopGroupRail(
      CommunityGroupSummary summary, CommunityHubProvider hub) {
    final l10n = AppLocalizations.of(context)!;
    final isOwner = _isGroupOwner(summary);
    final isMember = summary.isMember || isOwner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusSquareTitle(
          title: l10n.commonGroup,
          slant: KubusSlant.rising,
          contentGap: 0,
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(summary.name, style: KubusFamilyType.of(context).subheading),
        Text(
          '${summary.isPublic ? l10n.commonPublic : l10n.commonPrivate} · ${summary.memberCount} ${l10n.commonMembers}',
          style: KubusFamilyType.of(context).small,
        ),
        const SizedBox(height: KubusSpace.s21),
        _buildJoinButton(summary, hub, isOwner, isMember),
        if (!isMember) ...[
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.groupFeedJoinToPostLabel,
              style: KubusFamilyType.of(context).small),
        ],
      ],
    );
  }

  Widget _buildGroupFacts(CommunityGroupSummary summary) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(summary.name, style: KubusFamilyType.of(context).rowTitle),
          Text(
            '${summary.isPublic ? AppLocalizations.of(context)!.commonPublic : AppLocalizations.of(context)!.commonPrivate} · ${summary.memberCount} ${AppLocalizations.of(context)!.commonMembers}',
            style: KubusFamilyType.of(context).small,
          ),
        ],
      );

  Widget _buildJoinButton(CommunityGroupSummary summary,
      CommunityHubProvider hub, bool isOwner, bool isMember) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    if (!summary.isPublic && !isMember && !isOwner) {
      return SizedBox(
        height: 48,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            l10n.communityCreateGroupPrivateHint,
            style: KubusFamilyType.of(context).small,
          ),
        ),
      );
    }
    if (isOwner) {
      return Row(children: [
        const KubusIcon(KubusGlyph.check, size: 18),
        const SizedBox(width: KubusSpace.s8),
        Flexible(
            child: Text(l10n.commonOwner,
                style: KubusFamilyType.of(context).control)),
      ]);
    }
    final label = isMember ? l10n.commonJoined : l10n.commonJoin;
    return SizedBox(
      height: 48,
      child: TextButton.icon(
        onPressed: _membershipInFlight
            ? null
            : () => _handleMembershipTap(hub, summary),
        style: TextButton.styleFrom(
          backgroundColor: colors.ink,
          foregroundColor: colors.ground,
          textStyle: KubusFamilyType.of(context).control,
          shape: const RoundedRectangleBorder(),
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
          alignment: Alignment.center,
        ),
        icon: isMember
            ? KubusIcon(KubusGlyph.check, color: colors.ground, size: 18)
            : KubusIcon(KubusGlyph.add, color: colors.ground, size: 18),
        label: Text(label,
            style: KubusFamilyType.of(context)
                .control
                .copyWith(color: colors.ground)),
      ),
    );
  }

  Widget _buildGroupAbout(CommunityGroupSummary summary) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.settingsAboutSectionTitle,
            style: KubusFamilyType.of(context).heading),
        const SizedBox(height: KubusSpace.s8),
        Text(
          summary.description?.trim().isNotEmpty == true
              ? summary.description!.trim()
              : l10n.communityGroupNoDescription,
          style: KubusFamilyType.of(context).small,
        ),
        const SizedBox(height: KubusSpace.s34),
        Text(l10n.commonMembers, style: KubusFamilyType.of(context).subheading),
        const SizedBox(height: KubusSpace.s8),
        Text(l10n.commonMembersCount(summary.memberCount),
            style: KubusFamilyType.of(context).small),
      ],
    );
  }

  Widget _buildErrorNotice(Object error, CommunityGroupSummary summary,
      List<CommunityPost> posts, CommunityHubProvider hub) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(l10n.userProfilePostsLoadFailedDescription,
                style: KubusFamilyType.of(context).small),
          ),
          TextButton(
            onPressed: () => hub.loadGroupPosts(
              summary.id,
              refresh: posts.isEmpty,
              loadMore: false,
            ),
            child: Text(l10n.commonRetry),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingNotice() => Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s34),
        child: InlineLoading.square(
          size: 40,
          tileSize: 6,
          color: KubusFamilyColors.of(context).active,
        ),
      );

  CommunityGroupSummary _resolveGroup(CommunityHubProvider hub) {
    final match = hub.groups.firstWhere(
      (g) => g.id == _group.id,
      orElse: () => _group,
    );
    _group = match;
    return match;
  }

  Widget _buildComposer(
      CommunityGroupSummary summary, CommunityHubProvider hub) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final profileProvider = context.watch<ProfileProvider>();
    final isSignedIn = profileProvider.isSignedIn;
    final isMember = summary.isMember || _isGroupOwner(summary);
    final draft = hub.draft;

    if (!isSignedIn) {
      return Container(
        padding: const EdgeInsets.all(KubusSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(KubusRadius.lg),
        ),
        child: Row(
          children: [
            Icon(Icons.login, color: scheme.onSurface.withValues(alpha: 0.7)),
            const SizedBox(width: KubusSpacing.md),
            Expanded(
              child: Text(
                l10n.groupFeedSignInToPostLabel,
                style: KubusTypography.inter(
                    color: scheme.onSurface.withValues(alpha: 0.8)),
              ),
            ),
            TextButton(
              onPressed: () => const ContextualAuthGate().ensureAuthenticated(
                requirements: ProtectedActionRequirements.participant,
                context,
                actionLabel: l10n.commonCreate,
                returnRoute: '/community',
              ),
              child: Text(l10n.commonSignIn),
            ),
          ],
        ),
      );
    }

    if (!isMember) {
      return Container(
        padding: const EdgeInsets.all(KubusSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(KubusRadius.lg),
        ),
        child: Row(
          children: [
            Icon(Icons.lock_outline,
                color: scheme.onSurface.withValues(alpha: 0.7)),
            const SizedBox(width: KubusSpacing.md),
            Expanded(
              child: Text(
                summary.isPublic
                    ? l10n.groupFeedJoinToPostLabel
                    : l10n.communityCreateGroupPrivateHint,
                style: KubusTypography.inter(
                    color: scheme.onSurface.withValues(alpha: 0.8)),
              ),
            ),
            if (summary.isPublic)
              TextButton(
                onPressed: _membershipInFlight
                    ? null
                    : () => _handleMembershipTap(hub, summary),
                child: Text(l10n.commonJoin),
              ),
          ],
        ),
      );
    }

    final colors = KubusFamilyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _composerController,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              hintText: l10n.communityComposerTextHint,
              filled: false,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: BorderSide(color: colors.ink),
              ),
            ),
          ),
          CommunityComposerCharacterCounter(controller: _composerController),
          if (_composerMedia.isNotEmpty ||
              _composerMedia.publishError != null) ...[
            const SizedBox(height: KubusSpacing.md),
            CommunityComposerMediaTray(
              controller: _composerMedia,
              onAddPhotos: _pickComposerPhotos,
              onAddVideo: _pickComposerVideo,
              showAddActions: false,
              thumbnailSize: 80,
            ),
          ],
          const SizedBox(height: KubusSpacing.md),
          _buildComposerSubjectSelector(draft, hub),
          const SizedBox(height: KubusSpacing.md),
          Row(
            children: [
              IconButton(
                tooltip: l10n.commonImage,
                onPressed: _posting ? null : _pickComposerPhotos,
                icon: const KubusIcon(KubusGlyph.camera),
              ),
              IconButton(
                tooltip: l10n.communityComposerMediaAddVideo,
                onPressed: _posting ? null : _pickComposerVideo,
                icon: const KubusIcon(KubusGlyph.video),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                    backgroundColor: colors.ink,
                    foregroundColor: colors.ground,
                    textStyle: KubusFamilyType.of(context).control,
                    shape: const RoundedRectangleBorder()),
                onPressed:
                    _posting ? null : () => _submitGroupPost(summary, hub),
                child: _posting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: InlineLoading(tileSize: 4),
                      )
                    : Text(l10n.commonPost),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickComposerPhotos() async {
    final remaining = _composerMedia.remainingSlots;
    if (remaining <= 0) {
      _showComposerMediaLimit();
      return;
    }
    final picked = await pickCommunityComposerPhotos(limit: remaining);
    if (picked.isEmpty || !mounted) return;
    var added = 0;
    setState(() => added = _composerMedia.add(picked));
    final trimmed = communityComposerTrimmedMessage(
      AppLocalizations.of(context)!,
      added: added,
      picked: picked.length,
      max: _composerMedia.maxItems,
    );
    if (trimmed != null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(trimmed)),
      );
    }
  }

  Future<void> _pickComposerVideo() async {
    if (_composerMedia.isFull) {
      _showComposerMediaLimit();
      return;
    }
    final picked = await pickCommunityComposerVideo();
    if (picked == null || !mounted) return;
    setState(() => _composerMedia.add(<CommunityComposerPickedMedia>[picked]));
  }

  void _showComposerMediaLimit() {
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!
            .communityComposerMediaLimitReached(_composerMedia.maxItems)),
      ),
    );
  }

  Future<void> _submitGroupPost(
      CommunityGroupSummary summary, CommunityHubProvider hub) async {
    if (_posting) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final appModeProvider =
        Provider.of<AppModeProvider?>(context, listen: false);
    final typedContent = _composerController.text.trim();
    if (typedContent.isEmpty && _composerMedia.isEmpty) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.communityComposerAddContentToast)));
      return;
    }
    if (communityPostExceedsLimit(typedContent)) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityComposerCharacterLimitExceeded(
            kCommunityPostMaxCharacters,
          )),
        ),
      );
      return;
    }
    if (appModeProvider?.isIpfsFallbackMode ?? false) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(appModeProvider!.unavailableMessageFor('Posting')),
        ),
      );
      return;
    }

    final session = hub.session;
    setState(() => _posting = true);
    try {
      final api = BackendApiService();
      final draft = hub.draft;
      await _composerMedia.publish<Object?>(
        upload: (item, isCurrentSession) => uploadCommunityComposerMediaItem(
          api,
          item,
          metadata: {'scope': 'group_post', 'groupId': summary.id},
          isCurrentSession: isCurrentSession,
        ),
        submit: (mediaUrls) => hub.session != session
            ? Future<Object?>.value()
            : hub.submitGroupPost(
                summary.id,
                idempotencyKey: _composerMedia.submissionKey,
                content: typedContent.isNotEmpty
                    ? typedContent
                    : communityComposerMediaFallbackCaption(
                        l10n,
                        hasImages: _composerMedia.hasImages,
                        hasVideos: _composerMedia.hasVideos,
                      ),
                mediaUrls: mediaUrls.isEmpty ? null : mediaUrls,
                postType: communityComposerPostType(
                  hasImage: _composerMedia.hasImages,
                  hasVideo: _composerMedia.hasVideos,
                ),
                artworkId: draft.artwork?.id,
                subjectType: draft.subjectType,
                subjectId: draft.subjectId,
                subjects: draft.subjects,
              ),
      );

      if (!mounted || session != hub.session) return;
      setState(() {
        _posting = false;
        _composerController.clear();
        _composerMedia.clear();
      });
      hub.setDraftSubject();
      hub.setDraftArtwork(null);
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityComposerPostCreatedToast),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted || session != hub.session) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(communityGroupPostMembershipRequired(e)
              ? (summary.isPublic
                  ? l10n.groupFeedJoinToPostLabel
                  : l10n.communityCreateGroupPrivateHint)
              : communityComposerFailureMessage(
                  l10n,
                  e,
                  unuploadedMediaCount: _composerMedia.hasFailedUploads
                      ? _composerMedia.unuploadedCount
                      : null,
                )),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _posting = false);
      }
    }
  }

  Future<void> _toggleMembership(
      CommunityHubProvider hub, CommunityGroupSummary group) async {
    if (_membershipInFlight ||
        (!group.isPublic && !group.isMember && !_isGroupOwner(group))) {
      return;
    }
    final session = hub.session;
    setState(() => _membershipInFlight = true);
    try {
      if (group.isMember) {
        await hub.leaveGroup(group.id);
      } else {
        await hub.joinGroup(group.id);
      }
      if (!mounted || hub.session != session) return;
      setState(() {
        _group = _resolveGroup(hub);
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GroupFeedScreen: failed to update membership: $e');
      }
      if (!mounted || hub.session != session) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.communityGroupMembershipUpdateFailedToast)),
      );
    } finally {
      if (mounted) {
        setState(() => _membershipInFlight = false);
      }
    }
  }

  Future<void> _handleMembershipTap(
      CommunityHubProvider hub, CommunityGroupSummary group) async {
    if (_membershipInFlight) return;
    if (!group.isMember && !_isGroupOwner(group)) {
      final l10n = AppLocalizations.of(context)!;
      final authenticated =
          await const ContextualAuthGate().ensureAuthenticated(
        context,
        requirements: ProtectedActionRequirements.accountOnly,
        actionLabel: l10n.commonJoin,
        returnRoute: '/community',
        sourceScreen: 'group_feed',
      );
      if (!mounted || !authenticated) return;
    }
    await _toggleMembership(hub, group);
  }

  Widget _buildComposerSubjectSelector(
      CommunityPostDraft draft, CommunityHubProvider hub) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final subjectProvider = context.read<CommunitySubjectProvider>();
    final animationTheme = context.animationTheme;

    CommunitySubjectPreview? preview;
    final type = (draft.subjectType ?? '').trim();
    final id = (draft.subjectId ?? '').trim();
    if (type.isNotEmpty && id.isNotEmpty) {
      preview = subjectProvider.previewFor(
        CommunitySubjectRef(type: type, id: id),
      );
    }
    if (preview == null && draft.artwork != null) {
      preview = CommunitySubjectPreview(
        ref: CommunitySubjectRef(type: 'artwork', id: draft.artwork!.id),
        title: draft.artwork!.title,
        imageUrl: MediaUrlResolver.resolveDisplayUrl(draft.artwork!.imageUrl),
      );
    }

    final previewValue = preview;
    final bool hasSubject = previewValue != null;
    final subjectCount = draft.subjects.length;
    final String label;
    final String title;
    final IconData subjectIcon;
    final String? imageUrl;
    if (previewValue == null) {
      label = l10n.communitySubjectSelectPrompt;
      title = l10n.communitySubjectSelectTitle;
      subjectIcon = Icons.link;
      imageUrl = null;
    } else {
      final linkedLabel = l10n.communitySubjectLinkedLabel(
        _subjectTypeLabel(l10n, previewValue.ref.normalizedType),
      );
      label =
          subjectCount > 1 ? '$linkedLabel +${subjectCount - 1}' : linkedLabel;
      title = previewValue.title;
      subjectIcon = _subjectTypeIcon(previewValue.ref.normalizedType);
      imageUrl = previewValue.imageUrl;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () async {
        final selection = await CommunitySubjectPicker.pick(context,
            initialType: draft.subjectType);
        if (selection == null) return;
        if (selection.cleared) {
          hub.setDraftSubject();
          hub.setDraftArtwork(null);
          return;
        }
        final selected = selection.preview;
        if (selected == null) return;
        subjectProvider.upsertPreview(selected);
        hub.setDraftSubject(
            type: selected.ref.normalizedType, id: selected.ref.id);
        if (selected.ref.normalizedType == 'artwork') {
          hub.setDraftArtwork(
            CommunityArtworkReference(
              id: selected.ref.id,
              title: selected.title,
              imageUrl: selected.imageUrl,
            ),
          );
        } else {
          hub.setDraftArtwork(null);
        }
      },
      child: AnimatedContainer(
        duration: animationTheme.short,
        curve: animationTheme.defaultCurve,
        padding: const EdgeInsets.all(KubusSpacing.md),
        decoration: BoxDecoration(
          border: Border.all(
            color: hasSubject ? scheme.primary : scheme.outline,
          ),
        ),
        child: Row(
          children: [
            if (previewValue != null && imageUrl != null && imageUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(KubusRadius.md),
                child: Image.network(
                  imageUrl,
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Icon(
                    subjectIcon,
                    color: scheme.onSurface,
                  ),
                ),
              )
            else
              Icon(
                subjectIcon,
                color: scheme.onSurface,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: KubusTypography.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: KubusTypography.inter(
                      fontSize: 12,
                      color: scheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: scheme.onSurface.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }

  String _subjectTypeLabel(AppLocalizations l10n, String type) {
    switch (type.toLowerCase()) {
      case 'artwork':
        return l10n.commonArtwork;
      case 'exhibition':
        return l10n.commonExhibition;
      case 'collection':
        return l10n.commonCollection;
      case 'institution':
        return l10n.commonInstitution;
      default:
        return l10n.commonDetails;
    }
  }

  IconData _subjectTypeIcon(String type) {
    switch (type.toLowerCase()) {
      case 'artwork':
        return Icons.view_in_ar;
      case 'exhibition':
        return AppColorUtils.exhibitionIcon;
      case 'collection':
        return Icons.collections_bookmark_outlined;
      case 'institution':
        return Icons.apartment_outlined;
      default:
        return Icons.info_outline;
    }
  }

  Widget _buildGroupPostCard(CommunityPost post, {bool phone = false}) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    return CommunityPostCard(
      post: post,
      groupFeed: true,
      flatFeed: phone,
      desktopFeed: !phone,
      accentColor: themeProvider.accentColor,
      onOpenPostDetail: _openPostDetail,
      onOpenProfileIdentity: (identity) =>
          openProfileIdentity(context, identity),
      onToggleLike: () => _toggleLike(post),
      onOpenComments: () => _openPostDetail(post),
      onRepost: () {
        if (post.postType == 'repost' &&
            Provider.of<ProfileProvider>(context, listen: false)
                .isCurrentAccountActor(
              accountId: post.authorUserId,
              wallet: post.authorWallet,
            )) {
          _showRepostOptions(post);
        } else {
          _showRepostModal(post);
        }
      },
      onShare: () => _sharePost(post),
      onToggleBookmark: () => _toggleBookmark(post),
      onMoreOptions: () => _showPostOptionsForPost(post),
      onShowLikes: () => _showPostLikes(post.id),
      onShowReposts: () => _viewRepostsList(post),
      onOpenSubject: (preview) => CommunitySubjectNavigation.open(
        context,
        subject: preview.ref,
        titleOverride: preview.title,
      ),
    );
  }

  void _openPostDetail(CommunityPost post,
      {PostDetailInitialAction? initialAction}) {
    final hub = Provider.of<CommunityHubProvider>(context, listen: false);
    final groupId = post.groupId ?? _group.id;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          post: post,
          initialAction: initialAction,
          isPrivateGroupPost: !_group.isPublic,
          onClose: () {
            Navigator.of(context).maybePop();
          },
          onPostDeleted: () {
            hub.removeGroupPost(groupId, post.id);
          },
        ),
      ),
    );
  }

  /// Whether the signed-in session owns [group]. The server's owner flag is
  /// trusted first; otherwise the owner account id, then the legacy owner wallet.
  bool _isGroupOwner(CommunityGroupSummary group) {
    if (group.isOwner) return true;
    return Provider.of<ProfileProvider>(context, listen: false)
        .isCurrentAccountActor(
      accountId: group.ownerUserId,
      wallet: group.ownerWallet,
    );
  }

  Future<void> _showPostOptionsForPost(CommunityPost post) async {
    if (!mounted) return;
    final isOwner = Provider.of<ProfileProvider>(context, listen: false)
        .isCurrentAccountActor(
      accountId: post.authorUserId,
      wallet: post.authorWallet,
    );

    final action = await showCommunityPostOptionsSheet(
      context: context,
      post: post,
      isOwner: isOwner,
    );
    if (!mounted || action == null) return;

    switch (action) {
      case CommunityPostOptionsAction.block:
        setState(() {});
        break;
      case CommunityPostOptionsAction.report:
        _openPostDetail(post, initialAction: PostDetailInitialAction.report);
        break;
      case CommunityPostOptionsAction.edit:
        _openPostDetail(post, initialAction: PostDetailInitialAction.edit);
        break;
      case CommunityPostOptionsAction.delete:
        await _confirmDeleteFeedPost(post);
        break;
    }
  }

  Future<void> _confirmDeleteFeedPost(CommunityPost post) async {
    if (!mounted) return;
    if (_deleteDialogOpenPostIds.contains(post.id)) return;
    _deleteDialogOpenPostIds.add(post.id);
    AppRefreshProvider? appRefresh;
    try {
      appRefresh = Provider.of<AppRefreshProvider>(context, listen: false);
    } catch (_) {}
    final hub = Provider.of<CommunityHubProvider>(context, listen: false);
    final groupId = post.groupId ?? _group.id;
    try {
      await confirmAndDeleteCommunityPost(
        context: context,
        post: post,
        onDeleted: () {
          hub.removeGroupPost(groupId, post.id);
          hub.removeArtFeedPost(post.id);
          appRefresh?.triggerCommunity();
        },
      );
    } finally {
      _deleteDialogOpenPostIds.remove(post.id);
    }
  }

  Future<void> _toggleLike(CommunityPost post) async {
    final wasLiked = post.isLiked;
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonLikes.toLowerCase(),
      returnRoute: '/p/${Uri.encodeComponent(post.id)}',
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: 'group_feed',
    );
    if (!authenticated || !mounted) return;
    try {
      final interactions = context.read<CommunityInteractionsProvider>();
      final requestSession = interactions.session;
      final confirmedLike = await interactions.togglePostLike(post);

      if (!mounted ||
          interactions.session != requestSession ||
          (!wasLiked && !confirmedLike)) {
        return;
      }
      setState(() {});

      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            !wasLiked
                ? l10n.postDetailPostLikedToast
                : l10n.postDetailLikeRemovedToast,
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GroupFeedScreen: togglePostLike failed: $e');
      }
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityToggleLikeFailedToast),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _toggleBookmark(CommunityPost post) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: '/p/${Uri.encodeComponent(post.id)}',
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: 'group_feed',
    );
    if (!authenticated || !mounted) return;
    try {
      await CommunityPostSaveController.toggle(context, post);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            post.isBookmarked
                ? l10n.communityBookmarkAddedToast
                : l10n.communityBookmarkRemovedToast,
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GroupFeedScreen: bookmark toggle failed: $e');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityBookmarkUpdateFailedToast),
          duration: const Duration(seconds: 2),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  void _sharePost(CommunityPost post) {
    ShareService().showShareSheet(
      context,
      target: ShareTarget.post(postId: post.id, title: post.content),
      sourceScreen: 'group_feed',
    );
  }

  void _showPostLikes(String postId) {
    final l10n = AppLocalizations.of(context)!;
    _showLikesDialog(
      title: l10n.communityPostLikesTitle,
      loader: () => BackendApiService().getPostLikes(postId),
    );
  }

  void _showLikesDialog({
    required String title,
    required Future<List<CommunityLikeUser>> Function() loader,
  }) {
    if (!mounted) return;

    final theme = Theme.of(context);
    late final future = loader();

    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.6,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(KubusRadius.xl),
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: KubusTypography.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      color: theme.colorScheme.onSurface,
                      onPressed: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<List<CommunityLikeUser>>(
                  future: future,
                  builder: (context, snapshot) {
                    final l10n = AppLocalizations.of(context)!;
                    if (snapshot.connectionState != ConnectionState.done) {
                      return Center(
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: InlineLoading(
                            expand: true,
                            shape: BoxShape.circle,
                            tileSize: 4.0,
                          ),
                        ),
                      );
                    }

                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(KubusSpacing.lg),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.error_outline,
                                color: theme.colorScheme.error,
                                size: 36,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l10n.postDetailLoadLikesFailedMessage,
                                style: KubusTypography.inter(
                                  fontSize: 14,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final likes = snapshot.data ?? <CommunityLikeUser>[];
                    if (likes.isEmpty) {
                      return Center(
                        child: EmptyStateCard(
                          icon: Icons.favorite_border,
                          title: l10n.postDetailNoLikesTitle,
                          description: l10n.postDetailNoLikesDescription,
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      itemCount: likes.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final user = likes[index];
                        final walletAddress = (user.walletAddress ?? '').trim();
                        final wallet = walletAddress.isNotEmpty
                            ? walletAddress
                            : user.userId.trim();
                        final identity = user.profileIdentityData;

                        final subtitle = identity.handle ??
                            (wallet.isNotEmpty ? maskWallet(wallet) : null);
                        return ListTile(
                          onTap: () => openProfileIdentity(context, identity),
                          leading: KubusIdentityAvatar.fromIdentity(
                            identity,
                            radius: 20,
                            allowFabricatedFallback: true,
                          ),
                          title: Text(
                            identity.label,
                            style: KubusTypography.inter(
                                fontWeight: FontWeight.w600),
                          ),
                          subtitle: subtitle == null
                              ? null
                              : Text(
                                  subtitle,
                                  style: KubusTypography.inter(fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _viewRepostsList(CommunityPost post) async {
    if (!mounted) return;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KubusRadius.xl),
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.communityRepostedByTitle,
                    style: KubusTypography.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: BackendApiService().getPostReposts(postId: post.id),
                builder: (context, snapshot) {
                  final l10n = AppLocalizations.of(context)!;
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: InlineLoading(width: 40, height: 40));
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        l10n.communityRepostsLoadFailedMessage,
                        style: KubusTypography.inter(),
                      ),
                    );
                  }
                  final reposts = snapshot.data ?? [];
                  if (reposts.isEmpty) {
                    return Center(
                      child: EmptyStateCard(
                        icon: Icons.repeat,
                        title: l10n.communityNoRepostsTitle,
                        description: l10n.communityNoRepostsDescription,
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: reposts.length,
                    itemBuilder: (ctx, idx) {
                      final repost = reposts[idx];
                      final user = repost['user'] as Map<String, dynamic>?;
                      final wallet = WalletUtils.coalesce(
                        walletAddress: user?['walletAddress']?.toString(),
                        wallet: user?['wallet_address']?.toString() ??
                            user?['wallet']?.toString(),
                        userId: user?['id']?.toString(),
                        fallback: '',
                      );
                      final comment = repost['repostComment'] as String?;
                      final createdAt =
                          DateTime.tryParse(repost['createdAt'] ?? '');
                      final identity = communityRepostIdentityDataFromPayload(
                        user,
                        fallbackLabel: wallet.isNotEmpty
                            ? maskWallet(wallet)
                            : l10n.commonUnknown,
                      );
                      final subtitle = identity.handle ??
                          (wallet.isNotEmpty ? maskWallet(wallet) : null);

                      return ListTile(
                        onTap: () => openProfileIdentity(context, identity),
                        leading: KubusIdentityAvatar.fromIdentity(
                          identity,
                          radius: 20,
                          allowFabricatedFallback: false,
                        ),
                        title: Text(
                          identity.label,
                          style: KubusTypography.inter(
                              fontWeight: FontWeight.w600),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (subtitle != null)
                              Text(subtitle,
                                  style: KubusTypography.inter(fontSize: 12)),
                            if (comment != null && comment.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                comment,
                                style: KubusTypography.inter(fontSize: 12),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                        trailing: createdAt != null
                            ? Text(
                                _getTimeAgo(createdAt),
                                style: KubusTypography.inter(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              )
                            : null,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showRepostModal(CommunityPost post) {
    if (!mounted) return;
    final theme = Theme.of(context);
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final repostContentController = TextEditingController();
    final l10n = AppLocalizations.of(context)!;

    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => KeyboardInsetPadding(
        child: Container(
          height: MediaQuery.of(context).size.height * 0.75,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(KubusRadius.xl),
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.postDetailRepostTitle,
                      style: KubusTypography.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          child: Text(l10n.commonCancel,
                              style: KubusTypography.inter()),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () async {
                            final content = repostContentController.text.trim();
                            Navigator.pop(sheetContext);
                            final messenger = ScaffoldMessenger.of(context);

                            try {
                              await BackendApiService().createRepost(
                                originalPostId: post.id,
                                content: content.isNotEmpty ? content : null,
                              );
                              BackendApiService().trackAnalyticsEvent(
                                eventType: 'repost_created',
                                postId: post.id,
                                metadata: {'has_comment': content.isNotEmpty},
                              );

                              if (!mounted) return;
                              setState(() {
                                post.shareCount =
                                    (post.shareCount + 1).clamp(0, 1 << 30);
                              });
                              messenger.showKubusSnackBar(
                                SnackBar(
                                  content: Text(
                                    content.isEmpty
                                        ? l10n.postDetailRepostSuccessToast
                                        : l10n
                                            .postDetailRepostWithCommentSuccessToast,
                                  ),
                                ),
                              );
                            } catch (e) {
                              if (kDebugMode) {
                                debugPrint(
                                    'GroupFeedScreen: repost failed: $e');
                              }
                              if (!mounted) return;
                              messenger.showKubusSnackBar(
                                SnackBar(
                                  content:
                                      Text(l10n.postDetailRepostFailedToast),
                                ),
                              );
                            }
                          },
                          child: Text(
                            l10n.postDetailRepostButton,
                            style: KubusTypography.inter(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: TextField(
                  controller: repostContentController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: l10n.postDetailRepostThoughtsHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(KubusRadius.md),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: KubusSpacing.md),
              Expanded(
                child: CommunityMediaViewport(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KubusSpacing.lg,
                      ),
                      child: CommunityPostCard(
                        post: post,
                        accentColor: themeProvider.accentColor,
                        onOpenPostDetail: _openPostDetail,
                        onOpenProfileIdentity: (identity) =>
                            openProfileIdentity(context, identity),
                        onToggleLike: () => _toggleLike(post),
                        onOpenComments: () => _openPostDetail(post),
                        onRepost: () {},
                        onShare: () {},
                        onToggleBookmark: () => _toggleBookmark(post),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRepostOptions(CommunityPost post) async {
    if (!mounted) return;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final shouldUnrepost = await showAccountModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        padding: const EdgeInsets.all(KubusSpacing.lg),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KubusRadius.xl),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline,
                  color: KubusColorRoles.of(context).destructive),
              title: Text(
                l10n.communityUnrepostAction,
                style: KubusTypography.inter(
                    color: KubusColorRoles.of(context).destructive),
              ),
              onTap: () => Navigator.pop(sheetContext, true),
            ),
          ],
        ),
      ),
    );
    if (!mounted || shouldUnrepost != true) return;
    await _unrepostPost(post);
  }

  Future<void> _unrepostPost(CommunityPost post) async {
    if (!mounted) return;
    if (_deleteDialogOpenPostIds.contains(post.id) ||
        _deleteInFlightPostIds.contains(post.id)) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    _deleteDialogOpenPostIds.add(post.id);

    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title:
            Text(l10n.communityUnrepostTitle, style: KubusTypography.inter()),
        content: Text(
          l10n.communityUnrepostConfirmBody,
          style: KubusTypography.inter(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.commonCancel, style: KubusTypography.inter()),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l10n.communityUnrepostAction,
              style: KubusTypography.inter(),
            ),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenPostIds.remove(post.id);
    });

    if (confirmed != true || !mounted) return;
    if (_deleteInFlightPostIds.contains(post.id)) return;
    _deleteInFlightPostIds.add(post.id);

    try {
      await BackendApiService().deleteRepost(post.id);
      ProfilePackageMutationTracker.postDeleted(
        authorWallet: post.authorWallet ?? post.authorId,
      );
      BackendApiService().trackAnalyticsEvent(
        eventType: 'repost_deleted',
        postId: post.originalPostId ?? post.id,
        metadata: {'repost_id': post.id},
      );

      if (!mounted) return;
      final hub = Provider.of<CommunityHubProvider>(context, listen: false);
      final groupId = post.groupId ?? _group.id;
      hub.removeGroupPost(groupId, post.id);
      hub.removeArtFeedPost(post.id);
      try {
        Provider.of<AppRefreshProvider>(context, listen: false)
            .triggerCommunity();
      } catch (_) {}
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityRepostRemovedToast)),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GroupFeedScreen: unrepost failed: $e');
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityUnrepostFailedToast)),
      );
    } finally {
      _deleteInFlightPostIds.remove(post.id);
    }
  }

  String _getTimeAgo(DateTime timestamp) {
    final l10n = AppLocalizations.of(context)!;
    final difference = DateTime.now().difference(timestamp);
    if (difference.inSeconds < 60) {
      return l10n.commonTimeAgoJustNow;
    } else if (difference.inMinutes < 60) {
      return l10n.commonTimeAgoMinutes(difference.inMinutes);
    } else if (difference.inHours < 24) {
      return l10n.commonTimeAgoHours(difference.inHours);
    } else if (difference.inDays < 7) {
      return l10n.commonTimeAgoDays(difference.inDays);
    } else {
      final weeks = (difference.inDays / 7).floor();
      return l10n.commonTimeAgoWeeks(weeks);
    }
  }
}
