import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/config.dart';
import '../../services/auth_redirect_controller.dart';
import '../../providers/deferred_onboarding_provider.dart';
import '../../providers/wallet_provider.dart';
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
import '../../widgets/auth/post_auth_loading_screen.dart';
import '../../widgets/common/kubus_password_visibility_toggle.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/auth_google_wallet.dart';
import '../../utils/keyboard_inset_resolver.dart';
import '../../utils/auth_wallet_result_normalizer.dart';
import '../web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

@visibleForTesting
String signInCancellationRoute(String? redirectRoute) {
  final normalized = (redirectRoute ?? '').trim();
  return normalized.isEmpty ? '/main' : normalized;
}

@visibleForTesting
String signInPasskeyError(AppLocalizations l10n, Object error) {
  final failure = mapBackendPasskeyException(error);
  if (!AppConfig.allowsDestination(AppDestination.wallet) &&
      (failure.code == PasskeyErrorCode.unavailable ||
          failure.code == PasskeyErrorCode.unknown)) {
    return '${l10n.authPasskeySignInFailed}. ${l10n.authStoreMethods}';
  }
  return failure.message;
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
    this.postAuthCoordinator = const PostAuthCoordinator(),
  });

  final String? redirectRoute;
  final Object? redirectArguments;
  final String? initialEmail;
  final FutureOr<void> Function(Map<String, dynamic> payload)? onAuthSuccess;
  final bool embedded;
  final String googleAuthOrigin;
  final ValueChanged<String>? onVerificationRequired;
  final VoidCallback? onSwitchToRegister;
  final bool requiresWalletSetup;

  /// The capability the originating action needs; an account alone by default.
  final ProtectedActionRequirements requirements;
  final PostAuthCoordinator postAuthCoordinator;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  bool _isEmailSubmitting = false;
  bool _isGoogleSubmitting = false;
  bool _isPasskeySubmitting = false;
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
      _emailController.text = seededEmail;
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
      try {
        final parsed = jsonDecode((error.body ?? '').toString());
        if (parsed is Map) {
          final code =
              (parsed['errorCode'] ?? parsed['code'] ?? '').toString().trim();
          if (code.isNotEmpty) return code;
        }
      } catch (_) {}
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
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.authWalletSignInFailed)),
        tone: KubusSnackBarTone.error,
      );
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
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableEmailAuth) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authEmailSignInDisabled)));
      return;
    }
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.length < 8) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authEnterValidEmailPassword)));
      return;
    }
    unawaited(TelemetryService().trackSignInAttempt(method: 'email'));
    setState(() => _isEmailSubmitting = true);
    try {
      final api = BackendApiService();
      final result = await api.loginWithEmail(email: email, password: password);
      await _handleAuthSuccess(result, origin: AuthOrigin.emailPassword);
      unawaited(TelemetryService().trackSignInSuccess(method: 'email'));
    } catch (e) {
      unawaited(TelemetryService().trackSignInFailure(
          method: 'email', errorClass: e.runtimeType.toString()));
      if (!mounted) return;
      if (_isEmailPasswordNotConfigured(e)) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(
              AppConfig.allowsDestination(AppDestination.wallet)
                  ? l10n.authWalletOnlyAccountSignInHint
                  : l10n.authEmailSignInFailed,
            ),
          ),
          tone: KubusSnackBarTone.error,
        );
        return;
      }
      if (isTwoFactorRequiredError(e)) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authTwoStepNeedsUpdate)),
        );
        return;
      }
      if (e is BackendApiRequestException && e.statusCode == 403) {
        try {
          final decoded = jsonDecode((e.body ?? '').toString());
          if (decoded is Map && decoded['requiresEmailVerification'] == true) {
            if (widget.embedded) {
              widget.onVerificationRequired?.call(email);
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
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authEmailSignInFailed)));
    } finally {
      if (mounted) setState(() => _isEmailSubmitting = false);
    }
  }

  Future<void> _signInWithPasskey() async {
    final l10n = AppLocalizations.of(context)!;
    if (_isPasskeySubmitting) return;
    if (!AppConfig.isFeatureEnabled('passkeySignIn') || !kIsWeb) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.walletRecoveryPasskeyUnavailableTitle)),
      );
      return;
    }
    unawaited(TelemetryService().trackSignInAttempt(method: 'passkey'));
    setState(() => _isPasskeySubmitting = true);
    try {
      final supported = await isWalletBackupPasskeySupported();
      if (!supported) {
        throw const PasskeyAppException(
          PasskeyErrorCode.unavailable,
          'Passkeys are not available in this browser. Use email, Google, or wallet sign-in.',
        );
      }
      final api = BackendApiService();
      final options = await api.getPasskeyLoginOptions(
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
      );
      final assertion = await getWalletBackupPasskeyAssertion(options);
      final result = await api.verifyPasskeyLogin(
        responsePayload: withoutPrfOutput(assertion),
      );
      if (!mounted) return;
      await _handleAuthSuccess(result, origin: AuthOrigin.passkey);
      unawaited(TelemetryService().trackSignInSuccess(method: 'passkey'));
    } catch (e) {
      final message = signInPasskeyError(l10n, e);
      unawaited(TelemetryService().trackSignInFailure(
        method: 'passkey',
        errorClass:
            e is PasskeyAppException ? e.code.name : e.runtimeType.toString(),
      ));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(message)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _isPasskeySubmitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    final l10n = AppLocalizations.of(context)!;
    if (_isGoogleSubmitting) {
      return;
    }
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
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authGoogleRateLimitedRetryIn(friendly))),
        );
        unawaited(TelemetryService()
            .trackSignInFailure(method: 'google', errorClass: 'rate_limited'));
        return;
      }
    }

    setState(() => _isGoogleSubmitting = true);
    try {
      final googleResult = await GoogleAuthService().signIn();
      if (googleResult == null) {
        _setGoogleAuthDiagnostics('cancelled', code: 'user_cancelled');
        unawaited(TelemetryService()
            .trackSignInFailure(method: 'google', errorClass: 'cancelled'));
        if (!mounted) return;
        setState(() => _isGoogleSubmitting = false);
        return;
      }
      await _completeGoogleSignIn(googleResult);
      _setGoogleAuthDiagnostics('success');
      unawaited(TelemetryService().trackSignInSuccess(method: 'google'));
    } catch (e) {
      _setGoogleAuthDiagnostics('native_error', code: _googleErrorCode(e));
      unawaited(TelemetryService().trackSignInFailure(
          method: 'google', errorClass: e.runtimeType.toString()));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(signInFailureMessage(
            e,
            fallbackMessage: l10n.authGoogleSignInFailed,
            twoStepMessage: l10n.authTwoStepNeedsUpdate,
          )),
        ),
      );
    } finally {
      if (mounted) setState(() => _isGoogleSubmitting = false);
    }
  }

  Future<void> _completeGoogleSignIn(GoogleAuthResult googleResult) async {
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
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authGoogleRateLimitedRetryIn(friendly))),
        );
        unawaited(TelemetryService()
            .trackSignInFailure(method: 'google', errorClass: 'rate_limited'));
        return;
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
    late final Map<String, dynamic> result;
    try {
      // Never auto-create a wallet during Google auth. Wallet setup is a
      // dedicated post-auth step that binds to the authenticated users.id.
      result = await loginWithGoogleWalletRecovery(
        api: api,
        googleResult: googleResult,
        walletAddress: null,
        createSignerBackedWallet: () async => null,
        origin: widget.googleAuthOrigin,
      );
    } catch (e) {
      _setGoogleAuthDiagnostics('backend_error', code: _googleErrorCode(e));
      rethrow;
    }

    // Clear any stored cooldown on success.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('rate_limit_auth_google_until');
      _googleRateLimitUntilMs = null;
    } catch (_) {}

    if (!mounted) return;
    _setGoogleAuthDiagnostics('profile_hydration');
    await _handleAuthSuccess(result, origin: _googlePostAuthOrigin);
    _setGoogleAuthDiagnostics('success');
  }

  Future<void> _showConnectWalletFlow({
    int initialStep = 0,
    String? requiredWalletAddress,
  }) async {
    if (_walletFlowOpening) {
      await _walletFlowCompleter?.future;
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.enableWalletConnect || !AppConfig.enableWeb3) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.authWalletConnectionDisabled)));
      return;
    }

    _walletFlowOpening = true;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final isDark = theme.brightness == Brightness.dark;
    final web3 = AppConfig.allowsDestination(AppDestination.wallet);
    final enableWallet = web3 && AppConfig.enableWalletConnect;
    final enableEmail = AppConfig.enableEmailAuth;
    final enableGoogle = AppConfig.enableGoogleAuth;
    final enablePasskey = AppConfig.isFeatureEnabled('passkeySignIn') && kIsWeb;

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
      return form;
    }

    return AuthEntryShell(
      title: l10n.authSignInTitle,
      subtitle: web3 ? l10n.authSignInSubtitle : l10n.authStoreDiscovery,
      heroIcon: Icons.login_rounded,
      allowMobilePageScroll: false,
      highlights: [
        web3 ? l10n.authHighlightSignInMethods : l10n.authStoreMethods,
        l10n.authHighlightNoFees,
        web3 ? l10n.authHighlightControl : l10n.authStoreCommunity,
      ],
      topAction: postAuthLoading == null
          ? TextButton(
              onPressed: _continueAsGuest,
              style: TextButton.styleFrom(
                foregroundColor: colorScheme.onSurface,
                backgroundColor:
                    colorScheme.surface.withValues(alpha: isDark ? 0.16 : 0.78),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.md,
                  vertical: 10,
                ),
              ),
              child: Text(l10n.commonSkip),
            )
          : null,
      footer: postAuthLoading == null
          ? Center(
              child: TextButton(
                onPressed: _navigateToRegister,
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.onSurface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpacing.md,
                    vertical: KubusSpacing.xs,
                  ),
                ),
                child: Text(l10n.authNeedAccountRegister),
              ),
            )
          : null,
      form: form,
    );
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
      requiresWalletSetup: widget.requiresWalletSetup,
      requirements: widget.requirements,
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
                  'SignInScreen: onAuthSuccess callback failed: $e',
                );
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final roles = KubusColorRoles.of(context);
    final showEmailForm = _showCompactEmailForm;
    final viewportSize = MediaQuery.sizeOf(context);
    final keyboardVisible = KeyboardInsetResolver.isKeyboardVisible(context);
    final compactLayout = widget.embedded ||
        keyboardVisible ||
        viewportSize.height < 820 ||
        viewportSize.width < 430;
    final showSectionCopy = !widget.embedded && !compactLayout;
    final methodGap = compactLayout ? KubusSpacing.sm : KubusSpacing.md;
    final emailSurface = Color.lerp(
        colorScheme.surface, colorScheme.primary, isDark ? 0.18 : 0.10)!;
    final walletAccent = roles.web3MarketplaceAccent;
    final walletBorder = walletAccent.withValues(alpha: isDark ? 0.34 : 0.26);
    final hasPrimaryMethods = enableGoogle || enableEmail || enablePasskey;

    final authMethods = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSectionCopy) ...[
          Text(
            showEmailForm
                ? l10n.authOrLogInWithEmailOrUsername
                : AppConfig.allowsDestination(AppDestination.wallet)
                    ? l10n.authHighlightSignInMethods
                    : l10n.authStoreMethods,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          Text(
            AppConfig.allowsDestination(AppDestination.wallet)
                ? l10n.authSignInSubtitle
                : l10n.authStoreDiscovery,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.66),
                  height: 1.45,
                ),
          ),
          SizedBox(height: compactLayout ? KubusSpacing.md : KubusSpacing.lg),
        ],
        if (!showEmailForm && enableGoogle) ...[
          if (kIsWeb)
            GoogleSignInWebButton(
              colorScheme: colorScheme,
              isLoading: _isGoogleSubmitting,
              onAuthResult: (GoogleAuthResult googleResult) async {
                if (_isGoogleSubmitting) {
                  return;
                }
                if (mounted) {
                  setState(() => _isGoogleSubmitting = true);
                }
                _setGoogleAuthDiagnostics('web_auth_event');
                try {
                  unawaited(
                    TelemetryService().trackSignInAttempt(method: 'google'),
                  );
                  await _completeGoogleSignIn(googleResult);
                  _setGoogleAuthDiagnostics('success');
                  unawaited(
                    TelemetryService().trackSignInSuccess(method: 'google'),
                  );
                } catch (error) {
                  _setGoogleAuthDiagnostics(
                    'web_error',
                    code: _googleErrorCode(error),
                  );
                  unawaited(
                    TelemetryService().trackSignInFailure(
                      method: 'google',
                      errorClass: error.runtimeType.toString(),
                    ),
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showKubusSnackBar(
                      SnackBar(
                        content: Text(signInFailureMessage(
                          error,
                          fallbackMessage: l10n.authGoogleSignInFailed,
                          twoStepMessage: l10n.authTwoStepNeedsUpdate,
                        )),
                      ),
                    );
                  }
                } finally {
                  if (mounted) {
                    setState(() => _isGoogleSubmitting = false);
                  }
                }
              },
              onAuthError: (Object error) {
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
                ScaffoldMessenger.of(context).showKubusSnackBar(
                  SnackBar(
                    content: Text(signInFailureMessage(
                      error,
                      fallbackMessage: l10n.authGoogleSignInFailed,
                      twoStepMessage: l10n.authTwoStepNeedsUpdate,
                    )),
                  ),
                );
              },
            )
          else
            GoogleSignInButton(
              onPressed: _signInWithGoogle,
              isLoading: _isGoogleSubmitting,
              colorScheme: colorScheme,
            ),
          if (enableEmail || enablePasskey || enableWallet)
            SizedBox(height: methodGap),
        ],
        if (!showEmailForm && enableEmail) ...[
          KubusAuthMethodButton(
            onPressed: () {
              setState(() {
                _showCompactEmailForm = true;
              });
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _emailFocusNode.requestFocus();
                }
              });
            },
            icon: Icons.email_outlined,
            label: l10n.authContinueWithEmail,
            variant: KubusButtonVariant.secondary,
            backgroundColor: emailSurface,
            foregroundColor: colorScheme.onSurface,
            isFullWidth: true,
          ),
          if (enablePasskey || enableWallet) SizedBox(height: methodGap),
        ],
        if (!showEmailForm && enablePasskey) ...[
          KubusAuthMethodButton(
            onPressed: _isPasskeySubmitting
                ? null
                : () => unawaited(_signInWithPasskey()),
            icon: Icons.key_rounded,
            label: l10n.authContinueWithPasskey,
            variant: KubusButtonVariant.secondary,
            backgroundColor: colorScheme.surface.withValues(
              alpha: isDark ? 0.18 : 0.62,
            ),
            foregroundColor: colorScheme.onSurface,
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
          Text(
            l10n.authSelfCustodyWalletHint,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.64),
                  height: 1.35,
                ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          KubusAuthMethodButton(
            onPressed: () => unawaited(_showConnectWalletFlow()),
            leading: Icon(
              Icons.account_balance_wallet_outlined,
              color: walletAccent,
            ),
            label: l10n.authUseWalletInstead,
            variant: KubusButtonVariant.secondary,
            foregroundColor: colorScheme.onSurface,
            borderColor: walletBorder,
            isFullWidth: true,
          ),
        ],
        if (showEmailForm) ...[
          _buildEmailForm(),
          SizedBox(height: methodGap),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                setState(() => _showCompactEmailForm = false);
              },
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.82),
              ),
              child: Text(l10n.commonBack),
            ),
          ),
        ],
      ],
    );
    final constrainedAuthMethods = Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: authMethods,
      ),
    );

    final inlineWallet = ConnectWallet(
      embedded: true,
      authInline: true,
      initialStep: _walletInlineInitialStep,
      telemetryAuthFlow: 'signin',
      requiredWalletAddress: _walletInlineRequiredWalletAddress,
      onRequestClose: () => _completeInlineWalletFlow(),
      onFlowComplete: (result) => _completeInlineWalletFlow(result),
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: KeyedSubtree(
        key: ValueKey<String>(
          _showInlineWalletFlow ? 'signin-wallet-inline' : 'signin-auth-forms',
        ),
        child: _showInlineWalletFlow ? inlineWallet : constrainedAuthMethods,
      ),
    );
  }

  Widget _buildEmailForm() {
    final viewportSize = MediaQuery.sizeOf(context);
    final compact = widget.embedded ||
        KeyboardInsetResolver.isKeyboardVisible(context) ||
        viewportSize.height < 820 ||
        viewportSize.width < 430;
    final fieldGap = compact ? KubusSpacing.sm : KubusSpacing.md;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _emailController,
          focusNode: _emailFocusNode,
          autofocus: _showCompactEmailForm,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          onSubmitted: (_) => _passwordFocusNode.requestFocus(),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: _authInputDecoration(
            context,
            label: AppLocalizations.of(context)!.commonEmail,
            compact: compact,
          ),
        ),
        SizedBox(height: fieldGap),
        TextField(
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          obscureText: _obscureEmailPassword,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => _submitEmail(),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: _authInputDecoration(
            context,
            label: AppLocalizations.of(context)!.commonPassword,
            compact: compact,
            suffixIcon: KubusPasswordVisibilityToggle(
              obscured: _obscureEmailPassword,
              onPressed: () {
                setState(() => _obscureEmailPassword = !_obscureEmailPassword);
              },
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              final email = _emailController.text.trim();
              Navigator.of(context).pushNamed(
                '/forgot-password',
                arguments: {'email': email},
              );
            },
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.82),
            ),
            child: Text(AppLocalizations.of(context)!.authForgotPasswordLink),
          ),
        ),
        SizedBox(height: fieldGap),
        KubusButton(
          onPressed: _isEmailSubmitting ? null : _submitEmail,
          isLoading: _isEmailSubmitting,
          icon: _isEmailSubmitting ? null : Icons.login_rounded,
          label: _isEmailSubmitting
              ? AppLocalizations.of(context)!.commonWorking
              : AppLocalizations.of(context)!.authSignInWithEmail,
          isFullWidth: true,
        ),
      ],
    );
  }

  Widget _buildMethodDivider(String label) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Divider(
            color: scheme.outlineVariant.withValues(alpha: 0.4),
            height: 1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.56),
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        Expanded(
          child: Divider(
            color: scheme.outlineVariant.withValues(alpha: 0.4),
            height: 1,
          ),
        ),
      ],
    );
  }

  InputDecoration _authInputDecoration(
    BuildContext context, {
    required String label,
    bool compact = false,
    Widget? suffixIcon,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: scheme.outlineVariant.withValues(alpha: 0.12),
      ),
    );
    return InputDecoration(
      labelText: label,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: scheme.surface.withValues(alpha: 0.54),
      hoverColor: scheme.surface.withValues(alpha: 0.62),
      contentPadding: EdgeInsets.symmetric(
        horizontal: KubusSpacing.md,
        vertical: compact ? 14 : 18,
      ),
      enabledBorder: border,
      border: border,
      focusedBorder: border.copyWith(
        borderSide: KubusBorders.focusSide(context),
      ),
      errorBorder: border.copyWith(
        borderSide: BorderSide(color: scheme.error.withValues(alpha: 0.56)),
      ),
      focusedErrorBorder: border.copyWith(
        borderSide: BorderSide(color: scheme.error),
      ),
    );
  }

  void _navigateToRegister() {
    if (widget.onSwitchToRegister != null) {
      widget.onSwitchToRegister!.call();
      return;
    }
    // Carry the redirect across: creating an account is the likelier branch for
    // a guest who arrived here from a contextual activation prompt, and without
    // this the route that triggered the prompt is lost.
    Navigator.of(context).pushNamed(
      '/register',
      arguments: <String, Object?>{
        if ((widget.redirectRoute ?? '').trim().isNotEmpty)
          'redirectRoute': widget.redirectRoute,
        if (widget.redirectArguments != null)
          'redirectArguments': widget.redirectArguments,
      },
    );
  }

  void _continueAsGuest() {
    // Continuing as a guest is not an authentication. Reporting it as a
    // sign-in success made unauthenticated sessions indistinguishable from
    // real ones in the funnel.
    Navigator.of(context).pushReplacementNamed(
      signInCancellationRoute(widget.redirectRoute),
      arguments: widget.redirectArguments,
    );
  }
}
