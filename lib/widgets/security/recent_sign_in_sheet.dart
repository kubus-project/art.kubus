import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import '../common/kubus_flat_link.dart';
import '../common/kubus_problem_line.dart';
import '../common/kubus_sheet.dart';
import '../kubus_button.dart';
import 'close_on_account_change.dart';

/// Runs [action]. When the server says the sign-in is too old for it, asks the
/// person to confirm it is them and runs it once more.
Future<T> runWithRecentSignIn<T>(
  BuildContext context,
  Future<T> Function() action, {
  bool offerWallet = true,
}) async {
  try {
    return await action();
  } catch (error) {
    if (!isRecentSignInRequired(error) || !context.mounted) rethrow;
    if (!await showRecentSignInSheet(context, offerWallet: offerWallet)) {
      rethrow;
    }
    return action();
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
}) async {
  final confirmed = await showKubusSheet<bool>(
    context: context,
    title: AppLocalizations.of(context)!.authReauthDialogTitle,
    useRootNavigator: true,
    // It belongs to signing in: it watches the account by itself.
    closesWithAccount: false,
    builder: (_) => RecentSignInSheet(offerWallet: offerWallet),
  );
  return confirmed ?? false;
}

class RecentSignInSheet extends StatefulWidget {
  const RecentSignInSheet({super.key, this.offerWallet = true});

  final bool offerWallet;

  @override
  State<RecentSignInSheet> createState() => _RecentSignInSheetState();
}

class _RecentSignInSheetState extends State<RecentSignInSheet>
    with CloseOnAccountChange<RecentSignInSheet> {
  final _password = TextEditingController();
  final _api = BackendApiService();
  late final String _account = _api.authAccountKey;
  String? _email;
  bool _busy = false;

  /// A step is on its way; the guard on the account outlives the sheet then.
  bool _running = false;

  /// Only the wallet is being asked: no sign-in has left.
  bool _awaitingSignature = false;
  static Object? _guardOwner;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (_account.isNotEmpty) {
      _api.confirmingAccount = _account;
      _guardOwner = this;
      _api.onConfirmationEnded = _sessionEnded;
    }
    SharedPreferences.getInstance().then((prefs) {
      final email =
          (prefs.getString(PreferenceKeys.secureAccountEmail) ?? '').trim();
      if (mounted && email.isNotEmpty) setState(() => _email = email);
    });
  }

  void _releaseGuard() {
    if (!identical(_guardOwner, this)) return;
    _guardOwner = null;
    _api.confirmingAccount = null;
    _api.onConfirmationEnded = null;
  }

  /// The session ended: this and what it opened close, and the app takes its
  /// ordinary way for that. What is typed under it stays.
  void _sessionEnded() {
    _releaseGuard();
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context)
      ..popUntil((other) => identical(other, route));
    // A session that moved has already asked the sheet to close.
    if (_api.authAccountKey == _account) navigator.pop(false);
  }

  @override
  void dispose() {
    if (!_running || _awaitingSignature) _releaseGuard();
    _password.dispose();
    super.dispose();
  }

  /// Signs in again; the sheet closes only for the account it started with.
  Future<void> _signIn(Future<Object?> Function() step,
      {bool password = false}) async {
    if (_busy) return;
    _running = true;
    setState(() {
      _busy = true;
      _message = null;
    });
    final l = AppLocalizations.of(context)!;
    try {
      await step();
      if (!mounted) return;
      if (_api.authAccountKey == _account) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _busy = false;
          _message = l.reauthSheetWrongAccount;
        });
      }
    } on TwoFactorRequiredException catch (challenge) {
      if (!mounted) return;
      // The second step is the same page as at sign-in.
      final signedIn = await showTwoFactorChallenge(context, challenge);
      if (!mounted) return;
      if (signedIn != null && _api.authAccountKey == _account) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _busy = false);
      }
    } on ConfirmationExpiredException {
      // Closed already, by [_sessionEnded].
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = _failureText(l, error, password: password);
      });
    } finally {
      _running = false;
      // A refused signature ends the waiting too.
      _awaitingSignature = false;
      if (!mounted) _releaseGuard();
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

  Future<void> _withPassword() => _signIn(
      () => _api.loginWithEmail(email: _email!, password: _password.text),
      password: true);

  Future<void> _withWallet(WalletProvider wallet) => _signIn(() async {
        final address = wallet.currentWalletAddress!;
        _awaitingSignature = true;
        final challenge = await _api.requestWalletAuthChallenge(address);
        if (!_isOpen) return null;
        final signature = await wallet.signMessage(challenge.message);
        // Closed while the wallet was asked: nothing more is sent.
        if (!_isOpen) return null;
        _awaitingSignature = false;
        return _api.loginWithWallet(
          walletAddress: address,
          signature: signature,
          message: challenge.message,
          expectedEpoch: _api.authSessionEpoch,
        );
      });

  bool get _isOpen => mounted && (ModalRoute.of(context)?.isActive ?? false);

  /// Passkey, Google and anything else: the normal sign-in page.
  Future<void> _elsewhere() async {
    if (_busy) return;
    // In a browser the renewal is a request: one page, and none once closed.
    setState(() => _busy = true);
    try {
      await _api.renewConfirmingSession();
    } on ConfirmationExpiredException {
      return;
    }
    if (!mounted || !_isOpen) return;
    setState(() => _busy = false);
    final signedIn = await Navigator.of(context, rootNavigator: true)
        .push<bool>(MaterialPageRoute(
      builder: (context) => SignInScreen(
        confirmingOnly: true,
        onAuthSuccess: (_) => Navigator.of(context).pop(true),
      ),
    ));
    if (signedIn == true && mounted) await _signIn(() async => null);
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
        if (_email != null) ...[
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
            onPressed: _password.text.isEmpty ? null : _withPassword,
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusProblemLine(_message!),
        ],
        if (canSign) ...[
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
        _link(l.commonCancel, () => Navigator.of(context).pop(false)),
      ],
    );
  }
}
