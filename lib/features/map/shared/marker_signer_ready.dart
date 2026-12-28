import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/wallet_provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/kubus_snackbar.dart';

/// Establishes the wallet-signed backend session before a marker form opens
/// or submits. [isAccountCurrent] lets a multi-step caller keep the account
/// identity it captured before its first await; [editing] words a missing
/// wallet for a place that already stands.
Future<bool> ensureMarkerSignerReady(
  BuildContext context, {
  bool Function()? isAccountCurrent,
  bool editing = false,
  VoidCallback? onRetry,
}) async {
  if (!context.mounted) return false;
  final sameAccount = kubusSameAccount(context);
  bool flowIsCurrent() =>
      context.mounted && sameAccount() && (isAccountCurrent?.call() ?? true);

  if (!flowIsCurrent()) return false;
  final wallet = context.read<WalletProvider>();
  final walletAddress = (wallet.currentWalletAddress ?? '').trim();
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = AppLocalizations.of(context)!;

  void showFailure(String message, KubusSnackBarTone tone) {
    if (!flowIsCurrent()) return;
    messenger?.showKubusSnackBar(
      SnackBar(
        content: Text(message),
        action: onRetry == null
            ? null
            : SnackBarAction(
                label: l10n.commonRetry,
                onPressed: onRetry,
              ),
      ),
      tone: tone,
    );
  }

  if (!wallet.hasWalletIdentity || walletAddress.isEmpty) {
    showFailure(
        editing
            ? l10n.mapMarkerEditWalletRequired
            : l10n.mapMarkerCreateWalletRequired,
        KubusSnackBarTone.warning);
    return false;
  }
  if (!wallet.canTransact) {
    showFailure(
        editing ? l10n.mapMarkerEditWalletNotHere : l10n.mapMarkerWalletNotHere,
        KubusSnackBarTone.warning);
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
