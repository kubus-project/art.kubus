import 'package:shared_preferences/shared_preferences.dart';

import '../models/protected_action_requirements.dart';
import 'auth_onboarding_service.dart';
import 'introduction_journey.dart';
import 'onboarding_state_service.dart';

enum AuthOrigin {
  emailPassword,
  google,
  googleOnboarding,
  wallet,
  passkey,
  restoredSession;

  /// A Google sign-in, by the page it was started on.
  static AuthOrigin googleFrom(String page) =>
      page == 'onboarding' ? googleOnboarding : google;
}

enum PostAuthRouteState {
  authenticating,
  storingSession,
  ensuringWalletIdentity,
  hydratingProfile,
  initializingProviders,
  checkingOnboarding,
  onboardingRequired,
  ready,
  failed,
}

class PostAuthRedirectResult {
  const PostAuthRedirectResult({
    required this.state,
    required this.routeName,
    this.arguments,
    this.onboardingStepId,
    this.isNewAccountJourney = false,
    this.hasKeptAction = false,
    this.requiresWalletSetup = false,
    this.completionRoute,
    this.requirements,
  });

  final PostAuthRouteState state;
  final String routeName;
  final Object? arguments;
  final String? onboardingStepId;
  final bool isNewAccountJourney;
  final bool hasKeptAction;
  final bool requiresWalletSetup;
  final String? completionRoute;

  /// The capability scope the onboarding step (if any) belongs to.
  final ProtectedActionRequirements? requirements;
}

class AuthRedirectController {
  const AuthRedirectController();

  Future<PostAuthRedirectResult> resolvePostAuthRedirect({
    required SharedPreferences prefs,
    required Map<String, dynamic> payload,
    required bool hasHydratedProfile,
    required bool hasUsableProfile,
    bool accountUnknown = false,
    required bool requiresWalletBackup,
    String? walletAddress,
    String? userId,
    String? redirectRoute,
    Object? redirectArguments,
    String? heuristicNextStepId,
    String? persona,
    AuthOrigin origin = AuthOrigin.emailPassword,
    bool requiresWalletSetup = false,
    bool hasKeptAction = false,
    bool? emailConfirmed,
    IntroductionApprovalStatus? approvalStatus,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
  }) async {
    final targetWallet = (walletAddress ?? '').toString().trim();
    final flowScopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: targetWallet.isEmpty ? null : targetWallet,
      userId: userId,
    );

    final effectiveRequiresWalletSetup =
        (requiresWalletSetup || _payloadRequiresWalletSetup(payload)) &&
            targetWallet.isEmpty &&
            origin != AuthOrigin.wallet;

    final resumeState =
        await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding:
          origin == AuthOrigin.wallet && flowScopeKey == null
              ? false
              : OnboardingStateService.hasPendingAuthOnboardingSync(
                  prefs,
                  scopeKey: flowScopeKey,
                ),
      hasAuthenticatedSession: true,
      hasHydratedProfile: hasHydratedProfile,
      hasUsableProfile: hasUsableProfile,
      accountUnknown: accountUnknown,
      requiresWalletBackup: requiresWalletBackup && targetWallet.isNotEmpty,
      // Wallet setup is requested only by the protected action or a trusted
      // backend requirement. A wallet-authenticated session already has the
      // wallet identity it needs and must not be asked to connect again.
      requiresWalletSetup: effectiveRequiresWalletSetup,
      heuristicNextStepId: heuristicNextStepId,
      persona: persona,
      payload: payload,
      flowScopeKey: flowScopeKey,
      requirements: requirements,
      hasKeptAction: hasKeptAction,
      emailConfirmed: emailConfirmed,
      approvalStatus: approvalStatus,
      registrationOpenedFromSignIn: registrationOpenedFromSignIn,
      resumeFullIntroduction:
          OnboardingStateService.isFullIntroductionPendingSync(
        prefs,
        scopeKey: flowScopeKey,
      ),
    );

    if (resumeState.isNewAccountJourney) {
      await OnboardingStateService.markFullIntroductionPending(
        prefs: prefs,
        scopeKey: flowScopeKey,
      );
      if (hasKeptAction) {
        final progress = await OnboardingStateService.loadFlowProgress(
          prefs: prefs,
          onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
          flowScopeKey: flowScopeKey,
        );
        final completed = <String>{...progress.completedSteps, 'account'};
        await OnboardingStateService.saveFlowProgress(
          prefs: prefs,
          onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
          completedSteps: completed,
          deferredSteps: progress.deferredSteps,
          flowScopeKey: flowScopeKey,
        );
      }
    }

    final nextStepId = resumeState.nextStepId;
    if (resumeState.requiresStructuredOnboarding &&
        nextStepId != null &&
        nextStepId.isNotEmpty) {
      return PostAuthRedirectResult(
        state: PostAuthRouteState.onboardingRequired,
        routeName: '/onboarding',
        arguments: redirectArguments,
        onboardingStepId: nextStepId,
        isNewAccountJourney: resumeState.isNewAccountJourney,
        hasKeptAction: hasKeptAction,
        requiresWalletSetup: effectiveRequiresWalletSetup,
        requirements: requirements,
        completionRoute: (redirectRoute ?? '').trim().isEmpty
            ? '/main'
            : redirectRoute!.trim(),
      );
    }

    return PostAuthRedirectResult(
      state: PostAuthRouteState.ready,
      routeName: (redirectRoute ?? '').trim().isEmpty
          ? '/main'
          : redirectRoute!.trim(),
      arguments: redirectArguments,
      completionRoute: (redirectRoute ?? '').trim().isEmpty
          ? '/main'
          : redirectRoute!.trim(),
    );
  }

  bool _payloadRequiresWalletSetup(Map<String, dynamic> payload) {
    bool readBool(Map<String, dynamic> source, String key) {
      final value = source[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) {
        final normalized = value.trim().toLowerCase();
        return normalized == 'true' || normalized == '1' || normalized == 'yes';
      }
      return false;
    }

    final data = payload['data'];
    final envelope =
        data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    return readBool(payload, 'requiresWalletSetup') ||
        readBool(envelope, 'requiresWalletSetup');
  }
}
