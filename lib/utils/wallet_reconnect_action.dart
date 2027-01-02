import 'package:flutter/material.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/features/web3/web3_entry_gate.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';

class WalletReconnectAction {
  const WalletReconnectAction._();

  static Future<void> handleReadOnlyReconnect({
    required BuildContext context,
    required WalletProvider walletProvider,
    bool refreshBackendSession = true,
  }) async {
    if (!Web3EntryGate.enabled) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;

    final managedEligible = await walletProvider.isManagedReconnectEligible();
    if (!managedEligible) {
      if (!context.mounted) return;
      openConnectWallet(context);
      return;
    }

    final outcome = await walletProvider.recoverManagedWalletSession(
      refreshBackendSession: refreshBackendSession,
    );
    if (!context.mounted) return;

    if (walletProvider.canTransact) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.walletReconnectSuccessToast)),
        tone: KubusSnackBarTone.success,
      );
      return;
    }

    if (outcome == ManagedWalletReconnectOutcome.manualConnectRequired) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.walletReconnectManualRequiredToast),
          // The sentence says what to do, and this is where it is done.
          action: SnackBarAction(
            label: l10n.authConnectWalletButton,
            onPressed: () {
              // The notice stays longer than the page that raised it may.
              if (context.mounted) return openConnectWallet(context);
              final shell = DesktopShellRegistry.instance.context;
              if (shell != null && shell.mounted) {
                return openConnectWallet(shell);
              }
              if (navigator.mounted) openConnectWallet(navigator.context);
            },
          ),
        ),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.walletReconnectReadOnlyToast)),
      tone: KubusSnackBarTone.neutral,
    );
  }
}
