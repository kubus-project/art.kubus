import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import '../../../widgets/security/recent_sign_in_sheet.dart';
import '../../../widgets/inline_loading.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../../../config/api_keys.dart';
import '../../../services/event_bus.dart';
import '../../../providers/chat_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/app_refresh_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/recent_activity_provider.dart';
import '../../../providers/security_gate_provider.dart';
import '../../../services/auth/two_factor_required.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/app_bootstrap_service.dart';
import '../../../services/security/post_auth_security_setup_service.dart';
import '../../../services/user_service.dart';
import '../../../services/telemetry/telemetry_service.dart';
import '../../../services/wallet_session_sync_dependencies.dart';
import '../../../services/wallet_session_sync_service.dart';
import '../../../models/user.dart';
import '../../../widgets/auth_entry_shell.dart' show AuthOtherWays;
import '../../../widgets/auth_wallet_entry_menu.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/kubus_auth_method_button.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_failure.dart';
import '../../../widgets/forms/kubus_form.dart';
import '../../../widgets/glass_components.dart';
import '../../../widgets/wallet_mnemonic_backup_prompt.dart';
import '../../../widgets/wallet_backup_prompts.dart';
import '../../../widgets/security/secure_screen.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../utils/wallet_utils.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../../services/browser_solana_wallet_service.dart';
import '../../auth/two_factor_challenge_screen.dart';
import '../../../services/external_wallet_signer_service.dart';

/// Lets the page that hosts the wallet step own its one Back.
class ConnectWalletBack {
  bool Function()? _step;

  /// One Back inside the wallet step: calls a pending signature off, or goes
  /// up one step. False when there is nothing left inside to go back from.
  bool step() => _step?.call() ?? false;
}

class ConnectWallet extends StatefulWidget with DesktopPageHead {
  final int initialStep;
  final String? telemetryAuthFlow;
  final String? requiredWalletAddress;
  final bool embedded;
  final bool authInline;
  final bool authenticatedAccountLinkingOnly;
  final ValueChanged<Object?>? onFlowComplete;
  final VoidCallback? onRequestClose;

  /// True from the moment a wallet starts being signed in until that ends: the
  /// host must not be left meanwhile, or the session arrives with nothing to
  /// set it up.
  final ValueChanged<bool>? onSigningInChanged;

  /// Given by a host page: its Back then serves this step, which draws none
  /// of its own.
  final ConnectWalletBack? back;

  const ConnectWallet({
    super.key,
    this.back,
    this.initialStep = 0,
    this.telemetryAuthFlow,
    this.requiredWalletAddress,
    this.embedded = false,
    this.authInline = false,
    this.authenticatedAccountLinkingOnly = false,
    this.onFlowComplete,
    this.onRequestClose,
    this.onSigningInChanged,
  });

  @override
  State<ConnectWallet> createState() => _ConnectWalletState();
}

class _ConnectWalletState extends State<ConnectWallet>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  final TextEditingController _mnemonicController = TextEditingController();

  bool _isLoading = false;
  bool _creating = false;
  bool _signingIn = false;

  /// Which sign-in attempt is running; a called-off one must do nothing more.
  int _attempt = 0;
  AuthAttempt? _creationLogin;

  void _leaveCreation() {
    final login = _creationLogin;
    if (login == null) return;
    _creationLogin = null;
    login.cancel();
    _attempt++;
    _isLoading = false;
  }

  /// An outside wallet has been asked and has not answered yet.
  bool _connectPending = false;

  /// Leaving the step while it waits: the request is let go, so a late yes
  /// binds nothing and the next try asks the wallet afresh.
  void _dropPendingConnect() {
    if (!_connectPending) return;
    _connectPending = false;
    _attempt++;
    _isLoading = false;
    unawaited(ExternalWalletSignerService.instance.disconnect());
  }

  int _startAttempt() {
    context.read<WalletProvider?>()?.resetSignInSignature();
    if (_problem != null) setState(() => _problem = null);
    return ++_attempt;
  }

  /// Inside sign-in and registration a failure is said above the buttons of
  /// the step, until the next try.
  String? _problem;

  void _fail(ScaffoldMessengerState messenger, String message) {
    if (widget.authInline) {
      if (mounted) setState(() => _problem = message);
      return;
    }
    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<Widget> _problemLines() => [
        if (_problem != null) ...[
          KubusProblemLine(_problem!),
          const SizedBox(height: KubusSpace.s13),
        ],
      ];

  int? _stepAtTop;
  final ScrollController _inlineScroll = ScrollController();

  /// A step opens at its beginning: on a page scrolled down to the method just
  /// pressed, its title and the page's Back would stand out of sight.
  void _startStepAtTop() {
    if (_stepAtTop == _currentStep) return;
    _stepAtTop = _currentStep;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final page = Scrollable.maybeOf(context)?.position;
      if (page != null && page.pixels > page.minScrollExtent) {
        page.jumpTo(page.minScrollExtent);
      }
      // Where the host gives it a fixed height, the step scrolls by itself.
      if (_inlineScroll.hasClients) _inlineScroll.jumpTo(0);
    });
  }

  void _goToStep(int step) => setState(() {
        if ((step == 0 || step == _firstStep) && _currentStep != step) {
          _attempt++;
          _isLoading = false;
        }
        _dropPendingConnect();
        _currentStep = step;
        _problem = null;
      });

  bool _stale(int attempt) => !mounted || attempt != _attempt;

  bool _stepBack() {
    if (_creating) return true;
    _leaveCreation();
    final wallet = context.read<WalletProvider?>();
    if (_signingIn && (wallet?.awaitingSignInSignature ?? false)) {
      _cancelSignIn(wallet!);
      return true;
    }
    if (_signingIn) return true;
    if (_hasStepAbove && !(wallet?.canTransact ?? false)) {
      _backToFirstStep();
      return true;
    }
    return false;
  }

  void _cancelSignIn(WalletProvider wallet) {
    _attempt++;
    wallet.cancelSignInSignature();
    // A wallet on this device keeps its keys; an outside one is let go.
    if (!wallet.hasLocalSigner) {
      unawaited(wallet.clearExternalSigner());
      unawaited(ExternalWalletSignerService.instance.disconnect());
    }
    setState(() {
      _isLoading = false;
      _currentStep = 0;
      _problem = null;
    });
    _setSigningIn(false);
  }

  void _setSigningIn(bool value) {
    value = value && _isAuthEntryFlow;
    if (_signingIn == value) return;
    _signingIn = value;
    if (mounted) setState(() {});
    widget.onSigningInChanged?.call(value);
  }

  late int
      _currentStep; // 0: Choose option, 1: Connect existing, 2: Create new, 3: External wallet
  ExternalWalletConnectPlan? _externalWalletConnectPlan;
  bool _externalWalletPlanLoading = false;
  bool _didAutoStartBrowserWallet = false;

  @override
  void initState() {
    super.initState();
    widget.back?._step = _stepBack;
    _currentStep = _firstStep;
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutBack,
    ));
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));
    _animationController.forward();
    if (_currentStep == 3) {
      unawaited(_refreshExternalWalletPlan());
    }
  }

  VoidCallback? _releaseBack;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _releaseBack?.call();
    _releaseBack = null;
    if (widget.authInline) return;
    final presentation = DesktopPagePresentation.maybeOf(context);
    if (presentation != null) {
      _releaseBack = presentation.interceptBack(_handleShellBack);
      return;
    }
    final shell = DesktopShellScope.of(context);
    final identity = shell?.currentScreenIdentity;
    if (shell != null && identity != null) {
      shell.setBackHandlerFor(identity, _handleShellBack);
      _releaseBack = () => shell.setBackHandlerFor(identity, null);
    }
  }

  bool _handleShellBack() {
    if (_creating) return true;
    _leaveCreation();
    if (!_hasStepAbove ||
        (context.read<WalletProvider?>()?.canTransact ?? false)) {
      return false;
    }
    _backToFirstStep();
    return true;
  }

  @override
  void dispose() {
    _leaveCreation();
    if (widget.back?._step == _stepBack) widget.back?._step = null;
    _releaseBack?.call();
    _dropPendingConnect();
    _animationController.dispose();
    _mnemonicController.dispose();
    _inlineScroll.dispose();
    super.dispose();
  }

  void _closeFlow([Object? result]) {
    if (widget.onFlowComplete != null) {
      widget.onFlowComplete!(result);
      return;
    }
    // A page of the desktop app is taken off the shell's own stack: the
    // navigator would take the whole app away.
    final shell = DesktopShellScope.of(context);
    final page = shell?.currentScreenIdentity;
    if (page != null && shell?.removeScreen?.call(page) == true) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop(result);
    } else {
      unawaited(KubusPage.leave(navigator));
    }
  }

  Map<String, dynamic> _buildWalletAuthPayload(
    String walletAddress, {
    Map<String, dynamic>? user,
    Map<String, dynamic>? response,
  }) {
    final normalizedWallet = walletAddress.trim();
    final responseData = response?['data'] is Map
        ? Map<String, dynamic>.from(response!['data'] as Map)
        : const <String, dynamic>{};
    final responseUser = responseData['user'] is Map
        ? Map<String, dynamic>.from(responseData['user'] as Map)
        : const <String, dynamic>{};
    final mergedUser = <String, dynamic>{
      ...responseUser,
      if (user != null) ...user,
      if (normalizedWallet.isNotEmpty) 'walletAddress': normalizedWallet,
    };

    return <String, dynamic>{
      if (response != null) ...response,
      'data': <String, dynamic>{
        ...responseData,
        'user': mergedUser,
      },
    };
  }

  Object? _walletAuthCompletionPayload(
    String walletAddress, {
    Map<String, dynamic>? user,
    Map<String, dynamic>? response,
  }) {
    if (!_isAuthEntryFlow) return response;
    final normalizedWallet = walletAddress.trim();
    if (normalizedWallet.isEmpty) return response;
    return _buildWalletAuthPayload(
      normalizedWallet,
      user: user,
      response: response,
    );
  }

  void _closeSuccessfulAuthFlow({
    required String walletAddress,
    Map<String, dynamic>? response,
    Map<String, dynamic>? user,
  }) {
    _closeFlow(_walletAuthCompletionPayload(
      walletAddress,
      response: response,
      user: user,
    ));
  }

  Future<void> _completeAuthenticatedAccountWalletLink(
    String walletAddress,
  ) async {
    final normalizedWallet = walletAddress.trim();
    if (normalizedWallet.isEmpty) {
      throw StateError('Wallet address is required.');
    }

    final profileProvider =
        Provider.of<ProfileProvider?>(context, listen: false);
    final userId = profileProvider?.heldProfile?.accountId;
    final providers = _walletSessionProviders();
    final attempt = AuthAttempt();
    try {
      await runWithRecentSignIn(
        context,
        () => const WalletSessionSyncService().bindAuthenticatedWallet(
          isSessionCurrent: () => attempt.current,
          providers: providers,
          walletAddress: normalizedWallet,
          userId: userId,
          loadProfile: true,
          syncBackend: true,
          requireBackendSync: true,
        ),
        offerWallet: false,
        attempt: attempt,
      );
      if (!mounted || !attempt.current) return;
      try {
        await profileProvider?.loadAuthenticatedProfile();
      } catch (_) {
        // The wallet is linked already: a profile that could not be read
        // again does not undo it.
      }
      if (!mounted || !attempt.current) return;
      _closeFlow(<String, dynamic>{
        'walletAddress': normalizedWallet,
        if ((userId ?? '').toString().trim().isNotEmpty) 'userId': userId,
      });
    } catch (error) {
      if (!mounted || !attempt.current || isRecentSignInRequired(error)) return;
      _showWalletAuthNoSessionError();
    }
  }

  void _closeConnectedWalletFlow() {
    if (_creationLogin != null) return;
    final walletProvider = Provider.of<WalletProvider?>(context, listen: false);
    final walletAddress = walletProvider?.currentWalletAddress?.trim() ?? '';
    if (widget.authenticatedAccountLinkingOnly && walletAddress.isNotEmpty) {
      unawaited(_completeAuthenticatedAccountWalletLink(walletAddress));
      return;
    }
    if (_isAuthEntryFlow && walletAddress.isNotEmpty) {
      unawaited(() async {
        final attempt = _startAttempt();
        _setSigningIn(true);
        try {
          final signedIn = await _ensureBackendSessionForAuthEntry(
            address: walletAddress,
            walletProvider: walletProvider,
          );
          if (_stale(attempt)) return;
          if (signedIn == null) {
            _showWalletAuthNoSessionError();
            return;
          }
          _closeSuccessfulAuthFlow(
              walletAddress: walletAddress,
              response: signedIn.isEmpty ? null : signedIn);
        } finally {
          if (attempt == _attempt) _setSigningIn(false);
        }
      }());
      return;
    }
    _closeFlow();
  }

  WalletSessionSyncProvidersPayload _walletSessionProviders() {
    return WalletSessionSyncProvidersPayload(
      walletProvider: Provider.of<WalletProvider>(context, listen: false),
      profileProvider: Provider.of<ProfileProvider>(context, listen: false),
      chatProvider: Provider.of<ChatProvider>(context, listen: false),
    );
  }

  @visibleForTesting
  Map<String, dynamic> debugBuildWalletAuthPayload(
    String walletAddress, {
    Map<String, dynamic>? user,
    Map<String, dynamic>? response,
  }) {
    return _buildWalletAuthPayload(
      walletAddress,
      user: user,
      response: response,
    );
  }

  @visibleForTesting
  bool get debugIsAuthEntryFlow => _isAuthEntryFlow;

  @visibleForTesting
  void debugCloseSuccessfulAuthFlow({
    required String walletAddress,
    Map<String, dynamic>? response,
    Map<String, dynamic>? user,
  }) {
    _closeSuccessfulAuthFlow(
      walletAddress: walletAddress,
      response: response,
      user: user,
    );
  }

  @visibleForTesting
  void debugCloseConnectedWalletFlow() {
    _closeConnectedWalletFlow();
  }

  @visibleForTesting
  Future<void> debugConnectExternalWallet() => _connectExternalWallet();

  /// The step the flow was opened at: the options, or import or an external
  /// wallet where the link named one.
  int get _firstStep => widget.initialStep.clamp(0, 3);

  bool get _hasStepAbove => _currentStep != 0 && _currentStep != _firstStep;

  /// Every sub-step (import, create, external wallet) hangs directly off the
  /// first one, so Back goes UP to it and never sideways to a sibling step.
  /// `_currentStep--` used to land on the neighbouring index (create ->
  /// import), which looked like the screens cycling. From the first step Back
  /// leaves: the options are not shown to somebody who never saw them.
  void _backToFirstStep() => _goToStep(_firstStep);

  void _handlePrimaryBackOrClose() {
    if (_creating) return;
    _leaveCreation();
    if (_hasStepAbove &&
        !(context.read<WalletProvider?>()?.canTransact ?? false)) {
      _backToFirstStep();
      return;
    }
    if (widget.onRequestClose != null) {
      widget.onRequestClose!();
      return;
    }
    _closeFlow();
  }

  void _openExternalWalletStep() {
    setState(() {
      _currentStep = 3;
      _problem = null;
      _didAutoStartBrowserWallet = false;
    });
    unawaited(_refreshExternalWalletPlan(force: true));
  }

  Future<void> _refreshExternalWalletPlan({bool force = false}) async {
    if (!kIsWeb) return;
    if (_externalWalletPlanLoading) return;
    if (!force && _externalWalletConnectPlan != null) {
      _maybeAutoStartBrowserWallet();
      return;
    }

    final walletProvider = Provider.of<WalletProvider?>(context, listen: false);
    if (walletProvider == null) return;

    setState(() {
      _externalWalletPlanLoading = true;
    });

    try {
      final plan =
          await walletProvider.prepareExternalWalletConnectionPlan(context);
      if (!mounted) return;
      setState(() {
        _externalWalletConnectPlan = plan;
      });
      _maybeAutoStartBrowserWallet();
    } catch (error) {
      debugPrint(
          'connectwallet: external wallet plan failed (${error.runtimeType})');
    } finally {
      if (mounted) {
        setState(() {
          _externalWalletPlanLoading = false;
        });
      }
    }
  }

  void _maybeAutoStartBrowserWallet() {
    if (!kIsWeb || _didAutoStartBrowserWallet || _isLoading) return;
    final preferredWallet = _externalWalletConnectPlan?.preferredBrowserWallet;
    if (preferredWallet == null) return;
    _didAutoStartBrowserWallet = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _currentStep != 3 || _isLoading) return;
      unawaited(_connectExternalWallet(browserWalletId: preferredWallet.id));
    });
  }

  String? _normalizedAuthFlow() {
    final raw = (widget.telemetryAuthFlow ?? '').trim().toLowerCase();
    if (raw == 'signin' || raw == 'sign_in' || raw == 'login') {
      return 'signin';
    }
    if (raw == 'signup' ||
        raw == 'sign_up' ||
        raw == 'register' ||
        raw == 'registration') {
      return 'signup';
    }
    return null;
  }

  void _trackWalletAuthSuccess() {
    final flow = _normalizedAuthFlow();
    if (flow == null) return;
    if (flow == 'signin') {
      unawaited(TelemetryService().trackSignInSuccess(method: 'wallet'));
      return;
    }
    // The signup branch is intentionally silent here: signup_success and
    // account_session_created are emitted once from PostAuthCoordinator, after
    // an authenticated session exists.
  }

  void _trackWalletAuthFailure(String errorClass) {
    final flow = _normalizedAuthFlow();
    if (flow == null) return;
    final normalized =
        (errorClass).trim().isEmpty ? 'unknown' : errorClass.trim();
    if (flow == 'signin') {
      unawaited(TelemetryService()
          .trackSignInFailure(method: 'wallet', errorClass: normalized));
      return;
    }
    unawaited(TelemetryService()
        .trackSignUpFailure(method: 'wallet', errorClass: normalized));
  }

  bool get _isAuthEntryFlow =>
      widget.authInline || _normalizedAuthFlow() != null;

  void _emitProfileUpdate(ProfileProvider profileProvider) {
    final currentUser = profileProvider.heldProfile;
    if (currentUser == null) return;

    final user = User(
      id: currentUser.walletAddress,
      name: currentUser.displayName,
      username: currentUser.username,
      bio: currentUser.bio,
      profileImageUrl: currentUser.avatar,
      followersCount: currentUser.stats?.followersCount ?? 0,
      followingCount: currentUser.stats?.followingCount ?? 0,
      postsCount: currentUser.stats?.artworksCreated ?? 0,
      isFollowing: false,
      isVerified: false,
      joinedDate: currentUser.createdAt.toIso8601String(),
      achievementProgress: const [],
    );

    try {
      EventBus().emitProfileUpdated(user);
    } catch (_) {}
  }

  Future<void> _ensureWalletAccountAndProfile({
    required String address,
    required ProfileProvider profileProvider,
    WalletProvider? walletProvider,
  }) async {
    final backendApiService = BackendApiService();

    try {
      await UserService.initialize();
    } catch (_) {}

    bool profileExistsOnBackend = false;
    try {
      final freshUser =
          await UserService.getUserById(address, forceRefresh: true);
      if (freshUser != null) {
        profileExistsOnBackend = true;
      } else {
        try {
          await backendApiService.getProfileByWallet(address);
          profileExistsOnBackend = true;
        } catch (_) {}
      }
    } catch (_) {}

    AuthAttempt.active?.check();
    try {
      await profileProvider.loadProfile(address);
    } catch (e) {
      debugPrint('connectwallet: profile load failed (${e.runtimeType})');
    }

    AuthAttempt.active?.check();
    if (!profileExistsOnBackend && profileProvider.heldProfile == null) {
      try {
        final created = await profileProvider.createProfileFromWallet(
            walletAddress: address);
        if (created) {
          await profileProvider.loadProfile(address);
        }
      } catch (e) {
        debugPrint(
            'connectwallet: createProfileFromWallet failed (${e.runtimeType})');
      }
    }

    AuthAttempt.active?.check();
    final needsWalletAuth =
        !backendApiService.signedActions.hasWalletSignedSessionFor(address);

    if (needsWalletAuth) {
      final signerReady = walletProvider != null &&
          walletProvider.canTransact &&
          WalletUtils.equals(walletProvider.currentWalletAddress, address);
      if (signerReady) {
        // The person is at this screen: the auth-entry step after this one
        // asks for the code.
        await backendApiService.askingSecondStep(
          () => walletProvider.ensureBackendSessionForActiveSigner(
            walletAddress: address,
            allowUnauthenticatedSignIn: true,
          ),
        );
      } else {
        debugPrint(
            'connectwallet: signer unavailable; leaving backend auth unchanged');
      }
    }

    AuthAttempt.active?.check();
    try {
      await profileProvider.loadProfile(address);
    } catch (_) {}
    AuthAttempt.active?.check();
    _emitProfileUpdate(profileProvider);
  }

  /// Hard gate for auth-entry flows: wallet sign-in/registration succeeds only
  /// when the backend issued a JWT for [address]. A connected signer or local
  /// wallet alone never counts as authentication.
  ///
  /// Returns the backend answer on success. When it returns null
  /// the caller must keep the user in the wallet flow with a retry state and
  /// must NOT close the flow as an auth success.
  Future<Map<String, dynamic>?> _ensureBackendSessionForAuthEntry({
    required String address,
    required WalletProvider? walletProvider,
  }) async {
    if (!_isAuthEntryFlow) return const {};
    final api = BackendApiService();

    bool hasSessionForWallet() {
      final token = (api.getAuthToken() ?? '').trim();
      if (token.isEmpty) return false;
      final authWallet = (api.getCurrentAuthWalletAddress() ?? '').trim();
      final level = api.getCurrentAuthLevel();
      return !api.hasPendingAccountSwitch &&
          authWallet.isNotEmpty &&
          WalletUtils.equals(authWallet, address) &&
          (level == BackendAuthLevel.walletSigned ||
              level == BackendAuthLevel.unknown);
    }

    // The page that opened the flow knows its session moved on by this
    // credential only.
    Map<String, dynamic> signedIn() => <String, dynamic>{
          'data': <String, dynamic>{'token': api.getAuthToken()},
        };

    var secondStep = walletProvider?.takeSecondStepChallenge(address);
    if (secondStep == null && hasSessionForWallet()) return signedIn();
    // A signature just called off or timed out is not asked for again.
    if (walletProvider != null && !walletProvider.signInSignatureAbandoned) {
      // An earlier attempt in this flow may already hold the question; asking
      // again would ask the signer twice.
      if (secondStep == null) {
        try {
          await api.askingSecondStep(
            () => walletProvider.ensureBackendSessionForActiveSigner(
              walletAddress: address,
              allowUnauthenticatedSignIn: true,
            ),
          );
        } catch (e) {
          debugPrint(
              'connectwallet: auth-entry session ensure failed (${e.runtimeType})');
        }
        secondStep = walletProvider.takeSecondStepChallenge(address);
      }
      if (secondStep != null && mounted) {
        secondStep.attempt?.requireWallet(address);
        final response = await showTwoFactorChallenge(context, secondStep);
        if (response == null ||
            !hasSessionForWallet() ||
            AuthSessionPayload.fromResponse(response).token !=
                api.getAuthToken()) {
          return null;
        }
        return response;
      }
    }
    return hasSessionForWallet() ? signedIn() : null;
  }

  void _showWalletAuthNoSessionError() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _isLoading = false;
    });
    // Refused in the wallet itself: that was the person's answer.
    if (context.read<WalletProvider?>()?.signInSignatureRefused ?? false) {
      _trackWalletAuthFailure('wallet_cancelled');
      return;
    }
    _fail(ScaffoldMessenger.of(context), l10n.authWalletSignInFailed);
    _trackWalletAuthFailure('wallet_backend_session_missing');
  }

  Future<void> _runPostWalletConnectRefresh(String walletAddress) async {
    if (!mounted) return;
    try {
      // These were originally imported to ensure app-wide refresh after wallet
      // connect/import/create. Keep this logic centralized so all flows benefit.
      AppRefreshProvider? refreshProvider;
      NotificationProvider? notificationProvider;
      RecentActivityProvider? recentActivityProvider;
      try {
        refreshProvider =
            Provider.of<AppRefreshProvider>(context, listen: false);
      } catch (_) {}
      try {
        notificationProvider =
            Provider.of<NotificationProvider>(context, listen: false);
      } catch (_) {}
      try {
        recentActivityProvider =
            Provider.of<RecentActivityProvider>(context, listen: false);
      } catch (_) {}

      // Immediately bump versions so listening widgets can re-render quickly.
      try {
        refreshProvider?.triggerAll();
        refreshProvider?.triggerProfile();
        refreshProvider?.triggerChat();
        refreshProvider?.triggerCommunity();
        refreshProvider?.triggerNotifications();
      } catch (_) {}

      // Ensure notification-driven activity feed stays in sync.
      try {
        recentActivityProvider?.bindNotificationProvider(notificationProvider);
      } catch (_) {}

      await const AppBootstrapService().warmUp(
        context: context,
        walletAddress: walletAddress,
      );

      // Kick off refreshes (idempotent). We do this after warm-up so we don't
      // hold a BuildContext across async gaps.
      await Future.wait([
        if (notificationProvider != null)
          notificationProvider.initialize(
              walletOverride: walletAddress, force: true),
        if (recentActivityProvider != null)
          recentActivityProvider.initialize(force: true),
      ]);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_creating,
        onPopInvokedWithResult: (popped, _) {
          if (popped) _leaveCreation();
        },
        child: _buildFlow(context),
      );

  Widget _buildFlow(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (widget.authInline) {
      return _buildAuthInlineContainer();
    }

    final connected = context.watch<WalletProvider?>()?.canTransact ?? false;
    final flow =
        connected && !_creating ? _buildConnectedView() : _buildStepContent();
    _startStepAtTop();
    // Inside the desktop shell the shell draws Back, elsewhere the host page.
    final hosted = widget.back != null ||
        DesktopPagePresentation.maybeOf(context) != null ||
        DesktopShellScope.of(context) != null;
    if (widget.embedded) {
      return Material(
        color: KubusFamilyColors.of(context).ground,
        child: Column(
          children: [
            if (!hosted)
              Padding(
                // The mark stands on the flow's own edge, not its target.
                padding: EdgeInsetsDirectional.only(
                  start: _sideInset - 12,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    tooltip: _hasStepAbove ? l10n.commonBack : l10n.commonClose,
                    icon: KubusIcon(
                      _hasStepAbove ? KubusGlyph.back : KubusGlyph.close,
                    ),
                    onPressed: _handlePrimaryBackOrClose,
                  ),
                ),
              ),
            Expanded(child: SizedBox.expand(child: flow)),
          ],
        ),
      );
    }

    return KubusPage(
      title: l10n.connectWalletChooseTitle,
      place: KubusPlace.wallet,
      island: true,
      showBack: !hosted,
      onBack: _handlePrimaryBackOrClose,
      controller: _inlineScroll,
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: flow,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuthInlineContainer() {
    _startStepAtTop();
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final walletProvider = Provider.of<WalletProvider?>(context);
    final canTransact = !_creating && (walletProvider?.canTransact ?? false);
    final awaitingSignature =
        _signingIn && (walletProvider?.awaitingSignInSignature ?? false);

    return SingleChildScrollView(
      controller: _inlineScroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A host page serves this step with its own Back. Without one, the
          // first step leads to the other ways to sign in and a later one back
          // to the choices; during a signature this calls the request off.
          if (widget.back == null && (_hasStepAbove || awaitingSignature))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: awaitingSignature
                    ? () => _cancelSignIn(walletProvider!)
                    : (_signingIn ? null : _handlePrimaryBackOrClose),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurface.withValues(alpha: 0.82),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  alignment: AlignmentDirectional.centerStart,
                ),
                child: Text(
                  awaitingSignature ? l10n.commonCancel : l10n.commonBack,
                ),
              ),
            ),
          Text(
            _getStepTitle(l10n),
            style: KubusFamilyType.of(context).rowTitle,
          ),
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(
            _getStepSubtitle(l10n),
            style: KubusFamilyType.of(context).small,
          ),
          const SizedBox(height: KubusSpace.s21),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: KeyedSubtree(
              key: ValueKey<String>(
                canTransact
                    ? 'auth-inline-connected'
                    : 'auth-inline-step-$_currentStep',
              ),
              child: canTransact
                  ? _buildAuthInlineConnectedView()
                  : _buildAuthInlineStepContent(),
            ),
          ),
          if (widget.back == null &&
              !_hasStepAbove &&
              !awaitingSignature &&
              !canTransact)
            AuthOtherWays(
              onPressed: _signingIn ? null : _handlePrimaryBackOrClose,
            ),
        ],
      ),
    );
  }

  String _getStepSubtitle(AppLocalizations l10n) {
    switch (_currentStep) {
      case 1:
        return l10n.connectWalletImportDescription;
      case 2:
        return l10n.connectWalletCreateDescription;
      case 3:
        return l10n.connectWalletWalletConnectDescription;
      case 0:
      default:
        return l10n.connectWalletChooseDescription;
    }
  }

  Widget _buildAuthInlineStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildAuthInlineChooseOptionView();
      case 1:
        return SecureScreen(
          active: true,
          child: _buildAuthInlineConnectWithMnemonicView(),
        );
      case 2:
        return _buildAuthInlineCreateNewWalletView();
      case 3:
        return _buildAuthInlineWalletConnectView();
      default:
        return _buildAuthInlineChooseOptionView();
    }
  }

  Widget _buildAuthInlineChooseOptionView() {
    final l10n = AppLocalizations.of(context)!;

    Widget option(
      AuthWalletEntryOption option,
      KubusGlyph glyph,
      VoidCallback onPressed,
    ) =>
        KubusAuthMethodButton(
          onPressed: onPressed,
          leading: KubusIcon(glyph, size: 24),
          label: option.label(l10n),
          height: 48,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._problemLines(),
        option(AuthWalletEntryOption.walletConnect, KubusGlyph.wallet,
            _openExternalWalletStep),
        const SizedBox(height: KubusSpace.s13),
        option(AuthWalletEntryOption.createNewWallet, KubusGlyph.add,
            () => _goToStep(2)),
        const SizedBox(height: KubusSpace.s13),
        option(AuthWalletEntryOption.linkExistingWallet, KubusGlyph.link,
            () => _goToStep(1)),
      ],
    );
  }

  Widget _buildWalletChoiceRow({
    required String label,
    required String description,
    required VoidCallback onTap,
  }) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KubusOptionRow(
            label: label,
            onTap: onTap,
            trailing: KubusIcon(
              KubusGlyph.chevron,
              size: 16,
              color: KubusFamilyColors.of(context).ink,
              quarterTurns: 3,
            ),
          ),
          KubusFamilyBrandText(_firstSentence(description), style: type.body),
        ],
      ),
    );
  }

  String _firstSentence(String copy) {
    final boundary = copy.indexOf('. ');
    return boundary < 0 ? copy : copy.substring(0, boundary + 1);
  }

  Widget _buildAuthInlineConnectWithMnemonicView() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _mnemonicController,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          maxLines: 3,
          style: kubusFlatFieldTextStyle(context),
          decoration: kubusFlatFieldDecoration(
            context,
            hintText: l10n.connectWalletImportHint,
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(
          l10n.connectWalletImportWarning,
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s21),
        ..._problemLines(),
        KubusButton(
          onPressed: _isLoading ? null : _importWalletFromMnemonic,
          isLoading: _isLoading,
          label: l10n.connectWalletImportButton,
          isFullWidth: true,
          form: true,
        ),
      ],
    );
  }

  Widget _buildAuthInlineCreateNewWalletView() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.connectWalletCreateInfoBody,
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s21),
        Text(
          l10n.connectWalletCreateWarning,
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s21),
        ..._problemLines(),
        KubusButton(
          onPressed: _isLoading ? null : _generateNewWallet,
          isLoading: _isLoading,
          label: l10n.connectWalletCreateGenerateButton,
          isFullWidth: true,
          form: true,
        ),
        const SizedBox(height: KubusSpace.s8),
        KubusFlatLink(
          onPressed: _creating ? null : () => _goToStep(1),
          label: l10n.connectWalletCreateAlreadyHaveWalletLink,
        ),
      ],
    );
  }

  Widget _buildAuthInlineWalletConnectView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._problemLines(),
        if (kIsWeb)
          _buildWebExternalWalletBody()
        else
          _buildNativeExternalWalletBody(),
      ],
    );
  }

  Widget _buildWebExternalWalletBody() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final plan = _externalWalletConnectPlan;
    final browserWallets =
        plan?.browserWallets ?? const <BrowserSolanaWalletDefinition>[];
    final preferredWallet = plan?.preferredBrowserWallet;
    final reownAvailable =
        plan?.reownAvailable ?? ApiKeys.hasWalletConnectProjectId;

    if (_externalWalletPlanLoading && plan == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.connectWalletBrowserWalletChooserDescription,
              style: type.body),
          const SizedBox(height: KubusSpace.s13),
          const InlineLoading(tileSize: 4),
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            label: l10n.connectWalletWalletConnectConnectButton,
            onPressed: null,
            form: true,
            isFullWidth: true,
          ),
        ],
      );
    }

    if (plan?.route == ExternalWalletConnectRoute.directBrowserWallet &&
        preferredWallet != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            reownAvailable
                ? l10n.connectWalletBrowserWalletAutoPrompt(
                    preferredWallet.name,
                  )
                : l10n.connectWalletBrowserWalletAutoPromptLocal(
                    preferredWallet.name,
                  ),
            style: type.body,
          ),
          const SizedBox(height: KubusSpace.s21),
          _buildExternalWalletInstructionList(),
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            label: preferredWallet.name,
            onPressed: _isLoading
                ? null
                : () => _connectExternalWallet(
                      browserWalletId: preferredWallet.id,
                    ),
            isLoading: _isLoading,
            isFullWidth: true,
            form: true,
          ),
          if (reownAvailable) ...[
            const SizedBox(height: KubusSpace.s8),
            KubusOptionRow(
              label: l10n.connectWalletBrowserWalletFallbackButton,
              onTap: _isLoading
                  ? null
                  : () => _connectExternalWallet(preferBrowserWallet: false),
              trailing: KubusIcon(
                KubusGlyph.chevron,
                size: 16,
                color: _isLoading
                    ? KubusFamilyColors.of(context).secondary
                    : KubusFamilyColors.of(context).ink,
                quarterTurns: 3,
              ),
            ),
          ],
        ],
      );
    }

    if (plan?.route == ExternalWalletConnectRoute.browserWalletChooser) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.connectWalletBrowserWalletChooserTitle,
              style: type.subheading),
          const SizedBox(height: KubusSpace.s8),
          Text(
            reownAvailable
                ? l10n.connectWalletBrowserWalletChooserDescription
                : l10n.connectWalletBrowserWalletChooserLocalDescription,
            style: type.body,
          ),
          const SizedBox(height: KubusSpace.s13),
          for (final wallet in browserWallets) ...[
            KubusOptionRow(
              label: wallet.name,
              onTap: _isLoading
                  ? null
                  : () => _connectExternalWallet(browserWalletId: wallet.id),
              trailing: KubusIcon(
                KubusGlyph.chevron,
                size: 16,
                color: _isLoading
                    ? KubusFamilyColors.of(context).secondary
                    : KubusFamilyColors.of(context).ink,
                quarterTurns: 3,
              ),
            ),
            const SizedBox(height: KubusSpace.s8),
          ],
          if (reownAvailable)
            KubusButton(
              label: l10n.connectWalletBrowserWalletFallbackButton,
              onPressed: _isLoading
                  ? null
                  : () => _connectExternalWallet(preferBrowserWallet: false),
              isLoading: _isLoading,
              isFullWidth: true,
              form: true,
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.connectWalletBrowserWalletNoWalletTitle,
            style: type.subheading),
        const SizedBox(height: KubusSpace.s8),
        Text(
          reownAvailable
              ? l10n.connectWalletBrowserWalletNoWalletDescription
              : l10n.connectWalletBrowserWalletNoWalletLocalDescription,
          style: type.body,
        ),
        if (reownAvailable) ...[
          const SizedBox(height: KubusSpace.s21),
          _buildExternalWalletInstructionList(),
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            label: l10n.connectWalletBrowserWalletFallbackButton,
            onPressed: _isLoading
                ? null
                : () => _connectExternalWallet(preferBrowserWallet: false),
            isLoading: _isLoading,
            isFullWidth: true,
            form: true,
          ),
        ],
        const SizedBox(height: KubusSpace.s8),
        KubusOptionRow(
          label: l10n.connectWalletBrowserWalletRescanButton,
          onTap:
              _isLoading ? null : () => _refreshExternalWalletPlan(force: true),
          trailing: KubusIcon(
            KubusGlyph.chevron,
            size: 16,
            color: _isLoading
                ? KubusFamilyColors.of(context).secondary
                : KubusFamilyColors.of(context).ink,
            quarterTurns: 3,
          ),
        ),
      ],
    );
  }

  Widget _buildNativeExternalWalletBody() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    if (!ApiKeys.hasWalletConnectProjectId) {
      return Text(l10n.connectWalletReownUnavailableDescription,
          style: type.body);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildExternalWalletInstructionList(),
        const SizedBox(height: KubusSpace.s21),
        Text(l10n.connectWalletWalletConnectSecurityNote, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          label: l10n.connectWalletWalletConnectConnectButton,
          onPressed: _isLoading ? null : _connectExternalWallet,
          isLoading: _isLoading,
          isFullWidth: true,
          form: true,
        ),
      ],
    );
  }

  Widget _buildExternalWalletInstructionList() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.connectWalletWalletConnectHowToTitle, style: type.subheading),
        const SizedBox(height: KubusSpace.s13),
        _buildInstructionStep('1', l10n.connectWalletWalletConnectStep1),
        _buildInstructionStep('2', l10n.connectWalletWalletConnectStep2),
        _buildInstructionStep('3', l10n.connectWalletWalletConnectStep3),
      ],
    );
  }

  Widget _buildAuthInlineConnectedView() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KubusFamilyBrandText(l10n.connectWalletConnectedDescription,
            style: type.body),
        const SizedBox(height: KubusSpace.s21),
        ..._problemLines(),
        KubusButton(
          onPressed: _signingIn || _creationLogin != null
              ? null
              : _closeConnectedWalletFlow,
          label: l10n.connectWalletConnectedStartExploringButton,
          isFullWidth: true,
          form: true,
        ),
        const SizedBox(height: KubusSpace.s8),
        KubusFlatLink(
          onPressed: _signingIn
              ? null
              : () {
                  final walletProvider =
                      Provider.of<WalletProvider?>(context, listen: false);
                  if (walletProvider == null) return;
                  unawaited(_disconnectWalletAfterPhraseCheck(walletProvider));
                },
          label: l10n.connectWalletConnectedDisconnectButton,
        ),
      ],
    );
  }

  String _getStepTitle(AppLocalizations l10n) {
    switch (_currentStep) {
      case 0:
        return l10n.connectWalletChooseTitle;
      case 1:
        return l10n.connectWalletSecureAccessTitle;
      case 2:
        return l10n.connectWalletSecureAccessTitle;
      case 3:
        return l10n.connectWalletSecureAccessTitle;
      default:
        return l10n.connectWalletChooseTitle;
    }
  }

  /// A host without a page gutter needs its own side inset; the family page
  /// already has one, so the text stays at the column edge there.
  double get _sideInset => widget.embedded ? KubusSpace.s21 : 0;

  /// Inside a host of fixed height a step scrolls by itself; on its own page
  /// it scrolls with the title, so that no line is cut under it.
  Widget _stepScroll({required Widget child}) {
    final padding = EdgeInsets.symmetric(
      horizontal: _sideInset,
      vertical: KubusSpace.s21,
    );
    return widget.embedded
        ? SingleChildScrollView(padding: padding, child: child)
        : Padding(padding: padding, child: child);
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildChooseOptionView();
      case 1:
        return _buildConnectWithMnemonicView();
      case 2:
        return _buildCreateNewWalletView();
      case 3:
        return _buildWalletConnectView();
      default:
        return _buildChooseOptionView();
    }
  }

  Widget _buildChooseOptionView() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenHeight < 700 || screenWidth < 360;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: SafeArea(
          top: false,
          child: _stepScroll(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: isSmallScreen ? KubusSpace.s8 : KubusSpace.s21,
                ),
                // Beside the flow on a desktop the page says it in full.
                if (!widget.embedded) ...[
                  Text(
                    _firstSentence(l10n.connectWalletChooseDescription),
                    style: type.lede,
                  ),
                  const SizedBox(height: KubusSpace.s21),
                ],
                _buildActionButton(
                  label: AuthWalletEntryOption.createNewWallet.label(l10n),
                  description:
                      AuthWalletEntryOption.createNewWallet.description(l10n),
                  onTap: () => setState(() => _currentStep = 2),
                ),
                _buildActionButton(
                  label: AuthWalletEntryOption.linkExistingWallet.label(l10n),
                  description: AuthWalletEntryOption.linkExistingWallet
                      .description(l10n),
                  onTap: () => setState(() => _currentStep = 1),
                ),
                _buildActionButton(
                  label: AuthWalletEntryOption.walletConnect.label(l10n),
                  description:
                      AuthWalletEntryOption.walletConnect.description(l10n),
                  onTap: _openExternalWalletStep,
                ),
                if (!widget.embedded)
                  Padding(
                    padding: const EdgeInsets.only(top: KubusSpace.s8),
                    child: Text(
                      l10n.walletSecurityBackendBackupClarifier,
                      style: type.small,
                    ),
                  ),
                KubusFlatLink(
                  onPressed: _showWeb3Guide,
                  label: l10n.connectWalletHybridHelpLink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required String description,
    required VoidCallback onTap,
  }) {
    return _buildWalletChoiceRow(
      label: label,
      description: description,
      onTap: onTap,
    );
  }

  // Connect wallet with mnemonic phrase view
  Widget _buildConnectWithMnemonicView() {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 360;
    final type = KubusFamilyType.of(context);

    // Recovery phrase fields stay protected while the import step is open.
    return SecureScreen(
      active: true,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SafeArea(
          child: _stepScroll(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.connectWalletImportTitle, style: type.heading),
                const SizedBox(height: KubusSpace.s13),
                KubusFamilyBrandText(
                  l10n.connectWalletImportDescription,
                  style: type.body,
                ),
                const SizedBox(height: KubusSpace.s21),
                TextField(
                  controller: _mnemonicController,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  maxLines: isSmallScreen ? 3 : 4,
                  style: kubusFlatFieldTextStyle(context),
                  decoration: kubusFlatFieldDecoration(
                    context,
                    hintText: l10n.connectWalletImportHint,
                  ),
                ),
                const SizedBox(height: KubusSpace.s13),
                Text(l10n.connectWalletImportWarning, style: type.body),
                const SizedBox(height: KubusSpace.s21),
                ..._problemLines(),
                KubusButton(
                  onPressed: _isLoading ? null : _importWalletFromMnemonic,
                  isLoading: _isLoading,
                  label: l10n.connectWalletImportButton,
                  isFullWidth: true,
                  form: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _disconnectWalletAfterPhraseCheck(
    WalletProvider walletProvider,
  ) async {
    if (!await showRecoveryPhraseDeletionConfirmation(
      context,
      walletProvider,
    )) {
      return;
    }
    if (!mounted) return;
    _leaveCreation();
    await walletProvider.disconnectWallet();
  }

  /// With somebody signed in, this page only brings back that account's own
  /// wallet: any other would have to sign in as somebody else. An account
  /// without a wallet gets one in the link step.
  Future<bool> _mayUseWallet(
    WalletProvider walletProvider,
    int attempt,
    bool Function(String own) isOwn,
  ) async {
    if (widget.authenticatedAccountLinkingOnly) {
      return mounted;
    }
    final hasLiveSession = await BackendApiService().hasLiveSession();
    if (_stale(attempt)) return false;
    if (!hasLiveSession) return mounted;
    final own = await walletProvider.readAccountWallet();
    if (!mounted || _stale(attempt)) return false;
    if ((own ?? '').isNotEmpty && isOwn(own!)) return true;
    final l10n = AppLocalizations.of(context)!;
    if (own == '' && !_isAuthEntryFlow) {
      unawaited(const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.commonContinue,
        returnRoute: '/wallet',
        requirements: ProtectedActionRequirements.wallet,
      ));
      return false;
    }
    _fail(
      ScaffoldMessenger.of(context),
      own == null ? l10n.commonDidNotLoad : l10n.connectWalletSignOutFirst,
    );
    return false;
  }

  Future<void> _importWalletFromMnemonic() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final mnemonic =
        WalletUtils.normalizeRecoveryPhrase(_mnemonicController.text);

    if (mnemonic.isEmpty) {
      _fail(messenger, l10n.connectWalletImportEmptyMnemonicError);
      return;
    }

    final wordCount = WalletUtils.recoveryPhraseWordCount(mnemonic);
    if (!WalletUtils.recoveryPhraseWordCounts.contains(wordCount)) {
      _fail(messenger,
          l10n.connectWalletImportInvalidMnemonicWordCountError(wordCount));
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final attempt = _startAttempt();
    try {
      final walletProvider =
          Provider.of<WalletProvider?>(context, listen: false);
      final gate = Provider.of<SecurityGateProvider?>(context, listen: false);
      final navigator = Navigator.of(context);
      final profileProvider =
          Provider.of<ProfileProvider?>(context, listen: false);

      if (walletProvider == null || gate == null || profileProvider == null) {
        setState(() {
          _isLoading = false;
        });
        _fail(messenger, l10n.connectWalletImportFailedToast);
        return;
      }

      final requiredWalletAddress = (widget.requiredWalletAddress ?? '').trim();
      final derivedAddress =
          await walletProvider.deriveWalletAddressFromMnemonic(mnemonic);
      if (requiredWalletAddress.isNotEmpty) {
        if (!WalletUtils.equals(derivedAddress, requiredWalletAddress)) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
          });
          _fail(messenger, l10n.connectWalletImportFailedToast);
          return;
        }
      }
      if (_stale(attempt)) return;
      final mayUseWallet = await _mayUseWallet(
        walletProvider,
        attempt,
        (own) => WalletUtils.equals(own, derivedAddress),
      );
      if (_stale(attempt)) return;
      if (!mayUseWallet ||
          !mounted ||
          !await showRecoveryPhraseDeletionConfirmation(context, walletProvider,
              replacedBy: derivedAddress)) {
        if (!_stale(attempt)) setState(() => _isLoading = false);
        return;
      }
      if (_stale(attempt)) return;
      _setSigningIn(true);
      final address = await walletProvider.importWalletFromMnemonic(mnemonic);

      if (mounted) {
        if (widget.authenticatedAccountLinkingOnly) {
          await _completeAuthenticatedAccountWalletLink(address);
          return;
        }

        await _ensureWalletAccountAndProfile(
          address: address,
          profileProvider: profileProvider,
          walletProvider: walletProvider,
        );
        if (_stale(attempt)) return;

        if (!mounted) return;
        await const WalletSessionSyncService().bindAuthenticatedWallet(
          providers: _walletSessionProviders(),
          walletAddress: address,
          loadProfile: false,
        );
        try {
          await _runPostWalletConnectRefresh(address);
        } catch (_) {}
      }

      if (mounted) {
        final hasAuth =
            (BackendApiService().getAuthToken() ?? '').trim().isNotEmpty;
        if (hasAuth) {
          final ok = await const PostAuthSecuritySetupService()
              .ensurePostAuthSecuritySetup(
            navigator: navigator,
            walletProvider: walletProvider,
            securityGateProvider: gate,
          );
          if (!mounted) return;
          if (!ok) return;
        }
        messenger.clearSnackBars();
        if (!_isAuthEntryFlow || walletProvider.recoveryPhraseStorageFailed) {
          messenger.showKubusSnackBar(
            SnackBar(
              content: Text(walletProvider.recoveryPhraseStorageFailed
                  ? l10n.walletImportRecoveryPhraseStorageFailed
                  : l10n.connectWalletImportSuccessToast(
                      address.substring(0, 8),
                    )),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        final signedIn = await _ensureBackendSessionForAuthEntry(
          address: address,
          walletProvider: walletProvider,
        );
        if (_stale(attempt)) return;
        if (signedIn == null) {
          _showWalletAuthNoSessionError();
          return;
        }
        _trackWalletAuthSuccess();
        _closeSuccessfulAuthFlow(
            walletAddress: address,
            response: signedIn.isEmpty ? null : signedIn);
      }
    } catch (e) {
      if (attempt != _attempt) return;
      debugPrint('connectwallet: import wallet failed (${e.runtimeType})');
      _trackWalletAuthFailure('wallet_import_failed');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        if (!isCalledOffByPerson(e)) {
          _fail(
            messenger,
            e is LocalSecurityCleanupPendingException
                ? l10n.settingsPinRecoveryPhraseRetainedToast
                : l10n.connectWalletImportFailedToast,
          );
        }
      }
    } finally {
      if (attempt == _attempt) _setSigningIn(false);
    }
  }

  // Create new wallet view - generates mnemonic
  Widget _buildCreateNewWalletView() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SafeArea(
        child: _stepScroll(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.connectWalletCreateTitle, style: type.heading),
              const SizedBox(height: KubusSpace.s13),
              KubusFamilyBrandText(
                l10n.connectWalletCreateDescription,
                style: type.body,
              ),
              const SizedBox(height: KubusSpace.s21),
              Text(l10n.connectWalletCreateInfoTitle, style: type.section),
              const SizedBox(height: KubusSpace.s8),
              Text(l10n.connectWalletCreateInfoBody, style: type.body),
              const SizedBox(height: KubusSpace.s21),
              Text(l10n.connectWalletCreateWarning, style: type.body),
              const SizedBox(height: KubusSpace.s34),
              ..._problemLines(),
              KubusButton(
                onPressed: _isLoading ? null : _generateNewWallet,
                isLoading: _isLoading,
                label: l10n.connectWalletCreateGenerateButton,
                isFullWidth: true,
                form: true,
              ),
              const SizedBox(height: KubusSpace.s13),
              KubusFlatLink(
                onPressed: _creating ? null : () => _goToStep(1),
                label: '${l10n.connectWalletCreateAlreadyHaveWalletPrefix} '
                    '${l10n.connectWalletCreateAlreadyHaveWalletLink}',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWalletConnectView() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SafeArea(
        child: _stepScroll(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.connectWalletWalletConnectTitle, style: type.heading),
              const SizedBox(height: KubusSpace.s13),
              KubusFamilyBrandText(l10n.connectWalletWalletConnectDescription,
                  style: type.body),
              if (!kIsWeb) ...[
                const SizedBox(height: KubusSpace.s21),
                Text(l10n.connectWalletWalletConnectSupportedTitle,
                    style: type.subheading),
                const SizedBox(height: KubusSpace.s8),
                Text(l10n.connectWalletWalletConnectSupportedList,
                    style: type.body),
              ],
              const SizedBox(height: KubusSpace.s34),
              kIsWeb
                  ? _buildWebExternalWalletBody()
                  : _buildNativeExternalWalletBody(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstructionStep(String number, String text) {
    final type = KubusFamilyType.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$number.', style: type.smallStrong),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: KubusFamilyBrandText(text, style: type.body),
          ),
        ],
      ),
    );
  }

  Future<void> _connectExternalWallet({
    String? browserWalletId,
    bool preferBrowserWallet = true,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _isLoading = true;
    });

    final attempt = _startAttempt();
    try {
      final walletProvider =
          Provider.of<WalletProvider?>(context, listen: false);
      if (walletProvider == null) {
        setState(() {
          _isLoading = false;
          _currentStep = 0;
        });
        _fail(messenger, l10n.connectWalletWalletConnectNeedsLocalWalletToast);
        return;
      }
      final gate = Provider.of<SecurityGateProvider?>(context, listen: false);
      final profileProvider =
          Provider.of<ProfileProvider?>(context, listen: false);
      final navigator = Navigator.of(context);
      String? own;
      final mayUseWallet =
          await _mayUseWallet(walletProvider, attempt, (wallet) {
        own = wallet;
        return true;
      });
      if (_stale(attempt)) return;
      if (!mayUseWallet) {
        if (!_stale(attempt)) setState(() => _isLoading = false);
        return;
      }
      if (own != null &&
          (walletProvider.currentWalletAddress ?? '').trim().isEmpty) {
        // The provider then refuses an outside wallet of anybody else.
        await walletProvider.setReadOnlyWalletIdentity(own!, loadData: false);
      }
      if (_stale(attempt) || !mounted) return;
      _connectPending = true;
      final result = await walletProvider.connectExternalWallet(
        context,
        allowReplacingWalletIdentity:
            (walletProvider.currentWalletAddress ?? '').trim().isEmpty,
        browserWalletId: browserWalletId,
        preferBrowserWallet: preferBrowserWallet,
        onApproved: () {
          if (attempt != _attempt) return;
          _connectPending = false;
          _setSigningIn(true);
        },
      );
      if (_stale(attempt)) return;
      if (result == null) return;
      final address = result.address;

      if (widget.authenticatedAccountLinkingOnly) {
        await _completeAuthenticatedAccountWalletLink(address);
        return;
      }

      if (profileProvider != null) {
        try {
          await _ensureWalletAccountAndProfile(
            address: address,
            profileProvider: profileProvider,
            walletProvider: walletProvider,
          );
          if (_stale(attempt)) return;
        } catch (e) {
          debugPrint(
              'connectwallet: profile load/create failed (${e.runtimeType})');
        }
      }

      if (!mounted) return;
      await const WalletSessionSyncService().bindAuthenticatedWallet(
        providers: _walletSessionProviders(),
        walletAddress: address,
        loadProfile: false,
      );
      try {
        await _runPostWalletConnectRefresh(address);
      } catch (_) {}
      final hasAuth =
          (BackendApiService().getAuthToken() ?? '').trim().isNotEmpty;
      if (hasAuth && gate != null) {
        final ok = await const PostAuthSecuritySetupService()
            .ensurePostAuthSecuritySetup(
          navigator: navigator,
          walletProvider: walletProvider,
          securityGateProvider: gate,
        );
        if (!mounted) return;
        if (!ok) return;
      }
      messenger.clearSnackBars();
      if (!_isAuthEntryFlow) {
        messenger.showKubusSnackBar(
          SnackBar(
            content:
                Text(l10n.connectWalletWalletConnectConnectedToast(address)),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      final signedIn = await _ensureBackendSessionForAuthEntry(
        address: address,
        walletProvider: walletProvider,
      );
      if (_stale(attempt)) return;
      if (signedIn == null) {
        _showWalletAuthNoSessionError();
        return;
      }
      _trackWalletAuthSuccess();
      _closeSuccessfulAuthFlow(
          walletAddress: address, response: signedIn.isEmpty ? null : signedIn);
    } catch (e) {
      if (attempt != _attempt) return;
      debugPrint('connectwallet: external wallet failed (${e.runtimeType})');
      _trackWalletAuthFailure('external_wallet_failed');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        if (!isCalledOffByPerson(e)) {
          _fail(
            messenger,
            e is WalletReloadRequired
                ? l10n.walletReloadRequired
                : l10n.connectWalletWalletConnectFailedToast,
          );
        }
      }
    } finally {
      if (attempt == _attempt) {
        _connectPending = false;
        _setSigningIn(false);
      }
    }
  }

  Future<void> _generateNewWallet() async {
    if (_creating || _isLoading) return;
    _creating = true;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() {
      _isLoading = true;
    });

    final attempt = _startAttempt();
    final route = ModalRoute.of(context);
    final login = AuthAttempt(
        accountHeld: () => !_stale(attempt) && (route?.isActive ?? true));
    try {
      final l10n = AppLocalizations.of(context)!;
      final walletProvider =
          Provider.of<WalletProvider?>(context, listen: false);
      final gate = Provider.of<SecurityGateProvider?>(context, listen: false);
      final profileProvider =
          Provider.of<ProfileProvider?>(context, listen: false);

      if (walletProvider == null || gate == null || profileProvider == null) {
        setState(() {
          _isLoading = false;
        });
        _fail(messenger, l10n.connectWalletCreateFailedToast);
        return;
      }

      if (!await _mayUseWallet(walletProvider, attempt, (_) => false) ||
          !mounted ||
          !await showRecoveryPhraseDeletionConfirmation(
              context, walletProvider) ||
          !login.current) {
        return;
      }
      _setSigningIn(true);
      final result = await walletProvider.createWallet(syncBackend: false);
      final mnemonic = (result['mnemonic'] ?? '').trim();
      final address = (result['address'] ?? '').trim();

      if (mnemonic.isEmpty || address.isEmpty) {
        throw StateError(l10n.connectWalletCreateMissingBackupError);
      }

      // Show the mnemonic to the user
      if (mounted &&
          login.current &&
          walletProvider.currentWalletAddress == address) {
        final didConfirmMnemonic = await showWalletMnemonicBackupPrompt(
          context: context,
          mnemonic: mnemonic,
          address: address,
          storageFailed: walletProvider.recoveryPhraseStorageFailed,
          onStorageRetry: () => walletProvider.retryRecoveryPhraseStorage(
            mnemonic,
            walletAddress: address,
          ),
        );
        if (!mounted) return;
        setState(() => _creating = false);
        _setSigningIn(false);
        if (!didConfirmMnemonic) {
          setState(() {
            _isLoading = false;
          });
          return;
        }

        if (widget.authenticatedAccountLinkingOnly) {
          await _completeAuthenticatedAccountWalletLink(address);
          return;
        }

        if (!login.current || walletProvider.currentWalletAddress != address) {
          return;
        }
        _creationLogin = login..requireWallet(address);
        bool active() =>
            login.current && walletProvider.currentWalletAddress == address;
        await login.run(() async {
          await const WalletSessionSyncService().bindAuthenticatedWallet(
            isSessionCurrent: active,
            providers: _walletSessionProviders(),
            walletAddress: address,
            loadProfile: false,
          );

          if (mounted && active()) {
            await _ensureWalletAccountAndProfile(
              address: address,
              profileProvider: profileProvider,
              walletProvider: walletProvider,
            );
            if (!active()) return;
          }

          if (mounted && active()) {
            try {
              await AuthAttempt.announce(
                  () => _runPostWalletConnectRefresh(address));
            } catch (_) {}
            if (!mounted || !active()) return;
            final hasAuth =
                (BackendApiService().getAuthToken() ?? '').trim().isNotEmpty;
            if (hasAuth) {
              final ok = await const PostAuthSecuritySetupService()
                  .ensurePostAuthSecuritySetup(
                navigator: navigator,
                walletProvider: walletProvider,
                securityGateProvider: gate,
              );
              if (!mounted || !active()) return;
              if (!ok) return;
            }
            messenger.clearSnackBars();
            if (!_isAuthEntryFlow ||
                walletProvider.recoveryPhraseStorageFailed) {
              messenger.showKubusSnackBar(
                SnackBar(
                  content: Text(walletProvider.recoveryPhraseStorageFailed
                      ? l10n.walletCreationRecoveryPhraseStorageFailed
                      : l10n.connectWalletCreateSuccessToast),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
            final signedIn = await _ensureBackendSessionForAuthEntry(
              address: address,
              walletProvider: walletProvider,
            );
            if (!active()) return;
            if (signedIn == null) {
              _showWalletAuthNoSessionError();
              return;
            }
            _trackWalletAuthSuccess();
            AuthAttempt.announce(() => _closeSuccessfulAuthFlow(
                walletAddress: address,
                response: signedIn.isEmpty ? null : signedIn));
          }
        }, open: () => walletProvider.currentWalletAddress == address);
      }
    } catch (e) {
      if (_stale(attempt) || !login.current) return;
      debugPrint('connectwallet: create wallet failed (${e.runtimeType})');
      _trackWalletAuthFailure('wallet_create_failed');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        if (!isCalledOffByPerson(e)) {
          _fail(
            messenger,
            e is LocalSecurityCleanupPendingException
                ? l10n.settingsPinRecoveryPhraseRetainedToast
                : l10n.connectWalletCreateFailedToast,
          );
        }
      }
    } finally {
      login.cancel();
      if (identical(login, _creationLogin)) _creationLogin = null;
      if (mounted && attempt == _attempt) {
        setState(() {
          _creating = false;
          _isLoading = false;
        });
      }
      if (attempt == _attempt) _setSigningIn(false);
    }
  }

  Widget _buildConnectedView() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: _sideInset,
          vertical: KubusSpace.s21,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.connectWalletConnectedTitle,
              style: type.heading,
            ),
            const SizedBox(height: KubusSpace.s13),
            KubusFamilyBrandText(l10n.connectWalletConnectedDescription,
                style: type.body),
            const SizedBox(height: KubusSpace.s34),
            KubusButton(
              onPressed:
                  _creationLogin == null ? _closeConnectedWalletFlow : null,
              label: l10n.connectWalletConnectedStartExploringButton,
              isFullWidth: true,
              form: true,
            ),
            const SizedBox(height: KubusSpace.s8),
            KubusFlatLink(
              onPressed: () {
                final walletProvider =
                    Provider.of<WalletProvider?>(context, listen: false);
                if (walletProvider == null) return;
                unawaited(_disconnectWalletAfterPhraseCheck(walletProvider));
              },
              label: l10n.connectWalletConnectedDisconnectButton,
            ),
          ],
        ),
      ),
    );
  }

  void _showWeb3Guide() {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        backgroundColor: KubusFamilyColors.of(dialogContext).ground,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        opaque: true,
        title: Text(
          l10n.connectWalletWeb3GuideTitle,
          style: KubusFamilyType.of(dialogContext).heading,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.connectWalletWeb3GuideDescription,
                style: KubusFamilyType.of(dialogContext).body,
              ),
              const SizedBox(height: KubusSpace.s21),
              _buildFeaturePoint(l10n.connectWalletWeb3GuideFeatureSecureTitle,
                  l10n.connectWalletWeb3GuideFeatureSecureDescription),
              _buildFeaturePoint(l10n.connectWalletWeb3GuideFeatureNftsTitle,
                  l10n.connectWalletWeb3GuideFeatureNftsDescription),
              _buildFeaturePoint(
                  l10n.connectWalletWeb3GuideFeatureGovernanceTitle,
                  l10n.connectWalletWeb3GuideFeatureGovernanceDescription),
              _buildFeaturePoint(l10n.connectWalletWeb3GuideFeatureDefiTitle,
                  l10n.connectWalletWeb3GuideFeatureDefiDescription),
            ],
          ),
        ),
        actions: [
          KubusButton(
            onPressed: () => Navigator.pop(dialogContext),
            label: l10n.connectWalletWeb3GuideGotItButton,
            form: true,
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturePoint(String title, String description) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: type.rowTitle),
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(description, style: type.body),
        ],
      ),
    );
  }
}
