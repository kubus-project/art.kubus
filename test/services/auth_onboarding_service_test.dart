import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a step id saved before the verification rename still resolves', () {
    expect(AuthOnboardingService.normalizeStepId('daoReview'), 'verification');
    expect(AuthOnboardingService.isAccountStepId('daoReview'), isTrue);
    expect(
        AuthOnboardingService.normalizeStepId('verification'), 'verification');
  });

  test('terms acceptance has one version and a normalized app locale', () {
    expect(AuthOnboardingService.termsVersion, '2026-12-24');
    expect(
      AuthOnboardingService.termsAcceptedForLocale('sl'),
      const <String, String>{'version': '2026-12-24', 'locale': 'sl'},
    );
    expect(
      AuthOnboardingService.termsAcceptedForLocale('en'),
      const <String, String>{'version': '2026-12-24', 'locale': 'en'},
    );
  });

  group('server account-creation signal', () {
    test('distinguishes explicit new, explicit existing, and absent answers',
        () {
      expect(
        AuthOnboardingService.accountCreationSignal(
          const <String, dynamic>{
            'data': <String, dynamic>{'isNewUser': true},
          },
        ),
        isTrue,
      );
      expect(
        AuthOnboardingService.accountCreationSignal(
          const <String, dynamic>{
            'data': <String, dynamic>{'isNewUser': false},
          },
        ),
        isFalse,
      );
      expect(
        AuthOnboardingService.accountCreationSignal(
          const <String, dynamic>{'data': <String, dynamic>{}},
        ),
        isNull,
        reason: 'missing server evidence must not guess that an account is new',
      );
      expect(
        AuthOnboardingService.accountCreationSignal(
          const <String, dynamic>{
            'data': <String, dynamic>{'isNewUser': 'true'},
          },
        ),
        isNull,
        reason: 'account creation evidence must be a boolean field',
      );
      expect(
        AuthOnboardingService.accountCreationSignal(
          const <String, dynamic>{
            'data': <String, dynamic>{'needsOnboarding': true},
          },
        ),
        isNull,
        reason: 'a resume hint does not prove that the account was just made',
      );
    });

    test('email registration persists new-account journey before mail link',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final marked = await AuthOnboardingService.markRegistrationJourneyIfNew(
        prefs: prefs,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{
            'user': <String, dynamic>{'id': 'new-user', 'isNewUser': true},
          },
        },
        userId: 'new-user',
      );

      expect(marked, isTrue);
      expect(
        OnboardingStateService.isFullIntroductionPendingSync(
          prefs,
          scopeKey: 'user:new-user',
        ),
        isTrue,
      );
    });

    test('email registration with no creation signal is not guessed new',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final marked = await AuthOnboardingService.markRegistrationJourneyIfNew(
        prefs: prefs,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{'needsOnboarding': true},
        },
        userId: 'existing-user',
      );

      expect(marked, isFalse);
      expect(
        OnboardingStateService.isFullIntroductionPendingSync(
          prefs,
          scopeKey: 'user:existing-user',
        ),
        isFalse,
      );
    });

    test('new account overrides an account-only action scope', () async {
      final prefs = await SharedPreferences.getInstance();
      final state =
          await AuthOnboardingService.resolveStructuredOnboardingResume(
        prefs: prefs,
        hasPendingAuthOnboarding: false,
        hasAuthenticatedSession: true,
        hasHydratedProfile: true,
        hasUsableProfile: true,
        requiresWalletBackup: false,
        heuristicNextStepId: null,
        persona: null,
        payload: const <String, dynamic>{
          'data': <String, dynamic>{'isNewUser': true},
        },
        requirements: ProtectedActionRequirements.accountOnly,
        hasKeptAction: true,
      );

      expect(state.isNewAccountJourney, isTrue);
      expect(state.requiresStructuredOnboarding, isTrue);
      expect(state.nextStepId, 'welcome');
    });

    test('missing server account signal keeps the existing-account path',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final state =
          await AuthOnboardingService.resolveStructuredOnboardingResume(
        prefs: prefs,
        hasPendingAuthOnboarding: false,
        hasAuthenticatedSession: true,
        hasHydratedProfile: true,
        hasUsableProfile: true,
        requiresWalletBackup: false,
        heuristicNextStepId: null,
        persona: 'creator',
        payload: const <String, dynamic>{'data': <String, dynamic>{}},
        requirements: ProtectedActionRequirements.accountOnly,
        hasKeptAction: true,
      );

      expect(state.isNewAccountJourney, isFalse);
      expect(state.requiresStructuredOnboarding, isFalse);
      expect(state.nextStepId, isNull);
    });

    test(
        'confirmed mail link resumes the full journey without reopening signup',
        () async {
      const scope = 'user:mail-link-user';
      final prefs = await SharedPreferences.getInstance();
      await OnboardingStateService.markFullIntroductionPending(
        prefs: prefs,
        scopeKey: scope,
      );

      final state =
          await AuthOnboardingService.resolveStructuredOnboardingResume(
        prefs: prefs,
        hasPendingAuthOnboarding: true,
        hasAuthenticatedSession: true,
        hasHydratedProfile: true,
        hasUsableProfile: true,
        requiresWalletBackup: false,
        heuristicNextStepId: null,
        persona: null,
        flowScopeKey: scope,
        requirements: ProtectedActionRequirements.accountOnly,
        resumeFullIntroduction: true,
        emailConfirmed: true,
      );

      expect(state.isNewAccountJourney, isTrue);
      expect(state.nextStepId, 'welcome');
      final progress = await OnboardingStateService.loadFlowProgress(
        prefs: prefs,
        onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
        flowScopeKey: scope,
      );
      expect(progress.completedSteps, contains('account'));
    });

    test('restart resumes the remaining full journey after a deferred step',
        () async {
      const scope = 'user:restart-middle-user';
      final prefs = await SharedPreferences.getInstance();
      await OnboardingStateService.markFullIntroductionPending(
        prefs: prefs,
        scopeKey: scope,
      );
      await OnboardingStateService.saveFlowProgress(
        prefs: prefs,
        onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
        completedSteps: <String>{'account', 'role'},
        deferredSteps: <String>{'profile'},
        flowScopeKey: scope,
      );

      final state =
          await AuthOnboardingService.resolveStructuredOnboardingResume(
        prefs: prefs,
        hasPendingAuthOnboarding: true,
        hasAuthenticatedSession: true,
        hasHydratedProfile: true,
        hasUsableProfile: true,
        requiresWalletBackup: false,
        heuristicNextStepId: null,
        persona: null,
        flowScopeKey: scope,
        resumeFullIntroduction: true,
        emailConfirmed: true,
      );

      expect(state.requiresStructuredOnboarding, isTrue);
      expect(state.isNewAccountJourney, isTrue);
      expect(state.nextStepId, 'accountPermissions');
    });
  });

  test('email confirmation signal is explicit and tri-state', () {
    expect(
      AuthOnboardingService.emailConfirmedSignal(
        const <String, dynamic>{
          'data': <String, dynamic>{'emailVerified': false}
        },
      ),
      isFalse,
    );
    expect(
      AuthOnboardingService.emailConfirmedSignal(
        const <String, dynamic>{
          'data': <String, dynamic>{'emailVerified': true}
        },
      ),
      isTrue,
    );
    expect(
      AuthOnboardingService.emailConfirmedSignal(
        const <String, dynamic>{'data': <String, dynamic>{}},
      ),
      isNull,
    );
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  const testScope = 'wallet:test-wallet-1';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<SharedPreferences> seedProgress({
    required Set<String> completedSteps,
    Set<String> deferredSteps = const <String>{},
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
      completedSteps: completedSteps,
      deferredSteps: deferredSteps,
      flowScopeKey: testScope,
    );
    return prefs;
  }

  test('new authenticated accounts start at Hello before role selection',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: false,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: null,
      flowScopeKey: testScope,
      payload: const <String, dynamic>{
        'data': <String, dynamic>{'isNewUser': true},
      },
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.isNewAccountJourney, isTrue);
    expect(state.nextStepId, 'welcome');
    final saved = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
      flowScopeKey: testScope,
    );
    expect(saved.completedSteps, contains('account'));
  });

  test(
      'resumes creator onboarding at the verification step after role and profile',
      () async {
    final prefs = await seedProgress(
      completedSteps: <String>{'account', 'role', 'profile'},
    );
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'creator',
      flowScopeKey: testScope,
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.nextStepId, 'verification');
  });

  test('resumes lover onboarding at account permissions after profile',
      () async {
    final prefs = await seedProgress(
      completedSteps: <String>{'account', 'role', 'profile'},
    );
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'lover',
      flowScopeKey: testScope,
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.nextStepId, 'accountPermissions');
  });

  test('does not require resume when account flow is already complete',
      () async {
    final prefs = await seedProgress(
      completedSteps: AuthOnboardingService.accountStepIds.toSet(),
    );
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'creator',
      flowScopeKey: testScope,
    );

    expect(state.requiresStructuredOnboarding, isFalse);
    expect(state.nextStepId, isNull);
  });

  test('resumes at wallet backup intro when backup is still required',
      () async {
    final prefs = await seedProgress(
      completedSteps: <String>{'account', 'role', 'profile'},
    );
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: true,
      heuristicNextStepId: null,
      persona: 'lover',
      flowScopeKey: testScope,
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.nextStepId, 'walletBackupIntro');
  });

  test(
      'legacy wallet backup progress also satisfies wallet backup intro on resume',
      () async {
    final prefs = await seedProgress(
      completedSteps: <String>{'account', 'role', 'profile', 'walletBackup'},
    );
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: true,
      heuristicNextStepId: null,
      persona: 'lover',
      flowScopeKey: testScope,
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.nextStepId, 'accountPermissions');
  });

  // Regression tests for email verification → sign-in → onboarding resume flow

  test(
      'REGRESSION: resumes onboarding when global onboarding incomplete and saved progress exists',
      () async {
    // Simulate: user started onboarding, didn't complete it, now has valid session.
    final prefs = await seedProgress(
      completedSteps: <String>{'account', 'role'},
    );
    // Global onboarding is incomplete
    await prefs.setBool(PreferenceKeys.hasCompletedOnboarding, false);

    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'lover',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{}, // No "new user" flag
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.nextStepId, 'profile');
  });

  test(
      'existing hydrated users do not resume from missing global onboarding alone',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferenceKeys.hasCompletedOnboarding, false);

    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'lover',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{}, // Backend doesn't flag as new
    );

    expect(state.requiresStructuredOnboarding, isFalse);
    expect(state.nextStepId, isNull);
  });

  test(
      'REGRESSION: does not resume when global onboarding complete and no pending flags',
      () async {
    // Simulate: returning user with completed onboarding
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferenceKeys.hasCompletedOnboarding, true);

    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'lover',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{},
    );

    expect(state.requiresStructuredOnboarding, isFalse);
    expect(state.nextStepId, isNull);
  });

  test('ignores daoReview heuristic for existing login without pending scope',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferenceKeys.hasCompletedOnboarding, false);

    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: 'verification',
      persona: 'creator',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{},
    );

    expect(state.requiresStructuredOnboarding, isFalse);
    expect(state.nextStepId, isNull);
  });

  test('existing creator wallet profile does not default to dao review',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'creator',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{},
    );

    expect(state.requiresStructuredOnboarding, isFalse);
    expect(state.nextStepId, isNull);
  });

  test('new creator account starts the full journey at Hello', () async {
    final prefs = await SharedPreferences.getInstance();
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'creator',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{'isNewUser': true},
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.isNewAccountJourney, isTrue);
    expect(state.nextStepId, 'welcome');
  });

  test(
      'account made from sign-in continues after Hello unless an action needs its second Hello',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final payload = const <String, dynamic>{
      'data': <String, dynamic>{'isNewUser': true},
    };

    final withoutAction =
        await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: null,
      flowScopeKey: 'user:sign-in-created-account',
      payload: payload,
      registrationOpenedFromSignIn: true,
    );
    expect(withoutAction.nextStepId, 'role',
        reason:
            'a signed-in person must not see Hello account-creation choices');

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final actionPrefs = await SharedPreferences.getInstance();
    final withAction =
        await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: actionPrefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: null,
      flowScopeKey: 'user:sign-in-created-account-action',
      payload: payload,
      registrationOpenedFromSignIn: true,
      hasKeptAction: true,
    );
    expect(withAction.nextStepId, 'welcome',
        reason: 'the action-result Hello still precedes You');
  });

  test('a new email action with an unconfirmed address keeps the journey',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: null,
      payload: const <String, dynamic>{
        'data': <String, dynamic>{'isNewUser': true},
      },
      requirements: ProtectedActionRequirements.accountOnly,
      hasKeptAction: true,
      emailConfirmed: false,
    );

    expect(state.isNewAccountJourney, isTrue);
    expect(state.nextStepId, 'verifyEmail');
  });

  test('a new-account server signal does not restart a completed journey',
      () async {
    final prefs = await seedProgress(
      completedSteps: AuthOnboardingService.accountStepIds.toSet(),
    );
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: false,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: 'creator',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{
        'data': <String, dynamic>{'isNewUser': true},
      },
    );

    expect(state.requiresStructuredOnboarding, isFalse);
    expect(state.isNewAccountJourney, isFalse);
  });

  test('restart after account creation resumes at the action Hello', () async {
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.markFullIntroductionPending(
      prefs: prefs,
      scopeKey: testScope,
    );
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
      completedSteps: <String>{'account'},
      deferredSteps: const <String>{},
      flowScopeKey: testScope,
    );

    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      hasUsableProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: null,
      persona: null,
      flowScopeKey: testScope,
      requirements: ProtectedActionRequirements.accountOnly,
      hasKeptAction: true,
      resumeFullIntroduction: true,
    );

    expect(state.isNewAccountJourney, isTrue);
    expect(state.nextStepId, 'welcome');
  });

  test('pending verification scope still resumes verification', () async {
    final prefs = await seedProgress(
      completedSteps: <String>{'account', 'role', 'profile'},
    );
    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletBackup: false,
      heuristicNextStepId: 'verification',
      persona: 'institution',
      flowScopeKey: testScope,
      payload: const <String, dynamic>{},
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.nextStepId, 'verification');
  });

  test('maps public walletSetup/walletSecurity ids onto internal steps',
      () async {
    final prefs = await SharedPreferences.getInstance();

    expect(
      AuthOnboardingService.normalizeStepId('walletSetup'),
      AppConfig.web3Enabled ? 'walletSetup' : 'account',
    );
    expect(
      AuthOnboardingService.normalizeStepId('walletSecurity'),
      'walletBackupIntro',
    );
    expect(AuthOnboardingService.isAccountStepId('walletSetup'), isTrue);
    expect(AuthOnboardingService.isAccountStepId('walletSecurity'), isTrue);

    final state = await AuthOnboardingService.resolveStructuredOnboardingResume(
      prefs: prefs,
      hasPendingAuthOnboarding: true,
      hasAuthenticatedSession: true,
      hasHydratedProfile: true,
      requiresWalletSetup: true,
      requiresWalletBackup: false,
      heuristicNextStepId: 'walletSetup',
      persona: 'lover',
      flowScopeKey: testScope,
    );

    expect(state.requiresStructuredOnboarding, isTrue);
    expect(state.nextStepId, AppConfig.web3Enabled ? 'walletSetup' : 'account');
  });
}
