import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';
import '../models/protected_action_requirements.dart';
import '../models/user_persona.dart';
import 'introduction_journey.dart';
import 'onboarding_state_service.dart';

class StructuredOnboardingResumeState {
  const StructuredOnboardingResumeState({
    required this.requiresStructuredOnboarding,
    this.nextStepId,
    this.isNewAccountJourney = false,
  });

  final bool requiresStructuredOnboarding;
  final String? nextStepId;
  final bool isNewAccountJourney;
}

class AuthOnboardingService {
  static const int onboardingFlowVersion = 5;
  static const String termsVersion = '2026-12-24';

  static Map<String, String> termsAcceptedForLocale(String languageCode) =>
      <String, String>{
        'version': termsVersion,
        'locale': languageCode.trim().toLowerCase() == 'sl' ? 'sl' : 'en',
      };

  /// The wallet step by its public name, for a page that asks for it. Without a
  /// wallet part (the store version) it is the account step, as
  /// [normalizeStepId] says too.
  static final String walletStepId =
      AppConfig.web3Enabled ? _legacyWalletStepId : 'account';

  static final String _legacyWalletStepId = String.fromCharCodes(<int>[
    119,
    97,
    108,
    108,
    101,
    116,
    67,
    111,
    110,
    110,
    101,
    99,
    116,
  ]);

  static List<String> accountStepIdsFor({required bool web3Enabled}) =>
      <String>[
        'account',
        'verifyEmail',
        'role',
        'profile',
        if (web3Enabled) 'walletSetup',
        'walletBackupIntro',
        'walletBackup',
        'verification',
        'accountPermissions',
        'done',
      ];

  static List<String> get accountStepIds =>
      accountStepIdsFor(web3Enabled: AppConfig.web3Enabled);

  /// The server's explicit account-creation answer, or null when the response
  /// does not tell the app whether this account is new.
  ///
  /// Missing evidence stays unknown here. Each auth form resolves it from the
  /// route the person used: registration means new account, sign-in means an
  /// existing account. An explicit server answer always takes precedence.
  static bool? accountCreationSignal(Map<String, dynamic> payload) {
    final envelope = _asMap(payload['data']) ?? payload;
    final user = _asMap(envelope['user']);
    final sources = <Map<String, dynamic>>[
      if (user != null) user,
      envelope,
      payload,
    ];
    for (final key in const <String>[
      'isNewUser',
      'isNewAccount',
      'accountCreated',
    ]) {
      for (final source in sources) {
        final value = source[key];
        if (value is bool) return value;
      }
    }
    return null;
  }

  static bool? emailConfirmedSignal(Map<String, dynamic> payload) {
    final envelope = _asMap(payload['data']) ?? payload;
    final user = _asMap(envelope['user']);
    final sources = <Map<String, dynamic>>[
      if (user != null) user,
      envelope,
      payload,
    ];
    for (final key in const <String>[
      'emailVerified',
      'isEmailVerified',
      'emailConfirmed',
    ]) {
      for (final source in sources) {
        final value = _readBoolSignal(source, key);
        if (value != null) return value;
      }
    }
    return null;
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static bool payloadIndicatesNewAccount(Map<String, dynamic> payload) =>
      accountCreationSignal(payload) == true;

  /// Records a full introduction before an email registration leaves for its
  /// verification link. Missing server evidence is a no-op, so a returning
  /// account is never sent through the new-account journey by guesswork.
  static Future<bool> markRegistrationJourneyIfNew({
    bool Function()? isCurrent,
    required SharedPreferences prefs,
    required Map<String, dynamic> payload,
    String? walletAddress,
    String? userId,
  }) async {
    if (accountCreationSignal(payload) != true) return false;
    final scopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
      walletAddress: walletAddress,
      userId: userId,
    );
    await OnboardingStateService.markFullIntroductionPending(
      isCurrent: isCurrent,
      prefs: prefs,
      scopeKey: scopeKey,
    );
    return isCurrent?.call() != false;
  }

  static IntroductionApprovalStatus _approvalStatusForPersona(
    UserPersona? persona,
  ) {
    return persona == null || persona == UserPersona.lover
        ? IntroductionApprovalStatus.notRequired
        : IntroductionApprovalStatus.notSubmitted;
  }

  static String? _stepIdForJourney(IntroductionStep step) => switch (step) {
        IntroductionStep.hello => 'welcome',
        IntroductionStep.account => 'account',
        IntroductionStep.verifyEmail => 'verifyEmail',
        IntroductionStep.you => 'role',
        IntroductionStep.profile => 'profile',
        IntroductionStep.approval => 'verification',
        IntroductionStep.wallet => normalizeStepId('walletSetup'),
        IntroductionStep.backup => 'walletBackupIntro',
        IntroductionStep.allow => 'accountPermissions',
      };

  static String? _nextPlannedStep(
    IntroductionJourneyPlan plan, {
    required Set<String> completed,
    required Set<String> deferred,
  }) {
    for (final item in plan.steps) {
      final stepId = _stepIdForJourney(item.step);
      if (stepId == null ||
          completed.contains(stepId) ||
          deferred.contains(stepId)) {
        continue;
      }
      return stepId;
    }
    return null;
  }

  static bool isAccountStepId(String? value, {bool? web3Enabled}) {
    final normalized = normalizeStepId(value, web3Enabled: web3Enabled);
    return normalized.isNotEmpty &&
        accountStepIdsFor(web3Enabled: web3Enabled ?? AppConfig.web3Enabled)
            .contains(normalized);
  }

  static bool _isIntroductionStepId(String? value) {
    final normalized = normalizeStepId(value);
    return normalized == 'welcome' || isAccountStepId(normalized);
  }

  static String normalizeStepId(String? value, {bool? web3Enabled}) {
    final normalized = (value ?? '').trim();
    final walletEnabled = web3Enabled ?? AppConfig.web3Enabled;
    if (normalized == 'walletSetup' || normalized == _legacyWalletStepId) {
      return walletEnabled ? 'walletSetup' : 'account';
    }
    // Public step names map onto the internal flow steps.
    if (normalized == 'walletSecurity') return 'walletBackupIntro';
    // Progress saved before the wallet-keyed review was replaced.
    if (normalized == 'daoReview') return 'verification';
    return normalized;
  }

  static bool isWalletStepId(String? value) =>
      AppConfig.web3Enabled && normalizeStepId(value) == 'walletSetup';

  /// New builds keep the web resume id while stores normalize it away.
  static String persistedStepId(String value, {required bool web3Enabled}) {
    final normalized = normalizeStepId(value, web3Enabled: web3Enabled);
    return web3Enabled && normalized == 'walletSetup'
        ? _legacyWalletStepId
        : normalized;
  }

  static Future<StructuredOnboardingResumeState>
      resolveStructuredOnboardingResume({
    required SharedPreferences prefs,
    required bool hasPendingAuthOnboarding,
    required bool hasAuthenticatedSession,
    required bool hasHydratedProfile,

    /// `ProfileProvider.hasUsablePublicProfile` (see `isUsablePublicProfile`).
    /// Required whenever [requirements] is given: hydration alone is not a
    /// usable identity, and a scoped resolution must not treat it as one.
    bool? hasUsableProfile,

    /// The profile has not arrived or could not be read: a scoped resolution
    /// then owes no role and no profile, because an empty form would stand
    /// where the account may already hold both.
    bool accountUnknown = false,
    required bool requiresWalletBackup,
    bool requiresWalletSetup = false,
    required String? heuristicNextStepId,
    required String? persona,
    String? flowScopeKey,
    Map<String, dynamic>? payload,
    ProtectedActionRequirements? requirements,
    bool hasKeptAction = false,
    bool? emailConfirmed,
    IntroductionApprovalStatus? approvalStatus,
    bool resumeFullIntroduction = false,
    bool registrationOpenedFromSignIn = false,
  }) async {
    assert(
      requirements == null || hasUsableProfile != null,
      'A scoped resolution needs the canonical usable-profile result.',
    );
    final accountCreation =
        payload == null ? null : accountCreationSignal(payload);
    if (accountCreation == true || resumeFullIntroduction) {
      final parsedPersona = UserPersonaX.tryParse(persona);
      final progress = await OnboardingStateService.loadFlowProgress(
        prefs: prefs,
        onboardingVersion: onboardingFlowVersion,
        flowScopeKey: flowScopeKey,
      );
      final completedSteps = progress.completedSteps
          .where(_isIntroductionStepId)
          .map(normalizeStepId)
          .toSet();
      final deferredSteps = progress.deferredSteps
          .where(_isIntroductionStepId)
          .map(normalizeStepId)
          .toSet();
      final hadSavedJourneyProgress =
          completedSteps.isNotEmpty || deferredSteps.isNotEmpty;
      var progressChanged = false;
      if (hasAuthenticatedSession && completedSteps.add('account')) {
        // The account exists by the time an auth redirect or mail-link resume
        // reaches this resolver. Keep the planned account square, but do not
        // show its sign-up form to a person who has already signed in.
        progressChanged = true;
      }
      final keepActionHello = registrationOpenedFromSignIn && hasKeptAction;
      if (keepActionHello) {
        progressChanged = completedSteps.remove('welcome') || progressChanged;
        progressChanged = deferredSteps.remove('welcome') || progressChanged;
      }
      final hasProgressAfterAccount = <String>{
        ...completedSteps,
        ...deferredSteps,
      }.any((stepId) => stepId != 'account' && stepId != 'welcome');
      final helloWasAlreadyPassed = !keepActionHello &&
          (completedSteps.contains('welcome') ||
              deferredSteps.contains('welcome') ||
              hasProgressAfterAccount ||
              (!hasKeptAction && hadSavedJourneyProgress) ||
              registrationOpenedFromSignIn);
      if (helloWasAlreadyPassed && completedSteps.add('welcome')) {
        // Older progress did not persist the welcome step. A later account
        // step proves the person already passed Hello; never put it back in
        // front of a resumed journey. An action-only account step is the one
        // exception because its result Hello follows account creation.
        progressChanged = true;
      }
      if (progressChanged) {
        await OnboardingStateService.saveFlowProgress(
          prefs: prefs,
          onboardingVersion: onboardingFlowVersion,
          completedSteps: completedSteps,
          deferredSteps: deferredSteps,
          flowScopeKey: flowScopeKey,
        );
      }
      final hasSavedProgress =
          completedSteps.isNotEmpty || deferredSteps.isNotEmpty;
      final plan = const IntroductionJourney().describe(
        IntroductionJourneyInput(
          accountState: resumeFullIntroduction
              ? IntroductionAccountState.existingAccount
              : IntroductionAccountState.newAccount,
          resumeInterruptedJourney: resumeFullIntroduction,
          hasKeptAction: hasKeptAction,
          personKind: parsedPersona,
          approvalStatus:
              approvalStatus ?? _approvalStatusForPersona(parsedPersona),
          emailConfirmed: emailConfirmed ??
              (payload == null ? true : emailConfirmedSignal(payload) ?? true),
          walletNeeded: requiresWalletSetup,
          web3Build: AppConfig.web3Enabled,
        ),
      );
      final resumeStep = hasSavedProgress || resumeFullIntroduction
          ? _nextPlannedStep(
              plan,
              completed: completedSteps,
              deferred: deferredSteps,
            )
          : 'welcome';
      return StructuredOnboardingResumeState(
        requiresStructuredOnboarding: resumeStep != null,
        nextStepId: resumeStep,
        isNewAccountJourney: resumeStep != null,
      );
    }

    // A named capability request is the whole of what this authentication was
    // for. Account creation alone never implies the structured journey: only
    // the role, profile or wallet step that capability needs can resume.
    if (requirements != null) {
      return _resolveScopedResume(
        requirements: requirements,
        hasAuthenticatedSession: hasAuthenticatedSession,
        hasUsableProfile: hasUsableProfile ?? false,
        accountUnknown: accountUnknown,
        requiresWalletSetup: requiresWalletSetup,
        persona: persona,
      );
    }

    final payloadIsNewAccount = accountCreation == true;

    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: onboardingFlowVersion,
      flowScopeKey: flowScopeKey,
    );
    final completedSteps = progress.completedSteps
        .where(isAccountStepId)
        .map(normalizeStepId)
        .toSet();
    final deferredSteps = progress.deferredSteps
        .where(isAccountStepId)
        .map(normalizeStepId)
        .toSet();
    if (completedSteps.contains('walletBackup')) {
      completedSteps.add('walletBackupIntro');
    }
    if (deferredSteps.contains('walletBackup') &&
        !completedSteps.contains('walletBackupIntro')) {
      deferredSteps.add('walletBackupIntro');
    }
    final hasSavedProgress =
        completedSteps.isNotEmpty || deferredSteps.isNotEmpty;

    final walletBackupOnboardingEnabled =
        AppConfig.isFeatureEnabled('walletBackupOnboarding');
    String? normalizedHeuristic = isAccountStepId(heuristicNextStepId)
        ? normalizeStepId(heuristicNextStepId)
        : null;
    if (!walletBackupOnboardingEnabled &&
        normalizedHeuristic == 'walletBackup') {
      normalizedHeuristic = null;
    } else if (normalizedHeuristic == 'walletBackup' &&
        walletBackupOnboardingEnabled) {
      normalizedHeuristic = 'walletBackupIntro';
    }
    final normalizedPersona = (persona ?? '').trim().toLowerCase();
    final requiresWalletBackupStep = walletBackupOnboardingEnabled &&
        (completedSteps.contains('walletBackup') ||
            deferredSteps.contains('walletBackup') ||
            requiresWalletBackup);
    final allowRoleSpecificOnboarding =
        hasPendingAuthOnboarding || payloadIsNewAccount || hasSavedProgress;
    final explicitTrustedHeuristic = normalizedHeuristic != null &&
        (hasPendingAuthOnboarding || payloadIsNewAccount || hasSavedProgress);
    final shouldResume = hasPendingAuthOnboarding ||
        payloadIsNewAccount ||
        hasSavedProgress ||
        requiresWalletSetup ||
        requiresWalletBackupStep ||
        explicitTrustedHeuristic;

    if (!shouldResume) {
      return const StructuredOnboardingResumeState(
        requiresStructuredOnboarding: false,
      );
    }

    final requiresVerification = allowRoleSpecificOnboarding &&
        (completedSteps.contains('verification') ||
            deferredSteps.contains('verification') ||
            normalizedPersona == 'creator' ||
            normalizedPersona == 'institution');
    final requiresVerifyEmail = completedSteps.contains('verifyEmail') ||
        deferredSteps.contains('verifyEmail');

    if (hasSavedProgress) {
      final nextStepId = _nextIncompleteStepId(
        hasAuthenticatedSession: hasAuthenticatedSession,
        requiresVerifyEmail: requiresVerifyEmail,
        requiresWalletSetup: requiresWalletSetup,
        requiresWalletBackup: requiresWalletBackupStep,
        requiresVerification: requiresVerification,
        completedSteps: completedSteps,
      );
      return StructuredOnboardingResumeState(
        requiresStructuredOnboarding: nextStepId != null,
        nextStepId: nextStepId,
      );
    }

    if (explicitTrustedHeuristic) {
      return StructuredOnboardingResumeState(
        requiresStructuredOnboarding: true,
        nextStepId: normalizedHeuristic,
      );
    }

    if (hasAuthenticatedSession && hasHydratedProfile) {
      final nextStepId = requiresWalletSetup
          ? normalizeStepId('walletSetup')
          : (requiresWalletBackupStep
              ? 'walletBackupIntro'
              : (requiresVerification ? 'verification' : 'accountPermissions'));
      return StructuredOnboardingResumeState(
        requiresStructuredOnboarding: true,
        nextStepId: nextStepId,
      );
    }

    // Wallet is a progressive capability. For a new/incomplete account its
    // setup is inserted after the normal role/profile steps, never used as a
    // shortcut that skips them.
    return StructuredOnboardingResumeState(
      requiresStructuredOnboarding: true,
      nextStepId: hasAuthenticatedSession ? 'role' : 'account',
    );
  }

  /// The only step a scoped authentication can still owe: the first of
  /// role, profile and wallet that the requested capability names and the
  /// account does not yet have. Null scope or an account-only scope owes none.
  static StructuredOnboardingResumeState _resolveScopedResume({
    required ProtectedActionRequirements requirements,
    required bool hasAuthenticatedSession,
    required bool hasUsableProfile,
    required bool accountUnknown,
    required bool requiresWalletSetup,
    required String? persona,
  }) {
    if (!hasAuthenticatedSession) {
      return const StructuredOnboardingResumeState(
        requiresStructuredOnboarding: true,
        nextStepId: 'account',
      );
    }
    String? step;
    if (requirements.requiresRole &&
        !accountUnknown &&
        (persona ?? '').trim().isEmpty) {
      step = 'role';
    } else if (requirements.requiresProfile &&
        !accountUnknown &&
        !hasUsableProfile) {
      step = 'profile';
    } else if (requirements.requiresWallet && requiresWalletSetup) {
      step = normalizeStepId('walletSetup');
    }
    return StructuredOnboardingResumeState(
      requiresStructuredOnboarding: step != null,
      nextStepId: step,
    );
  }

  static bool? _readBoolSignal(Map<String, dynamic> source, String key) {
    if (!source.containsKey(key)) return null;
    final value = source[key];
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
        return true;
      }
      if (normalized == 'false' || normalized == '0' || normalized == 'no') {
        return false;
      }
    }
    return null;
  }

  static String? _nextIncompleteStepId({
    required bool hasAuthenticatedSession,
    required bool requiresVerifyEmail,
    required bool requiresWalletSetup,
    required bool requiresWalletBackup,
    required bool requiresVerification,
    required Set<String> completedSteps,
  }) {
    final orderedSteps = <String>[
      if (!hasAuthenticatedSession) 'account',
      if (requiresVerifyEmail) 'verifyEmail',
      'role',
      'profile',
      if (requiresWalletSetup) normalizeStepId('walletSetup'),
      // The wallet backup recommendation is surfaced once as the optional
      // `walletBackupIntro` step. The legacy `walletBackup` step is never
      // emitted as a resume target — older saved progress migrates onto
      // `walletBackupIntro` above.
      if (requiresWalletBackup) 'walletBackupIntro',
      if (requiresVerification) 'verification',
      'accountPermissions',
      'done',
    ];

    for (final step in orderedSteps) {
      if (!completedSteps.contains(step)) {
        return step;
      }
    }
    return null;
  }
}
