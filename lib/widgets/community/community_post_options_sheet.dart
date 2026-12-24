import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../../utils/design_tokens.dart';
import '../common/kubus_glass_icon_button.dart';
import '../common/kubus_screen_header.dart';
import '../glass_components.dart';
import 'community_block_dialog.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/common/kubus_account_watch.dart';

/// Shared post "more" options sheet.
///
/// - If [isOwner] is false: shows Report and Block. Block is returned only
///   after the profile confirmation and local write succeed.
/// - If [isOwner] is true: shows "Edit" and "Delete".
enum CommunityPostOptionsAction {
  report,
  block,
  edit,
  delete,
}

Future<CommunityPostOptionsAction?> showCommunityPostOptionsSheet({
  required BuildContext context,
  required CommunityPost post,
  required bool isOwner,
}) async {
  final theme = Theme.of(context);
  final l10n = AppLocalizations.of(context);
  final fence =
      CommunitySessionFence(context.read<CommunityInteractionsProvider>());
  bool selectionMade = false;

  Widget optionTile({
    required BuildContext sheetContext,
    required IconData icon,
    required String label,
    required CommunityPostOptionsAction action,
    Color? iconColor,
    Color? textColor,
  }) {
    final effectiveIconColor = iconColor ?? theme.colorScheme.onSurface;
    final effectiveTextColor = textColor ?? theme.colorScheme.onSurface;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: effectiveIconColor),
      title: Text(
        label,
        style: KubusTypography.textTheme.bodyLarge?.copyWith(
          color: effectiveTextColor,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: () {
        if (selectionMade) return;
        selectionMade = true;
        Navigator.pop(sheetContext, action);
      },
    );
  }

  final action = await showAccountModalBottomSheet<CommunityPostOptionsAction>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => BackdropGlassSheet(
      showBorder: false,
      padding: EdgeInsets.zero,
      backgroundColor: theme.colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusSheetHeader(
            title: l10n?.profileMoreOptionsTitle ?? 'Options',
            trailing: KubusGlassIconButton(
              icon: Icons.close,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: () => Navigator.pop(sheetContext),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              KubusSpacing.lg,
              KubusSpacing.none,
              KubusSpacing.lg,
              KubusSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isOwner) ...[
                  optionTile(
                    sheetContext: sheetContext,
                    icon: Icons.report,
                    label: l10n?.postDetailMoreOptionsReportAction ?? 'Report',
                    action: CommunityPostOptionsAction.report,
                  ),
                  if (l10n != null)
                    optionTile(
                      sheetContext: sheetContext,
                      icon: Icons.block,
                      label: l10n.userProfileMoreOptionsBlockUser,
                      action: CommunityPostOptionsAction.block,
                    ),
                ] else ...[
                  optionTile(
                    sheetContext: sheetContext,
                    icon: Icons.edit_outlined,
                    label: l10n?.commonEdit ?? 'Edit',
                    action: CommunityPostOptionsAction.edit,
                  ),
                  optionTile(
                    sheetContext: sheetContext,
                    icon: Icons.delete_outline,
                    iconColor: KubusColorRoles.of(context).destructive,
                    textColor: KubusColorRoles.of(context).destructive,
                    label: l10n?.commonDelete ?? 'Delete',
                    action: CommunityPostOptionsAction.delete,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || !fence.isCurrent) return null;
  if (action != CommunityPostOptionsAction.block) return action;
  final blocked = await confirmCommunityBlock(context,
      name: post.authorName,
      targetId: post.authorWallet ?? post.authorUserId ?? '');
  return blocked && fence.isCurrent ? action : null;
}
