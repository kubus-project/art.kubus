import 'package:flutter/material.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_family_brand.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../profile_identity_summary.dart';
import '../common/kubus_stock_icon.dart';
import '../common/kubus_tap_area.dart';
import '../common/kubus_sheet.dart';

/// One comment in a discussion thread (PRODUCT v5).
///
/// Conversational, not a record: author, time, text, then a quiet action
/// line. Replies are marked by a short structural rule and a fixed offset
/// instead of cumulative indentation, so deep threads stay readable at
/// 320 px. Like exposes toggle state; the likes count (when it opens a list)
/// and Reply are ordinary buttons; every control has a 44 px hit area.
class CommunityCommentRow extends StatelessWidget {
  const CommunityCommentRow({
    super.key,
    required this.comment,
    required this.isReply,
    required this.timeLabel,
    this.onOpenAuthor,
    this.onShowHistory,
    this.onToggleLike,
    this.onShowLikes,
    this.onReply,
    this.onEdit,
    this.onDelete,
    this.familyGlyphs = false,
    this.flat = false,
  });

  final Comment comment;
  final bool isReply;
  final String timeLabel;
  final VoidCallback? onOpenAuthor;
  final VoidCallback? onShowHistory;
  final VoidCallback? onToggleLike;
  final VoidCallback? onShowLikes;
  final VoidCallback? onReply;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool familyGlyphs;

  /// Name left, time right and the words under them, with no portrait: a full
  /// width row in a narrow column.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final textTheme = Theme.of(context).textTheme;
    final metaStyle = KubusTypography.content(
      fontSize: 15,
      color: roles.foregroundMuted,
    );
    final hasHistoryControl = comment.isEdited &&
        comment.originalContent != null &&
        onShowHistory != null;
    final historyLink = hasHistoryControl
        ? MergeSemantics(
            child: Semantics(
              label: l10n.commentHistoryTitle,
              button: true,
              onTap: onShowHistory,
              child: InkWell(
                onTap: onShowHistory,
                child: ExcludeSemantics(
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    child: Center(
                      child: Text(
                        l10n.commonEditedTag,
                        style: KubusFamilyType.of(context).link.copyWith(
                              decoration: TextDecoration.underline,
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        : null;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (flat) ...[
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: InkWell(
                    onTap: onOpenAuthor,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Align(
                        widthFactor: 1,
                        heightFactor: 1,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          comment.authorName,
                          style: textTheme.bodyMedium?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: roles.foreground,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: KubusSpace.s13),
              if (historyLink != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$timeLabel  ·', style: metaStyle),
                    historyLink,
                  ],
                )
              else
                Text(
                  comment.isEdited
                      ? '$timeLabel  ·  ${l10n.commonEditedTag}'
                      : timeLabel,
                  style: metaStyle,
                ),
            ] else
              Expanded(
                child: ProfileIdentitySummary(
                  identity: comment.authorIdentityData,
                  avatarRadius: isReply ? 12 : 16,
                  allowFabricatedFallback: true,
                  fetchMissingAvatar: false,
                  onTap: onOpenAuthor,
                  titleStyle: textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: roles.foreground,
                  ),
                  subtitleStyle: metaStyle,
                  wrapTitle: true,
                  titleSuffix: historyLink == null
                      ? Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: timeLabel),
                              if (comment.isEdited)
                                TextSpan(text: '  ·  ${l10n.commonEditedTag}'),
                            ],
                          ),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: metaStyle,
                        )
                      : Text('$timeLabel  ·', style: metaStyle),
                  titleSuffixControl: historyLink,
                  minTapHeight: 44,
                ),
              ),
            if (onEdit != null || onDelete != null)
              IconButton(
                tooltip: l10n.commonMore,
                icon: familyGlyphs
                    ? KubusIcon(
                        KubusGlyph.more,
                        size: 24,
                        color: roles.foregroundMuted,
                      )
                    : KubusStockIcon(Icons.more_horiz,
                        color: roles.foregroundMuted),
                style: IconButton.styleFrom(
                  shape: const RoundedRectangleBorder(),
                ),
                onPressed: () async {
                  final action = await showKubusSheet<String>(
                    context: context,
                    title: comment.authorName,
                    tapBesideCloses: true,
                    builder: (sheetContext) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (onEdit != null)
                          KubusOptionRow(
                            label: l10n.commonEdit,
                            onTap: () => Navigator.of(sheetContext).pop('edit'),
                          ),
                        if (onDelete != null)
                          KubusOptionRow(
                            label: l10n.commonDelete,
                            destructive: true,
                            onTap: () =>
                                Navigator.of(sheetContext).pop('delete'),
                          ),
                      ],
                    ),
                  );
                  if (!context.mounted) return;
                  if (action == 'edit') onEdit?.call();
                  if (action == 'delete') onDelete?.call();
                },
              ),
          ],
        ),
        Padding(
          padding: EdgeInsets.only(left: flat ? 0 : (isReply ? 36 : 44)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!flat) const SizedBox(height: KubusSpace.s8),
              KubusTapArea(
                behavior: HitTestBehavior.opaque,
                onTap: onShowHistory,
                child: KubusFamilyBrandText(
                  comment.content,
                  style: KubusTypography.content(
                    fontSize: 15,
                    color: roles.foreground,
                    height: 1.4,
                  ),
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _CommentAction(
                    icon: familyGlyphs
                        ? null
                        : comment.isLiked
                            ? Icons.favorite
                            : Icons.favorite_border,
                    glyph:
                        familyGlyphs ? KubusGlyph.heart(comment.isLiked) : null,
                    iconColor: comment.isLiked
                        ? roles.likeAction
                        : roles.foregroundMuted,
                    label: l10n.communityPostActionLike,
                    toggled: comment.isLiked,
                    onTap: onToggleLike,
                  ),
                  if (comment.likeCount > 0)
                    _CommentAction(
                      label: l10n.communityPostLikesCount(comment.likeCount),
                      onTap: onShowLikes,
                    ),
                  if (onReply != null)
                    _CommentAction(label: l10n.commonReply, onTap: onReply),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    if (!isReply) {
      return Padding(
        padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
        child: body,
      );
    }
    // A reply keeps one fixed offset and a short structural rule, however
    // deep the thread goes.
    return Padding(
      padding:
          const EdgeInsets.only(left: KubusSpacing.md, bottom: KubusSpacing.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: roles.rule, width: 2),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: KubusSpacing.sm + 4),
          child: body,
        ),
      ),
    );
  }
}

class _CommentAction extends StatelessWidget {
  const _CommentAction({
    required this.label,
    this.icon,
    this.glyph,
    this.iconColor,
    this.toggled,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final KubusGlyph? glyph;
  final Color? iconColor;
  final bool? toggled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final textStyle = KubusTypography.content(
      fontSize: 15,
      color: roles.foregroundMuted,
      fontWeight: FontWeight.w600,
    );
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      toggled: toggled,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(KubusRadius.control),
          focusColor: roles.focus.withValues(alpha: 0.16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (glyph != null)
                    KubusIcon(glyph!, size: 20, color: iconColor)
                  else if (icon != null)
                    KubusStockIcon(icon, size: 18, color: iconColor)
                  else
                    Text(label, style: textStyle),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
