import 'package:art_kubus/widgets/community/community_post_delete.dart';
import '../../utils/kubus_date_format.dart';
import 'dart:async';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/report_content_dialog.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import '../../utils/design_tokens.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../utils/kubus_color_roles.dart';
import '../../community/community_interactions.dart';
import '../../community/community_reply_draft.dart';
import '../../widgets/common/kubus_inputs_while_busy.dart';
import '../../community/community_post_text_limits.dart';
import '../../community/community_post_media.dart';
import '../../core/public_entry_navigation.dart';
import '../../core/record_page_memory.dart';
import '../../widgets/home/home_parts.dart'
    show HomeLink, HomeMessage, HomeSquare;
import '../../widgets/common/keyboard_inset_padding.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_square_button.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/navigation/kubus_island.dart'
    show KubusIslandAware, KubusIslandMetrics, KubusIslandScope;
import '../../widgets/navigation/kubus_opened_page.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../models/pending_action_intent.dart';
import '../../services/backend_api_service.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/community_post_save_controller.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../providers/community_comments_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../../providers/community_subject_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../services/pending_action_executor.dart';
import '../../widgets/community/community_likes_sheet.dart';
import '../../widgets/community/community_repost_flow.dart';
import '../../widgets/community/post_like_settlement.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/themeprovider.dart';
import '../../providers/profile_provider.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/forms/kubus_form.dart' show KubusFlatFieldNode;
import '../../widgets/community/community_comment_row.dart';
import '../../widgets/community/community_composer_character_counter.dart';
import '../../widgets/community/community_post_card.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/community/community_post_media_carousel.dart';
import '../../widgets/common/artwork_wall.dart';
import '../../widgets/common/programme_place_row.dart' show GapAboveIfAny;
import '../../widgets/detail/close_by_row.dart';
import '../../widgets/detail/record_columns.dart';
import '../../widgets/detail/record_opening.dart';
import '../../widgets/profile/profile_opening_geometry.dart';
import '../../widgets/community/community_post_options_sheet.dart';
import '../../widgets/community/community_subject_picker.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../models/community_subject.dart';
import '../../models/community_group.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/community_subject_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/profile_identity_navigation.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_ground.dart';

enum PostDetailInitialAction {
  edit,
  delete,
  report,
  options,
  like,
  comment,
  repost,
  share,
  bookmark,
}

class PostDetailScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  // The picture runs to the window's left edge, under the rail.
  @override
  KubusPlace get desktopPlace => KubusPlace.community;

  @override
  bool get ownsDesktopBack => true;

  // In a narrow panel the author row has no square Post heading.
  @override
  DesktopHeadOwner desktopHeadOwner(double availableWidth) =>
      availableWidth < KubusIslandMetrics.uprightFrom
          ? DesktopHeadOwner.shell
          : DesktopHeadOwner.page;

  final CommunityPost? post;
  final String? postId;
  final VoidCallback? onClose;
  final VoidCallback? onPostDeleted;
  final bool isPrivateGroupPost;
  final Future<List<CommunityLikeUser>> Function(String postId)?
      postLikesLoader;
  final Future<List<Map<String, dynamic>>> Function(String postId)?
      postRepostsLoader;
  final PostDetailInitialAction? initialAction;
  final int initialMediaIndex;
  final String? initialMediaUrl;
  final ValueChanged<String>? onTagTap;
  final ValueChanged<String>? onMentionTap;
  final ValueChanged<CommunityLocation>? onOpenLocation;
  final ValueChanged<CommunityGroupReference>? onOpenGroup;

  const PostDetailScreen({
    super.key,
    this.post,
    this.postId,
    this.onClose,
    this.onPostDeleted,
    this.isPrivateGroupPost = false,
    this.postLikesLoader,
    this.postRepostsLoader,
    this.initialAction,
    this.initialMediaIndex = 0,
    this.initialMediaUrl,
    this.onTagTap,
    this.onMentionTap,
    this.onOpenLocation,
    this.onOpenGroup,
  }) : assert(post != null || postId != null);

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();

  /// Helper to open a post detail by id (useful for deep links)
  static Future<void> openById(
    BuildContext context,
    String postId, {
    String? routeName,
  }) async {
    final screen = PostDetailScreen(postId: postId);
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(screen);
      return;
    }
    final route = MaterialPageRoute<void>(
      settings: routeName == null ? null : RouteSettings(name: routeName),
      builder: (_) => screen,
    );
    if (routeName != null) {
      PublicEntryNavigation.instance.trackEntryRoute(route);
    }
    await Navigator.of(context).push(route);
  }

  static void open(
    BuildContext context,
    CommunityPost post, {
    PostDetailInitialAction? initialAction,
    int initialMediaIndex = 0,
    String? initialMediaUrl,
    bool isPrivateGroupPost = false,
    ValueChanged<String>? onTagTap,
    ValueChanged<String>? onMentionTap,
    ValueChanged<CommunityLocation>? onOpenLocation,
    ValueChanged<CommunityGroupReference>? onOpenGroup,
    VoidCallback? onClose,
    VoidCallback? onPostDeleted,
  }) {
    final screen = PostDetailScreen(
      post: post,
      initialAction: initialAction,
      initialMediaIndex: initialMediaIndex,
      initialMediaUrl: initialMediaUrl,
      isPrivateGroupPost: isPrivateGroupPost,
      onTagTap: onTagTap,
      onMentionTap: onMentionTap,
      onOpenLocation: onOpenLocation,
      onOpenGroup: onOpenGroup,
      onClose: onClose,
      onPostDeleted: onPostDeleted,
    );
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(screen);
      return;
    }
    unawaited(Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => screen),
    ));
  }

  static void openAction(
    BuildContext context,
    CommunityPost post, {
    required PostDetailInitialAction action,
    ValueChanged<String>? onTagTap,
    ValueChanged<String>? onMentionTap,
    ValueChanged<CommunityLocation>? onOpenLocation,
    ValueChanged<CommunityGroupReference>? onOpenGroup,
  }) =>
      open(
        context,
        post,
        initialAction: action,
        onTagTap: onTagTap,
        onMentionTap: onMentionTap,
        onOpenLocation: onOpenLocation,
        onOpenGroup: onOpenGroup,
      );
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  String? get _requestedPostId => widget.post?.id ?? widget.postId;

  late RecordPageMemory _memory;
  CommunityPost? _post;
  bool _loading = true;
  String? _error;
  // The API answered 404 or 410: the post is gone, which is not a failed load.
  bool _errorNotFound = false;
  bool _privateGroupClosed = false;
  bool _postFlagsReady = false;
  final TextEditingController _commentController = TextEditingController();
  String? _replyToCommentId;
  String? _replyToAuthorName;
  final FocusNode _commentFocusNode = FocusNode();
  bool _didRunInitialAction = false;
  final Set<String> _deleteDialogOpenCommentIds = <String>{};
  final Set<String> _deleteInFlightCommentIds = <String>{};
  PendingActionProvider? _pendingActions;
  VoidCallback? _stopAccountListener;
  ModalRoute<dynamic>? _commentDialog;
  bool _commentsNewestFirst = true;

  @override
  void initState() {
    super.initState();
    final postId = _requestedPostId;
    _memory = RecordPageMemory.of(ShareEntityType.post, postId ?? '');
    _memory.addListener(_syncRecordComment);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takeUnsaidFailure(_memory);
    });
    _stopAccountListener = _readCommunityHub()?.listenForAccountReset(() {
      if (widget.isPrivateGroupPost) _privateGroupClosed = true;
      _postFlagsReady = false;
      _post?.isLiked = false;
      _post?.isBookmarked = false;
      _likeInFlight = false;
      _resetRecordCommentForAccountChange();
      setState(() {});
    });
    if (widget.post != null) {
      _post = widget.post;
      _loading = false;
      _postFlagsReady = true;
      _maybeRunInitialAction();
      _restoreCommentDraft(widget.post!.id);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final post = _post;
        if (!mounted || post == null || _privateGroupClosed) return;
        _onPendingActionsChanged();
        try {
          context.read<CommunitySubjectProvider>().primeFromPosts([post]);
        } catch (_) {}
        try {
          context.read<CommunityInteractionsProvider>().hydratePostsFromServer([
            post,
          ]);
        } catch (_) {}
        context.read<CommunityCommentsProvider>().loadComments(
              post.id,
              force: true,
            );
      });
    } else if (postId != null) {
      _fetchPost(postId);
    }
  }

  void _maybeRunInitialAction() {
    if (!mounted) return;
    if (_didRunInitialAction) return;
    final action = widget.initialAction;
    final post = _post;
    if (action == null || post == null) return;

    _didRunInitialAction = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (action) {
        case PostDetailInitialAction.edit:
          _showEditPostSheet();
          break;
        case PostDetailInitialAction.delete:
          _confirmDeletePost();
          break;
        case PostDetailInitialAction.report:
          _showReportPostDialog();
          break;
        case PostDetailInitialAction.options:
          _showPostOptionsMenu();
          break;
        case PostDetailInitialAction.like:
          unawaited(_toggleLike());
          break;
        case PostDetailInitialAction.comment:
          _commentFocusNode.requestFocus();
          break;
        case PostDetailInitialAction.repost:
          _showRepostModal();
          break;
        case PostDetailInitialAction.share:
          _showShareModal();
          break;
        case PostDetailInitialAction.bookmark:
          unawaited(_toggleBookmark());
          break;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pending = _readPendingActions();
    final pendingChanged = !identical(pending, _pendingActions);
    if (pendingChanged) {
      _pendingActions?.removeListener(_onPendingActionsChanged);
      _pendingActions = pending;
      _pendingActions?.addListener(_onPendingActionsChanged);
    }
    final postId = _requestedPostId;
    if (postId != null) _restoreCommentDraft(postId);
    if (pendingChanged) _onPendingActionsChanged();
  }

  PendingActionProvider? _readPendingActions() {
    try {
      return Provider.of<PendingActionProvider>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  int _selectedMediaIndex(List<String> mediaUrls) {
    if (mediaUrls.isEmpty) return 0;
    final selectedUrl = widget.initialMediaUrl?.trim();
    if (selectedUrl != null && selectedUrl.isNotEmpty) {
      final selected = mediaUrls.indexOf(selectedUrl);
      if (selected >= 0) return selected;
    }
    return widget.initialMediaIndex.clamp(0, mediaUrls.length - 1).toInt();
  }

  /// True while a like confirmed on this post is in flight. The heart shows the
  /// like from the moment of confirmation, and taps on it wait for the answer.
  bool _likeInFlight = false;

  /// The visitor came back from sign-in and confirmed a continuation that was
  /// captured on this post. A like is re-read from the server so the heart
  /// shows what was actually recorded; a comment puts the cursor back into the
  /// composer the visitor was writing in.
  ///
  /// While the like is in flight the heart already shows it. The server records
  /// a like well before it answers (20 to 40 s on the rig), so a heart that
  /// stays empty until the answer reads as a failed tap.
  void _onPendingActionsChanged() {
    if (_privateGroupClosed) return;
    // Nothing to attach a follow-up to until the post is on screen. Leaving the
    // settled intent in place keeps it for the load that completes later.
    final post = _post;
    if (post == null) return;
    final pending = _pendingActions;
    if (pending != null && pending.isExecuting) {
      _beginLikeInFlight(post, pending.pending);
    }
    final settled = pending?.takeSettled();
    if (settled == null) {
      // An attempt that ended without a confirmed like failed: show what the
      // server holds, not the optimistic heart.
      if (_likeInFlight && pending != null && !pending.isExecuting) {
        _likeInFlight = false;
        unawaited(_refreshPostStateFromServer(post));
      }
      return;
    }
    if (settled.targetType != PendingActionTargetType.post ||
        settled.targetId != post.id) {
      return;
    }
    // Compared one by one rather than switched on: other continuations add
    // action types, and an exhaustive switch here would stop compiling.
    if (settled.actionType == PendingActionType.like) {
      _likeInFlight = false;
      final confirmed = _pendingActions?.lastSettledResult?.postLike;
      if (confirmed != null) {
        _applySettledLike(post, confirmed);
      } else {
        unawaited(_refreshPostStateFromServer(post));
      }
    } else if (settled.actionType == PendingActionType.comment) {
      if (_memory.draft != null) {
        final kept = _pendingActions?.takeRestoredCommentDraft(
              targetType: PendingActionTargetType.post,
              targetId: post.id,
            ) ??
            settled;
        _memory.keep(kept);
      } else {
        _restoreCommentDraft(post.id);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _commentFocusNode.requestFocus();
      });
    }
  }

  int _revision = -1;
  int _readSession = -1;

  /// Shows a confirmed like at once, before the server answers. The count is
  /// corrected by the answer (or the server's state on failure).
  void _beginLikeInFlight(CommunityPost post, PendingActionIntent? intent) {
    if (_likeInFlight || post.isLiked || intent == null) return;
    final isThisLike = intent.actionType == PendingActionType.like &&
        intent.targetType == PendingActionTargetType.post &&
        intent.targetId == post.id;
    if (!isThisLike) return;
    _likeInFlight = true;
    applyOptimisticPostLike(post);
    context.read<CommunityInteractionsProvider>().applyServerPostState(post);
    setState(() {});
  }

  /// Shows the like the backend confirmed, without a second read.
  void _applySettledLike(CommunityPost post, PostLikeSnapshot snapshot) {
    applyConfirmedPostLike(post, snapshot);
    context.read<CommunityInteractionsProvider>().applyServerPostState(post);
    setState(() {});
  }

  Future<void> _refreshPostStateFromServer(CommunityPost post) async {
    if (_privateGroupClosed) return;
    final interactions = context.read<CommunityInteractionsProvider>();
    try {
      await interactions.refreshPostStates([post], force: true);
    } catch (_) {
      // The heart keeps the last known state; the next open re-reads it.
    }
    if (!mounted) return;
    setState(() {});
  }

  /// Puts back a comment the guest typed before sign-in, once, for this post.
  void _restoreCommentDraft(String postId) {
    final current = _memory.draft;
    final kept = current?.keptAction is PendingActionIntent
        ? current!.keptAction as PendingActionIntent
        : _pendingActions?.takeRestoredCommentDraft(
            targetType: PendingActionTargetType.post,
            targetId: postId,
          );
    final hubDraft =
        _readCommunityHub()?.takeCommentDraftContextForAuth(postId);
    if (current?.text.isNotEmpty == true) {
      if (kept != null && current?.keptAction == null) _memory.keep(kept);
      _syncRecordComment();
      return;
    }
    if (hubDraft != null) {
      _memory.write(
        text: hubDraft.text,
        replyToCommentId: hubDraft.replyToCommentId,
        replyToAuthorName: hubDraft.replyToAuthorName,
        keptAction: kept,
      );
      return;
    }
    if (kept == null) return;
    _memory.write(
      text: kept.draftText ?? '',
      replyToCommentId: kept.replyToCommentId,
      replyToAuthorName: kept.replyToAuthorName,
      keptAction: kept,
    );
  }

  void _rememberRecordCommentDraft() {
    if (_commentController.text.isEmpty) {
      _completeKeptCommentAction(_memory.erase());
      return;
    }
    _memory.write(
      text: _commentController.text,
      replyToCommentId: _replyToCommentId,
      replyToAuthorName: _replyToAuthorName,
    );
  }

  void _syncRecordComment() {
    final draft = _memory.draft;
    final text = draft?.text ?? '';
    if (_commentController.text != text) {
      _commentController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    _replyToCommentId = draft?.replyToCommentId;
    _replyToAuthorName = draft?.replyToAuthorName;
    _takeUnsaidFailure(_memory);
    if (mounted) setState(() {});
  }

  void _takeUnsaidFailure(RecordPageMemory memory) {
    if (!identical(memory, _memory)) return;
    final failure = memory.takeUnsaidFailure();
    if (failure == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(memory, _memory)) return;
      final l10n = AppLocalizations.of(context);
      if (l10n == null) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            failure == RecordPageUnsaidFailure.unconfirmed
                ? l10n.postDetailCommentSendUnconfirmed
                : l10n.postDetailAddCommentFailedToast,
          ),
        ),
      );
    });
  }

  void _completeKeptCommentAction(Object? keptAction) {
    if (keptAction is PendingActionIntent) {
      unawaited(_pendingActions?.completeRestoredCommentDraft(keptAction));
    }
  }

  void _cancelRecordComment() {
    final draft = _memory.draft;
    _completeKeptCommentAction(draft?.keptAction);
    _memory.clear();
  }

  void _replaceMemory(String? postId) {
    _memory.removeListener(_syncRecordComment);
    _memory = RecordPageMemory.of(ShareEntityType.post, postId ?? '');
    _memory.addListener(_syncRecordComment);
    _syncRecordComment();
  }

  void _resetRecordCommentForAccountChange() {
    _replaceMemory(_post?.id ?? _requestedPostId);
    final dialog = _commentDialog;
    if (dialog != null) dialog.navigator?.removeRoute(dialog);
    _commentDialog = null;
  }

  void _handleAccountChange(bool hadAccount) {
    _resetRecordCommentForAccountChange();
    if (!hadAccount || _post == null) return;
    setState(() {
      _post = null;
      _readSession = -1;
      _postFlagsReady = false;
      _error = null;
      _errorNotFound = false;
      _loading = false;
    });
  }

  CommunityHubProvider? _readCommunityHub() {
    try {
      return Provider.of<CommunityHubProvider>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _stopAccountListener?.call();
    _pendingActions?.removeListener(_onPendingActionsChanged);
    final draft = _memory.draft;
    final restored = draft?.keptAction;
    if (restored is PendingActionIntent && draft != null) {
      unawaited(_pendingActions?.leaveRestoredCommentDraft(
        restored,
        draft.text,
        replyToCommentId: draft.replyToCommentId,
        replyToAuthorName: draft.replyToAuthorName,
      ));
    }
    _memory.removeListener(_syncRecordComment);
    _commentController.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  Future<void> _fetchPost(String id) async {
    final owner = context.read<CommunityInteractionsProvider>();
    final person = _readSession = owner.session;
    setState(() {
      _loading = true;
      _error = null;
      _errorNotFound = false;
    });
    try {
      final savedItemsProvider = context.read<SavedItemsProvider>();
      final post = await BackendApiService().getCommunityPostById(id);
      if (!mounted || person != owner.session) return;
      try {
        await CommunityService.loadSavedInteractions([
          post,
        ], savedItemsProvider: savedItemsProvider);
      } catch (_) {}
      if (!mounted || person != owner.session) return;
      if (mounted) {
        try {
          context.read<CommunitySubjectProvider>().primeFromPosts([post]);
        } catch (_) {}
        try {
          context.read<CommunityInteractionsProvider>().hydratePostsFromServer([
            post,
          ]);
          _revision = -1;
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _post = post;
        _loading = false;
      });
      _restoreCommentDraft(post.id);
      _onPendingActionsChanged();
      if (mounted) {
        // Load comments via provider so edited/original fields and nesting are
        // consistent and mutations can update UI without manual refresh.
        unawaited(
          context.read<CommunityCommentsProvider>().loadComments(
                post.id,
                force: true,
              ),
        );
      }
      _maybeRunInitialAction();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PostDetailScreen: error fetching post: $e');
      }
      if (!mounted || person != owner.session) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _errorNotFound = isEntityNotFoundError(e);
        _error = l10n.commonDidNotLoad;
        _loading = false;
      });
    }
  }

  String _timeAgo(DateTime timestamp) =>
      KubusDateFormat.relative(AppLocalizations.of(context)!, timestamp);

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

  Future<void> _toggleLike() async {
    if (_post == null || _likeInFlight) return;
    final l10n = AppLocalizations.of(context)!;
    final pending = readPendingActionsOrNull(context);
    final likeKey = 'like:${_post!.id}';
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonLikes.toLowerCase(),
      returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
        context,
        ShareEntityType.post,
        _post!.id,
        '/p/${Uri.encodeComponent(_post!.id)}',
      ),
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: _post!.id,
      sourceScreen: 'post_detail',
      onAuthJourneyStarted: () => pending?.rememberFocusReturn(likeKey),
    );
    if (!authenticated || !mounted) return;
    try {
      final wasLiked = _post!.isLiked;
      final interactions = context.read<CommunityInteractionsProvider>();
      final requestSession = interactions.session;
      final confirmedLike = await interactions.togglePostLike(_post!);
      if (!mounted ||
          interactions.session != requestSession ||
          (!wasLiked && !confirmedLike)) {
        return;
      }
      setState(() {});

      // Show undo option
      if (!mounted) return;
      _maybeRunInitialAction();
      final roles = KubusColorRoles.of(context);
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            _post!.isLiked
                ? l10n.postDetailPostLikedToast
                : l10n.postDetailLikeRemovedToast,
          ),
          action: SnackBarAction(
            label: l10n.commonUndo,
            textColor: roles.likeAction,
            onPressed: () async {
              try {
                await context
                    .read<CommunityInteractionsProvider>()
                    .togglePostLike(_post!);
                if (!mounted) return;
                setState(() {});
              } catch (e) {
                if (kDebugMode) {
                  debugPrint('PostDetailScreen: undo like failed: $e');
                }
                if (!mounted) return;
                ScaffoldMessenger.of(context).showKubusSnackBar(
                  SnackBar(content: Text(l10n.postDetailUndoLikeFailedToast)),
                );
              }
            },
          ),
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PostDetailScreen: toggle like failed: $e');
      }
      // On failure ensure rollback and show retry option
      try {
        if (mounted) setState(() {});
      } catch (_) {}
      if (!mounted) return;
      final retryRoles = KubusColorRoles.of(context);
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.postDetailUpdateLikeFailedToast),
          action: SnackBarAction(
            label: l10n.commonRetry,
            textColor: retryRoles.likeAction,
            onPressed: () async {
              try {
                await context
                    .read<CommunityInteractionsProvider>()
                    .togglePostLike(_post!);
                if (!mounted) return;
                setState(() {});
              } catch (e) {
                if (kDebugMode) {
                  debugPrint('PostDetailScreen: retry like failed: $e');
                }
                if (!mounted) return;
                ScaffoldMessenger.of(context).showKubusSnackBar(
                  SnackBar(content: Text(l10n.postDetailRetryLikeFailedToast)),
                );
              }
            },
          ),
        ),
      );
    }
  }

  Future<void> _submitComment() async {
    if (_post == null) return;
    final comments = context.read<CommunityCommentsProvider>();
    final session = comments.session;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    final hub = context.read<CommunityHubProvider>();
    final postId = _post!.id;
    final memory = _memory;
    final parentId = _replyToCommentId;
    final parent =
        parentId == null ? null : comments.commentById(postId, parentId);
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonComments.toLowerCase(),
      returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
        context,
        ShareEntityType.post,
        postId,
        '/p/${Uri.encodeComponent(postId)}',
      ),
      actionType: PendingActionType.comment,
      targetType: PendingActionTargetType.post,
      targetId: postId,
      draftText: text,
      replyToCommentId: parentId,
      replyToAuthorName: _replyToAuthorName ?? parent?.authorName,
      sourceScreen: 'post_detail',
      onAuthJourneyStarted: () => hub.rememberCommentDraftForAuth(
        postId,
        _commentController.text,
        replyToCommentId: parentId,
        replyToAuthorName: _replyToAuthorName ?? parent?.authorName,
      ),
    );
    if (!authenticated ||
        !mounted ||
        comments.session != session ||
        !identical(memory, _memory)) {
      return;
    }
    if (_commentFocusNode.hasFocus) _commentFocusNode.unfocus();

    final revision = memory.beginSend();
    if (revision == null) return;
    var confirmed = false;
    var ended = false;
    try {
      await comments.addComment(
        postId: _post!.id,
        content: text,
        parentCommentId: parentId,
      );
      confirmed = true;
      final current = memory.draft;
      // Read now: Continue may have tied the words to their action meanwhile.
      final keptAction =
          current?.revision == revision ? current?.keptAction : null;
      memory.endSend(revision, confirmed: true, unsaid: null);
      ended = true;
      _completeKeptCommentAction(keptAction);
      hub.takeCommentDraftForAuth(postId);
      // Sent: a draft kept for sign-in must not come back on a later visit.
      if (!mounted || comments.session != session || _post?.id != postId) {
        return;
      }
      ProfilePackageMutationTracker.postUpdated(post: _post!);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailCommentAddedToast)),
      );
      setState(() {});
    } on CommentWriteCancelled {
      memory.endSend(revision, confirmed: false, unsaid: null);
      ended = true;
      return;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PostDetailScreen: add comment failed: $e');
      }
      final canSay =
          mounted && comments.session == session && identical(memory, _memory);
      if (canSay) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              e is CommentSendUnconfirmed
                  ? l10n.postDetailCommentSendUnconfirmed
                  : l10n.postDetailAddCommentFailedToast,
            ),
          ),
        );
      }
      memory.endSend(
        revision,
        confirmed: false,
        unsaid: canSay
            ? null
            : e is CommentSendUnconfirmed
                ? RecordPageUnsaidFailure.unconfirmed
                : RecordPageUnsaidFailure.failed,
      );
      ended = true;
    } finally {
      if (!ended) memory.endSend(revision, confirmed: confirmed, unsaid: null);
    }
  }

  void _showCommentLikes(String commentId) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final interactions = context.read<CommunityInteractionsProvider>();
    unawaited(
      showCommunityLikesSheet(
        context: context,
        title: l10n.commonLikes,
        loader: () => interactions.loadCommentLikes(commentId),
        formatTimeAgo: _timeAgo,
        unnamedUserLabel: l10n.commonUnnamed,
      ),
    );
  }

  void _showPostLikes() {
    final post = _post;
    if (!mounted || post == null) return;
    final l10n = AppLocalizations.of(context)!;
    final loader = widget.postLikesLoader;
    final interactions = context.read<CommunityInteractionsProvider>();
    unawaited(
      showCommunityLikesSheet(
        context: context,
        title: l10n.communityPostLikesTitle,
        loader: () => loader != null
            ? loader(post.id)
            : interactions.loadPostLikes(post.id),
        formatTimeAgo: _timeAgo,
        unnamedUserLabel: l10n.commonUnnamed,
      ),
    );
  }

  void _showPostReposts() {
    final post = _post;
    if (!mounted || post == null) return;
    final loader = widget.postRepostsLoader;
    unawaited(
      showCommunityRepostsSheet(
        context: context,
        loader: () => loader != null
            ? loader(post.id)
            : BackendApiService().getPostReposts(postId: post.id),
        formatTimeAgo: _timeAgo,
      ),
    );
  }

  bool _isCurrentUserPost(CommunityPost post) {
    // The account id decides; the wallet is the legacy fallback only.
    return Provider.of<ProfileProvider>(
      context,
      listen: false,
    ).isCurrentAccountActor(
      accountId: post.authorUserId,
      wallet: post.authorWallet,
    );
  }

  Future<void> _showPostOptionsMenu() async {
    final post = _post;
    if (!mounted || post == null) return;
    final isOwner = _isCurrentUserPost(post);

    final action = await showCommunityPostOptionsSheet(
      context: context,
      post: post,
      isOwner: isOwner,
    );
    if (!mounted || action == null) return;

    switch (action) {
      case CommunityPostOptionsAction.block:
        context.read<AppRefreshProvider?>()?.triggerCommunity();
        (widget.onClose ?? () => Navigator.of(context).maybePop())();
        break;
      case CommunityPostOptionsAction.report:
        _showReportPostDialog();
        break;
      case CommunityPostOptionsAction.edit:
        _showEditPostSheet();
        break;
      case CommunityPostOptionsAction.delete:
        await _confirmDeletePost();
        break;
    }
  }

  Future<void> _showReportPostDialog() async {
    final post = _post;
    if (!mounted || post == null) return;

    final submitted = await showReportContentDialog(
      context,
      targetType: 'post',
      targetId: post.id,
      detailsFallback: post.content,
      returnRoute: '/p/${Uri.encodeComponent(post.id)}',
    );
    if (submitted != true || !mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(l10n.userProfileReportSubmittedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showEditPostSheet() {
    final post = _post;
    if (!mounted || post == null) return;
    final l10n = AppLocalizations.of(context)!;

    final controller = TextEditingController(text: post.content);
    bool saving = false;
    var saveGeneration = 0;
    String? editError;
    final subjectProvider = context.read<CommunitySubjectProvider>();
    CommunitySubjectPreview? selectedPreview;
    String? selectedSubjectType = post.subjectType;
    String? selectedSubjectId = post.subjectId;

    if ((selectedSubjectType ?? '').trim().isEmpty && post.artwork != null) {
      selectedSubjectType = 'artwork';
      selectedSubjectId = post.artwork!.id;
    }

    CommunitySubjectPreview? resolvePreview() {
      if (selectedPreview != null) return selectedPreview;
      final type = (selectedSubjectType ?? '').trim();
      final id = (selectedSubjectId ?? '').trim();
      if (type.isNotEmpty && id.isNotEmpty) {
        return subjectProvider.previewFor(
          CommunitySubjectRef(type: type, id: id),
        );
      }
      if (post.artwork != null) {
        return CommunitySubjectPreview(
          ref: CommunitySubjectRef(type: 'artwork', id: post.artwork!.id),
          title: post.artwork!.title,
          imageUrl: MediaUrlResolver.resolveDisplayUrl(post.artwork!.imageUrl),
        );
      }
      return null;
    }

    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      // Its Close and Back leave; a stray tap or pull must not lose the words.
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) => KubusDisposedWithSheet(
        onDispose: controller.dispose,
        child: StatefulBuilder(
          builder: (context, setModalState) {
            final preview = resolvePreview();
            final subjectSet = (selectedSubjectType ?? '').trim().isNotEmpty &&
                (selectedSubjectId ?? '').trim().isNotEmpty;
            final resolvedType = subjectSet
                ? (selectedSubjectType ?? '').trim()
                : (preview?.ref.normalizedType ?? '');
            final hasSubject = preview != null || subjectSet;
            final label = hasSubject
                ? l10n.communitySubjectLinkedLabel(
                    _subjectTypeLabel(l10n, resolvedType),
                  )
                : l10n.communitySubjectSelectPrompt;
            final title = preview?.title ??
                (hasSubject
                    ? _subjectTypeLabel(l10n, resolvedType)
                    : l10n.communitySubjectSelectTitle);
            return KeyboardInsetPadding(
              child: Container(
                height: (MediaQuery.of(context).size.height -
                        MediaQuery.of(context).viewInsets.bottom) *
                    0.82,
                decoration: BoxDecoration(
                  color: KubusFamilyColors.of(context).ground,
                  border: Border(
                    top: BorderSide(
                      color: KubusFamilyColors.of(context).ink,
                      width: 2,
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KubusSpacing.lg,
                        vertical: KubusSpacing.md,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            l10n.postDetailEditPostTitle,
                            style: KubusFamilyType.of(context).subheading,
                          ),
                          KubusPressable(
                            label: l10n.commonClose,
                            onPressed: saving
                                ? null
                                : () => Navigator.pop(sheetContext),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Center(
                                child: KubusIcon(
                                  KubusGlyph.close,
                                  color: KubusFamilyColors.of(context).ink,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            KubusInputsWhileBusy(
                              busy: saving,
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      KubusSpacing.lg,
                                      KubusSpacing.sm,
                                      KubusSpacing.lg,
                                      0,
                                    ),
                                    child: Column(
                                      children: [
                                        TextField(
                                          controller: controller,
                                          minLines: 3,
                                          maxLines: 8,
                                          style:
                                              KubusFamilyType.of(context).body,
                                          decoration: InputDecoration(
                                            hintText:
                                                l10n.communityComposerTextHint,
                                            hintStyle: KubusFamilyType.of(
                                              context,
                                            ).small,
                                            border: OutlineInputBorder(
                                              borderRadius: BorderRadius.zero,
                                              borderSide: BorderSide(
                                                color: KubusFamilyColors.of(
                                                  context,
                                                ).ink,
                                                width: 2,
                                              ),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.zero,
                                              borderSide: BorderSide(
                                                color: KubusFamilyColors.of(
                                                  context,
                                                ).ink,
                                                width: 2,
                                              ),
                                            ),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.zero,
                                              borderSide: BorderSide(
                                                color: KubusFamilyColors.of(
                                                  context,
                                                ).active,
                                                width: 2,
                                              ),
                                            ),
                                          ),
                                        ),
                                        CommunityComposerCharacterCounter(
                                          controller: controller,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      KubusSpacing.lg,
                                      KubusSpace.s13,
                                      KubusSpacing.lg,
                                      KubusSpacing.sm,
                                    ),
                                    child: Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: () async {
                                          final pickerGeneration =
                                              saveGeneration;
                                          final selection =
                                              await CommunitySubjectPicker.pick(
                                            sheetContext,
                                            initialType: selectedSubjectType,
                                            current:
                                                hasSubject ? preview : null,
                                          );
                                          if (!mounted ||
                                              pickerGeneration !=
                                                  saveGeneration ||
                                              !sheetContext.mounted ||
                                              !kubusRouteIsOpen(sheetContext)) {
                                            return;
                                          }
                                          if (selection == null) return;
                                          if (selection.cleared) {
                                            setModalState(() {
                                              selectedSubjectType = null;
                                              selectedSubjectId = null;
                                              selectedPreview = null;
                                            });
                                            return;
                                          }
                                          final selected = selection.preview;
                                          if (selected == null) return;
                                          subjectProvider
                                              .upsertPreview(selected);
                                          setModalState(() {
                                            selectedSubjectType =
                                                selected.ref.normalizedType;
                                            selectedSubjectId = selected.ref.id;
                                            selectedPreview = selected;
                                          });
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: KubusSpacing.sm,
                                          ),
                                          child: Row(
                                            children: [
                                              if (MediaUrlResolver
                                                      .resolveDisplayUrl(
                                                    preview?.imageUrl,
                                                  ) !=
                                                  null)
                                                Image.network(
                                                  MediaUrlResolver
                                                      .resolveDisplayUrl(
                                                    preview?.imageUrl,
                                                  )!,
                                                  width: 44,
                                                  height: 44,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      KubusIcon(
                                                    KubusGlyph.link,
                                                    color: KubusFamilyColors.of(
                                                      context,
                                                    ).ink,
                                                  ),
                                                )
                                              else
                                                KubusIcon(
                                                  KubusGlyph.link,
                                                  color: KubusFamilyColors.of(
                                                    context,
                                                  ).ink,
                                                ),
                                              const SizedBox(
                                                  width: KubusSpacing.sm),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      title,
                                                      style: KubusFamilyType.of(
                                                        context,
                                                      ).rowTitle,
                                                    ),
                                                    const SizedBox(
                                                      height: KubusSpacing.xs,
                                                    ),
                                                    Text(
                                                      label,
                                                      style: KubusFamilyType.of(
                                                        context,
                                                      ).small,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (hasSubject)
                                                KubusPressable(
                                                  label: l10n
                                                      .communitySubjectRemoveTooltip,
                                                  onPressed: () {
                                                    setModalState(() {
                                                      selectedSubjectType =
                                                          null;
                                                      selectedSubjectId = null;
                                                      selectedPreview = null;
                                                    });
                                                  },
                                                  child: SizedBox(
                                                    width: 48,
                                                    height: 48,
                                                    child: Center(
                                                      child: KubusIcon(
                                                        KubusGlyph.close,
                                                        color: KubusFamilyColors
                                                            .of(
                                                          context,
                                                        ).ink,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                KubusSpacing.lg,
                                0,
                                KubusSpacing.lg,
                                KubusSpacing.md,
                              ),
                              child: Container(
                                key: const ValueKey<String>('post-danger-zone'),
                                padding: const EdgeInsets.all(KubusSpacing.sm),
                                decoration: BoxDecoration(
                                  color: KubusFamilyColors.of(context).ground,
                                  border: Border.all(
                                    color: KubusColorRoles.of(
                                      context,
                                    ).destructive,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.zero,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      l10n.settingsDangerZoneSectionTitle,
                                      style: KubusFamilyType.of(context)
                                          .rowTitle
                                          .copyWith(
                                            color: KubusColorRoles.of(
                                              context,
                                            ).destructive,
                                          ),
                                    ),
                                    const SizedBox(height: KubusSpacing.sm),
                                    KubusPressable(
                                      label: l10n.postDetailDeletePostTitle,
                                      onPressed: saving
                                          ? null
                                          : () {
                                              Navigator.pop(sheetContext);
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback((_) {
                                                if (mounted) {
                                                  unawaited(
                                                    _confirmDeletePost(),
                                                  );
                                                }
                                              });
                                            },
                                      child: Container(
                                        height: 48,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: KubusSpacing.sm,
                                        ),
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: KubusColorRoles.of(
                                              context,
                                            ).destructive,
                                            width: 2,
                                          ),
                                          borderRadius: BorderRadius.zero,
                                        ),
                                        child: Row(
                                          children: [
                                            KubusIcon(
                                              KubusGlyph.trash,
                                              color: KubusColorRoles.of(
                                                context,
                                              ).destructive,
                                            ),
                                            const SizedBox(
                                              width: KubusSpacing.sm,
                                            ),
                                            Text(
                                              l10n.postDetailDeletePostTitle,
                                              style: KubusFamilyType.of(context)
                                                  .body
                                                  .copyWith(
                                                    color: KubusColorRoles.of(
                                                      context,
                                                    ).destructive,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (editError != null)
                              Padding(
                                key: const ValueKey('post-edit-error'),
                                padding: const EdgeInsets.fromLTRB(
                                  KubusSpacing.lg,
                                  0,
                                  KubusSpacing.lg,
                                  KubusSpacing.sm,
                                ),
                                child: CreatorProblem(editError!),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        KubusSpacing.lg,
                        0,
                        KubusSpacing.lg,
                        KubusSpacing.md,
                      ),
                      child: Row(
                        children: [
                          KubusPressable(
                            label: l10n.commonCancel,
                            onPressed: saving
                                ? null
                                : () => Navigator.pop(sheetContext),
                            child: SizedBox(
                              height: 48,
                              child: Center(
                                child: Text(
                                  l10n.commonCancel,
                                  style: KubusFamilyType.of(context)
                                      .body
                                      .copyWith(
                                        color: saving
                                            ? KubusFamilyColors.of(context)
                                                .secondary
                                            : KubusFamilyColors.of(context).ink,
                                        fontWeight: FontWeight.w800,
                                        decoration: saving
                                            ? TextDecoration.none
                                            : TextDecoration.underline,
                                      ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: KubusSpacing.sm),
                          Expanded(
                            child: KubusSquareButton(
                              label: l10n.commonSave,
                              isLoading: saving,
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final stillSame = kubusSameAccount(context);
                                AppRefreshProvider? appRefresh;
                                try {
                                  appRefresh = Provider.of<AppRefreshProvider>(
                                    context,
                                    listen: false,
                                  );
                                } catch (_) {}

                                final content = controller.text.trim();
                                final existingMediaUrls = post
                                        .mediaUrls.isNotEmpty
                                    ? post.mediaUrls
                                    : (post.imageUrl != null &&
                                            post.imageUrl!.trim().isNotEmpty)
                                        ? [post.imageUrl!.trim()]
                                        : <String>[];
                                final normalizedSubjectType =
                                    (selectedSubjectType ?? '').trim();
                                final normalizedSubjectId =
                                    (selectedSubjectId ?? '').trim();
                                final subjectTypePayload =
                                    normalizedSubjectType.isNotEmpty
                                        ? normalizedSubjectType
                                        : null;
                                final subjectIdPayload =
                                    normalizedSubjectId.isNotEmpty
                                        ? normalizedSubjectId
                                        : null;
                                final artworkIdPayload =
                                    subjectTypePayload == 'artwork'
                                        ? subjectIdPayload
                                        : null;
                                if (communityPostExceedsLimit(content)) {
                                  setModalState(
                                    () => editError = l10n
                                        .communityComposerCharacterLimitExceeded(
                                      kCommunityPostMaxCharacters,
                                    ),
                                  );
                                  return;
                                }
                                if (content.isEmpty &&
                                    existingMediaUrls.isEmpty) {
                                  setModalState(
                                    () => editError =
                                        l10n.communityComposerAddContentToast,
                                  );
                                  return;
                                }

                                saveGeneration++;
                                setModalState(() {
                                  saving = true;
                                  editError = null;
                                });
                                try {
                                  await BackendApiService().updateCommunityPost(
                                    postId: post.id,
                                    content: content,
                                    mediaUrls: existingMediaUrls,
                                    subjectType: subjectTypePayload,
                                    subjectId: subjectIdPayload,
                                    artworkId: artworkIdPayload,
                                    includeSubject: true,
                                  );
                                  ProfilePackageMutationTracker.postUpdated(
                                    post: post,
                                  );
                                  if (!mounted || !stillSame()) return;
                                  CommunityArtworkReference? updatedArtwork;
                                  if (subjectTypePayload == 'artwork' &&
                                      subjectIdPayload != null &&
                                      subjectIdPayload.isNotEmpty) {
                                    if (selectedPreview != null) {
                                      updatedArtwork =
                                          CommunityArtworkReference(
                                        id: subjectIdPayload,
                                        title: selectedPreview!.title,
                                        imageUrl: selectedPreview!.imageUrl,
                                      );
                                    } else if (post.artwork?.id ==
                                        subjectIdPayload) {
                                      updatedArtwork = post.artwork;
                                    }
                                  }
                                  setState(() {
                                    _post = post.copyWith(
                                      content: content,
                                      subjectType: subjectTypePayload,
                                      subjectId: subjectIdPayload,
                                      artwork: updatedArtwork,
                                    );
                                  });
                                  appRefresh?.triggerCommunity();
                                  if (sheetContext.mounted) {
                                    closeKubusRoute(sheetContext);
                                  }
                                  messenger.showKubusSnackBar(
                                    SnackBar(
                                      content: Text(
                                        l10n.postDetailPostUpdatedToast,
                                      ),
                                    ),
                                  );
                                } catch (e) {
                                  if (kDebugMode) {
                                    debugPrint(
                                      'PostDetailScreen: update post failed: $e',
                                    );
                                  }
                                  if (!mounted || !stillSame()) return;
                                  if (sheetContext.mounted &&
                                      kubusRouteIsOpen(sheetContext)) {
                                    setModalState(() {
                                      saving = false;
                                      editError =
                                          l10n.postDetailUpdatePostFailedToast;
                                    });
                                    return;
                                  }
                                  messenger.showKubusSnackBar(
                                    SnackBar(
                                      content: Text(
                                        l10n.postDetailUpdatePostFailedToast,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmDeletePost() async {
    final post = _post;
    if (!mounted || post == null) return;
    final navigator = Navigator.of(context);
    final onPostDeleted = widget.onPostDeleted;
    AppRefreshProvider? appRefresh;
    try {
      appRefresh = Provider.of<AppRefreshProvider>(context, listen: false);
    } catch (_) {}

    await confirmAndDeleteCommunityPost(
      context: context,
      post: post,
      onDeleted: () {
        appRefresh?.triggerCommunity();
        onPostDeleted?.call();
        navigator.maybePop();
      },
    );
  }

  void _showShareModal() {
    if (_post == null || !mounted) return;
    ShareService().showShareSheet(
      context,
      target: ShareTarget.post(postId: _post!.id, title: _post!.content),
      sourceScreen: 'post_detail',
      onCreatePostRequested: () async {
        if (!mounted) return;
        _showRepostModal();
      },
    );
  }

  Future<void> _showRepostModal() async {
    final post = _post;
    if (post == null || !mounted) return;
    await showCommunityRepostFlow(
      context,
      post: post,
      onQuickRepost: () => _quickRepost(post),
      onWriteRepost: () => _writeRepost(post),
    );
  }

  Future<void> _quickRepost(CommunityPost post) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final fence =
        CommunitySessionFence(context.read<CommunityInteractionsProvider>());
    try {
      await BackendApiService().createRepost(
        originalPostId: post.id,
        content: null,
      );
      if (!mounted || !fence.isCurrent) return;
      final requestedPostId = _requestedPostId;
      if (requestedPostId != null) {
        await _fetchPost(requestedPostId);
        if (!mounted || !fence.isCurrent) return;
      }
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailRepostSuccessToast)),
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('PostDetailScreen: quick repost failed: $error');
      }
      if (!mounted || !fence.isCurrent) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailRepostFailedToast)),
      );
    }
  }

  Future<void> _writeRepost(CommunityPost post) async {
    if (!mounted) return;
    final fence =
        CommunitySessionFence(context.read<CommunityInteractionsProvider>());
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    await showCommunityWriteRepost(
      context,
      post: post,
      onSent: (_, content) async {
        if (!mounted || !fence.isCurrent) return;
        final requestedPostId = _requestedPostId;
        if (requestedPostId != null) {
          await _fetchPost(requestedPostId);
          if (!mounted || !fence.isCurrent) return;
        }
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(content == null
                ? l10n.postDetailRepostSuccessToast
                : l10n.postDetailRepostWithCommentSuccessToast),
          ),
        );
      },
    );
  }

  Future<void> _toggleBookmark() async {
    final post = _post;
    if (!mounted || post == null) return;
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
        context,
        ShareEntityType.post,
        post.id,
        '/p/${Uri.encodeComponent(post.id)}',
      ),
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: 'post_detail',
    );
    if (!authenticated || !mounted) return;
    try {
      await CommunityPostSaveController.toggle(context, post);
      if (!mounted) return;
      setState(() {});
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.communityBookmarkUpdateFailedToast,
          ),
        ),
      );
    }
  }

  /// Pinned discussion composer: it stays above the keyboard and safe area.
  /// The field grows with a reply while keeping Send inside it.
  /// [flush] drops the room around the bar where the field itself ends a column.
  Widget _buildCommentComposer(AppLocalizations l10n, {bool flush = false}) {
    final roles = KubusColorRoles.of(context);
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: roles.foreground, width: 2),
    );
    final focusedEdge = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: roles.focus, width: 2),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: flush ? 0 : KubusSpace.s8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_replyToAuthorName != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.postDetailReplyingToLabel(_replyToAuthorName!),
                      style: KubusFamilyType.of(context).small,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.commonCancel,
                    icon: KubusIcon(
                      KubusGlyph.close,
                      size: 18,
                      color: roles.foreground,
                    ),
                    onPressed: () {
                      _cancelRecordComment();
                    },
                  ),
                ],
              ),
            KubusFlatFieldNode(
              controller: _commentController,
              name: l10n.postDetailWriteCommentHint,
              child: TextField(
                key: const ValueKey<String>('post-comment-composer-field'),
                controller: _commentController,
                enabled: !(_memory.draft?.sending ?? false),
                focusNode: _commentFocusNode,
                onChanged: (_) => _rememberRecordCommentDraft(),
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  // A hint, not a label: a label would float over the edge in
                  // letters too small to read.
                  hintText: l10n.postDetailWriteCommentHint,
                  hintStyle: KubusFamilyType.of(context).small,
                  isDense: false,
                  filled: false,
                  border: edge,
                  enabledBorder: edge,
                  focusedBorder: focusedEdge,
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  suffixIcon: KubusPressable(
                    label: l10n.commonSend,
                    tooltip: l10n.commonSend,
                    onPressed:
                        _memory.draft?.sending == true ? null : _submitComment,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: KubusIcon(
                          KubusGlyph.send,
                          color: KubusFamilyColors.of(context).ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "More." under a post with a picture and a place: the works around it.
  Widget _worksNearby(CommunityPost post) {
    final lat = post.location?.lat;
    final lng = post.location?.lng;
    if (lat == null || lng == null) return const SizedBox.shrink();
    return Builder(builder: (context) {
      final columns = RecordColumns.maybeOf(context);
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: columns?.wordLeft ?? 0,
          end: columns?.end ?? 0,
        ),
        child: GapAboveIfAny(
          gap: KubusSpace.s55,
          child: CloseByRow(
            key: ValueKey<String>('post-nearby-${post.id}'),
            wall: true,
            artworkId: post.artwork?.id ?? '',
            place: LatLng(lat, lng),
            onOpenWork: (id) =>
                unawaited(openArtwork(context, id, source: 'post_detail')),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => KubusAccountWatch(
        onChanged: (_, hadAccount) => _handleAccountChange(hadAccount),
        child: KubusOpenedPage(
          place: KubusPlace.community,
          builder: (_) => LayoutBuilder(
            builder: (context, constraints) =>
                _buildDetail(context, constraints.maxWidth),
          ),
        ),
      );

  Widget _buildDetail(BuildContext context, double availableWidth) {
    final owner = context.watch<CommunityInteractionsProvider>();
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    final row = _post;
    final requestedPostId = _requestedPostId;
    if (row == null && requestedPostId != null && !_privateGroupClosed) {
      owner.loadWhenMissing(
        () => mounted && _post == null && _readSession != owner.session,
        () => _fetchPost(requestedPostId),
      );
    } else if (row != null && isSignedIn) {
      owner.loadWhenMissing(
        () =>
            mounted &&
            !_privateGroupClosed &&
            row == _post &&
            _revision != owner.viewer,
        () async {
          if (_privateGroupClosed) return;
          _revision = owner.viewer;
          await owner.refreshPostStates(
            [row],
            force: true,
            onDispatch: () => _revision = owner.viewer,
          );
          _postFlagsReady = owner.cachedPostState(row.id) != null;
          if (mounted) setState(() {});
        },
      );
    } else if (row != null) {
      // Guest pages have no account-scoped like or bookmark state to read.
      // Keep the public actions available for their auth continuation without
      // starting a credential lookup that belongs to a signed-in viewer.
      _revision = -1;
      _postFlagsReady = true;
    }
    final l10n = AppLocalizations.of(context)!;
    final themeProvider = Provider.of<ThemeProvider>(context);
    final commentsProvider = context.watch<CommunityCommentsProvider>();
    final currentPost = _post;
    final displayCommentCount = currentPost == null
        ? 0
        : commentsProvider.displayCountForPost(
            currentPost.id,
            knownCount: currentPost.commentCount,
          );
    // The shell or the phone author row owns Back. Keep it reachable while
    // loading and on unavailable posts, where the author row does not exist.
    final hostedInDesktopSubScreen =
        DesktopPagePresentation.maybeOf(context) != null;
    final desktopGrid = KubusGrid.of(context).isDesktop;
    final phoneLayout =
        widget.desktopHeadOwner(availableWidth) == DesktopHeadOwner.shell;
    final showPost = !_loading && _error == null && !_privateGroupClosed;
    final railBack = KubusIslandScope.railHasBackOf(context);
    // Without a rail nobody else draws the host's Back: the author row does.
    final hostBack = hostedInDesktopSubScreen && !railBack
        ? DesktopPagePresentation.maybeOf(context)?.onBack
        : null;
    final inlineBack = showPost &&
        !railBack &&
        (hostBack != null || (phoneLayout && !hostedInDesktopSubScreen));
    // On desktop the columns already leave the rail room.
    final upright = desktopGrid
        ? 0.0
        : KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;
    final postMediaUrls = currentPost == null
        ? const <String>[]
        : communityPostMediaUrls(currentPost);
    final selectedMediaIndex = _selectedMediaIndex(postMediaUrls);
    final desktopMedia =
        desktopGrid && currentPost != null && postMediaUrls.isNotEmpty;
    final desktopGeometry = !desktopGrid
        ? null
        : ProfileOpeningGeometry.desktop(width: availableWidth);
    final postCard = currentPost == null
        ? const SizedBox.shrink()
        : CommunityPostCard(
            post: currentPost,
            replyCount: displayCommentCount,
            accentColor: themeProvider.accentColor,
            expandCaption: true,
            flatFeed: phoneLayout,
            desktopPostDetail: !phoneLayout && !desktopMedia,
            externalPostRail: desktopGrid && !desktopMedia,
            desktopPostOpening: desktopMedia,
            flatPostDetail: true,
            initialMediaIndex: selectedMediaIndex,
            initialMediaUrl: widget.initialMediaUrl,
            leadingAuthorAction: !inlineBack
                ? null
                : IconButton(
                    key: const Key('page_back'),
                    tooltip: l10n.commonBack,
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    // The arrow starts on the column's edge, as More ends on
                    // the other one.
                    padding: EdgeInsets.zero,
                    alignment: AlignmentDirectional.centerStart,
                    onPressed: hostBack ??
                        widget.onClose ??
                        () => Navigator.of(context).maybePop(),
                    icon: KubusIcon(
                      KubusGlyph.back,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                  ),
            onOpenPostDetail: (target) {
              if (_post != null && target.id == _post!.id) return;
              PostDetailScreen.open(
                context,
                target,
                isPrivateGroupPost: widget.isPrivateGroupPost,
              );
            },
            onOpenProfileIdentity: (identity) =>
                openProfileIdentity(context, identity),
            onToggleLike: _postFlagsReady ? _toggleLike : null,
            onOpenComments: () =>
                FocusScope.of(context).requestFocus(_commentFocusNode),
            onRepost: _showRepostModal,
            onShare: _showShareModal,
            onToggleBookmark: _postFlagsReady ? _toggleBookmark : null,
            onMoreOptions: desktopMedia ? null : _showPostOptionsMenu,
            onShowLikes: _showPostLikes,
            onShowReposts: _showPostReposts,
            onOpenSubject: (preview) => CommunitySubjectNavigation.open(
              context,
              subject: preview.ref,
              titleOverride: preview.title,
            ),
            onTagTap: widget.onTagTap,
            onMentionTap: widget.onMentionTap,
            onOpenLocation: widget.onOpenLocation,
            onOpenGroup: widget.onOpenGroup,
          );
    final replySection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (!desktopMedia) SizedBox(height: phoneLayout ? 12 : 24),
        // Beside the picture the replies start under a rule, with no heading
        // of their own: the count stands in the actions row above.
        if (desktopMedia) ...[
          Semantics(
            header: true,
            label: l10n.postDetailRepliesTitle,
            child: ColoredBox(
              color: KubusColorRoles.of(context).rule,
              child: const SizedBox(width: double.infinity, height: 2),
            ),
          ),
        ],
        if (!desktopMedia || displayCommentCount > 1)
          Builder(
            builder: (context) {
              // Nothing to count and nothing to sort: the line under the title
              // already says that there are no comments.
              final counted = displayCommentCount > 0;
              final sortable = displayCommentCount > 1;
              final title = KubusSquareTitle(
                title: l10n.postDetailRepliesTitle,
                headingLevel: 2,
                slant: KubusSlant.falling,
                square: phoneLayout ? 8 : 10,
                contentGap: 0,
              );
              final countText = l10n.commonCommentsCount(
                displayCommentCount,
              );
              final countLabel = Text(
                countText,
                style: KubusFamilyType.of(
                  context,
                ).small,
              );
              final sortControl = PopupMenuButton<bool>(
                tooltip: l10n.artistGallerySortNewest,
                onSelected: (newestFirst) => setState(
                  () => _commentsNewestFirst = newestFirst,
                ),
                itemBuilder: (context) => [
                  PopupMenuItem<bool>(
                    value: true,
                    child: Text(
                      l10n.artistGallerySortNewest,
                    ),
                  ),
                  PopupMenuItem<bool>(
                    value: false,
                    child: Text(
                      l10n.artistGallerySortOldest,
                    ),
                  ),
                ],
                child: Padding(
                  // Flush with the edge it stands on.
                  padding: EdgeInsets.fromLTRB(
                    phoneLayout ? 0 : KubusSpacing.sm,
                    KubusSpacing.xs,
                    phoneLayout ? KubusSpacing.sm : 0,
                    KubusSpacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _commentsNewestFirst
                            ? l10n.artistGallerySortNewest
                            : l10n.artistGallerySortOldest,
                        style: Theme.of(
                          context,
                        ).textTheme.labelLarge,
                      ),
                      const SizedBox(
                        width: KubusSpace.s8,
                      ),
                      KubusIcon(
                        KubusGlyph.chevron,
                        size: 16,
                        color: KubusColorRoles.of(context).foreground,
                      ),
                    ],
                  ),
                ),
              );
              if (desktopMedia) {
                return Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: sortControl,
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (phoneLayout) ...[
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final scaler = MediaQuery.textScalerOf(
                          context,
                        );
                        final ramp = KubusSquareTitle.rampOf(
                          context,
                          title.title,
                          slant: KubusSlant.falling,
                          room: constraints.maxWidth,
                          square: 8,
                        );
                        final titlePainter = TextPainter(
                          text: TextSpan(
                            text: title.title,
                            style: KubusFamilyType.of(
                              context,
                            ).heading,
                          ),
                          textDirection: Directionality.of(
                            context,
                          ),
                          textScaler: scaler,
                          maxLines: 1,
                        )..layout();
                        final titleWidth = ramp?.width ?? titlePainter.width;
                        titlePainter.dispose();
                        final countPainter = TextPainter(
                          text: TextSpan(
                            text: countText,
                            style: KubusFamilyType.of(
                              context,
                            ).small,
                          ),
                          textDirection: Directionality.of(
                            context,
                          ),
                          textScaler: scaler,
                          maxLines: 1,
                        )..layout();
                        final fitsInline =
                            titleWidth + KubusSpace.s8 + countPainter.width <=
                                constraints.maxWidth;
                        countPainter.dispose();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (fitsInline)
                              Row(
                                children: [
                                  Expanded(child: title),
                                  if (counted) countLabel,
                                ],
                              )
                            else
                              title,
                            if (!fitsInline && counted) countLabel,
                          ],
                        );
                      },
                    ),
                    if (sortable)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: sortControl,
                      ),
                  ] else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: title),
                        if (sortable) sortControl,
                      ],
                    ),
                    if (counted) countLabel,
                  ],
                ],
              );
            },
          ),
        const SizedBox(height: 12),
        Padding(
          padding: EdgeInsets.only(
            left: phoneLayout || desktopMedia || desktopGrid
                ? 0
                : CommunityPostCard.detailContentStart,
          ),
          child: Consumer<CommunityCommentsProvider>(
            builder: (context, commentsProvider, _) {
              final post = _post;
              if (post == null) {
                return const SizedBox.shrink();
              }

              final scheme = Theme.of(
                context,
              ).colorScheme;
              final loading = commentsProvider.isLoading(post.id);
              final error = commentsProvider.errorForPost(post.id);
              final comments = List<Comment>.from(
                commentsProvider.visibleThread(
                  post.id,
                ),
              )..sort(
                  (a, b) => _commentsNewestFirst
                      ? b.timestamp.compareTo(
                          a.timestamp,
                        )
                      : a.timestamp.compareTo(
                          b.timestamp,
                        ),
                );

              final profile = Provider.of<ProfileProvider>(context);
              bool canModify(Comment c) => profile.isCurrentAccountActor(
                    accountId: c.authorUserId,
                    wallet: c.authorWallet,
                  );

              Future<void> showHistory(
                Comment c,
              ) async {
                if (!c.isEdited || c.originalContent == null) {
                  return;
                }
                await showKubusDialog<void>(
                  context: context,
                  builder: (dialogContext) {
                    return KubusAlertDialog(
                      title: Text(
                        l10n.commentHistoryTitle,
                      ),
                      content: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.commentHistoryCurrentLabel,
                              style: KubusTypography.inter(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            KubusFamilyBrandText(
                              c.content,
                              style: KubusTypography.inter(),
                              selectable: true,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              l10n.commentHistoryOriginalLabel,
                              style: KubusTypography.inter(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            KubusFamilyBrandText(
                              c.originalContent ?? '',
                              style: KubusTypography.inter(),
                              selectable: true,
                            ),
                          ],
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(
                            dialogContext,
                          ).pop(),
                          child: Text(l10n.commonClose),
                        ),
                      ],
                    );
                  },
                );
              }

              Future<void> promptEdit(Comment c) async {
                final session = commentsProvider.session;
                final messenger = ScaffoldMessenger.of(
                  context,
                );
                var draft = c.content;
                bool saving = false;
                bool failed = false;
                await showKubusDialog<void>(
                  context: context,
                  barrierDismissible: !saving,
                  builder: (dialogContext) {
                    _commentDialog = ModalRoute.of(
                      dialogContext,
                    );
                    return StatefulBuilder(
                      builder: (context, setDialogState) {
                        return KubusAlertDialog(
                          title: Text(
                            l10n.commentEditTitle,
                          ),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              KubusInputsWhileBusy(
                                busy: saving,
                                child: TextFormField(
                                  initialValue: c.content,
                                  onChanged: (value) => draft = value,
                                  maxLines: null,
                                  autofocus: true,
                                  decoration: InputDecoration(
                                    hintText: l10n.postDetailWriteCommentHint,
                                  ),
                                ),
                              ),
                              if (failed) ...[
                                const SizedBox(
                                  height: KubusSpace.s13,
                                ),
                                CreatorProblem(
                                  l10n.commentEditFailedToast,
                                ),
                              ],
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: saving
                                  ? null
                                  : () => Navigator.of(
                                        dialogContext,
                                      ).pop(),
                              child: Text(
                                l10n.commonCancel,
                              ),
                            ),
                            FilledButton(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final next = draft.trim();
                                      if (next.isEmpty ||
                                          commentsProvider.session != session) {
                                        return;
                                      }
                                      setDialogState(
                                        () {
                                          saving = true;
                                          failed = false;
                                        },
                                      );
                                      try {
                                        await commentsProvider.editComment(
                                          postId: post.id,
                                          commentId: c.id,
                                          content: next,
                                        );
                                        if (!mounted ||
                                            commentsProvider.session !=
                                                session) {
                                          return;
                                        }
                                        if (dialogContext.mounted) {
                                          closeKubusRoute(
                                            dialogContext,
                                          );
                                        }
                                        messenger.showKubusSnackBar(
                                          SnackBar(
                                            content: Text(
                                              l10n.commentUpdatedToast,
                                            ),
                                          ),
                                        );
                                      } on CommentWriteCancelled {
                                        return;
                                      } catch (_) {
                                        if (!mounted ||
                                            commentsProvider.session !=
                                                session) {
                                          return;
                                        }
                                        if (dialogContext.mounted &&
                                            kubusRouteIsOpen(
                                              dialogContext,
                                            )) {
                                          setDialogState(
                                            () => failed = true,
                                          );
                                        } else {
                                          messenger.showKubusSnackBar(
                                            SnackBar(
                                              content: Text(
                                                l10n.commentEditFailedToast,
                                              ),
                                              backgroundColor:
                                                  scheme.errorContainer,
                                            ),
                                          );
                                        }
                                      } finally {
                                        if (commentsProvider.session ==
                                                session &&
                                            dialogContext.mounted) {
                                          setDialogState(
                                            () => saving = false,
                                          );
                                        }
                                      }
                                    },
                              child: Text(
                                l10n.commonSave,
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                );
                _commentDialog = null;
              }

              Future<void> promptDelete(
                Comment c,
              ) async {
                if (_deleteDialogOpenCommentIds.contains(c.id) ||
                    _deleteInFlightCommentIds.contains(
                      c.id,
                    )) {
                  return;
                }

                final messenger = ScaffoldMessenger.of(
                  context,
                );
                _deleteDialogOpenCommentIds.add(c.id);
                final session = commentsProvider.session;
                final confirmed = await showKubusDialog<bool>(
                  context: context,
                  builder: (dialogContext) {
                    _commentDialog = ModalRoute.of(
                      dialogContext,
                    );
                    return KubusAlertDialog(
                      size: KubusDialogSize.compact,
                      title: Text(
                        l10n.commentDeleteConfirmTitle,
                      ),
                      content: Text(
                        l10n.commentDeleteConfirmMessage,
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(
                            dialogContext,
                          ).pop(false),
                          child: Text(
                            l10n.commonCancel,
                          ),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(
                            dialogContext,
                          ).pop(true),
                          style: kubusDestructiveStyle(dialogContext),
                          child: Text(
                            l10n.commonDelete,
                          ),
                        ),
                      ],
                    );
                  },
                ).whenComplete(() {
                  _deleteDialogOpenCommentIds.remove(c.id);
                });
                _commentDialog = null;
                if (confirmed != true ||
                    !mounted ||
                    commentsProvider.session != session) {
                  return;
                }
                if (_deleteInFlightCommentIds.contains(
                  c.id,
                )) {
                  return;
                }
                _deleteInFlightCommentIds.add(c.id);
                try {
                  await commentsProvider.deleteComment(
                    postId: post.id,
                    commentId: c.id,
                  );
                  if (!mounted || commentsProvider.session != session) {
                    return;
                  }
                  ProfilePackageMutationTracker.postUpdated(
                    post: post,
                  );
                  if (!mounted) return;
                  messenger.showKubusSnackBar(
                    SnackBar(
                      content: Text(
                        l10n.commentDeletedToast,
                      ),
                    ),
                  );
                } on CommentWriteCancelled {
                  return;
                } catch (_) {
                  if (!mounted || commentsProvider.session != session) {
                    return;
                  }
                  messenger.showKubusSnackBar(
                    SnackBar(
                      content: Text(
                        l10n.commentDeleteFailedToast,
                      ),
                      backgroundColor: scheme.errorContainer,
                    ),
                  );
                } finally {
                  _deleteInFlightCommentIds.remove(
                    c.id,
                  );
                }
              }

              Widget buildComment(
                Comment c, {
                required int depth,
              }) {
                final canEditDelete = canModify(c);
                return CommunityCommentRow(
                  comment: c,
                  isReply: depth > 0,
                  familyGlyphs: true,
                  flat: desktopMedia,
                  timeLabel: _timeAgo(c.timestamp),
                  onOpenAuthor: () => openProfileIdentity(
                    context,
                    c.authorIdentityData,
                  ),
                  onShowHistory: (c.isEdited && c.originalContent != null)
                      ? () => showHistory(c)
                      : null,
                  onToggleLike: () async {
                    final authenticated =
                        await const ContextualAuthGate().ensureAuthenticated(
                      context,
                      actionLabel: l10n.workSignInForLike,
                      returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
                        context,
                        ShareEntityType.post,
                        post.id,
                        '/p/${Uri.encodeComponent(post.id)}',
                      ),
                    );
                    if (!authenticated || !mounted || !context.mounted) return;
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await context
                          .read<CommunityInteractionsProvider>()
                          .toggleCommentLike(
                            postId: post.id,
                            comment: c,
                          );
                      if (mounted) {
                        setState(() {});
                      }
                    } catch (e) {
                      if (kDebugMode) {
                        debugPrint(
                          'PostDetailScreen: toggle comment like failed: $e',
                        );
                      }
                      if (!mounted) return;
                      messenger.showKubusSnackBar(
                        SnackBar(
                          content: Text(
                            l10n.postDetailUpdateCommentLikeFailedToast,
                          ),
                        ),
                      );
                    }
                  },
                  onShowLikes: () => _showCommentLikes(c.id),
                  onReply: () {
                    final mention = '@${c.authorName} ';
                    final nextText = communityReplyDraftText(
                      currentText: _commentController.text,
                      previousMention: _replyToAuthorName == null
                          ? null
                          : '@$_replyToAuthorName ',
                      nextMention: mention,
                    );
                    setState(() {
                      _replyToCommentId = c.id;
                      _replyToAuthorName = c.authorName;
                    });
                    _commentController.text = nextText;
                    _commentController.selection = TextSelection.fromPosition(
                      TextPosition(
                        offset: _commentController.text.length,
                      ),
                    );
                    _rememberRecordCommentDraft();
                    FocusScope.of(
                      context,
                    ).requestFocus(_commentFocusNode);
                  },
                  onEdit: canEditDelete ? () => promptEdit(c) : null,
                  onDelete: canEditDelete ? () => promptDelete(c) : null,
                );
              }

              List<Widget> buildCommentTree(
                Comment c, {
                required int depth,
              }) {
                final widgets = <Widget>[
                  buildComment(c, depth: depth),
                ];
                for (final r in c.replies) {
                  widgets.addAll(
                    buildCommentTree(
                      r,
                      depth: depth + 1,
                    ),
                  );
                }
                return widgets;
              }

              if (comments.isEmpty &&
                  (loading ||
                      (error == null &&
                          !commentsProvider.hasLoadedComments(
                            post.id,
                          )))) {
                return const Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: 24,
                  ),
                  child: Center(
                    child: InlineLoading(
                      width: 40,
                      height: 40,
                    ),
                  ),
                );
              }

              if (error != null && comments.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: KubusSpacing.sm,
                  ),
                  child: HomeMessage(
                    l10n.commonDidNotLoad,
                    action: HomeLink(
                      l10n.commonRetry,
                      () => unawaited(
                        commentsProvider.loadComments(
                          post.id,
                          force: true,
                        ),
                      ),
                      start: true,
                    ),
                  ),
                );
              }

              if (comments.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8.0,
                  ),
                  child: EmptyStateCard(
                    icon: Icons.comment_bank_outlined,
                    title: l10n.postDetailNoCommentsTitle,
                    description: l10n.postDetailNoCommentsDescription,
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: KubusSpacing.sm,
                      ),
                      child: HomeMessage(
                        l10n.commonDidNotLoad,
                        action: HomeLink(
                          l10n.commonRetry,
                          () => unawaited(
                            commentsProvider.loadComments(
                              post.id,
                              force: true,
                            ),
                          ),
                          start: true,
                        ),
                      ),
                    ),
                  for (final c in comments) ...[
                    ...buildCommentTree(c, depth: 0),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );

    final content = Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: (hostedInDesktopSubScreen && hostBack == null) ||
              inlineBack ||
              railBack
          ? null
          : PreferredSize(
              preferredSize: AppBar().preferredSize,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: KubusGrid.outside(availableWidth),
                ),
                child: AppBar(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  automaticallyImplyLeading: false,
                  // The arrow stands on the page's margin.
                  leadingWidth:
                      2 * (KubusGrid.forWidth(availableWidth).gutter - 12) + 48,
                  leading: IconButton(
                    tooltip: l10n.commonBack,
                    icon: KubusIcon(
                      KubusGlyph.back,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                    onPressed: hostBack ??
                        widget.onClose ??
                        () => Navigator.of(context).maybePop(),
                  ),
                  title: const SizedBox.shrink(),
                ),
              ),
            ),
      // The composer is the bottom bar, not a body child: Scaffold lays a
      // floating SnackBar (a failed like, a failed comment) above a bottom bar,
      // so the feedback never covers the Send button.
      bottomNavigationBar: !showPost
          ? null
          : desktopMedia
              ? null
              : phoneLayout
                  ? Center(
                      heightFactor: 1,
                      child: Container(
                        constraints: const BoxConstraints(
                          maxWidth: CommunityPostCard.flatColumnWidth +
                              2 * KubusSpace.s21,
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: KubusSpace.s21),
                        child: _buildCommentComposer(l10n),
                      ),
                    )
                  : desktopGrid
                      ? Center(
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1440),
                            child: SizedBox(
                              width: desktopGeometry!.pageWidth,
                              child: Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: desktopGeometry.contentLeft,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.topStart,
                                  heightFactor: 1,
                                  child: SizedBox(
                                    width: 600 * desktopGeometry.scale,
                                    child: _buildCommentComposer(l10n),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      // The field stands on the reading column the card uses.
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KubusSpacing.md,
                          ),
                          child: Center(
                            heightFactor: 1,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: CommunityPostCard.detailMaxWidth,
                              ),
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: CommunityPostCard.detailContentStart,
                                ),
                                child: _buildCommentComposer(l10n),
                              ),
                            ),
                          ),
                        ),
      body: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: InlineLoading(width: 40, height: 40))
            : Column(
                children: [
                  Expanded(
                    child: CommunityMediaViewport(
                      reservedHeight:
                          hostedInDesktopSubScreen || phoneLayout || railBack
                              ? 0
                              : AppBar.preferredHeightFor(
                                  context,
                                  AppBar().preferredSize,
                                ),
                      child: SingleChildScrollView(
                        key: const ValueKey<String>(
                          'post-detail-scroll-area',
                        ),
                        padding: phoneLayout
                            ? const EdgeInsets.fromLTRB(21, 8, 21, 24)
                            : desktopGrid
                                ? EdgeInsets.zero
                                : const EdgeInsets.all(KubusSpacing.md),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: phoneLayout
                                  ? CommunityPostCard.flatColumnWidth
                                  : desktopGrid
                                      ? 1440
                                      : CommunityPostCard.detailMaxWidth,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (desktopMedia)
                                  RecordColumns(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          RecordOpening(
                                            key: ValueKey<String>(
                                                'post-detail-opening-${currentPost.id}'),
                                            picture: RecordOpeningPicture(
                                              fillsStage: false,
                                              url: postMediaUrls.first,
                                              semanticLabel: l10n
                                                  .communityMediaCarouselPosition(
                                                1,
                                                postMediaUrls.length,
                                              ),
                                              builder: (context, _, __) =>
                                                  CommunityPostMediaCarousel(
                                                key: ValueKey<String>(
                                                    'media-${currentPost.id}'),
                                                mediaUrls: postMediaUrls,
                                                initialIndex:
                                                    selectedMediaIndex,
                                                stageAspectRatio: 899 / 674,
                                                squareCorners: true,
                                                adaptVideoShape: false,
                                                indicatorsOverStage: true,
                                                // The words stand to the
                                                // right of the picture.
                                                pictureAlignment:
                                                    AlignmentDirectional
                                                        .centerEnd,
                                                failedPictureFallback:
                                                    ArtworkWallDrawing(
                                                  recordId: currentPost.id,
                                                ),
                                              ),
                                            ),
                                            initialAspectRatio: 899 / 674,
                                            pictureFallback: ArtworkWallDrawing(
                                              recordId: currentPost.id,
                                            ),
                                            showBareSquare: false,
                                            square: null,
                                            kindLine: const SizedBox.shrink(),
                                            name: '',
                                            // The drawing has no title
                                            // word; the page is still
                                            // named to a screen reader.
                                            desktopTopContent: Semantics(
                                              container: true,
                                              explicitChildNodes: true,
                                              header: true,
                                              label: l10n.commonPost,
                                              child: postCard,
                                            ),
                                            desktopBottomContent: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                replySection,
                                                const SizedBox(
                                                    height: KubusSpace.s13),
                                                _buildCommentComposer(l10n,
                                                    flush: true),
                                              ],
                                            ),
                                            balanceDesktopColumn: false,
                                            headTools: [
                                              HomeSquare(
                                                KubusGlyph.bookmark(
                                                    currentPost.isBookmarked),
                                                currentPost.isBookmarked
                                                    ? l10n.commonSavedToast
                                                    : l10n.commonSave,
                                                () => unawaited(
                                                    _toggleBookmark()),
                                              ),
                                              HomeSquare(
                                                KubusGlyph.more,
                                                l10n.commonMore,
                                                _showPostOptionsMenu,
                                              ),
                                            ],
                                          ),
                                          _worksNearby(currentPost),
                                        ]),
                                  )
                                else if (!desktopGrid)
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [postCard, replySection],
                                  )
                                else
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: desktopGeometry!.plateLeft,
                                      ),
                                      SizedBox(
                                        width: desktopGeometry.plate,
                                        child: KubusSquareTitle(
                                          title: l10n.commonPost,
                                          slant: KubusSlant.rising,
                                          square: 13,
                                          contentGap: 0,
                                        ),
                                      ),
                                      SizedBox(
                                        width: desktopGeometry.contentLeft -
                                            desktopGeometry.plateLeft -
                                            desktopGeometry.plate,
                                      ),
                                      SizedBox(
                                        width: 600 * desktopGeometry.scale,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            top: KubusFamilySquare.top,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              postCard,
                                              replySection,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
    final page = _privateGroupClosed || !_loading && _error != null
        ? UnavailableEntityScaffold(
            reason: _privateGroupClosed || _errorNotFound
                ? UnavailableEntityReason.notFound
                : UnavailableEntityReason.loadFailed,
            place: KubusPlace.community,
            embedded: hostedInDesktopSubScreen || widget.onClose != null,
            onBack: hostBack ?? widget.onClose,
            onRetry: () {
              final id = (_requestedPostId ?? '').trim();
              if (id.isNotEmpty && !_privateGroupClosed) {
                unawaited(_fetchPost(id));
              }
            },
          )
        : upright == 0
            ? content
            : KubusGround(
                child: Padding(
                  padding: EdgeInsets.only(left: upright),
                  child: content,
                ),
              );
    final post = _post;
    final requestedId = (_requestedPostId ?? '').trim();
    final isExactLoadedPost = !_loading &&
        _error == null &&
        post != null &&
        (requestedId.isEmpty || post.id == requestedId);
    if (!isExactLoadedPost && requestedId.isEmpty) return page;
    // A load error settles the takeover (contract 7.5): the API's 404 or 410 is a
    // not-found, any other error a failed load that keeps Retry.
    final loadFailed = !_loading && _error != null && requestedId.isNotEmpty;
    return PublicEntityTakeoverReady(
      type: ShareEntityType.post,
      entityId: isExactLoadedPost ? post.id : requestedId,
      signalReady: isExactLoadedPost,
      child: loadFailed
          ? PublicEntityTakeoverOutcome(
              type: ShareEntityType.post,
              entityId: requestedId,
              outcome: _errorNotFound
                  ? PublicEntityOutcome.notFound
                  : PublicEntityOutcome.failed,
              child: page,
            )
          : page,
    );
  }
}
