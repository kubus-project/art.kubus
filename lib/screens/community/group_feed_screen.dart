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
import '../../widgets/community/community_composer_controls.dart';
import '../../widgets/community/community_composer_layout.dart';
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
import '../../utils/community_screen_utils.dart';
import '../../utils/community_subject_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/search_suggestions.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/common/keyboard_inset_padding.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/community/community_post_card.dart';
import '../../widgets/community/community_post_options_sheet.dart';
import '../../widgets/community/community_subject_picker.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/inline_loading.dart';
import 'post_detail_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/common/kubus_send_hold.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/common/kubus_title_ramp.dart' show KubusSlant;
import '../../widgets/home/home_parts.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../art/ar_sheets.dart' show showAccountKubusSheet;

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
  bool _membershipRequiredToPost = false;
  String? _composerFailureMessage;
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
      _membershipRequiredToPost = false;
      _composerFailureMessage = null;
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
    return CommunityMediaViewport(
      child: Consumer<CommunityHubProvider>(
        builder: (context, hub, _) {
          final summary = _resolveGroup(hub);
          final privateWithoutAccess =
              !summary.isPublic && !summary.isMember && !_isGroupOwner(summary);
          if (privateWithoutAccess) {
            // Membership is revalidated before the page asks for private posts
            // or draws the group's name.
            hub.showDirectory();
            return _buildPrivateGate(hub);
          }
          final posts = hub
              .visibleGroupPosts(summary.id,
                  interactions: context.read<CommunityInteractionsProvider>())
              .where((post) => !CommunityTimeline.isBlocked(post))
              .toList(growable: false);
          final loading = hub.groupPostsLoading(summary.id);
          final error = hub.groupPostsError(summary.id);

          final isMember = summary.isMember || _isGroupOwner(summary);
          final groupTitle = summary.name.trim().isEmpty
              ? AppLocalizations.of(context)!.commonGroup
              : summary.name.trim();
          // Words and pictures typed here live only on this page, so leaving
          // asks first, and the page stays while they are being sent.
          return KubusSendHold(
            busy: _posting,
            builder: (context, held) => ListenableBuilder(
              listenable: Listenable.merge(
                  <Listenable>[_composerController, _composerMedia]),
              builder: (context, child) => CreatorUnsavedGuard(
                dirty: isMember &&
                    (_composerController.text.trim().isNotEmpty ||
                        _composerMedia.isNotEmpty ||
                        hub.draft.subjects.isNotEmpty ||
                        hub.draft.location != null ||
                        hub.draft.locationLabel != null ||
                        hub.draft.tags.isNotEmpty ||
                        hub.draft.mentions.isNotEmpty),
                busy: held,
                child: child!,
              ),
              child: KubusPage(
                title: groupTitle,
                place: KubusPlace.community,
                slant: KubusSlant.rising,
                actions: HomeSquare(
                  KubusGlyph.more,
                  AppLocalizations.of(context)!.commonMore,
                  _showGroupActions,
                ),
                onBack: () => Navigator.of(context).maybePop(),
                backHeld: held,
                embedded: _embedded,
                shellMenu: _embedded,
                island: _hasPhoneIslandProvider(),
                holdSide: true,
                contentReach: CommunityPostCard.flatActionReach,
                side: _buildGroupSide(summary, hub, isMember),
                slivers: _buildGroupSlivers(
                  summary,
                  posts,
                  loading,
                  error,
                  hub,
                  isMember,
                ),
                onRefresh: () => hub.loadGroupPosts(
                  summary.id,
                  refresh: true,
                  loadMore: false,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildGroupSlivers(
    CommunityGroupSummary summary,
    List<CommunityPost> posts,
    bool loading,
    Object? error,
    CommunityHubProvider hub,
    bool isMember,
  ) =>
      <Widget>[
        if (isMember)
          _onColumn(
            Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s21),
              child: _buildComposer(summary, hub),
            ),
          ),
        if (error != null) _onColumn(_buildErrorNotice(summary, posts, hub)),
        if (posts.isEmpty && !loading && error == null)
          _onColumn(_emptyGroup(AppLocalizations.of(context)!, isMember)),
        if (posts.isNotEmpty)
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildGroupPostCard(
                posts[index],
                phone: MediaQuery.sizeOf(context).width < KubusGrid.desktopFrom,
              ),
              childCount: posts.length,
            ),
          ),
        if (loading)
          _onColumn(
            // The first read waits inside the page: the name, Back and the
            // island stand from the first moment.
            posts.isEmpty
                ? const KubusSectionLoading(rows: 3, rowHeight: 89)
                : _buildLoadingNotice(),
          ),
        if (error == null && !loading && hub.groupPostsHasMore(summary.id))
          _onColumn(_buildLoadMore(summary, hub)),
      ];

  Widget _onColumn(Widget child) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: CommunityPostCard.flatActionReach,
          ),
          child: child,
        ),
      );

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
    final Widget content;
    if (directoryError != null) {
      content = HomeMessage(l10n.commonDidNotLoad, retry: hub.retryGroups);
    } else if (waitingForDirectory) {
      content = InlineLoading.square(
        size: 32,
        tileSize: 5,
        color: KubusFamilyColors.of(context).active,
      );
    } else if (filtered || hub.hasMoreGroups) {
      content = HomeLink(
        filtered
            ? l10n.communityClearSearchTooltip
            : l10n.savedItemsLoadMoreButton,
        () => hub.loadGroups(
          search: '',
          refresh: filtered,
          loadMore: !filtered,
        ),
        start: true,
      );
    } else {
      content = Text(l10n.communityCreateGroupPrivateHint,
          style: KubusFamilyType.of(context).body);
    }
    return KubusPage(
      title: l10n.commonGroup,
      place: KubusPlace.community,
      slant: KubusSlant.rising,
      onBack: () => Navigator.of(context).maybePop(),
      embedded: _embedded,
      shellMenu: _embedded,
      island: _hasPhoneIslandProvider(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s21),
            child: content,
          ),
        ),
      ],
    );
  }

  bool _hasPhoneIslandProvider() {
    try {
      return context.read<NotificationProvider?>() != null;
    } catch (_) {
      return false;
    }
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

  Future<void> _showGroupActions() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final hub = context.read<CommunityHubProvider>();
    final session = CommunitySessionFence(hub);
    await showAccountKubusSheet<void>(
      context: context,
      title: l10n.settingsAboutSectionTitle,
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
                  _buildGroupAbout(group, showHeading: false),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildGroupSide(
    CommunityGroupSummary summary,
    CommunityHubProvider hub,
    bool isMember,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final isOwner = _isGroupOwner(summary);
    return <Widget>[
      _buildGroupFacts(summary),
      const SizedBox(height: KubusSpace.s21),
      // The board's 168 px action on the column's left edge, not a band.
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: _joinWidth),
          child: _buildJoinButton(summary, hub, isOwner, isMember),
        ),
      ),
      if (!isMember) ...[
        const SizedBox(height: KubusSpace.s13),
        Text(l10n.groupFeedJoinToPostLabel,
            style: KubusFamilyType.of(context).small),
      ],
      // On a phone the composer or the first post follows: 34 px under.
      const SizedBox(height: KubusSpace.s34),
    ];
  }

  static const double _joinWidth = 168;

  Widget _buildGroupFacts(CommunityGroupSummary summary) {
    final l10n = AppLocalizations.of(context)!;
    final visibility =
        summary.isPublic ? l10n.commonPublic : l10n.commonPrivate;
    final facts = summary.memberCount > 0
        ? '$visibility · ${l10n.commonMembersCount(summary.memberCount)}'
        : visibility;
    return Text(facts, style: KubusFamilyType.of(context).small);
  }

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
        // One ink action on a page (R63.1): for a member that is Post.
        style: TextButton.styleFrom(
          backgroundColor: isMember ? colors.ground : colors.ink,
          foregroundColor: isMember ? colors.ink : colors.ground,
          side: isMember ? BorderSide(color: colors.ink, width: 2) : null,
          textStyle: KubusFamilyType.of(context).control,
          shape: const RoundedRectangleBorder(),
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
          alignment: Alignment.center,
        ),
        icon: KubusIcon(isMember ? KubusGlyph.check : KubusGlyph.add,
            color: isMember ? colors.ink : colors.ground, size: 18),
        label: Text(label,
            style: KubusFamilyType.of(context)
                .control
                .copyWith(color: isMember ? colors.ink : colors.ground)),
      ),
    );
  }

  Widget _buildGroupAbout(
    CommunityGroupSummary summary, {
    bool showHeading = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeading) ...[
          Text(l10n.settingsAboutSectionTitle,
              style: KubusFamilyType.of(context).heading),
          const SizedBox(height: KubusSpace.s8),
        ],
        KubusFamilyBrandText(
          summary.description?.trim().isNotEmpty == true
              ? summary.description!.trim()
              : l10n.communityGroupNoDescription,
          style: KubusFamilyType.of(context).small,
        ),
        if (summary.memberCount > 0) ...[
          const SizedBox(height: KubusSpace.s34),
          Text(l10n.commonMembers,
              style: KubusFamilyType.of(context).subheading),
          const SizedBox(height: KubusSpace.s8),
          Text(l10n.commonMembersCount(summary.memberCount),
              style: KubusFamilyType.of(context).small),
        ],
      ],
    );
  }

  Widget _buildErrorNotice(CommunityGroupSummary summary,
      List<CommunityPost> posts, CommunityHubProvider hub) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: HomeMessage(
        l10n.commonDidNotLoad,
        retry: () => hub.loadGroupPosts(
          summary.id,
          refresh: posts.isEmpty,
          loadMore: false,
        ),
      ),
    );
  }

  Widget _buildLoadMore(
    CommunityGroupSummary summary,
    CommunityHubProvider hub,
  ) =>
      Padding(
        padding: const EdgeInsets.only(top: KubusSpace.s21),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: HomeLink(
            AppLocalizations.of(context)!.savedItemsLoadMoreButton,
            () => hub.loadGroupPosts(summary.id, loadMore: true),
            start: true,
          ),
        ),
      );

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
    final profileProvider = context.watch<ProfileProvider>();
    final isSignedIn = profileProvider.isSignedIn;
    final isMember = summary.isMember || _isGroupOwner(summary);
    final draft = hub.draft;
    final wide = MediaQuery.sizeOf(context).width >= KubusGrid.desktopFrom;

    if (!isSignedIn) {
      return HomeMessage(
        l10n.groupFeedSignInToPostLabel,
        action: HomeLink(
          l10n.commonSignIn,
          () => const ContextualAuthGate().ensureAuthenticated(
            requirements: ProtectedActionRequirements.participant,
            context,
            actionLabel: l10n.commonCreate,
            returnRoute: '/community',
          ),
        ),
      );
    }

    if (!isMember) {
      return HomeMessage(
        summary.isPublic
            ? l10n.groupFeedJoinToPostLabel
            : l10n.communityCreateGroupPrivateHint,
        action: summary.isPublic
            ? HomeLink(
                l10n.commonJoin,
                () => _handleMembershipTap(hub, summary),
              )
            : null,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s13),
      child: CommunityComposerFormBody(
        target: Row(
          children: [
            const KubusIcon(KubusGlyph.community, size: 24),
            const SizedBox(width: KubusSpace.s13),
            // Neither the words nor the name is cut on a narrow phone.
            Expanded(
              child: Wrap(
                spacing: KubusSpace.s8,
                children: [
                  Text(l10n.communityComposerTargetGroupLabel,
                      style: KubusFamilyType.of(context).body),
                  Text(summary.name, style: KubusFamilyType.of(context).body),
                ],
              ),
            ),
          ],
        ),
        category: CommunityComposerCategorySelector(
          options: buildCommunityComposerCategoryOptions(
            l10n: l10n,
            variant: wide
                ? CommunityComposerCategoryLabelVariant.desktop
                : CommunityComposerCategoryLabelVariant.mobile,
          ),
          selectedValue: draft.category,
          variant: wide
              ? CommunityComposerCategorySelectorVariant.desktop
              : CommunityComposerCategorySelectorVariant.mobile,
          onSelected: hub.setDraftCategory,
        ),
        textField: CommunityComposerTextField(
          label: l10n.communityComposerTextLabel,
          hint: l10n.communityComposerTextHint,
          controller: _composerController,
          enabled: !_posting,
          onChanged: (_) => setState(() {}),
          maxLines: 5,
          counter: CommunityComposerCharacterCounter(
            controller: _composerController,
          ),
        ),
        attachments: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CommunityComposerAddActions(
              children: [
                CommunityComposerMediaAddAction(
                  controller: _composerMedia,
                  glyph: KubusGlyph.camera,
                  label: l10n.communityComposerMediaAddPhotos,
                  onPressed: _posting ? null : _pickComposerPhotos,
                ),
                CommunityComposerMediaAddAction(
                  controller: _composerMedia,
                  glyph: KubusGlyph.video,
                  label: l10n.communityComposerMediaAddVideo,
                  onPressed: _posting ? null : _pickComposerVideo,
                ),
                CommunityComposerAddAction(
                  glyph: KubusGlyph.link,
                  label: l10n.communitySubjectSelectPrompt,
                  onPressed: _posting
                      ? null
                      : () => _selectComposerSubject(draft, hub),
                ),
                CommunityComposerAddAction(
                  glyph: KubusGlyph.locate,
                  label: l10n.desktopCommunityComposerAddLocationTooltip,
                  onPressed: _posting ? null : () => _pickComposerLocation(hub),
                ),
              ],
            ),
            _buildComposerSubjectSelector(draft, hub),
            CommunityComposerLocationControl(
              locationName: draft.locationLabel ?? draft.location?.name,
              removeLabel: l10n.commonRemove,
              onRemove: _posting ? null : () => hub.setDraftLocation(null),
            ),
          ],
        ),
        media: CommunityComposerMediaTray(
          controller: _composerMedia,
          showFailure: false,
        ),
        metadata: _buildComposerMetadata(draft, hub),
        failure: _membershipRequiredToPost
            ? HomeMessage(
                summary.isPublic
                    ? l10n.groupFeedJoinToPostLabel
                    : l10n.communityCreateGroupPrivateHint,
                action: summary.isPublic
                    ? HomeLink(
                        l10n.commonJoin,
                        () => _handleMembershipTap(
                          hub,
                          summary.copyWith(isMember: false, isOwner: false),
                        ),
                      )
                    : null,
              )
            : _composerFailureMessage == null
                ? null
                : KubusProblemLine(
                    _composerFailureMessage!,
                    retryLabel: l10n.commonRetry,
                    onRetry:
                        _posting ? null : () => _submitGroupPost(summary, hub),
                  ),
        action: CommunityComposerSubmitAction(
          label: l10n.communityComposerSubmitPostButton,
          isLoading: _posting,
          width: MediaQuery.sizeOf(context).width >= KubusGrid.desktopFrom
              ? 208
              : null,
          onPressed: _posting ? null : () => _submitGroupPost(summary, hub),
        ),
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
          content: Text(l10n.communityOfflinePosting),
        ),
      );
      return;
    }

    final session = hub.session;
    setState(() {
      _posting = true;
      _membershipRequiredToPost = false;
      _composerFailureMessage = null;
    });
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
        submit: (mediaUrls) async {
          if (hub.session != session) return null;
          final created = await hub.submitGroupPost(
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
            category: draft.category,
            tags: draft.tags,
            mentions: draft.mentions,
            location: draft.location,
            locationLabel: draft.locationLabel,
          );
          if (created == null) {
            throw StateError('Group post creation failed');
          }
          return created;
        },
      );

      if (!mounted || session != hub.session) return;
      setState(() {
        _posting = false;
        _composerController.clear();
        _composerMedia.clear();
      });
      hub.setDraftSubject();
      hub.setDraftArtwork(null);
      hub.setDraftLocation(null);
      for (final tag in draft.tags) {
        hub.removeTag(tag);
      }
      for (final mention in draft.mentions) {
        hub.removeMention(mention);
      }
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityComposerPostCreatedToast),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted || session != hub.session) return;
      final membershipRequired = communityGroupPostMembershipRequired(e);
      setState(() {
        _membershipRequiredToPost = membershipRequired;
        _composerFailureMessage = membershipRequired
            ? (summary.isPublic
                ? l10n.groupFeedJoinToPostLabel
                : l10n.communityCreateGroupPrivateHint)
            : communityComposerFailureMessage(
                l10n,
                e,
                unuploadedMediaCount: _composerMedia.hasFailedUploads
                    ? _composerMedia.unuploadedCount
                    : null,
              );
      });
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
    final joining = !group.isMember;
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
        if (joining) {
          _membershipRequiredToPost = false;
          _composerFailureMessage = null;
        }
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
    final l10n = AppLocalizations.of(context)!;
    final subjectProvider = context.read<CommunitySubjectProvider>();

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
    final resolvedImage = previewValue == null
        ? null
        : MediaUrlResolver.resolveDisplayUrl(previewValue.imageUrl);

    return CommunityComposerSubjectControl(
      linkLabel: l10n.communitySubjectSelectPrompt,
      removeLabel: l10n.commonRemove,
      title: previewValue?.title,
      kind: previewValue == null
          ? null
          : communitySubjectTypeLabel(l10n, previewValue.ref.normalizedType),
      more: draft.subjects.length - 1,
      picture: resolvedImage == null
          ? null
          : Image.network(
              resolvedImage,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => ColoredBox(
                color: KubusFamilyColors.of(context).offset,
                child: const Center(
                  child: KubusIcon(KubusGlyph.nopicture, size: 24),
                ),
              ),
            ),
      showLink: false,
      onLink: () => _selectComposerSubject(draft, hub),
      onRemove: () {
        hub.setDraftSubject();
        hub.setDraftArtwork(null);
      },
    );
  }

  Future<void> _selectComposerSubject(
    CommunityPostDraft draft,
    CommunityHubProvider hub,
  ) async {
    final fence = CommunitySessionFence(hub);
    final selection = await CommunitySubjectPicker.pick(
      context,
      initialType: draft.subjectType,
    );
    if (!mounted || selection == null || !fence.isCurrent) return;
    if (selection.cleared) {
      hub.setDraftSubject();
      hub.setDraftArtwork(null);
      return;
    }
    final selected = selection.preview;
    if (selected == null) return;
    context.read<CommunitySubjectProvider>().upsertPreview(selected);
    hub.setDraftSubject(
      type: selected.ref.normalizedType,
      id: selected.ref.id,
    );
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
  }

  Future<void> _pickComposerLocation(CommunityHubProvider hub) async {
    final fence = CommunitySessionFence(hub);
    final controller = TextEditingController(
      text: hub.draft.locationLabel ?? hub.draft.location?.name ?? '',
    );
    final result = await showKubusDialog<String>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return KubusAlertDialog(
          title: Text(l10n.desktopCommunityTagLocationDialogTitle),
          content: TextField(
            controller: controller,
            decoration: InputDecoration(
              hintText: l10n.desktopCommunityLocationSearchHint,
            ),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: Text(l10n.commonSave),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || !fence.isCurrent || result == null || result.isEmpty) {
      return;
    }
    hub.setDraftLocation(null, label: result);
  }

  Widget _buildComposerMetadata(
    CommunityPostDraft draft,
    CommunityHubProvider hub,
  ) {
    final tokens = <Widget>[
      for (final tag in draft.tags)
        _buildComposerToken('#$tag', () => hub.removeTag(tag)),
      for (final mention in draft.mentions)
        _buildComposerToken('@$mention', () => hub.removeMention(mention)),
    ];
    if (tokens.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: KubusSpace.s13,
      runSpacing: KubusSpace.s8,
      children: tokens,
    );
  }

  Widget _buildComposerToken(String text, VoidCallback onRemove) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: KubusFamilyType.of(context).body),
          IconButton(
            tooltip: AppLocalizations.of(context)!.commonRemove,
            onPressed: _posting ? null : onRemove,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
            icon: const KubusIcon(KubusGlyph.close, size: 18),
          ),
        ],
      );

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
