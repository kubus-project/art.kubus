import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../common/kubus_sheet.dart';

enum CommunityRepostChoice { quick, withComment, undo }

/// Shared repost entry flow for feeds, groups and the post detail page.
/// The caller supplies the existing post actions; this owns the one choice
/// sheet and its dispatch, including undo-only menus.
Future<CommunityRepostChoice?> showCommunityRepostFlow(
  BuildContext context, {
  required FutureOr<void> Function() onQuickRepost,
  required FutureOr<void> Function() onWriteRepost,
  FutureOr<void> Function()? onUndo,
  bool undoOnly = false,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final choice = await showKubusSheet<CommunityRepostChoice>(
    context: context,
    title: l10n.communityRepostButtonLabel,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: undoOnly
          ? [
              KubusOptionRow(
                label: l10n.communityUnrepostAction,
                destructive: true,
                onTap: () =>
                    Navigator.of(sheetContext).pop(CommunityRepostChoice.undo),
              ),
            ]
          : [
              KubusOptionRow(
                label: l10n.communityQuickRepostAction,
                onTap: () =>
                    Navigator.of(sheetContext).pop(CommunityRepostChoice.quick),
              ),
              KubusOptionRow(
                label: l10n.communityRepostWithCommentAction,
                onTap: () => Navigator.of(sheetContext)
                    .pop(CommunityRepostChoice.withComment),
              ),
            ],
    ),
  );
  switch (choice) {
    case CommunityRepostChoice.quick:
      await onQuickRepost();
      break;
    case CommunityRepostChoice.withComment:
      await onWriteRepost();
      break;
    case CommunityRepostChoice.undo:
      await onUndo?.call();
      break;
    case null:
      break;
  }
  return choice;
}
