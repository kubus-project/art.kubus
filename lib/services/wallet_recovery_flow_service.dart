import 'package:flutter/material.dart';

import '../config/config.dart';
import '../l10n/app_localizations.dart';
import '../providers/security_gate_provider.dart';
import '../providers/wallet_provider.dart';
import 'account_cache_store.dart';
import '../utils/wallet_utils.dart';
import '../widgets/common/kubus_account_watch.dart';
import '../widgets/wallet_backup_prompts.dart';

enum WalletRecoveryResultKind {
  restored,
  cancelled,
  passkeyUnavailable,
  passkeyFailed,
  passwordFailed,
  mnemonicRequired,
  readOnlyChosen,
  noBackupAvailable,
  failed,
}

enum WalletRecoveryOrigin {
  postAuth,
  walletSecurityScreen,
  onboarding,
  manualWalletProtection,
}

enum WalletRecoveryRestoreMethod {
  localSigner,
  managedReconnect,
  passkey,
  recoveryPassword,
  recoveryPhrase,
}

class WalletRecoveryResult {
  const WalletRecoveryResult({
    required this.kind,
    this.walletAddress,
    this.error,
    this.restoreMethod,
  });

  final WalletRecoveryResultKind kind;
  final String? walletAddress;
  final Object? error;
  final WalletRecoveryRestoreMethod? restoreMethod;

  bool get restored => kind == WalletRecoveryResultKind.restored;
}

const _otherWalletPhrase = 'mnemonic-wallet-mismatch';

class WalletRecoveryFlowService {
  const WalletRecoveryFlowService();

  Future<WalletRecoveryResult> recoverSignerForAccountWallet({
    required BuildContext context,
    required String walletAddress,
    required WalletProvider walletProvider,
    required SecurityGateProvider securityGateProvider,
    required WalletRecoveryOrigin origin,
  }) async {
    final targetWallet = walletAddress.trim();
    if (targetWallet.isEmpty) {
      return const WalletRecoveryResult(kind: WalletRecoveryResultKind.failed);
    }
    // The store build has no wallet to recover, so it asks for nothing.
    if (!AppConfig.web3Enabled) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.cancelled,
        walletAddress: targetWallet,
      );
    }

    // The prompts belong to the account signed in now. Keep that identity
    // across credential renewals, and cancel as soon as a switch is pending.
    final profileAccountHeld = kubusAccountHeld(context);
    AccountCacheScope? accountScope;
    bool accountHeld() {
      if (!profileAccountHeld()) return false;
      final currentScope = AccountCacheScope.capture();
      if (accountScope == null && currentScope.account.isNotEmpty) {
        accountScope = currentScope;
      }
      return accountScope?.isCurrent ?? true;
    }

    bool signerReady() {
      return walletProvider.hasSigner &&
          WalletUtils.equals(walletProvider.currentWalletAddress, targetWallet);
    }

    if (signerReady()) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.restored,
        walletAddress: targetWallet,
        restoreMethod: WalletRecoveryRestoreMethod.localSigner,
      );
    }

    try {
      if (!WalletUtils.equals(
        walletProvider.currentWalletAddress,
        targetWallet,
      )) {
        await walletProvider.setReadOnlyWalletIdentity(
          targetWallet,
          accountScope: accountScope,
          sessionStillValid: accountHeld,
        );
      }
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: targetWallet,
        );
      }

      final managedOutcome = await walletProvider.recoverManagedWalletSession(
        walletAddress: targetWallet,
        refreshBackendSession: false,
        accountScope: accountScope,
        sessionStillValid: accountHeld,
      );
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: targetWallet,
        );
      }
      if (managedOutcome == ManagedWalletReconnectOutcome.signerRestored &&
          signerReady()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.restored,
          walletAddress: targetWallet,
          restoreMethod: WalletRecoveryRestoreMethod.managedReconnect,
        );
      }
    } catch (error) {
      AppConfig.debugPrint(
        'WalletRecoveryFlowService: local reconnect failed: $error',
      );
    }

    if (!context.mounted || !accountHeld()) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.cancelled,
        walletAddress: targetWallet,
      );
    }

    if (signerReady()) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.restored,
        walletAddress: targetWallet,
        restoreMethod: WalletRecoveryRestoreMethod.localSigner,
      );
    }

    final backup = await walletProvider.getEncryptedWalletBackup(
      walletAddress: targetWallet,
      refresh: true,
    );
    if (!context.mounted || !accountHeld()) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.cancelled,
        walletAddress: targetWallet,
      );
    }

    Object? lastError;
    var fallbackKind = backup == null
        ? WalletRecoveryResultKind.noBackupAvailable
        : WalletRecoveryResultKind.mnemonicRequired;
    var fallbackTitle = _fallbackTitle(context, fallbackKind);
    var fallbackDescription = _fallbackDescription(context);

    if (backup != null && backup.passkeys.isNotEmpty) {
      try {
        final restored =
            await walletProvider.restoreSignerFromEncryptedWalletBackupPasskey(
          walletAddress: targetWallet,
          accountScope: accountScope,
          sessionStillValid: accountHeld,
        );
        if (!context.mounted || !accountHeld()) {
          return WalletRecoveryResult(
            kind: WalletRecoveryResultKind.cancelled,
            walletAddress: targetWallet,
          );
        }
        if (restored && signerReady()) {
          return WalletRecoveryResult(
            kind: WalletRecoveryResultKind.restored,
            walletAddress: targetWallet,
            restoreMethod: WalletRecoveryRestoreMethod.passkey,
          );
        }
        if (!context.mounted || !accountHeld()) {
          return WalletRecoveryResult(
            kind: WalletRecoveryResultKind.cancelled,
            walletAddress: targetWallet,
          );
        }
        fallbackKind = WalletRecoveryResultKind.passkeyUnavailable;
        fallbackTitle = _fallbackTitle(context, fallbackKind);
        fallbackDescription = _passkeyUnavailableDescription(context);
      } catch (error) {
        lastError = error;
        if (!context.mounted || !accountHeld()) {
          return WalletRecoveryResult(
            kind: WalletRecoveryResultKind.cancelled,
            walletAddress: targetWallet,
            error: lastError,
          );
        }
        final errorText = error.toString().toLowerCase();
        final unavailable = errorText.contains('not available') ||
            errorText.contains('unavailable') ||
            errorText.contains('prf');
        fallbackKind = unavailable
            ? WalletRecoveryResultKind.passkeyUnavailable
            : WalletRecoveryResultKind.passkeyFailed;
        fallbackTitle = _fallbackTitle(context, fallbackKind);
        if (unavailable) {
          fallbackDescription = _passkeyUnavailableDescription(context);
        }
      }
    }

    while (true) {
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: targetWallet,
          error: lastError,
        );
      }
      final choice = await showWalletRecoveryFallbackChoicePrompt(
        context: context,
        title: fallbackTitle,
        description: fallbackDescription,
        showRecoveryPassword: backup != null,
        showRecoveryPhrase: true,
        showReadOnly: _readOnlyAllowed(origin),
      );
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: targetWallet,
          error: lastError,
        );
      }
      if (choice == null) {
        return WalletRecoveryResult(
          kind: fallbackKind == WalletRecoveryResultKind.noBackupAvailable
              ? WalletRecoveryResultKind.noBackupAvailable
              : WalletRecoveryResultKind.cancelled,
          walletAddress: targetWallet,
          error: lastError,
        );
      }

      switch (choice) {
        case WalletRecoveryFallbackChoice.recoveryPassword:
          final result = await _recoverWithPassword(
            context: context,
            walletProvider: walletProvider,
            securityGateProvider: securityGateProvider,
            walletAddress: targetWallet,
            accountScope: accountScope,
            accountHeld: accountHeld,
          );
          if (!context.mounted || !accountHeld()) {
            return WalletRecoveryResult(
              kind: WalletRecoveryResultKind.cancelled,
              walletAddress: targetWallet,
              error: result.error,
            );
          }
          // Cancelled, or the account left: nothing was tried, so the choices
          // stay as they were. The top of the loop looks at the account.
          if (result.restored || !context.mounted) return result;
          if (result.kind == WalletRecoveryResultKind.cancelled) break;
          lastError = result.error;
          fallbackKind = WalletRecoveryResultKind.passwordFailed;
          fallbackTitle = _fallbackTitle(context, fallbackKind);
          fallbackDescription = _fallbackDescription(context);
          break;
        case WalletRecoveryFallbackChoice.recoveryPhrase:
          final result = await _recoverWithMnemonic(
            context: context,
            walletProvider: walletProvider,
            securityGateProvider: securityGateProvider,
            walletAddress: targetWallet,
            accountScope: accountScope,
            accountHeld: accountHeld,
          );
          if (!context.mounted || !accountHeld()) {
            return WalletRecoveryResult(
              kind: WalletRecoveryResultKind.cancelled,
              walletAddress: targetWallet,
              error: result.error,
            );
          }
          if (result.restored || !context.mounted) return result;
          if (result.kind == WalletRecoveryResultKind.cancelled) break;
          lastError = result.error;
          fallbackKind = WalletRecoveryResultKind.mnemonicRequired;
          fallbackTitle = _fallbackTitle(context, fallbackKind);
          fallbackDescription = result.error == _otherWalletPhrase
              ? AppLocalizations.of(context)!
                  .walletRecoveryPhraseOtherWalletDescription
              : _fallbackDescription(context);
          break;
        case WalletRecoveryFallbackChoice.readOnly:
          await walletProvider.setReadOnlyWalletIdentity(
            targetWallet,
            accountScope: accountScope,
            sessionStillValid: accountHeld,
          );
          if (!context.mounted || !accountHeld()) {
            return WalletRecoveryResult(
              kind: WalletRecoveryResultKind.cancelled,
              walletAddress: targetWallet,
            );
          }
          return WalletRecoveryResult(
            kind: WalletRecoveryResultKind.readOnlyChosen,
            walletAddress: targetWallet,
          );
      }
    }
  }

  Future<WalletRecoveryResult> _recoverWithPassword({
    required BuildContext context,
    required WalletProvider walletProvider,
    required SecurityGateProvider securityGateProvider,
    required String walletAddress,
    required AccountCacheScope? accountScope,
    required bool Function() accountHeld,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final verified =
        await securityGateProvider.requireSensitiveActionVerification();
    if (!context.mounted || !verified || !accountHeld()) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.cancelled,
        walletAddress: walletAddress,
      );
    }

    var signerRestored = false;
    var refused = false;
    final recoveryPassword = await showWalletBackupPasswordPrompt(
      context: context,
      title: l10n.authRestoreWalletTitle,
      description: l10n.authRestoreWalletForAccountDescription,
      actionLabel: l10n.authRestoreWalletAction,
      incorrectPasswordMessage: l10n.walletRecoveryPasswordFailedTitle,
      verifyPassword: (password) async {
        if (!context.mounted || !accountHeld()) return true;
        try {
          final restored =
              await walletProvider.restoreSignerFromEncryptedWalletBackup(
            walletAddress: walletAddress,
            recoveryPassword: password,
            accountScope: accountScope,
            sessionStillValid: accountHeld,
          );
          if (!context.mounted || !accountHeld()) return true;
          signerRestored = restored &&
              walletProvider.hasSigner &&
              WalletUtils.equals(
                walletProvider.currentWalletAddress,
                walletAddress,
              );
          refused = !signerRestored;
          return signerRestored;
        } catch (_) {
          if (!context.mounted || !accountHeld()) return true;
          refused = true;
          return false;
        }
      },
    );
    if (!context.mounted || recoveryPassword == null || !accountHeld()) {
      // Left after a refused password: that attempt is what the choices then
      // speak of, not one before it.
      return WalletRecoveryResult(
        kind: context.mounted && accountHeld() && refused
            ? WalletRecoveryResultKind.passwordFailed
            : WalletRecoveryResultKind.cancelled,
        walletAddress: walletAddress,
      );
    }
    return WalletRecoveryResult(
      kind: signerRestored
          ? WalletRecoveryResultKind.restored
          : WalletRecoveryResultKind.passwordFailed,
      walletAddress: walletAddress,
      restoreMethod:
          signerRestored ? WalletRecoveryRestoreMethod.recoveryPassword : null,
    );
  }

  Future<WalletRecoveryResult> _recoverWithMnemonic({
    required BuildContext context,
    required WalletProvider walletProvider,
    required SecurityGateProvider securityGateProvider,
    required String walletAddress,
    required AccountCacheScope? accountScope,
    required bool Function() accountHeld,
  }) async {
    final mnemonic = await showWalletRecoveryPhraseImportPrompt(
      context: context,
    );
    if (!context.mounted || mnemonic == null || !accountHeld()) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.cancelled,
        walletAddress: walletAddress,
      );
    }

    try {
      final derivedAddress =
          await walletProvider.deriveWalletAddressFromMnemonic(mnemonic);
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: walletAddress,
        );
      }
      if (!WalletUtils.equals(derivedAddress, walletAddress)) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.mnemonicRequired,
          walletAddress: walletAddress,
          error: _otherWalletPhrase,
        );
      }

      final verified =
          await securityGateProvider.requireSensitiveActionVerification();
      if (!context.mounted || !verified || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: walletAddress,
        );
      }

      final importedAddress = await walletProvider.importWalletFromMnemonic(
        mnemonic,
        markBackedUp: true,
        accountScope: accountScope,
        sessionStillValid: accountHeld,
      );
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: walletAddress,
        );
      }
      if (WalletUtils.equals(importedAddress, walletAddress) &&
          walletProvider.hasSigner) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.restored,
          walletAddress: walletAddress,
          restoreMethod: WalletRecoveryRestoreMethod.recoveryPhrase,
        );
      }
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.mnemonicRequired,
        walletAddress: walletAddress,
      );
    } catch (error) {
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: walletAddress,
        );
      }
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.mnemonicRequired,
        walletAddress: walletAddress,
        error: error,
      );
    }
  }

  bool _readOnlyAllowed(WalletRecoveryOrigin origin) {
    return origin != WalletRecoveryOrigin.onboarding;
  }

  String _fallbackTitle(
    BuildContext context,
    WalletRecoveryResultKind kind,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return switch (kind) {
      WalletRecoveryResultKind.passkeyFailed =>
        l10n.walletRecoveryPasskeyFailedTitle,
      WalletRecoveryResultKind.passkeyUnavailable =>
        l10n.walletRecoveryPasskeyUnavailableTitle,
      WalletRecoveryResultKind.passwordFailed =>
        l10n.walletRecoveryPasswordFailedTitle,
      WalletRecoveryResultKind.noBackupAvailable =>
        l10n.walletRecoveryNoBackupTitle,
      _ => l10n.walletRecoveryFallbackTitle,
    };
  }

  String _fallbackDescription(BuildContext context) {
    return AppLocalizations.of(context)!.walletRecoveryFallbackDescription;
  }

  String _passkeyUnavailableDescription(BuildContext context) {
    return AppLocalizations.of(context)!
        .walletRecoveryPasskeyUnavailableDeviceDescription;
  }
}
