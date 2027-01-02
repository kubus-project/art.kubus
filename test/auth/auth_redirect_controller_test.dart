import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('existing Google user routes to main without onboarding', () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{
        'user': <String, dynamic>{'id': 'user-1'},
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: 'wallet-1',
      userId: 'user-1',
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
    expect(result.onboardingStepId, isNull);
  });

  test('Google explicitly returning an existing account skips introduction',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{
        'data': <String, dynamic>{'isNewUser': false},
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      userId: 'existing-google-account',
      origin: AuthOrigin.google,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
    expect(result.isNewAccountJourney, isFalse);
  });

  test('new Google account starts the full introduction', () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{
        'isNewUser': true,
        'authProvider': 'google',
      },
      hasHydratedProfile: false,
      hasUsableProfile: false,
      requiresWalletBackup: false,
      walletAddress: 'wallet-2',
      userId: 'user-2',
    );

    expect(result.state, PostAuthRouteState.onboardingRequired);
    expect(result.routeName, '/onboarding');
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(result.routeName, isNot(contains('password')));
  });

  test('a new profile-gated account starts the complete introduction',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{'isNewUser': true},
      hasHydratedProfile: false,
      hasUsableProfile: false,
      requiresWalletBackup: false,
      userId: 'user-3',
      requirements: ProtectedActionRequirements.participant,
    );

    expect(result.state, PostAuthRouteState.onboardingRequired);
    expect(result.routeName, '/onboarding');
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(result.requirements, ProtectedActionRequirements.participant);
  });

  test('a new creator-scoped account starts at the welcome', () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{'isNewUser': true},
      hasHydratedProfile: false,
      hasUsableProfile: false,
      requiresWalletBackup: false,
      userId: 'user-4',
      requirements: ProtectedActionRequirements.creator,
    );

    expect(result.state, PostAuthRouteState.onboardingRequired);
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
  });

  test('new Google account with wallet setup starts the introduction',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{
        'data': <String, dynamic>{
          'requiresWalletSetup': true,
          'isNewUser': true,
          'user': <String, dynamic>{'id': 'google-user-no-wallet'},
        },
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: null,
      userId: 'google-user-no-wallet',
      origin: AuthOrigin.googleOnboarding,
    );

    expect(result.state, PostAuthRouteState.onboardingRequired);
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(result.requiresWalletSetup, isTrue);
  });

  test('a new wallet-scoped Google account starts the full introduction',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{
        'data': <String, dynamic>{
          'requiresWalletSetup': true,
          'isNewUser': true,
          'user': <String, dynamic>{'id': 'google-user-no-wallet'},
        },
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: null,
      userId: 'google-user-no-wallet',
      origin: AuthOrigin.googleOnboarding,
      requirements: ProtectedActionRequirements.wallet,
    );

    expect(result.state, PostAuthRouteState.onboardingRequired);
    expect(result.routeName, '/onboarding');
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(result.requirements, ProtectedActionRequirements.wallet);
  });

  test('standalone Google sign-in without a wallet is not asked for one',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{
        'data': <String, dynamic>{
          'requiresWalletSetup': true,
          'user': <String, dynamic>{'id': 'google-standalone-no-wallet'},
        },
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: null,
      userId: 'google-standalone-no-wallet',
      origin: AuthOrigin.google,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
  });

  test('standalone email sign-in without a wallet is not asked for one',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      requiresWalletSetup: true,
      walletAddress: null,
      userId: 'email-user-no-wallet',
      origin: AuthOrigin.emailPassword,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
  });

  test('a wallet-scoped email sign-in without a wallet routes to wallet setup',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      requiresWalletSetup: true,
      walletAddress: null,
      userId: 'email-user-no-wallet',
      origin: AuthOrigin.emailPassword,
      requirements: ProtectedActionRequirements.wallet,
    );

    expect(result.state, PostAuthRouteState.onboardingRequired);
    expect(result.onboardingStepId,
        AppConfig.web3Enabled ? 'walletSetup' : 'account');
  });

  test('wallet origin is never routed into wallet setup', () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{
        'data': <String, dynamic>{'requiresWalletSetup': true},
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      requiresWalletSetup: true,
      walletAddress: null,
      userId: 'wallet-user-1',
      origin: AuthOrigin.wallet,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
  });

  test('existing email user routes to requested redirect', () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      redirectRoute: '/wallet',
      redirectArguments: <String, Object>{'tab': 'security'},
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/wallet');
    expect(result.arguments, <String, Object>{'tab': 'security'});
  });

  test('existing user auth preserves an exact compact public entity route',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      redirectRoute: '/a/art-1',
      redirectArguments: const <String, Object>{'source': 'public-action'},
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/a/art-1');
    expect(
      result.arguments,
      const <String, Object>{'source': 'public-action'},
    );
  });

  test('restored session uses same ready route path', () async {
    final prefs = await SharedPreferences.getInstance();
    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: 'wallet-restored',
      userId: 'user-restored',
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
  });

  test('existing creator wallet user routes to main without dao review',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferenceKeys.hasCompletedOnboarding, false);

    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{
        'data': <String, dynamic>{
          'user': <String, dynamic>{'id': 'creator-1'},
        },
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: 'wallet-creator',
      userId: 'creator-1',
      heuristicNextStepId: 'verification',
      persona: 'creator',
      origin: AuthOrigin.wallet,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
    expect(result.onboardingStepId, isNull);
  });

  test('existing institution wallet user routes to main without dao review',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferenceKeys.hasCompletedOnboarding, false);

    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{
        'data': <String, dynamic>{
          'user': <String, dynamic>{'id': 'institution-1'},
        },
      },
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: 'wallet-institution',
      userId: 'institution-1',
      heuristicNextStepId: 'verification',
      persona: 'institution',
      origin: AuthOrigin.wallet,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
    expect(result.onboardingStepId, isNull);
  });

  test('a new creator wallet user is not sent to dao review by authentication',
      () async {
    final prefs = await SharedPreferences.getInstance();

    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{'isNewUser': true},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: 'wallet-new-creator',
      userId: 'new-creator',
      persona: 'creator',
      origin: AuthOrigin.wallet,
    );

    expect(result.state, PostAuthRouteState.onboardingRequired);
    expect(result.routeName, '/onboarding');
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(result.onboardingStepId, isNot('verification'));
  });

  test('an interrupted journey resumes only the capability it was scoped to',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const wallet = 'wallet-pending';
    final scope = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: wallet,
      userId: 'user-pending',
    );
    await OnboardingStateService.markAuthOnboardingPending(
      prefs: prefs,
      scopeKey: scope,
    );
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
      completedSteps: <String>{'account', 'role', 'profile'},
      deferredSteps: const <String>{},
      flowScopeKey: scope,
    );

    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: wallet,
      userId: 'user-pending',
      heuristicNextStepId: 'verification',
      persona: 'creator',
      origin: AuthOrigin.wallet,
    );

    // The account-only scope owes nothing past the account: a leftover DAO
    // review heuristic must not resurface as an unrequested step.
    expect(result.state, PostAuthRouteState.ready);
    expect(result.onboardingStepId, isNull);
  });

  test('pending onboarding for wallet A does not affect wallet B', () async {
    final prefs = await SharedPreferences.getInstance();
    final walletAScope = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: 'wallet-a',
      userId: 'user-a',
    );
    await OnboardingStateService.markAuthOnboardingPending(
      prefs: prefs,
      scopeKey: walletAScope,
    );

    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      walletAddress: 'wallet-b',
      userId: 'user-b',
      heuristicNextStepId: 'verification',
      persona: 'creator',
      origin: AuthOrigin.wallet,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
  });

  test('wallet login without scope ignores stale global pending onboarding',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.markAuthOnboardingPending(prefs: prefs);

    final result = await const AuthRedirectController().resolvePostAuthRedirect(
      prefs: prefs,
      payload: const <String, dynamic>{},
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: 'verification',
      persona: 'creator',
      origin: AuthOrigin.wallet,
    );

    expect(result.state, PostAuthRouteState.ready);
    expect(result.routeName, '/main');
  });

  test('clearing pending onboarding for wallet B leaves wallet A pending',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final walletAScope = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: 'wallet-a',
      userId: 'user-a',
    );
    final walletBScope = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: 'wallet-b',
      userId: 'user-b',
    );

    await OnboardingStateService.markAuthOnboardingPending(
      prefs: prefs,
      scopeKey: walletAScope,
    );
    await OnboardingStateService.markAuthOnboardingPending(
      prefs: prefs,
      scopeKey: walletBScope,
    );
    await OnboardingStateService.clearPendingAuthOnboarding(
      prefs: prefs,
      scopeKey: walletBScope,
    );

    expect(
      OnboardingStateService.hasPendingAuthOnboardingSync(
        prefs,
        scopeKey: walletAScope,
      ),
      isTrue,
    );
    expect(
      OnboardingStateService.hasPendingAuthOnboardingSync(
        prefs,
        scopeKey: walletBScope,
      ),
      isFalse,
    );
  });
}
