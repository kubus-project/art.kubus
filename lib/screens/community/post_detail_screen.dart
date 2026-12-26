import 'package:art_kubus/widgets/community/community_post_delete.dart';
import 'dart:async';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/report_content_dialog.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import '../../utils/design_tokens.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/search_suggestions.dart';
import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../community/community_post_text_limits.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/home/home_parts.dart' show HomeLink, HomeMessage;
import '../../widgets/common/keyboard_inset_padding.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_square_button.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/navigation/kubus_island.dart'
    show KubusIslandMetrics, KubusIslandScope;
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
import '../../widgets/community/community_post_options_sheet.dart';
import '../../widgets/community/community_subject_picker.dart';
import '../../widgets/public_entity_not_found_body.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/profile_identity_summary.dart';
import '../../models/community_subject.dart';
import '../../utils/community_subject_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/profile_handle.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../utils/kubus_family_tokens.dart';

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

class PostDetailScreen extends StatefulWidget with DesktopPageHead {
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
  }) : assert(post != null || postId != null);

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();

  /// Helper to open a post detail by id (useful for deep links)
  static Future<void> openById(BuildContext context, String postId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PostDetailScreen(postId: postId)),
    );
  }
}

class _PostDetailScreenState extends State<PostDetailScreen> {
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
  PendingActionIntent? _restoredCommentIntent;
  VoidCallback? _stopAccountListener;
  ModalRoute<dynamic>? _commentDialog;
  bool _commentsNewestFirst = true;

  @override
  void initState() {
    super.initState();
    _stopAccountListener = _readCommunityHub()?.listenForAccountReset(() {
      if (widget.isPrivateGroupPost) _privateGroupClosed = true;
      _postFlagsReady = false;
      _post?.isLiked = false;
      _post?.isBookmarked = false;
      _likeInFlight = false;
      _commentController.clear();
      _replyToCommentId = null;
      _replyToAuthorName = null;
      final postId = _post?.id;
      if (!widget.isPrivateGroupPost && postId != null) {
        _restoreCommentDraft(postId);
      }
      final dialog = _commentDialog;
      if (dialog != null) dialog.navigator?.removeRoute(dialog);
      _commentDialog = null;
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
    } else if (widget.postId != null) {
      _fetchPost(widget.postId!);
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
    if (identical(pending, _pendingActions)) return;
    _pendingActions?.removeListener(_onPendingActionsChanged);
    _pendingActions = pending;
    _pendingActions?.addListener(_onPendingActionsChanged);
  }

  PendingActionProvider? _readPendingActions() {
    try {
      return Provider.of<PendingActionProvider>(context, listen: false);
    } catch (_) {
      return null;
    }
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
      _restoreCommentDraft(post.id);
      _restoredCommentIntent ??= _pendingActions?.takeRestoredCommentDraft(
        targetType: PendingActionTargetType.post,
        targetId: post.id,
      );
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
    if (_commentController.text.trim().isNotEmpty) return;
    final hubDraft =
        _readCommunityHub()?.takeCommentDraftContextForAuth(postId);
    final kept = _pendingActions?.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.post,
      targetId: postId,
    );
    if (hubDraft != null) {
      _restoredCommentIntent = kept;
      _commentController.text = hubDraft.text;
      _replyToCommentId = hubDraft.replyToCommentId;
      _replyToAuthorName = hubDraft.replyToAuthorName;
      return;
    }
    if (kept == null) return;
    _restoredCommentIntent = kept;
    _commentController.text = kept.draftText ?? '';
    _replyToCommentId = kept.replyToCommentId;
    _replyToAuthorName = kept.replyToAuthorName;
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
    final restored = _restoredCommentIntent;
    if (restored != null) {
      unawaited(_pendingActions?.leaveRestoredCommentDraft(
        restored,
        _commentController.text,
        replyToCommentId: _replyToCommentId,
        replyToAuthorName: _replyToAuthorName,
      ));
    }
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

  String _timeAgo(DateTime timestamp) {
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final diff = now.difference(timestamp);
    if (diff.inDays > 7) {
      return l10n.commonTimeAgoWeeks((diff.inDays / 7).floor());
    }
    if (diff.inDays > 0) return l10n.commonTimeAgoDays(diff.inDays);
    if (diff.inHours > 0) return l10n.commonTimeAgoHours(diff.inHours);
    if (diff.inMinutes > 0) return l10n.commonTimeAgoMinutes(diff.inMinutes);
    return l10n.commonTimeAgoJustNow;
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
    final parentId = _replyToCommentId;
    final restoredIntent = _restoredCommentIntent;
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
    if (!authenticated || !mounted || comments.session != session) return;
    if (_commentFocusNode.hasFocus) _commentFocusNode.unfocus();

    try {
      await comments.addComment(
        postId: _post!.id,
        content: text,
        parentCommentId: parentId,
        onConfirmed: restoredIntent == null
            ? null
            : () async {
                await _pendingActions?.completeRestoredCommentDraft(
                  restoredIntent,
                );
                if (identical(_restoredCommentIntent, restoredIntent)) {
                  _restoredCommentIntent = null;
                }
              },
      );
      // Sent: a draft kept for sign-in must not come back on a later visit.
      if (!mounted || comments.session != session || _post?.id != postId) {
        return;
      }
      if (_commentController.text.trim() == text &&
          parentId == _replyToCommentId) {
        _commentController.clear();
        _replyToCommentId = null;
        _replyToAuthorName = null;
      }
      hub.takeCommentDraftForAuth(postId);
      ProfilePackageMutationTracker.postUpdated(post: _post!);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailCommentAddedToast)),
      );
      setState(() {});
    } on CommentWriteCancelled {
      return;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PostDetailScreen: add comment failed: $e');
      }
      if (!mounted || comments.session != session) return;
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
  }

  void _showCommentLikes(String commentId) {
    if (!mounted) return;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final future = context
        .read<CommunityInteractionsProvider>()
        .loadCommentLikes(commentId);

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
                margin: const EdgeInsets.symmetric(vertical: KubusSpacing.md),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(KubusRadius.xs),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.commonLikes,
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
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(
                        child: InlineLoading(width: 40, height: 40),
                      );
                    }
                    if (snapshot.hasError) {
                      if (snapshot.error is CommunitySessionChanged) {
                        return const CloseSheetOnSessionChange();
                      }
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(KubusSpacing.lg),
                          child: Text(
                            l10n.postDetailLoadLikesFailedMessage,
                            style: KubusTypography.inter(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    }
                    final likes = snapshot.data ?? <CommunityLikeUser>[];
                    if (likes.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(KubusSpacing.lg),
                        child: SizedBox(
                          width: double.infinity,
                          child: EmptyStateCard(
                            icon: Icons.favorite_border,
                            title: l10n.postDetailNoLikesTitle,
                            description: l10n.postDetailNoLikesDescription,
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      itemCount: likes.length,
                      separatorBuilder: (_, __) => Divider(
                        color: theme.colorScheme.outline.withValues(alpha: 0.3),
                      ),
                      itemBuilder: (context, index) {
                        final user = likes[index];
                        final identity = user.profileIdentityData;
                        final subtitleParts = <String>[];
                        final handle = ProfileHandle.normalize(user.username);
                        if (handle != null) subtitleParts.add(handle);
                        if (user.walletAddress != null &&
                            user.walletAddress!.isNotEmpty) {
                          subtitleParts.add(user.walletAddress!);
                        }
                        if (user.likedAt != null) {
                          subtitleParts.add(user.likedAt!.toIso8601String());
                        }
                        return ListTile(
                          onTap: () => openProfileIdentity(context, identity),
                          contentPadding: EdgeInsets.zero,
                          leading: KubusIdentityAvatar.fromIdentity(
                            identity,
                            radius: 20,
                            allowFabricatedFallback: false,
                          ),
                          title: Text(
                            identity.label.isNotEmpty
                                ? identity.label
                                : l10n.commonUnnamed,
                            style: KubusTypography.inter(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: subtitleParts.isNotEmpty
                              ? Text(
                                  subtitleParts.join(' • '),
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
        );
      },
    );
  }

  void _showPostLikes() {
    final post = _post;
    if (!mounted || post == null) return;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final loader = widget.postLikesLoader;
    final future = loader != null
        ? loader(post.id)
        : context.read<CommunityInteractionsProvider>().loadPostLikes(post.id);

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
                margin: const EdgeInsets.symmetric(vertical: KubusSpacing.md),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(KubusRadius.xs),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.lg,
                  vertical: KubusSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.communityPostLikesTitle,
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
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(
                        child: InlineLoading(width: 40, height: 40),
                      );
                    }
                    if (snapshot.hasError) {
                      if (snapshot.error is CommunitySessionChanged) {
                        return const CloseSheetOnSessionChange();
                      }
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(KubusSpacing.lg),
                          child: Text(
                            l10n.postDetailLoadLikesFailedMessage,
                            style: KubusTypography.inter(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    }
                    final likes = snapshot.data ?? <CommunityLikeUser>[];
                    if (likes.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(KubusSpacing.lg),
                        child: SizedBox(
                          width: double.infinity,
                          child: EmptyStateCard(
                            icon: Icons.favorite_border,
                            title: l10n.postDetailNoLikesTitle,
                            description: l10n.postDetailNoLikesDescription,
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      itemCount: likes.length,
                      separatorBuilder: (_, __) => Divider(
                        color: theme.colorScheme.outline.withValues(alpha: 0.3),
                      ),
                      itemBuilder: (context, index) {
                        final user = likes[index];
                        final identity = user.profileIdentityData;
                        final subtitleParts = <String>[];
                        final handle = ProfileHandle.normalize(user.username);
                        if (handle != null) subtitleParts.add(handle);
                        if (user.walletAddress != null &&
                            user.walletAddress!.isNotEmpty) {
                          subtitleParts.add(user.walletAddress!);
                        }
                        if (user.likedAt != null) {
                          subtitleParts.add(user.likedAt!.toIso8601String());
                        }
                        return ListTile(
                          onTap: () => openProfileIdentity(context, identity),
                          contentPadding: EdgeInsets.zero,
                          leading: KubusIdentityAvatar.fromIdentity(
                            identity,
                            radius: 20,
                            allowFabricatedFallback: false,
                          ),
                          title: Text(
                            identity.label.isNotEmpty
                                ? identity.label
                                : l10n.commonUnnamed,
                            style: KubusTypography.inter(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: subtitleParts.isNotEmpty
                              ? Text(
                                  subtitleParts.join(' • '),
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
        );
      },
    );
  }

  void _showPostReposts() {
    final post = _post;
    if (!mounted || post == null) return;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final loader = widget.postRepostsLoader;
    final future = loader != null
        ? loader(post.id)
        : BackendApiService().getPostReposts(postId: post.id);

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
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: InlineLoading(width: 40, height: 40),
                    );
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
                    return Padding(
                      padding: const EdgeInsets.all(KubusSpacing.lg),
                      child: SizedBox(
                        width: double.infinity,
                        child: EmptyStateCard(
                          icon: Icons.repeat,
                          title: l10n.communityNoRepostsTitle,
                          description: l10n.communityNoRepostsDescription,
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: reposts.length,
                    itemBuilder: (ctx, idx) {
                      final repost = reposts[idx];
                      final user = repost['user'] as Map<String, dynamic>?;
                      final wallet = WalletUtils.resolveFromMap(
                        user,
                        fallback: '',
                      );
                      final comment = repost['repostComment'] as String?;
                      final createdAt = DateTime.tryParse(
                        repost['createdAt'] ?? '',
                      );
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
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (subtitle != null)
                              Text(
                                subtitle,
                                style: KubusTypography.inter(fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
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
                                _timeAgo(createdAt),
                                style: KubusTypography.inter(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.5,
                                  ),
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

    final draft = await showReportContentDialog(context);
    if (draft == null || !mounted) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    var submitted = true;
    try {
      await CommunityService.reportPost(post, draft);
    } catch (_) {
      submitted = false;
    }
    if (!mounted) return;
    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(
          submitted
              ? l10n.userProfileReportSubmittedToast
              : l10n.commonActionFailedToast,
        ),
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
      builder: (sheetContext) => StatefulBuilder(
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
                          onPressed:
                              saving ? null : () => Navigator.pop(sheetContext),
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
                                  style: KubusFamilyType.of(context).body,
                                  decoration: InputDecoration(
                                    hintText: l10n.communityComposerTextHint,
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
                                  final selection =
                                      await CommunitySubjectPicker.pick(
                                    sheetContext,
                                    initialType: selectedSubjectType,
                                  );
                                  if (!mounted) return;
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
                                  subjectProvider.upsertPreview(selected);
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
                                      if (MediaUrlResolver.resolveDisplayUrl(
                                            preview?.imageUrl,
                                          ) !=
                                          null)
                                        Image.network(
                                          MediaUrlResolver.resolveDisplayUrl(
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
                                      const SizedBox(width: KubusSpacing.sm),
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
                                              selectedSubjectType = null;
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
                                                color: KubusFamilyColors.of(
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
                                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                          onPressed:
                              saving ? null : () => Navigator.pop(sheetContext),
                          child: SizedBox(
                            height: 48,
                            child: Center(
                              child: Text(
                                l10n.commonCancel,
                                style: KubusFamilyType.of(context)
                                    .body
                                    .copyWith(
                                      color: KubusColorRoles.of(context).active,
                                      decoration: TextDecoration.underline,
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
                              final existingMediaUrls =
                                  post.mediaUrls.isNotEmpty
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
                                    updatedArtwork = CommunityArtworkReference(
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
    ).whenComplete(controller.dispose);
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

  void _showRepostModal() {
    if (_post == null || !mounted) return;
    final theme = Theme.of(context);
    final repostContentController = TextEditingController();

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
                margin: const EdgeInsets.symmetric(vertical: KubusSpacing.md),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(KubusRadius.xs),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.lg,
                  vertical: KubusSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.postDetailRepostTitle,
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
                          child: Text(
                            AppLocalizations.of(context)!.commonCancel,
                            style: KubusTypography.inter(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () async {
                            final content = repostContentController.text.trim();
                            if (communityPostExceedsLimit(content)) {
                              ScaffoldMessenger.of(
                                sheetContext,
                              ).showKubusSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppLocalizations.of(
                                      sheetContext,
                                    )!
                                        .communityComposerCharacterLimitExceeded(
                                      kCommunityPostMaxCharacters,
                                    ),
                                  ),
                                ),
                              );
                              return;
                            }
                            Navigator.pop(sheetContext);

                            try {
                              await BackendApiService().createRepost(
                                originalPostId: _post!.id,
                                content: content.isNotEmpty ? content : null,
                              );

                              if (!mounted) return;
                              // Refresh post to potentially show updated share count
                              if (widget.postId != null) {
                                await _fetchPost(widget.postId!);
                                if (!mounted) return;
                              }
                              ScaffoldMessenger.of(context).showKubusSnackBar(
                                SnackBar(
                                  content: Text(
                                    content.isEmpty
                                        ? AppLocalizations.of(
                                            context,
                                          )!
                                            .postDetailRepostSuccessToast
                                        : AppLocalizations.of(
                                            context,
                                          )!
                                            .postDetailRepostWithCommentSuccessToast,
                                  ),
                                ),
                              );
                            } catch (e) {
                              if (kDebugMode) {
                                debugPrint(
                                  'PostDetailScreen: repost failed: $e',
                                );
                              }
                              if (mounted) {
                                ScaffoldMessenger.of(context).showKubusSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppLocalizations.of(
                                        context,
                                      )!
                                          .postDetailRepostFailedToast,
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          child: Text(
                            AppLocalizations.of(
                              context,
                            )!
                                .postDetailRepostButton,
                            style: KubusTypography.inter(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(KubusSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: repostContentController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          hintText: AppLocalizations.of(
                            context,
                          )!
                              .postDetailRepostThoughtsHint,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(KubusRadius.md),
                          ),
                          filled: true,
                          fillColor: theme.colorScheme.primaryContainer,
                        ),
                      ),
                      CommunityComposerCharacterCounter(
                        controller: repostContentController,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        AppLocalizations.of(context)!.postDetailRepostingLabel,
                        style: KubusTypography.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                      const SizedBox(height: KubusSpacing.sm),
                      Container(
                        padding: const EdgeInsets.all(KubusSpacing.md),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: theme.colorScheme.outline.withValues(
                              alpha: 0.3,
                            ),
                          ),
                          borderRadius: BorderRadius.circular(KubusRadius.md),
                          color: theme.colorScheme.surface,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: ProfileIdentitySummary(
                                    identity: _post!.authorIdentityData,
                                    avatarRadius: 16,
                                    allowFabricatedFallback: true,
                                    fetchMissingAvatar: false,
                                    onTap: () => openProfileIdentity(
                                      context,
                                      _post!.authorIdentityData,
                                    ),
                                    titleStyle: KubusTypography.inter(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                    subtitleStyle: KubusTypography.inter(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _timeAgo(_post!.timestamp),
                              style: KubusTypography.inter(
                                fontSize: 11,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            KubusFamilyBrandText(
                              _post!.content,
                              style: KubusTypography.inter(fontSize: 14),
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (MediaUrlResolver.resolveDisplayUrl(
                                  communityPostPreviewImageUrl(_post!),
                                ) !=
                                null) ...[
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  KubusRadius.sm,
                                ),
                                child: Image.network(
                                  MediaUrlResolver.resolveDisplayUrl(
                                    communityPostPreviewImageUrl(_post!),
                                  )!,
                                  fit: BoxFit.cover,
                                  height: 120,
                                  width: double.infinity,
                                  errorBuilder: (context, error, stackTrace) {
                                    final scheme = Theme.of(
                                      context,
                                    ).colorScheme;
                                    return Container(
                                      height: 120,
                                      width: double.infinity,
                                      color: scheme.surfaceContainerHighest,
                                      alignment: Alignment.center,
                                      child: KubusIcon(
                                        KubusGlyph.nopicture,
                                        color: scheme.onSurfaceVariant,
                                        size: 24,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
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
  Widget _buildCommentComposer(AppLocalizations l10n) {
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
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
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
                      setState(() {
                        _replyToAuthorName = null;
                        _replyToCommentId = null;
                        _commentController.clear();
                      });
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
                focusNode: _commentFocusNode,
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
                    onPressed: _submitComment,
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

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) =>
            _buildDetail(context, constraints.maxWidth),
      );

  Widget _buildDetail(BuildContext context, double availableWidth) {
    final owner = context.watch<CommunityInteractionsProvider>();
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    final row = _post;
    if (row == null && widget.postId != null) {
      owner.loadWhenMissing(
        () => mounted && _post == null && _readSession != owner.session,
        () => _fetchPost(widget.postId!),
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
    final phoneLayout =
        widget.desktopHeadOwner(availableWidth) == DesktopHeadOwner.shell;
    final showPost = !_loading && _error == null && !_privateGroupClosed;
    final railBack = KubusIslandScope.railHasBackOf(context);
    final inlineBack =
        phoneLayout && showPost && !hostedInDesktopSubScreen && !railBack;
    final content = Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: hostedInDesktopSubScreen || inlineBack || railBack
          ? null
          : AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              automaticallyImplyLeading: false,
              leading: IconButton(
                tooltip: l10n.commonBack,
                icon: KubusIcon(
                  KubusGlyph.back,
                  color: KubusFamilyColors.of(context).ink,
                ),
                onPressed:
                    widget.onClose ?? () => Navigator.of(context).maybePop(),
              ),
              title: const SizedBox.shrink(),
            ),
      // The composer is the bottom bar, not a body child: Scaffold lays a
      // floating SnackBar (a failed like, a failed comment) above a bottom bar,
      // so the feedback never covers the Send button.
      bottomNavigationBar: !showPost
          ? null
          : phoneLayout
              ? Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
                  child: _buildCommentComposer(l10n),
                )
              : Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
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
        child: _privateGroupClosed
            ? const SizedBox.shrink()
            : _loading
                ? const Center(child: InlineLoading(width: 40, height: 40))
                : _error != null
                    ? (_errorNotFound
                        // A removed post shows the owner's copy, not the failed load (ruling 27).
                        ? const Center(child: PublicEntityNotFoundBody())
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: CommunityPostCard.detailMaxWidth,
                              ),
                              child: Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: phoneLayout
                                      ? KubusSpace.s21
                                      : CommunityPostCard.detailContentStart,
                                  end: KubusSpace.s21,
                                ),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: HomeMessage(
                                    l10n.commonDidNotLoad,
                                    action: HomeLink(
                                      l10n.commonRetry,
                                      () {
                                        final id = (widget.postId ?? '').trim();
                                        if (id.isNotEmpty) {
                                          unawaited(_fetchPost(id));
                                        }
                                      },
                                      start: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ))
                    : Column(
                        children: [
                          Expanded(
                            child: CommunityMediaViewport(
                              reservedHeight: hostedInDesktopSubScreen ||
                                      phoneLayout ||
                                      railBack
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
                                    : const EdgeInsets.all(KubusSpacing.md),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: phoneLayout
                                          ? double.infinity
                                          : CommunityPostCard.detailMaxWidth,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        CommunityPostCard(
                                          post: currentPost!,
                                          replyCount: displayCommentCount,
                                          accentColor:
                                              themeProvider.accentColor,
                                          expandCaption: true,
                                          flatFeed: phoneLayout,
                                          desktopPostDetail: !phoneLayout,
                                          flatPostDetail: true,
                                          leadingAuthorAction: inlineBack
                                              ? IconButton(
                                                  tooltip: l10n.commonBack,
                                                  onPressed: widget.onClose ??
                                                      () => Navigator.of(
                                                            context,
                                                          ).maybePop(),
                                                  icon: const Icon(
                                                      Icons.arrow_back),
                                                )
                                              : null,
                                          onOpenPostDetail: (target) {
                                            // In detail, avoid pushing the same post.
                                            if (_post != null &&
                                                target.id == _post!.id) {
                                              return;
                                            }
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    PostDetailScreen(
                                                        post: target),
                                              ),
                                            );
                                          },
                                          onOpenProfileIdentity: (identity) =>
                                              openProfileIdentity(
                                                  context, identity),
                                          onToggleLike: _postFlagsReady
                                              ? _toggleLike
                                              : null,
                                          onOpenComments: () {
                                            FocusScope.of(
                                              context,
                                            ).requestFocus(_commentFocusNode);
                                          },
                                          onRepost: _showRepostModal,
                                          onShare: _showShareModal,
                                          onToggleBookmark: _postFlagsReady
                                              ? _toggleBookmark
                                              : null,
                                          onMoreOptions: _showPostOptionsMenu,
                                          onShowLikes: _showPostLikes,
                                          onShowReposts: _showPostReposts,
                                          onOpenSubject: (preview) =>
                                              CommunitySubjectNavigation.open(
                                            context,
                                            subject: preview.ref,
                                            titleOverride: preview.title,
                                          ),
                                        ),
                                        SizedBox(height: phoneLayout ? 12 : 24),
                                        Padding(
                                          padding: EdgeInsets.only(
                                            left: phoneLayout
                                                ? 0
                                                : CommunityPostCard
                                                    .detailContentStart,
                                          ),
                                          child: Builder(
                                            builder: (context) {
                                              final title = KubusSquareTitle(
                                                title:
                                                    l10n.postDetailRepliesTitle,
                                                headingLevel: 2,
                                                slant: KubusSlant.falling,
                                                square: phoneLayout ? 8 : 10,
                                                contentGap: 0,
                                              );
                                              final countText =
                                                  l10n.commonCommentsCount(
                                                displayCommentCount,
                                              );
                                              final countLabel = Text(
                                                countText,
                                                style: KubusFamilyType.of(
                                                  context,
                                                ).small,
                                              );
                                              final sortControl =
                                                  PopupMenuButton<bool>(
                                                tooltip: l10n
                                                    .artistGallerySortNewest,
                                                onSelected: (newestFirst) =>
                                                    setState(
                                                  () => _commentsNewestFirst =
                                                      newestFirst,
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
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: KubusSpacing.sm,
                                                    vertical: KubusSpacing.xs,
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        _commentsNewestFirst
                                                            ? l10n
                                                                .artistGallerySortNewest
                                                            : l10n
                                                                .artistGallerySortOldest,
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
                                                        color:
                                                            KubusColorRoles.of(
                                                                    context)
                                                                .foreground,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                              return Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  if (phoneLayout) ...[
                                                    LayoutBuilder(
                                                      builder: (context,
                                                          constraints) {
                                                        final scaler =
                                                            MediaQuery
                                                                .textScalerOf(
                                                          context,
                                                        );
                                                        final ramp =
                                                            KubusSquareTitle
                                                                .rampOf(
                                                          context,
                                                          title.title,
                                                          slant: KubusSlant
                                                              .falling,
                                                          room: constraints
                                                              .maxWidth,
                                                          square: 8,
                                                        );
                                                        final titlePainter =
                                                            TextPainter(
                                                          text: TextSpan(
                                                            text: title.title,
                                                            style:
                                                                KubusFamilyType
                                                                    .of(
                                                              context,
                                                            ).heading,
                                                          ),
                                                          textDirection:
                                                              Directionality.of(
                                                            context,
                                                          ),
                                                          textScaler: scaler,
                                                          maxLines: 1,
                                                        )..layout();
                                                        final titleWidth = ramp
                                                                ?.width ??
                                                            titlePainter.width;
                                                        titlePainter.dispose();
                                                        final countPainter =
                                                            TextPainter(
                                                          text: TextSpan(
                                                            text: countText,
                                                            style:
                                                                KubusFamilyType
                                                                    .of(
                                                              context,
                                                            ).small,
                                                          ),
                                                          textDirection:
                                                              Directionality.of(
                                                            context,
                                                          ),
                                                          textScaler: scaler,
                                                          maxLines: 1,
                                                        )..layout();
                                                        final fitsInline =
                                                            titleWidth +
                                                                    KubusSpace
                                                                        .s8 +
                                                                    countPainter
                                                                        .width <=
                                                                constraints
                                                                    .maxWidth;
                                                        countPainter.dispose();
                                                        return Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            if (fitsInline)
                                                              Row(
                                                                children: [
                                                                  Expanded(
                                                                      child:
                                                                          title),
                                                                  countLabel,
                                                                ],
                                                              )
                                                            else
                                                              title,
                                                            if (!fitsInline)
                                                              countLabel,
                                                          ],
                                                        );
                                                      },
                                                    ),
                                                    Align(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      child: sortControl,
                                                    ),
                                                  ] else ...[
                                                    Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Expanded(child: title),
                                                        sortControl,
                                                      ],
                                                    ),
                                                    countLabel,
                                                  ],
                                                ],
                                              );
                                            },
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Padding(
                                          padding: EdgeInsets.only(
                                            left: phoneLayout
                                                ? 0
                                                : CommunityPostCard
                                                    .detailContentStart,
                                          ),
                                          child: Consumer<
                                              CommunityCommentsProvider>(
                                            builder:
                                                (context, commentsProvider, _) {
                                              final post = _post;
                                              if (post == null) {
                                                return const SizedBox.shrink();
                                              }

                                              final scheme = Theme.of(
                                                context,
                                              ).colorScheme;
                                              final loading = commentsProvider
                                                  .isLoading(post.id);
                                              final error = commentsProvider
                                                  .errorForPost(post.id);
                                              final comments =
                                                  List<Comment>.from(
                                                commentsProvider.visibleThread(
                                                  post.id,
                                                ),
                                              )..sort(
                                                      (a, b) =>
                                                          _commentsNewestFirst
                                                              ? b.timestamp
                                                                  .compareTo(
                                                                  a.timestamp,
                                                                )
                                                              : a.timestamp
                                                                  .compareTo(
                                                                  b.timestamp,
                                                                ),
                                                    );

                                              final profile =
                                                  Provider.of<ProfileProvider>(
                                                      context);
                                              bool canModify(Comment c) =>
                                                  profile.isCurrentAccountActor(
                                                    accountId: c.authorUserId,
                                                    wallet: c.authorWallet,
                                                  );

                                              Future<void> showHistory(
                                                Comment c,
                                              ) async {
                                                if (!c.isEdited ||
                                                    c.originalContent == null) {
                                                  return;
                                                }
                                                await showKubusDialog<void>(
                                                  context: context,
                                                  builder: (dialogContext) {
                                                    return KubusAlertDialog(
                                                      title: Text(
                                                        l10n.commentHistoryTitle,
                                                      ),
                                                      content:
                                                          SingleChildScrollView(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              l10n.commentHistoryCurrentLabel,
                                                              style:
                                                                  KubusTypography
                                                                      .inter(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                height: 8),
                                                            KubusFamilyBrandText(
                                                              c.content,
                                                              style:
                                                                  KubusTypography
                                                                      .inter(),
                                                              selectable: true,
                                                            ),
                                                            const SizedBox(
                                                                height: 16),
                                                            Text(
                                                              l10n.commentHistoryOriginalLabel,
                                                              style:
                                                                  KubusTypography
                                                                      .inter(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                height: 8),
                                                            KubusFamilyBrandText(
                                                              c.originalContent ??
                                                                  '',
                                                              style:
                                                                  KubusTypography
                                                                      .inter(),
                                                              selectable: true,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.of(
                                                            dialogContext,
                                                          ).pop(),
                                                          child: Text(
                                                              l10n.commonClose),
                                                        ),
                                                      ],
                                                    );
                                                  },
                                                );
                                              }

                                              Future<void> promptEdit(
                                                  Comment c) async {
                                                final session =
                                                    commentsProvider.session;
                                                final messenger =
                                                    ScaffoldMessenger.of(
                                                  context,
                                                );
                                                var draft = c.content;
                                                bool saving = false;
                                                bool failed = false;
                                                await showKubusDialog<void>(
                                                  context: context,
                                                  barrierDismissible: !saving,
                                                  builder: (dialogContext) {
                                                    _commentDialog =
                                                        ModalRoute.of(
                                                      dialogContext,
                                                    );
                                                    return StatefulBuilder(
                                                      builder: (context,
                                                          setDialogState) {
                                                        return KubusAlertDialog(
                                                          title: Text(
                                                            l10n.commentEditTitle,
                                                          ),
                                                          content: Column(
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              TextFormField(
                                                                initialValue:
                                                                    c.content,
                                                                onChanged:
                                                                    (value) =>
                                                                        draft =
                                                                            value,
                                                                maxLines: null,
                                                                autofocus: true,
                                                                decoration:
                                                                    InputDecoration(
                                                                  hintText: l10n
                                                                      .postDetailWriteCommentHint,
                                                                ),
                                                              ),
                                                              if (failed) ...[
                                                                const SizedBox(
                                                                  height:
                                                                      KubusSpace
                                                                          .s13,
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
                                                                  : () =>
                                                                      Navigator
                                                                          .of(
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
                                                                      final next =
                                                                          draft
                                                                              .trim();
                                                                      if (next.isEmpty ||
                                                                          commentsProvider.session !=
                                                                              session) {
                                                                        return;
                                                                      }
                                                                      setDialogState(
                                                                        () {
                                                                          saving =
                                                                              true;
                                                                          failed =
                                                                              false;
                                                                        },
                                                                      );
                                                                      try {
                                                                        await commentsProvider
                                                                            .editComment(
                                                                          postId:
                                                                              post.id,
                                                                          commentId:
                                                                              c.id,
                                                                          content:
                                                                              next,
                                                                        );
                                                                        if (!mounted ||
                                                                            commentsProvider.session !=
                                                                                session) {
                                                                          return;
                                                                        }
                                                                        if (dialogContext
                                                                            .mounted) {
                                                                          closeKubusRoute(
                                                                            dialogContext,
                                                                          );
                                                                        }
                                                                        messenger
                                                                            .showKubusSnackBar(
                                                                          SnackBar(
                                                                            content:
                                                                                Text(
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
                                                                            () =>
                                                                                failed = true,
                                                                          );
                                                                        } else {
                                                                          messenger
                                                                              .showKubusSnackBar(
                                                                            SnackBar(
                                                                              content: Text(
                                                                                l10n.commentEditFailedToast,
                                                                              ),
                                                                              backgroundColor: scheme.errorContainer,
                                                                            ),
                                                                          );
                                                                        }
                                                                      } finally {
                                                                        if (commentsProvider.session ==
                                                                                session &&
                                                                            dialogContext.mounted) {
                                                                          setDialogState(
                                                                            () =>
                                                                                saving = false,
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
                                                if (_deleteDialogOpenCommentIds
                                                        .contains(c.id) ||
                                                    _deleteInFlightCommentIds
                                                        .contains(
                                                      c.id,
                                                    )) {
                                                  return;
                                                }

                                                final messenger =
                                                    ScaffoldMessenger.of(
                                                  context,
                                                );
                                                _deleteDialogOpenCommentIds
                                                    .add(c.id);
                                                final session =
                                                    commentsProvider.session;
                                                final confirmed =
                                                    await showKubusDialog<bool>(
                                                  context: context,
                                                  builder: (dialogContext) {
                                                    _commentDialog =
                                                        ModalRoute.of(
                                                      dialogContext,
                                                    );
                                                    return KubusAlertDialog(
                                                      size: KubusDialogSize
                                                          .compact,
                                                      title: Text(
                                                        l10n.commentDeleteConfirmTitle,
                                                      ),
                                                      content: Text(
                                                        l10n.commentDeleteConfirmMessage,
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.of(
                                                            dialogContext,
                                                          ).pop(false),
                                                          child: Text(
                                                            l10n.commonCancel,
                                                          ),
                                                        ),
                                                        FilledButton(
                                                          onPressed: () =>
                                                              Navigator.of(
                                                            dialogContext,
                                                          ).pop(true),
                                                          style:
                                                              kubusDestructiveStyle(
                                                                  dialogContext),
                                                          child: Text(
                                                            l10n.commonDelete,
                                                          ),
                                                        ),
                                                      ],
                                                    );
                                                  },
                                                ).whenComplete(() {
                                                  _deleteDialogOpenCommentIds
                                                      .remove(c.id);
                                                });
                                                _commentDialog = null;
                                                if (confirmed != true ||
                                                    !mounted ||
                                                    commentsProvider.session !=
                                                        session) {
                                                  return;
                                                }
                                                if (_deleteInFlightCommentIds
                                                    .contains(
                                                  c.id,
                                                )) {
                                                  return;
                                                }
                                                _deleteInFlightCommentIds
                                                    .add(c.id);
                                                try {
                                                  await commentsProvider
                                                      .deleteComment(
                                                    postId: post.id,
                                                    commentId: c.id,
                                                  );
                                                  if (!mounted ||
                                                      commentsProvider
                                                              .session !=
                                                          session) {
                                                    return;
                                                  }
                                                  ProfilePackageMutationTracker
                                                      .postUpdated(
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
                                                  if (!mounted ||
                                                      commentsProvider
                                                              .session !=
                                                          session) {
                                                    return;
                                                  }
                                                  messenger.showKubusSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        l10n.commentDeleteFailedToast,
                                                      ),
                                                      backgroundColor:
                                                          scheme.errorContainer,
                                                    ),
                                                  );
                                                } finally {
                                                  _deleteInFlightCommentIds
                                                      .remove(
                                                    c.id,
                                                  );
                                                }
                                              }

                                              Widget buildComment(
                                                Comment c, {
                                                required int depth,
                                              }) {
                                                final canEditDelete =
                                                    canModify(c);
                                                return CommunityCommentRow(
                                                  comment: c,
                                                  isReply: depth > 0,
                                                  familyGlyphs: true,
                                                  timeLabel:
                                                      _timeAgo(c.timestamp),
                                                  onOpenAuthor: () =>
                                                      openProfileIdentity(
                                                    context,
                                                    c.authorIdentityData,
                                                  ),
                                                  onShowHistory: (c.isEdited &&
                                                          c.originalContent !=
                                                              null)
                                                      ? () => showHistory(c)
                                                      : null,
                                                  onToggleLike: () async {
                                                    final messenger =
                                                        ScaffoldMessenger.of(
                                                            context);
                                                    try {
                                                      await context
                                                          .read<
                                                              CommunityInteractionsProvider>()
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
                                                      messenger
                                                          .showKubusSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            l10n.postDetailUpdateCommentLikeFailedToast,
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  },
                                                  onShowLikes: () =>
                                                      _showCommentLikes(c.id),
                                                  onReply: () {
                                                    setState(() {
                                                      _replyToCommentId = c.id;
                                                      _replyToAuthorName =
                                                          c.authorName;
                                                    });
                                                    _commentController.text =
                                                        '@${c.authorName} ';
                                                    _commentController
                                                            .selection =
                                                        TextSelection
                                                            .fromPosition(
                                                      TextPosition(
                                                        offset:
                                                            _commentController
                                                                .text.length,
                                                      ),
                                                    );
                                                    FocusScope.of(
                                                      context,
                                                    ).requestFocus(
                                                        _commentFocusNode);
                                                  },
                                                  onEdit: canEditDelete
                                                      ? () => promptEdit(c)
                                                      : null,
                                                  onDelete: canEditDelete
                                                      ? () => promptDelete(c)
                                                      : null,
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
                                                          !commentsProvider
                                                              .hasLoadedComments(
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

                                              if (error != null &&
                                                  comments.isEmpty) {
                                                return Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: KubusSpacing.sm,
                                                  ),
                                                  child: HomeMessage(
                                                    l10n.commonDidNotLoad,
                                                    action: HomeLink(
                                                      l10n.commonRetry,
                                                      () => unawaited(
                                                        commentsProvider
                                                            .loadComments(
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
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: 8.0,
                                                  ),
                                                  child: EmptyStateCard(
                                                    icon: Icons
                                                        .comment_bank_outlined,
                                                    title: l10n
                                                        .postDetailNoCommentsTitle,
                                                    description: l10n
                                                        .postDetailNoCommentsDescription,
                                                  ),
                                                );
                                              }

                                              return Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  if (error != null)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                        bottom: KubusSpacing.sm,
                                                      ),
                                                      child: HomeMessage(
                                                        l10n.commonDidNotLoad,
                                                        action: HomeLink(
                                                          l10n.commonRetry,
                                                          () => unawaited(
                                                            commentsProvider
                                                                .loadComments(
                                                              post.id,
                                                              force: true,
                                                            ),
                                                          ),
                                                          start: true,
                                                        ),
                                                      ),
                                                    ),
                                                  for (final c in comments) ...[
                                                    ...buildCommentTree(c,
                                                        depth: 0),
                                                  ],
                                                ],
                                              );
                                            },
                                          ),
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
    final post = _post;
    final requestedId = (widget.postId ?? '').trim();
    final isExactLoadedPost = !_loading &&
        _error == null &&
        post != null &&
        (requestedId.isEmpty || post.id == requestedId);
    if (!isExactLoadedPost && requestedId.isEmpty) return content;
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
              child: content,
            )
          : content,
    );
  }
}
