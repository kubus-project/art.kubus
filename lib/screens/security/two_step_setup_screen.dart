import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:kubus_web3_runtime/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth/two_factor_required.dart';
import '../../services/backend_api_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/security/two_step_code_field.dart';
import '../../widgets/security/two_step_entry_page.dart';
import '../../widgets/security/two_step_messages.dart';
import 'two_step_codes_view.dart';
import '../../services/secret_clipboard.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/security/close_on_account_change.dart';
import '../../widgets/security/secure_screen.dart';
import '../../utils/kubus_date_format.dart';

/// Turning two-step sign-in on: the password, the key for the authenticator,
/// a code to prove it, then the recovery codes. The key lives only here.
class TwoStepSetupScreen extends StatefulWidget {
  const TwoStepSetupScreen({super.key, this.launch, this.share});

  /// Replaced in tests.
  final Future<bool> Function(Uri uri)? launch;
  final Future<void> Function(String text)? share;

  @override
  State<TwoStepSetupScreen> createState() => _TwoStepSetupScreenState();
}

class _TwoStepSetupScreenState extends State<TwoStepSetupScreen>
    with CloseOnAccountChange<TwoStepSetupScreen> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _codesView = GlobalKey<TwoStepCodesViewState>();
  String? _secret;
  String? _otpauth;
  List<String>? _codes;
  bool _busy = false;
  bool _showQr = false;
  bool _appMissing = false;
  String? _message;
  int _rejected = 0;

  @override
  void forgetSecrets() {
    _secret = null;
    _otpauth = null;
    _codes = null;
    _password.clear();
    _code.clear();
  }

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  String? _errorCode(Object error) =>
      error is BackendApiRequestException ? error.apiCode : null;

  /// Why the server says this account cannot turn it on yet.
  String _notEligible(AppLocalizations l, Object error) {
    Object? reason;
    DateTime? from;
    try {
      final body =
          jsonDecode((error as BackendApiRequestException).body ?? '') as Map;
      reason = body['reason'];
      from = DateTime.tryParse('${body['eligibleAt']}');
    } catch (_) {
      // The general sentence below.
    }
    return switch (reason) {
      'no_verified_email' => l.securityHubTwoStepNeedsEmail,
      'no_password' => l.securityHubTwoStepNeedsPassword,
      'password_too_new' when from != null =>
        l.securityHubTwoStepPasswordTooNew(
            KubusDateFormat.dMMMy(l.localeName).format(from.toLocal())),
      _ => l.twoStepUnavailable,
    };
  }

  Future<void> _start() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final data =
          await BackendApiService().setupTwoFactor(password: _password.text);
      if (!mounted) return;
      final secret = data['secret'];
      final link = data['otpauthUri'];
      if (secret is! String || link is! String) {
        throw const FormatException('Incomplete setup');
      }
      setState(() {
        _secret = secret;
        _otpauth = link;
        _password.clear();
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      final l = AppLocalizations.of(context)!;
      setState(() {
        _busy = false;
        _message = switch (_errorCode(error)) {
          'REAUTH_FAILED' => l.twoStepWrongPassword,
          'TWO_FACTOR_NOT_ELIGIBLE' => _notEligible(l, error),
          'REAUTH_LOCKED' => twoStepFailureMessage(
              l,
              TwoFactorFailure(TwoFactorFailureKind.locked,
                  retryAfter: TwoFactorFailure.from(error).retryAfter)),
          _ => twoStepFailureMessage(l, TwoFactorFailure.from(error)),
        };
      });
    }
  }

  Future<void> _confirm() async {
    if (_busy || _code.text.length != 6) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final codes = await BackendApiService().enableTwoFactor(code: _code.text);
      if (!mounted) return;
      setState(() {
        _codes = codes;
        _secret = null;
        _otpauth = null;
        _code.clear();
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      final l = AppLocalizations.of(context)!;
      setState(() {
        _busy = false;
        _code.clear();
        if (_errorCode(error) == 'TWO_FACTOR_SETUP_MISSING') {
          _secret = null;
          _otpauth = null;
          _message = l.twoStepSetupExpired;
        } else if (_errorCode(error) == 'TWO_FACTOR_NOT_ELIGIBLE') {
          _message = _notEligible(l, error);
        } else {
          final failure = TwoFactorFailure.from(error);
          if (failure.kind == TwoFactorFailureKind.invalidCode) _rejected++;
          _message = twoStepFailureMessage(l, failure);
        }
      });
    }
  }

  Future<void> _openApp() async {
    var opened = false;
    try {
      opened = await (widget.launch ??
          (uri) => launchUrl(uri, mode: LaunchMode.externalApplication))(
        Uri.parse(_otpauth!),
      );
    } catch (_) {
      // The link holds the secret: nothing of the error is kept or shown.
    }
    if (mounted) setState(() => _appMissing = !opened);
  }

  Future<void> _copyKey() async {
    try {
      await copySecret(_secret!);
    } on SecretNotCopied {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
          content:
              Text(AppLocalizations.of(context)!.twoStepClipboardUnavailable)));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.twoStepKeyCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final codes = _codes;
    return SecureScreen(
      // The password, the key and the codes: the whole time.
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
          step: codes != null
              ? 2
              : _secret != null
                  ? 1
                  : 0,
          solved: codes != null,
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
                      // Leaving is decided: let the page go.
                      setState(() => _codes = null);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (context.mounted) Navigator.of(context).pop(true);
                      });
                    },
                  ),
                ]
              : _secret == null
                  ? _passwordStep(l, type)
                  : _keyStep(l, type),
        ),
      ),
    );
  }

  Widget _error() => Padding(
        padding: const EdgeInsets.only(top: KubusSpace.s13),
        child: KubusProblemLine(_message!),
      );

  List<Widget> _passwordStep(AppLocalizations l, KubusFamilyType type) => [
        Text(l.twoStepProtectsNote, style: type.body),
        const SizedBox(height: KubusSpace.s13),
        Text(l.twoStepSetupOldAppsWarning, style: type.body),
        const SizedBox(height: KubusSpace.s13),
        Text(l.twoStepSetupSessionsNote, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        TextField(
          key: const ValueKey('two_step_password'),
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(labelText: l.commonPassword),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _start(),
        ),
        if (_message != null) _error(),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          label: l.commonContinue,
          isFullWidth: true,
          isLoading: _busy,
          onPressed: _password.text.isEmpty ? null : _start,
        ),
      ];

  List<Widget> _keyStep(AppLocalizations l, KubusFamilyType type) {
    final phone = MediaQuery.sizeOf(context).shortestSide < 600;
    final mobile = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final grouped =
        _secret!.replaceAllMapped(RegExp('.{4}'), (m) => '${m[0]} ').trim();
    return [
      Semantics(
          header: true,
          child: KubusFamilyBrandText(l.twoStepSetupScanTitle,
              style: type.subheading)),
      const SizedBox(height: KubusSpace.s13),
      // The store version carries no drawn code: the key goes over by hand or
      // straight into the authenticator on this phone.
      Text(
        AppConfig.web3Enabled ? l.twoStepSetupScanBody : l.twoStepSetupKeyBody,
        style: type.body,
      ),
      if (AppConfig.web3Enabled) const SizedBox(height: KubusSpace.s21),
      if (!AppConfig.web3Enabled)
        const SizedBox.shrink()
      else if (!phone || _showQr)
        Align(
          alignment: AlignmentDirectional.centerStart,
          // Scanners need dark on light in both themes.
          child: QrImageView(
            key: const ValueKey('two_step_qr'),
            data: _otpauth!,
            size: 220,
            backgroundColor: Colors.white,
          ),
        )
      else
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => setState(() => _showQr = true),
            child: Text(l.twoStepSetupShowQr),
          ),
        ),
      const SizedBox(height: KubusSpace.s21),
      Text(l.twoStepSetupKeyLabel, style: type.small),
      // Not selectable: the system's copy would skip the protected clipboard.
      Text(
        grouped,
        key: const ValueKey('two_step_secret'),
        style: type.subheading.copyWith(fontFamily: type.numeral.fontFamily),
      ),
      const SizedBox(height: KubusSpace.s13),
      if (mobile) ...[
        KubusButton(
          form: true,
          variant: KubusButtonVariant.secondary,
          label: l.twoStepSetupOpenApp,
          isFullWidth: true,
          onPressed: _openApp,
        ),
        if (_appMissing) ...[
          const SizedBox(height: KubusSpace.s8),
          Semantics(
              liveRegion: true,
              child: Text(l.twoStepSetupNoAppFound, style: type.body)),
        ],
        const SizedBox(height: KubusSpace.s8),
      ],
      KubusButton(
        form: true,
        variant: KubusButtonVariant.secondary,
        label: l.twoStepSetupCopyKey,
        isFullWidth: true,
        onPressed: _copyKey,
      ),
      const SizedBox(height: KubusSpace.s8),
      Text(secretClipboardNote(l), style: type.small),
      const SizedBox(height: KubusSpace.s34),
      // The field carries this sentence as its name.
      ExcludeSemantics(
          child: Text(l.twoStepSetupConfirmTitle, style: type.body)),
      const SizedBox(height: KubusSpace.s13),
      TwoStepCodeField(
        controller: _code,
        label: l.twoStepSetupConfirmTitle,
        rejected: _rejected,
        autofocus: false,
        onCompleted: (_) => unawaited(_confirm()),
      ),
      if (_message != null) _error(),
      const SizedBox(height: KubusSpace.s21),
      ListenableBuilder(
        listenable: _code,
        builder: (context, _) => KubusButton(
          form: true,
          label: l.twoStepSetupTurnOn,
          isFullWidth: true,
          isLoading: _busy,
          onPressed: _code.text.length == 6 ? _confirm : null,
        ),
      ),
    ];
  }
}
