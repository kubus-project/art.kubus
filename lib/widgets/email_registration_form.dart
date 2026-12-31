import 'package:art_kubus/widgets/common/kubus_glyph.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_password_visibility_toggle.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';

class EmailRegistrationForm extends StatefulWidget {
  const EmailRegistrationForm({
    super.key,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.submitLabel,
    required this.submittingLabel,
    this.usernameController,
    this.usernameError,
    this.emailError,
    this.passwordError,
    this.confirmPasswordError,
    this.onSubmit,
    this.isSubmitting = false,
    this.compact = false,
    this.requireUsername = false,
    this.showUsernameInCompact = false,
    this.showUsername = true,
    this.showEmailField = true,
    this.autofocusEmail = false,
    this.passwordVisibilityResetVersion = 0,
    this.glyph = KubusGlyph.invite,
    this.problem,
  });

  /// What stopped the last send, said directly above the button.
  final String? problem;

  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final TextEditingController? usernameController;

  final String submitLabel;
  final String submittingLabel;
  final KubusGlyph glyph;

  final String? usernameError;
  final String? emailError;
  final String? passwordError;
  final String? confirmPasswordError;

  final VoidCallback? onSubmit;
  final bool isSubmitting;
  final bool compact;
  final bool requireUsername;
  final bool showUsernameInCompact;
  final bool showUsername;
  final bool showEmailField;
  final bool autofocusEmail;
  final int passwordVisibilityResetVersion;

  @override
  State<EmailRegistrationForm> createState() => _EmailRegistrationFormState();
}

class _EmailRegistrationFormState extends State<EmailRegistrationForm> {
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _confirmPasswordFocusNode = FocusNode();
  final _usernameFocusNode = FocusNode();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void didUpdateWidget(covariant EmailRegistrationForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.passwordVisibilityResetVersion !=
        widget.passwordVisibilityResetVersion) {
      _obscurePassword = true;
      _obscureConfirmPassword = true;
      _passwordFocusNode.unfocus();
      _confirmPasswordFocusNode.unfocus();
    }
  }

  @override
  void dispose() {
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _confirmPasswordFocusNode.dispose();
    _usernameFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const fieldSpacing = KubusSpace.s13;
    final asksUsername = widget.showUsername &&
        widget.usernameController != null &&
        (!widget.compact || widget.showUsernameInCompact);

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showEmailField) ...[
            TextField(
              controller: widget.emailController,
              focusNode: _emailFocusNode,
              autofocus: widget.autofocusEmail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _passwordFocusNode.requestFocus(),
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              decoration: _decoration(
                labelText: l10n.commonEmail,
                errorText: widget.emailError,
              ),
            ),
            SizedBox(height: fieldSpacing),
          ],
          TextField(
            controller: widget.passwordController,
            focusNode: _passwordFocusNode,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => _confirmPasswordFocusNode.requestFocus(),
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: _decoration(
              labelText: l10n.commonPassword,
              errorText: widget.passwordError,
              suffixIcon: KubusPasswordVisibilityToggle(
                obscured: _obscurePassword,
                onPressed: () {
                  setState(() => _obscurePassword = !_obscurePassword);
                },
              ),
            ),
          ),
          SizedBox(height: fieldSpacing),
          TextField(
            controller: widget.confirmPasswordController,
            focusNode: _confirmPasswordFocusNode,
            obscureText: _obscureConfirmPassword,
            textInputAction:
                asksUsername ? TextInputAction.next : TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) {
              if (asksUsername) {
                _usernameFocusNode.requestFocus();
                return;
              }
              widget.onSubmit?.call();
            },
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: _decoration(
              labelText: l10n.commonConfirmPassword,
              errorText: widget.confirmPasswordError,
              suffixIcon: KubusPasswordVisibilityToggle(
                obscured: _obscureConfirmPassword,
                onPressed: () {
                  setState(
                      () => _obscureConfirmPassword = !_obscureConfirmPassword);
                },
              ),
            ),
          ),
          if (asksUsername) ...[
            SizedBox(height: fieldSpacing),
            TextField(
              controller: widget.usernameController,
              focusNode: _usernameFocusNode,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.username],
              onSubmitted: (_) => widget.onSubmit?.call(),
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              decoration: _decoration(
                labelText: widget.requireUsername
                    ? l10n.profileEditUsernameLabel
                    : l10n.commonUsernameOptional,
                hintText: widget.requireUsername
                    ? l10n.profileEditUsernameHint
                    : null,
                errorText: widget.usernameError,
              ),
            ),
          ],
          const SizedBox(height: KubusSpace.s21),
          if (widget.problem != null) ...[
            KubusProblemLine(widget.problem!),
            const SizedBox(height: KubusSpace.s13),
          ],
          KubusButton(
            form: true,
            onPressed: widget.isSubmitting ? null : widget.onSubmit,
            isLoading: widget.isSubmitting,
            glyph: widget.isSubmitting ? null : widget.glyph,
            label: widget.isSubmitting
                ? widget.submittingLabel
                : widget.submitLabel,
            isFullWidth: true,
          ),
          if (widget.compact) const SizedBox(height: KubusSpacing.xs),
        ],
      ),
    );
  }

  InputDecoration _decoration({
    required String labelText,
    String? hintText,
    String? errorText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      errorText: errorText,
      errorMaxLines: 3,
      suffixIcon: suffixIcon,
    );
  }
}
