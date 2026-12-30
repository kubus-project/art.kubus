import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';
import '../models/protected_action_requirements.dart';
import '../utils/wallet_utils.dart';
import 'account_identity.dart';
import 'guest_session_service.dart';

class OnboardingState {
  final bool isFirstLaunch;
  final bool hasSeenWelcome;
  final bool hasCompletedOnboarding;

  const OnboardingState({
    required this.isFirstLaunch,
    required this.hasSeenWelcome,
    required this.hasCompletedOnboarding,
  });

  bool get isReturningUser =>
      !isFirstLaunch || hasSeenWelcome || hasCompletedOnboarding;
}

class OnboardingFlowProgress {
  final int lastSeenVersion;
  final Set<String> completedSteps;
  final Set<String> deferredSteps;

  const OnboardingFlowProgress({
    required this.lastSeenVersion,
    required this.completedSteps,
    required this.deferredSteps,
  });
}

/// Single source-of-truth for onboarding-related SharedPreferences.
///
/// This centralizes:
/// - Canonical keys (`PreferenceKeys.*`)
/// - Helper methods for marking onboarding completed / reset
class OnboardingStateService {
  static const String _onboardingVersionKey = 'onboarding_version';
  static const String _onboardingCompletedStepsKey =
      'onboarding_completed_steps_v2';
  static const String _onboardingDeferredStepsKey =
      'onboarding_deferred_steps_v2';
  static const String onboardingGoogleRegistrationInProgressKey =
      'onboarding_google_registration_in_progress_v1';
  static const String onboardingGoogleRegistrationStartedAtKey =
      'onboarding_google_registration_started_at_v1';
  static const String onboardingGoogleRegistrationModeKey =
      'onboarding_google_registration_mode_v1';
  static const Duration googleRegistrationGuardTimeout = Duration(minutes: 10);
  static const String onboardingAccountLinkInProgressKey =
      'onboarding_account_link_in_progress_v1';
  static const String onboardingAccountLinkUserIdKey =
      'onboarding_account_link_user_id_v1';
  static const String onboardingAccountLinkStartedAtKey =
      'onboarding_account_link_started_at_v1';
  static const Duration accountLinkGuardTimeout = Duration(minutes: 10);

  /// The named capability (see `ProtectedActionRequirements.storageValue`) the
  /// current account journey was started for. Remembered only so that an
  /// interrupted journey resumes with the same, narrow scope instead of
  /// widening into the full structured flow.
  static const String capabilityScopeKey = 'onboarding_capability_scope_v1';
  static const String pendingEmailVerificationKey =
      'onboarding_pending_email_verification_v1';
  static const String guestDraftScopeKey = '_guest_onboarding_draft';
  static const String personaDraftKey = 'onboarding_persona_draft_v3';
  static const String profileDraftKey = 'onboarding_profile_draft_v3';
  static const String artistFormDraftKey =
      'onboarding_dao_application_draft_v1';
  static const String verificationEmailDraftKey =
      'onboarding_verification_email_v3';
  static const String verificationSignupMethodKey =
      'onboarding_pending_signup_method_v1';
  static const String pendingAccountCreationForVerificationKey =
      'onboarding_pending_account_creation_for_verification_v1';
  static const String legacyDraftMigrationOwnerKey =
      'onboarding_local_drafts_migration_owner_v1';
  static const String legacyDraftMigrationHandledKey =
      'onboarding_local_drafts_migration_complete_v1';
  static const String legacyDraftEmailOnlyOwnerKey =
      'onboarding_local_drafts_email_owner_v1';
  static const String guestDraftAdoptionOwnerKey =
      'onboarding_guest_draft_adoption_owner_v1';
  static const List<String> legacyLocalDraftPreferenceKeys = <String>[
    personaDraftKey,
    profileDraftKey,
    artistFormDraftKey,
    verificationEmailDraftKey,
    pendingEmailVerificationKey,
    verificationSignupMethodKey,
    pendingAccountCreationForVerificationKey,
  ];
  static const String fullIntroductionPendingKey =
      'onboarding_full_introduction_pending_v1';
  static const String fullIntroductionOfferClaimedKey =
      'onboarding_full_introduction_offer_claimed_v1';

  static String _scopedKey(String key, String? flowScopeKey) {
    final scope = (flowScopeKey ?? '').trim();
    if (scope.isEmpty) return key;
    return '$key:$scope';
  }

  static Future<bool> _copyVerificationPair({
    required SharedPreferences prefs,
    required String sourceEmailKey,
    required String sourceCreationKey,
    required String targetEmailKey,
    required String targetCreationKey,
    required String expectedEmail,
    bool Function()? isCurrent,
  }) async {
    await prefs.reload();
    if (isCurrent?.call() == false) return false;
    final email = (prefs.getString(sourceEmailKey) ?? '').trim();
    final normalizedEmail = expectedEmail.trim().toLowerCase();
    if (email.isEmpty || email.toLowerCase() != normalizedEmail) return false;
    if (isCurrent?.call() == false) return false;
    final targetEmail = prefs.get(targetEmailKey);
    if (prefs.containsKey(targetEmailKey) &&
        (targetEmail is! String ||
            targetEmail.trim().toLowerCase() != normalizedEmail)) {
      return false;
    }

    if (prefs.containsKey(sourceCreationKey)) {
      final creation = prefs.get(sourceCreationKey);
      if (creation is! bool) return false;
      if (!prefs.containsKey(targetCreationKey) &&
          !await prefs.setBool(targetCreationKey, creation)) {
        await prefs.reload();
        return false;
      }
      if (prefs.get(targetCreationKey) != creation) return false;
    }
    if (isCurrent?.call() == false) return false;
    if (!prefs.containsKey(targetEmailKey) &&
        !await prefs.setString(targetEmailKey, email)) {
      await prefs.reload();
      return false;
    }
    if ((prefs.getString(targetEmailKey) ?? '').trim().toLowerCase() !=
        normalizedEmail) {
      return false;
    }
    if (isCurrent?.call() == false) return false;

    if (prefs.containsKey(sourceEmailKey) &&
        !await prefs.remove(sourceEmailKey)) {
      await prefs.reload();
      return false;
    }
    if (prefs.containsKey(sourceCreationKey) &&
        !await prefs.remove(sourceCreationKey)) {
      await prefs.reload();
      return false;
    }
    return true;
  }

  static String _pendingEmailVerificationStorageKey({String? accountKey}) {
    final suppliedAccountKey = (accountKey ?? '').trim();
    final resolvedAccountKey = suppliedAccountKey.isNotEmpty
        ? suppliedAccountKey
        : AccountIdentity.accountKey.trim();
    return AccountIdentity.scopedKey(
      pendingEmailVerificationKey,
      accountKey:
          resolvedAccountKey.isEmpty ? guestDraftScopeKey : resolvedAccountKey,
    )!;
  }

  static Future<void> migrateLegacyIntroductionDrafts({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    required String? scopeKey,
    String? signedInEmail,
    String? priorStoredAccountScopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (isCurrent?.call() == false) return;
    final accountKey = AccountIdentity.accountKey.trim();
    final migrationOwner = p.getString(legacyDraftMigrationOwnerKey);
    final wasHandled = p.getBool(legacyDraftMigrationHandledKey) ?? false;

    if (accountKey.isEmpty) {
      // Older builds wrote these values before an account existed. Keep them
      // in the guest scope so a newly-created account can adopt them once.
      // A recorded account owner always wins over a later guest session.
      if (migrationOwner != null || wasHandled) return;
      final legacyEmail = (p.getString(verificationEmailDraftKey) ?? '').trim();
      final legacyHasVerificationPair =
          legacyEmail.isNotEmpty && p.containsKey(verificationEmailDraftKey);
      if (legacyHasVerificationPair) {
        final copied = await _copyVerificationPair(
          prefs: p,
          sourceEmailKey: verificationEmailDraftKey,
          sourceCreationKey: pendingAccountCreationForVerificationKey,
          targetEmailKey: AccountIdentity.scopedKey(
            verificationEmailDraftKey,
            accountKey: guestDraftScopeKey,
          )!,
          targetCreationKey: AccountIdentity.scopedKey(
            pendingAccountCreationForVerificationKey,
            accountKey: guestDraftScopeKey,
          )!,
          expectedEmail: legacyEmail,
          isCurrent: isCurrent,
        );
        if (!copied) return;
      }
      for (final legacyKey in legacyLocalDraftPreferenceKeys) {
        if (isCurrent?.call() == false) return;
        if (legacyHasVerificationPair &&
            (legacyKey == verificationEmailDraftKey ||
                legacyKey == pendingAccountCreationForVerificationKey)) {
          continue;
        }
        if (!p.containsKey(legacyKey)) continue;
        final guestKey = AccountIdentity.scopedKey(
          legacyKey,
          accountKey: guestDraftScopeKey,
        )!;
        if (!p.containsKey(guestKey)) {
          final value = p.get(legacyKey);
          if (value is String) {
            await p.setString(guestKey, value);
          } else if (value is bool) {
            await p.setBool(guestKey, value);
          }
        }
        if (isCurrent?.call() == false) return;
        await p.remove(legacyKey);
      }
      if (legacyEmail.isNotEmpty) {
        await markAuthOnboardingPending(prefs: p, isCurrent: isCurrent);
      }
      if (isCurrent?.call() == false) return;
      await p.setBool(legacyDraftMigrationHandledKey, true);
      return;
    }

    if (migrationOwner != null && migrationOwner != accountKey) return;
    if (wasHandled) return;

    final normalizedScopeKey = (scopeKey ?? '').trim();
    final migrationScopeKey = normalizedScopeKey.isEmpty
        ? buildAuthOnboardingScopeKey(
            walletAddress: '',
            userId: accountKey,
          )
        : normalizedScopeKey;
    final legacyEmail = (p.getString(verificationEmailDraftKey) ?? '').trim();
    final emailOnlyOwner =
        p.getString(legacyDraftEmailOnlyOwnerKey) == accountKey;
    final hasPendingAuth = migrationScopeKey != null &&
        hasPendingAuthOnboardingSync(p, scopeKey: migrationScopeKey);
    final hasSavedProgress = migrationScopeKey != null &&
        _hasSavedFlowProgressSync(p, scopeKey: migrationScopeKey);
    final normalizedSessionEmail = (signedInEmail ?? '').trim().toLowerCase();
    final emailBelongsToSession = legacyEmail.isNotEmpty &&
        normalizedSessionEmail.isNotEmpty &&
        legacyEmail.toLowerCase() == normalizedSessionEmail;
    final legacyAccountKey = (priorStoredAccountScopeKey ?? '').trim();
    if (legacyAccountKey.isNotEmpty && legacyAccountKey != accountKey) return;
    final unscopedAccountOwnerMatches = legacyAccountKey == accountKey ||
        (migrationOwner == accountKey && !emailOnlyOwner);
    final unscopedLegacyOwnerMatches =
        emailBelongsToSession || unscopedAccountOwnerMatches;
    final hasUnscopedPendingAuth =
        p.getBool(PreferenceKeys.pendingAuthOnboarding) ?? false;
    final hasUnscopedProgress = _hasSavedFlowProgressSync(p, scopeKey: '');
    final hasUnscopedFullIntroduction =
        p.getBool(fullIntroductionPendingKey) ?? false;
    final unscopedIntroductionWasUnfinished = unscopedLegacyOwnerMatches &&
        (hasUnscopedFullIntroduction ||
            hasUnscopedPendingAuth ||
            (legacyAccountKey == accountKey && hasUnscopedProgress));
    final introductionWasUnfinished = migrationScopeKey != null &&
        migrationScopeKey.isNotEmpty &&
        (isFullIntroductionPendingSync(p, scopeKey: migrationScopeKey) ||
            unscopedIntroductionWasUnfinished ||
            (hasPendingAuth &&
                (hasSavedProgress ||
                    (legacyEmail.isEmpty && !emailOnlyOwner))));
    if (!introductionWasUnfinished && unscopedAccountOwnerMatches) {
      // An account identifier owns these legacy drafts even when its waiting
      // email is also present. Once that account's introduction is finished,
      // discard the drafts instead of making them adoptable by a later user.
      for (final legacyKey in legacyLocalDraftPreferenceKeys) {
        if (isCurrent?.call() == false) return;
        await p.remove(legacyKey);
      }
      if (isCurrent?.call() == false) return;
      await p.setBool(legacyDraftMigrationHandledKey, true);
      return;
    }
    if (!introductionWasUnfinished && !emailBelongsToSession) {
      return;
    }

    final legacyHasVerificationPair =
        legacyEmail.isNotEmpty && p.containsKey(verificationEmailDraftKey);
    if (legacyHasVerificationPair) {
      final copied = await _copyVerificationPair(
        prefs: p,
        sourceEmailKey: verificationEmailDraftKey,
        sourceCreationKey: pendingAccountCreationForVerificationKey,
        targetEmailKey: AccountIdentity.scopedKey(
          verificationEmailDraftKey,
          accountKey: accountKey,
        )!,
        targetCreationKey: AccountIdentity.scopedKey(
          pendingAccountCreationForVerificationKey,
          accountKey: accountKey,
        )!,
        expectedEmail: legacyEmail,
        isCurrent: isCurrent,
      );
      if (!copied) return;
    }

    if (migrationOwner == null) {
      await p.setString(legacyDraftMigrationOwnerKey, accountKey);
      if (p.getString(legacyDraftMigrationOwnerKey) != accountKey) return;
    }

    final keysToMove = introductionWasUnfinished
        ? legacyLocalDraftPreferenceKeys
        : <String>[
            if (!legacyHasVerificationPair)
              pendingAccountCreationForVerificationKey,
            if (!legacyHasVerificationPair) verificationEmailDraftKey,
            pendingEmailVerificationKey,
            verificationSignupMethodKey,
          ];
    for (final legacyKey in keysToMove) {
      if (isCurrent?.call() == false) return;
      if (legacyHasVerificationPair &&
          (legacyKey == verificationEmailDraftKey ||
              legacyKey == pendingAccountCreationForVerificationKey)) {
        continue;
      }
      if (!p.containsKey(legacyKey)) continue;
      final scopedKey = AccountIdentity.scopedKey(
        legacyKey,
        accountKey: accountKey,
      )!;
      if (!p.containsKey(scopedKey)) {
        final value = p.get(legacyKey);
        if (value is String) {
          await p.setString(scopedKey, value);
        } else if (value is bool) {
          await p.setBool(scopedKey, value);
        }
      }
      if (isCurrent?.call() == false) return;
      await p.remove(legacyKey);
    }
    if (isCurrent?.call() == false) return;
    if (introductionWasUnfinished) {
      await p.remove(legacyDraftEmailOnlyOwnerKey);
      if (isCurrent?.call() == false) return;
      await p.setBool(legacyDraftMigrationHandledKey, true);
    } else if (migrationScopeKey != null) {
      if (emailBelongsToSession) {
        // The email proves ownership of the waiting check, not of unrelated
        // profile/persona data. Keep those drafts available to the guest flow
        // so only a new account created from that flow can adopt them.
        for (final legacyKey in legacyLocalDraftPreferenceKeys) {
          if (isCurrent?.call() == false) return;
          if (!p.containsKey(legacyKey)) continue;
          final guestKey = AccountIdentity.scopedKey(
            legacyKey,
            accountKey: guestDraftScopeKey,
          )!;
          if (!p.containsKey(guestKey)) {
            final value = p.get(legacyKey);
            if (value is String) {
              await p.setString(guestKey, value);
            } else if (value is bool) {
              await p.setBool(guestKey, value);
            }
          }
          if (isCurrent?.call() == false) return;
          await p.remove(legacyKey);
        }
        if (isCurrent?.call() == false) return;
        await p.setString(legacyDraftEmailOnlyOwnerKey, accountKey);
        if (isCurrent?.call() == false) return;
        await p.setBool(legacyDraftMigrationHandledKey, true);
      }
    }
  }

  static bool _hasSavedFlowProgressSync(
    SharedPreferences prefs, {
    required String scopeKey,
  }) {
    final completed = prefs.getStringList(
          _scopedKey(_onboardingCompletedStepsKey, scopeKey),
        ) ??
        const <String>[];
    final deferred = prefs.getStringList(
          _scopedKey(_onboardingDeferredStepsKey, scopeKey),
        ) ??
        const <String>[];
    return completed.any((step) => step.trim().isNotEmpty) ||
        deferred.any((step) => step.trim().isNotEmpty);
  }

  /// The pending address is readable only in the active account or guest
  /// scope. Unscoped 0.8.9 data is considered only while it has no account
  /// owner, or when it matches the authenticated email that can claim it.
  static String? pendingVerificationEmailSync(
    SharedPreferences prefs, {
    String? accountKey,
    String? signedInEmail,
  }) {
    final normalizedAccountKey = (accountKey ?? '').trim();
    final normalizedSessionEmail = (signedInEmail ?? '').trim().toLowerCase();
    final scopedOwner = normalizedAccountKey.isNotEmpty
        ? normalizedAccountKey
        : guestDraftScopeKey;
    final scopedEmailKey = AccountIdentity.scopedKey(
      verificationEmailDraftKey,
      accountKey: scopedOwner,
    )!;
    final scopedEmail = (prefs.getString(scopedEmailKey) ?? '').trim();
    final scopedCreationKey = AccountIdentity.scopedKey(
      pendingAccountCreationForVerificationKey,
      accountKey: scopedOwner,
    )!;
    final scopedSignInOnly = prefs.containsKey(scopedCreationKey) &&
        prefs.getBool(scopedCreationKey) == false;
    if (scopedEmail.isNotEmpty && !scopedSignInOnly) {
      if (normalizedAccountKey.isNotEmpty &&
          normalizedSessionEmail.isNotEmpty &&
          scopedEmail.toLowerCase() != normalizedSessionEmail) {
        return null;
      }
      return scopedEmail;
    }

    if (normalizedAccountKey.isNotEmpty &&
        _registrationForEmail(prefs, normalizedSessionEmail,
                normalizedAccountKey, DateTime.now()) !=
            null) {
      return normalizedSessionEmail;
    }
    if (normalizedAccountKey.isNotEmpty &&
        canAdoptGuestDrafts(
          prefs: prefs,
          accountKey: normalizedAccountKey,
        )) {
      final guestEmail = (prefs.getString(AccountIdentity.scopedKey(
                verificationEmailDraftKey,
                accountKey: guestDraftScopeKey,
              )!) ??
              '')
          .trim();
      final guestCreationKey = AccountIdentity.scopedKey(
        pendingAccountCreationForVerificationKey,
        accountKey: guestDraftScopeKey,
      )!;
      final guestSignInOnly = prefs.containsKey(guestCreationKey) &&
          prefs.getBool(guestCreationKey) == false;
      if (!guestSignInOnly &&
          guestEmail.isNotEmpty &&
          normalizedSessionEmail.isNotEmpty &&
          guestEmail.toLowerCase() == normalizedSessionEmail) {
        return guestEmail;
      }
    }

    final legacyEmail =
        (prefs.getString(verificationEmailDraftKey) ?? '').trim();
    if (legacyEmail.isEmpty) return null;
    final legacyCreationKey = prefs.containsKey(
      pendingAccountCreationForVerificationKey,
    );
    if (legacyCreationKey &&
        prefs.getBool(pendingAccountCreationForVerificationKey) == false) {
      return null;
    }
    if (normalizedAccountKey.isEmpty) {
      if (prefs.getString(legacyDraftMigrationOwnerKey) == null &&
          prefs.getBool(legacyDraftMigrationHandledKey) != true) {
        return legacyEmail;
      }
      return null;
    }

    final legacyOwner = prefs.getString(legacyDraftMigrationOwnerKey);
    if (legacyOwner != null) {
      return legacyOwner == normalizedAccountKey ? legacyEmail : null;
    }
    if (prefs.getBool(legacyDraftMigrationHandledKey) == true) return null;
    return normalizedSessionEmail.isNotEmpty &&
            legacyEmail.toLowerCase() == normalizedSessionEmail
        ? legacyEmail
        : null;
  }

  static Future<bool> adoptGuestVerificationDraftIfMatches({
    bool Function()? isCurrent,
    required SharedPreferences prefs,
    required String accountKey,
    required String signedInEmail,
  }) async {
    final normalizedAccountKey = accountKey.trim();
    final normalizedSessionEmail = signedInEmail.trim().toLowerCase();
    if (normalizedAccountKey.isEmpty ||
        normalizedSessionEmail.isEmpty ||
        !canAdoptGuestDrafts(prefs: prefs, accountKey: normalizedAccountKey)) {
      return false;
    }
    final guestEmailKey = AccountIdentity.scopedKey(
      verificationEmailDraftKey,
      accountKey: guestDraftScopeKey,
    )!;
    final guestCreationKey = AccountIdentity.scopedKey(
      pendingAccountCreationForVerificationKey,
      accountKey: guestDraftScopeKey,
    )!;
    final accountEmailKey = AccountIdentity.scopedKey(
      verificationEmailDraftKey,
      accountKey: normalizedAccountKey,
    )!;
    final accountCreationKey = AccountIdentity.scopedKey(
      pendingAccountCreationForVerificationKey,
      accountKey: normalizedAccountKey,
    )!;
    final copied = await _copyVerificationPair(
      prefs: prefs,
      sourceEmailKey: guestEmailKey,
      sourceCreationKey: guestCreationKey,
      targetEmailKey: accountEmailKey,
      targetCreationKey: accountCreationKey,
      expectedEmail: normalizedSessionEmail,
      isCurrent: isCurrent,
    );
    if (!copied) return false;

    if (isCurrent?.call() == false) return false;
    for (final baseKey in <String>[
      pendingEmailVerificationKey,
      verificationSignupMethodKey,
    ]) {
      if (isCurrent?.call() == false) return false;
      final guestKey = AccountIdentity.scopedKey(
        baseKey,
        accountKey: guestDraftScopeKey,
      )!;
      final accountScopedKey = AccountIdentity.scopedKey(
        baseKey,
        accountKey: normalizedAccountKey,
      )!;
      if (prefs.containsKey(guestKey) && !prefs.containsKey(accountScopedKey)) {
        final value = prefs.get(guestKey);
        if (value is String &&
            !await prefs.setString(accountScopedKey, value)) {
          return false;
        }
        if (value is bool && !await prefs.setBool(accountScopedKey, value)) {
          return false;
        }
      }
      if (isCurrent?.call() == false) return false;
      await prefs.remove(guestKey);
    }
    return true;
  }

  static bool canAdoptGuestDrafts({
    required SharedPreferences prefs,
    required String accountKey,
  }) {
    final owner = (prefs.getString(guestDraftAdoptionOwnerKey) ?? '').trim();
    return owner.isEmpty || owner == accountKey.trim();
  }

  static const _registrationPrefix = 'onboarding_registration_v1.';

  static String registrationKey({DateTime? now}) {
    final random = Random.secure();
    final id = base64Url.encode(List.generate(18, (_) => random.nextInt(256)));
    return '$_registrationPrefix${(now ?? DateTime.now()).millisecondsSinceEpoch}.$id';
  }

  static bool _expired(String key, DateTime now) {
    final started = int.tryParse(
        key.substring(_registrationPrefix.length).split('.').first);
    return started == null ||
        now.millisecondsSinceEpoch - started >=
            const Duration(days: 7).inMilliseconds;
  }

  // The key carries the random attempt id and creation time. One preference
  // holds [email, claiming account, fields]. Never decode anyone else's form
  // while looking for an unambiguous confirmation-link match.
  static Future<bool> saveRegistrationDraft(
      SharedPreferences prefs, String key, Map<String, Object?> values) async {
    final email = (values[verificationEmailDraftKey] as String? ?? '')
        .trim()
        .toLowerCase();
    if (email.isEmpty) return true;
    final old = prefs.getStringList(key);
    if (old != null &&
        (old.length != 3 || old.first != email || old[1].isNotEmpty)) {
      return false;
    }
    return prefs.setStringList(key, [email, '', jsonEncode(values)]);
  }

  static Future<void> pruneRegistrationDrafts(SharedPreferences prefs,
      {String? previous, DateTime? now}) async {
    if (previous != null) await prefs.reload();
    final time = now ?? DateTime.now();
    for (final key in prefs
        .getKeys()
        .where((key) => key.startsWith(_registrationPrefix))
        .toList()) {
      final prior = key == previous ? prefs.getStringList(key) : null;
      if (_expired(key, time) ||
          (prior != null && prior.length == 3 && prior[1].isEmpty)) {
        await prefs.remove(key);
      }
    }
  }

  /// Keeps only the address of a registration made on a page without a form of
  /// its own, so that this device knows the mailed link as its own.
  static Future<void> rememberRegistrationAddress(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await forgetRegistrationAddress(email);
    await pruneRegistrationDrafts(prefs);
    // A form kept for the same address already says it.
    if (_registrationsOf(prefs, email).isNotEmpty) return;
    await saveRegistrationDraft(prefs, registrationKey(), <String, Object?>{
      verificationEmailDraftKey: email.trim().toLowerCase(),
    });
  }

  /// Once somebody is signed in with [email], its remembered address has done
  /// its work. A kept form stays for the introduction that adopts it.
  static Future<void> forgetRegistrationAddress(String? email) async {
    final prefs = await SharedPreferences.getInstance();
    final address = (email ?? '').trim().toLowerCase();
    final addressOnly = jsonEncode({verificationEmailDraftKey: address});
    for (final key in _registrationsOf(prefs, address)) {
      if (prefs.getStringList(key)?.last == addressOnly) {
        await prefs.remove(key);
      }
    }
  }

  /// Removing an address-only draft is cleanup after a confirmed sign-in. A
  /// storage failure cannot undo that server confirmation or session commit.
  static Future<void> forgetRegistrationAddressBestEffort(
    String? email, {
    Future<void> Function(String?)? forget,
  }) async {
    try {
      if (forget == null) {
        await forgetRegistrationAddress(email);
      } else {
        await forget(email);
      }
    } catch (_) {
      // The next registration attempt can replace an address-only draft.
    }
  }

  static List<String> _registrationsOf(SharedPreferences prefs, String email) {
    final address = email.trim().toLowerCase();
    return prefs
        .getKeys()
        .where((key) =>
            key.startsWith(_registrationPrefix) &&
            prefs.getStringList(key)?.firstOrNull == address)
        .toList();
  }

  static String? _registrationForEmail(
      SharedPreferences prefs, String email, String accountKey, DateTime now) {
    if (email.isEmpty) return null;
    String? match;
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_registrationPrefix) || _expired(key, now)) continue;
      final data = prefs.getStringList(key);
      if (data == null || data.length != 3 || data.first != email) continue;
      if (match != null || (data[1].isNotEmpty && data[1] != accountKey)) {
        return null;
      }
      match = key;
    }
    return match;
  }

  static Future<bool> adoptRegistrationDraft({
    required SharedPreferences prefs,
    required String accountKey,
    required String signedInEmail,
    required bool Function() isCurrent,
    String? attemptKey,
    DateTime? now,
  }) async {
    final email = signedInEmail.trim().toLowerCase();
    if (email.isEmpty || accountKey.isEmpty || !isCurrent()) return false;
    await prefs.reload();
    if (!isCurrent()) return false;
    final time = now ?? DateTime.now();
    final key =
        attemptKey ?? _registrationForEmail(prefs, email, accountKey, time);
    if (key == null ||
        !key.startsWith(_registrationPrefix) ||
        _expired(key, time)) {
      return false;
    }
    final data = prefs.getStringList(key);
    if (data == null ||
        data.length != 3 ||
        data.first != email ||
        (data[1].isNotEmpty && data[1] != accountKey)) {
      return false;
    }
    final Object? fields;
    try {
      fields = jsonDecode(data.last);
    } on FormatException {
      return false;
    }
    if (fields is! Map<String, dynamic>) return false;
    if (fields[verificationEmailDraftKey]?.toString().trim().toLowerCase() !=
        email) {
      return false;
    }
    if (data[1].isEmpty &&
        !await prefs.setStringList(key, [email, accountKey, data.last])) {
      return false;
    }
    final created = fields[pendingAccountCreationForVerificationKey] == true;
    for (final field in legacyLocalDraftPreferenceKeys) {
      if (!isCurrent()) return false;
      if (!created &&
          (field == personaDraftKey ||
              field == profileDraftKey ||
              field == artistFormDraftKey)) {
        continue;
      }
      final target = AccountIdentity.scopedKey(field, accountKey: accountKey)!;
      if (prefs.containsKey(target)) continue;
      final value = fields[field];
      if (value is String && !await prefs.setString(target, value)) {
        return false;
      }
      if (value is bool && !await prefs.setBool(target, value)) return false;
    }
    if (!isCurrent()) return false;
    return prefs.remove(key);
  }

  static Future<void> _clearPendingAuthOnboardingKeys(
      SharedPreferences prefs) async {
    final baseKey = PreferenceKeys.pendingAuthOnboarding;
    final fullKey = fullIntroductionPendingKey;
    final fullOfferKey = fullIntroductionOfferClaimedKey;
    final keys = prefs
        .getKeys()
        .where(
          (key) =>
              ((key == baseKey || key.startsWith('$baseKey:')) &&
                  (AppConfig.web3Enabled ||
                      !key.startsWith('$baseKey:wallet:'))) ||
              key == fullKey ||
              key.startsWith('$fullKey:') ||
              key == fullOfferKey ||
              key.startsWith('$fullOfferKey:'),
        )
        .toList(growable: false);
    for (final key in keys) {
      await prefs.remove(key);
    }
  }

  static Future<void> _clearPendingAuthOnboardingForScope(
    SharedPreferences prefs, {
    bool Function()? isCurrent,
    String? scopeKey,
  }) async {
    final normalizedScope = (scopeKey ?? '').trim();
    if (!AppConfig.web3Enabled && normalizedScope.startsWith('wallet:')) {
      return;
    }
    if (normalizedScope.isEmpty) {
      if (isCurrent?.call() == false) return;
      await prefs.remove(PreferenceKeys.pendingAuthOnboarding);
      if (isCurrent?.call() == false) return;
      await prefs.remove(fullIntroductionPendingKey);
      if (isCurrent?.call() == false) return;
      await prefs.remove(fullIntroductionOfferClaimedKey);
      return;
    }
    if (isCurrent?.call() == false) return;
    await prefs.remove(
      _scopedKey(PreferenceKeys.pendingAuthOnboarding, normalizedScope),
    );
    if (isCurrent?.call() == false) return;
    await prefs.remove(PreferenceKeys.pendingAuthOnboarding);
    if (isCurrent?.call() == false) return;
    await prefs.remove(_scopedKey(fullIntroductionPendingKey, normalizedScope));
    if (isCurrent?.call() == false) return;
    await prefs.remove(fullIntroductionPendingKey);
    if (isCurrent?.call() == false) return;
    await prefs.remove(
      _scopedKey(fullIntroductionOfferClaimedKey, normalizedScope),
    );
    if (isCurrent?.call() == false) return;
    await prefs.remove(fullIntroductionOfferClaimedKey);
  }

  static String? buildAuthOnboardingScopeKey({
    String? walletAddress,
    String? userId,
  }) {
    final canonicalWallet =
        AppConfig.web3Enabled ? WalletUtils.canonical(walletAddress) : '';
    if (canonicalWallet.isNotEmpty) {
      return 'wallet:$canonicalWallet';
    }
    final normalizedUserId = (userId ?? '').trim();
    if (normalizedUserId.isNotEmpty) {
      return 'user:$normalizedUserId';
    }
    return null;
  }

  static Future<OnboardingState> load({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();

    final isFirstLaunch = p.getBool(PreferenceKeys.isFirstLaunch) ?? true;
    final hasSeenWelcome = p.getBool(PreferenceKeys.hasSeenWelcome) ?? false;
    final hasCompletedOnboarding =
        p.getBool(PreferenceKeys.hasCompletedOnboarding) ?? false;

    return OnboardingState(
      isFirstLaunch: isFirstLaunch,
      hasSeenWelcome: hasSeenWelcome,
      hasCompletedOnboarding: hasCompletedOnboarding,
    );
  }

  /// Mark onboarding completed and move the app into a stable "returning" state.
  static Future<void> markCompleted({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    String? authOnboardingScopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (isCurrent?.call() == false) return;
    await p.setBool(PreferenceKeys.hasCompletedOnboarding, true);
    if (isCurrent?.call() == false) return;
    await p.setBool(PreferenceKeys.hasSeenWelcome, true);
    if (isCurrent?.call() == false) return;
    await p.setBool(PreferenceKeys.isFirstLaunch, false);
    if (isCurrent?.call() == false) return;
    await _clearPendingAuthOnboardingForScope(
      p,
      isCurrent: isCurrent,
      scopeKey: authOnboardingScopeKey,
    );
    if (isCurrent?.call() == false) return;
    await clearCapabilityScope(prefs: p);
    // A user who finished onboarding (created/linked an account) is no longer a
    // guest; subsequent launches use the normal returning-user flow.
    if (isCurrent?.call() == false) return;
    await GuestSessionService.clearGuestMode(prefs: p);
  }

  /// Mark that the welcome has been seen (without necessarily completing the full onboarding flow).
  static Future<void> markWelcomeSeen({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setBool(PreferenceKeys.hasSeenWelcome, true);
    await p.setBool(PreferenceKeys.isFirstLaunch, false);
  }

  /// Reset onboarding-related flags so the app starts from a clean first-launch state.
  ///
  /// Does not touch wallet credentials.
  static Future<void> reset({
    SharedPreferences? prefs,
    bool Function()? isCurrent,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    bool current() => isCurrent?.call() ?? true;
    if (!current()) return;
    await p.setBool(PreferenceKeys.hasCompletedOnboarding, false);
    if (!current()) return;
    await p.setBool(PreferenceKeys.hasSeenWelcome, false);
    if (!current()) return;
    await p.setBool(PreferenceKeys.isFirstLaunch, true);
    if (!current()) return;
    await _clearPendingAuthOnboardingKeys(p);
    if (!current()) return;
    await clearCapabilityScope(prefs: p);
  }

  /// Remembers the capability scope of the journey that is starting.
  static Future<void> saveCapabilityScope(
    String scope, {
    SharedPreferences? prefs,
  }) async {
    final normalized = scope.trim();
    if (normalized.isEmpty) return;
    if (!AppConfig.web3Enabled &&
        ProtectedActionRequirements.fromStorage(normalized)?.requiresWallet ==
            true) {
      return;
    }
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setString(capabilityScopeKey, normalized);
  }

  static Future<void> clearCapabilityScope({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (!AppConfig.web3Enabled &&
        ProtectedActionRequirements.fromStorage(
              p.getString(capabilityScopeKey) ?? '',
            )?.requiresWallet ==
            true) {
      return;
    }
    await p.remove(capabilityScopeKey);
  }

  /// The remembered scope, but only while a journey is genuinely still open:
  /// pending email verification, a pending structured journey, or an active
  /// Google/account-link guard. A scope left behind by a journey the visitor
  /// simply backed out of must not turn a later, voluntary full onboarding
  /// into a scoped one.
  static String? capabilityScopeSync(
    SharedPreferences prefs, {
    String? accountKey,
  }) {
    if (isFullIntroductionPendingSync(prefs)) return null;
    final scope = (prefs.getString(capabilityScopeKey) ?? '').trim();
    if (scope.isEmpty) return null;
    if (!AppConfig.web3Enabled &&
        ProtectedActionRequirements.fromStorage(scope)?.requiresWallet ==
            true) {
      return null;
    }
    final hasPendingJourney = (prefs.getBool(
              _pendingEmailVerificationStorageKey(accountKey: accountKey),
            ) ??
            false) ||
        hasAnyPendingAuthOnboardingSync(prefs) ||
        hasActiveGoogleOnboardingRegistrationGuardSync(prefs) ||
        hasActiveAccountLinkGuardSync(prefs);
    return hasPendingJourney ? scope : null;
  }

  /// Whether *any* pending structured journey is recorded, under the unscoped
  /// key or under any user/wallet scope.
  ///
  /// `markAuthOnboardingPending` writes the scoped key and removes the unscoped
  /// one whenever a user or wallet is known, so a caller that has no session
  /// to derive a scope from (degraded startup, the watchdog) must look at all
  /// of them. Only a stored `true` counts; a cleared, false or non-boolean
  /// value is a stale marker and is ignored.
  static bool hasAnyPendingAuthOnboardingSync(SharedPreferences prefs) {
    final base = PreferenceKeys.pendingAuthOnboarding;
    for (final key in prefs.getKeys()) {
      if (key != base && !key.startsWith('$base:')) continue;
      if (!AppConfig.web3Enabled && key.startsWith('$base:wallet:')) {
        continue;
      }
      final value = prefs.get(key);
      if (value == true) return true;
    }
    return false;
  }

  static Future<OnboardingFlowProgress> loadFlowProgress({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    required int onboardingVersion,
    String? flowScopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();

    // Try to load scoped progress first.
    final normalizedScope = (flowScopeKey ?? '').trim();

    final scopedProgress = await _loadFlowProgressRaw(
      prefs: p,
      onboardingVersion: onboardingVersion,
      flowScopeKey: flowScopeKey,
    );

    // If no scope requested, return scopedProgress (which in this case is unscoped raw).
    if (normalizedScope.isEmpty) {
      return scopedProgress;
    }

    // If scoped progress has real steps, prefer it.
    if (scopedProgress.completedSteps.isNotEmpty ||
        scopedProgress.deferredSteps.isNotEmpty) {
      return scopedProgress;
    }

    // Scoped progress is empty (or version mismatch). Try unscoped fallback and migrate when appropriate.
    final unscopedProgress = await _loadFlowProgressRaw(
      prefs: p,
      onboardingVersion: onboardingVersion,
      flowScopeKey: null,
    );

    if (unscopedProgress.lastSeenVersion == onboardingVersion &&
        (unscopedProgress.completedSteps.isNotEmpty ||
            unscopedProgress.deferredSteps.isNotEmpty)) {
      // Migrate unscoped progress to scoped keys and return it.
      await saveFlowProgress(
        isCurrent: isCurrent,
        prefs: p,
        onboardingVersion: onboardingVersion,
        completedSteps: unscopedProgress.completedSteps,
        deferredSteps: unscopedProgress.deferredSteps,
        flowScopeKey: flowScopeKey,
      );
      return unscopedProgress;
    }

    // Nothing to migrate — return the (empty) scopedProgress.
    return scopedProgress;
  }

  /// Load progress from SharedPreferences without fallback/migration logic.
  /// This is a raw loader used internally for both scoped and unscoped lookups.
  static Future<OnboardingFlowProgress> _loadFlowProgressRaw({
    required SharedPreferences prefs,
    required int onboardingVersion,
    String? flowScopeKey,
  }) async {
    final versionKey = _scopedKey(_onboardingVersionKey, flowScopeKey);
    final completedKey = _scopedKey(_onboardingCompletedStepsKey, flowScopeKey);
    final deferredKey = _scopedKey(_onboardingDeferredStepsKey, flowScopeKey);
    final seenVersion = prefs.getInt(versionKey) ?? 0;

    if (seenVersion != onboardingVersion) {
      return OnboardingFlowProgress(
        lastSeenVersion: onboardingVersion,
        completedSteps: <String>{},
        deferredSteps: <String>{},
      );
    }

    final completed = (prefs.getStringList(completedKey) ?? const <String>[])
        .where((value) => value.trim().isNotEmpty)
        .toSet();
    final deferred = (prefs.getStringList(deferredKey) ?? const <String>[])
        .where((value) => value.trim().isNotEmpty)
        .toSet();

    return OnboardingFlowProgress(
      lastSeenVersion: seenVersion,
      completedSteps: completed,
      deferredSteps: deferred,
    );
  }

  static Future<bool> saveFlowProgress({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    required int onboardingVersion,
    required Set<String> completedSteps,
    required Set<String> deferredSteps,
    String? flowScopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final versionKey = _scopedKey(_onboardingVersionKey, flowScopeKey);
    final completedKey = _scopedKey(_onboardingCompletedStepsKey, flowScopeKey);
    final deferredKey = _scopedKey(_onboardingDeferredStepsKey, flowScopeKey);
    if (isCurrent?.call() == false) return false;
    if (!await p.setInt(versionKey, onboardingVersion)) return false;
    if (isCurrent?.call() == false) return false;
    final saved = await p.setStringList(
      completedKey,
      completedSteps
          .where((value) => value.trim().isNotEmpty)
          .toList(growable: false),
    );
    if (!saved || isCurrent?.call() == false) return false;
    final savedDeferred = await p.setStringList(
      deferredKey,
      deferredSteps
          .where((value) => value.trim().isNotEmpty)
          .toList(growable: false),
    );
    return savedDeferred && isCurrent?.call() != false;
  }

  static bool hasPendingAuthOnboardingSync(
    SharedPreferences prefs, {
    String? scopeKey,
  }) {
    final normalizedScope = (scopeKey ?? '').trim();
    if (!AppConfig.web3Enabled && normalizedScope.startsWith('wallet:')) {
      return false;
    }
    if (normalizedScope.isNotEmpty) {
      final scopedKey =
          _scopedKey(PreferenceKeys.pendingAuthOnboarding, normalizedScope);
      return prefs.getBool(scopedKey) ?? false;
    }

    final baseKey = PreferenceKeys.pendingAuthOnboarding;
    return prefs.getBool(baseKey) ?? false;
  }

  static Future<bool> hasPendingAuthOnboarding({
    SharedPreferences? prefs,
    String? scopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    return hasPendingAuthOnboardingSync(p, scopeKey: scopeKey);
  }

  static Future<void> markAuthOnboardingPending({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    String? scopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final normalizedScope = (scopeKey ?? '').trim();
    if (!AppConfig.web3Enabled && normalizedScope.startsWith('wallet:')) {
      return;
    }
    if (isCurrent?.call() == false) return;
    await p.setBool(
        _scopedKey(PreferenceKeys.pendingAuthOnboarding, scopeKey), true);
    if (normalizedScope.isNotEmpty) {
      if (isCurrent?.call() == false) return;
      await p.remove(PreferenceKeys.pendingAuthOnboarding);
    }
    if (isCurrent?.call() == false) return;
    await p.setBool(PreferenceKeys.hasSeenWelcome, true);
    if (isCurrent?.call() == false) return;
    await p.setBool(PreferenceKeys.isFirstLaunch, false);
  }

  static Future<void> markFullIntroductionPending({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    String? scopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final normalizedScope = (scopeKey ?? '').trim();
    final wasPending = isFullIntroductionPendingSync(
      p,
      scopeKey: scopeKey,
    );
    if (!wasPending) {
      if (isCurrent?.call() == false) return;
      await p.remove(
        _scopedKey(fullIntroductionOfferClaimedKey, normalizedScope),
      );
    }
    if (isCurrent?.call() == false) return;
    await p.setBool(
      _scopedKey(fullIntroductionPendingKey, normalizedScope),
      true,
    );
    if (normalizedScope.isNotEmpty) {
      if (isCurrent?.call() == false) return;
      await p.remove(fullIntroductionPendingKey);
    }
    await markAuthOnboardingPending(
        prefs: p, scopeKey: scopeKey, isCurrent: isCurrent);
    if (isCurrent?.call() == false) return;
    await clearCapabilityScope(prefs: p);
  }

  /// Whether an interrupted full introduction may still be offered.
  static bool isFullIntroductionOfferOpenSync(
    SharedPreferences prefs, {
    String? scopeKey,
  }) =>
      isFullIntroductionPendingSync(prefs, scopeKey: scopeKey) &&
      prefs.getBool(_scopedKey(fullIntroductionOfferClaimedKey, scopeKey)) !=
          true;

  /// Claims the one startup offer for an interrupted full introduction.
  ///
  /// The marker is account-scoped and is written when the person has answered,
  /// so neither "Later" nor a restart brings the same journey back.
  static Future<bool> claimFullIntroductionOfferOnce({
    SharedPreferences? prefs,
    String? scopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (!isFullIntroductionPendingSync(p, scopeKey: scopeKey)) return false;
    final key = _scopedKey(fullIntroductionOfferClaimedKey, scopeKey);
    if (p.getBool(key) == true) return false;
    return p.setBool(key, true);
  }

  static bool isFullIntroductionPendingSync(
    SharedPreferences prefs, {
    String? scopeKey,
  }) {
    final normalizedScope = (scopeKey ?? '').trim();
    if (normalizedScope.isNotEmpty) {
      return prefs.getBool(
            _scopedKey(fullIntroductionPendingKey, normalizedScope),
          ) ??
          false;
    }
    // A caller without a canonical account scope may only resume an
    // unscoped journey. It must not infer ownership from another account's
    // scoped marker on a shared browser or device.
    return prefs.getBool(fullIntroductionPendingKey) ?? false;
  }

  static Future<void> clearPendingAuthOnboarding({
    SharedPreferences? prefs,
    String? scopeKey,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final normalizedScope = (scopeKey ?? '').trim();
    if (normalizedScope.isEmpty) {
      await _clearPendingAuthOnboardingKeys(p);
    } else {
      await _clearPendingAuthOnboardingForScope(p, scopeKey: normalizedScope);
    }
    // The scope describes the pending journey; without one it is meaningless.
    await clearCapabilityScope(prefs: p);
  }

  static bool hasActiveGoogleOnboardingRegistrationGuardSync(
    SharedPreferences prefs, {
    DateTime? now,
  }) {
    final active =
        prefs.getBool(onboardingGoogleRegistrationInProgressKey) ?? false;
    if (!active) return false;
    final startedAtMs =
        prefs.getInt(onboardingGoogleRegistrationStartedAtKey) ?? 0;
    if (startedAtMs <= 0) return false;
    final startedAt = DateTime.fromMillisecondsSinceEpoch(startedAtMs);
    final elapsed = (now ?? DateTime.now()).difference(startedAt);
    return elapsed >= Duration.zero &&
        elapsed <= googleRegistrationGuardTimeout;
  }

  static Future<bool> hasActiveGoogleOnboardingRegistrationGuard({
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    return hasActiveGoogleOnboardingRegistrationGuardSync(p, now: now);
  }

  static Future<void> markGoogleOnboardingRegistrationStarted({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    String mode = 'create',
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (isCurrent?.call() == false) return;
    await p.setBool(onboardingGoogleRegistrationInProgressKey, true);
    if (isCurrent?.call() == false) return;
    await p.setInt(
      onboardingGoogleRegistrationStartedAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    if (isCurrent?.call() == false) return;
    await p.setString(onboardingGoogleRegistrationModeKey, mode);
    await markAuthOnboardingPending(prefs: p, isCurrent: isCurrent);
  }

  static Future<void> clearGoogleOnboardingRegistrationGuard({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (isCurrent?.call() == false) return;
    await p.remove(onboardingGoogleRegistrationInProgressKey);
    if (isCurrent?.call() == false) return;
    await p.remove(onboardingGoogleRegistrationStartedAtKey);
    if (isCurrent?.call() == false) return;
    await p.remove(onboardingGoogleRegistrationModeKey);
  }

  /// Account-link guard: active while onboarding WalletConnect is linking a
  /// wallet to an existing authenticated account. While active (and not
  /// expired) startup routing must never send the user to /sign-in — the
  /// account exists; routing recovers into onboarding instead.
  static bool hasActiveAccountLinkGuardSync(
    SharedPreferences prefs, {
    DateTime? now,
  }) {
    if (!AppConfig.web3Enabled) return false;
    final active = prefs.getBool(onboardingAccountLinkInProgressKey) ?? false;
    if (!active) return false;
    final startedAtMs = prefs.getInt(onboardingAccountLinkStartedAtKey) ?? 0;
    if (startedAtMs <= 0) return false;
    final startedAt = DateTime.fromMillisecondsSinceEpoch(startedAtMs);
    final elapsed = (now ?? DateTime.now()).difference(startedAt);
    return elapsed >= Duration.zero && elapsed <= accountLinkGuardTimeout;
  }

  static Future<bool> hasActiveAccountLinkGuard({
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    return hasActiveAccountLinkGuardSync(p, now: now);
  }

  static String? accountLinkGuardUserIdSync(SharedPreferences prefs) {
    if (!AppConfig.web3Enabled) return null;
    final userId =
        (prefs.getString(onboardingAccountLinkUserIdKey) ?? '').trim();
    return userId.isEmpty ? null : userId;
  }

  static Future<void> markAccountLinkStarted({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
    required String userId,
  }) async {
    if (!AppConfig.web3Enabled) return;
    final p = prefs ?? await SharedPreferences.getInstance();
    if (isCurrent?.call() == false) return;
    await p.setBool(onboardingAccountLinkInProgressKey, true);
    if (isCurrent?.call() == false) return;
    await p.setString(onboardingAccountLinkUserIdKey, userId.trim());
    if (isCurrent?.call() == false) return;
    await p.setInt(
      onboardingAccountLinkStartedAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Future<void> clearAccountLinkGuard({
    bool Function()? isCurrent,
    SharedPreferences? prefs,
  }) async {
    if (!AppConfig.web3Enabled) return;
    final p = prefs ?? await SharedPreferences.getInstance();
    if (isCurrent?.call() == false) return;
    await p.remove(onboardingAccountLinkInProgressKey);
    if (isCurrent?.call() == false) return;
    await p.remove(onboardingAccountLinkUserIdKey);
    if (isCurrent?.call() == false) return;
    await p.remove(onboardingAccountLinkStartedAtKey);
  }
}
