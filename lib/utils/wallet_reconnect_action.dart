import 'package:flutter/material.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/features/web3/web3_entry_gate.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';

class WalletReconnectAction {
  const WalletReconnectAction._();

  static Future<void> reconnect(
    BuildContext context,
    WalletProvider walletProvider,
  ) async {
    if (!Web3EntryGate.enabled) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;

    final offered = walletProvider.currentWalletAddress;
    var scope = AccountCacheScope.capture();

    final managedEligible = await walletProvider.isManagedReconnectEligible();
    // Somebody else, or nobody, where the tap was somebody's: nothing is said.
    if (!context.mounted || scope.account.isNotEmpty && !scope.isCurrent) {
      return;
    }
    if (!managedEligible) {
      openConnectWallet(context);
      return;
    }

    Future<ManagedWalletReconnectOutcome> recover() =>
        walletProvider.recoverManagedWalletSession(accountScope: scope);
    var outcome = await recover();
    // The tap itself may have brought the session back. It goes on only for the
    // wallet the tap was about.
    if (context.mounted && scope.account.isEmpty && !scope.isCurrent) {
      scope = AccountCacheScope.capture();
      final theirs =
          WalletUtils.equals(await walletProvider.readAccountWallet(), offered);
      outcome = theirs && scope.isCurrent
          ? await recover()
          : ManagedWalletReconnectOutcome.manualConnectRequired;
    }
    if (!context.mounted || !scope.isCurrent) return;

    final restored = walletProvider.canTransact;
    // Only a session that was read again may be called refreshed.
    if (outcome == ManagedWalletReconnectOutcome.manualConnectRequired ||
        !restored &&
            outcome != ManagedWalletReconnectOutcome.readOnlyRefreshed) {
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
      SnackBar(
        content: Text(restored
            ? l10n.walletReconnectSuccessToast
            : l10n.walletReconnectReadOnlyToast),
      ),
      tone: restored ? KubusSnackBarTone.success : KubusSnackBarTone.neutral,
    );
  }
}
