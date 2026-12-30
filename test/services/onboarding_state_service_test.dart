import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Observe the write boundary used by the migration.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _RejectOnePreferenceWriteStore extends InMemorySharedPreferencesStore {
  _RejectOnePreferenceWriteStore(this.rejectedKey) : super.empty();

  String rejectedKey;
  final List<String> writes = <String>[];

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    writes.add(key);
    if (key == rejectedKey) return Future<bool>.value(false);
    return super.setValue(valueType, key, value);
  }
}

class _RefuseOnePreferenceRemoveStore extends InMemorySharedPreferencesStore {
  _RefuseOnePreferenceRemoveStore(this.refusedKey) : super.empty();

  final String refusedKey;
  bool refused = false;
  final List<String> removals = <String>[];

  @override
  Future<bool> remove(String key) {
    removals.add(key);
    if (key == refusedKey && !refused) {
      refused = true;
      return Future<bool>.value(false);
    }
    return super.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const int testVersion = 5;
  const String testScopeKey = 'wallet:test-wallet-1';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('full introduction marker is scoped and clears on completion', () async {
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.saveCapabilityScope('accountOnly',
        prefs: prefs);

    await OnboardingStateService.markFullIntroductionPending(
      prefs: prefs,
      scopeKey: testScopeKey,
    );

    expect(
      OnboardingStateService.isFullIntroductionPendingSync(
        prefs,
        scopeKey: testScopeKey,
      ),
      isTrue,
    );
    expect(
      OnboardingStateService.isFullIntroductionPendingSync(
        prefs,
        scopeKey: 'user:other-account',
      ),
      isFalse,
      reason: 'one account must not inherit another account journey',
    );
    expect(
      OnboardingStateService.isFullIntroductionPendingSync(prefs),
      isFalse,
      reason: 'missing identity must not inherit any scoped journey',
    );
    expect(OnboardingStateService.capabilityScopeSync(prefs), isNull);

    await OnboardingStateService.markCompleted(
      prefs: prefs,
      authOnboardingScopeKey: testScopeKey,
    );

    expect(
      OnboardingStateService.isFullIntroductionPendingSync(
        prefs,
        scopeKey: testScopeKey,
      ),
      isFalse,
    );
  });

  test('legacy unscoped introduction migrates only to its stored account',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const owner = 'legacy-introduction-owner';
    const profileKey = OnboardingStateService.profileDraftKey;
    const personaKey = OnboardingStateService.personaDraftKey;
    await prefs.setString('user_id', owner);
    await prefs.setBool(PreferenceKeys.pendingAuthOnboarding, true);
    await prefs.setString(
      profileKey,
      '{"displayName":"Saved before account scoping"}',
    );
    await prefs.setString(personaKey, 'lover');

    AccountIdentity.setAccountKey(owner);
    try {
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:$owner',
        priorStoredAccountScopeKey: prefs.getString('user_id'),
      );

      final ownerProfileKey = AccountIdentity.scopedKey(
        profileKey,
        accountKey: owner,
      )!;
      final ownerPersonaKey = AccountIdentity.scopedKey(
        personaKey,
        accountKey: owner,
      )!;
      expect(prefs.containsKey(profileKey), isFalse);
      expect(prefs.getString(ownerProfileKey),
          '{"displayName":"Saved before account scoping"}');
      expect(prefs.getString(ownerPersonaKey), 'lover');

      AccountIdentity.setAccountKey('legacy-introduction-other-account');
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:legacy-introduction-other-account',
        priorStoredAccountScopeKey: prefs.getString('user_id'),
      );
      expect(
        prefs.containsKey(
          AccountIdentity.scopedKey(
            profileKey,
            accountKey: 'legacy-introduction-other-account',
          )!,
        ),
        isFalse,
      );
    } finally {
      AccountIdentity.resetForTesting();
    }
  });

  test(
      'account-owned legacy drafts never become guest drafts for a new account',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const ownerA = 'legacy-draft-owner-a';
    const accountB = 'legacy-draft-account-b';
    const profileKey = OnboardingStateService.profileDraftKey;
    const personaKey = OnboardingStateService.personaDraftKey;
    const artistKey = OnboardingStateService.artistFormDraftKey;
    await prefs.setString('user_id', ownerA);
    await prefs.setString(
      OnboardingStateService.verificationEmailDraftKey,
      'owner-a@example.test',
    );
    await prefs.setBool(
      OnboardingStateService.pendingEmailVerificationKey,
      true,
    );
    await prefs.setString(profileKey, '{"displayName":"A private draft"}');
    await prefs.setString(personaKey, 'maker');
    await prefs.setString(artistKey, '{"practice":"A private form"}');

    AccountIdentity.setAccountKey(ownerA);
    try {
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:$ownerA',
        signedInEmail: 'owner-a@example.test',
        priorStoredAccountScopeKey: ownerA,
      );

      for (final key in <String>[profileKey, personaKey, artistKey]) {
        expect(
          prefs.containsKey(
            AccountIdentity.scopedKey(
              key,
              accountKey: OnboardingStateService.guestDraftScopeKey,
            )!,
          ),
          isFalse,
          reason: 'account A owned $key, so a new account cannot adopt it',
        );
      }

      AccountIdentity.resetForTesting();
      AccountIdentity.setAccountKey(accountB);
      await prefs.setString('user_id', accountB);
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:$accountB',
        signedInEmail: 'owner-b@example.test',
        priorStoredAccountScopeKey: accountB,
      );
      expect(
        await OnboardingStateService.adoptRegistrationDraft(
          prefs: prefs,
          accountKey: accountB,
          signedInEmail: 'owner-b@example.test',
          isCurrent: () => true,
        ),
        isFalse,
      );
      expect(
        prefs.getString(
          AccountIdentity.scopedKey(profileKey, accountKey: accountB)!,
        ),
        isNull,
      );
    } finally {
      AccountIdentity.resetForTesting();
    }
  });

  test('new registration retires only its predecessor and expired drafts',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.utc(2026, 12, 26);
    Future<String> create(DateTime started) async {
      final key = OnboardingStateService.registrationKey(now: started);
      await OnboardingStateService.saveRegistrationDraft(prefs, key, {
        OnboardingStateService.verificationEmailDraftKey:
            'fixture@example.test',
        OnboardingStateService.pendingAccountCreationForVerificationKey: true,
        OnboardingStateService.profileDraftKey: '{"username":"private"}',
      });
      return key;
    }

    final expired = await create(now.subtract(const Duration(days: 7)));
    final otherTab = await create(now);
    final previous = await create(now);
    await OnboardingStateService.pruneRegistrationDrafts(prefs,
        previous: previous, now: now);
    expect(prefs.containsKey(expired), isFalse);
    expect(prefs.containsKey(previous), isFalse);
    expect(prefs.containsKey(otherTab), isTrue);
    expect(
        await OnboardingStateService.adoptRegistrationDraft(
            prefs: prefs,
            accountKey: 'wrong',
            signedInEmail: 'other@example.test',
            attemptKey: otherTab,
            isCurrent: () => true,
            now: now),
        isFalse);
    expect(prefs.containsKey('onboarding_profile_draft_v3.wrong'), isFalse);
  });

  test('a remembered registration is known by its address until it is done',
      () async {
    final prefs = await SharedPreferences.getInstance();
    String? pending(String address) =>
        OnboardingStateService.pendingVerificationEmailSync(prefs,
            accountKey: 'acc-1', signedInEmail: address);

    await OnboardingStateService.rememberRegistrationAddress(
        ' Person@Example.test ');
    // Asked again after a first mail that never came.
    await OnboardingStateService.rememberRegistrationAddress(
        'person@example.test');

    expect(pending('person@example.test'), 'person@example.test');
    expect(pending('other@example.test'), isNull);
    expect(
      OnboardingStateService.pendingVerificationEmailSync(prefs),
      isNull,
      reason: 'a guest is not held up by it',
    );

    await OnboardingStateService.forgetRegistrationAddress(
        'Person@example.test');
    expect(pending('person@example.test'), isNull);
    expect(prefs.getKeys(), isEmpty);
  });

  test('a draft explicitly kept for sign-in does not count as registration',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const email = 'person@example.test';
    final emailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final creationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    await prefs.setString(emailKey, email);
    await prefs.setBool(creationKey, false);

    expect(
      OnboardingStateService.pendingVerificationEmailSync(prefs),
      isNull,
      reason: 'the address was saved by a pending sign-in, not registration',
    );

    await prefs.remove(creationKey);
    expect(
      OnboardingStateService.pendingVerificationEmailSync(prefs),
      email,
      reason: 'an older draft without the marker keeps its prior behavior',
    );
  });

  test('an unscoped sign-in-only marker also prevents automatic continuation',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const email = 'legacy-sign-in@example.test';
    await prefs.setString(
      OnboardingStateService.verificationEmailDraftKey,
      email,
    );
    await prefs.setBool(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      false,
    );

    expect(OnboardingStateService.pendingVerificationEmailSync(prefs), isNull);

    await prefs.remove(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
    );
    expect(
      OnboardingStateService.pendingVerificationEmailSync(prefs),
      email,
      reason: 'an unmarked legacy registration keeps the old behavior',
    );
  });

  test('email-only account migration carries sign-in intent before address',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const account = 'legacy-sign-in-owner';
    const email = 'legacy-sign-in@example.test';
    final accountEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: account,
    )!;
    final accountCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: account,
    )!;
    await prefs.setString(
        OnboardingStateService.verificationEmailDraftKey, email);
    await prefs.setBool(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      false,
    );

    AccountIdentity.setAccountKey(account);
    try {
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:$account',
        signedInEmail: email,
      );

      expect(prefs.getBool(accountCreationKey), isFalse);
      expect(prefs.getString(accountEmailKey), email);
      expect(
        OnboardingStateService.pendingVerificationEmailSync(
          prefs,
          accountKey: account,
          signedInEmail: email,
        ),
        isNull,
      );
      expect(
        prefs.containsKey(
          OnboardingStateService.pendingAccountCreationForVerificationKey,
        ),
        isFalse,
      );
      expect(
        prefs.containsKey(OnboardingStateService.verificationEmailDraftKey),
        isFalse,
      );
    } finally {
      AccountIdentity.resetForTesting();
    }
  });

  test('email-only account migration preserves an unmarked registration',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const account = 'legacy-registration-owner';
    const email = 'legacy-registration@example.test';
    final accountEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: account,
    )!;
    final accountCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: account,
    )!;
    await prefs.setString(
      OnboardingStateService.verificationEmailDraftKey,
      email,
    );

    AccountIdentity.setAccountKey(account);
    try {
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:$account',
        signedInEmail: email,
      );

      expect(prefs.getString(accountEmailKey), email);
      expect(prefs.containsKey(accountCreationKey), isFalse);
      expect(
        OnboardingStateService.pendingVerificationEmailSync(
          prefs,
          accountKey: account,
          signedInEmail: email,
        ),
        email,
      );
    } finally {
      AccountIdentity.resetForTesting();
    }
  });

  test('guest migration leaves a different waiting address unmarked', () async {
    final prefs = await SharedPreferences.getInstance();
    const legacyEmail = 'legacy-sign-in@example.test';
    const guestEmail = 'guest-registration@example.test';
    final guestEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final guestCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    await prefs.setString(
      OnboardingStateService.verificationEmailDraftKey,
      legacyEmail,
    );
    await prefs.setBool(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      false,
    );
    await prefs.setString(guestEmailKey, guestEmail);

    await OnboardingStateService.migrateLegacyIntroductionDrafts(
      prefs: prefs,
      scopeKey: null,
    );
    await OnboardingStateService.migrateLegacyIntroductionDrafts(
      prefs: prefs,
      scopeKey: null,
    );
    await prefs.reload();

    expect(
      prefs.getString(OnboardingStateService.verificationEmailDraftKey),
      legacyEmail,
    );
    expect(
      prefs.getBool(
        OnboardingStateService.pendingAccountCreationForVerificationKey,
      ),
      isFalse,
    );
    expect(prefs.getString(guestEmailKey), guestEmail);
    expect(prefs.getBool(guestCreationKey), isNull);
    expect(
      OnboardingStateService.pendingVerificationEmailSync(
        prefs,
        accountKey: 'guest-registration-owner',
        signedInEmail: guestEmail,
      ),
      guestEmail,
    );
  });

  test('guest sign-in intent stays with its address until account copy lands',
      () async {
    const account = 'guest-adoption-account';
    const email = 'guest-sign-in@example.test';
    final guestEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final guestCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final accountEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: account,
    )!;
    final accountCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: account,
    )!;
    final store = _RejectOnePreferenceWriteStore('flutter.$accountCreationKey');
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(guestEmailKey, email);
    await prefs.setBool(guestCreationKey, false);
    store.writes.clear();

    expect(
      await OnboardingStateService.adoptGuestVerificationDraftIfMatches(
        prefs: prefs,
        accountKey: account,
        signedInEmail: email,
      ),
      isFalse,
    );
    expect(store.writes, <String>['flutter.$accountCreationKey']);
    expect(prefs.getBool(accountCreationKey), isNull,
        reason:
            'the failed copy reloads preferences instead of trusting cache');
    expect(prefs.getString(accountEmailKey), isNull);

    store.rejectedKey = '';
    store.writes.clear();
    expect(
      await OnboardingStateService.adoptGuestVerificationDraftIfMatches(
        prefs: prefs,
        accountKey: account,
        signedInEmail: email,
      ),
      isTrue,
    );
    expect(
      store.writes,
      <String>['flutter.$accountCreationKey', 'flutter.$accountEmailKey'],
    );
    await prefs.reload();
    expect(prefs.getBool(accountCreationKey), isFalse);
    expect(prefs.getString(accountEmailKey), email);
    expect(prefs.containsKey(guestCreationKey), isFalse);
    expect(prefs.containsKey(guestEmailKey), isFalse);
    expect(
      OnboardingStateService.pendingVerificationEmailSync(
        prefs,
        accountKey: account,
        signedInEmail: email,
      ),
      isNull,
    );
  });

  test('legacy account migration retries a refused intent without reload',
      () async {
    const account = 'legacy-refused-intent-account';
    const email = 'legacy-refused-intent@example.test';
    final sourceEmailKey = OnboardingStateService.verificationEmailDraftKey;
    final sourceIntentKey =
        OnboardingStateService.pendingAccountCreationForVerificationKey;
    final accountEmailKey =
        AccountIdentity.scopedKey(sourceEmailKey, accountKey: account)!;
    final accountIntentKey =
        AccountIdentity.scopedKey(sourceIntentKey, accountKey: account)!;
    final store = _RejectOnePreferenceWriteStore('flutter.$accountIntentKey');
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(sourceEmailKey, email);
    await prefs.setBool(sourceIntentKey, false);

    AccountIdentity.setAccountKey(account);
    try {
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:$account',
        signedInEmail: email,
      );
      expect(prefs.getBool(accountIntentKey), isNull);
      expect(prefs.getString(accountEmailKey), isNull);
      expect(prefs.getBool(sourceIntentKey), isFalse);
      expect(prefs.getString(sourceEmailKey), email);

      store.rejectedKey = '';
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: 'user:$account',
        signedInEmail: email,
      );
      await prefs.reload();

      expect(prefs.getBool(accountIntentKey), isFalse);
      expect(prefs.getString(accountEmailKey), email);
      expect(prefs.containsKey(sourceIntentKey), isFalse);
      expect(prefs.containsKey(sourceEmailKey), isFalse);
      expect(
        OnboardingStateService.pendingVerificationEmailSync(
          prefs,
          accountKey: account,
          signedInEmail: email,
        ),
        isNull,
      );
    } finally {
      AccountIdentity.resetForTesting();
    }
  });

  test('guest move confirms source address removal before source intent',
      () async {
    const account = 'guest-removal-order-account';
    const email = 'guest-removal-order@example.test';
    final guestEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final guestIntentKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final store = _RefuseOnePreferenceRemoveStore('flutter.$guestEmailKey');
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(guestIntentKey, false);
    await prefs.setString(guestEmailKey, email);

    expect(
      await OnboardingStateService.adoptGuestVerificationDraftIfMatches(
        prefs: prefs,
        accountKey: account,
        signedInEmail: email,
      ),
      isFalse,
    );
    expect(store.removals, <String>['flutter.$guestEmailKey']);
    await prefs.reload();
    expect(prefs.getString(guestEmailKey), email);
    expect(prefs.getBool(guestIntentKey), isFalse);

    expect(
      await OnboardingStateService.adoptGuestVerificationDraftIfMatches(
        prefs: prefs,
        accountKey: account,
        signedInEmail: email,
      ),
      isTrue,
    );
    await prefs.reload();
    expect(prefs.containsKey(guestEmailKey), isFalse);
    expect(prefs.containsKey(guestIntentKey), isFalse);
  });

  test('a failed spent-draft removal cannot fail a confirmed sign-in',
      () async {
    var attempted = false;
    await OnboardingStateService.forgetRegistrationAddressBestEffort(
      'person@example.test',
      forget: (_) async {
        attempted = true;
        throw StateError('preferences unavailable');
      },
    );

    expect(attempted, isTrue);
  });

  test('a form kept for the same address is neither doubled nor forgotten',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final key = OnboardingStateService.registrationKey();
    await OnboardingStateService.saveRegistrationDraft(prefs, key, {
      OnboardingStateService.verificationEmailDraftKey: 'person@example.test',
      OnboardingStateService.pendingAccountCreationForVerificationKey: true,
    });

    await OnboardingStateService.rememberRegistrationAddress(
        'person@example.test');
    await OnboardingStateService.forgetRegistrationAddress(
        'person@example.test');

    expect(prefs.getKeys(), {key});
    expect(
      OnboardingStateService.pendingVerificationEmailSync(prefs,
          accountKey: 'acc-1', signedInEmail: 'person@example.test'),
      'person@example.test',
    );
  });

  test('an interrupted introduction offer is claimed once for its account',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const ownerScope = 'user:interrupted-owner';
    await OnboardingStateService.markFullIntroductionPending(
      prefs: prefs,
      scopeKey: ownerScope,
    );

    expect(
      await OnboardingStateService.claimFullIntroductionOfferOnce(
        prefs: prefs,
        scopeKey: ownerScope,
      ),
      isTrue,
    );
    expect(
      await OnboardingStateService.claimFullIntroductionOfferOnce(
        prefs: prefs,
        scopeKey: ownerScope,
      ),
      isFalse,
      reason: 'a dismissed offer must not be forced on a later start',
    );
    expect(
      await OnboardingStateService.claimFullIntroductionOfferOnce(
        prefs: prefs,
        scopeKey: 'user:another-account',
      ),
      isFalse,
      reason: 'an account cannot inherit another account\'s offer',
    );
  });

  test('loads scoped progress when it exists for the version', () async {
    final prefs = await SharedPreferences.getInstance();
    final completedSteps = <String>{'account', 'role'};
    final deferredSteps = <String>{'profile'};

    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: completedSteps,
      deferredSteps: deferredSteps,
      flowScopeKey: testScopeKey,
    );

    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );

    expect(progress.completedSteps, equals(completedSteps));
    expect(progress.deferredSteps, equals(deferredSteps));
  });

  test('returns empty progress when version mismatch', () async {
    final prefs = await SharedPreferences.getInstance();
    final completedSteps = <String>{'account', 'role'};

    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: completedSteps,
      deferredSteps: const <String>{},
      flowScopeKey: testScopeKey,
    );

    // Try to load with different version
    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion + 1,
      flowScopeKey: testScopeKey,
    );

    expect(progress.completedSteps, isEmpty);
    expect(progress.deferredSteps, isEmpty);
    expect(progress.lastSeenVersion, equals(testVersion + 1));
  });

  // Regression tests for progress migration

  test(
      'REGRESSION: migrates unscoped progress to scoped keys when scoped is empty',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final unsccopedCompletedSteps = <String>{'account', 'role'};
    final unscopedDeferredSteps = <String>{'profile'};

    // Save unscoped progress first (simulating initial registration)
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: unsccopedCompletedSteps,
      deferredSteps: unscopedDeferredSteps,
      flowScopeKey: null,
    );

    // Now load with a scope key (simulating after sign-in when scope is determined)
    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );

    // Should return unscoped progress
    expect(progress.completedSteps, equals(unsccopedCompletedSteps));
    expect(progress.deferredSteps, equals(unscopedDeferredSteps));

    // Verify that scoped keys now have the migrated data
    final migratedProgress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );
    expect(migratedProgress.completedSteps, equals(unsccopedCompletedSteps));
  });

  test('REGRESSION: migrates unscoped progress when scoped exists but is empty',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final unsccopedCompletedSteps = <String>{'account', 'role'};
    final unscopedDeferredSteps = <String>{'profile'};

    // Create an explicit scoped entry with the correct version but EMPTY steps.
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: const <String>{},
      deferredSteps: const <String>{},
      flowScopeKey: testScopeKey,
    );

    // Save unscoped progress (non-empty)
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: unsccopedCompletedSteps,
      deferredSteps: unscopedDeferredSteps,
      flowScopeKey: null,
    );

    // Load with scope - should detect scoped is empty and migrate unscoped into scoped
    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );

    expect(progress.completedSteps, equals(unsccopedCompletedSteps));
    expect(progress.deferredSteps, equals(unscopedDeferredSteps));

    // Verify scoped keys now contain migrated data
    final migrated = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );
    expect(migrated.completedSteps, equals(unsccopedCompletedSteps));
  });

  test('REGRESSION: prefers scoped progress over unscoped when both exist',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final unsccopedCompletedSteps = <String>{'account'};
    final scopedCompletedSteps = <String>{'account', 'role', 'profile'};

    // Save unscoped progress
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: unsccopedCompletedSteps,
      deferredSteps: const <String>{},
      flowScopeKey: null,
    );

    // Save scoped progress (newer/more advanced)
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: scopedCompletedSteps,
      deferredSteps: const <String>{},
      flowScopeKey: testScopeKey,
    );

    // Load with scope - should get scoped, not unscoped
    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );

    expect(progress.completedSteps, equals(scopedCompletedSteps));
  });

  test('REGRESSION: does not migrate empty unscoped progress to scoped keys',
      () async {
    final prefs = await SharedPreferences.getInstance();

    // Save empty unscoped progress (version exists but no steps)
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      completedSteps: const <String>{},
      deferredSteps: const <String>{},
      flowScopeKey: null,
    );

    // Try to load with a scope
    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );

    // Should return empty (no migration of empty progress)
    expect(progress.completedSteps, isEmpty);
    expect(progress.deferredSteps, isEmpty);

    // Verify scoped keys were NOT created
    final scopedVersionKey = 'onboarding_version:$testScopeKey';
    expect(prefs.containsKey(scopedVersionKey), isFalse);
  });

  test('REGRESSION: unscoped progress migration respects version mismatch',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final unsccopedCompletedSteps = <String>{'account'};

    // Save unscoped progress with old version
    await OnboardingStateService.saveFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion - 1,
      completedSteps: unsccopedCompletedSteps,
      deferredSteps: const <String>{},
      flowScopeKey: null,
    );

    // Load with new version and scope - should NOT migrate old version
    final progress = await OnboardingStateService.loadFlowProgress(
      prefs: prefs,
      onboardingVersion: testVersion,
      flowScopeKey: testScopeKey,
    );

    // Should be empty because unscoped version doesn't match
    expect(progress.completedSteps, isEmpty);
    expect(progress.deferredSteps, isEmpty);
  });

  test('Google onboarding registration guard is active before timeout',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime(2026, 1, 1, 12);
    await prefs.setBool(
      OnboardingStateService.onboardingGoogleRegistrationInProgressKey,
      true,
    );
    await prefs.setInt(
      OnboardingStateService.onboardingGoogleRegistrationStartedAtKey,
      now.subtract(const Duration(minutes: 9)).millisecondsSinceEpoch,
    );

    expect(
      OnboardingStateService.hasActiveGoogleOnboardingRegistrationGuardSync(
        prefs,
        now: now,
      ),
      isTrue,
    );
  });

  test('Google onboarding registration guard expires after timeout', () async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime(2026, 1, 1, 12);
    await prefs.setBool(
      OnboardingStateService.onboardingGoogleRegistrationInProgressKey,
      true,
    );
    await prefs.setInt(
      OnboardingStateService.onboardingGoogleRegistrationStartedAtKey,
      now.subtract(const Duration(minutes: 11)).millisecondsSinceEpoch,
    );

    expect(
      OnboardingStateService.hasActiveGoogleOnboardingRegistrationGuardSync(
        prefs,
        now: now,
      ),
      isFalse,
    );
  });

  test('account-link guard records the user id and is active before timeout',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.markAccountLinkStarted(
      prefs: prefs,
      userId: 'user-google-42',
    );

    expect(
      OnboardingStateService.hasActiveAccountLinkGuardSync(prefs),
      isTrue,
    );
    expect(
      OnboardingStateService.accountLinkGuardUserIdSync(prefs),
      'user-google-42',
    );
  });

  test('account-link guard expires after timeout', () async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime(2026, 1, 1, 12);
    await prefs.setBool(
      OnboardingStateService.onboardingAccountLinkInProgressKey,
      true,
    );
    await prefs.setInt(
      OnboardingStateService.onboardingAccountLinkStartedAtKey,
      now.subtract(const Duration(minutes: 11)).millisecondsSinceEpoch,
    );

    expect(
      OnboardingStateService.hasActiveAccountLinkGuardSync(prefs, now: now),
      isFalse,
    );
  });

  test('clearing the account-link guard removes all guard keys', () async {
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.markAccountLinkStarted(
      prefs: prefs,
      userId: 'user-google-42',
    );
    await OnboardingStateService.clearAccountLinkGuard(prefs: prefs);

    expect(
      OnboardingStateService.hasActiveAccountLinkGuardSync(prefs),
      isFalse,
    );
    expect(OnboardingStateService.accountLinkGuardUserIdSync(prefs), isNull);
    expect(
      prefs.getInt(OnboardingStateService.onboardingAccountLinkStartedAtKey),
      isNull,
    );
  });
}
