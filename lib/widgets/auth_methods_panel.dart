import 'dart:async';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/preferred_auth_method.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:art_kubus/utils/auth_password_policy.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/auth_wallet_result_normalizer.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/auth_methods_panel_helpers.dart';
import 'package:art_kubus/widgets/auth_methods_panel_sections.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/secure_account_password_prompt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../screens/auth/two_factor_challenge_screen.dart';
import '../services/auth/two_factor_required.dart';

/// The wallet step drawn inside an account page: its one pending answer, the
/// problem said above the methods and what an embedding page is told.
mixin InlineWalletFlow<T extends StatefulWidget> on State<T> {
  Completer<Object?>? _walletResult;
  bool walletFlowOpening = false;
  bool showInlineWalletFlow = false;
  bool walletSigningIn = false;
  final walletBack = ConnectWalletBack();

  /// What stopped the last try with Google, a passkey or a wallet, said above
  /// the methods until the next try.
  String? methodProblem;
  VoidCallback? methodProblemRetry;
  bool _saidBusy = false;

  ValueChanged<bool>? get busyListener;
  bool get postAuthActive;

  /// Called inside setState as the wallet step opens or closes.
  void hidePassword();

  /// The last part is the step's answer being read after it closed.
  bool get walletBusy =>
      walletSigningIn || (walletFlowOpening && !showInlineWalletFlow);

  void forgetMethodProblem() {
    methodProblem = null;
    methodProblemRetry = null;
  }

  void setMethodProblem(String? problem, {VoidCallback? retry}) {
    if (!mounted || (methodProblem == problem && methodProblemRetry == retry)) {
      return;
    }
    setState(() {
      methodProblem = problem;
      methodProblemRetry = retry;
    });
  }

  /// Opens the step and hands its answer to [onResult], with the session as it
  /// was on opening. A step already open is only waited for.
  Future<void> runWalletStep({
    required VoidCallback onOpen,
    VoidCallback? onShown,
    required Future<void> Function(
            Object? result, int sessionEpoch, bool hadAuth)
        onResult,
  }) async {
    if (walletFlowOpening) {
      await _walletResult?.future;
      return;
    }
    walletFlowOpening = true;
    setMethodProblem(null);
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      final api = BackendApiService();
      final sessionEpoch = api.authSessionEpoch;
      final hadAuth = (api.getAuthToken() ?? '').trim().isNotEmpty;
      final answer = _walletResult = Completer<Object?>();
      setState(() {
        showInlineWalletFlow = true;
        hidePassword();
        onOpen();
      });
      onShown?.call();
      final result = await answer.future;
      if (!mounted) return;
      if (kDebugMode) {
        AppConfig.debugPrint(
            'InlineWalletFlow: completed with ${result.runtimeType}');
      }
      await onResult(result, sessionEpoch, hadAuth);
    } finally {
      // Do not restore wallet UI state if post-auth is active
      if (!postAuthActive && mounted && walletFlowOpening) {
        setState(() => walletFlowOpening = false);
      }
      _walletResult = null;
    }
  }

  /// Reads the step's answer. A step that stopped or was left brings the
  /// methods back, a stopped one with what is wrong above them. Null once the
  /// page is gone.
  Future<NormalizedWalletAuthResult?> readWalletAnswer(
    Object? routeResult, {
    required int expectedSessionEpoch,
    required bool hadAuthBeforeOpen,
    BackendApiService? apiOverride,
    String? fallbackWalletAddress,
  }) async {
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final answer = await normalizeWalletAuthResult(
      routeResult: routeResult,
      api: apiOverride ?? BackendApiService(),
      expectedSessionEpoch: expectedSessionEpoch,
      fallbackWalletAddress:
          fallbackWalletAddress ?? walletProvider.currentWalletAddress,
      hadAuthBeforeOpen: hadAuthBeforeOpen,
    );
    if (!mounted) return null;
    if (!answer.isSuccess) {
      returnToAuthOptions();
      if (answer.isFailure) {
        setMethodProblem(AppLocalizations.of(context)!.authWalletSignInFailed);
      }
    }
    return answer;
  }

  /// Closes the step and answers whoever waits for it.
  void completeWalletStep([Object? result]) {
    if (mounted && showInlineWalletFlow) {
      setState(() {
        showInlineWalletFlow = false;
        hidePassword();
      });
    }
    _answer(result);
  }

  void _answer(Object? result) {
    final answer = _walletResult;
    if (answer != null && !answer.isCompleted) answer.complete(result);
  }

  void returnToAuthOptions() {
    if (!mounted || postAuthActive) return;
    setState(() {
      showInlineWalletFlow = false;
      walletFlowOpening = false;
      hidePassword();
    });
  }

  void setWalletSigningIn(bool value) {
    if (mounted) setState(() => walletSigningIn = value);
  }

  void sayBusy(bool busy) {
    if (busy == _saidBusy) return;
    _saidBusy = busy;
    _tellHost(busy);
  }

  /// Told after the frame: an embedding page rebuilds on it.
  void _tellHost(bool busy) {
    final say = busyListener;
    if (say == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => say(busy));
  }

  @override
  void dispose() {
    if (_saidBusy) _tellHost(false);
    _answer(null);
    super.dispose();
  }
}

class AuthEmailRegistrationCapture {
  const AuthEmailRegistrationCapture({
    required this.email,
    this.typedUsername,
    this.backendUsername,
    this.displayName,
    this.walletAddress,
    this.response,
  });

  final String email;
  final String? typedUsername;
  final String? backendUsername;
  final String? displayName;
  final String? walletAddress;
  final Map<String, dynamic>? response;
}

class AuthMethodsPanel extends StatefulWidget {
  const AuthMethodsPanel({
    super.key,
    this.embedded = false,
    this.onAuthSuccess,
    this.onVerificationRequired,
    this.onEmailRegistrationCaptured,
    this.onEmailCredentialsCaptured,
    this.preferredEmailGreetingName,
    this.requireUsernameForEmailRegistration = false,
    this.googleAuthOrigin = 'signin',
    this.onError,
    this.onSwitchToSignIn,
    this.initialEmail,
    this.redirectRoute,
    this.redirectArguments,
    this.requirements = ProtectedActionRequirements.accountOnly,
    this.preferredAuthMethod,
    this.onPreferredAuthMethodConsumed,
    this.debugIsWebOverride,
    this.signInBelow = false,
    this.onBusyChanged,
  });

  final bool embedded;

  /// The page below this one is the sign-in it was opened from.
  final bool signInBelow;

  /// Told to an embedding page: true while it must not be left.
  final ValueChanged<bool>? onBusyChanged;
  final Future<void> Function(Map<String, dynamic> payload)? onAuthSuccess;
  final ValueChanged<String>? onVerificationRequired;
  final Future<void> Function(AuthEmailRegistrationCapture capture)?
      onEmailRegistrationCaptured;
  final Future<void> Function(String email, String password)?
      onEmailCredentialsCaptured;
  final String? preferredEmailGreetingName;
  final bool requireUsernameForEmailRegistration;
  final String googleAuthOrigin;
  final ValueChanged<Object>? onError;

  /// The person goes over to signing in, with the address they typed.
  final ValueChanged<String>? onSwitchToSignIn;

  /// An address typed elsewhere already: its form stands open with it.
  final String? initialEmail;

  /// Auth method already chosen upstream (e.g. on the contextual activation
  /// sheet). When set, this panel enters that method's state directly on
  /// first build instead of showing the Google/email/wallet choice again.
  final PreferredAuthMethod? preferredAuthMethod;

  /// Called once the preferred method has been acted on, so the caller can
  /// clear it and avoid re-triggering it on a later rebuild.
  final VoidCallback? onPreferredAuthMethodConsumed;

  /// Test-only override for [kIsWeb]. The focused web Google continuation
  /// surface only renders on web, which cannot be toggled in a widget test;
  /// this lets tests exercise that presentation logic directly.
  @visibleForTesting
  final bool? debugIsWebOverride;

  /// Where to land after a successful registration.
  ///
  /// Registration is the likelier branch for a guest who hit a contextual
  /// activation prompt, so the route that triggered the prompt has to survive
  /// this screen — otherwise the visitor is dropped on a generic shell and
  /// loses the artwork or marker they were looking at.
  final String? redirectRoute;
  final Object? redirectArguments;
  final ProtectedActionRequirements requirements;

  @override
  State<AuthMethodsPanel> createState() => _AuthMethodsPanelState();
}

class _AuthMethodsPanelState extends State<AuthMethodsPanel>
    with InlineWalletFlow<AuthMethodsPanel> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _usernameController = TextEditingController();
  bool _isSubmitting = false;
  AuthAttempt? _googlePrompt;
  bool _isGoogleSubmitting = false;
  String? _emailError;
  String? _passwordError;
  String? _confirmPasswordError;
  String? _usernameError;
  bool _showCompactEmailForm = false;
  // Set once the visitor asks to leave the focused web Google continuation
  // surface for the ordinary Google/email/wallet method picker.
  bool _revealAllRegistrationMethods = false;
  // Latched in initState from the upstream preferred method. The parent clears
  // `preferredAuthMethod` as soon as `onPreferredAuthMethodConsumed` fires, so
  // the focused Google continuation state has to live locally, not be derived
  // from the widget on every build.
  bool _preferredGoogleContinuationArmed = false;
  bool _googleWindowOpen = false;
  bool _postAuthFailed = false;
  bool _postAuthSettled = false;

  /// What stopped the last email registration, said above its button.
  String? _formProblem;

  int _passwordVisibilityResetVersion = 0;

  @override
  ValueChanged<bool>? get busyListener => widget.onBusyChanged;
  @override
  bool get postAuthActive => _postAuthActive;
  @override
  void hidePassword() => _passwordVisibilityResetVersion++;

  void _hideRegistrationPasswords() {
    if (!mounted) return;
    setState(() => _passwordVisibilityResetVersion++);
  }

  void _showGoogleSignInTimeout(String problem, [AuthAttempt? attempt]) {
    final owner = attempt ?? _googlePrompt ?? AuthAttempt();
    if (!mounted || !owner.current) return;
    if (widget.googleAuthOrigin == 'onboarding') {
      unawaited(OnboardingStateService.clearGoogleOnboardingRegistrationGuard(
          isCurrent: () => mounted && owner.current));
    }
    unawaited(
      TelemetryService().trackSignUpFailure(
        method: 'google',
        errorClass: 'timeout',
      ),
    );
    setMethodProblem(problem, retry: _registerWithGoogle);
  }

  // Post-auth state - shows loading surface instead of auth form
  bool _postAuthActive = false;
  Map<String, dynamic>? _postAuthPayload;
  AuthOrigin? _postAuthOrigin;
  String? _postAuthWalletAddress;
  Object? _postAuthUserId;

  bool get _treatAsWeb => widget.debugIsWebOverride ?? kIsWeb;

  /// Whether the account step should show the focused "continue with Google"
  /// surface: the visitor already chose Google upstream, and on web the Google
  /// Identity button still needs a real user click — but the method choice
  /// should not be presented a second time.
  bool get _showPreferredGoogleContinuation =>
      _preferredGoogleContinuationArmed &&
      AppConfig.enableGoogleAuth &&
      !_revealAllRegistrationMethods &&
      !_showCompactEmailForm &&
      !showInlineWalletFlow;

  @visibleForTesting
  bool get debugShowPreferredGoogleContinuation =>
      _showPreferredGoogleContinuation;

  AuthOrigin get _googlePostAuthOrigin =>
      widget.googleAuthOrigin == 'onboarding'
          ? AuthOrigin.googleOnboarding
          : AuthOrigin.google;

  @override
  void initState() {
    super.initState();
    final typed = (widget.initialEmail ?? '').trim();
    if (typed.isNotEmpty) {
      _emailController.text = typed;
      _showCompactEmailForm = true;
    }
    final preferred = widget.preferredAuthMethod;
    if (preferred == null) return;
    switch (preferred) {
      case PreferredAuthMethod.email:
        // No provider popup involved: land in the email form immediately.
        _showCompactEmailForm = true;
        break;
      case PreferredAuthMethod.google:
        if (_treatAsWeb) {
          // Web cannot auto-click the Google Identity button, but the visitor
          // already chose Google upstream: render the focused continuation
          // surface instead of the generic method picker. Latched locally so
          // it survives the parent clearing `preferredAuthMethod`.
          _preferredGoogleContinuationArmed = true;
        } else {
          // Native Google opens a provider popup that depends on the widget
          // tree being mounted; defer to the first post-frame callback to
          // avoid racing that mount.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            unawaited(_registerWithGoogle());
          });
        }
        break;
      case PreferredAuthMethod.wallet:
        // Wallet's inline surface also needs the tree mounted; same deferral.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(_showConnectWalletModal());
        });
        break;
    }
    widget.onPreferredAuthMethodConsumed?.call();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _handleAuthSuccess(
    Map<String, dynamic> payload, {
    AuthOrigin origin = AuthOrigin.emailPassword,
  }) async {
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
    if (!mounted) return;
    setState(() {
      _postAuthActive = true;
      _passwordVisibilityResetVersion++;
      _postAuthFailed = false;
      _postAuthSettled = false;
      _postAuthPayload = payload;
      _postAuthOrigin = origin;
      _postAuthWalletAddress = normalizedWalletAddress;
      _postAuthUserId = userId;
      showInlineWalletFlow = false;
      walletFlowOpening = false;
    });

    // build() shows the one PostAuthLoadingScreen from here on. A second page
    // pushed over it would start a second run.
  }

  @visibleForTesting
  bool get debugShowCompactEmailForm => _showCompactEmailForm;

  @visibleForTesting
  bool get debugShowInlineWalletFlow => showInlineWalletFlow;

  @visibleForTesting
  Future<void> debugTriggerAuthSuccess(
    Map<String, dynamic> payload, {
    AuthOrigin origin = AuthOrigin.emailPassword,
  }) {
    return _handleAuthSuccess(payload, origin: origin);
  }

  Future<void> _handleWalletFlowResult(
    Object? routeResult, {
    required int expectedSessionEpoch,
    BackendApiService? apiOverride,
    String? fallbackWalletAddress,
    bool hadAuthBeforeOpen = false,
  }) async {
    final normalized = await readWalletAnswer(
      routeResult,
      expectedSessionEpoch: expectedSessionEpoch,
      hadAuthBeforeOpen: hadAuthBeforeOpen,
      apiOverride: apiOverride,
      fallbackWalletAddress: fallbackWalletAddress,
    );
    if (normalized == null) return;

    if (normalized.isSuccess) {
      await _handleAuthSuccess(
        normalized.payload!,
        origin: AuthOrigin.wallet,
      );
      // signup_success is emitted once, from PostAuthCoordinator, when the
      // session exists. Emitting it here too double-counted wallet signups.
      return;
    }

    final reason = normalized.reason;
    if (reason != null) widget.onError?.call(reason);
    unawaited(TelemetryService().trackSignUpFailure(
      method: 'wallet',
      errorClass: reason ?? 'wallet_cancelled',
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

  Future<void> _registerWithEmail() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final termsAccepted = AuthOnboardingService.termsAcceptedForLocale(
      Localizations.localeOf(context).languageCode,
    );
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!AppConfig.enableEmailAuth) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.authEmailRegistrationDisabled)));
      return;
    }
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;
    final username = _usernameController.text.trim();
    const profileDisplayNameMaxLength = 100;
    final rawGreetingName = (widget.preferredEmailGreetingName ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final greetingName = rawGreetingName.isEmpty
        ? null
        : (rawGreetingName.length > profileDisplayNameMaxLength
            ? rawGreetingName.substring(0, profileDisplayNameMaxLength)
            : rawGreetingName);
    final fallbackDisplayNameFromUsername = username.isEmpty
        ? null
        : (username.length > profileDisplayNameMaxLength
            ? username.substring(0, profileDisplayNameMaxLength)
            : username);
    final effectiveDisplayName =
        greetingName ?? fallbackDisplayNameFromUsername;
    final emailLooksValid = email.contains('@') && email.contains('.');
    final passwordOk = AuthPasswordPolicy.isValid(password);
    final confirmOk = password == confirm;
    final usernameError = validateAuthMethodsPanelUsername(
      l10n,
      username,
      required: widget.requireUsernameForEmailRegistration,
    );
    final usernameOk = usernameError == null;

    setState(() {
      _emailError = emailLooksValid ? null : l10n.authEnterValidEmailInline;
      _passwordError = passwordOk ? null : l10n.authPasswordPolicyError;
      _confirmPasswordError =
          confirmOk ? null : l10n.authPasswordMismatchInline;
      _usernameError = usernameError;
    });
    if (!emailLooksValid || !passwordOk || !confirmOk || !usernameOk) return;

    final route = ModalRoute.of(context);
    final owner =
        AuthAttempt(accountHeld: () => mounted && (route?.isActive ?? true));
    unawaited(TelemetryService().trackSignUpAttempt(method: 'email'));
    setState(() {
      _isSubmitting = true;
      _formProblem = null;
      forgetMethodProblem();
    });
    try {
      AppConfig.debugPrint(
          'AuthMethodsPanel._registerWithEmail: start email registration');
      final api = BackendApiService();
      final registrationResponse = await owner
          .run(() => api.registerWithEmail(
                email: email,
                password: password,
                username: username.isNotEmpty ? username : null,
                displayName: effectiveDisplayName,
                termsAccepted: termsAccepted,
              ))
          .timeout(const Duration(seconds: 16), onTimeout: () {
        owner.cancel();
        throw TimeoutException('Registration timed out');
      });
      if (!mounted || !owner.current) return;
      AppConfig.debugPrint(
          'AuthMethodsPanel._registerWithEmail: registerWithEmail completed');
      final responseData =
          (registrationResponse['data'] as Map<String, dynamic>?) ??
              registrationResponse;
      final responseUser =
          (responseData['user'] as Map<String, dynamic>?) ?? responseData;
      final backendUsername = (responseUser['username'] ?? '')
          .toString()
          .replaceFirst(RegExp(r'^@+'), '')
          .trim();
      final backendDisplayName =
          (responseUser['displayName'] ?? responseUser['display_name'] ?? '')
              .toString()
              .trim();
      final backendWallet = (responseUser['walletAddress'] ??
              responseUser['wallet_address'] ??
              '')
          .toString()
          .trim();
      final backendUserId = (responseUser['userId'] ??
              responseUser['user_id'] ??
              responseUser['id'] ??
              '')
          .toString()
          .trim();
      if (widget.onEmailRegistrationCaptured == null) {
        try {
          await OnboardingStateService.rememberRegistrationAddress(email);
        } catch (_) {
          // This address is only a local hint. The mailed link can ask which
          // account to continue with if the preference store is unavailable.
        }
      } else {
        await widget.onEmailRegistrationCaptured!(
          AuthEmailRegistrationCapture(
            email: email,
            typedUsername: username.isEmpty ? null : username,
            backendUsername: backendUsername.isEmpty ? null : backendUsername,
            displayName: backendDisplayName.isNotEmpty
                ? backendDisplayName
                : effectiveDisplayName,
            walletAddress: backendWallet.isNotEmpty ? backendWallet : null,
            response: registrationResponse,
          ),
        );
      }
      if (!mounted || !owner.current) return;
      if (widget.onEmailCredentialsCaptured != null) {
        await widget.onEmailCredentialsCaptured!(email, password);
      }
      if (!mounted || !owner.current) return;
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || !owner.current) return;
      final authOnboardingScopeKey =
          OnboardingStateService.buildAuthOnboardingScopeKey(
        walletAddress: backendWallet.isEmpty ? null : backendWallet,
        userId: backendUserId.isEmpty ? email.toLowerCase() : backendUserId,
      );
      final isNewAccount =
          AuthOnboardingService.accountCreationSignal(registrationResponse) ??
              true;
      await AuthOnboardingService.markRegistrationJourneyIfNew(
        isCurrent: () => owner.current,
        prefs: prefs,
        payload: registrationResponse,
        walletAddress: backendWallet.isEmpty ? null : backendWallet,
        userId: backendUserId.isEmpty ? email.toLowerCase() : backendUserId,
      );
      if (!mounted || !owner.current) return;
      if (isNewAccount) {
        await OnboardingStateService.markAuthOnboardingPending(
          isCurrent: () => owner.current,
          prefs: prefs,
          scopeKey: authOnboardingScopeKey,
        );
      }
      if (!mounted || !owner.current) return;
      // Registered, but the server says no mail left: never claim one did.
      final mailNotSent = responseData['emailVerificationSent'] == false;
      _hideRegistrationPasswords();
      if (widget.embedded) {
        // Embedded onboarding is verification-first: avoid immediate login
        // attempts that fail on unverified accounts and confuse the flow.
        widget.onVerificationRequired?.call(email);
      } else {
        navigator.pushReplacementNamed(
          '/verify-email',
          arguments: {'email': email, if (mailNotSent) 'mailNotSent': true},
        );
      }
      if (!mailNotSent) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.authVerifyEmailRegistrationToast)),
        );
      }
      // Registration was accepted, but no session exists yet — the visitor is
      // on the verification wall and may never come back. Reporting this as a
      // signup *success* made the metric non-comparable with google/wallet
      // (which do have a session at their success point) and overstated
      // activation. `signup_success` now fires from PostAuthCoordinator, at
      // the point an authenticated session actually exists.
      final verificationRequested =
          (responseData['emailVerificationSent'] == true) ||
              (responseData['requiresEmailVerification'] == true);
      unawaited(TelemetryService().trackRegistrationSubmitted(
        method: 'email',
        requiresEmailVerification: verificationRequested,
      ));
      if (responseData['emailVerificationSent'] == true) {
        unawaited(TelemetryService().trackEmailVerificationSent());
      }
      AppConfig.debugPrint(
          'AuthMethodsPanel._registerWithEmail: success path complete');
      // Note: email registration no longer creates a session until verification.
      // Avoid writing local account/session state here.
    } on TimeoutException catch (e) {
      if (!owner.sameSession) return;
      widget.onError?.call(e);
      // A timeout is a failed attempt like any other: omitting it left
      // attempts != successes + failures in the funnel.
      unawaited(TelemetryService()
          .trackSignUpFailure(method: 'email', errorClass: 'timeout'));
      if (!mounted) return;
      setState(() => _formProblem = l10n.commonNetworkErrorToast);
    } catch (e) {
      if (!mounted || !owner.current) return;
      widget.onError?.call(e);
      unawaited(TelemetryService().trackSignUpFailure(
          method: 'email', errorClass: e.runtimeType.toString()));
      if (!mounted) return;
      if (isRecentSignInRequired(e)) {
        setState(() {
          _emailError = l10n.authSignInFirstForEmail;
          _showCompactEmailForm = true;
        });
        return;
      }
      final usernameTaken = isAuthMethodsPanelUsernameTakenConflict(e);
      if (usernameTaken) {
        _hideRegistrationPasswords();
        setState(() {
          _emailError = null;
          _usernameError = l10n.authUsernameAlreadyTaken;
          _showCompactEmailForm = true;
        });
        return;
      }

      if (isAuthMethodsPanelDuplicateEmailConflict(e)) {
        _hideRegistrationPasswords();
        setState(() {
          _emailError = l10n.authAccountAlreadyExistsToast;
          _showCompactEmailForm = true;
        });
        return;
      }

      final minutes =
          e is BackendApiRequestException ? e.retryAfterMinutes : null;
      setState(() => _formProblem = minutes == null
          ? l10n.authRegistrationFailed
          : l10n.authSendAgainInMinutes(minutes));
    } finally {
      AppConfig.debugPrint(
          'AuthMethodsPanel._registerWithEmail: clearing submit loading state');
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _registerWithGoogle() async {
    final l10n = AppLocalizations.of(context)!;
    if (_busy) {
      return;
    }
    if (!AppConfig.enableGoogleAuth) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authGoogleSignInDisabled)));
      return;
    }

    // Web sign-in is handled by the dedicated web button widget.
    if (kIsWeb) {
      return;
    }
    unawaited(TelemetryService().trackSignUpAttempt(method: 'google'));
    setState(() {
      _isGoogleSubmitting = true;
      forgetMethodProblem();
    });
    final route = ModalRoute.of(context);
    final owner =
        AuthAttempt(accountHeld: () => mounted && (route?.isActive ?? true));
    try {
      if (widget.googleAuthOrigin == 'onboarding') {
        await OnboardingStateService.markGoogleOnboardingRegistrationStarted(
            isCurrent: () => owner.current);
      }
      if (!mounted || !owner.current) return;
      final attempt = await runGoogleSignInAttempt(
        signIn: GoogleAuthService().signIn,
      );
      if (!mounted || !owner.current) return;
      final googleResult = attempt.result;
      if (googleResult == null) {
        final timeoutProblem = googleSignInAttemptProblem(
          attempt,
          timeoutMessage: l10n.authGoogleSignInFailed,
        );
        if (timeoutProblem != null) {
          _showGoogleSignInTimeout(timeoutProblem, owner);
          return;
        }
        if (widget.googleAuthOrigin == 'onboarding') {
          await OnboardingStateService.clearGoogleOnboardingRegistrationGuard(
              isCurrent: () => owner.current);
          if (!mounted || !owner.current) return;
        }
        unawaited(TelemetryService()
            .trackSignUpFailure(method: 'google', errorClass: 'cancelled'));
        setState(() => _isGoogleSubmitting = false);
        return;
      }
      final api = BackendApiService();
      // Never auto-create a wallet during Google registration. Wallet setup
      // is a dedicated step that binds to the authenticated users.id.
      if (!mounted) return;
      final result = await signInThroughSecondStep(
        context,
        () => owner.run(
            () => api.loginWithGoogle(
                  idToken: googleResult.idToken,
                  code: googleResult.serverAuthCode,
                  email: googleResult.email,
                  displayName: googleResult.displayName,
                  origin: widget.googleAuthOrigin,
                ),
            open: () => mounted),
      );
      if (result == null || !mounted || !owner.current) return;
      await _handleAuthSuccess(result, origin: _googlePostAuthOrigin);
    } catch (e) {
      if (!mounted || !owner.current) return;
      widget.onError?.call(e);
      unawaited(TelemetryService().trackSignUpFailure(
          method: 'google', errorClass: e.runtimeType.toString()));
      setMethodProblem(l10n.authGoogleSignInFailed);
    } finally {
      if (mounted) setState(() => _isGoogleSubmitting = false);
    }
  }

  void _navigateToSignIn() {
    _hideRegistrationPasswords();
    if (widget.onSwitchToSignIn != null) {
      widget.onSwitchToSignIn!(_emailController.text.trim());
      return;
    }
    if (widget.signInBelow && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    // Where the person came from, and what they typed, go along.
    final email = _emailController.text.trim();
    final redirect = (widget.redirectRoute ?? '').trim();
    Navigator.of(context).pushReplacementNamed(
      '/sign-in',
      arguments: <String, Object?>{
        if (redirect.isNotEmpty) 'redirectRoute': redirect,
        if (widget.redirectArguments != null)
          'redirectArguments': widget.redirectArguments,
        if (email.isNotEmpty) 'email': email,
      },
    );
  }

  /// A request is out: leaving now would drop its answer and leave a session
  /// nothing has set up. The last part is the wallet step's answer being read
  /// after it closed.
  bool get _busy =>
      _isSubmitting || _isGoogleSubmitting || _googleWindowOpen || walletBusy;

  /// The page's one Back: out of the email or wallet step to the methods,
  /// else out of registration.
  void _back() {
    if (AppConfig.web3Enabled && showInlineWalletFlow && walletBack.step()) {
      return;
    }
    if (_busy) return;
    if (showInlineWalletFlow) {
      completeWalletStep();
    } else if (_showCompactEmailForm) {
      setState(() => _showCompactEmailForm = false);
    } else {
      AuthEntryShell.back(context, _navigateToSignIn);
    }
  }

  Future<void> _showConnectWalletModal() async {
    if (!AppConfig.web3Enabled) return;
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableWalletConnect || !AppConfig.enableWeb3) {
      setMethodProblem(l10n.authWalletConnectionDisabled);
      return;
    }
    unawaited(TelemetryService().trackSignUpAttempt(method: 'wallet'));
    await runWalletStep(
      onOpen: () => _showCompactEmailForm = false,
      onResult: (result, sessionEpoch, hadAuth) => _handleWalletFlowResult(
        result,
        expectedSessionEpoch: sessionEpoch,
        hadAuthBeforeOpen: hadAuth,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // A wallet asked to sign is the one request Back may call off.
    final awaitingSignature = context.select<WalletProvider?, bool>(
        (wallet) => wallet?.awaitingSignInSignature ?? false);
    final hostBusy =
        _busy || (_postAuthActive && !_postAuthFailed && !_postAuthSettled);
    sayBusy(hostBusy);

    // If post-auth is in progress, show loading screen instead of auth form
    if (_postAuthActive) {
      return PostAuthLoadingScreen(
        payload: _postAuthPayload ?? {},
        origin: _postAuthOrigin ?? AuthOrigin.emailPassword,
        walletAddress: _postAuthWalletAddress,
        userId: _postAuthUserId,
        registrationOpenedFromSignIn: widget.signInBelow,
        redirectRoute: widget.redirectRoute,
        redirectArguments: widget.redirectArguments,
        requirements: widget.requirements,
        onBeforeSavedItemsSync: _postAuthOrigin == AuthOrigin.google ||
                _postAuthOrigin == AuthOrigin.googleOnboarding
            ? () => maybeShowGooglePasswordUpgradePrompt(
                context, _postAuthPayload ?? const <String, dynamic>{})
            : null,
        onFailed: (failed) {
          if (mounted && failed != _postAuthFailed) {
            setState(() => _postAuthFailed = failed);
          }
        },
        onSuperseded: () {
          if (!mounted) return;
          setState(() {
            _postAuthActive = false;
            _passwordVisibilityResetVersion++;
            walletFlowOpening = false;
          });
        },
        embedded: widget.embedded,
        modalReauth: false,
        requiresWalletBackup: false,
        presentation: widget.embedded
            ? PostAuthLoadingPresentation.inline
            : PostAuthLoadingPresentation.fullScreen,
        onAuthSuccess: widget.onAuthSuccess == null
            ? null
            : (payload) async {
                try {
                  await widget.onAuthSuccess!(payload);
                } finally {
                  if (mounted) setState(() => _postAuthSettled = true);
                }
              },
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final alternatives = AuthEmailSignInAlternatives.fromConfig();
    final enableWallet = alternatives.walletEnabled;
    final enableEmail = AppConfig.enableEmailAuth;
    final enableGoogle = alternatives.googleEnabled;
    final compactLayout =
        widget.embedded || MediaQuery.sizeOf(context).height < 820;

    final form = AuthMethodsPanelRegistrationMethods(
      embedded: widget.embedded,
      colorScheme: colorScheme,
      roles: roles,
      showCompactEmailForm: _showCompactEmailForm,
      showInlineWalletFlow: AppConfig.web3Enabled && showInlineWalletFlow,
      enableWallet: enableWallet,
      enableEmail: enableEmail,
      enableGoogle: enableGoogle,
      isGoogleSubmitting: _isGoogleSubmitting || _googleWindowOpen,
      held: _busy,
      problem: methodProblem,
      onRetryProblem: methodProblemRetry,
      onGoogleBusyChanged: (open) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        _googlePrompt = open
            ? AuthAttempt(
                accountHeld: () => mounted && (route?.isActive ?? true))
            : null;
        setState(() {
          _googleWindowOpen = open;
          if (open) {
            forgetMethodProblem();
          }
        });
      },
      onGoogleTimeout: (problem) => _showGoogleSignInTimeout(problem),
      showPreferredGoogleContinuation: _showPreferredGoogleContinuation,
      emailFormShell: AuthMethodsPanelEmailFormShell(
        emailController: _emailController,
        passwordController: _passwordController,
        confirmPasswordController: _confirmPasswordController,
        usernameController: _usernameController,
        requireUsername: widget.requireUsernameForEmailRegistration,
        emailError: _emailError,
        passwordError: _passwordError,
        confirmPasswordError: _confirmPasswordError,
        usernameError: _usernameError,
        onSubmit: _registerWithEmail,
        isSubmitting: _isSubmitting,
        problem: _formProblem,
        passwordVisibilityResetVersion: _passwordVisibilityResetVersion,
        compact: compactLayout,
        onBack: widget.embedded
            ? () {
                if (!_busy) {
                  _hideRegistrationPasswords();
                  setState(() => _showCompactEmailForm = false);
                }
              }
            : null,
      ),
      inlineWalletSurface: AuthMethodsPanelInlineWalletSurface(
        back: widget.embedded ? null : walletBack,
        onRequestClose: completeWalletStep,
        onFlowComplete: completeWalletStep,
        onSigningInChanged: setWalletSigningIn,
      ),
      onShowCompactEmailForm: () {
        setState(() {
          _showCompactEmailForm = true;
          _passwordVisibilityResetVersion++;
          _formProblem = null;
          forgetMethodProblem();
        });
      },
      onShowConnectWalletModal: _showConnectWalletModal,
      onGooglePressed: _registerWithGoogle,
      onRevealAllRegistrationMethods: () {
        setState(() => _revealAllRegistrationMethods = true);
      },
      onWebGoogleAuthResult: (GoogleAuthResult googleResult) async {
        final owner = _googlePrompt ?? AuthAttempt();
        if (!mounted || !owner.current || _isGoogleSubmitting) {
          return;
        }
        unawaited(
          TelemetryService().trackSignUpAttempt(method: 'google'),
        );
        setMethodProblem(null);
        if (!_isGoogleSubmitting && mounted) {
          setState(() => _isGoogleSubmitting = true);
        }
        try {
          if (widget.googleAuthOrigin == 'onboarding') {
            await OnboardingStateService
                .markGoogleOnboardingRegistrationStarted(
                    isCurrent: () => mounted && owner.current);
          }
          final api = BackendApiService();
          if (!context.mounted || !owner.current) return;
          final result = await signInThroughSecondStep(
            context,
            () => owner.run(
                () => api.loginWithGoogle(
                      idToken: googleResult.idToken,
                      code: googleResult.serverAuthCode,
                      email: googleResult.email,
                      displayName: googleResult.displayName,
                      origin: widget.googleAuthOrigin,
                    ),
                open: () => mounted),
          );
          if (result == null || !mounted || !owner.current) return;
          await _handleAuthSuccess(result, origin: _googlePostAuthOrigin);
        } finally {
          if (mounted) {
            setState(() => _isGoogleSubmitting = false);
          }
        }
      },
      onWebGoogleAuthError: (Object error) {
        final owner = _googlePrompt ?? AuthAttempt();
        if (!mounted || !owner.current) return;
        if (widget.googleAuthOrigin == 'onboarding') {
          unawaited(
            OnboardingStateService.clearGoogleOnboardingRegistrationGuard(
                isCurrent: () => mounted && owner.current),
          );
        }
        widget.onError?.call(error);
        unawaited(
          TelemetryService().trackSignUpFailure(
            method: 'google',
            errorClass: error.runtimeType.toString(),
          ),
        );
        if (!mounted) return;
        setMethodProblem(l10n.authGoogleSignInFailed);
      },
    );

    if (widget.embedded) {
      return widget.onSwitchToSignIn == null || _postAuthActive
          ? form
          : AuthOtherForm(
              form: form,
              label: l10n.authHaveAccountSignIn,
              onPressed: _busy ? null : _navigateToSignIn,
            );
    }

    final shell = AuthEntryShell(
      title: l10n.authTitleRegister,
      lead: l10n.authRegisterLead,
      drawing: AuthDrawing.bunting,
      onBack: _back,
      backHeld: _busy && !(walletSigningIn && awaitingSignature),
      footer: <Widget>[
        TextButton(
          onPressed: _busy ? null : _navigateToSignIn,
          child: Text(l10n.authHaveAccountSignIn),
        ),
      ],
      form: form,
    );
    // The system's Back does what the page's own does.
    return PopScope(
      canPop: !_busy && !showInlineWalletFlow && !_showCompactEmailForm,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: shell,
    );
  }
}
