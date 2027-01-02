import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config/config.dart';
import '../l10n/app_localizations.dart';
import '../providers/security_gate_provider.dart';
import '../providers/wallet_provider.dart';
import 'encrypted_wallet_backup_service.dart';
import 'wallet_backup_passkey_service.dart';
import 'account_cache_store.dart';
import '../utils/wallet_utils.dart';
import '../widgets/common/kubus_account_watch.dart';
import '../widgets/kubus_snackbar.dart';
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
    @visibleForTesting Future<bool> Function()? passkeySupportCheckForTesting,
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

    EncryptedWalletBackupDefinition? backup;
    var backupLookupFailed = false;
    try {
      backup = await walletProvider.getEncryptedWalletBackup(
        walletAddress: targetWallet,
        refresh: true,
      );
    } catch (_) {
      backupLookupFailed = true;
    }
    if (!context.mounted || !accountHeld()) {
      return WalletRecoveryResult(
        kind: WalletRecoveryResultKind.cancelled,
        walletAddress: targetWallet,
      );
    }

    Object? lastError;
    var fallbackKind = backupLookupFailed
        ? WalletRecoveryResultKind.failed
        : backup == null
            ? WalletRecoveryResultKind.noBackupAvailable
            : WalletRecoveryResultKind.mnemonicRequired;
    var fallbackTitle = _fallbackTitle(context, fallbackKind);
    var fallbackDescription = backupLookupFailed
        ? AppLocalizations.of(context)!.walletRecoveryBackupLookupFailed
        : _fallbackDescription(context);

    var passkeyChoiceAvailable = kIsWeb &&
        AppConfig.isFeatureEnabled('walletBackupPasskeyWeb') &&
        backup != null &&
        backup.passkeys.isNotEmpty;
    if (passkeyChoiceAvailable) {
      passkeyChoiceAvailable = await (passkeySupportCheckForTesting ??
          isWalletBackupPasskeySupported)();
      if (!context.mounted || !accountHeld()) {
        return WalletRecoveryResult(
          kind: WalletRecoveryResultKind.cancelled,
          walletAddress: targetWallet,
        );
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
        showPasskey: passkeyChoiceAvailable,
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
        case WalletRecoveryFallbackChoice.passkey:
          if (!await showRecoveryPhraseDeletionConfirmation(
                context,
                walletProvider,
                replacedBy: targetWallet,
              ) ||
              !context.mounted ||
              !accountHeld()) {
            return WalletRecoveryResult(
              kind: WalletRecoveryResultKind.cancelled,
              walletAddress: targetWallet,
            );
          }
          try {
            final restored = await walletProvider
                .restoreSignerFromEncryptedWalletBackupPasskey(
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
              _showPhraseStorageWarning(context, walletProvider);
              return WalletRecoveryResult(
                kind: WalletRecoveryResultKind.restored,
                walletAddress: targetWallet,
                restoreMethod: WalletRecoveryRestoreMethod.passkey,
              );
            }
          } catch (error) {
            lastError = error;
          }
          if (!context.mounted || !accountHeld()) {
            return WalletRecoveryResult(
              kind: WalletRecoveryResultKind.cancelled,
              walletAddress: targetWallet,
              error: lastError,
            );
          }
          final errorText = (lastError ?? '').toString().toLowerCase();
          final unavailable = lastError == null ||
              errorText.contains('not available') ||
              errorText.contains('unavailable') ||
              errorText.contains('prf');
          fallbackKind = unavailable
              ? WalletRecoveryResultKind.passkeyUnavailable
              : WalletRecoveryResultKind.passkeyFailed;
          fallbackTitle = _fallbackTitle(context, fallbackKind);
          if (unavailable) {
            fallbackDescription = _passkeyUnavailableDescription(context);
          }
          passkeyChoiceAvailable = false;
          break;
        case WalletRecoveryFallbackChoice.recoveryPassword:
          if (!await showRecoveryPhraseDeletionConfirmation(
                context,
                walletProvider,
                replacedBy: targetWallet,
              ) ||
              !context.mounted ||
              !accountHeld()) {
            return WalletRecoveryResult(
              kind: WalletRecoveryResultKind.cancelled,
              walletAddress: targetWallet,
            );
          }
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
          var saveChosen = false;
          final result = await _recoverWithMnemonic(
            context: context,
            walletProvider: walletProvider,
            securityGateProvider: securityGateProvider,
            walletAddress: targetWallet,
            accountScope: accountScope,
            accountHeld: accountHeld,
            onSaveChosen: () => saveChosen = true,
          );
          if (!context.mounted || !accountHeld()) {
            return WalletRecoveryResult(
              kind: WalletRecoveryResultKind.cancelled,
              walletAddress: targetWallet,
              error: result.error,
            );
          }
          if (result.restored || !context.mounted) return result;
          if (saveChosen) return result;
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
      incorrectPasswordMessage: l10n.walletBackupPasswordRefused,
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
        } catch (error) {
          if (!context.mounted || !accountHeld()) return true;
          // A backup that cannot be read for another reason ends the question:
          // the choices then say that it did not open.
          refused = error is EncryptedWalletBackupException &&
              error.problem == WalletBackupProblem.password;
          return !refused;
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
    if (signerRestored) _showPhraseStorageWarning(context, walletProvider);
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
    VoidCallback? onSaveChosen,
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

      if (!await showRecoveryPhraseDeletionConfirmation(
            context,
            walletProvider,
            replacedBy: walletAddress,
            onSaveChosen: onSaveChosen,
          ) ||
          !context.mounted ||
          !accountHeld()) {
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
        _showPhraseStorageWarning(context, walletProvider);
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

  void _showPhraseStorageWarning(
    BuildContext context,
    WalletProvider walletProvider,
  ) {
    if (!context.mounted || !walletProvider.recoveryPhraseStorageFailed) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (l10n == null || messenger == null) return;
    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.walletImportRecoveryPhraseStorageFailed)),
      tone: KubusSnackBarTone.error,
    );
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
