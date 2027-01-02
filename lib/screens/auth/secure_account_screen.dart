import 'dart:async';

import 'package:art_kubus/widgets/common/kubus_glyph.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/auth_password_policy.dart';
import 'package:art_kubus/utils/kubus_failure.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/app_mode_unavailable_state.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/email_registration_form.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/security/close_on_account_change.dart';
import '../../widgets/security/recent_sign_in_sheet.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import 'package:provider/provider.dart';

class SecureAccountScreen extends StatefulWidget {
  const SecureAccountScreen({super.key});

  @override
  State<SecureAccountScreen> createState() => _SecureAccountScreenState();
}

enum _SecureAccountMode {
  loading,
  loadError,
  addEmailAndPassword,
  addPasswordOnly,
  secured,
}

class _SecureAccountScreenState extends State<SecureAccountScreen>
    with CloseOnAccountChange<SecureAccountScreen> {
  @override
  void forgetSecrets() {
    _emailController.clear();
    _passwordController.clear();
    _confirmPasswordController.clear();
    _accountEmail = null;
    _mode = _SecureAccountMode.loadError;
  }

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  _SecureAccountMode _mode = _SecureAccountMode.loading;
  bool _isSubmitting = false;
  bool _isResending = false;
  bool _verificationSent = false;
  bool _emailVerified = false;
  // Server status of this secure-account step (email to verify), not the signed-in identity.
  String? _accountEmail;

  String? _emailError;
  String? _passwordError;
  String? _confirmPasswordError;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadStatus());
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String _resolveWalletAddress() {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final direct = (walletProvider.currentWalletAddress ?? '').trim();
    if (direct.isNotEmpty) return direct;
    final fromProfile =
        (profileProvider.heldProfile?.walletAddress ?? '').trim();
    if (fromProfile.isNotEmpty) return fromProfile;
    return '';
  }

  Future<void> _loadStatus() async {
    final attempt = AuthAttempt();
    try {
      final api = BackendApiService();
      final status = await attempt.run(() => api.getAccountSecurityStatus());
      if (!mounted) return;
      if (!attempt.current || status.isEmpty) {
        setState(() => _mode = _SecureAccountMode.loadError);
        return;
      }
      _applyStatus(status);
    } catch (_) {
      if (mounted) setState(() => _mode = _SecureAccountMode.loadError);
    }
  }

  void _applyStatus(Map<String, dynamic> status) {
    final hasEmail = status['hasEmail'] == true;
    final hasPassword = status['hasPassword'] == true;
    final email = hasEmail ? (status['email'] ?? '').toString().trim() : '';
    if (email.isNotEmpty) {
      _emailController.text = email;
    }

    if (!mounted) return;
    setState(() {
      _accountEmail = email.isNotEmpty ? email : null;
      _emailVerified = status['emailVerified'] == true;
      _mode = hasEmail
          ? (hasPassword
              ? _SecureAccountMode.secured
              : _SecureAccountMode.addPasswordOnly)
          : _SecureAccountMode.addEmailAndPassword;
    });
  }

  void _clearErrors() {
    _emailError = null;
    _passwordError = null;
    _confirmPasswordError = null;
    _inlineError = null;
  }

  /// The page's own words for a failed submit. The server's sentence is never
  /// shown, and nothing says that an address is taken.
  String _submitFailure(AppLocalizations l10n, Object error,
      {required bool addingEmail}) {
    final kind = classifyKubusFailure(error);
    if (kind == KubusFailureKind.network || kind == KubusFailureKind.offline) {
      return l10n.commonNetworkErrorToast;
    }
    if (error is BackendApiRequestException) {
      final minutes = error.retryAfterMinutes;
      if (minutes != null) return l10n.authSendAgainInMinutes(minutes);
      if (addingEmail && (error.statusCode == 400 || error.statusCode == 409)) {
        return l10n.authSecureAccountAddRefusedInline;
      }
    }
    return l10n.commonSomethingWentWrong;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;
    final needsEmail = _mode == _SecureAccountMode.addEmailAndPassword;
    final emailLooksValid =
        !needsEmail || (email.contains('@') && email.contains('.'));
    final passwordOk = AuthPasswordPolicy.isValid(password);
    final confirmOk = password == confirm;

    setState(() {
      _emailError = emailLooksValid || !needsEmail
          ? null
          : l10n.authEnterValidEmailInline;
      _passwordError = passwordOk ? null : l10n.authPasswordPolicyError;
      _confirmPasswordError =
          confirmOk ? null : l10n.authPasswordMismatchInline;
      _inlineError = null;
    });

    if (!emailLooksValid || !passwordOk || !confirmOk) return;

    final attempt = AuthAttempt(accountHeld: kubusAccountHeld(context));
    setState(() => _isSubmitting = true);
    try {
      final api = BackendApiService();
      if (_mode == _SecureAccountMode.addPasswordOnly) {
        try {
          await api.ensureAuthLoaded().timeout(const Duration(seconds: 8));
        } catch (_) {
          // The authenticated request below performs its own session check.
        }
        if (!mounted || !attempt.current) return;
        final response = await runWithRecentSignIn(
            context, () => api.addPasswordToCurrentAccount(password: password),
            attempt: attempt);
        if (!mounted || !attempt.current) return;
        final payload = response['data'] is Map<String, dynamic>
            ? response['data'] as Map<String, dynamic>
            : response;
        final securityStatus = payload['securityStatus'] is Map<String, dynamic>
            ? payload['securityStatus'] as Map<String, dynamic>
            : <String, dynamic>{};
        _passwordController.clear();
        _confirmPasswordController.clear();
        _clearErrors();
        _applyStatus(securityStatus);
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.authSecureAccountPasswordAddedToast)),
        );
      } else {
        final walletAddress = _resolveWalletAddress();
        try {
          await api
              .ensureAuthLoaded(
                walletAddress: walletAddress.isEmpty ? null : walletAddress,
              )
              .timeout(const Duration(seconds: 8));
        } catch (_) {
          // The authenticated request below performs its own session check.
        }

        if (!mounted || !attempt.current) return;
        var sessionEpoch = api.authSessionEpoch;
        final response = await runWithRecentSignIn(context, () {
          sessionEpoch = api.authSessionEpoch;
          return api.registerWithEmail(
            email: email,
            password: password,
            walletAddress: walletAddress.isEmpty ? null : walletAddress,
            includeAuth: true,
          );
        }, attempt: attempt);
        if (!mounted || !attempt.current) return;
        await api.syncSecureAccountStatusFromResponse(
          response,
          sessionEpoch: sessionEpoch,
        );
        final payload = response['data'] is Map<String, dynamic>
            ? response['data'] as Map<String, dynamic>
            : response;
        final securityStatus = payload['securityStatus'] is Map<String, dynamic>
            ? payload['securityStatus'] as Map<String, dynamic>
            : <String, dynamic>{};
        final emailVerificationSent = payload['emailVerificationSent'] == true;
        if (!mounted || !attempt.current) return;
        if (payload['requiresEmailVerification'] == false) {
          _emailController.clear();
          _passwordController.clear();
          _confirmPasswordController.clear();
          _clearErrors();
          setState(() => _verificationSent = false);
          _applyStatus(securityStatus);
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.authSecureAccountPasswordAddedToast)),
          );
        } else if (emailVerificationSent) {
          setState(() => _verificationSent = true);
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.authVerifyEmailRegistrationToast)),
          );
        } else {
          setState(() {
            _verificationSent = false;
            _inlineError = l10n.authVerifyEmailNotSent;
          });
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SecureAccountScreen: submit failed (${e.runtimeType})');
      }
      // Closing the question "Sign in again" is an answer, not a failure.
      if (!mounted || !attempt.current || isRecentSignInRequired(e)) return;
      setState(() => _inlineError = _submitFailure(l10n, e,
          addingEmail: _mode == _SecureAccountMode.addEmailAndPassword));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _resendVerification() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (_isResending) return;
    final email = (_accountEmail ?? _emailController.text).trim();
    if (email.isEmpty) return;
    setState(() {
      _isResending = true;
      _inlineError = null;
    });
    try {
      final sessionEpoch = BackendApiService().authSessionEpoch;
      final response = await BackendApiService()
          .resendEmailVerificationForCurrentAccount(email: email);
      await BackendApiService().syncSecureAccountStatusFromResponse(
        response,
        fetchIfMissing: false,
        sessionEpoch: sessionEpoch,
      );
      final payload = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      final emailVerificationSent = payload['emailVerificationSent'] == true;
      // The server's sentence is English only and is never shown.
      if (!mounted) return;
      if (emailVerificationSent) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.authVerifyEmailResendToast)),
        );
      } else if (payload['requiresEmailVerification'] == false) {
        // Nothing left to verify: the page says so itself.
        setState(() {
          _emailVerified = true;
          _verificationSent = false;
          _mode = _SecureAccountMode.secured;
        });
      } else {
        setState(() => _inlineError = l10n.authVerifyEmailResendFailedInline);
      }
    } catch (e) {
      if (!mounted) return;
      final minutes =
          e is BackendApiRequestException ? e.retryAfterMinutes : null;
      setState(() => _inlineError = minutes == null
          ? l10n.authVerifyEmailResendFailedInline
          : l10n.authSendAgainInMinutes(minutes));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  void _close() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    navigator.pushReplacementNamed('/main');
  }

  Widget _buildSuccessState(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._errorLines(),
        KubusButton(
          form: true,
          onPressed: _isResending ? null : _close,
          label: l10n.commonDone,
          isFullWidth: true,
        ),
        const SizedBox(height: KubusSpace.s8),
        TextButton(
          onPressed: _isResending ? null : _resendVerification,
          child: Text(
            _isResending
                ? l10n.commonWorking
                : l10n.authVerifyEmailResendButton,
          ),
        ),
      ],
    );
  }

  Widget _buildSecuredState(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._accountEmailLine(),
        ..._errorLines(),
        KubusButton(
          form: true,
          onPressed: _isResending ? null : _close,
          label: l10n.commonContinue,
          isFullWidth: true,
        ),
        if (!_emailVerified) ...[
          const SizedBox(height: KubusSpace.s8),
          TextButton(
            onPressed: _isResending ? null : _resendVerification,
            child: Text(
              _isResending
                  ? l10n.commonWorking
                  : l10n.authVerifyEmailResendButton,
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _errorLines() {
    if (_inlineError == null) return const <Widget>[];
    return <Widget>[
      KubusProblemLine(_inlineError!),
      const SizedBox(height: KubusSpace.s13),
    ];
  }

  /// The address the account already has, as plain words.
  List<Widget> _accountEmailLine() {
    final email = (_accountEmail ?? _emailController.text).trim();
    if (email.isEmpty) return const <Widget>[];
    return <Widget>[
      Text(email, style: KubusFamilyType.of(context).rowTitle),
      const SizedBox(height: KubusSpace.s13),
    ];
  }

  Widget _buildFormState(AppLocalizations l10n) {
    final passwordOnly = _mode == _SecureAccountMode.addPasswordOnly;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (passwordOnly) ..._accountEmailLine(),
        EmailRegistrationForm(
          emailController: _emailController,
          passwordController: _passwordController,
          confirmPasswordController: _confirmPasswordController,
          submitLabel: passwordOnly
              ? l10n.authSecureAccountAddPasswordButton
              : l10n.authSecureAccountButton,
          submittingLabel: l10n.commonWorking,
          glyph: KubusGlyph.lock,
          isSubmitting: _isSubmitting,
          onSubmit: _submit,
          compact: true,
          showUsername: false,
          showEmailField: !passwordOnly,
          emailError: _emailError,
          passwordError: _passwordError,
          confirmPasswordError: _confirmPasswordError,
          problem: _inlineError,
        ),
        const SizedBox(height: KubusSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _isSubmitting || _isResending ? null : _close,
            child: Text(l10n.commonSkipForNow),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadErrorState(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KubusProblemLine(l10n.commonDidNotLoad),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          onPressed: () {
            setState(() {
              _mode = _SecureAccountMode.loading;
              _inlineError = null;
            });
            unawaited(_loadStatus());
          },
          label: l10n.commonRetry,
          isFullWidth: true,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final appModeProvider = context.watch<AppModeProvider?>();
    final isIpfsFallbackMode = appModeProvider?.isIpfsFallbackMode ?? false;

    var title = l10n.commonPassword;
    String? lead;
    final Widget body;
    if (_mode == _SecureAccountMode.loadError) {
      body = _buildLoadErrorState(l10n);
    } else if (isIpfsFallbackMode) {
      body = AppModeUnavailableState(
        title: l10n.stateUnsupportedTitle,
      );
    } else if (_verificationSent) {
      title = l10n.authTitleVerify;
      final sentTo = (_accountEmail ?? _emailController.text).trim();
      lead = <String>[
        if (sentTo.isNotEmpty) l10n.authVerifyEmailSentTo(sentTo),
        l10n.authSecureAccountVerificationSentSubtitle,
      ].join(' ');
      body = _buildSuccessState(l10n);
    } else if (_mode == _SecureAccountMode.loading) {
      // On the column's edge, with what is being waited for.
      body = Row(
        children: [
          const InlineLoading(width: 34, height: 34),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Text(
              l10n.authSecureAccountChecking,
              style: KubusFamilyType.of(context).body,
            ),
          ),
        ],
      );
    } else if (_mode == _SecureAccountMode.secured) {
      title = l10n.authTitleDone;
      lead = _emailVerified
          ? l10n.authSecureAccountSecuredVerifiedSubtitle
          : l10n.authSecureAccountSecuredUnverifiedSubtitle;
      body = _buildSecuredState(l10n);
    } else {
      final passwordOnly = _mode == _SecureAccountMode.addPasswordOnly;
      lead = passwordOnly
          ? l10n.authSecureAccountFormAddPasswordSubtitle
          : l10n.authSecureAccountFormDefaultSubtitle;
      body = _buildFormState(l10n);
    }

    // While a request is out the page is not left.
    final busy = _isSubmitting || _isResending;
    return PopScope(
      canPop: !busy,
      child: AuthEntryShell(
        title: title,
        lead: lead,
        onBack: _close,
        backHeld: busy,
        drawing: AuthDrawing.work3,
        form: body,
      ),
    );
  }
}
