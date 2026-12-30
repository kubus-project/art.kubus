import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dialog_cover_observer.dart';
import '../../l10n/app_localizations.dart';
import '../../models/account_security.dart';
import '../../services/auth/two_factor_required.dart';
import '../../services/backend_api_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/security/two_step_code_field.dart';
import '../../widgets/security/two_step_cube_wall.dart';
import '../../widgets/security/two_step_entry_page.dart';
import '../../widgets/security/two_step_messages.dart';
import '../../widgets/security/two_step_reset_section.dart';
import '../../widgets/security/close_on_account_change.dart';
import '../../widgets/security/secure_screen.dart';

/// Runs a first sign-in step and, when the account asks for it, the second.
/// Null when the person did not finish the second step.
Future<Map<String, dynamic>?> signInThroughSecondStep(
  BuildContext context,
  Future<Map<String, dynamic>> Function() firstStep,
) async {
  try {
    return await firstStep();
  } on TwoFactorRequiredException catch (challenge) {
    if (!context.mounted) return null;
    return showTwoFactorChallenge(context, challenge);
  }
}

/// Asks for the code and returns the sign-in success body.
Future<Map<String, dynamic>?> showTwoFactorChallenge(
  BuildContext context,
  TwoFactorRequiredException challenge,
) async {
  if (challenge.attempt?.current == false) return null;
  if (!challenge.methods.contains('totp') &&
      !challenge.methods.contains('recovery_code')) {
    ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.authTwoStepNeedsUpdate)));
    return null;
  }
  return Navigator.of(context, rootNavigator: true).push<Map<String, dynamic>>(
    SignInStepRoute(
      builder: (_) => TwoFactorChallengeScreen(challenge: challenge),
    ),
  );
}

class TwoFactorChallengeScreen extends StatefulWidget {
  const TwoFactorChallengeScreen({super.key, required this.challenge});

  final TwoFactorRequiredException challenge;

  @override
  State<TwoFactorChallengeScreen> createState() =>
      _TwoFactorChallengeScreenState();
}

class _TwoFactorChallengeScreenState extends State<TwoFactorChallengeScreen>
    with CloseOnAccountChange<TwoFactorChallengeScreen> {
  final _code = TextEditingController();
  final _recoveryCode = TextEditingController();
  late bool _authenticatorOff = !widget.challenge.methods.contains('totp');
  late bool _useRecoveryCode = _authenticatorOff;
  bool _busy = false;
  bool _solved = false;
  bool _resetBusy = false;

  bool get _working => _busy || _resetBusy;

  @override
  late final AuthAttempt accountAttempt =
      widget.challenge.attempt ?? AuthAttempt();

  @override
  void forgetSecrets() {
    _code.clear();
    _recoveryCode.clear();
  }

  TwoFactorFailure? _failure;
  Timer? _unlock;
  int _rejected = 0;
  final _codeFocus = FocusNode();
  bool _noPhone = false;
  late TwoFactorRecovery? _reset =
      TwoFactorRecovery.tryParse(widget.challenge.recovery);

  @override
  void dispose() {
    _unlock?.cancel();
    _code.dispose();
    _codeFocus.dispose();
    _recoveryCode.dispose();
    super.dispose();
  }

  String get _normalizedRecoveryCode =>
      _recoveryCode.text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');

  bool get _expired => _failure?.kind == TwoFactorFailureKind.expired;

  /// A lock also stops recovery codes, unless the server says this device may.
  bool get _locked =>
      _failure?.kind == TwoFactorFailureKind.locked &&
      !(_useRecoveryCode && _failure!.recoveryCodeAllowed);

  bool get _complete => _useRecoveryCode
      ? _normalizedRecoveryCode.length == 10
      : _code.text.length == 6;

  Future<void> _submit() async {
    if (!accountAttempt.current ||
        _working ||
        _locked ||
        _expired ||
        !_complete) {
      return;
    }
    setState(() {
      _busy = true;
      _wrongAccount = false;
      // A lock stays on screen: it still holds for the authenticator code.
      if (_failure?.kind != TwoFactorFailureKind.locked) _failure = null;
    });
    try {
      final route = ModalRoute.of(context)!;
      final result = await accountAttempt.run(
          () => BackendApiService().completeTwoFactorSignIn(
                challenge: widget.challenge,
                code: _useRecoveryCode ? null : _code.text,
                recoveryCode: _useRecoveryCode ? _normalizedRecoveryCode : null,
              ),
          open: () => route.isActive);
      if (!mounted || !route.isActive || !accountAttempt.current) return;
      setState(() => _solved = true);
      await showTwoStepCubeArriving(context);
      if (!mounted || !route.isActive || !accountAttempt.current) return;
      setState(() => _busy = false);
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted || !accountAttempt.current) return;
      if (accountAttempt.renewalUnavailable &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
        return;
      }
      var failure = TwoFactorFailure.from(error);
      // No try is left for this sign-in.
      if (failure.kind == TwoFactorFailureKind.invalidCode &&
          failure.attemptsRemaining == 0) {
        failure = const TwoFactorFailure(TwoFactorFailureKind.expired);
      }
      setState(() {
        _busy = false;
        _wrongAccount = error is DifferentAccountException;
        if (failure.kind == TwoFactorFailureKind.authenticatorUnavailable) {
          _authenticatorOff = true;
          _useRecoveryCode = true;
          _code.clear();
          _failure = null;
          return;
        }
        _failure = failure;
        // A refused code leaves the cells empty and ready for the next one.
        if (!_useRecoveryCode &&
            (failure.kind == TwoFactorFailureKind.invalidCode ||
                failure.kind == TwoFactorFailureKind.locked)) {
          _code.clear();
          _rejected++;
          _codeFocus.requestFocus();
        }
      });
      final wait = failure.retryAfter;
      if (failure.kind == TwoFactorFailureKind.locked && wait != null) {
        _unlock?.cancel();
        _unlock = Timer(wait, () {
          if (mounted) setState(() => _failure = null);
        });
      }
    }
  }

  bool _wrongAccount = false;

  String? _message(AppLocalizations l) {
    if (_wrongAccount) return l.reauthSheetWrongAccount;
    final failure = _failure;
    return failure == null ? null : twoStepFailureMessage(l, failure);
  }

  void _switchMode() => setState(() {
        _wrongAccount = false;
        _useRecoveryCode = !_useRecoveryCode;
        _failure = null;
        _code.clear();
        _recoveryCode.clear();
      });

  void _noPhoneAtHand() {
    if (!_useRecoveryCode) _switchMode();
    setState(() => _noPhone = true);
  }

  // Finishing an email reset ends all sessions. It belongs to sign-in only.
  bool get _resetOffered =>
      !accountAttempt.confirming &&
      widget.challenge.methods.contains('email_reset');

  Widget _field(String label) => _useRecoveryCode
      ? Semantics(
          label: label,
          child: TextField(
            key: const ValueKey('two_step_recovery_field'),
            controller: _recoveryCode,
            autofocus: true,
            keyboardType: TextInputType.text,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            style: KubusFamilyType.of(context).subheading,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
        )
      : TwoStepCodeField(
          controller: _code,
          focusNode: _codeFocus,
          label: label,
          rejected: _rejected,
          onCompleted: (_) => unawaited(_submit()),
        );

  /// A code or a recovery code is typed here the whole time.
  @override
  Widget build(BuildContext context) =>
      SecureScreen(active: true, child: _page(context));

  Widget _page(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final label = _useRecoveryCode
        ? l.twoStepChallengeRecoveryBody
        : l.twoStepChallengeBody;
    final message = _message(l);
    return PopScope(
      canPop: !_working,
      child: TwoStepEntryPage(
        title: l.twoStepChallengeHeading,
        solved: _solved,
        onBack: () {
          if (!_working) Navigator.of(context).pop();
        },
        children: [
          // The page's own Back is the only way on from here.
          if (_expired) ...[
            Semantics(
                liveRegion: true, child: Text(message!, style: type.body)),
          ] else ...[
            if (_authenticatorOff) ...[
              Text(l.twoStepAuthenticatorUnavailable, style: type.body),
              const SizedBox(height: KubusSpace.s13),
            ],
            // The field carries this sentence as its name.
            ExcludeSemantics(child: Text(label, style: type.body)),
            const SizedBox(height: KubusSpace.s21),
            _field(label),
            if (message != null) ...[
              const SizedBox(height: KubusSpace.s13),
              KubusProblemLine(message),
              // The sentence may be the wrong account's: then there is no failure.
              if (_failure?.kind == TwoFactorFailureKind.locked &&
                  _failure!.recoveryCodeAllowed)
                Text(l.twoStepLockedUseRecoveryCode, style: type.body),
            ],
            const SizedBox(height: KubusSpace.s21),
            KubusButton(
              form: true,
              label: l.commonContinue,
              isFullWidth: true,
              isLoading: _busy,
              onPressed: _complete && !_locked ? _submit : null,
            ),
            if (widget.challenge.methods.contains('recovery_code') &&
                !_authenticatorOff) ...[
              const SizedBox(height: KubusSpace.s21),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _working ? null : _switchMode,
                  child: Text(_useRecoveryCode
                      ? l.twoStepChallengeUseApp
                      : l.twoStepChallengeUseRecoveryCode),
                ),
              ),
            ],
            if (_resetOffered && !_noPhone) ...[
              const SizedBox(height: KubusSpace.s8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _working ? null : _noPhoneAtHand,
                  child: Text(l.twoStepChallengeNoPhone),
                ),
              ),
            ],
            if (_resetOffered && _noPhone)
              TwoStepResetSection(
                attempt: accountAttempt,
                challenge: widget.challenge,
                pending: _reset,
                onBusy: (busy) => setState(() => _resetBusy = busy),
                onPending: (value) => setState(() => _reset = value),
                onExpired: () => setState(() => _failure =
                    const TwoFactorFailure(TwoFactorFailureKind.expired)),
              ),
          ],
        ],
      ),
    );
  }
}
