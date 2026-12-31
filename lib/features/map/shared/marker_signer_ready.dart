import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/place_navigation.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/wallet_provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/navigation/kubus_place.dart';

/// Establishes the wallet-signed backend session before a marker form opens
/// or submits. [isAccountCurrent] lets a multi-step caller keep the account
/// identity it captured before its first await; [editing] words a missing
/// wallet for a place that already stands. [messenger] says a failure on the
/// form's own sheet, which covers the page below it.
Future<bool> ensureMarkerSignerReady(
  BuildContext context, {
  bool Function()? isAccountCurrent,
  bool editing = false,
  VoidCallback? onRetry,
  ScaffoldMessengerState? messenger,
}) async {
  if (!context.mounted) return false;
  final sameAccount = kubusSameAccount(context);
  bool flowIsCurrent() =>
      context.mounted && sameAccount() && (isAccountCurrent?.call() ?? true);

  if (!flowIsCurrent()) return false;
  final wallet = context.read<WalletProvider>();
  final walletAddress = (wallet.currentWalletAddress ?? '').trim();
  final notices = messenger ?? ScaffoldMessenger.maybeOf(context);
  final l10n = AppLocalizations.of(context)!;

  // Trying again helps nobody without a wallet here: the way out is the wallet
  // page. An edited place keeps its form, so it only says what is missing.
  // A wallet that is here but not linked goes to the link step instead.
  SnackBarAction? walletAction(String label, {bool toLinkStep = false}) =>
      editing || messenger != null
          ? null
          : SnackBarAction(
              label: label,
              onPressed: () {
                if (!flowIsCurrent()) return;
                unawaited(toLinkStep
                    ? const ContextualAuthGate().ensureAuthenticated(
                        context,
                        actionLabel: label,
                        returnRoute: '/map',
                        requirements: ProtectedActionRequirements.wallet,
                      )
                    : openKubusPlace(context, KubusPlace.wallet));
              },
            );

  void showFailure(String message, KubusSnackBarTone tone,
      {SnackBarAction? action}) {
    if (!flowIsCurrent()) return;
    notices?.showKubusSnackBar(
      SnackBar(
        content: Text(message),
        action: action ??
            (onRetry == null
                ? null
                : SnackBarAction(
                    label: l10n.commonRetry,
                    onPressed: onRetry,
                  )),
      ),
      tone: tone,
      overMap: true,
    );
  }

  if (!wallet.hasWalletIdentity || walletAddress.isEmpty) {
    showFailure(
        editing
            ? l10n.mapMarkerEditWalletRequired
            : l10n.mapMarkerCreateWalletRequired,
        KubusSnackBarTone.warning,
        action: walletAction(l10n.walletPromptSetUpAction));
    return false;
  }
  // Null when it cannot be known now: the signature itself asks again.
  final own = wallet.canTransact ? await wallet.readAccountWallet() : null;
  if (!flowIsCurrent()) return false;
  if (own == '') {
    showFailure(
      editing
          ? l10n.mapMarkerEditWalletRequired
          : l10n.mapMarkerCreateWalletRequired,
      KubusSnackBarTone.warning,
      action: walletAction(l10n.walletPromptSetUpAction, toLinkStep: true),
    );
    return false;
  }
  if (!wallet.canTransact ||
      (own != null && !WalletUtils.equals(own, walletAddress))) {
    showFailure(
        editing ? l10n.mapMarkerEditWalletNotHere : l10n.mapMarkerWalletNotHere,
        KubusSnackBarTone.warning,
        action: walletAction(l10n.walletHomeRestoreWalletAction));
    return false;
  }

  final expectedAuthEpoch = BackendApiService().authSessionEpoch;
  var signed = false;
  try {
    signed = await wallet.ensureBackendSessionForActiveSigner(
      walletAddress: walletAddress,
      expectedAuthEpoch: expectedAuthEpoch,
    );
  } catch (_) {
    signed = false;
  }

  if (!flowIsCurrent()) return false;
  final activeWallet = (wallet.currentWalletAddress ?? '').trim();
  if (!signed || activeWallet != walletAddress) {
    showFailure(l10n.mapMarkerSignNotConfirmed, KubusSnackBarTone.error);
    return false;
  }
  return true;
}
