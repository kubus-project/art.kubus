import 'dart:async';

import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../settings_entry_screen.dart';
import '../../config/config.dart';
import '../../services/auth_redirect_controller.dart';
import '../../providers/deferred_onboarding_provider.dart';
import '../../providers/security_gate_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../widgets/security/close_on_account_change.dart';
import '../../widgets/security/secure_screen.dart';
import '../../services/backend_api_service.dart';
import '../../services/auth/two_factor_required.dart';
import '../../services/google_auth_service.dart';
import '../../services/post_auth_coordinator.dart';
import '../../services/public_entity_takeover_bridge.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../services/passkey_error_mapper.dart';
import '../../services/wallet_backup_passkey_service.dart';
import '../../widgets/google_sign_in_button.dart';
import '../../widgets/google_sign_in_web_button.dart';
import '../../widgets/secure_account_password_prompt.dart';
import '../../widgets/kubus_auth_method_button.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/auth_entry_shell.dart';
import '../../widgets/auth_entry_controls.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/auth/post_auth_loading_screen.dart';
import '../../widgets/common/kubus_password_visibility_toggle.dart';
import '../../widgets/auth/account_terms_line.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/auth_google_wallet.dart';
import '../../utils/auth_wallet_result_normalizer.dart';
import '../web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'two_factor_challenge_screen.dart';

@visibleForTesting
String signInCancellationRoute(String? redirectRoute) {
  final normalized = (redirectRoute ?? '').trim();
  // Settings asked for this sign-in; going back to it would only ask again.
  if (normalized.isEmpty ||
      SettingsEntryScreen.routeFor(Uri.tryParse(normalized)) != null) {
    return '/main';
  }
  return normalized;
}

@visibleForTesting
String? signInPasskeyError(AppLocalizations l10n, Object error) {
  final failure = mapBackendPasskeyException(error);
  // A prompt the person closed says nothing.
  if (failure.code == PasskeyErrorCode.cancelled) return null;
  if (!AppConfig.allowsDestination(AppDestination.wallet) &&
      (failure.code == PasskeyErrorCode.unavailable ||
          failure.code == PasskeyErrorCode.unknown)) {
    return '${l10n.authPasskeySignInFailed}. ${l10n.authStoreMethods}';
  }
  return localizedPasskeyUserMessage(
    failure,
    l10n,
    unknownMessage: l10n.authPasskeySignInFailed,
  );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    this.redirectRoute,
    this.redirectArguments,
    this.initialEmail,
    this.onAuthSuccess,
    this.embedded = false,
    this.googleAuthOrigin = 'signin',
    this.onVerificationRequired,
    this.onSwitchToRegister,
    this.requiresWalletSetup = false,
    this.requirements = ProtectedActionRequirements.accountOnly,
    this.returnToOrigin = false,
    this.postAuthCoordinator = const PostAuthCoordinator(),
    this.onBusyChanged,
    this.confirmation,
    this.confirmingOnly = false,
  });

  /// Opened to confirm who is signed in: no wallet, no guest and no new
  /// account; leaving answers false.
  final AuthAttempt? confirmation;
  final bool confirmingOnly;

  /// Told to an embedding page: true while it must not be left.
  final ValueChanged<bool>? onBusyChanged;

  final String? redirectRoute;
  final Object? redirectArguments;
  final String? initialEmail;
  final FutureOr<void> Function(Map<String, dynamic> payload)? onAuthSuccess;
  final bool embedded;
  final String googleAuthOrigin;
  final ValueChanged<String>? onVerificationRequired;

  /// The person goes over to making an account, with the address they typed.
  final ValueChanged<String>? onSwitchToRegister;
  final bool requiresWalletSetup;

  /// The capability the originating action needs; an account alone by default.
  final ProtectedActionRequirements requirements;
  final bool returnToOrigin;
  final PostAuthCoordinator postAuthCoordinator;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen>
    with CloseOnAccountChange<SignInScreen> {
  @override
  bool get watchesAccount => widget.confirmingOnly;
  @override
  AuthAttempt? get accountAttempt => widget.confirmation;
  @override
  void forgetSecrets() {
    _emailController.clear();
    _passwordController.clear();
  }

  bool get _canContinue =>
      mounted &&
      (!widget.confirmingOnly ||
          (accountAttempt?.current == true &&
              ModalRoute.of(context)?.isActive == true));

  Future<Map<String, dynamic>?> _authenticate(
      Future<Map<String, dynamic>> Function() step,
      {AuthAttempt? attempt}) async {
    if (!_canContinue) return null;
    final route = ModalRoute.of(context);
    final owner = attempt ?? accountAttempt ?? AuthAttempt();
    if (!owner.current) return null;
    Map<String, dynamic>? result;
    try {
      result = await signInThroughSecondStep(
          context, () => owner.run(step, open: () => route?.isActive == true));
    } on ConfirmationExpiredException {
      if (!owner.renewalUnavailable) rethrow;
    }
    if (mounted &&
        widget.confirmingOnly &&
        owner.renewalUnavailable &&
        route?.isCurrent == true) {
      Navigator.of(context).pop(false);
      return null;
    }
    return owner.current && route?.isActive == true ? result : null;
  }

  final _emailController = TextEditingController();
  final _postAuthKey = GlobalKey();
  bool _postAuthFailed = false;

  /// Why the last email sign-in did not go through, shown above the button.
  String? _emailError;
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  bool _isEmailSubmitting = false;
  bool _isGoogleSubmitting = false;
  bool _isPasskeySubmitting = false;

  /// What stopped the last try with Google, a passkey or a wallet, said above
  /// the methods until the next try.
  String? _methodProblem;
  VoidCallback? _methodProblemRetry;

  void _setMethodProblem(String? problem, {VoidCallback? retry}) {
    if (!mounted ||
        (_methodProblem == problem && _methodProblemRetry == retry)) {
      return;
    }
    setState(() {
      _methodProblem = problem;
      _methodProblemRetry = retry;
    });
  }

  bool _obscureEmailPassword = true;
  int? _googleRateLimitUntilMs;
  String _googleAuthDiagStage = 'idle';
  String? _googleAuthDiagCode;
  bool _showCompactEmailForm = false;
  bool _walletFlowOpening = false;
  bool _showInlineWalletFlow = false;
  int _walletInlineInitialStep = 0;
  String? _walletInlineRequiredWalletAddress;
  Completer<Object?>? _walletFlowCompleter;
  bool _walletSigningIn = false;
  bool _googleWindowOpen = false;
  AuthAttempt? _googlePrompt;

  void googleWindowChanged(bool open) {
    if (!_canContinue) return;
    _googlePrompt = open ? (accountAttempt ?? AuthAttempt()) : null;
    setState(() {
      _googleWindowOpen = open;
      if (open) {
        _methodProblem = null;
        _methodProblemRetry = null;
      }
    });
  }

  bool _postAuthSettled = false;
  bool _saidBusy = false;
  final _walletBack = ConnectWalletBack();

  // Post-auth state - shows loading screen instead of auth form
  bool _postAuthActive = false;
  Map<String, dynamic>? _postAuthPayload;
  AuthOrigin? _postAuthOrigin;
  String? _postAuthWalletAddress;
  Object? _postAuthUserId;

  AuthOrigin get _googlePostAuthOrigin =>
      widget.googleAuthOrigin == 'onboarding'
          ? AuthOrigin.googleOnboarding
          : AuthOrigin.google;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.embedded) {
      context
          .read<DeferredOnboardingProvider?>()
          ?.trackAccountStep(ModalRoute.of(context));
    }
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb && !widget.embedded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route?.isCurrent == true && route?.settings.name == '/sign-in') {
          dispatchPublicSignInReady();
        }
      });
    }
    final seededEmail = (widget.initialEmail ?? '').trim();
    if (seededEmail.isNotEmpty) {
      // An address typed on the page before stands ready in its open form.
      _emailController.text = seededEmail;
      _showCompactEmailForm = true;
    }
    // Preload rate-limit cooldown so the Google sign-in click handler can
    // start the popup flow without awaiting (browser user-activation rules).
    unawaited(_loadGoogleAuthCooldown());
  }

  Future<void> _loadGoogleAuthCooldown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final untilMs = prefs.getInt('rate_limit_auth_google_until');
      if (!mounted) return;
      _googleRateLimitUntilMs = untilMs;
    } catch (_) {
      // Best-effort only.
    }
  }

  @override
  void dispose() {
    if (_saidBusy) _tellHost(false);
    final completer = _walletFlowCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  /// Told after the frame: the host rebuilds itself on it.
  void _tellHost(bool busy) {
    final say = widget.onBusyChanged;
    if (say == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => say(busy));
  }

  void _completeInlineWalletFlow([Object? result]) {
    if (mounted && _showInlineWalletFlow) {
      setState(() {
        _showInlineWalletFlow = false;
        _walletInlineInitialStep = 0;
        _walletInlineRequiredWalletAddress = null;
      });
    }
    final completer = _walletFlowCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(result);
    }
  }

  void _returnToAuthOptionsAfterWalletEnd() {
    if (!mounted || _postAuthActive) return;
    setState(() {
      _showInlineWalletFlow = false;
      _obscureEmailPassword = true;
      _walletFlowOpening = false;
      _walletInlineInitialStep = 0;
      _walletInlineRequiredWalletAddress = null;
    });
  }

  void _setGoogleAuthDiagnostics(String stage, {String? code}) {
    _googleAuthDiagStage = stage;
    _googleAuthDiagCode = code;
    if (kDebugMode) {
      AppConfig.debugPrint(
        'SignInScreen.googleAuth stage=$_googleAuthDiagStage code=${_googleAuthDiagCode ?? 'none'}',
      );
    }
  }

  String _googleErrorCode(Object error) {
    if (error is BackendApiRequestException) {
      return 'http_${error.statusCode}';
    }
    return error.runtimeType.toString();
  }

  bool _isEmailPasswordNotConfigured(Object error) {
    if (error is! BackendApiRequestException) {
      return false;
    }
    if (error.statusCode != 400) {
      return false;
    }

    try {
      final decoded = jsonDecode((error.body ?? '').toString().trim());
      if (decoded is Map<String, dynamic>) {
        final code =
            (decoded['errorCode'] ?? '').toString().trim().toUpperCase();
        if (code == 'EMAIL_PASSWORD_NOT_CONFIGURED') {
          return true;
        }
        final rawError =
            (decoded['error'] ?? '').toString().trim().toLowerCase();
        if (rawError.contains('password not set for this account')) {
          return true;
        }
      }
    } catch (_) {
      // Fall through to false.
    }

    return false;
  }

  Future<void> _handleAuthSuccess(
    Map<String, dynamic> payload, {
    AuthOrigin origin = AuthOrigin.emailPassword,
  }) async {
    // Confirming: no post-auth work, no navigation, no waiting action. The
    // page hands the result back and the screen underneath stays as it was.
    if (widget.confirmingOnly) {
      if (_canContinue) await widget.onAuthSuccess?.call(payload);
      return;
    }
    // An answer can arrive after the page has gone.
    if (!mounted) return;
    final data = (payload['data'] as Map<String, dynamic>?) ?? payload;
    final user = (data['user'] as Map<String, dynamic>?) ?? data;

    // Normalize payload and collect values for post-auth
    final userId = user['id'];
    final walletAddressFromPayload =
        (user['walletAddress'] ?? user['wallet_address'] ?? '')
            .toString()
            .trim();
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final walletFallbackAllowed = origin == AuthOrigin.wallet;
    final normalizedWalletAddress = walletAddressFromPayload.isNotEmpty
        ? walletAddressFromPayload
        : (walletFallbackAllowed
            ? (walletProvider.currentWalletAddress ?? '').trim()
            : '');

    // Set post-auth state immediately. This will cause rebuild() to show
    // PostAuthLoadingScreen instead of auth form.
    // Auth UI must not remain visible while post-auth work runs.
    setState(() {
      _postAuthActive = true;
      _obscureEmailPassword = true;
      _postAuthSettled = false;
      _postAuthPayload = payload;
      _postAuthOrigin = origin;
      _postAuthWalletAddress = normalizedWalletAddress;
      _postAuthUserId = userId;
      _showInlineWalletFlow = false;
      _walletFlowOpening = false;
      _walletInlineInitialStep = 0;
      _walletInlineRequiredWalletAddress = null;
    });

    // Local build() now owns the post-auth loading presentation so desktop can
    // keep the AuthEntryShell while replacing only the form area.
  }

  @visibleForTesting
  Future<void> debugTriggerAuthSuccess(
    Map<String, dynamic> payload, {
    AuthOrigin origin = AuthOrigin.emailPassword,
  }) {
    return _handleAuthSuccess(payload, origin: origin);
  }

  @visibleForTesting
  bool get debugEmailPasswordObscured => _obscureEmailPassword;

  Future<void> _handleWalletFlowResult(
    Object? routeResult, {
    required int expectedSessionEpoch,
    BackendApiService? apiOverride,
    String? fallbackWalletAddress,
    bool hadAuthBeforeOpen = false,
  }) async {
    final apiForNormalize = apiOverride ?? BackendApiService();
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final normalized = await normalizeWalletAuthResult(
      routeResult: routeResult,
      api: apiForNormalize,
      expectedSessionEpoch: expectedSessionEpoch,
      fallbackWalletAddress: fallbackWalletAddress ??
          _walletInlineRequiredWalletAddress ??
          walletProvider.currentWalletAddress,
      hadAuthBeforeOpen: hadAuthBeforeOpen,
    );

    if (!mounted) return;

    if (normalized.isSuccess) {
      await _handleAuthSuccess(
        normalized.payload!,
        origin: AuthOrigin.wallet,
      );
      unawaited(TelemetryService().trackSignInSuccess(method: 'wallet'));
      return;
    }

    if (normalized.isFailure) {
      _returnToAuthOptionsAfterWalletEnd();
      final l10n = AppLocalizations.of(context)!;
      _setMethodProblem(l10n.authWalletSignInFailed);
      unawaited(TelemetryService().trackSignInFailure(
        method: 'wallet',
        errorClass: normalized.reason ?? 'wallet_failed',
      ));
      return;
    }

    _returnToAuthOptionsAfterWalletEnd();
    unawaited(TelemetryService().trackSignInFailure(
      method: 'wallet',
      errorClass: 'wallet_cancelled',
    ));
  }

  @visibleForTesting
  Future<void> debugHandleWalletFlowResult(
    Object? routeResult, {
    BackendApiService? apiOverride,
    String? fallbackWalletAddress,
    bool hadAuthBeforeOpen = false,
  }) {
    return _handleWalletFlowResult(
      routeResult,
      expectedSessionEpoch:
          (apiOverride ?? BackendApiService()).authSessionEpoch,
      apiOverride: apiOverride,
      fallbackWalletAddress: fallbackWalletAddress,
      hadAuthBeforeOpen: hadAuthBeforeOpen,
    );
  }

  Future<void> _submitEmail() async {
    if (!_canContinue || _busy) return;
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableEmailAuth) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authEmailSignInDisabled)));
      return;
    }
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.length < 8) {
      setState(() => _emailError = l10n.authEnterValidEmailPassword);
      return;
    }
    unawaited(TelemetryService().trackSignInAttempt(method: 'email'));
    setState(() {
      _isEmailSubmitting = true;
      _emailError = null;
      _methodProblem = null;
      _methodProblemRetry = null;
    });
    try {
      final api = BackendApiService();
      final result = await _authenticate(
          () => api.loginWithEmail(email: email, password: password));
      if (result == null) return;
      await _handleAuthSuccess(result, origin: AuthOrigin.emailPassword);
      if (!widget.confirmingOnly) {
        unawaited(TelemetryService().trackSignInSuccess(method: 'email'));
      }
    } catch (e) {
      unawaited(TelemetryService().trackSignInFailure(
          method: 'email', errorClass: e.runtimeType.toString()));
      if (!mounted || !_canContinue || e is ConfirmationExpiredException) {
        return;
      }
      if (e is DifferentAccountException) {
        setState(() => _emailError = l10n.reauthSheetWrongAccount);
        return;
      }
      if (isTwoFactorRequiredError(e)) {
        setState(() => _emailError = l10n.authTwoStepNeedsUpdate);
        return;
      }
      if (!widget.confirmingOnly &&
          e is BackendApiRequestException &&
          e.statusCode == 403) {
        try {
          final decoded = jsonDecode((e.body ?? '').toString());
          if (decoded is Map && decoded['requiresEmailVerification'] == true) {
            if (widget.embedded) {
              widget.onVerificationRequired?.call(email);
            } else if (context
                    .read<SecurityGateProvider?>()
                    ?.isSigningInFromLock ==
                true) {
              Navigator.of(context).pushNamed(
                '/verify-email',
                arguments: {'email': email},
              );
            } else {
              Navigator.of(context).pushReplacementNamed(
                '/verify-email',
                arguments: {'email': email},
              );
            }
            ScaffoldMessenger.of(context).showKubusSnackBar(
              SnackBar(content: Text(l10n.authEmailNotVerifiedToast)),
            );
            return;
          }
        } catch (_) {
          // Fall through to generic error toast.
        }
      }
      // One sentence for a wrong password, an unknown address and an account
      // without a password: the page never says which.
      final minutes =
          e is BackendApiRequestException ? e.retryAfterMinutes : null;
      final refused = e is BackendApiRequestException &&
          (e.statusCode == 401 || _isEmailPasswordNotConfigured(e));
      setState(() => _emailError = minutes != null
          ? l10n.authSendAgainInMinutes(minutes)
          : !refused
              ? l10n.authEmailSignInFailed
              : AuthEmailSignInAlternatives.fromConfig()
                  .refusedEmailSignInMessage(l10n));
    } finally {
      if (mounted) setState(() => _isEmailSubmitting = false);
    }
  }

  @visibleForTesting
  Future<void> debugPasskeyPrompt(Future<Map<String, dynamic>> assertion) =>
      _completePasskey(accountAttempt ?? AuthAttempt(), assertion);

  Future<void> _completePasskey(
      AuthAttempt owner, Future<Map<String, dynamic>> prompt) async {
    final assertion = await prompt.timeout(GoogleAuthService.interactiveLimit);
    if (!mounted || !_canContinue || !owner.current) return;
    final result = await _authenticate(
      () => BackendApiService()
          .verifyPasskeyLogin(responsePayload: withoutPrfOutput(assertion)),
      attempt: owner,
    );
    if (result == null || !_canContinue) return;
    await _handleAuthSuccess(result, origin: AuthOrigin.passkey);
    if (!widget.confirmingOnly) {
      unawaited(TelemetryService().trackSignInSuccess(method: 'passkey'));
    }
  }

  Future<void> _signInWithPasskey() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_canContinue || _busy) return;
    if (!AppConfig.isFeatureEnabled('passkeySignIn') || !kIsWeb) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.walletRecoveryPasskeyUnavailableTitle)),
      );
      return;
    }
    unawaited(TelemetryService().trackSignInAttempt(method: 'passkey'));
    setState(() {
      _isPasskeySubmitting = true;
      _methodProblem = null;
      _methodProblemRetry = null;
    });
    final owner = accountAttempt ?? AuthAttempt();
    try {
      final supported = await isWalletBackupPasskeySupported();
      if (!_canContinue || !owner.current) return;
      if (!supported) {
        throw const PasskeyAppException(
          PasskeyErrorCode.unavailable,
          'Passkeys are not available in this browser. Use email, Google, or wallet sign-in.',
        );
      }
      final api = BackendApiService();
      final options = await owner.run(() => api.getPasskeyLoginOptions(
            email: _emailController.text.trim().isEmpty
                ? null
                : _emailController.text.trim(),
          ));
      if (!_canContinue || !owner.current) return;
      await _completePasskey(owner, getWalletBackupPasskeyAssertion(options));
    } catch (e) {
      if (!mounted || !_canContinue || e is ConfirmationExpiredException) {
        return;
      }
      final message = e is DifferentAccountException
          ? l10n.reauthSheetWrongAccount
          : signInPasskeyError(l10n, e);
      unawaited(TelemetryService().trackSignInFailure(
        method: 'passkey',
        errorClass:
            e is PasskeyAppException ? e.code.name : e.runtimeType.toString(),
      ));
      _setMethodProblem(message);
    } finally {
      if (mounted) setState(() => _isPasskeySubmitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_canContinue || _busy) return;
    if (!AppConfig.enableGoogleAuth) {
      _setGoogleAuthDiagnostics('disabled', code: 'feature_flag_off');
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authGoogleSignInDisabled)));
      return;
    }

    // Web sign-in is handled by the dedicated web button widget.
    if (kIsWeb) {
      return;
    }
    _setGoogleAuthDiagnostics('native_start');
    _setMethodProblem(null);

    unawaited(TelemetryService().trackSignInAttempt(method: 'google'));

    // Honor any server-provided rate-limit cooldown persisted from prior attempts.
    final untilMs = _googleRateLimitUntilMs;
    if (untilMs != null) {
      final until = DateTime.fromMillisecondsSinceEpoch(untilMs);
      if (DateTime.now().isBefore(until)) {
        _setGoogleAuthDiagnostics('blocked', code: 'rate_limited_local');
        final remaining = until.difference(DateTime.now());
        final mins = remaining.inMinutes;
        final secs = remaining.inSeconds % 60;
        final friendly = mins > 0 ? '${mins}m ${secs}s' : '${secs}s';
        _setMethodProblem(l10n.authGoogleRateLimitedRetryIn(friendly));
        unawaited(TelemetryService()
            .trackSignInFailure(method: 'google', errorClass: 'rate_limited'));
        return;
      }
    }

    setState(() => _isGoogleSubmitting = true);
    final owner = accountAttempt ?? AuthAttempt();
    try {
      final attempt = await runGoogleSignInAttempt(
        signIn: GoogleAuthService().signIn,
      );
      if (!_canContinue || !owner.current) return;
      final googleResult = attempt.result;
      if (googleResult == null) {
        final timeoutProblem = googleSignInAttemptProblem(
          attempt,
          timeoutMessage: l10n.authGoogleSignInFailed,
        );
        if (timeoutProblem != null) {
          _showGoogleSignInTimeout(timeoutProblem);
          return;
        }
        _setGoogleAuthDiagnostics('cancelled', code: 'user_cancelled');
        unawaited(TelemetryService()
            .trackSignInFailure(method: 'google', errorClass: 'cancelled'));
        if (!mounted) return;
        setState(() => _isGoogleSubmitting = false);
        return;
      }
      if (!await _completeGoogleSignIn(googleResult, owner)) return;
      _setGoogleAuthDiagnostics('success');
      if (!widget.confirmingOnly) {
        unawaited(TelemetryService().trackSignInSuccess(method: 'google'));
      }
    } catch (e) {
      _setGoogleAuthDiagnostics('native_error', code: _googleErrorCode(e));
      unawaited(TelemetryService().trackSignInFailure(
          method: 'google', errorClass: e.runtimeType.toString()));
      if (!mounted || !_canContinue || e is ConfirmationExpiredException) {
        return;
      }
      _setMethodProblem(e is DifferentAccountException
          ? l10n.reauthSheetWrongAccount
          : signInFailureMessage(
              e,
              fallbackMessage: l10n.authGoogleSignInFailed,
              twoStepMessage: l10n.authTwoStepNeedsUpdate,
            ));
    } finally {
      if (mounted) setState(() => _isGoogleSubmitting = false);
    }
  }

  void _showGoogleSignInTimeout(String problem) {
    if (!_canContinue) return;
    _setGoogleAuthDiagnostics('timeout', code: 'interactive_timeout');
    unawaited(
      TelemetryService().trackSignInFailure(
        method: 'google',
        errorClass: 'timeout',
      ),
    );
    _setMethodProblem(problem, retry: _signInWithGoogle);
  }

  /// False when the person left before the sign-in was finished.
  Future<bool> _completeGoogleSignIn(
      GoogleAuthResult googleResult, AuthAttempt owner) async {
    final l10n = AppLocalizations.of(context)!;

    // Honor any server-provided rate-limit cooldown persisted from prior attempts.
    final untilMs = _googleRateLimitUntilMs;
    if (untilMs != null) {
      final until = DateTime.fromMillisecondsSinceEpoch(untilMs);
      if (DateTime.now().isBefore(until)) {
        _setGoogleAuthDiagnostics('blocked', code: 'rate_limited_local');
        final remaining = until.difference(DateTime.now());
        final mins = remaining.inMinutes;
        final secs = remaining.inSeconds % 60;
        final friendly = mins > 0 ? '${mins}m ${secs}s' : '${secs}s';
        _setMethodProblem(l10n.authGoogleRateLimitedRetryIn(friendly));
        unawaited(TelemetryService()
            .trackSignInFailure(method: 'google', errorClass: 'rate_limited'));
        return false;
      }
    }

    if (!_isGoogleSubmitting && mounted) {
      setState(() => _isGoogleSubmitting = true);
    }

    final api = BackendApiService();
    _setGoogleAuthDiagnostics('backend_exchange');
    // For email account merge: pass email but NOT username to avoid overwriting
    // existing account data. Backend preserves existing username/avatar/name
    // for existing users and only uses walletAddress when creating a new user.
    late final Map<String, dynamic>? result;
    try {
      // Never auto-create a wallet during Google auth. Wallet setup is a
      // dedicated post-auth step that binds to the authenticated users.id.
      if (!_canContinue) return false;
      result = await _authenticate(
        () => loginWithGoogleWalletRecovery(
          api: api,
          googleResult: googleResult,
          walletAddress: null,
          createSignerBackedWallet: () async => null,
          origin: widget.googleAuthOrigin,
        ),
        attempt: owner,
      );
    } catch (e) {
      _setGoogleAuthDiagnostics('backend_error', code: _googleErrorCode(e));
      rethrow;
    }

    if (result == null || !_canContinue || !owner.current) return false;
    if (widget.confirmingOnly) {
      await _handleAuthSuccess(result, origin: _googlePostAuthOrigin);
      return true;
    }
    // Clear any stored cooldown on success.
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_canContinue) return false;
      await prefs.remove('rate_limit_auth_google_until');
      _googleRateLimitUntilMs = null;
    } catch (_) {}

    if (!_canContinue || !owner.current) return false;
    _setGoogleAuthDiagnostics('profile_hydration');
    await _handleAuthSuccess(result, origin: _googlePostAuthOrigin);
    _setGoogleAuthDiagnostics('success');
    return true;
  }

  Future<void> _handleWebGoogleAuthResult(
    GoogleAuthResult googleResult,
  ) async {
    final owner = _googlePrompt ?? accountAttempt;
    if (owner == null ||
        !owner.current ||
        !_canContinue ||
        _isGoogleSubmitting) {
      return;
    }
    if (mounted) setState(() => _isGoogleSubmitting = true);
    _setGoogleAuthDiagnostics('web_auth_event');
    _setMethodProblem(null);
    try {
      unawaited(TelemetryService().trackSignInAttempt(method: 'google'));
      if (!await _completeGoogleSignIn(googleResult, owner)) return;
      _setGoogleAuthDiagnostics('success');
      if (!widget.confirmingOnly) {
        unawaited(TelemetryService().trackSignInSuccess(method: 'google'));
      }
    } catch (error) {
      _setGoogleAuthDiagnostics('web_error', code: _googleErrorCode(error));
      unawaited(TelemetryService().trackSignInFailure(
        method: 'google',
        errorClass: error.runtimeType.toString(),
      ));
      if (mounted && _canContinue && error is! ConfirmationExpiredException) {
        final l10n = AppLocalizations.of(context)!;
        _setMethodProblem(error is DifferentAccountException
            ? l10n.reauthSheetWrongAccount
            : signInFailureMessage(
                error,
                fallbackMessage: l10n.authGoogleSignInFailed,
                twoStepMessage: l10n.authTwoStepNeedsUpdate,
              ));
      }
    } finally {
      if (mounted) setState(() => _isGoogleSubmitting = false);
    }
  }

  @visibleForTesting
  Future<void> debugHandleWebGoogleAuthResult(GoogleAuthResult result) {
    _googlePrompt ??= accountAttempt ?? AuthAttempt();
    return _handleWebGoogleAuthResult(result);
  }

  Future<void> _showConnectWalletFlow({
    int initialStep = 0,
    String? requiredWalletAddress,
  }) async {
    if (!AppConfig.web3Enabled) return;
    if (_walletFlowOpening) {
      await _walletFlowCompleter?.future;
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableWalletConnect || !AppConfig.enableWeb3) {
      _setMethodProblem(l10n.authWalletConnectionDisabled);
      return;
    }

    _walletFlowOpening = true;
    _setMethodProblem(null);
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      final api = BackendApiService();
      final hadAuthBeforeOpen = (api.getAuthToken() ?? '').trim().isNotEmpty;
      final expectedSessionEpoch = api.authSessionEpoch;
      final completer = Completer<Object?>();
      _walletFlowCompleter = completer;

      if (mounted) {
        setState(() {
          _showInlineWalletFlow = true;
          _obscureEmailPassword = true;
          _walletInlineInitialStep = initialStep;
          _walletInlineRequiredWalletAddress = requiredWalletAddress;
          _showCompactEmailForm = false;
        });
      }

      unawaited(TelemetryService().trackSignInAttempt(method: 'wallet'));
      final routeResult = await completer.future;
      if (!mounted) return;

      if (kDebugMode) {
        AppConfig.debugPrint(
          'SignInScreen.wallet: flow completed with result type=${routeResult.runtimeType}',
        );
      }

      await _handleWalletFlowResult(
        routeResult,
        expectedSessionEpoch: expectedSessionEpoch,
        fallbackWalletAddress: requiredWalletAddress,
        hadAuthBeforeOpen: hadAuthBeforeOpen,
      );
    } finally {
      // Do not restore wallet UI state if post-auth is active
      if (!_postAuthActive && mounted && _walletFlowOpening) {
        setState(() {
          _walletFlowOpening = false;
        });
      }
      _walletFlowCompleter = null;
    }
  }

  /// A sign-in request is out: leaving now would drop its answer and leave a
  /// session nothing has set up. A sheet the person closes ends it.
  /// The last part is the wallet step's answer being read after it closed.
  bool get _busy =>
      _isEmailSubmitting ||
      _isGoogleSubmitting ||
      _isPasskeySubmitting ||
      _walletSigningIn ||
      _googleWindowOpen ||
      (_walletFlowOpening && !_showInlineWalletFlow);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final alternatives = AuthEmailSignInAlternatives.fromConfig();
    final enableWallet = alternatives.walletEnabled && !widget.confirmingOnly;
    final enableEmail = AppConfig.enableEmailAuth;
    final enableGoogle = alternatives.googleEnabled;
    final enablePasskey = AppConfig.isFeatureEnabled('passkeySignIn') && kIsWeb;
    final signingInFromLock = context.select<SecurityGateProvider?, bool>(
        (gate) => gate?.isSigningInFromLock ?? false);

    // A wallet asked to sign is the one request Back may call off.
    final awaitingSignature = context.select<WalletProvider?, bool>(
        (wallet) => wallet?.awaitingSignInSignature ?? false);
    final hostBusy =
        _busy || (_postAuthActive && !_postAuthFailed && !_postAuthSettled);
    if (hostBusy != _saidBusy) {
      _saidBusy = hostBusy;
      _tellHost(hostBusy);
    }

    final postAuthLoading = _postAuthActive ? _buildPostAuthLoading() : null;

    if (postAuthLoading != null && _useFullScreenPostAuthLoading(context)) {
      return postAuthLoading;
    }

    final form = postAuthLoading ??
        _buildAuthForm(
          colorScheme: colorScheme,
          enableWallet: enableWallet,
          enableEmail: enableEmail,
          enableGoogle: enableGoogle,
          enablePasskey: enablePasskey,
        );

    if (widget.embedded) {
      return widget.onSwitchToRegister == null || postAuthLoading != null
          ? form
          : AuthOtherForm(
              form: form,
              label: l10n.authNeedAccountRegister,
              onPressed: _busy ? null : _navigateToRegister,
            );
    }

    final shell = AuthEntryShell(
      title: postAuthLoading == null
          ? l10n.commonSignIn
          : (_postAuthFailed ? l10n.postAuthNotYet : l10n.postAuthTitle),
      lead: postAuthLoading == null ? l10n.authSignInLead : null,
      onBack: postAuthLoading == null ? _back : null,
      backHeld: _busy &&
          !widget.confirmingOnly &&
          !(_walletSigningIn && awaitingSignature),
      footer: postAuthLoading == null && !widget.confirmingOnly
          ? <Widget>[
              TextButton(
                onPressed: _busy ? null : _navigateToRegister,
                child: Text(l10n.authNeedAccountRegister),
              ),
              if (!signingInFromLock)
                TextButton(
                  onPressed: _busy ? null : _continueAsGuest,
                  child: Text(l10n.commonSkip),
                ),
            ]
          : const <Widget>[],
      form: form,
    );
    // The system's Back does what the page's own does.
    return PopScope(
      canPop: !_busy &&
          !_showInlineWalletFlow &&
          (_postAuthActive || !_showCompactEmailForm),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: shell,
    );
  }

  /// What was typed stays; a password that was shown is hidden again.
  void _closeEmailForm() {
    setState(() {
      _showCompactEmailForm = false;
      _obscureEmailPassword = true;
    });
  }

  /// The page's one Back: out of the email or wallet step to the methods,
  /// else out of sign-in.
  void _back() {
    if (_postAuthActive) return;
    if (_showInlineWalletFlow && _walletBack.step()) return;
    if (_busy) {
      // Confirming can be left at any moment: nothing is sent afterwards.
      if (widget.confirmingOnly) Navigator.of(context).pop(false);
      return;
    }
    if (_showInlineWalletFlow) {
      _completeInlineWalletFlow();
    } else if (_showCompactEmailForm) {
      _closeEmailForm();
    } else if (context.read<SecurityGateProvider?>()?.isSigningInFromLock ==
        true) {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
    } else {
      widget.confirmingOnly
          ? Navigator.of(context).pop(false)
          : AuthEntryShell.back(context, _continueAsGuest);
    }
  }

  bool _useFullScreenPostAuthLoading(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return !widget.embedded && size.width < 700;
  }

  Widget _buildPostAuthLoading() {
    final origin = _postAuthOrigin ?? AuthOrigin.emailPassword;
    final payload = _postAuthPayload ?? const <String, dynamic>{};
    final presentation = widget.embedded
        ? PostAuthLoadingPresentation.inline
        : _useFullScreenPostAuthLoading(context)
            ? PostAuthLoadingPresentation.fullScreen
            : PostAuthLoadingPresentation.shellEmbedded;

    return PostAuthLoadingScreen(
      onFailed: (failed) {
        if (mounted && failed != _postAuthFailed) {
          setState(() => _postAuthFailed = failed);
        }
      },
      onSuperseded: () {
        if (!mounted) return;
        setState(() {
          _postAuthActive = false;
          _postAuthFailed = false;
          _obscureEmailPassword = true;
          _walletFlowOpening = false;
        });
      },
      // One run, wherever a resized window puts it.
      key: _postAuthKey,
      payload: payload,
      origin: origin,
      coordinator: widget.postAuthCoordinator,
      redirectRoute: widget.redirectRoute,
      redirectArguments: widget.redirectArguments,
      walletAddress: _postAuthWalletAddress,
      userId: _postAuthUserId,
      embedded: widget.embedded,
      modalReauth: false,
      requiresWalletBackup: false,
      requiresWalletSetup: AppConfig.web3Enabled && widget.requiresWalletSetup,
      requirements: widget.requirements,
      returnToOrigin: widget.returnToOrigin,
      presentation: presentation,
      onBeforeSavedItemsSync:
          (origin == AuthOrigin.google || origin == AuthOrigin.googleOnboarding)
              ? () => maybeShowGooglePasswordUpgradePrompt(context, payload)
              : null,
      onAuthSuccess: widget.onAuthSuccess == null
          ? null
          : (payload) async {
              try {
                await widget.onAuthSuccess!(payload);
              } catch (e) {
                AppConfig.debugPrint(
                  'SignInScreen: onAuthSuccess callback failed (${e.runtimeType})',
                );
              } finally {
                if (mounted) setState(() => _postAuthSettled = true);
              }
            },
    );
  }

  Widget _buildAuthForm({
    required ColorScheme colorScheme,
    required bool enableWallet,
    required bool enableEmail,
    required bool enableGoogle,
    required bool enablePasskey,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final showEmailForm = _showCompactEmailForm;
    const methodGap = KubusSpace.s13;
    final hasPrimaryMethods = enableGoogle || enableEmail || enablePasskey;

    final authMethods = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!showEmailForm && _methodProblem != null) ...[
          KubusProblemLine(
            _methodProblem!,
            retryLabel: _methodProblemRetry == null ? null : l10n.commonRetry,
            onRetry: _methodProblemRetry,
          ),
          const SizedBox(height: methodGap),
        ],
        if (!showEmailForm && enableGoogle) ...[
          if (kIsWeb)
            GoogleSignInWebButton(
              colorScheme: colorScheme,
              isLoading: _isGoogleSubmitting || _googleWindowOpen,
              enabled: !_busy,
              onBusyChanged: googleWindowChanged,
              onAuthResult: _handleWebGoogleAuthResult,
              onAuthTimeout: _showGoogleSignInTimeout,
              onAuthError: (Object error) {
                if (!_canContinue) return;
                _setGoogleAuthDiagnostics(
                  'web_plugin_error',
                  code: _googleErrorCode(error),
                );
                unawaited(
                  TelemetryService().trackSignInFailure(
                    method: 'google',
                    errorClass: error.runtimeType.toString(),
                  ),
                );
                if (!mounted) return;
                setState(() => _isGoogleSubmitting = false);
                _setMethodProblem(signInFailureMessage(
                  error,
                  fallbackMessage: l10n.authGoogleSignInFailed,
                  twoStepMessage: l10n.authTwoStepNeedsUpdate,
                ));
              },
            )
          else
            GoogleSignInButton(
              onPressed: _signInWithGoogle,
              isLoading: _isGoogleSubmitting,
              enabled: !_busy,
              colorScheme: colorScheme,
            ),
          if (enableEmail || enablePasskey || enableWallet)
            SizedBox(height: methodGap),
        ],
        if (!showEmailForm && enableEmail) ...[
          KubusAuthMethodButton(
            onPressed: _busy
                ? null
                : () {
                    setState(() {
                      _showCompactEmailForm = true;
                      _obscureEmailPassword = true;
                      _emailError = null;
                      _methodProblem = null;
                      _methodProblemRetry = null;
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        _emailFocusNode.requestFocus();
                      }
                    });
                  },
            leading: const KubusIcon(KubusGlyph.mail, size: 24),
            label: l10n.authContinueWithEmail,
            isFullWidth: true,
          ),
          if (enablePasskey || enableWallet) SizedBox(height: methodGap),
        ],
        if (!showEmailForm && enablePasskey) ...[
          KubusAuthMethodButton(
            onPressed: _busy ? null : () => unawaited(_signInWithPasskey()),
            leading: const KubusIcon(KubusGlyph.key, size: 24),
            label: l10n.authContinueWithPasskey,
            isFullWidth: true,
            isLoading: _isPasskeySubmitting,
          ),
          if (enableWallet) SizedBox(height: methodGap),
        ],
        if (!showEmailForm && enableWallet) ...[
          if (hasPrimaryMethods) ...[
            _buildMethodDivider(l10n.commonOr),
            SizedBox(height: methodGap),
          ],
          KubusFamilyBrandText(
            l10n.authSelfCustodyWalletHint,
            style: KubusFamilyType.of(context).small,
          ),
          const SizedBox(height: KubusSpacing.sm),
          KubusAuthMethodButton(
            onPressed: _busy ? null : () => unawaited(_showConnectWalletFlow()),
            leading: const KubusIcon(KubusGlyph.wallet, size: 24),
            label: l10n.authUseWalletInstead,
            isFullWidth: true,
          ),
        ],
        if (!showEmailForm &&
            (enableGoogle || enablePasskey || enableWallet)) ...[
          const AccountTermsLine(),
        ],
        if (showEmailForm) ...[
          _buildEmailForm(),
          // Inside another flow there is no page Back to lead out of it.
          if (widget.embedded) ...[
            SizedBox(height: methodGap),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : _closeEmailForm,
                child: Text(l10n.commonBack),
              ),
            ),
          ],
        ],
      ],
    );
    final inlineWallet = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConnectWallet(
          embedded: true,
          authInline: true,
          back: widget.embedded ? null : _walletBack,
          initialStep: _walletInlineInitialStep,
          telemetryAuthFlow: 'signin',
          requiredWalletAddress: _walletInlineRequiredWalletAddress,
          onRequestClose: () => _completeInlineWalletFlow(),
          onFlowComplete: (result) => _completeInlineWalletFlow(result),
          onSigningInChanged: (value) {
            if (mounted) setState(() => _walletSigningIn = value);
          },
        ),
        const AccountTermsLine(),
      ],
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: KeyedSubtree(
        key: ValueKey<String>(
          _showInlineWalletFlow ? 'signin-wallet-inline' : 'signin-auth-forms',
        ),
        child: _showInlineWalletFlow
            ? inlineWallet
            // A host's box has a fixed height; large text grows past it.
            // Held at the top: the switcher would centre the shorter column.
            : widget.embedded
                ? Align(
                    alignment: Alignment.topCenter,
                    child: SingleChildScrollView(child: authMethods),
                  )
                : authMethods,
      ),
    );
  }

  // A confirming password may be shown: no screenshot, no switcher picture.
  Widget _buildEmailForm() =>
      SecureScreen(active: widget.confirmingOnly, child: _emailFields());

  Widget _emailFields() {
    return AutofillGroup(
        child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _emailController,
          focusNode: _emailFocusNode,
          autofocus: _showCompactEmailForm,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          scrollPadding: const EdgeInsets.only(bottom: 233),
          onSubmitted: (_) => _passwordFocusNode.requestFocus(),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.commonEmail,
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        TextField(
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          obscureText: _obscureEmailPassword,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          scrollPadding: const EdgeInsets.only(bottom: 144),
          onSubmitted: (_) => _submitEmail(),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.commonPassword,
            suffixIcon: KubusPasswordVisibilityToggle(
              obscured: _obscureEmailPassword,
              onPressed: () {
                setState(() => _obscureEmailPassword = !_obscureEmailPassword);
              },
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        if (_emailError != null) ...[
          KubusProblemLine(_emailError!),
          const SizedBox(height: KubusSpace.s13),
        ],
        KubusButton(
          form: true,
          onPressed: _isEmailSubmitting ? null : _submitEmail,
          isLoading: _isEmailSubmitting,
          glyph: _isEmailSubmitting ? null : KubusGlyph.signin,
          label: _isEmailSubmitting
              ? AppLocalizations.of(context)!.commonWorking
              : AppLocalizations.of(context)!.authSignInWithEmail,
          isFullWidth: true,
        ),
        // A reset page would outlive the account this one confirms.
        if (!widget.confirmingOnly)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      final email = _emailController.text.trim();
                      _hideEmailPassword();
                      Navigator.of(context).pushNamed(
                        '/forgot-password',
                        arguments: {'email': email},
                      );
                    },
              child: Text(AppLocalizations.of(context)!.authForgotPasswordLink),
            ),
          ),
      ],
    ));
  }

  Widget _buildMethodDivider(String label) =>
      Text(label, style: KubusFamilyType.of(context).small);

  void _navigateToRegister() {
    _hideEmailPassword();
    if (widget.onSwitchToRegister != null) {
      widget.onSwitchToRegister!(_emailController.text.trim());
      return;
    }
    // Carry the redirect across: creating an account is the likelier branch for
    // a guest who arrived here from a contextual activation prompt, and without
    // this the route that triggered the prompt is lost.
    Navigator.of(context).pushNamed(
      '/register',
      arguments: <String, Object?>{
        'signInBelow': true,
        if ((widget.redirectRoute ?? '').trim().isNotEmpty)
          'redirectRoute': widget.redirectRoute,
        if (widget.redirectArguments != null)
          'redirectArguments': widget.redirectArguments,
      },
    );
  }

  void _hideEmailPassword() {
    _passwordFocusNode.unfocus();
    if (!_obscureEmailPassword && mounted) {
      setState(() => _obscureEmailPassword = true);
    }
  }

  void _continueAsGuest() {
    _hideEmailPassword();
    if (context.read<SecurityGateProvider?>()?.isSigningInFromLock == true) {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
      return;
    }
    // Continuing as a guest is not an authentication. Reporting it as a
    // sign-in success made unauthenticated sessions indistinguishable from
    // real ones in the funnel.
    Navigator.of(context).pushReplacementNamed(
      signInCancellationRoute(widget.redirectRoute),
      arguments: widget.redirectArguments,
    );
  }
}
