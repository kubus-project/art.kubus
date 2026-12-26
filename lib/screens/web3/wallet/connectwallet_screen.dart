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
import '../../../providers/themeprovider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/app_refresh_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/recent_activity_provider.dart';
import '../../../providers/security_gate_provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/app_bootstrap_service.dart';
import '../../../services/security/post_auth_security_setup_service.dart';
import '../../../services/user_service.dart';
import '../../../services/telemetry/telemetry_service.dart';
import '../../../services/wallet_session_sync_dependencies.dart';
import '../../../services/wallet_session_sync_service.dart';
import '../../../models/user.dart';
import '../../../widgets/auth_wallet_entry_menu.dart';
import '../../../widgets/wallet/wallet_option_tile.dart';
import '../../../widgets/common/kubus_context_icon.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/kubus_auth_method_button.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_failure.dart';
import '../../../utils/kubus_accent_gradients.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../widgets/glass_components.dart';
import '../../../widgets/wallet_mnemonic_backup_prompt.dart';
import '../../../utils/design_tokens.dart';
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
  bool _signingIn = false;

  /// Which sign-in attempt is running; a called-off one must do nothing more.
  int _attempt = 0;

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
        _dropPendingConnect();
        _currentStep = step;
        _problem = null;
      });

  bool _stale(int attempt) => !mounted || attempt != _attempt;

  bool _stepBack() {
    final wallet = context.read<WalletProvider?>();
    if (_signingIn && (wallet?.awaitingSignInSignature ?? false)) {
      _cancelSignIn(wallet!);
      return true;
    }
    if (_signingIn) return true;
    if (_currentStep > 0 && !(wallet?.canTransact ?? false)) {
      _backToOptions();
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
    _currentStep = widget.initialStep < 0
        ? 0
        : (widget.initialStep > 3 ? 3 : widget.initialStep);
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
    _releaseBack = widget.authInline
        ? null
        : DesktopPagePresentation.maybeOf(context)?.interceptBack(() {
            if (_currentStep == 0 ||
                (context.read<WalletProvider?>()?.canTransact ?? false)) {
              return false;
            }
            _backToOptions();
            return true;
          });
  }

  @override
  void dispose() {
    if (widget.back?._step == _stepBack) widget.back?._step = null;
    _releaseBack?.call();
    _dropPendingConnect();
    _animationController.dispose();
    _mnemonicController.dispose();
    _inlineScroll.dispose();
    super.dispose();
  }

  List<Color> _backgroundPaletteForStep(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color start;
    Color end;
    switch (_currentStep) {
      case 1:
        start = KubusAccentGradients.skyCyan.start;
        end = KubusAccentGradients.skyCyan.end;
        break;
      case 2:
        start = KubusAccentGradients.emerald.start;
        end = KubusAccentGradients.emerald.end;
        break;
      case 3:
        start = KubusAccentGradients.cyanBlue.start;
        end = KubusAccentGradients.cyanBlue.end;
        break;
      case 0:
      default:
        start = KubusAccentGradients.emerald.start;
        end = KubusAccentGradients.emerald.end;
        break;
    }

    final bgStart = start.withValues(alpha: isDark ? 0.42 : 0.52);
    final bgEnd = end.withValues(alpha: isDark ? 0.38 : 0.48);
    final bgMid = (Color.lerp(bgStart, bgEnd, 0.55) ?? bgEnd)
        .withValues(alpha: isDark ? 0.40 : 0.50);
    return <Color>[bgStart, bgMid, bgEnd, bgStart];
  }

  Color _accentColor(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider?>(context);
    return themeProvider?.accentColor ?? Theme.of(context).colorScheme.primary;
  }

  double _stepHorizontalPadding(double screenWidth, bool isSmallScreen) {
    if (!widget.embedded) return screenWidth * 0.05;
    return isSmallScreen ? KubusSpacing.sm : KubusSpacing.md;
  }

  double _stepVerticalPadding(bool isSmallScreen) {
    if (!widget.embedded) {
      return isSmallScreen ? KubusSpacing.md : KubusSpacing.lg;
    }
    return isSmallScreen ? KubusSpacing.sm : KubusSpacing.md;
  }

  double _heroTitleFontSize(bool isSmallScreen) {
    if (widget.embedded) {
      return KubusHeaderMetrics.sectionTitle;
    }
    return isSmallScreen
        ? KubusHeaderMetrics.screenTitle
        : KubusHeaderMetrics.screenTitle + KubusSpacing.md;
  }

  void _closeFlow([Object? result]) {
    if (widget.onFlowComplete != null) {
      widget.onFlowComplete!(result);
      return;
    }
    Navigator.of(context).pop(result);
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
    await profileProvider?.loadAuthenticatedProfile();
    if (!mounted || !attempt.current) return;
    _closeFlow(<String, dynamic>{
      'walletAddress': normalizedWallet,
      if ((userId ?? '').toString().trim().isNotEmpty) 'userId': userId,
    });
  }

  void _closeConnectedWalletFlow() {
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

  /// Every sub-step (import, create, external wallet) hangs directly off the
  /// options screen, so Back goes UP to the options and never sideways to a
  /// sibling step. `_currentStep--` used to land on the neighbouring index
  /// (create -> import), which looked like the screens cycling.
  void _backToOptions() => _goToStep(0);

  void _handlePrimaryBackOrClose() {
    if (_currentStep > 0) {
      _backToOptions();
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

    try {
      await profileProvider.loadProfile(address);
    } catch (e) {
      debugPrint('connectwallet: profile load failed (${e.runtimeType})');
    }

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
          ),
        );
      } else {
        debugPrint(
            'connectwallet: signer unavailable; leaving backend auth unchanged');
      }
    }

    try {
      await profileProvider.loadProfile(address);
    } catch (_) {}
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (widget.authInline) {
      return _buildAuthInlineContainer();
    }

    final hosted = DesktopPagePresentation.maybeOf(context) != null;
    final connected = context.watch<WalletProvider?>()?.canTransact ?? false;
    final flow = connected ? _buildConnectedView() : _buildStepContent();
    if (widget.embedded) {
      final scheme = Theme.of(context).colorScheme;
      return Material(
        color: Colors.transparent,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(KubusRadius.xl),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            children: [
              // The embedded chooser has no heading in the body. Every
              // subsequent step, including the connected view, supplies one.
              if (!hosted || (_currentStep == 0 && !connected)) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KubusSpacing.sm,
                    KubusSpacing.sm,
                    KubusSpacing.xs,
                    KubusSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      if (!hosted)
                        IconButton(
                          icon: Icon(
                            _currentStep > 0 ? Icons.arrow_back : Icons.close,
                            color: scheme.onSurface,
                          ),
                          onPressed: _handlePrimaryBackOrClose,
                        ),
                      Expanded(
                        child: Text(
                          l10n.connectWalletChooseTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              KubusTypography.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: scheme.onSurface,
                                  ) ??
                                  KubusTypography.inter(
                                    fontSize: KubusHeaderMetrics.sectionTitle,
                                    fontWeight: FontWeight.bold,
                                    color: scheme.onSurface,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
              ],
              Expanded(
                child: DecoratedBox(
                  // Neutral surface: no per-step gradient on the embedded/desktop flow.
                  decoration: const BoxDecoration(),
                  child: SizedBox.expand(
                    child: flow,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: hosted
          ? null
          : AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              leading: IconButton(
                icon: Icon(Icons.arrow_back,
                    color: Theme.of(context).colorScheme.onSurface),
                onPressed:
                    _currentStep > 0 ? _backToOptions : () => _closeFlow(),
              ),
              title: Text(
                _getStepTitle(l10n),
                style: KubusTypography.inter(
                  fontSize: KubusHeaderMetrics.screenTitle,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
      body: AnimatedGradientBackground(
        duration: const Duration(seconds: 10),
        intensity: 0.2,
        colors: _backgroundPaletteForStep(context),
        child: SizedBox.expand(
          child: flow,
        ),
      ),
    );
  }

  Widget _buildAuthInlineContainer() {
    _startStepAtTop();
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final walletProvider = Provider.of<WalletProvider?>(context);
    final canTransact = walletProvider?.canTransact ?? false;
    final awaitingSignature =
        _signingIn && (walletProvider?.awaitingSignInSignature ?? false);

    return SingleChildScrollView(
      controller: _inlineScroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A host page serves this step with its own Back. Without one, this
          // is the only Back; during a signature it calls the request off.
          if (widget.back == null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: awaitingSignature
                    ? () => _cancelSignIn(walletProvider!)
                    : (_signingIn ? null : _handlePrimaryBackOrClose),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurface.withValues(alpha: 0.82),
                ),
                child: Text(
                    awaitingSignature ? l10n.commonCancel : l10n.commonBack),
              ),
            ),
          Text(
            _getStepTitle(l10n),
            style: KubusFamilyType.of(context).rowTitle,
          ),
          const SizedBox(height: KubusSpace.s8),
          Text(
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
        return _buildAuthInlineConnectWithMnemonicView();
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

  Widget _buildAuthInlineConnectWithMnemonicView() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _mnemonicController,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: l10n.connectWalletImportHint,
            hintStyle: KubusTypography.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.45),
            ),
            filled: true,
            fillColor: scheme.surface.withValues(alpha: 0.56),
            contentPadding: const EdgeInsets.all(KubusSpacing.md),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(KubusRadius.md),
              borderSide: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.22),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(KubusRadius.md),
              borderSide: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.22),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(KubusRadius.md),
              borderSide: BorderSide(
                color: scheme.primary.withValues(alpha: 0.75),
                width: 1.5,
              ),
            ),
          ),
          style: KubusTypography.textTheme.bodyLarge?.copyWith(
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: KubusSpacing.sm),
        Container(
          padding: const EdgeInsets.all(KubusSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.tertiaryContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(KubusRadius.sm),
            border: Border.all(
              color: scheme.tertiary.withValues(alpha: 0.28),
            ),
          ),
          child: Text(
            l10n.connectWalletImportWarning,
            style: KubusTypography.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.76),
                  height: 1.35,
                ) ??
                KubusTypography.inter(
                  fontSize: KubusSizes.badgeCountFontSize,
                  color: scheme.onSurface.withValues(alpha: 0.76),
                  height: 1.35,
                ),
          ),
        ),
        const SizedBox(height: KubusSpacing.md),
        ..._problemLines(),
        KubusButton(
          onPressed: _isLoading ? null : _importWalletFromMnemonic,
          isLoading: _isLoading,
          label: l10n.connectWalletImportButton,
          isFullWidth: true,
        ),
      ],
    );
  }

  Widget _buildAuthInlineCreateNewWalletView() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(KubusSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.52),
            borderRadius: BorderRadius.circular(KubusRadius.sm),
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.24),
            ),
          ),
          child: Text(
            l10n.connectWalletCreateInfoBody,
            style: KubusTypography.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.78),
                  height: 1.35,
                ) ??
                KubusTypography.inter(
                  fontSize: KubusSizes.badgeCountFontSize,
                  color: scheme.onSurface.withValues(alpha: 0.78),
                  height: 1.35,
                ),
          ),
        ),
        const SizedBox(height: KubusSpacing.sm),
        Container(
          padding: const EdgeInsets.all(KubusSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.tertiaryContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(KubusRadius.sm),
            border: Border.all(
              color: scheme.tertiary.withValues(alpha: 0.28),
            ),
          ),
          child: Text(
            l10n.connectWalletCreateWarning,
            style: KubusTypography.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.76),
                  height: 1.35,
                ) ??
                KubusTypography.inter(
                  fontSize: KubusSizes.badgeCountFontSize,
                  color: scheme.onSurface.withValues(alpha: 0.76),
                  height: 1.35,
                ),
          ),
        ),
        const SizedBox(height: KubusSpacing.md),
        ..._problemLines(),
        KubusButton(
          onPressed: _isLoading ? null : _generateNewWallet,
          isLoading: _isLoading,
          label: l10n.connectWalletCreateGenerateButton,
          isFullWidth: true,
        ),
        const SizedBox(height: KubusSpacing.sm),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => _goToStep(1),
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurface.withValues(alpha: 0.82),
            ),
            child: Text(l10n.connectWalletCreateAlreadyHaveWalletLink),
          ),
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
    final scheme = Theme.of(context).colorScheme;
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
          _buildExternalWalletInfoCard(
            color: scheme.primary,
            icon: Icons.account_balance_wallet_outlined,
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: InlineLoading(tileSize: 4, color: scheme.primary),
                ),
                const SizedBox(width: KubusSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.connectWalletBrowserWalletChooserDescription,
                    style: KubusTypography.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.76),
                          height: 1.35,
                        ) ??
                        KubusTypography.inter(
                          fontSize: KubusSizes.badgeCountFontSize,
                          color: scheme.onSurface.withValues(alpha: 0.76),
                          height: 1.35,
                        ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KubusSpacing.md),
          _buildExternalWalletPrimaryButton(
            label: l10n.connectWalletWalletConnectConnectButton,
            onPressed: null,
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
          _buildExternalWalletInfoCard(
            color: scheme.primary,
            icon: Icons.extension_rounded,
            child: Text(
              reownAvailable
                  ? l10n.connectWalletBrowserWalletAutoPrompt(
                      preferredWallet.name,
                    )
                  : l10n.connectWalletBrowserWalletAutoPromptLocal(
                      preferredWallet.name,
                    ),
              style: KubusTypography.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.76),
                    height: 1.35,
                  ) ??
                  KubusTypography.inter(
                    fontSize: KubusSizes.badgeCountFontSize,
                    color: scheme.onSurface.withValues(alpha: 0.76),
                    height: 1.35,
                  ),
            ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          _buildExternalWalletInstructionList(),
          const SizedBox(height: KubusSpacing.md),
          _buildExternalWalletPrimaryButton(
            label: preferredWallet.name,
            icon: Icons.extension_rounded,
            onPressed: _isLoading
                ? null
                : () => _connectExternalWallet(
                      browserWalletId: preferredWallet.id,
                    ),
            isLoading: _isLoading,
            isFullWidth: true,
          ),
          if (reownAvailable) ...[
            const SizedBox(height: KubusSpacing.xs),
            _buildExternalWalletSecondaryButton(
              label: l10n.connectWalletBrowserWalletFallbackButton,
              onPressed: _isLoading
                  ? null
                  : () => _connectExternalWallet(preferBrowserWallet: false),
              isFullWidth: true,
            ),
          ],
        ],
      );
    }

    if (plan?.route == ExternalWalletConnectRoute.browserWalletChooser) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildExternalWalletInfoCard(
            color: scheme.primary,
            icon: Icons.account_balance_wallet_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.connectWalletBrowserWalletChooserTitle,
                  style: KubusTypography.textTheme.titleSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ) ??
                      KubusTypography.inter(
                        fontSize: KubusHeaderMetrics.sectionSubtitle,
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: KubusSpacing.xxs),
                Text(
                  reownAvailable
                      ? l10n.connectWalletBrowserWalletChooserDescription
                      : l10n.connectWalletBrowserWalletChooserLocalDescription,
                  style: KubusTypography.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.72),
                        height: 1.35,
                      ) ??
                      KubusTypography.inter(
                        fontSize: KubusSizes.badgeCountFontSize,
                        color: scheme.onSurface.withValues(alpha: 0.72),
                        height: 1.35,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          for (final wallet in browserWallets) ...[
            _buildExternalWalletSecondaryButton(
              label: wallet.name,
              icon: wallet.isPhantom
                  ? Icons.extension_rounded
                  : Icons.account_balance_wallet_outlined,
              onPressed: _isLoading
                  ? null
                  : () => _connectExternalWallet(browserWalletId: wallet.id),
              isFullWidth: true,
            ),
            const SizedBox(height: KubusSpacing.xs),
          ],
          if (reownAvailable)
            _buildExternalWalletPrimaryButton(
              label: l10n.connectWalletBrowserWalletFallbackButton,
              onPressed: _isLoading
                  ? null
                  : () => _connectExternalWallet(preferBrowserWallet: false),
              isLoading: _isLoading,
              isFullWidth: true,
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildExternalWalletInfoCard(
          color: scheme.tertiary,
          icon: Icons.account_balance_wallet_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.connectWalletBrowserWalletNoWalletTitle,
                style: KubusTypography.textTheme.titleSmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ) ??
                    KubusTypography.inter(
                      fontSize: KubusHeaderMetrics.sectionSubtitle,
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: KubusSpacing.xxs),
              Text(
                reownAvailable
                    ? l10n.connectWalletBrowserWalletNoWalletDescription
                    : l10n.connectWalletBrowserWalletNoWalletLocalDescription,
                style: KubusTypography.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.72),
                      height: 1.35,
                    ) ??
                    KubusTypography.inter(
                      fontSize: KubusSizes.badgeCountFontSize,
                      color: scheme.onSurface.withValues(alpha: 0.72),
                      height: 1.35,
                    ),
              ),
            ],
          ),
        ),
        if (reownAvailable) ...[
          const SizedBox(height: KubusSpacing.sm),
          _buildExternalWalletInstructionList(),
          const SizedBox(height: KubusSpacing.md),
          _buildExternalWalletPrimaryButton(
            label: l10n.connectWalletBrowserWalletFallbackButton,
            onPressed: _isLoading
                ? null
                : () => _connectExternalWallet(preferBrowserWallet: false),
            isLoading: _isLoading,
            isFullWidth: true,
          ),
        ],
        const SizedBox(height: KubusSpacing.xs),
        _buildExternalWalletSecondaryButton(
          label: l10n.connectWalletBrowserWalletRescanButton,
          onPressed:
              _isLoading ? null : () => _refreshExternalWalletPlan(force: true),
          isFullWidth: true,
        ),
      ],
    );
  }

  Widget _buildNativeExternalWalletBody() {
    final l10n = AppLocalizations.of(context)!;

    if (!ApiKeys.hasWalletConnectProjectId) {
      return _buildExternalWalletInfoCard(
        color: Theme.of(context).colorScheme.tertiary,
        icon: Icons.info_outline_rounded,
        child: Text(
          l10n.connectWalletReownUnavailableDescription,
          style: KubusTypography.textTheme.bodySmall?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.76),
                height: 1.35,
              ) ??
              KubusTypography.inter(
                fontSize: KubusSizes.badgeCountFontSize,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.76),
                height: 1.35,
              ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildExternalWalletInstructionList(),
        const SizedBox(height: KubusSpacing.md),
        _buildExternalWalletInfoCard(
          color: Theme.of(context).colorScheme.primary,
          icon: Icons.info_outline_rounded,
          child: Text(
            l10n.connectWalletWalletConnectSecurityNote,
            style: KubusTypography.textTheme.bodySmall?.copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.76),
                  height: 1.35,
                ) ??
                KubusTypography.inter(
                  fontSize: KubusSizes.badgeCountFontSize,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.76),
                  height: 1.35,
                ),
          ),
        ),
        const SizedBox(height: KubusSpacing.md),
        _buildExternalWalletPrimaryButton(
          label: l10n.connectWalletWalletConnectConnectButton,
          onPressed: _isLoading ? null : _connectExternalWallet,
          isLoading: _isLoading,
          isFullWidth: true,
        ),
      ],
    );
  }

  Widget _buildExternalWalletInstructionList() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(KubusSpacing.sm),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(KubusRadius.sm),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.connectWalletWalletConnectHowToTitle,
            style: KubusTypography.textTheme.titleSmall?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ) ??
                KubusTypography.inter(
                  fontSize: KubusHeaderMetrics.sectionSubtitle,
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          _buildInstructionStep('1', l10n.connectWalletWalletConnectStep1),
          _buildInstructionStep('2', l10n.connectWalletWalletConnectStep2),
          _buildInstructionStep('3', l10n.connectWalletWalletConnectStep3),
        ],
      ),
    );
  }

  Widget _buildExternalWalletInfoCard({
    required Color color,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(KubusSpacing.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(KubusRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: KubusSpacing.sm),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _buildExternalWalletPrimaryButton({
    required String label,
    required VoidCallback? onPressed,
    bool isLoading = false,
    bool isFullWidth = false,
    IconData? icon,
  }) {
    return KubusButton(
      onPressed: onPressed,
      isLoading: isLoading,
      icon: icon,
      label: label,
      isFullWidth: isFullWidth,
      backgroundColor: Theme.of(context).colorScheme.primary,
      foregroundColor: Theme.of(context).colorScheme.onPrimary,
    );
  }

  Widget _buildExternalWalletSecondaryButton({
    required String label,
    required VoidCallback? onPressed,
    bool isFullWidth = false,
    IconData? icon,
  }) {
    return KubusButton(
      onPressed: onPressed,
      icon: icon,
      label: label,
      isFullWidth: isFullWidth,
      variant: KubusButtonVariant.secondary,
      backgroundColor:
          Theme.of(context).colorScheme.surface.withValues(alpha: 0.76),
      foregroundColor: Theme.of(context).colorScheme.onSurface,
    );
  }

  Widget _buildAuthInlineConnectedView() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(KubusSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(KubusRadius.sm),
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.24),
            ),
          ),
          child: Text(
            l10n.connectWalletConnectedDescription,
            style: KubusTypography.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.78),
                  height: 1.35,
                ) ??
                KubusTypography.inter(
                  fontSize: KubusSizes.badgeCountFontSize,
                  color: scheme.onSurface.withValues(alpha: 0.78),
                  height: 1.35,
                ),
          ),
        ),
        const SizedBox(height: KubusSpacing.md),
        ..._problemLines(),
        KubusButton(
          onPressed: _signingIn ? null : _closeConnectedWalletFlow,
          label: l10n.connectWalletConnectedStartExploringButton,
          isFullWidth: true,
        ),
        const SizedBox(height: KubusSpacing.xs),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _signingIn
                ? null
                : () {
                    final walletProvider =
                        Provider.of<WalletProvider?>(context, listen: false);
                    if (walletProvider == null) {
                      return;
                    }
                    unawaited(walletProvider.disconnectWallet());
                  },
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurface.withValues(alpha: 0.82),
            ),
            child: Text(l10n.connectWalletConnectedDisconnectButton),
          ),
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
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenHeight < 700 || screenWidth < 360;
    final colorScheme = Theme.of(context).colorScheme;
    final accent = _accentColor(context);

    return FadeTransition(
      opacity: _fadeAnimation,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: _stepHorizontalPadding(screenWidth, isSmallScreen),
              vertical: _stepVerticalPadding(isSmallScreen),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: widget.embedded
                      ? (isSmallScreen ? KubusSpacing.xs : KubusSpacing.sm)
                      : (isSmallScreen ? KubusSpacing.md : KubusSpacing.xl),
                ),
                if (!widget.embedded)
                  LiquidGlassPanel(
                    padding: EdgeInsets.all(
                      isSmallScreen
                          ? KubusSpacing.md - KubusSpacing.xxs
                          : KubusSpacing.md,
                    ),
                    borderRadius: BorderRadius.circular(KubusRadius.lg),
                    child: Column(
                      children: [
                        KubusHeroIcon(Icons.account_balance_wallet_outlined),
                        const SizedBox(
                            height: KubusSpacing.sm + KubusSpacing.xxs),
                        Text(
                          l10n.connectWalletChooseTitle,
                          style: KubusTypography.inter(
                            fontSize: widget.embedded
                                ? KubusHeaderMetrics.sectionTitle
                                : KubusHeaderMetrics.screenTitle,
                            fontWeight: FontWeight.w800,
                            color: colorScheme.onSurface,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: KubusSpacing.sm),
                        Text(
                          l10n.connectWalletChooseDescription,
                          style: KubusTypography.inter(
                            fontSize: KubusHeaderMetrics.sectionSubtitle,
                            color:
                                colorScheme.onSurface.withValues(alpha: 0.85),
                            height: 1.4,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                SizedBox(
                  height: widget.embedded
                      ? KubusSpacing.sm
                      : (isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
                ),
                _buildActionButton(
                  icon: AuthWalletEntryOption.walletConnect.icon,
                  label: AuthWalletEntryOption.walletConnect.label(l10n),
                  description:
                      AuthWalletEntryOption.walletConnect.description(l10n),
                  onTap: _openExternalWalletStep,
                  isSmallScreen: isSmallScreen,
                ),
                _buildActionButton(
                  icon: AuthWalletEntryOption.createNewWallet.icon,
                  label: AuthWalletEntryOption.createNewWallet.label(l10n),
                  description:
                      AuthWalletEntryOption.createNewWallet.description(l10n),
                  onTap: () => setState(() => _currentStep = 2),
                  isSmallScreen: isSmallScreen,
                  isAdvanced: true,
                ),
                _buildActionButton(
                  icon: AuthWalletEntryOption.linkExistingWallet.icon,
                  label: AuthWalletEntryOption.linkExistingWallet.label(l10n),
                  description: AuthWalletEntryOption.linkExistingWallet
                      .description(l10n),
                  onTap: () => setState(() => _currentStep = 1),
                  isSmallScreen: isSmallScreen,
                  isAdvanced: true,
                ),
                SizedBox(
                  height: widget.embedded
                      ? KubusSpacing.sm
                      : (isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
                ),
                GestureDetector(
                  onTap: () => _showWeb3Guide(),
                  child: Text(
                    l10n.connectWalletHybridHelpLink,
                    style: KubusTypography.inter(
                      fontSize: 13,
                      color: accent,
                    ).copyWith(decoration: TextDecoration.underline),
                  ),
                ),
                SizedBox(
                  height: isSmallScreen ? KubusSpacing.md : KubusSpacing.lg,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required String description,
    required VoidCallback onTap,
    required bool isSmallScreen,
    bool isAdvanced = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: isSmallScreen ? KubusSpacing.sm : KubusSpacing.md,
      ),
      child: WalletOptionTile(
        title: label,
        description: description,
        icon: icon,
        isAdvanced: isAdvanced,
        onTap: onTap,
      ),
    );
  }

  // Connect wallet with mnemonic phrase view
  Widget _buildConnectWithMnemonicView() {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 360;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: _stepHorizontalPadding(screenWidth, isSmallScreen),
            vertical: _stepVerticalPadding(isSmallScreen),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                  height: isSmallScreen
                      ? KubusSpacing.sm + KubusSpacing.xxs
                      : KubusSpacing.md),
              Center(
                child: Column(
                  children: [
                    KubusHeroIcon(Icons.vpn_key_rounded),
                    SizedBox(
                        height:
                            isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
                    Text(
                      l10n.connectWalletImportTitle,
                      style: KubusTypography.inter(
                        fontSize: _heroTitleFontSize(isSmallScreen),
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                  height: isSmallScreen
                      ? KubusSpacing.sm + KubusSpacing.xxs
                      : KubusSpacing.md),
              Text(
                l10n.connectWalletImportDescription,
                style: KubusTypography.inter(
                  fontSize: KubusHeaderMetrics.sectionSubtitle,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                  height: 1.5,
                ),
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.lg : KubusSpacing.xl),

              // Mnemonic Input Field
              TextField(
                controller: _mnemonicController,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                maxLines: isSmallScreen ? 3 : 4,
                decoration: InputDecoration(
                  hintText: l10n.connectWalletImportHint,
                  hintStyle: KubusTypography.textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.4),
                  ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  contentPadding: EdgeInsets.all(
                    isSmallScreen
                        ? KubusSpacing.md - KubusSpacing.xxs
                        : KubusSpacing.md,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: KubusRadius.circular(KubusRadius.md),
                    borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: KubusRadius.circular(KubusRadius.md),
                    borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: KubusRadius.circular(KubusRadius.md),
                    borderSide: KubusBorders.focusSide(context),
                  ),
                ),
                style: KubusTypography.textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              SizedBox(
                  height: isSmallScreen
                      ? KubusSpacing.sm + KubusSpacing.xxs
                      : KubusSpacing.md),

              // Warning Box
              Container(
                padding: EdgeInsets.all(
                  isSmallScreen
                      ? KubusSpacing.md - KubusSpacing.xxs
                      : KubusSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: KubusColorRoles.of(context)
                      .warningAction
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(KubusRadius.sm),
                  border: KubusBorders.accentTint(
                      KubusColorRoles.of(context).warningAction),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: Colors.orange,
                        size: isSmallScreen
                            ? KubusHeaderMetrics.actionIcon
                            : KubusHeaderMetrics.actionIcon + KubusSpacing.xxs),
                    SizedBox(
                        width: isSmallScreen
                            ? KubusSpacing.sm + KubusSpacing.xxs
                            : KubusSpacing.md),
                    Expanded(
                      child: Text(
                        l10n.connectWalletImportWarning,
                        style: KubusTypography.inter(
                          fontSize: KubusSizes.badgeCountFontSize,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.lg : KubusSpacing.xl),

              // Connect Button
              KubusButton(
                onPressed: _isLoading ? null : _importWalletFromMnemonic,
                isLoading: _isLoading,
                label: l10n.connectWalletImportButton,
                isFullWidth: true,
                backgroundColor: KubusAccentGradients.skyCyan.start,
                foregroundColor: Colors.white,
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _importWalletFromMnemonic() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final mnemonic = _mnemonicController.text.trim();

    if (mnemonic.isEmpty) {
      _fail(messenger, l10n.connectWalletImportEmptyMnemonicError);
      return;
    }

    // Validate mnemonic format (12 words)
    final words = mnemonic.split(' ').where((w) => w.isNotEmpty).toList();
    if (words.length != 12) {
      _fail(messenger,
          l10n.connectWalletImportInvalidMnemonicWordCountError(words.length));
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
      if (requiredWalletAddress.isNotEmpty) {
        final derivedAddress =
            await walletProvider.deriveWalletAddressFromMnemonic(mnemonic);
        if (!WalletUtils.equals(derivedAddress, requiredWalletAddress)) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
          });
          _fail(messenger, l10n.connectWalletImportFailedToast);
          return;
        }
      }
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
        if (!_isAuthEntryFlow) {
          messenger.showKubusSnackBar(
            SnackBar(
              content: Text(l10n
                  .connectWalletImportSuccessToast(address.substring(0, 8))),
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
          _fail(messenger, l10n.connectWalletImportFailedToast);
        }
      }
    } finally {
      if (attempt == _attempt) _setSigningIn(false);
    }
  }

  // Create new wallet view - generates mnemonic
  Widget _buildCreateNewWalletView() {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenWidth < 360 || screenHeight < 700;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: _stepHorizontalPadding(screenWidth, isSmallScreen),
            vertical: _stepVerticalPadding(isSmallScreen),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                  height: isSmallScreen
                      ? KubusSpacing.sm + KubusSpacing.xxs
                      : KubusSpacing.md),
              Center(
                child: Column(
                  children: [
                    KubusHeroIcon(Icons.add_circle_outline_rounded),
                    SizedBox(
                        height:
                            isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
                    Text(
                      l10n.connectWalletCreateTitle,
                      style: KubusTypography.inter(
                        fontSize: _heroTitleFontSize(isSmallScreen),
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                  height: isSmallScreen
                      ? KubusSpacing.sm + KubusSpacing.xxs
                      : KubusSpacing.md),
              Text(
                l10n.connectWalletCreateDescription,
                style: KubusTypography.inter(
                  fontSize: KubusHeaderMetrics.sectionSubtitle,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                  height: 1.5,
                ),
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.lg : KubusSpacing.xl),

              // Info Box
              Container(
                padding: EdgeInsets.all(
                  isSmallScreen
                      ? KubusSpacing.md - KubusSpacing.xxs
                      : KubusSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: KubusColorRoles.of(context)
                      .positiveAction
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(KubusRadius.sm),
                  border: KubusBorders.accentTint(
                      KubusColorRoles.of(context).positiveAction),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline,
                            color: Colors.green,
                            size: isSmallScreen
                                ? KubusHeaderMetrics.actionIcon
                                : KubusHeaderMetrics.actionIcon +
                                    KubusSpacing.xxs),
                        SizedBox(
                            width: isSmallScreen
                                ? KubusSpacing.sm + KubusSpacing.xxs
                                : KubusSpacing.md),
                        Text(
                          l10n.connectWalletCreateInfoTitle,
                          style: KubusTypography.inter(
                            fontSize: KubusHeaderMetrics.sectionSubtitle,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                        height: isSmallScreen
                            ? KubusSpacing.sm + KubusSpacing.xxs
                            : KubusSpacing.md),
                    Text(
                      l10n.connectWalletCreateInfoBody,
                      style: KubusTypography.inter(
                        fontSize: KubusSizes.badgeCountFontSize,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),

              // Warning Box
              Container(
                padding: EdgeInsets.all(
                  isSmallScreen
                      ? KubusSpacing.md - KubusSpacing.xxs
                      : KubusSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: KubusColorRoles.of(context)
                      .warningAction
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(KubusRadius.sm),
                  border: KubusBorders.accentTint(
                      KubusColorRoles.of(context).warningAction),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: Colors.orange,
                        size: isSmallScreen
                            ? KubusHeaderMetrics.actionIcon
                            : KubusHeaderMetrics.actionIcon + KubusSpacing.xxs),
                    SizedBox(
                        width: isSmallScreen
                            ? KubusSpacing.sm + KubusSpacing.xxs
                            : KubusSpacing.md),
                    Expanded(
                      child: Text(
                        l10n.connectWalletCreateWarning,
                        style: KubusTypography.inter(
                          fontSize: KubusSizes.badgeCountFontSize,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.lg : KubusSpacing.xl),

              // Generate Button
              KubusButton(
                onPressed: _isLoading ? null : _generateNewWallet,
                isLoading: _isLoading,
                label: l10n.connectWalletCreateGenerateButton,
                isFullWidth: true,
                backgroundColor: KubusAccentGradients.emerald.start,
                foregroundColor: Colors.white,
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      l10n.connectWalletCreateAlreadyHaveWalletPrefix,
                      style: KubusTypography.textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _currentStep = 1),
                    child: Text(
                      l10n.connectWalletCreateAlreadyHaveWalletLink,
                      style: KubusTypography.textTheme.bodySmall?.copyWith(
                        color: Colors.blue,
                        decoration: TextDecoration.underline,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWalletConnectView() {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenWidth < 360 || screenHeight < 700;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: _stepHorizontalPadding(screenWidth, isSmallScreen),
            vertical: _stepVerticalPadding(isSmallScreen),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                  height: isSmallScreen
                      ? KubusSpacing.sm + KubusSpacing.xxs
                      : KubusSpacing.md),
              Center(
                child: Column(
                  children: [
                    KubusHeroIcon(Icons.qr_code_scanner_rounded),
                    SizedBox(
                        height:
                            isSmallScreen ? KubusSpacing.md : KubusSpacing.lg),
                    Text(
                      l10n.connectWalletWalletConnectTitle,
                      style: (widget.embedded
                                  ? KubusTypography.textTheme.titleLarge
                                  : KubusTypography.textTheme.headlineMedium)
                              ?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ) ??
                          KubusTypography.inter(
                            fontSize: _heroTitleFontSize(isSmallScreen),
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.sm : KubusSpacing.md),
              Text(
                l10n.connectWalletWalletConnectDescription,
                style: KubusTypography.textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
              SizedBox(
                  height: isSmallScreen ? KubusSpacing.lg : KubusSpacing.xl),
              if (!kIsWeb)
                Container(
                  padding: EdgeInsets.all(
                    isSmallScreen ? KubusSpacing.sm : KubusSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: KubusColorRoles.of(context)
                        .statBlue
                        .withValues(alpha: 0.1),
                    borderRadius: KubusRadius.circular(KubusRadius.sm),
                    border: KubusBorders.accentTint(
                        KubusColorRoles.of(context).statBlue),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: Colors.blue,
                            size: isSmallScreen
                                ? KubusHeaderMetrics.actionIcon
                                : KubusHeaderMetrics.actionIcon +
                                    KubusSpacing.xxs,
                          ),
                          SizedBox(
                            width: isSmallScreen
                                ? KubusSpacing.xs
                                : KubusSpacing.sm,
                          ),
                          Text(
                            l10n.connectWalletWalletConnectSupportedTitle,
                            style:
                                KubusTypography.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(
                        height:
                            isSmallScreen ? KubusSpacing.xs : KubusSpacing.sm,
                      ),
                      Text(
                        l10n.connectWalletWalletConnectSupportedList,
                        style: KubusTypography.textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!kIsWeb)
                SizedBox(
                  height: isSmallScreen ? KubusSpacing.md : KubusSpacing.lg,
                ),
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
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 360;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: isSmallScreen ? 20 : 22,
            height: isSmallScreen ? 20 : 22,
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(isSmallScreen ? 10 : 11),
            ),
            child: Center(
              child: Text(
                number,
                style: KubusTypography.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.blue,
                ),
              ),
            ),
          ),
          SizedBox(width: isSmallScreen ? 10 : 12),
          Expanded(
            child: Text(
              text,
              style: KubusTypography.textTheme.bodySmall?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.8),
              ),
            ),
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
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() {
      _isLoading = true;
    });

    final attempt = _startAttempt();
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

      _setSigningIn(true);
      final result = await walletProvider.createWallet();
      final mnemonic = (result['mnemonic'] ?? '').trim();
      final address = (result['address'] ?? '').trim();

      if (mnemonic.isEmpty || address.isEmpty) {
        throw StateError(l10n.connectWalletCreateMissingBackupError);
      }

      // Show the mnemonic to the user
      if (mounted) {
        final didConfirmMnemonic = await showWalletMnemonicBackupPrompt(
          context: context,
          mnemonic: mnemonic,
          address: address,
        );
        if (!mounted) return;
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

        await const WalletSessionSyncService().bindAuthenticatedWallet(
          providers: _walletSessionProviders(),
          walletAddress: address,
          loadProfile: false,
        );

        if (mounted) {
          await _ensureWalletAccountAndProfile(
            address: address,
            profileProvider: profileProvider,
            walletProvider: walletProvider,
          );
          if (_stale(attempt)) return;
        }

        if (mounted) {
          try {
            await _runPostWalletConnectRefresh(address);
          } catch (_) {}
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
          if (!_isAuthEntryFlow) {
            messenger.showKubusSnackBar(
              SnackBar(
                content: Text(l10n.connectWalletCreateSuccessToast),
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
              walletAddress: address,
              response: signedIn.isEmpty ? null : signedIn);
        }
      }
    } catch (e) {
      if (attempt != _attempt) return;
      debugPrint('connectwallet: create wallet failed (${e.runtimeType})');
      _trackWalletAuthFailure('wallet_create_failed');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        if (!isCalledOffByPerson(e)) {
          _fail(messenger, l10n.connectWalletCreateFailedToast);
        }
      }
    } finally {
      if (attempt == _attempt) _setSigningIn(false);
    }
  }

  Widget _buildConnectedView() {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 360;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: screenWidth * 0.06,
          vertical: isSmallScreen ? KubusSpacing.md : KubusSpacing.lg,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            KubusHeroIcon(Icons.check_circle_rounded),
            SizedBox(height: isSmallScreen ? KubusSpacing.lg : KubusSpacing.xl),
            Text(
              l10n.connectWalletConnectedTitle,
              style: KubusTypography.inter(
                fontSize: isSmallScreen
                    ? KubusHeaderMetrics.screenTitle + KubusSpacing.md
                    : KubusHeaderMetrics.screenTitle + KubusSpacing.lg,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(
                height: isSmallScreen
                    ? KubusSpacing.sm + KubusSpacing.xxs
                    : KubusSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.sm),
              child: Text(
                l10n.connectWalletConnectedDescription,
                style: KubusTypography.inter(
                  fontSize: KubusHeaderMetrics.sectionSubtitle,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(
                height: isSmallScreen
                    ? KubusSpacing.xl
                    : KubusSpacing.xl + KubusSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _closeConnectedWalletFlow,
                style: ElevatedButton.styleFrom(
                  backgroundColor: KubusAccentGradients.emerald.start,
                  padding: EdgeInsets.symmetric(
                    vertical: isSmallScreen
                        ? KubusSpacing.md
                        : KubusSpacing.md + KubusSpacing.xxs,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KubusRadius.md),
                  ),
                ),
                child: Text(
                  l10n.connectWalletConnectedStartExploringButton,
                  style: KubusTypography.inter(
                    fontSize: KubusHeaderMetrics.sectionTitle,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            SizedBox(
                height: isSmallScreen
                    ? KubusSpacing.sm + KubusSpacing.xxs
                    : KubusSpacing.md),
            TextButton(
              onPressed: () {
                final walletProvider =
                    Provider.of<WalletProvider?>(context, listen: false);
                if (walletProvider == null) {
                  return;
                }
                unawaited(walletProvider.disconnectWallet());
              },
              child: Text(
                l10n.connectWalletConnectedDisconnectButton,
                style: KubusTypography.inter(
                  fontSize: KubusHeaderMetrics.sectionSubtitle,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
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
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KubusRadius.lg),
        ),
        title: Text(
          l10n.connectWalletWeb3GuideTitle,
          style: KubusTypography.inter(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.connectWalletWeb3GuideDescription,
                style: KubusTypography.inter(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6)),
              ),
              const SizedBox(height: KubusSpacing.md),
              _buildFeaturePoint(
                  Icons.lock,
                  l10n.connectWalletWeb3GuideFeatureSecureTitle,
                  l10n.connectWalletWeb3GuideFeatureSecureDescription),
              _buildFeaturePoint(
                  Icons.palette,
                  l10n.connectWalletWeb3GuideFeatureNftsTitle,
                  l10n.connectWalletWeb3GuideFeatureNftsDescription),
              _buildFeaturePoint(
                  Icons.how_to_vote,
                  l10n.connectWalletWeb3GuideFeatureGovernanceTitle,
                  l10n.connectWalletWeb3GuideFeatureGovernanceDescription),
              _buildFeaturePoint(
                  Icons.account_balance_wallet,
                  l10n.connectWalletWeb3GuideFeatureDefiTitle,
                  l10n.connectWalletWeb3GuideFeatureDefiDescription),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.connectWalletWeb3GuideGotItButton),
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturePoint(IconData icon, String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(
            icon,
            size: 24,
            color: _accentColor(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: KubusTypography.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  description,
                  style: KubusTypography.inter(
                    fontSize: 14,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
