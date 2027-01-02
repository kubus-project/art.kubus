import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../community/community_reply_draft.dart';
import '../../core/record_page_memory.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/community_comments_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/profile_identity_navigation.dart';
import '../common/kubus_family_brand.dart';
import '../forms/kubus_form.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_icon.dart';
import '../kubus_snackbar.dart';
import '../inline_loading.dart';
import '../profile_identity_summary.dart';

/// Says on a record's page that its comment did not go out. [failed] are the
/// page's words for an ordinary failure.
void presentUnsaidCommentFailure(
  BuildContext context,
  RecordPageMemory memory, {
  required bool Function() current,
  required String Function(AppLocalizations l10n) failed,
}) =>
    memory.presentUnsaidFailure(current, (failure) {
      final l10n = AppLocalizations.of(context);
      if (l10n == null) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            failure == RecordPageUnsaidFailure.unconfirmed
                ? l10n.postDetailCommentSendUnconfirmed
                : failed(l10n),
          ),
        ),
      );
    });

/// The comments opened inside a post of a Feed, on the phone and on the wide
/// window. The page owns the words being written, the reply target and the
/// sending; this draws the thread and its field.
class CommunityInlineComments extends StatelessWidget {
  const CommunityInlineComments({
    super.key,
    required this.post,
    required this.controller,
    required this.replyTargetId,
    required this.onSubmit,
    required this.onReply,
    required this.onCancelReply,
    required this.onLikeChanged,
  });

  final CommunityPost post;
  final TextEditingController controller;
  final String? replyTargetId;
  final VoidCallback onSubmit;
  final ValueChanged<Comment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onLikeChanged;

  static CommunityInlineComments forPost(
    BuildContext context,
    CommunityPost post, {
    required String sourceScreen,
    required TextEditingController controller,
    required String? Function() replyId,
    required ValueChanged<String?> setReplyId,
    required VoidCallback onToggle,
    required bool Function() isCurrent,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final replyTargetId = replyId();

    Future<void> submitInlineComment() async {
      final commentsProvider = context.read<CommunityCommentsProvider>();
      final session = commentsProvider.session;
      final text = controller.text.trim();
      if (text.isEmpty) return;
      final parentId = replyId();
      final parent = parentId == null
          ? null
          : commentsProvider.commentById(post.id, parentId);
      final hub = context.read<CommunityHubProvider>();
      bool current() =>
          context.mounted && commentsProvider.session == session && isCurrent();
      final authenticated =
          await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.commonComments.toLowerCase(),
        returnRoute: '/p/${Uri.encodeComponent(post.id)}',
        actionType: PendingActionType.comment,
        targetType: PendingActionTargetType.post,
        targetId: post.id,
        draftText: text,
        replyToCommentId: parentId,
        replyToAuthorName: parent?.authorName,
        sourceScreen: sourceScreen,
        onAuthJourneyStarted: () {
          if (!current()) return;
          hub.rememberCommentDraftForAuth(
            post.id,
            text,
            replyToCommentId: parentId,
            replyToAuthorName: parent?.authorName,
          );
        },
      );
      if (!authenticated || !context.mounted || !current()) return;
      final messenger = ScaffoldMessenger.of(context);
      try {
        await commentsProvider.addComment(
          postId: post.id,
          content: text,
          parentCommentId:
              parentId != null && parentId.isNotEmpty ? parentId : null,
        );
        if (!context.mounted || !current()) return;
        post.commentCount = commentsProvider.displayCountForPost(
          post.id,
          knownCount: post.commentCount,
        );
        ProfilePackageMutationTracker.postUpdated(post: post);
        context.read<CommunityHubProvider>().takeCommentDraftForAuth(post.id);
        if (controller.text.trim() != text || replyId() != parentId) return;
        controller.clear();
        setReplyId(null);
        onToggle();
      } on CommentWriteCancelled {
        return;
      } catch (e) {
        if (kDebugMode) {
          final screen = sourceScreen == 'desktop_community_feed'
              ? 'DesktopCommunityScreen'
              : 'CommunityScreen';
          debugPrint('$screen: inline comment failed: $e');
        }
        if (!current()) return;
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

    return CommunityInlineComments(
      post: post,
      controller: controller,
      replyTargetId: replyTargetId,
      onSubmit: submitInlineComment,
      onReply: (comment) {
        final previousId = replyId();
        final previous = previousId == null
            ? null
            : context
                .read<CommunityCommentsProvider>()
                .commentById(post.id, previousId);
        final nextText = communityReplyDraftText(
          currentText: controller.text,
          previousMention: previous == null ? null : '@${previous.authorName} ',
          nextMention: '@${comment.authorName} ',
        );
        setReplyId(comment.id);
        controller.text = nextText;
        controller.selection = TextSelection.collapsed(
          offset: controller.text.length,
        );
        onToggle();
      },
      onCancelReply: () {
        setReplyId(null);
        controller.clear();
        onToggle();
      },
      onLikeChanged: onToggle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const squareStyle = ButtonStyle(
      shape: WidgetStatePropertyAll(RoundedRectangleBorder()),
    );
    // The comments open inside a flat post, so they are drawn like it: plain
    // rows on the ground, square avatars, no glass, box, radius or rule, and
    // every control a 48 px target.
    final roles = KubusColorRoles.of(context);
    TextStyle lineStyle(Color color, {FontWeight weight = FontWeight.w400}) =>
        KubusTypography.content(
          fontSize: 15,
          fontWeight: weight,
          height: 1.4,
          color: color,
        );
    Widget buildComment(Comment comment, {required int depth}) {
      final isReply = depth > 0;
      final leftInset = (depth * 21.0).clamp(0.0, 42.0);
      return Padding(
        key: ValueKey<String>('inline_comment_${comment.id}'),
        padding: EdgeInsets.only(left: leftInset, bottom: KubusSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileIdentitySummary(
              identity: comment.authorIdentityData,
              avatarRadius: isReply ? 12 : 14,
              fetchMissingAvatar: false,
              // Avatars are squares (contract 12).
              cornerRadiusFactor: 0,
              minTapHeight: 48,
              onTap: () =>
                  openProfileIdentity(context, comment.authorIdentityData),
              titleStyle: lineStyle(roles.foreground, weight: FontWeight.w800),
              subtitleStyle: lineStyle(roles.foregroundMuted),
              wrapTitle: true,
              titleSuffix: Text(
                [
                  KubusDateFormat.relative(l10n, comment.timestamp),
                  if (comment.isEdited) l10n.commonEditedTag,
                ].join('  ·  '),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: lineStyle(roles.foregroundMuted),
              ),
            ),
            const SizedBox(height: KubusSpacing.xxs),
            // Its own node, so the words follow their author.
            Semantics(
              container: true,
              child: KubusFamilyBrandText(
                comment.content,
                style: lineStyle(roles.foreground),
              ),
            ),
            Row(
              children: [
                Tooltip(
                  message: comment.isLiked
                      ? l10n.commentUnlikeTooltip
                      : l10n.commentLikeTooltip,
                  // The button below says what it is, its count and its state.
                  excludeFromSemantics: true,
                  child: KubusFlatTap(
                    inkKey: ValueKey<String>(
                      'inline_comment_like_${comment.id}',
                    ),
                    semanticLabel: [
                      l10n.communityPostActionLike,
                      if (comment.likeCount > 0)
                        l10n.communityPostLikesCount(comment.likeCount),
                    ].join(', '),
                    toggled: comment.isLiked,
                    onTap: () async {
                      final interactions =
                          context.read<CommunityInteractionsProvider>();
                      final fence = CommunitySessionFence(interactions);
                      final authenticated =
                          await const ContextualAuthGate().ensureAuthenticated(
                        context,
                        actionLabel: l10n.workSignInForLike,
                        returnRoute: '/p/${Uri.encodeComponent(post.id)}',
                      );
                      if (!authenticated ||
                          !context.mounted ||
                          !fence.isCurrent) {
                        return;
                      }
                      try {
                        await interactions.toggleCommentLike(
                          postId: post.id,
                          comment: comment,
                        );
                        if (context.mounted && fence.isCurrent) onLikeChanged();
                      } catch (_) {
                        if (!context.mounted || !fence.isCurrent) return;
                        ScaffoldMessenger.of(context).showKubusSnackBar(
                          SnackBar(
                            content: Text(
                              l10n.postDetailUpdateCommentLikeFailedToast,
                            ),
                          ),
                        );
                      }
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(right: KubusSpacing.sm),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // On the comment's own left edge.
                            KubusIcon(
                              KubusGlyph.heart(comment.isLiked),
                              size: 20,
                              color: comment.isLiked
                                  ? roles.likeAction
                                  : roles.foreground,
                            ),
                            // No count until there is one, as on a post.
                            if (comment.likeCount > 0) ...[
                              const SizedBox(width: KubusSpacing.sm),
                              Text(
                                '${comment.likeCount}',
                                style: lineStyle(
                                  roles.foreground,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                KubusFlatLink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpacing.sm,
                  ),
                  onPressed: () {
                    onReply(comment);
                  },
                  label: l10n.commonReply,
                ),
              ],
            ),
          ],
        ),
      );
    }

    List<Widget> buildTree(Comment comment, {required int depth}) {
      return <Widget>[
        buildComment(comment, depth: depth),
        for (final reply in comment.replies)
          ...buildTree(reply, depth: depth + 1),
      ];
    }

    return Consumer<CommunityCommentsProvider>(
      builder: (context, commentsProvider, _) {
        final comments = commentsProvider.visibleThread(post.id);
        final loading = commentsProvider.isLoading(post.id);
        final error = commentsProvider.errorForPost(post.id);
        final replyTarget = replyTargetId;

        return Column(
          key: ValueKey<String>('inline_comments_${post.id}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Space, not a rule, sets the comments apart from the post.
            const SizedBox(height: KubusSpacing.sm),
            if (comments.isEmpty &&
                (loading ||
                    (error == null &&
                        !commentsProvider.hasLoadedComments(post.id))))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.md),
                child: Center(
                  child: InlineLoading.square(
                    key: const ValueKey<String>('inline_comments_loading'),
                    size: 40,
                    tileSize: 6,
                    color: roles.active,
                    semanticLabel: l10n.commonLoading,
                  ),
                ),
              )
            else if (error != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    l10n.commonDidNotLoad,
                    style: lineStyle(roles.foreground),
                  ),
                ),
              ),
              KubusFlatLink(
                label: l10n.commonRetry,
                onPressed: () =>
                    commentsProvider.loadComments(post.id, force: true),
              ),
            ] else if (comments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                child: Semantics(
                  container: true,
                  child: Text(
                    l10n.postDetailNoCommentsDescription,
                    style: lineStyle(roles.foregroundMuted),
                  ),
                ),
              ),
            if (comments.isNotEmpty)
              ...comments.expand((comment) => buildTree(comment, depth: 0)),
            if (replyTarget != null) ...[
              const SizedBox(height: KubusSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      container: true,
                      child: Text(
                        l10n.communityReplyingToCommentLabel,
                        style: lineStyle(roles.foregroundMuted),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.commonCancel,
                    padding: EdgeInsets.zero,
                    alignment: AlignmentDirectional.centerEnd,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    style: squareStyle,
                    onPressed: () {
                      onCancelReply();
                    },
                    icon: KubusIcon(
                      KubusGlyph.close,
                      size: 20,
                      color: roles.foreground,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: KubusSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: KubusFlatFieldNode(
                    controller: controller,
                    name: l10n.postDetailWriteCommentHint,
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onSubmit(),
                      style: kubusFlatFieldTextStyle(context),
                      cursorColor: roles.focus,
                      // The family's flat field, as the Feed's search.
                      decoration: kubusFlatFieldDecoration(
                        context,
                        hintText: l10n.postDetailWriteCommentHint,
                      ),
                    ),
                  ),
                ),
                // No gap: the icon stands at the far end of its target.
                IconButton(
                  tooltip: l10n.commonSend,
                  onPressed: onSubmit,
                  padding: EdgeInsets.zero,
                  alignment: AlignmentDirectional.centerEnd,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  style: squareStyle,
                  icon: KubusIcon(KubusGlyph.send, color: roles.active),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
