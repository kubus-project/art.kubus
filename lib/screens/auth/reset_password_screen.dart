import 'dart:async';

import 'package:flutter/material.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import '../../config/config.dart';
import '../../utils/auth_password_policy.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/auth_entry_shell.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/common/kubus_password_visibility_toggle.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../services/backend_api_service.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    super.key,
    this.token,
  });

  final String? token;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  late final TextEditingController _passwordController;
  late final TextEditingController _confirmController;
  bool _submitting = false;
  bool _completed = false;
  bool _showPassword = false;
  bool _showConfirmPassword = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _passwordController = TextEditingController();
    _confirmController = TextEditingController();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableEmailAuth) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.authEmailSignInDisabled)),
      );
      return;
    }

    final token = (widget.token ?? '').trim();
    if (token.isEmpty) {
      setState(() => _inlineError = l10n.authResetPasswordMissingTokenInline);
      return;
    }

    final password = _passwordController.text;
    final confirm = _confirmController.text;
    if (!AuthPasswordPolicy.isValid(password)) {
      setState(() => _inlineError = l10n.authPasswordPolicyError);
      return;
    }
    if (password != confirm) {
      setState(() => _inlineError = l10n.authPasswordMismatchInline);
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    try {
      await BackendApiService()
          .resetPassword(token: token, newPassword: password);
      if (!mounted) return;
      setState(() => _completed = true);
      _passwordController.clear();
      _confirmController.clear();
    } catch (e) {
      if (!mounted) return;
      // Only a refused link is blamed; anything else leaves it good.
      final refused = e is BackendApiRequestException &&
          (e.statusCode == 400 || e.statusCode == 410);
      final minutes =
          e is BackendApiRequestException ? e.retryAfterMinutes : null;
      setState(() => _inlineError = minutes != null
          ? l10n.authSendAgainInMinutes(minutes)
          : refused
              ? l10n.authResetPasswordFailedInline
              : l10n.authResetPasswordTryAgainInline);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _goToSignIn() {
    Navigator.of(context).pushNamedAndRemoveUntil('/sign-in', (_) => false);
  }

  void _back() => AuthEntryShell.back(context, _goToSignIn);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    final Widget form;
    if (_completed) {
      form = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child:
                Text(l10n.authResetPasswordSuccessToast, style: type.rowTitle),
          ),
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            form: true,
            onPressed: _goToSignIn,
            label: l10n.commonSignIn,
            isFullWidth: true,
          ),
        ],
      );
    } else {
      form = AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _passwordController,
              obscureText: !_showPassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: l10n.commonPassword,
                suffixIcon: KubusPasswordVisibilityToggle(
                  obscured: !_showPassword,
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                ),
              ),
            ),
            const SizedBox(height: KubusSpace.s13),
            TextField(
              controller: _confirmController,
              obscureText: !_showConfirmPassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) {
                if (!_submitting) unawaited(_submit());
              },
              decoration: InputDecoration(
                labelText: l10n.commonConfirmPassword,
                suffixIcon: KubusPasswordVisibilityToggle(
                  obscured: !_showConfirmPassword,
                  onPressed: () => setState(
                    () => _showConfirmPassword = !_showConfirmPassword,
                  ),
                ),
              ),
            ),
            const SizedBox(height: KubusSpace.s21),
            if (_inlineError != null) ...[
              KubusProblemLine(_inlineError!),
              const SizedBox(height: KubusSpace.s13),
            ],
            KubusButton(
              form: true,
              onPressed: _submitting ? null : _submit,
              isLoading: _submitting,
              label: l10n.authResetPasswordSubmitButton,
              isFullWidth: true,
            ),
            const SizedBox(height: KubusSpace.s21),
            Text(l10n.authResetPasswordHighlightOne, style: type.small),
            const SizedBox(height: KubusSpace.s8),
            Text(l10n.authResetPasswordHighlightTwo, style: type.small),
          ],
        ),
      );
    }

    final shell = AuthEntryShell(
      backHeld: _submitting,
      title: l10n.authTitleNewPassword,
      drawing: AuthDrawing.work1,
      lead: _completed ? null : l10n.authResetPasswordSubtitle,
      onBack: _back,
      form: form,
    );
    return PopScope(canPop: !_submitting, child: shell);
  }
}
