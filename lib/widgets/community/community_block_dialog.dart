import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../../providers/profile_provider.dart';
import '../../services/block_list_service.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_account_watch.dart';
import '../glass_components.dart';
import '../kubus_snackbar.dart';

/// The profile confirmation, shared with the post menu. The target is a wallet
/// or an account UUID, never a profile row id or a display name.
Future<bool> confirmCommunityBlock(
  BuildContext context, {
  required String name,
  required String targetId,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final owner = context.read<CommunityInteractionsProvider?>();
  final fence = owner == null ? null : CommunitySessionFence(owner);
  final messenger = ScaffoldMessenger.of(context);
  final signedIn = context.read<ProfileProvider?>()?.isSignedIn ?? false;
  final confirmed = await showKubusDialog<bool>(
    context: context,
    builder: (dialogContext) => KubusAlertDialog(
      size: KubusDialogSize.compact,
      title: Text(l10n.userProfileBlockDialogTitle(name),
          style: KubusTextStyles.sectionTitle),
      content: Text(
          signedIn
              ? l10n.userProfileBlockDialogAccountDescription
              : l10n.userProfileBlockDialogDescription,
          style: KubusFamilyType.of(dialogContext).body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.commonCancel),
        ),
        ElevatedButton(
          style: kubusDestructiveStyle(dialogContext),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.userProfileBlockButtonLabel),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted || fence?.isCurrent == false) {
    return false;
  }
  if (targetId.trim().isEmpty) {
    messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.userProfileUnableToBlockToast)));
    return false;
  }
  try {
    await BlockListService().blockWallet(targetId);
  } catch (_) {
    if (context.mounted && fence?.isCurrent != false) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.userProfileBlockFailedToast)));
    }
    return false;
  }
  if (!context.mounted || fence?.isCurrent == false) return false;
  messenger.showKubusSnackBar(
    SnackBar(
      content: Text(l10n.userProfileBlockedToast(name)),
      action: SnackBarAction(
        label: l10n.commonUndo,
        onPressed: () async {
          if (fence?.isCurrent == false) return;
          try {
            await BlockListService().unblockWallet(targetId);
          } catch (_) {
            if (context.mounted && fence?.isCurrent != false) {
              messenger.showKubusSnackBar(
                SnackBar(content: Text(l10n.commonActionFailedToast)),
              );
            }
          }
        },
      ),
    ),
  );
  return true;
}

/// Takes a block back, from a profile or from the list in Settings, and says
/// what came of it. The page may be gone by then, the account must not be.
Future<void> unblockCommunityPerson(
  BuildContext context, {
  required String name,
  required String targetId,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final stillSame = kubusSameAccount(context);
  var lifted = true;
  try {
    if (!await BlockListService().unblockWallet(targetId)) return;
  } catch (_) {
    lifted = false;
  }
  if (!stillSame() || !messenger.mounted) return;
  messenger.showKubusSnackBar(SnackBar(
    content: Text(lifted
        ? l10n.settingsBlockedPeopleUnblocked(name)
        : l10n.commonActionFailedToast),
  ));
}
