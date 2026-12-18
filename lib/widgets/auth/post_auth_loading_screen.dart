import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/services/auth_gating_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/auth/auth_atmosphere.dart';
import 'package:art_kubus/widgets/auth/auth_form_panel.dart';
import 'package:flutter/material.dart';
import '../inline_loading.dart';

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
    this.requirements = ProtectedActionRequirements.accountOnly,
    this.presentation = PostAuthLoadingPresentation.fullScreen,
    this.onBeforeSavedItemsSync,
    this.onAuthSuccess,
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

  /// What the originating action needs. Defaults to an account alone, so
  /// authenticating never leads on into role, profile or wallet setup unless
  /// the action asked for it.
  final ProtectedActionRequirements requirements;
  final PostAuthLoadingPresentation presentation;
  final Future<void> Function()? onBeforeSavedItemsSync;
  final Future<void> Function(Map<String, dynamic> payload)? onAuthSuccess;

  @override
  State<PostAuthLoadingScreen> createState() => _PostAuthLoadingScreenState();
}

class _PostAuthLoadingScreenState extends State<PostAuthLoadingScreen> {
  PostAuthStage _stage = PostAuthStage.preparingSession;
  Object? _error;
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
      _error = null;
      _stage = PostAuthStage.preparingSession;
    });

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
      requirements: widget.requirements,
      onBeforeSavedItemsSync: widget.onBeforeSavedItemsSync,
      onStageChanged: (stage) {
        if (!mounted) return;
        setState(() => _stage = stage);
      },
    );

    if (!mounted) return;
    if (!result.completed) {
      setState(() {
        _running = false;
        _error = result.error ?? 'post-auth-failed';
        _stage = PostAuthStage.failed;
      });
      return;
    }

    if (widget.onAuthSuccess != null) {
      try {
        await widget.onAuthSuccess!(widget.payload);
      } catch (e) {
        AppConfig.debugPrint('PostAuthLoadingScreen: onAuthSuccess failed: $e');
      }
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
          ),
          settings: const RouteSettings(name: '/onboarding'),
        ),
        (_) => false,
      );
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

  Future<void> _goBackToSignIn() async {
    if (!mounted) return;
    // A valid backend token means the user IS authenticated — post-auth setup
    // failed, not auth itself. Never bounce an authenticated session back to
    // /sign-in; open the main shell instead and let it recover.
    final token = (BackendApiService().getAuthToken() ?? '').trim();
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
      running: _running,
      error: _error,
      onRetry: _running ? null : _runFlow,
      onBackToSignIn: widget.embedded ? null : _goBackToSignIn,
      compact: !isFullScreen,
      // Embedded and inline progress sits inside a host that already owns
      // the task surface (the sign-in shell's form panel, a sheet): it adds
      // no frame of its own.
      framed: isFullScreen,
    );

    if (!isFullScreen) {
      return PopScope(
        canPop: false,
        child: content,
      );
    }

    // One atmosphere, one panel: the same account-entry field as Sign in and
    // Secure account, with the progress as the single task surface on it.
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const AuthAtmosphere(child: SizedBox.expand()),
            SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(KubusSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: SingleChildScrollView(child: content),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PostAuthLoadingContent extends StatelessWidget {
  const PostAuthLoadingContent({
    super.key,
    required this.stage,
    required this.running,
    required this.error,
    required this.onRetry,
    required this.onBackToSignIn,
    this.compact = false,
    this.framed = true,
  });

  final PostAuthStage stage;
  final bool running;
  final Object? error;
  final VoidCallback? onRetry;
  final VoidCallback? onBackToSignIn;
  final bool compact;

  /// Whether the progress draws its own panel. False when a host surface
  /// already frames it, so it is never a panel inside a panel.
  final bool framed;

  String _stageLabel(AppLocalizations l10n) {
    switch (_displayStage) {
      case PostAuthStage.preparingSession:
        return l10n.postAuthPreparingSession;
      case PostAuthStage.securingWallet:
        return l10n.postAuthSecuringWallet;
      case PostAuthStage.securingAccount:
        return l10n.postAuthSecuringAccount;
      case PostAuthStage.loadingProfile:
        return l10n.postAuthLoadingProfile;
      case PostAuthStage.syncingSavedItems:
        return l10n.postAuthSyncingSavedItems;
      case PostAuthStage.checkingOnboarding:
        return l10n.postAuthCheckingOnboarding;
      case PostAuthStage.openingWorkspace:
        return l10n.postAuthOpeningWorkspace;
      case PostAuthStage.failed:
        return l10n.postAuthFailedTitle;
    }
  }

  String _stageSubtitle(AppLocalizations l10n) {
    switch (_displayStage) {
      case PostAuthStage.preparingSession:
        return l10n.postAuthPreparingSessionBody;
      case PostAuthStage.securingWallet:
        return l10n.postAuthSecuringWalletBody;
      case PostAuthStage.securingAccount:
        return l10n.postAuthSecuringAccountBody;
      case PostAuthStage.loadingProfile:
        return l10n.postAuthLoadingProfileBody;
      case PostAuthStage.syncingSavedItems:
        return l10n.postAuthSyncingSavedItemsBody;
      case PostAuthStage.checkingOnboarding:
        return l10n.postAuthCheckingOnboardingBody;
      case PostAuthStage.openingWorkspace:
        return l10n.postAuthOpeningWorkspaceBody;
      case PostAuthStage.failed:
        return l10n.postAuthFailedBody;
    }
  }

  PostAuthStage get _displayStage => stage == PostAuthStage.securingWallet &&
          !AppConfig.allowsDestination(AppDestination.wallet)
      ? PostAuthStage.securingAccount
      : stage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    final isFailed = stage == PostAuthStage.failed;
    final iconSize = compact ? 46.0 : 54.0;

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isFailed
                    ? roles.negativeAction.withValues(alpha: 0.14)
                    : roles.positiveAction.withValues(alpha: 0.14),
              ),
              child: Icon(
                isFailed ? Icons.error_outline : Icons.lock_outline,
                color: isFailed ? roles.negativeAction : roles.positiveAction,
                size: compact ? 24 : 28,
              ),
            ),
            const SizedBox(width: KubusSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isFailed ? l10n.postAuthFailedTitle : _stageLabel(l10n),
                    style: (compact
                            ? KubusTextStyles.sectionTitle
                            : KubusTextStyles.sectionTitle)
                        .copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: KubusSpacing.xs),
                  Text(
                    _stageSubtitle(l10n),
                    style: (compact
                            ? KubusTextStyles.detailBody
                            : KubusTextStyles.sectionSubtitle)
                        .copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.72),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? KubusSpacing.lg : KubusSpacing.xl),
        InlineLoading(
          height: compact ? 5 : 6,
          borderRadius: BorderRadius.circular(3),
          color: isFailed ? roles.negativeAction : roles.positiveAction,
          animate: !isFailed,
        ),
        SizedBox(height: compact ? KubusSpacing.md : KubusSpacing.lg),
        _StageList(
          activeStage: stage,
          failed: isFailed,
          compact: compact,
        ),
        if (isFailed) ...[
          SizedBox(height: compact ? KubusSpacing.md : KubusSpacing.lg),
          Text(
            (error ?? l10n.postAuthFailedBody).toString(),
            style: KubusTextStyles.detailBody.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.72),
            ),
          ),
          SizedBox(height: compact ? KubusSpacing.md : KubusSpacing.lg),
          Wrap(
            spacing: KubusSpacing.sm,
            runSpacing: KubusSpacing.sm,
            children: [
              OutlinedButton(
                onPressed: running ? null : onRetry,
                child: Text(l10n.postAuthRetry),
              ),
              if (onBackToSignIn != null)
                ElevatedButton(
                  onPressed: onBackToSignIn,
                  child: Text(l10n.postAuthBackToSignIn),
                ),
            ],
          ),
        ],
      ],
    );
    if (!framed) return body;
    return AuthFormPanel(
      padding: EdgeInsets.all(compact ? KubusSpacing.lg : KubusSpacing.xl),
      child: body,
    );
  }
}

class _StageList extends StatelessWidget {
  const _StageList({
    required this.activeStage,
    required this.failed,
    required this.compact,
  });

  final PostAuthStage activeStage;
  final bool failed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    final items = <({PostAuthStage stage, String label})>[
      (
        stage: PostAuthStage.preparingSession,
        label: l10n.postAuthPreparingSession
      ),
      // The security row names the wallet only while a wallet is actually being secured.
      (
        stage: PostAuthStage.securingWallet,
        label: activeStage == PostAuthStage.securingWallet &&
                AppConfig.allowsDestination(AppDestination.wallet)
            ? l10n.postAuthSecuringWallet
            : l10n.postAuthSecuringAccount
      ),
      (stage: PostAuthStage.loadingProfile, label: l10n.postAuthLoadingProfile),
      (
        stage: PostAuthStage.syncingSavedItems,
        label: l10n.postAuthSyncingSavedItems
      ),
      (
        stage: PostAuthStage.checkingOnboarding,
        label: l10n.postAuthCheckingOnboarding
      ),
      (
        stage: PostAuthStage.openingWorkspace,
        label: l10n.postAuthOpeningWorkspace
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items) ...[
          Row(
            children: [
              Icon(
                item.stage == activeStage
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: failed && item.stage == activeStage
                    ? roles.negativeAction
                    : item.stage.index <= activeStage.index
                        ? roles.positiveAction
                        : scheme.onSurface.withValues(alpha: 0.28),
                size: compact ? 16 : 18,
              ),
              const SizedBox(width: KubusSpacing.sm),
              Flexible(
                child: Text(
                  item.label,
                  style: KubusTextStyles.detailBody.copyWith(
                    color: failed && item.stage == activeStage
                        ? roles.negativeAction
                        : item.stage.index <= activeStage.index
                            ? scheme.onSurface
                            : scheme.onSurface.withValues(alpha: 0.54),
                    fontWeight: item.stage == activeStage
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (item != items.last)
            SizedBox(height: compact ? KubusSpacing.xs : KubusSpacing.sm),
        ],
      ],
    );
  }
}
