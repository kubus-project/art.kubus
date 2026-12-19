import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  static const Set<String> _criticalWalletKeys = {
    'has_wallet',
    'wallet_address',
    'wallet',
    'walletAddress',
    'private_key',
    'mnemonic',
    'cached_mnemonic',
    'cached_mnemonic_ts',
  };

  /// Load settings from SharedPreferences with safe defaults.
  static Future<SettingsState> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in _retiredPreferenceKeys) {
      await prefs.remove(key);
    }
    await prefs.remove(ApiKeys.retiredSolanaNetworkPreferenceKey);
    await prefs.setString('networkSelection', ApiKeys.defaultSolanaNetwork);
    return SettingsState.fromPrefs(prefs);
  }

  /// Persist the provided settings snapshot.
  static Future<void> saveSettings(SettingsState state) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('pushNotifications', state.pushNotifications);
    await prefs.setBool('emailNotifications', state.emailNotifications);
    await prefs.setBool('marketingEmails', state.marketingEmails);
    await prefs.setBool('dataCollection', state.dataCollection);
    await prefs.setBool('personalizedAds', state.personalizedAds);
    await prefs.setBool('locationTracking', state.locationTracking);

    if (tryAutoLockSecondsForLabel(state.autoLockTime) != null) {
      await prefs.setString('autoLockTime', state.autoLockTime);
      await prefs.setInt('autoLockSeconds', state.autoLockSeconds);
    }
    await prefs.setBool('requirePin', state.requirePin);
    await prefs.setBool('biometricAuth', state.biometricAuth);
    await prefs.setBool('biometricsDeclined', state.biometricsDeclined);
    await prefs.setBool('useBiometricsOnUnlock', state.useBiometricsOnUnlock);
    await prefs.setBool('privacyMode', state.privacyMode);

    await prefs.setBool(
        'skipOnboardingForReturningUsers', state.skipOnboarding);

    await prefs.setString('networkSelection', ApiKeys.defaultSolanaNetwork);
    await prefs.remove(ApiKeys.retiredSolanaNetworkPreferenceKey);
    await prefs.setBool('autoBackup', state.autoBackup);

    await prefs.setString('profileVisibility', state.profileVisibility);
    await prefs.setBool('showAchievements', state.showAchievements);
    await prefs.setBool('showFriends', state.showFriends);
    await prefs.setBool('allowMessages', state.allowMessages);

    await prefs.setBool('publicProfile', state.publicProfile);
  }

  /// Load-modify-save of the stored settings for a single change. Returns the
  /// stored state read back after the write, so callers can confirm it stuck.
  static Future<SettingsState> updateStoredSettings(
    SettingsState Function(SettingsState current) change,
  ) async {
    final current = await loadSettings();
    await saveSettings(change(current));
    return loadSettings();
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

  static Future<void> saveProfileVisibility(String visibility) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profileVisibility', visibility);
  }

  /// Clear non-critical caches while preserving wallet credentials.
  static Future<void> clearNonCriticalCaches(
      {Set<String> preserveKeys = const {}}) async {
    final prefs = await SharedPreferences.getInstance();
    final keep = {..._criticalWalletKeys, ...preserveKeys};
    for (final key in prefs.getKeys()) {
      if (!keep.contains(key)) {
        await prefs.remove(key);
      }
    }
  }

  /// Reset stored permission/service flags (location, camera, notifications, etc.).
  static Future<void> resetPermissionFlags() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      final normalized = key.toLowerCase();
      if (_criticalWalletKeys.contains(key)) continue;
      if (normalized.contains('permission') ||
          normalized.contains('service') ||
          normalized.contains('location') ||
          normalized.contains('camera') ||
          normalized.contains('_requested') ||
          normalized.contains('gps')) {
        await prefs.remove(key);
      }
    }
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
  }) async {
    // First, and synchronous: nothing below may fail before the map's memory of
    // this account (camera, filters, search, selection) is gone.
    KubusMapSessionMemory.clearAll();
    // Web: revoke the browser session (cookie) alongside the local clear.
    final browserSessionEnded = backendApi.endBrowserSessionForLogout();
    await backendApi.clearAuth();
    final browserSessionRevoked = await browserSessionEnded.timeout(
      const Duration(seconds: 5),
      onTimeout: () => false,
    );
    // Cached public profile packages, in memory and persisted, belong to the
    // session that is ending; the next sign-in starts with none.
    await ProfilePackageService.clearForSignOut();
    // The socket still holds the signed-out token; close it so neither a
    // reconnect nor a new handshake can carry that token.
    SocketService().disconnect();
    notificationProvider?.reset();
    profileProvider?.signOut();
    await savedItemsProvider?.resetForLogout();
    try {
      await PushNotificationService().cancelAllNotifications();
    } catch (_) {}

    if (preserveWallet) {
      await walletProvider.clearAccountSessionKeepWallet();
    } else {
      await walletProvider.disconnectWallet(preserveAuthenticatedWallet: false);
    }

    final prefs = await SharedPreferences.getInstance();
    final removeKeys = <String>{
      'jwt_token',
      'token',
      'auth_token',
      'authToken',
      'refresh_token',
      'refreshToken',
      'auth_refresh_token',
      'authRefreshToken',
      if (!preserveWallet) ...const [
        'wallet_address',
        'wallet',
        'walletAddress',
        'has_wallet',
      ],
      'user_id',
      PreferenceKeys.hasCompletedAuthOnboarding,
      'notification_permission_granted',
      'last_inactive_ts',
      'lock_timeout_seconds',
      // Profile privacy mirrors hold the previous account's preferences. The
      // profile provider reads them before the next account's profile loads.
      'private_profile',
      'allow_messages',
      'show_activity_status',
      'show_achievements',
      'showAchievements',
      'share_last_visited_location',
      'show_collection',
      // A remembered activation intent belongs to the session that captured
      // it. Leaving it behind would offer the previous user's pending Save or
      // Follow to whoever signs in next on this device.
      PendingActionService.storageKey,
    };
    for (final key in removeKeys) {
      await prefs.remove(key);
    }
    await const PendingActionService().clearCompletionMarkers(prefs: prefs);

    // Telemetry must stop attributing events to the account that just left.
    TelemetryService().setActorUserId(null);
    await TelemetryService().rotateSession();

    // Keep onboarding state intact on logout so returning users are not
    // forced through onboarding again unless they explicitly reset it.
    return browserSessionRevoked;
  }

  /// Clear as much local state as possible while preserving secure wallet storage.
  static Future<void> resetApp({
    required WalletProvider walletProvider,
    required BackendApiService backendApi,
    NotificationProvider? notificationProvider,
    ProfileProvider? profileProvider,
  }) async {
    await logout(
      walletProvider: walletProvider,
      backendApi: backendApi,
      notificationProvider: notificationProvider,
      profileProvider: profileProvider,
    );
    await _clearPreferencesKeepingPendingPurge(walletProvider: walletProvider);
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.reset(prefs: prefs);
  }

  /// Clears all preferences, but keeps a pending recovery-phrase purge alive
  /// when the phrase may still be in secure storage. Without this, prefs.clear
  /// would delete the flag and the next start could import the phrase.
  static Future<void> _clearPreferencesKeepingPendingPurge({
    required WalletProvider walletProvider,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final keepPurge =
        prefs.getBool(WalletProvider.pendingMnemonicPurgeKey) == true ||
            await walletProvider.cachedMnemonicMayRemain();
    final keepBrowserLogout =
        prefs.getBool(PreferenceKeys.browserSessionPendingLogoutV1) == true;
    await prefs.clear();
    if (keepPurge) {
      await prefs.setBool(WalletProvider.pendingMnemonicPurgeKey, true);
    }
    if (keepBrowserLogout) {
      await prefs.setBool(PreferenceKeys.browserSessionPendingLogoutV1, true);
    }
  }

  /// Test seam for the prefs-clearing step of [resetApp].
  @visibleForTesting
  static Future<void> clearPreferencesKeepingPendingPurgeForTesting({
    required WalletProvider walletProvider,
  }) =>
      _clearPreferencesKeepingPendingPurge(walletProvider: walletProvider);
}

class SettingsState {
  final bool pushNotifications;
  final bool emailNotifications;
  final bool marketingEmails;

  final bool dataCollection;
  final bool personalizedAds;
  final bool locationTracking;

  final String autoLockTime;
  final int autoLockSeconds;
  final bool requirePin;
  final bool biometricAuth;
  final bool biometricsDeclined;
  final bool useBiometricsOnUnlock;
  final bool privacyMode;

  final bool skipOnboarding;

  final bool autoBackup;

  final String profileVisibility;
  final bool showAchievements;
  final bool showFriends;
  final bool allowMessages;

  final bool publicProfile;

  const SettingsState({
    required this.pushNotifications,
    required this.emailNotifications,
    required this.marketingEmails,
    required this.dataCollection,
    required this.personalizedAds,
    required this.locationTracking,
    required this.autoLockTime,
    required this.autoLockSeconds,
    required this.requirePin,
    required this.biometricAuth,
    required this.biometricsDeclined,
    required this.useBiometricsOnUnlock,
    required this.privacyMode,
    required this.skipOnboarding,
    required this.autoBackup,
    required this.profileVisibility,
    required this.showAchievements,
    required this.showFriends,
    required this.allowMessages,
    required this.publicProfile,
  });

  factory SettingsState.defaults() {
    return SettingsState(
      pushNotifications: true,
      emailNotifications: true,
      marketingEmails: false,
      dataCollection: true,
      personalizedAds: true,
      locationTracking: true,
      autoLockTime: '5 minutes',
      autoLockSeconds: SettingsService.autoLockSecondsByLabel['5 minutes']!,
      requirePin: false,
      biometricAuth: false,
      biometricsDeclined: false,
      useBiometricsOnUnlock: true,
      privacyMode: false,
      skipOnboarding: AppConfig.skipOnboardingForReturningUsers,
      autoBackup: true,
      profileVisibility: 'Public',
      showAchievements: true,
      showFriends: true,
      allowMessages: true,
      publicProfile: true,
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
      emailNotifications:
          prefs.getBool('emailNotifications') ?? defaults.emailNotifications,
      marketingEmails:
          prefs.getBool('marketingEmails') ?? defaults.marketingEmails,
      dataCollection:
          prefs.getBool('dataCollection') ?? defaults.dataCollection,
      personalizedAds:
          prefs.getBool('personalizedAds') ?? defaults.personalizedAds,
      locationTracking:
          prefs.getBool('locationTracking') ?? defaults.locationTracking,
      autoLockTime: storedAutoLockLabel,
      autoLockSeconds: storedAutoLockSeconds,
      requirePin: prefs.getBool('requirePin') ?? defaults.requirePin,
      biometricAuth: prefs.getBool('biometricAuth') ?? defaults.biometricAuth,
      biometricsDeclined:
          prefs.getBool('biometricsDeclined') ?? defaults.biometricsDeclined,
      useBiometricsOnUnlock: prefs.getBool('useBiometricsOnUnlock') ??
          defaults.useBiometricsOnUnlock,
      privacyMode: prefs.getBool('privacyMode') ?? defaults.privacyMode,
      skipOnboarding: prefs.getBool('skipOnboardingForReturningUsers') ??
          defaults.skipOnboarding,
      autoBackup: prefs.getBool('autoBackup') ?? defaults.autoBackup,
      profileVisibility:
          prefs.getString('profileVisibility') ?? defaults.profileVisibility,
      showAchievements:
          prefs.getBool('showAchievements') ?? defaults.showAchievements,
      showFriends: prefs.getBool('showFriends') ?? defaults.showFriends,
      allowMessages: prefs.getBool('allowMessages') ?? defaults.allowMessages,
      publicProfile: prefs.getBool('publicProfile') ?? defaults.publicProfile,
    );
  }

  SettingsState copyWith({
    bool? pushNotifications,
    bool? emailNotifications,
    bool? marketingEmails,
    bool? dataCollection,
    bool? personalizedAds,
    bool? locationTracking,
    String? autoLockTime,
    int? autoLockSeconds,
    bool? requirePin,
    bool? biometricAuth,
    bool? biometricsDeclined,
    bool? useBiometricsOnUnlock,
    bool? privacyMode,
    bool? skipOnboarding,
    bool? autoBackup,
    String? profileVisibility,
    bool? showAchievements,
    bool? showFriends,
    bool? allowMessages,
    bool? publicProfile,
  }) {
    return SettingsState(
      pushNotifications: pushNotifications ?? this.pushNotifications,
      emailNotifications: emailNotifications ?? this.emailNotifications,
      marketingEmails: marketingEmails ?? this.marketingEmails,
      dataCollection: dataCollection ?? this.dataCollection,
      personalizedAds: personalizedAds ?? this.personalizedAds,
      locationTracking: locationTracking ?? this.locationTracking,
      autoLockTime: autoLockTime ?? this.autoLockTime,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      requirePin: requirePin ?? this.requirePin,
      biometricAuth: biometricAuth ?? this.biometricAuth,
      biometricsDeclined: biometricsDeclined ?? this.biometricsDeclined,
      useBiometricsOnUnlock:
          useBiometricsOnUnlock ?? this.useBiometricsOnUnlock,
      privacyMode: privacyMode ?? this.privacyMode,
      skipOnboarding: skipOnboarding ?? this.skipOnboarding,
      autoBackup: autoBackup ?? this.autoBackup,
      profileVisibility: profileVisibility ?? this.profileVisibility,
      showAchievements: showAchievements ?? this.showAchievements,
      showFriends: showFriends ?? this.showFriends,
      allowMessages: allowMessages ?? this.allowMessages,
      publicProfile: publicProfile ?? this.publicProfile,
    );
  }
}
