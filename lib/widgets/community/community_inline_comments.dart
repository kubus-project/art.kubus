import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/community_comments_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/profile_identity_navigation.dart';
import '../common/kubus_family_brand.dart';
import '../forms/kubus_form.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_icon.dart';
import '../kubus_snackbar.dart';
import '../inline_loading.dart';
import '../profile_identity_summary.dart';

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
              allowFabricatedFallback: true,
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
