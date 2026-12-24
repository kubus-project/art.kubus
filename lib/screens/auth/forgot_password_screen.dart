import 'dart:async';

import 'package:flutter/material.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import '../../config/config.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/auth_entry_shell.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../services/backend_api_service.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _emailController;
  bool _submitting = false;
  bool _submitted = false;
  String? _inlineError;
  bool _sentAgain = false;

  /// Set while the server refuses another mail; minutes, as said on the page.
  int? _waitMinutes;
  Timer? _waitTimer;

  @override
  void initState() {
    super.initState();
    _emailController =
        TextEditingController(text: (widget.initialEmail ?? '').trim());
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _waitMinutes != null) return;
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableEmailAuth) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.authEmailSignInDisabled)),
      );
      return;
    }
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _inlineError = l10n.authForgotPasswordEnterEmailInline);
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
      _sentAgain = false;
    });
    try {
      await BackendApiService().forgotPassword(email: email);
      if (!mounted) return;
      setState(() {
        _sentAgain = _submitted;
        _submitted = true;
      });
    } catch (e) {
      if (!mounted) return;
      final wait = e is BackendApiRequestException && e.statusCode == 429
          ? e.retryAfter
          : null;
      if (wait == null) {
        setState(() => _inlineError = l10n.authForgotPasswordFailedInline);
        return;
      }
      _waitTimer = Timer(wait, () {
        if (mounted) setState(() => _waitMinutes = null);
      });
      setState(
          () => _waitMinutes = (wait.inSeconds / 60).ceil().clamp(1, 1440));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _goToSignIn() {
    final email = _emailController.text.trim();
    Navigator.of(context).pushNamedAndRemoveUntil(
      '/sign-in',
      (_) => false,
      arguments: email.isEmpty ? null : <String, Object?>{'email': email},
    );
  }

  void _back() => AuthEntryShell.back(context, _goToSignIn);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final help = <Widget>[
      const SizedBox(height: KubusSpace.s21),
      Text(l10n.authForgotPasswordHighlightOne, style: type.small),
      const SizedBox(height: KubusSpace.s8),
      Text(l10n.authForgotPasswordHighlightTwo, style: type.small),
    ];
    final error = _inlineError == null
        ? const <Widget>[]
        : <Widget>[
            KubusProblemLine(_inlineError!),
            const SizedBox(height: KubusSpace.s13),
          ];

    final shell = AuthEntryShell(
      backHeld: _submitting,
      title: l10n.authTitleNewPassword,
      drawing: AuthDrawing.work1,
      lead: _submitted
          ? l10n.authForgotPasswordSentToast
          : l10n.authForgotPasswordSubtitle,
      announceLead: _submitted,
      onBack: _back,
      footer: <Widget>[
        if (_submitted)
          TextButton(
            // Back to the sign-in that sent them here, with its redirect.
            onPressed: _submitting ? null : _back,
            child: Text(l10n.commonSignIn),
          ),
      ],
      form: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_submitted) ...[
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.send,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) {
                if (!_submitting) unawaited(_submit());
              },
              decoration: InputDecoration(labelText: l10n.commonEmail),
            ),
            const SizedBox(height: KubusSpace.s21),
          ],
          ...error,
          if (_sentAgain || _waitMinutes != null) ...[
            if (_waitMinutes != null)
              KubusProblemLine(l10n.authSendAgainInMinutes(_waitMinutes!))
            else
              Semantics(
                liveRegion: true,
                child: Text(l10n.authSentAgain, style: type.body),
              ),
            const SizedBox(height: KubusSpace.s13),
          ],
          if (_submitted)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _submitting || _waitMinutes != null ? null : _submit,
                child:
                    Text(_submitting ? l10n.commonWorking : l10n.authSendAgain),
              ),
            )
          else
            KubusButton(
              form: true,
              onPressed: _submitting || _waitMinutes != null ? null : _submit,
              isLoading: _submitting,
              label: l10n.authForgotPasswordSendButton,
              isFullWidth: true,
            ),
          ...help,
        ],
      ),
    );
    return PopScope(canPop: !_submitting, child: shell);
  }
}
