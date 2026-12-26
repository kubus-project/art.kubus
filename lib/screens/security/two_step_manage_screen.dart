import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/auth/two_factor_required.dart';
import '../../services/backend_api_service.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/security/recent_sign_in_sheet.dart';
import '../../widgets/security/two_step_code_field.dart';
import '../../widgets/security/two_step_cube_wall.dart';
import '../../widgets/security/two_step_entry_page.dart';
import '../../widgets/security/two_step_messages.dart';
import 'two_step_codes_view.dart';
import '../../widgets/security/close_on_account_change.dart';
import '../../widgets/security/secure_screen.dart';

enum TwoStepTask { newCodes, turnOff }

/// New recovery codes (a current code), or turning two-step sign-in off (the
/// password and a code or a recovery code).
class TwoStepManageScreen extends StatefulWidget {
  const TwoStepManageScreen(
      {super.key,
      required this.task,
      this.share,
      this.recoveryOnly = false,
      this.eligibleAt});

  final TwoStepTask task;

  /// The server cannot check authenticator codes: a recovery code only.
  final bool recoveryOnly;

  /// The server's time for turning off protection after a password reset.
  final DateTime? eligibleAt;
  final Future<void> Function(String text)? share;

  @override
  State<TwoStepManageScreen> createState() => _TwoStepManageScreenState();
}

class _TwoStepManageScreenState extends State<TwoStepManageScreen>
    with CloseOnAccountChange<TwoStepManageScreen> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _recoveryCode = TextEditingController();
  final _codesView = GlobalKey<TwoStepCodesViewState>();
  late bool _useRecoveryCode = widget.recoveryOnly;
  bool _busy = false;
  AuthAttempt? _confirmed;
  bool _solved = false;
  String? _message;

  /// Whether [_message] says what to do next and reports no problem.
  bool _messageIsNotice = false;
  DateTime? _cooldownNoticeAt;
  DateTime? _cooldownUntil;
  Timer? _cooldownTimer;
  int _rejected = 0;
  List<String>? _codes;

  bool get _off => widget.task == TwoStepTask.turnOff;
  bool get _cooldownActive =>
      _cooldownUntil != null && _cooldownUntil!.isAfter(DateTime.now());

  @override
  void initState() {
    super.initState();
    _setPasswordCooldown(widget.eligibleAt);
  }

  void _setPasswordCooldown(DateTime? eligibleAt) {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _cooldownNoticeAt = eligibleAt?.toLocal();
    final local = _cooldownNoticeAt;
    if (local == null || !local.isAfter(DateTime.now())) {
      _cooldownUntil = null;
      return;
    }
    _cooldownUntil = local;
    _cooldownTimer = Timer(local.difference(DateTime.now()), () {
      if (!mounted) return;
      setState(() {
        _cooldownUntil = null;
        _cooldownTimer = null;
      });
    });
  }

  @override
  void forgetSecrets() {
    _confirmed?.cancel();
    _confirmed = null;
    _codes = null;
    _password.clear();
    _code.clear();
    _recoveryCode.clear();
  }

  @override
  void dispose() {
    _confirmed?.cancel();
    _cooldownTimer?.cancel();
    _password.dispose();
    _code.dispose();
    _recoveryCode.dispose();
    super.dispose();
  }

  String get _normalizedRecoveryCode =>
      _recoveryCode.text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');

  bool get _complete =>
      (!_off || _password.text.isNotEmpty) &&
      (_useRecoveryCode
          ? _normalizedRecoveryCode.length == 10
          : _code.text.length == 6);

  Future<void> _submit() async {
    if (_busy || !_complete || _cooldownActive) return;
    setState(() {
      _busy = true;
      _message = null;
      _cooldownNoticeAt = null;
      _cooldownUntil = null;
      _cooldownTimer?.cancel();
      _cooldownTimer = null;
    });
    final retry = _confirmed;
    _confirmed = null;
    final attempt = retry ?? AuthAttempt();
    final api = BackendApiService();
    try {
      if (_off) {
        await attempt.run(() => api.disableTwoFactor(
              password: _password.text,
              code: _useRecoveryCode ? null : _code.text,
              recoveryCode: _useRecoveryCode ? _normalizedRecoveryCode : null,
            ));
        if (!mounted || !attempt.current) return;
        setState(() => _solved = true);
        await showTwoStepCubeArriving(context);
        if (mounted && attempt.current) Navigator.of(context).pop(true);
      } else {
        Future<List<String>> request() =>
            api.regenerateTwoFactorRecoveryCodes(code: _code.text);
        final codes = retry == null
            ? await attempt.run(request)
            : await attempt.retry(request, open: () => mounted);
        if (!mounted || !attempt.current) return;
        setState(() {
          _busy = false;
          _codes = codes;
        });
      }
    } catch (error) {
      if (!mounted || !attempt.current) return;
      final l = AppLocalizations.of(context)!;
      final cooldown = TwoFactorPasswordCooldown.tryParse(error);
      if (cooldown != null) {
        _code.clear();
        setState(() {
          _busy = false;
          _message = null;
          _setPasswordCooldown(cooldown.eligibleAt);
        });
        return;
      }
      if (isRecentSignInRequired(error)) {
        // Signing in again uses a code; the typed one cannot be sent after it.
        final confirmed = retry == null &&
            await showRecentSignInSheet(context, attempt: attempt);
        if (!mounted || !attempt.sameSession) {
          attempt.cancel();
          return;
        }
        if (confirmed) _confirmed = attempt;
        setState(() {
          _busy = false;
          _code.clear();
          _messageIsNotice = confirmed;
          // Left without signing in: nothing failed.
          _message = confirmed
              ? l.twoStepNewCodeAfterSignIn
              : retry == null
                  ? null
                  : l.reauthSheetFailed;
        });
        return;
      }
      final errorCode =
          error is BackendApiRequestException ? error.apiCode : null;
      setState(() {
        _busy = false;
        _code.clear();
        _cooldownNoticeAt = null;
        _cooldownUntil = null;
        _cooldownTimer?.cancel();
        _cooldownTimer = null;
        final failure = TwoFactorFailure.from(error);
        if (failure.kind == TwoFactorFailureKind.invalidCode) _rejected++;
        _messageIsNotice = false;
        _message = switch (errorCode) {
          'REAUTH_FAILED' => l.twoStepWrongPassword,
          'REAUTH_LOCKED' => twoStepFailureMessage(
              l,
              TwoFactorFailure(TwoFactorFailureKind.locked,
                  retryAfter: failure.retryAfter)),
          _ => twoStepFailureMessage(l, failure),
        };
      });
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final codes = _codes;
    return SecureScreen(
      // The password and the codes are typed or shown the whole time.
      active: true,
      child: PopScope(
        canPop: !_busy && codes == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && codes != null) {
            unawaited(_codesView.currentState?.leave());
          }
        },
        child: TwoStepEntryPage(
          entryControls: false,
          step: codes == null ? 0 : 1,
          solved: _solved || codes != null,
          title:
              codes == null ? l.twoStepChallengeHeading : l.twoStepCodesHeading,
          onBack: () {
            if (_busy) return;
            if (codes != null) {
              unawaited(_codesView.currentState?.leave());
            } else {
              Navigator.of(context).pop();
            }
          },
          children: codes != null
              ? [
                  TwoStepCodesView(
                    key: _codesView,
                    codes: codes,
                    share: widget.share,
                    onDone: () {
                      setState(() => _codes = null);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (context.mounted) Navigator.of(context).pop(true);
                      });
                    },
                  ),
                ]
              : _form(l, type),
        ),
      ),
    );
  }

  List<Widget> _form(AppLocalizations l, KubusFamilyType type) {
    final cooldownAt = _cooldownNoticeAt;
    final cooldown = cooldownAt == null
        ? null
        : l.securityHubTwoStepPasswordCooldown(
            KubusDateFormat.dateTime(cooldownAt, locale: l.localeName));
    final codeLabel = _useRecoveryCode
        ? l.twoStepRecoveryCodeLabel
        : l.twoStepSetupConfirmTitle;
    return [
      if (_off) ...[
        Semantics(
            header: true,
            child: Text(l.twoStepTurnOffTitle, style: type.subheading)),
        const SizedBox(height: KubusSpace.s13),
      ],
      Text(_off ? l.twoStepTurnOffBody : l.twoStepNewCodesBody,
          style: type.body),
      const SizedBox(height: KubusSpace.s21),
      if (_off) ...[
        TextField(
          key: const ValueKey('two_step_password'),
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(labelText: l.commonPassword),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: KubusSpace.s21),
      ],
      if (_useRecoveryCode)
        TextField(
          key: const ValueKey('two_step_recovery_field'),
          controller: _recoveryCode,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: codeLabel),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        )
      else
        TwoStepCodeField(
          controller: _code,
          label: codeLabel,
          rejected: _rejected,
          autofocus: !_off,
          // Turning off is a decision: it waits for the button.
          onCompleted: (_) => setState(() {}),
        ),
      if (cooldown != null) ...[
        const SizedBox(height: KubusSpace.s13),
        Semantics(
          liveRegion: true,
          child: Text(cooldown, style: type.body),
        ),
      ] else if (_message != null) ...[
        const SizedBox(height: KubusSpace.s13),
        if (_messageIsNotice)
          Semantics(
            liveRegion: true,
            child: Text(_message!, style: type.body),
          )
        else
          KubusProblemLine(_message!),
      ],
      const SizedBox(height: KubusSpace.s21),
      KubusButton(
        form: true,
        variant:
            _off ? KubusButtonVariant.destructive : KubusButtonVariant.primary,
        label: _off ? l.securityHubTwoStepTurnOffAction : l.commonContinue,
        isFullWidth: true,
        isLoading: _busy,
        onPressed: _complete && !_cooldownActive ? _submit : null,
      ),
      if (_off && !widget.recoveryOnly) ...[
        const SizedBox(height: KubusSpace.s21),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _useRecoveryCode = !_useRecoveryCode;
                      _message = null;
                      _code.clear();
                      _recoveryCode.clear();
                    }),
            child: Text(_useRecoveryCode
                ? l.twoStepChallengeUseApp
                : l.twoStepChallengeUseRecoveryCode),
          ),
        ),
      ],
    ];
  }
}
