import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/services/auth_gating_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';

enum PostAuthLoadingPresentation {
  fullScreen,
  shellEmbedded,
  inline,
}

class PostAuthLoadingScreen extends StatefulWidget {
  const PostAuthLoadingScreen({
    super.key,
    required this.payload,
    required this.origin,
    this.coordinator = const PostAuthCoordinator(),
    this.redirectRoute,
    this.redirectArguments,
    this.walletAddress,
    this.userId,
    this.embedded = false,
    this.modalReauth = false,
    this.requiresWalletBackup = false,
    this.requiresWalletSetup = false,
    this.registrationOpenedFromSignIn = false,
    this.requirements = ProtectedActionRequirements.accountOnly,
    this.returnToOrigin = false,
    this.presentation = PostAuthLoadingPresentation.fullScreen,
    this.onBeforeSavedItemsSync,
    this.onAuthSuccess,
    this.onFailed,
    this.onSuperseded,
  });

  final Map<String, dynamic> payload;
  final AuthOrigin origin;
  final PostAuthCoordinator coordinator;
  final String? redirectRoute;
  final Object? redirectArguments;
  final String? walletAddress;
  final Object? userId;
  final bool embedded;
  final bool modalReauth;
  final bool requiresWalletBackup;
  final bool requiresWalletSetup;
  final bool registrationOpenedFromSignIn;
  final bool returnToOrigin;

  /// What the originating action needs. Defaults to an account alone, so
  /// authenticating never leads on into role, profile or wallet setup unless
  /// the action asked for it.
  final ProtectedActionRequirements requirements;
  final PostAuthLoadingPresentation presentation;
  final Future<void> Function()? onBeforeSavedItemsSync;
  final Future<void> Function(Map<String, dynamic> payload)? onAuthSuccess;

  /// Tells a host with its own title whether the run has failed.
  final ValueChanged<bool>? onFailed;

  /// Embedded only: another account signed in during the run, so the host
  /// takes its own form back.
  final VoidCallback? onSuperseded;

  @override
  State<PostAuthLoadingScreen> createState() => _PostAuthLoadingScreenState();
}

class _PostAuthLoadingScreenState extends State<PostAuthLoadingScreen> {
  PostAuthStage _stage = PostAuthStage.preparingSession;

  /// The step on show; a failure stays on the step it happened in.
  int _step = 0;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runFlow());
  }

  Future<void> _runFlow() async {
    if (_running || !mounted) return;
    setState(() {
      _running = true;
      _stage = PostAuthStage.preparingSession;
      _step = 0;
    });
    widget.onFailed?.call(false);

    final result = await widget.coordinator.complete(
      context: context,
      origin: widget.origin,
      payload: widget.payload,
      redirectRoute: widget.redirectRoute,
      redirectArguments: widget.redirectArguments,
      walletAddress: widget.walletAddress,
      userId: widget.userId,
      embedded: widget.embedded,
      modalReauth: widget.modalReauth,
      requiresWalletBackup: widget.requiresWalletBackup,
      requiresWalletSetup: widget.requiresWalletSetup,
      registrationOpenedFromSignIn: widget.registrationOpenedFromSignIn,
      requirements: widget.requirements,
      onBeforeSavedItemsSync: widget.onBeforeSavedItemsSync,
      onStageChanged: (stage) {
        if (!mounted) return;
        setState(() {
          _stage = stage;
          _step = _stepOf(stage) ?? _step;
        });
      },
    );

    if (!mounted) return;
    // Another session took over after the coordinator finished: do not run
    // callbacks or navigate with the earlier session's route.
    if (result.superseded ||
        (result.completed && !_isResultSessionCurrent(result))) {
      await _leaveSupersededRun(result);
      return;
    }
    if (!result.completed) {
      _showFailure();
      return;
    }

    if (widget.onAuthSuccess != null) {
      try {
        await widget.onAuthSuccess!(widget.payload);
      } catch (e) {
        AppConfig.debugPrint('PostAuthLoadingScreen: onAuthSuccess failed: $e');
      }
    }

    if (!mounted) return;
    if (!_isResultSessionCurrent(result)) {
      await _leaveSupersededRun(result);
      return;
    }

    if (widget.embedded) {
      return;
    }

    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (result.onboardingStepId != null &&
        result.onboardingStepId!.isNotEmpty) {
      await navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => OnboardingFlowScreen(
            forceDesktop: MediaQuery.of(context).size.width >= 1024,
            initialStepId: result.onboardingStepId,
            completionRoute: result.completionRoute,
            completionArguments: result.arguments,
            requiresWalletSetup: result.requiresWalletSetup,
            requirements: result.requirements,
            isNewAccountJourney: result.isNewAccountJourney,
            hasKeptAction: result.hasKeptAction,
          ),
          settings: const RouteSettings(name: '/onboarding'),
        ),
        (_) => false,
      );
      return;
    }

    if (widget.returnToOrigin && navigator.canPop()) {
      navigator.pop();
      return;
    }

    final routeName = result.routeName ?? '/main';
    if (result.replaceStack) {
      await navigator.pushNamedAndRemoveUntil(
        routeName,
        (_) => false,
        arguments: result.arguments,
      );
    } else {
      await navigator.pushReplacementNamed(
        routeName,
        arguments: result.arguments,
      );
    }
  }

  void _showFailure() {
    setState(() {
      _running = false;
      _stage = PostAuthStage.failed;
    });
    widget.onFailed?.call(true);
  }

  bool _isResultSessionCurrent(PostAuthResult result) {
    return result.isSessionCurrent?.call() ?? false;
  }

  Future<void> _leaveSupersededRun(PostAuthResult result) async {
    if (widget.embedded) {
      final takeBack = widget.onSuperseded;
      if (takeBack != null) return takeBack();
      // A host that takes nothing back must not be left with a running step.
      _showFailure();
      return;
    }
    if (BackendApiService().hasPendingAccountSwitch ||
        result.isSessionCurrent?.call() != true) {
      return;
    }
    await _goBackToSignIn(isSessionCurrent: result.isSessionCurrent);
  }

  Future<void> _goBackToSignIn({bool Function()? isSessionCurrent}) async {
    if (!mounted) return;
    final backendApi = BackendApiService();
    // The sign-in now in progress owns the route until its credential commit
    // finishes. A superseded run may resume only its own committed session.
    if (backendApi.hasPendingAccountSwitch ||
        (isSessionCurrent != null && !isSessionCurrent())) {
      return;
    }
    // A valid backend token means the user IS authenticated — post-auth setup
    // failed, not auth itself. Never bounce an authenticated session back to
    // /sign-in; open the main shell instead and let it recover.
    final token = (backendApi.getAuthToken() ?? '').trim();
    final holdsValidCredential =
        token.isNotEmpty && AuthGatingService.isAccessTokenValid(token);
    await Navigator.of(context).pushNamedAndRemoveUntil(
      holdsValidCredential ? '/main' : '/sign-in',
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFullScreen =
        widget.presentation == PostAuthLoadingPresentation.fullScreen;
    final content = PostAuthLoadingContent(
      stage: _stage,
      step: _step,
      running: _running,
      onRetry: _running ? null : _runFlow,
      onBack: widget.embedded ? null : () => _goBackToSignIn(),
      // On its own page the progress carries the title; a host has its own.
      titled: isFullScreen,
    );

    // On a wide window the same page as the others: the word, the status in
    // the reading column, a drawing.
    if (isFullScreen &&
        KubusGrid.forWidth(MediaQuery.sizeOf(context).width).isDesktop) {
      final l10n = AppLocalizations.of(context)!;
      return PopScope(
        canPop: false,
        child: AuthEntryShell(
          title: _stage == PostAuthStage.failed
              ? l10n.postAuthNotYet
              : l10n.postAuthTitle,
          onBack: null,
          controls: false,
          form: PostAuthLoadingContent(
            stage: _stage,
            step: _step,
            running: _running,
            onRetry: _running ? null : _runFlow,
            onBack: widget.embedded ? null : () => _goBackToSignIn(),
          ),
        ),
      );
    }

    if (!isFullScreen) {
      return PopScope(
        canPop: false,
        child: content,
      );
    }

    // The same flat ground as Sign in; the progress stands on it.
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: KubusFamilyColors.of(context).ground,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                KubusSpace.s21, KubusSpace.s89, KubusSpace.s21, KubusSpace.s34),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The steps a visitor can tell apart.
const int _stepCount = 4;

int? _stepOf(PostAuthStage stage) => switch (stage) {
      PostAuthStage.preparingSession ||
      PostAuthStage.securingWallet ||
      PostAuthStage.securingAccount =>
        0,
      PostAuthStage.loadingProfile => 1,
      PostAuthStage.syncingSavedItems => 2,
      PostAuthStage.checkingOnboarding || PostAuthStage.openingWorkspace => 3,
      PostAuthStage.failed => null,
    };

class PostAuthLoadingContent extends StatelessWidget {
  const PostAuthLoadingContent({
    super.key,
    required this.stage,
    required this.step,
    required this.running,
    required this.onRetry,
    required this.onBack,
    this.titled = false,
  });

  final PostAuthStage stage;
  final int step;
  final bool running;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;
  final bool titled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final failed = stage == PostAuthStage.failed;
    final line = failed
        ? l10n.postAuthFailedTitle
        : <String>[
            l10n.postAuthStepSignIn,
            l10n.postAuthStepProfile,
            l10n.postAuthStepSaved,
            l10n.postAuthStepNearly,
          ][step];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titled)
          KubusSquareTitle(
              title: failed ? l10n.postAuthNotYet : l10n.postAuthTitle),
        // On a wide window the squares take the reading column's first line,
        // where the title's stop stands.
        SizedBox(
          height: KubusGrid.of(context).isDesktop
              ? MediaQuery.textScalerOf(context).scale(type.lede.fontSize!) *
                  type.lede.height!
              : null,
          child: Row(
            children: [
              for (var i = 0; i < _stepCount; i++) ...[
                if (i > 0) const SizedBox(width: KubusSpace.s8),
                PostAuthStepSquare(
                  key: ValueKey('post_auth_step_$i'),
                  state: i < step
                      ? PostAuthStep.done
                      : i == step
                          ? PostAuthStep.present
                          : PostAuthStep.coming,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        // Said once when it changes.
        Semantics(
          liveRegion: true,
          child: Text(line, style: type.body),
        ),
        if (failed) ...[
          const SizedBox(height: KubusSpace.s34),
          KubusButton(
            form: true,
            onPressed: running ? null : onRetry,
            label: l10n.postAuthRetry,
            isFullWidth: true,
          ),
          if (onBack != null) ...[
            const SizedBox(height: KubusSpace.s8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  alignment: AlignmentDirectional.centerStart,
                ).merge(authTextActionStyle(context, text: type.link)),
                onPressed: onBack,
                child: Text(l10n.commonBack),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

enum PostAuthStep { done, present, coming }

/// One step: filled in ink when done, outlined while it runs.
class PostAuthStepSquare extends StatelessWidget {
  const PostAuthStepSquare({super.key, required this.state});

  final PostAuthStep state;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      width: 13,
      height: 13,
      decoration: BoxDecoration(
        color: switch (state) {
          PostAuthStep.done => colors.ink,
          PostAuthStep.present => colors.ground,
          PostAuthStep.coming => colors.photo,
        },
        border: Border.all(
          color: state == PostAuthStep.coming ? colors.photo : colors.ink,
          width: 2,
        ),
      ),
    );
  }
}
