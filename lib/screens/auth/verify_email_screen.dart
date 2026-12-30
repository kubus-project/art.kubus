import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../providers/deferred_onboarding_provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import '../../config/config.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/auth_entry_shell.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../services/backend_api_service.dart';
import '../../services/auth/auth_verification_response_reader.dart';
import '../../services/onboarding_state_service.dart';
import 'email_verification_success_screen.dart';
import '../../services/telemetry/telemetry_service.dart';
import 'two_factor_challenge_screen.dart';

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({
    super.key,
    this.email,
    this.token,
    this.mailNotSent = false,
    this.isWebForTesting,
  });

  final String? email;
  final String? token;

  /// Overrides platform detection in route tests.
  final bool? isWebForTesting;

  /// The server said the registration mail did not leave.
  final bool mailNotSent;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool get _isWeb => widget.isWebForTesting ?? kIsWeb;

  late final TextEditingController _emailController;
  bool _verifying = false;
  bool _verified = false;
  String? _verifiedAddress;
  bool _resending = false;
  bool _checkingStatus = false;
  String? _inlineError;

  /// The person says they opened the link and the server has not seen it: a
  /// state, not a failure.
  bool _notYet = false;
  late bool _mailNotSent = widget.mailNotSent;

  /// The first mail did not leave and the server does not say whether the next
  /// one did: only then the page speaks conditionally.
  bool _mailUnknown = false;

  /// A request is out: the page is not left and nothing else is started.
  bool get _busy => _verifying || _resending || _checkingStatus;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context
        .read<DeferredOnboardingProvider?>()
        ?.trackAccountStep(ModalRoute.of(context));
  }

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: (widget.email ?? '').trim());
    unawaited(TelemetryService().trackEmailVerificationViewed());
    final token = (widget.token ?? '').trim();
    if (token.isNotEmpty) {
      unawaited(_verifyToken(token));
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  /// The emailed link did not work; only a new one helps.
  bool _linkDead = false;

  /// The link could not be checked; the same link may still work.
  bool _checkFailed = false;

  Future<void> _verifyToken(String token) async {
    if (_verifying || _verified) return;
    setState(() {
      _verifying = true;
      _checkFailed = false;
      _inlineError = null;
    });
    final api = BackendApiService();
    var sessionEpoch = api.authSessionEpoch;
    var unknownSession = false;
    try {
      // A link opened on a cold start must know who is signed in already. In a
      // new tab only the browser's own session can say, so it is read before
      // the link is used up. Reading it moves the epoch, so that is taken after.
      if (_isWeb) {
        try {
          await api.restoreBrowserSessionForStart();
        } catch (_) {
          unknownSession = true;
        }
        if (!mounted) return;
        sessionEpoch = api.authSessionEpoch;
        unknownSession = unknownSession || api.browserSessionRestoreUnavailable;
      } else {
        await api.loadAuthToken();
        if (!mounted) return;
        sessionEpoch = api.authSessionEpoch;
      }
      // A credential that names nobody cannot be shown to be this account's.
      unknownSession = unknownSession || api.isSessionUnnamed;
      if (!mounted) return;
      // Null: the address is confirmed, but the second step was left, so
      // there is no session.
      final response = await signInThroughSecondStep(
        context,
        () => api.verifyEmail(token: token),
      );
      if (!mounted || sessionEpoch != api.authSessionEpoch) return;
      if (response == null) {
        _showSignInUnfinished();
        return;
      }

      final email = AuthVerificationResponseReader.email(response);
      final responseAccount =
          AuthVerificationResponseReader.accountKey(response);
      final currentAccount = api.authAccountKey;
      final anotherAccount =
          unknownSession || api.isResponseForAnotherAccount(response);
      final sameSessionAccount = !anotherAccount &&
          currentAccount.isNotEmpty &&
          responseAccount.isNotEmpty &&
          currentAccount == responseAccount;
      final sessionEstablished =
          AuthVerificationResponseReader.token(response).isNotEmpty;

      var registrationStartedHere = false;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted || sessionEpoch != api.authSessionEpoch) return;
        // Asked for the account the link named: a registration kept on this
        // device is found by its address, whoever is signed in.
        final pendingEmail =
            OnboardingStateService.pendingVerificationEmailSync(
          prefs,
          accountKey: responseAccount,
          signedInEmail: email,
        );
        registrationStartedHere = email.isNotEmpty &&
            pendingEmail?.trim().toLowerCase() == email.toLowerCase();
      } catch (_) {
        registrationStartedHere = false;
      }
      if (!mounted || sessionEpoch != api.authSessionEpoch) return;

      // A link signs in by itself only where its registration was started.
      // Anywhere else the person says first whether the account is theirs.
      final mayContinueAutomatically =
          sessionEstablished && !anotherAccount && registrationStartedHere;
      if (!mayContinueAutomatically) {
        unawaited(TelemetryService().trackEmailVerified());
        _showOtherAccount(response, email: email);
        return;
      }

      if (_isWeb && !sameSessionAccount) {
        final ended = await api.endBrowserSessionForLogout(
          requireConfirmation: true,
        );
        if (!mounted || sessionEpoch != api.authSessionEpoch) return;
        if (!ended) {
          unawaited(TelemetryService().trackEmailVerified());
          _showOtherAccount(response, email: email);
          return;
        }
      }

      final committed = await api.persistAuthTokensFromResponseCommitted(
        response,
        sessionEpoch: sessionEpoch,
      );
      if (!mounted || committed != api.authSessionEpoch) return;
      // After the credential: the details are kept under its account.
      await api.syncSecureAccountStatusFromResponse(
        response,
        fetchIfMissing: false,
        sessionEpoch: committed,
      );
      await OnboardingStateService.forgetRegistrationAddressBestEffort(email);
      if (!mounted || committed != api.authSessionEpoch) return;
      unawaited(TelemetryService().trackEmailVerified());
      setState(() => _verified = true);
      AuthEntryShell.replaceWith(
        context,
        EmailVerificationSuccessScreen(
          email: email.isEmpty ? null : email,
          autoContinue: true,
          sessionEstablished: true,
          isWebForTesting: widget.isWebForTesting,
        ),
        settings: const RouteSettings(name: '/verify-email/success'),
      );
    } on AuthSessionCommitFailure catch (failure) {
      if (!mounted || failure.invalidatedEpoch != api.authSessionEpoch) return;
      _showSignInUnfinished();
    } catch (e) {
      // Only the server's refusal of the token says anything about the link.
      final refused = e is BackendApiRequestException &&
          (e.statusCode == 400 || e.statusCode == 410);
      if (!mounted || sessionEpoch != api.authSessionEpoch) return;
      setState(() {
        if (refused) {
          _linkDead = true;
        } else {
          _checkFailed = true;
          _inlineError =
              AppLocalizations.of(context)!.authVerifyEmailFailedInline;
        }
      });
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  /// The link confirmed its address, but the second step was left: nobody was
  /// signed in by it.
  void _showSignInUnfinished() {
    unawaited(TelemetryService().trackEmailVerified());
    setState(() => _verified = true);
    AuthEntryShell.replaceWith(
      context,
      const EmailVerificationSuccessScreen(signInUnfinished: true),
      settings: const RouteSettings(name: '/verify-email/success'),
    );
  }

  /// The server found the address of this page verified. That says nothing of
  /// who is signed in: that session goes on only when it carries the same
  /// address.
  void _showVerified(String checkedEmail) {
    setState(() {
      _verified = true;
      _verifiedAddress = checkedEmail;
    });
    final api = BackendApiService();
    AuthEntryShell.replaceWith(
      context,
      EmailVerificationSuccessScreen(
        email: checkedEmail.isEmpty ? null : checkedEmail,
        otherAccount: (api.authAccountKey.isNotEmpty || api.isSessionUnnamed) &&
            api.getCurrentAuthEmail() != checkedEmail.toLowerCase(),
      ),
      settings: const RouteSettings(name: '/verify-email/success'),
    );
  }

  void _showOtherAccount(
    Map<String, dynamic> response, {
    required String email,
  }) {
    AuthEntryShell.replaceWith(
      context,
      EmailVerificationSuccessScreen(
        email: email.isEmpty ? null : email,
        otherAccount: true,
        verificationResponse: response,
        isWebForTesting: widget.isWebForTesting,
      ),
      settings: const RouteSettings(name: '/verify-email/success'),
    );
  }

  Future<void> _resendVerification() async {
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableEmailAuth) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.authEmailSignInDisabled)),
      );
      return;
    }
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _inlineError = l10n.authVerifyEmailEnterEmailInline);
      return;
    }
    setState(() {
      _resending = true;
      _inlineError = null;
      _notYet = false;
    });
    try {
      final sessionEpoch = BackendApiService().authSessionEpoch;
      final response =
          await BackendApiService().resendEmailVerification(email: email);
      await BackendApiService().syncSecureAccountStatusFromResponse(
        response,
        fetchIfMissing: false,
        sessionEpoch: sessionEpoch,
      );
      final payload = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      final emailVerificationSent = payload['emailVerificationSent'] == true;
      if (!mounted) return;
      // The server's plain "if an account exists" names no result; a named
      // failure is never called sent.
      if (emailVerificationSent ||
          (payload['emailVerificationSent'] != false &&
              payload['message'] != null)) {
        setState(() {
          _mailUnknown =
              !emailVerificationSent && (_mailNotSent || _mailUnknown);
          _mailNotSent = false;
          _linkDead = false;
          _checkFailed = false;
        });
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            // Never the server's sentence: it is English only.
            content: Text(l10n.authVerifyEmailResendToast),
          ),
        );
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
      if (mounted) setState(() => _resending = false);
    }
  }

  void _goToSignIn() {
    final email = _emailController.text.trim();
    AuthEntryShell.returnToSignIn(
      context,
      arguments: email.isEmpty ? null : <String, Object?>{'email': email},
    );
  }

  Future<void> _checkVerificationStatus() async {
    final l10n = AppLocalizations.of(context)!;
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _inlineError = l10n.authVerifyEmailEnterEmailInline);
      return;
    }
    setState(() {
      _checkingStatus = true;
      _inlineError = null;
      _notYet = false;
    });
    try {
      final response =
          await BackendApiService().getEmailVerificationStatus(email: email);
      final payload = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      if (!mounted ||
          _emailController.text.trim().toLowerCase() != email.toLowerCase()) {
        return;
      }
      final verified =
          payload['emailVerified'] == true || payload['verified'] == true;
      if (verified) {
        unawaited(TelemetryService().trackEmailVerified());
      }
      if (verified) {
        _showVerified(email);
      } else {
        setState(() => _notYet = true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _inlineError = l10n.authVerifyEmailFailedInline);
    } finally {
      if (mounted) setState(() => _checkingStatus = false);
    }
  }

  void _back() => AuthEntryShell.back(context, _goToSignIn);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final tokenPresent = (widget.token ?? '').trim().isNotEmpty;
    final statusText = _verified
        ? l10n.authVerifyEmailStatusVerified
        : (_verifying
            ? l10n.authVerifyEmailStatusVerifying
            : l10n.authVerifyEmailStatusPending);
    final problem = _inlineError ??
        (_mailNotSent && !_linkDead ? l10n.authVerifyEmailNotSent : null);

    final shell = AuthEntryShell(
      title: l10n.authTitleVerify,
      backHeld: _busy,
      lead: _linkDead
          ? l10n.authVerifyLinkDeadLead
          // No mail left: the line above the button says it.
          : _mailNotSent
              ? null
              : _mailUnknown
                  ? l10n.authVerifyEmailResendToast
                  : ((widget.email ?? '').trim().isEmpty
                      ? l10n.authVerifyEmailSubtitle
                      : l10n.authVerifyEmailSentTo(widget.email!.trim())),
      drawing: AuthDrawing.work2,
      announceLead: _linkDead,
      onBack: _back,
      footer: <Widget>[
        TextButton(
          onPressed: _busy ? null : _goToSignIn,
          child: Text(l10n.commonSignIn),
        ),
      ],
      form: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tokenPresent && !_linkDead && !_checkFailed) ...[
            Semantics(
              liveRegion: true,
              child: Text(statusText, style: type.rowTitle),
            ),
            const SizedBox(height: KubusSpace.s13),
          ],
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(labelText: l10n.commonEmail),
          ),
          const SizedBox(height: KubusSpace.s21),
          if (problem != null) ...[
            KubusProblemLine(problem),
            const SizedBox(height: KubusSpace.s13),
          ] else if (_notYet) ...[
            Semantics(
              container: true,
              liveRegion: true,
              child:
                  Text(l10n.authVerifyEmailNotConfirmedYet, style: type.body),
            ),
            const SizedBox(height: KubusSpace.s13),
          ],
          if (_checkFailed && !_linkDead) ...[
            KubusButton(
              form: true,
              onPressed: _verifying
                  ? null
                  : () => _verifyToken((widget.token ?? '').trim()),
              isLoading: _verifying,
              label: l10n.commonRetry,
              isFullWidth: true,
            ),
            const SizedBox(height: KubusSpace.s13),
          ],
          KubusButton(
            form: true,
            // One filled action: the retry, while it stands.
            variant: _checkFailed && !_linkDead
                ? KubusButtonVariant.secondary
                : KubusButtonVariant.primary,
            onPressed: _busy ? null : _resendVerification,
            isLoading: _resending,
            label: l10n.authVerifyEmailResendButton,
            isFullWidth: true,
          ),
          // With a dead link there is nothing to wait for.
          if (!_linkDead) ...[
            const SizedBox(height: KubusSpace.s13),
            KubusButton(
              form: true,
              onPressed: _verified
                  ? () => _showVerified(_verifiedAddress ?? '')
                  : (_busy ? null : _checkVerificationStatus),
              isLoading: _checkingStatus,
              variant: KubusButtonVariant.secondary,
              label:
                  _verified ? l10n.commonContinue : l10n.authVerifyLinkOpened,
              isFullWidth: true,
            ),
            // With no mail on the way there is nothing to look for.
            if (!_mailNotSent) ...[
              const SizedBox(height: KubusSpace.s21),
              Text(
                l10n.authVerifyEmailHighlightSpam,
                style: type.small.copyWith(color: colors.secondary),
              ),
              const SizedBox(height: KubusSpace.s8),
              Text(
                l10n.authVerifyEmailHighlightSecure,
                style: type.small.copyWith(color: colors.secondary),
              ),
            ],
          ],
        ],
      ),
    );
    return PopScope(canPop: !_busy, child: shell);
  }
}
