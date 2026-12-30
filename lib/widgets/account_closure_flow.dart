import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/account_closure.dart';
import '../providers/notification_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/account_closure_coordinator.dart';
import '../services/backend_api_service.dart';
import '../services/device_identity_service.dart';
import '../services/settings_service.dart';
import 'common/kubus_account_watch.dart';
import 'settings_confirmation.dart';
import 'kubus_snackbar.dart';
import 'security/recent_sign_in_sheet.dart';
import 'wallet_backup_prompts.dart';

/// Test seam. When set, [confirmAndCloseAccount] uses this coordinator.
@visibleForTesting
AccountClosureCoordinator? debugAccountClosureCoordinator;

/// One coordinator for the app, so single-flight covers both settings screens.
final AccountClosureCoordinator _sharedAccountClosureCoordinator =
    AccountClosureCoordinator(api: BackendApiService());

/// Account-closure entry point shared by desktop and mobile settings.
///
/// Shows two confirmations. The second one stays open while the closure runs,
/// with its buttons disabled and the busy state announced. The outcome is
/// applied the same way on both platforms.
Future<void> confirmAndCloseAccount(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final walletProvider = Provider.of<WalletProvider>(context, listen: false);
  final notificationProvider = Provider.of<NotificationProvider>(
    context,
    listen: false,
  );
  final profileProvider = Provider.of<ProfileProvider>(context, listen: false);
  final coordinator =
      debugAccountClosureCoordinator ?? _sharedAccountClosureCoordinator;
  AccountClosureReceipt? closureReceipt;
  AccountClosureReceipt? replacedReceipt;
  String? deviceIdentityId;

  // Outcomes that navigate do not close the dialog first. Clearing the stack
  // removes the dialog route with the settings screen. Popping it first, then
  // pushing, left the new route missing in testing.
  Future<void> applyOutcome(
    AccountClosureOutcome outcome,
    void Function() closeDialog,
  ) async {
    switch (outcome) {
      case AccountClosureAccepted():
        // The receipt already proves server acceptance. Start local cleanup
        // once, then let the receipt status surface open while storage clears.
        final reset = SettingsService.resetApp(
          walletProvider: walletProvider,
          backendApi: BackendApiService(),
          notificationProvider: notificationProvider,
          profileProvider: profileProvider,
        );
        unawaited(reset.then<void>((_) {}, onError: (Object e, StackTrace _) {
          debugPrint(
            'AccountClosure: local reset after acceptance failed (${e.runtimeType})',
          );
        }));
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.settingsAccountDeletedToast),
            duration: const Duration(seconds: 3),
          ),
        );
        navigator.pushNamedAndRemoveUntil(
          '/account-closure',
          (_) => false,
          arguments: closureReceipt == null
              ? null
              : AccountClosureStatusRoute(
                  receipt: closureReceipt!,
                  replacedReceipt: replacedReceipt,
                  sessionEpoch: BackendApiService().authSessionEpoch,
                  deviceIdentityId: deviceIdentityId,
                ),
        );
        break;
      case AccountClosurePending():
        // Conservative: the closure may have committed, so this session ends.
        // Its receipt stays bound to the account and the status screen
        // resolves the truth. Wallet and preferences are kept. Sign-out
        // invalidates the token synchronously, so nothing authenticated can
        // follow the navigation; storage cleanup finishes in the background.
        final logout = SettingsService.logout(
          walletProvider: walletProvider,
          backendApi: BackendApiService(),
          notificationProvider: notificationProvider,
          profileProvider: profileProvider,
          preserveWallet: true,
        );
        final statusEpoch = BackendApiService().authSessionEpoch;
        unawaited(logout.then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            debugPrint(
              'AccountClosure: pending sign-out failed (${error.runtimeType})',
            );
          },
        ));
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.accountClosureRequestPendingNotice)),
        );
        navigator.pushNamedAndRemoveUntil(
          '/account-closure',
          (_) => false,
          arguments: closureReceipt == null
              ? null
              : AccountClosureStatusRoute(
                  receipt: closureReceipt!,
                  replacedReceipt: replacedReceipt,
                  sessionEpoch: statusEpoch,
                  deviceIdentityId: deviceIdentityId,
                ),
        );
        break;
      case AccountClosureFailed(:final reason):
        closeDialog();
        switch (reason) {
          case AccountClosureFailure.prepareRejected:
            messenger.showKubusSnackBar(
              SnackBar(
                content: Text(l10n.settingsDeleteAccountNotStartedToast),
              ),
            );
            break;
          case AccountClosureFailure.refused:
          // Still too old straight after signing in: refused like any other.
          case AccountClosureFailure.signInTooOld:
            // The server declined. Say so, so the refusal is never mistaken
            // for success or silently ignored.
            messenger.showKubusSnackBar(
              SnackBar(content: Text(l10n.settingsDeleteAccountRefusedToast)),
            );
            break;
          case AccountClosureFailure.sessionChanged:
            // The result belongs to a session that is no longer current.
            break;
        }
        break;
      case AccountClosureAlreadyInProgress():
        closeDialog();
        break;
    }
  }

  final attempt = AuthAttempt(accountHeld: kubusAccountHeld(context));
  final agreed = await showSettingsConfirmation<bool>(
      context,
      (ctx) => SettingsConfirmation(
          title: l10n.settingsDeleteAccountDialogTitle,
          body: l10n.settingsDeleteAccountDialogBody,
          confirm: l10n.commonContinue,
          onConfirm: () => Navigator.pop(ctx, true)));
  if (agreed != true || !context.mounted || !attempt.current) {
    return;
  }
  // An accepted closure also clears the wallet from this device.
  if (!await showRecoveryPhraseDeletionConfirmation(context, walletProvider) ||
      !context.mounted ||
      !attempt.current) {
    return;
  }
  try {
    deviceIdentityId = (await DeviceIdentityService.instance
            .current()
            .timeout(const Duration(seconds: 10), onTimeout: () => null))
        ?.id;
  } catch (_) {
    deviceIdentityId = null;
  }
  if (!context.mounted || !attempt.current) return;
  await showSettingsConfirmation<void>(
    context,
    (_) => _AccountClosureConfirmDialog(
      attempt: attempt,
      coordinator: coordinator,
      onReceipt: (receipt, replaced) {
        closureReceipt = receipt;
        replacedReceipt = replaced;
      },
      onOutcome: applyOutcome,
    ),
    dismissible: false,
  );
}

class _AccountClosureConfirmDialog extends StatefulWidget {
  const _AccountClosureConfirmDialog({
    required this.attempt,
    required this.coordinator,
    required this.onReceipt,
    required this.onOutcome,
  });

  final AuthAttempt attempt;
  final AccountClosureCoordinator coordinator;
  final AccountClosureReceiptListener onReceipt;
  final Future<void> Function(
    AccountClosureOutcome outcome,
    void Function() closeDialog,
  ) onOutcome;

  @override
  State<_AccountClosureConfirmDialog> createState() =>
      _AccountClosureConfirmDialogState();
}

class _AccountClosureConfirmDialogState
    extends State<_AccountClosureConfirmDialog> {
  late AuthAttempt _attempt = widget.attempt;
  bool _busy = false;

  @override
  void dispose() {
    _attempt.cancel();
    super.dispose();
  }

  void _closeDialog() {
    if (mounted) closeKubusRoute(context);
  }

  Future<void> _confirm() async {
    final attempt = _attempt;
    if (!attempt.current) {
      _closeDialog();
      return;
    }
    setState(() => _busy = true);
    var outcome = await attempt.run(() => widget.coordinator.run(
          onReceipt: widget.onReceipt,
        ));
    if (outcome
        case AccountClosureFailed(reason: AccountClosureFailure.signInTooOld)
        when mounted && attempt.current) {
      final confirmed = await showRecentSignInSheet(context, attempt: attempt);
      if (!mounted) return;
      if (!attempt.sameSession) {
        _closeDialog();
        return;
      }
      if (!confirmed) {
        // A new tap is a new operation, still on the same session.
        _attempt = AuthAttempt(accountHeld: attempt.accountHeld);
        setState(() => _busy = false);
        return;
      }
      if (!attempt.current) {
        _closeDialog();
        return;
      }
      outcome = await attempt.retry<AccountClosureOutcome>(
          () => widget.coordinator.run(onReceipt: widget.onReceipt),
          open: () => mounted);
    }
    if (!mounted) return;
    // Closing ends this session by itself; only somebody signed in since then
    // must not see the outcome.
    if (!attempt.current &&
        BackendApiService().pendingAuthAccountKey.isNotEmpty) {
      _closeDialog();
      return;
    }
    await widget.onOutcome(outcome, _closeDialog);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SettingsConfirmation(
        key: ObjectKey(_attempt),
        title: l10n.settingsFinalConfirmationTitle,
        body: _busy
            ? l10n.settingsDeleteAccountBusy
            : l10n.settingsDeleteAccountFinalConfirmationBody,
        confirm: l10n.settingsRequestDeletionButton,
        onConfirm: _confirm,
        busy: _busy);
  }
}
