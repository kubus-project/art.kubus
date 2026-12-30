import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_identity.dart';
import 'auth_credential_store.dart';
import 'device_identity_service.dart';
import '../config/api_keys.dart';
import '../config/config.dart';
import '../providers/notification_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/saved_items_provider.dart';
import '../providers/wallet_provider.dart';
import '../features/map/session/kubus_map_session_memory.dart';
import 'backend_api_service.dart';
import 'onboarding_state_service.dart';
import 'push_notification_service.dart';
import 'socket_service.dart';
import 'pending_action_service.dart';
import 'profile_package_service.dart';
import 'telemetry/telemetry_service.dart';

/// Centralized storage and side-effect helpers for settings.
class SettingsService {
  static const int defaultAutoLockSeconds = 300;
  static const String showAnimalsPreferenceKey = 'showAnimals';
  static final ValueNotifier<bool> showAnimals = ValueNotifier<bool>(true);

  /// Stored labels and durations shared by Settings UI and legacy migration.
  static const Map<String, int> autoLockSecondsByLabel = <String, int>{
    'Immediately': -1,
    '10 seconds': 10,
    '30 seconds': 30,
    '1 minute': 60,
    '5 minutes': 300,
    '15 minutes': 900,
    '30 minutes': 1800,
    '1 hour': 3600,
    '3 hours': 10800,
    '6 hours': 21600,
    '12 hours': 43200,
    '1 day': 86400,
    'Never': 0,
  };

  static int? tryAutoLockSecondsForLabel(String label) {
    final normalized = label.trim().toLowerCase();
    for (final entry in autoLockSecondsByLabel.entries) {
      if (entry.key.toLowerCase() == normalized) {
        return entry.value;
      }
    }
    return null;
  }

  static int? autoLockSecondsForLabel(String label) {
    final seconds = tryAutoLockSecondsForLabel(label);
    assert(seconds != null, 'Unknown auto-lock label: $label');
    return seconds;
  }

  static const List<String> _retiredPreferenceKeys = [
    'accountType',
    'twoFactorAuth',
    'sessionTimeout',
    'loginNotifications',
    'dataRetention',
  ];

  /// Load settings from SharedPreferences with safe defaults.
  static Future<SettingsState> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    showAnimals.value = prefs.getBool(showAnimalsPreferenceKey) ?? true;
    for (final key in _retiredPreferenceKeys) {
      await prefs.remove(key);
    }
    await prefs.remove(ApiKeys.retiredSolanaNetworkPreferenceKey);
    await prefs.setString('networkSelection', ApiKeys.defaultSolanaNetwork);
    return SettingsState.fromPrefs(prefs);
  }

  /// Loads the device-wide gang preference without refreshing account settings.
  static Future<bool> loadShowAnimals() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getBool(showAnimalsPreferenceKey) ?? true;
      showAnimals.value = value;
      return value;
    } catch (_) {
      return showAnimals.value;
    }
  }

  /// Stores the device-wide gang preference and notifies its current readers.
  static Future<bool> setShowAnimals(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = await _storeOrTakeBack(
        prefs,
        () => prefs.setBool(showAnimalsPreferenceKey, enabled),
      );
      if (stored) {
        showAnimals.value = prefs.getBool(showAnimalsPreferenceKey) ?? enabled;
      }
      return stored;
    } catch (_) {
      return false;
    }
  }

  /// Persist the provided settings snapshot.
  static Future<void> saveSettings(SettingsState state) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('pushNotifications', state.pushNotifications);
    await prefs.setBool('marketingEmails', state.marketingEmails);
    if (tryAutoLockSecondsForLabel(state.autoLockTime) != null) {
      await prefs.setString('autoLockTime', state.autoLockTime);
      await prefs.setInt('autoLockSeconds', state.autoLockSeconds);
    }
    await prefs.setBool('requirePin', state.requirePin);
    await prefs.setBool('biometricAuth', state.biometricAuth);
    await prefs.setBool('biometricsDeclined', state.biometricsDeclined);
    await prefs.setBool('useBiometricsOnUnlock', state.useBiometricsOnUnlock);

    await prefs.setBool(
      'skipOnboardingForReturningUsers',
      state.skipOnboarding,
    );

    if (AppConfig.web3Enabled) {
      await prefs.setString('networkSelection', ApiKeys.defaultSolanaNetwork);
      await prefs.remove(ApiKeys.retiredSolanaNetworkPreferenceKey);
      await prefs.setBool('autoBackup', state.autoBackup);
    }
  }

  static Future<bool> setSkipOnboarding(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    return _storeOrTakeBack(
        prefs, () => prefs.setBool('skipOnboardingForReturningUsers', enabled));
  }

  static Future<void> setPushNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    // The alert gate reads this value, so it has to be the stored one.
    final stored = await _storeOrTakeBack(
      prefs,
      () => prefs.setBool('pushNotifications', enabled),
    );
    if (!stored) {
      throw StateError('Could not store the device notification preference.');
    }
  }

  /// SharedPreferences changes its cache before the write: after a write that
  /// was not stored, this takes back the values that really are.
  static Future<bool> _storeOrTakeBack(
    SharedPreferences prefs,
    Future<bool> Function() write,
  ) async {
    var stored = false;
    try {
      stored = await write();
    } finally {
      if (!stored) {
        try {
          await prefs.reload();
        } catch (_) {}
      }
    }
    return stored;
  }

  static const String _legacyChoiceResolvedAccountsKey =
      'profileVisibilityResolvedAccounts';

  /// The earlier "private" or "friends" choice was stored for the device and
  /// names no account, so one account's answer never speaks for another.
  /// Returns the accounts it is settled for, or null when there is no such
  /// choice on this device.
  static Future<Set<String>?> legacyPrivateProfileResolvedAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final visibility =
        prefs.getString('profileVisibility')?.trim().toLowerCase();
    if (visibility != 'private' && visibility != 'friends') return null;
    return <String>{
      ...?prefs.getStringList(_legacyChoiceResolvedAccountsKey),
    };
  }

  /// Privacy actions belong to the signed-in account, including across token
  /// refreshes that keep the same account key. Another account's sign-in ends
  /// them when it starts, not when its credential has been stored.
  static bool isCurrentAccountProfileSession(
    ProfileProvider profileProvider, {
    required String accountKey,
  }) {
    final backend = BackendApiService();
    return profileProvider.isSignedIn &&
        backend.hasAuthSession &&
        backend.authAccountKey == accountKey &&
        backend.isSessionOfAccount(accountKey);
  }

  static Future<bool> hasLegacyPrivateProfileChoiceForSession(
    ProfileProvider profileProvider, {
    required String accountKey,
  }) async {
    bool isCurrent() => isCurrentAccountProfileSession(
          profileProvider,
          accountKey: accountKey,
        );
    if (!isCurrent()) return false;
    try {
      final resolved = await legacyPrivateProfileResolvedAccounts();
      return isCurrent() && resolved != null && !resolved.contains(accountKey);
    } catch (_) {
      return false;
    }
  }

  /// Settles the device choice for this account only, and only while the
  /// account still has the expected server-confirmed privacy state.
  static Future<bool> resolveLegacyPrivateProfileChoiceForSession(
    ProfileProvider profileProvider, {
    required String accountKey,
    required bool expectedPrivate,
  }) async {
    bool isCurrent() =>
        isCurrentAccountProfileSession(
          profileProvider,
          accountKey: accountKey,
        ) &&
        profileProvider.confirmedPrivateProfile == expectedPrivate;
    if (!isCurrent()) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final resolved = await legacyPrivateProfileResolvedAccounts();
      if (!isCurrent()) return false;
      if (resolved == null || resolved.contains(accountKey)) return true;
      return await _storeOrTakeBack(
        prefs,
        () => prefs.setStringList(
          _legacyChoiceResolvedAccountsKey,
          <String>[...resolved, accountKey],
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// Load-modify-save of the stored settings for a single change. Returns the
  /// stored state read back after the write, so callers can confirm it stuck.
  static Future<SettingsState> updateStoredSettings(
    SettingsState Function(SettingsState current) change,
  ) async {
    final current = await loadSettings();
    final next = change(current);
    final prefs = await SharedPreferences.getInstance();
    // Never replay an unrelated preference from an earlier snapshot. The
    // duration is authoritative. Only update its label after it was stored.
    try {
      if (next.autoLockTime != current.autoLockTime ||
          next.autoLockSeconds != current.autoLockSeconds) {
        final previousSeconds = prefs.getInt('autoLockSeconds');
        if (tryAutoLockSecondsForLabel(next.autoLockTime) !=
                next.autoLockSeconds ||
            !await _storeOrTakeBack(prefs,
                () => prefs.setInt('autoLockSeconds', next.autoLockSeconds))) {
          return SettingsState.fromPrefs(prefs);
        }
        var labelStored = false;
        try {
          labelStored = await _storeOrTakeBack(
              prefs, () => prefs.setString('autoLockTime', next.autoLockTime));
        } finally {
          if (!labelStored &&
              prefs.getInt('autoLockSeconds') == next.autoLockSeconds) {
            await _storeOrTakeBack(
                prefs,
                () => previousSeconds == null
                    ? prefs.remove('autoLockSeconds')
                    : prefs.setInt('autoLockSeconds', previousSeconds));
          }
        }
        if (!labelStored) return SettingsState.fromPrefs(prefs);
      }
      for (final (key, before, after) in [
        ('requirePin', current.requirePin, next.requirePin),
        (
          'biometricsDeclined',
          current.biometricsDeclined,
          next.biometricsDeclined
        ),
        (
          'useBiometricsOnUnlock',
          current.useBiometricsOnUnlock,
          next.useBiometricsOnUnlock
        ),
        ('biometricAuth', current.biometricAuth, next.biometricAuth),
        (
          'pushNotifications',
          current.pushNotifications,
          next.pushNotifications
        ),
        ('marketingEmails', current.marketingEmails, next.marketingEmails),
        (
          'skipOnboardingForReturningUsers',
          current.skipOnboarding,
          next.skipOnboarding
        ),
        ('autoBackup', current.autoBackup, next.autoBackup),
      ]) {
        if (before != after &&
            !await _storeOrTakeBack(prefs, () => prefs.setBool(key, after))) {
          break;
        }
      }
    } catch (_) {
      // _storeOrTakeBack has already restored the preferences cache.
    }
    return SettingsState.fromPrefs(prefs);
  }

  /// Keeps the stored security fields in [state] instead of the values a
  /// (possibly stale) settings screen holds. Each security field is written only
  /// by its own change handler, so a generic save never writes it back.
  static SettingsState withStoredSecurityFields(
    SettingsState state,
    SettingsState stored,
  ) {
    return state.copyWith(
      requirePin: stored.requirePin,
      biometricAuth: stored.biometricAuth,
      biometricsDeclined: stored.biometricsDeclined,
      autoLockTime: stored.autoLockTime,
      autoLockSeconds: stored.autoLockSeconds,
    );
  }

  /// True when moving the auto-lock from [current] to [next] lengthens the
  /// lock or removes it. Seconds: negative is "immediately", 0 is "never".
  static bool isAutoLockLoosening(int current, int next) =>
      _autoLockStrictness(next) > _autoLockStrictness(current);

  static int _autoLockStrictness(int seconds) {
    if (seconds < 0) return -1;
    if (seconds == 0) return 1 << 40; // never locks automatically
    return seconds;
  }

  /// Clear all local session/auth data and disconnect wallet.
  ///
  /// With [preserveWallet] the account session still ends in full, but the
  /// local wallet (its connection, cached recovery phrase and persisted
  /// identity) is left exactly as it was. Used when the backend, not the user,
  /// ended the session (a suspended account).
  static Future<bool> logout({
    required WalletProvider walletProvider,
    required BackendApiService backendApi,
    NotificationProvider? notificationProvider,
    ProfileProvider? profileProvider,
    SavedItemsProvider? savedItemsProvider,
    bool preserveWallet = false,
    bool endBrowserSession = true,
  }) async {
    var browserSessionRevoked = false;
    KubusMapSessionMemory.clearAll();
    final browserSessionEnded = endBrowserSession
        ? backendApi.endBrowserSessionForLogout()
        : Future<bool>.value(true);
    unawaited(backendApi.clearAuth().catchError((Object _) {}));
    final cleanup =
        AccountIdentity.runCleanup(AccountCleanupKind.signOut, () async {
      browserSessionRevoked = await _logoutInCleanup(
        walletProvider: walletProvider,
        backendApi: backendApi,
        browserSessionEnded: browserSessionEnded,
        notificationProvider: notificationProvider,
        profileProvider: profileProvider,
        savedItemsProvider: savedItemsProvider,
        preserveWallet: preserveWallet,
      );
    });
    try {
      await cleanup.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      return false;
    }
    return browserSessionRevoked;
  }

  static Future<bool> _logoutInCleanup({
    required WalletProvider walletProvider,
    required BackendApiService backendApi,
    required Future<bool> browserSessionEnded,
    NotificationProvider? notificationProvider,
    ProfileProvider? profileProvider,
    SavedItemsProvider? savedItemsProvider,
    bool preserveWallet = false,
  }) async {
    final clearedEpoch = backendApi.authSessionEpoch;
    bool stillOwnsCleanup() => backendApi.authSessionEpoch == clearedEpoch;

    await backendApi.clearAuthWithinCleanup();
    if (!stillOwnsCleanup()) return false;
    final browserSessionRevoked = await browserSessionEnded.timeout(
      const Duration(seconds: 5),
      onTimeout: () => false,
    );
    if (!stillOwnsCleanup()) return false;
    // Cached public profile packages, in memory and persisted, belong to the
    // session that is ending; the next sign-in starts with none.
    await ProfilePackageService.clearForSignOut();
    if (!stillOwnsCleanup()) return false;
    // The socket still holds the signed-out token; close it so neither a
    // reconnect nor a new handshake can carry that token.
    SocketService().disconnect();
    notificationProvider?.reset();
    profileProvider?.signOut();
    if (!stillOwnsCleanup()) return false;
    await savedItemsProvider?.resetForLogout();
    if (!stillOwnsCleanup()) return false;
    // The next sign-in waits for this clean-up; the device's notification
    // service must not be able to hold it up.
    try {
      await PushNotificationService()
          .cancelAllNotifications()
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (!stillOwnsCleanup()) return false;

    if (preserveWallet) {
      await walletProvider.clearAccountSessionKeepWallet();
    } else {
      await walletProvider.disconnectWallet(
        preserveAuthenticatedWallet: false,
        withinCleanup: true,
      );
    }
    if (!stillOwnsCleanup()) return false;

    var keepLocalSecurity = preserveWallet;
    if (!preserveWallet) {
      final cleanupClock = Stopwatch()..start();
      const cleanupLimit = Duration(seconds: 3);
      Duration remaining() {
        final left = cleanupLimit - cleanupClock.elapsed;
        return left.isNegative ? Duration.zero : left;
      }

      // The app-lock switches always turn off on voluntary sign-out. Keep an
      // owed marker if phrase, hash or counter cleanup did not finish.
      keepLocalSecurity = await _cachedMnemonicMayRemain(walletProvider);
      if (!stillOwnsCleanup()) return false;
      if (keepLocalSecurity) {
        try {
          await walletProvider.markLocalSecurityPurgeOwed();
        } catch (error) {
          AppConfig.debugPrint(
            'SettingsService.logout: local lock cleanup marker failed (${error.runtimeType})',
          );
        }
      } else {
        var pinCleanupFailed = false;
        try {
          await walletProvider.clearPin(timeout: remaining());
        } catch (_) {
          pinCleanupFailed = true;
        }
        try {
          keepLocalSecurity = pinCleanupFailed ||
              await walletProvider.hasStoredPinOrThrow().timeout(remaining());
        } catch (_) {
          keepLocalSecurity = true;
        }
        if (keepLocalSecurity) {
          try {
            await walletProvider.markLocalSecurityPurgeOwed();
          } catch (error) {
            AppConfig.debugPrint(
              'SettingsService.logout: local lock cleanup marker failed (${error.runtimeType})',
            );
          }
        }
      }
    }

    final prefs = await SharedPreferences.getInstance();
    if (!stillOwnsCleanup()) return false;
    final removeKeys = <String>{
      'jwt_token',
      'token',
      'auth_token',
      'authToken',
      'refresh_token',
      'refreshToken',
      'auth_refresh_token',
      'authRefreshToken',
      if (AppConfig.web3Enabled && !preserveWallet) ...const [
        'wallet_address',
        'wallet',
        'walletAddress',
        'has_wallet',
      ],
      if (!preserveWallet) ..._localSecuritySwitchPreferences,
      if (!preserveWallet && !keepLocalSecurity)
        WalletProvider.localSecurityPurgeOwedKey,
      'user_id',
      PreferenceKeys.hasCompletedAuthOnboarding,
      'notification_permission_granted',
      'last_inactive_ts',
      // Profile privacy mirrors hold the previous account's preferences. The
      // profile provider reads them before the next account's profile loads.
      // A remembered activation intent belongs to the session that captured
      // it. Leaving it behind would offer the previous user's pending Save or
      // Follow to whoever signs in next on this device.
      PendingActionService.storageKey,
    };
    for (final key in removeKeys) {
      if (!stillOwnsCleanup()) return false;
      if (key == WalletProvider.localSecurityPurgeOwedKey) {
        try {
          if (!await prefs.remove(key)) {
            await prefs.reload();
            AppConfig.debugPrint(
              'SettingsService.logout: local security purge is not finished',
            );
          }
        } catch (error) {
          try {
            await prefs.reload();
          } catch (_) {}
          AppConfig.debugPrint(
            'SettingsService.logout: local security purge is not finished '
            '(${error.runtimeType})',
          );
        }
        continue;
      }
      await prefs.remove(key);
    }
    if (!stillOwnsCleanup()) return false;
    await const PendingActionService().clearCompletionMarkers(prefs: prefs);
    if (!stillOwnsCleanup()) return false;

    // Telemetry must stop attributing events to the account that just left.
    TelemetryService().setActorUserId(null);
    if (!stillOwnsCleanup()) return false;
    try {
      await TelemetryService()
          .rotateSession()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      debugPrint('SettingsService.logout: telemetry rotation is pending');
    }

    // Keep onboarding state intact on logout so returning users are not
    // forced through onboarding again unless they explicitly reset it.
    return browserSessionRevoked;
  }

  /// Clear as much local state as possible while preserving secure wallet storage.
  static Future<bool> resetApp({
    required WalletProvider walletProvider,
    required BackendApiService backendApi,
    NotificationProvider? notificationProvider,
    ProfileProvider? profileProvider,
  }) async {
    var browserSessionRevoked = false;
    KubusMapSessionMemory.clearAll();
    final browserSessionEnded = backendApi.endBrowserSessionForLogout();
    unawaited(backendApi.clearAuth().catchError((Object _) {}));
    final cleanup =
        AccountIdentity.runCleanup(AccountCleanupKind.reset, () async {
      browserSessionRevoked = await _logoutInCleanup(
        walletProvider: walletProvider,
        backendApi: backendApi,
        browserSessionEnded: browserSessionEnded,
        notificationProvider: notificationProvider,
        profileProvider: profileProvider,
      );
      final resetEpoch = backendApi.authSessionEpoch;
      bool stillOwnsReset() => backendApi.authSessionEpoch == resetEpoch;
      if (!stillOwnsReset()) return;
      await _clearPreferencesKeepingPendingPurge(
        walletProvider: walletProvider,
        isCurrent: stillOwnsReset,
      );
      if (!stillOwnsReset()) return;
      final prefs = await SharedPreferences.getInstance();
      if (!stillOwnsReset()) return;
      await OnboardingStateService.reset(
        prefs: prefs,
        isCurrent: stillOwnsReset,
      );
    });
    try {
      await cleanup.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      return false;
    }
    return browserSessionRevoked;
  }

  /// Clears preferences while keeping owed local security and phrase cleanup
  /// markers alive. Without them, the next start could use retained material.
  static Future<void> _clearPreferencesKeepingPendingPurge({
    required WalletProvider walletProvider,
    bool Function()? isCurrent,
  }) async {
    bool current() => isCurrent?.call() ?? true;
    final prefs = await SharedPreferences.getInstance();
    if (!current()) return;
    final cleanupAlreadyOwed =
        prefs.getBool(WalletProvider.localSecurityPurgeOwedKey) == true;
    final keepLocalSecurity =
        cleanupAlreadyOwed || await _cachedMnemonicMayRemain(walletProvider);
    if (!current()) return;
    if (keepLocalSecurity) {
      await prefs.setBool(WalletProvider.localSecurityPurgeOwedKey, true);
    }
    if (!AppConfig.web3Enabled) {
      final preservedWalletKeys =
          prefs.getKeys().where(_isStorePreservedWalletPreference).toSet();
      final keepBrowserLogout =
          prefs.getBool(PreferenceKeys.browserSessionPendingLogoutV1) == true;
      for (final key in prefs.getKeys()) {
        if (!current()) return;
        if (preservedWalletKeys.contains(key) ||
            key == AuthCredentialStore.revokedKey ||
            key == PreferenceKeys.browserSessionAdoptionStartedV1 ||
            (keepLocalSecurity &&
                key == WalletProvider.localSecurityPurgeOwedKey) ||
            (keepBrowserLogout &&
                key == PreferenceKeys.browserSessionPendingLogoutV1)) {
          continue;
        }
        await prefs.remove(key);
      }
      if (!current()) return;
      await DeviceIdentityService.instance.forget();
      return;
    }
    final keepPurge =
        prefs.getBool(WalletProvider.pendingMnemonicPurgeKey) == true ||
            keepLocalSecurity;
    final keepBrowserLogout =
        prefs.getBool(PreferenceKeys.browserSessionPendingLogoutV1) == true;
    if (keepPurge) {
      if (!current()) return;
      await prefs.setBool(WalletProvider.pendingMnemonicPurgeKey, true);
    }
    // Other tabs read this store meanwhile, so what stays is never taken away,
    // not even for a moment. Without the adoption mark another tab takes a
    // cookie whose sign-out never reached the server for a session from before
    // the update.
    final kept = <String>{
      AuthCredentialStore.revokedKey,
      PreferenceKeys.browserSessionAdoptionStartedV1,
      if (keepLocalSecurity) WalletProvider.localSecurityPurgeOwedKey,
      if (keepPurge) WalletProvider.pendingMnemonicPurgeKey,
      if (keepPurge) PreferenceKeys.linkWalletMadeForV1,
      if (keepBrowserLogout) PreferenceKeys.browserSessionPendingLogoutV1,
    };
    for (final key in prefs.getKeys()) {
      if (!current()) return;
      if (!kept.contains(key)) await prefs.remove(key);
    }
    if (!current()) return;
    await DeviceIdentityService.instance.forget();
  }

  /// A phrase that cannot be looked for counts as one that remains.
  static Future<bool> _cachedMnemonicMayRemain(
    WalletProvider walletProvider,
  ) async {
    try {
      if (!AppConfig.web3Enabled) {
        // The provider of this build never looks, but it also deletes nothing:
        // a phrase from an earlier build is still there.
        final phrase = await const FlutterSecureStorage()
            .read(key: 'cached_mnemonic')
            .timeout(const Duration(seconds: 3));
        return (phrase ?? '').isNotEmpty;
      }
      return await walletProvider.cachedMnemonicMayRemain();
    } catch (_) {
      return true;
    }
  }

  static const Set<String> _localSecuritySwitchPreferences = <String>{
    'requirePin',
    'biometricAuth',
    'useBiometricsOnUnlock',
    'biometricsDeclined',
    'autoLockSeconds',
    'autoLockTime',
    'lock_timeout_seconds',
  };

  static bool _isStorePreservedWalletPreference(String key) {
    final normalized = key.toLowerCase();
    return normalized.startsWith('wallet') ||
        normalized == 'has_wallet' ||
        normalized == 'autobackup' ||
        normalized == 'userealblockchain' ||
        normalized == 'networkselection' ||
        normalized == 'selected_network' ||
        normalized == WalletProvider.pendingMnemonicPurgeKey ||
        normalized.startsWith('public_action_outbox_v1_') ||
        normalized == 'promotion_pending_kub8_payment_v1' ||
        normalized.startsWith('user_persona_') ||
        normalized.startsWith('notification_preference_') ||
        key.startsWith('${PreferenceKeys.pendingAuthOnboarding}:wallet:') ||
        key == PreferenceKeys.linkWalletMadeForV1 ||
        key == OnboardingStateService.capabilityScopeKey;
  }

  /// Test seam for the prefs-clearing step of [resetApp].
  @visibleForTesting
  static Future<void> clearPreferencesKeepingPendingPurgeForTesting({
    required WalletProvider walletProvider,
    bool Function()? isCurrent,
  }) =>
      _clearPreferencesKeepingPendingPurge(
        walletProvider: walletProvider,
        isCurrent: isCurrent,
      );
}

class SettingsState {
  final bool pushNotifications;
  final bool marketingEmails;

  final String autoLockTime;
  final int autoLockSeconds;
  final bool requirePin;
  final bool biometricAuth;
  final bool biometricsDeclined;
  final bool useBiometricsOnUnlock;

  final bool skipOnboarding;

  final bool autoBackup;

  const SettingsState({
    required this.pushNotifications,
    required this.marketingEmails,
    required this.autoLockTime,
    required this.autoLockSeconds,
    required this.requirePin,
    required this.biometricAuth,
    required this.biometricsDeclined,
    required this.useBiometricsOnUnlock,
    required this.skipOnboarding,
    required this.autoBackup,
  });

  factory SettingsState.defaults() {
    return SettingsState(
      pushNotifications: true,
      marketingEmails: false,
      autoLockTime: '5 minutes',
      autoLockSeconds: SettingsService.autoLockSecondsByLabel['5 minutes']!,
      requirePin: false,
      biometricAuth: false,
      biometricsDeclined: false,
      useBiometricsOnUnlock: true,
      skipOnboarding: AppConfig.skipOnboardingForReturningUsers,
      autoBackup: AppConfig.web3Enabled,
    );
  }

  factory SettingsState.fromPrefs(SharedPreferences prefs) {
    final defaults = SettingsState.defaults();

    final storedAutoLockLabel =
        prefs.getString('autoLockTime') ?? defaults.autoLockTime;
    final storedAutoLockSeconds = prefs.getInt('autoLockSeconds') ??
        SettingsService.tryAutoLockSecondsForLabel(storedAutoLockLabel) ??
        SettingsService.defaultAutoLockSeconds;

    return SettingsState(
      pushNotifications:
          prefs.getBool('pushNotifications') ?? defaults.pushNotifications,
      marketingEmails:
          prefs.getBool('marketingEmails') ?? defaults.marketingEmails,
      autoLockTime: storedAutoLockLabel,
      autoLockSeconds: storedAutoLockSeconds,
      requirePin: prefs.getBool('requirePin') ?? defaults.requirePin,
      biometricAuth: prefs.getBool('biometricAuth') ?? defaults.biometricAuth,
      biometricsDeclined:
          prefs.getBool('biometricsDeclined') ?? defaults.biometricsDeclined,
      useBiometricsOnUnlock: prefs.getBool('useBiometricsOnUnlock') ??
          defaults.useBiometricsOnUnlock,
      skipOnboarding: prefs.getBool('skipOnboardingForReturningUsers') ??
          defaults.skipOnboarding,
      autoBackup: AppConfig.web3Enabled
          ? prefs.getBool('autoBackup') ?? defaults.autoBackup
          : false,
    );
  }

  SettingsState copyWith({
    bool? pushNotifications,
    bool? marketingEmails,
    String? autoLockTime,
    int? autoLockSeconds,
    bool? requirePin,
    bool? biometricAuth,
    bool? biometricsDeclined,
    bool? useBiometricsOnUnlock,
    bool? skipOnboarding,
    bool? autoBackup,
  }) {
    return SettingsState(
      pushNotifications: pushNotifications ?? this.pushNotifications,
      marketingEmails: marketingEmails ?? this.marketingEmails,
      autoLockTime: autoLockTime ?? this.autoLockTime,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      requirePin: requirePin ?? this.requirePin,
      biometricAuth: biometricAuth ?? this.biometricAuth,
      biometricsDeclined: biometricsDeclined ?? this.biometricsDeclined,
      useBiometricsOnUnlock:
          useBiometricsOnUnlock ?? this.useBiometricsOnUnlock,
      skipOnboarding: skipOnboarding ?? this.skipOnboarding,
      autoBackup: autoBackup ?? this.autoBackup,
    );
  }
}
