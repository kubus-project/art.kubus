import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/wallet_provider.dart';
import '../../screens/auth/sign_in_screen.dart';
import '../../services/auth/two_factor_required.dart';
import '../../services/backend_api_service.dart';
import '../../utils/kubus_failure.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../screens/auth/two_factor_challenge_screen.dart';
import '../../utils/wallet_utils.dart';
import '../common/kubus_account_watch.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_problem_line.dart';
import '../common/kubus_sheet.dart';
import '../kubus_button.dart';
import 'close_on_account_change.dart';
import '../../utils/auth_password_policy.dart';

/// Runs [action]. When the server says the sign-in is too old for it, asks the
/// person to confirm it is them and runs it once more.
Future<T> runWithRecentSignIn<T>(
  BuildContext context,
  Future<T> Function() action, {
  AuthAttempt? attempt,
}) async {
  final owner = attempt ?? AuthAttempt(accountHeld: kubusAccountHeld(context));
  try {
    return await owner.run(action);
  } catch (error) {
    if (!isRecentSignInRequired(error) || !context.mounted || !owner.current) {
      rethrow;
    }
    if (!await showRecentSignInSheet(context, attempt: owner)) {
      rethrow;
    }
    if (!context.mounted) {
      owner.cancel();
      throw const ConfirmationExpiredException();
    }
    try {
      return await owner.retry(action, open: () => context.mounted);
    } catch (error) {
      if (isRecentSignInRequired(error)) {
        throw const ConfirmationExpiredException();
      }
      rethrow;
    }
  }
}

/// True once the same account has signed in again. A sheet on a phone, a
/// centred dialog on desktop; both keep the focus and close with Escape.
///
/// [offerWallet] is false while a wallet is being linked: that signer is not a
/// way into the account yet.
Future<bool> showRecentSignInSheet(
  BuildContext context, {
  bool offerWallet = true,
  AuthAttempt? attempt,
}) async {
  final parent = attempt ?? AuthAttempt.active;
  final owner = parent ?? AuthAttempt(accountHeld: kubusAccountHeld(context));
  if (!owner.current || owner.account.isEmpty) return false;
  final confirmed =
      await owner.confirm(() => AuthAttempt.announce(() => showKubusSheet<bool>(
            context: context,
            title: AppLocalizations.of(context)!.authReauthDialogTitle,
            useRootNavigator: true,
            // It belongs to signing in: it watches the account by itself.
            closesWithAccount: false,
            builder: (_) =>
                RecentSignInSheet(offerWallet: offerWallet, attempt: owner),
          )));
  if (confirmed != true || !context.mounted || !owner.hasProof) {
    owner.cancel();
    return false;
  }
  if (parent == null) owner.discardProof();
  return true;
}

class RecentSignInSheet extends StatefulWidget {
  const RecentSignInSheet(
      {super.key, this.offerWallet = true, required this.attempt});
  final AuthAttempt attempt;

  final bool offerWallet;

  @override
  State<RecentSignInSheet> createState() => _RecentSignInSheetState();
}

class _RecentSignInSheetState extends State<RecentSignInSheet>
    with CloseOnAccountChange<RecentSignInSheet> {
  final _password = TextEditingController();
  final _api = BackendApiService();
  @override
  late final AuthAttempt accountAttempt = widget.attempt;
  String get _account => accountAttempt.account;

  @override
  void forgetSecrets() => _password.clear();
  String? _email;
  bool _busy = false;

  String? _message;

  void _renewalFailure() {
    if (!_isOpen || !accountAttempt.renewalUnavailable) return;
    setState(() {
      _message = AppLocalizations.of(context)!.browserSessionRestoreUnavailable;
    });
  }

  @override
  void initState() {
    super.initState();
    _api.keptAccountEmail().then((email) {
      if (mounted && accountAttempt.current && email != null) {
        setState(() => _email = email);
      }
    });
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// Signs in again; the sheet closes only for the account it started with.
  Future<void> _signIn(Future<Object?> Function() step,
      {bool password = false}) async {
    if (_busy || !_isOpen) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final l = AppLocalizations.of(context)!;
    try {
      final route = ModalRoute.of(context)!;
      await accountAttempt.run(step, open: () => route.isActive);
      if (!mounted || !_isOpen) return;
      if (accountAttempt.hasProof && _api.authAccountKey == _account) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _busy = false;
          _message = l.reauthSheetWrongAccount;
        });
      }
    } on TwoFactorRequiredException catch (challenge) {
      if (!mounted || !_isOpen) return;
      // The second step is the same page as at sign-in.
      final signedIn = await showTwoFactorChallenge(context, challenge);
      if (!mounted || !_isOpen) return;
      if (signedIn != null && accountAttempt.hasProof) {
        Navigator.of(context).pop(true);
      } else {
        _renewalFailure();
        setState(() => _busy = false);
      }
    } on ConfirmationExpiredException {
      _renewalFailure();
    } catch (error) {
      if (!mounted || !_isOpen) return;
      setState(() {
        _busy = false;
        _message = _failureText(l, error, password: password);
      });
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  String _failureText(AppLocalizations l, Object error,
          {required bool password}) =>
      switch (error) {
        DifferentAccountException() => l.reauthSheetWrongAccount,
        AuthRateLimitedException() => l.twoStepTooMany,
        BackendApiRequestException(statusCode: 429) => l.twoStepTooMany,
        BackendApiRequestException(apiCode: 'EMAIL_PASSWORD_NOT_CONFIGURED') =>
          l.reauthSheetNoPassword,
        BackendApiRequestException(statusCode: 401) when password =>
          l.twoStepWrongPassword,
        _ => switch (classifyKubusFailure(error)) {
            KubusFailureKind.network ||
            KubusFailureKind.offline =>
              l.stateNetworkDescription,
            _ => l.reauthSheetFailed,
          },
      };

  Future<void> _withPassword() async {
    if (_password.text.length < AuthPasswordPolicy.minLength) return;
    await _signIn(
        () => _api.loginWithEmail(email: _email!, password: _password.text),
        password: true);
  }

  Future<void> _withWallet(WalletProvider wallet) => _signIn(() async {
        final address = wallet.currentWalletAddress!;
        final challenge = await _api.requestWalletAuthChallenge(address);
        if (!_isOpen) return null;
        final signature = await wallet.signMessage(challenge.message);
        // Closed while the wallet was asked: nothing more is sent.
        if (!_isOpen) return null;
        return _api.loginWithWallet(
          walletAddress: address,
          signature: signature,
          message: challenge.message,
          expectedEpoch: _api.authSessionEpoch,
        );
      });

  bool get _isOpen =>
      mounted && accountAttempt.current && kubusRouteIsOpen(context);

  /// Passkey, Google and anything else: the normal sign-in page.
  Future<void> _elsewhere() async {
    if (_busy || !_isOpen) return;
    if (accountAttempt.renewalUnavailable) {
      accountAttempt.requestSignIn();
      return;
    }
    // In a browser the renewal is a request: one page, and none once closed.
    setState(() => _busy = true);
    try {
      final route = ModalRoute.of(context)!;
      await accountAttempt.run(accountAttempt.ensureLiveSession,
          open: () => route.isActive);
    } on ConfirmationExpiredException {
      _renewalFailure();
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || !_isOpen) return;
    final signedIn = await Navigator.of(context, rootNavigator: true)
        .push<bool>(MaterialPageRoute(
      builder: (context) => SignInScreen(
        confirmingOnly: true,
        confirmation: accountAttempt,
        onAuthSuccess: (_) => Navigator.of(context).pop(true),
      ),
    ));
    if (signedIn == true && mounted && _isOpen && accountAttempt.hasProof) {
      Navigator.of(context).pop(true);
    } else {
      accountAttempt.discardProof();
      _renewalFailure();
    }
  }

  /// A text action on the same left edge as everything else.
  Widget _link(String label, VoidCallback? onPressed) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: KubusFlatLink(
          label: label,
          onPressed: onPressed,
          padding: EdgeInsets.zero,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final wallet = context.watch<WalletProvider?>();
    // Only the wallet this account already has: any other would sign in to,
    // or create, another account.
    final accountWallet = _api.authWalletAddress;
    final canSign = widget.offerWallet &&
        AppConfig.allowsDestination(AppDestination.wallet) &&
        wallet != null &&
        wallet.canTransact &&
        accountWallet.isNotEmpty &&
        WalletUtils.equals(wallet.currentWalletAddress, accountWallet);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.reauthSheetBody, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        if (!accountAttempt.renewalUnavailable && _email != null) ...[
          TextField(
            key: const ValueKey('reauth_password'),
            controller: _password,
            autofocus: true,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(labelText: l.commonPassword),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _withPassword(),
          ),
          const SizedBox(height: KubusSpace.s13),
          KubusButton(
            form: true,
            label: l.reauthSheetPasswordAction,
            isFullWidth: true,
            isLoading: _busy,
            onPressed: _password.text.length < AuthPasswordPolicy.minLength
                ? null
                : _withPassword,
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusProblemLine(_message!),
        ],
        if (!accountAttempt.renewalUnavailable && canSign) ...[
          const SizedBox(height: KubusSpace.s8),
          KubusButton(
            form: true,
            variant: KubusButtonVariant.secondary,
            label: l.reauthSheetWalletAction,
            isFullWidth: true,
            onPressed: _busy ? null : () => _withWallet(wallet),
          ),
        ],
        const SizedBox(height: KubusSpace.s8),
        _link(l.reauthSheetOtherAction, _busy ? null : _elsewhere),
        _link(l.commonCancel, () {
          accountAttempt.cancel();
          Navigator.of(context).pop(false);
        }),
      ],
    );
  }
}
