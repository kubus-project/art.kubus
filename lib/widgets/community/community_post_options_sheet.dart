import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../common/kubus_sheet.dart';
import '../home/home_parts.dart';
import 'community_block_dialog.dart';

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
  final l10n = AppLocalizations.of(context)!;
  final fence =
      CommunitySessionFence(context.read<CommunityInteractionsProvider>());
  var selectionMade = false;

  final action = await showKubusSheet<CommunityPostOptionsAction>(
    context: context,
    title: l10n.profileMoreOptionsTitle,
    builder: (sheetContext) {
      Widget option(
        String label,
        CommunityPostOptionsAction action, {
        bool destructive = false,
      }) =>
          HomeLink(
            label,
            () {
              if (selectionMade) return;
              selectionMade = true;
              Navigator.pop(sheetContext, action);
            },
            start: true,
            destructive: destructive,
          );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: isOwner
            ? [
                option(l10n.commonEdit, CommunityPostOptionsAction.edit),
                option(l10n.commonDelete, CommunityPostOptionsAction.delete,
                    destructive: true),
              ]
            : [
                option(l10n.postDetailMoreOptionsReportAction,
                    CommunityPostOptionsAction.report,
                    destructive: true),
                option(l10n.userProfileMoreOptionsBlockUser,
                    CommunityPostOptionsAction.block,
                    destructive: true),
              ],
      );
    },
  );
  if (!context.mounted || !fence.isCurrent) return null;
  if (action != CommunityPostOptionsAction.block) return action;
  final blocked = await confirmCommunityBlock(context,
      name: post.authorName,
      targetId: post.authorWallet ?? post.authorUserId ?? '');
  return blocked && fence.isCurrent ? action : null;
}
