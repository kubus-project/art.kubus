import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/saved_items_provider.dart';
import '../services/contextual_auth_gate.dart';
import '../widgets/kubus_snackbar.dart';

/// Toggles one public institution through the shared saved-items path.
///
/// The account-only gate is the same one used by artwork and event saves. A
/// guest never reaches the provider mutation; after authentication the saved
/// action is offered as an explicit continuation.
Future<bool> toggleInstitutionSavedWithAuth(
  BuildContext context, {
  required String institutionId,
  required String title,
  String? subtitle,
  String? imageUrl,
  required String returnRoute,
  required String sourceScreen,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final shouldSave =
      !context.read<SavedItemsProvider>().isInstitutionSaved(institutionId);
  final authenticated = await const ContextualAuthGate().ensureAuthenticated(
    context,
    actionLabel: l10n.commonSave.toLowerCase(),
    returnRoute: returnRoute,
    actionType: PendingActionType.save,
    targetType: PendingActionTargetType.institution,
    targetId: institutionId,
    targetLabel: title,
    targetSubtitle: subtitle,
    targetImageUrl: imageUrl,
    sourceScreen: sourceScreen,
  );
  if (!authenticated || !context.mounted) return false;

  try {
    await context.read<SavedItemsProvider>().setInstitutionSaved(
          institutionId,
          shouldSave,
          title: title,
          subtitle: subtitle,
          imageUrl: imageUrl,
        );
    return true;
  } catch (_) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(
      context,
    ).showKubusSnackBar(SnackBar(content: Text(l10n.commonActionFailedToast)));
    return false;
  }
}
