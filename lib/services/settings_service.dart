import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static Future<SettingsState> loadSettings({String? fallbackNetwork}) async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsState.fromPrefs(prefs, fallbackNetwork: fallbackNetwork);
  }

  /// Persist the provided settings snapshot.
  static Future<void> saveSettings(SettingsState state) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('pushNotifications', state.pushNotifications);
    await prefs.setBool('emailNotifications', state.emailNotifications);
    await prefs.setBool('marketingEmails', state.marketingEmails);
    await prefs.setBool('loginNotifications', state.loginNotifications);

    await prefs.setBool('dataCollection', state.dataCollection);
    await prefs.setBool('personalizedAds', state.personalizedAds);
    await prefs.setBool('locationTracking', state.locationTracking);
    await prefs.setString('dataRetention', state.dataRetention);

    await prefs.setBool('twoFactorAuth', state.twoFactorAuth);
    await prefs.setBool('sessionTimeout', state.sessionTimeout);
    await prefs.setString('autoLockTime', state.autoLockTime);
    await prefs.setInt('autoLockSeconds', state.autoLockSeconds);
    await prefs.setBool('loginNotifications', state.loginNotifications);
    await prefs.setBool('requirePin', state.requirePin);
    await prefs.setBool('biometricAuth', state.biometricAuth);
    await prefs.setBool('biometricsDeclined', state.biometricsDeclined);
    await prefs.setBool('useBiometricsOnUnlock', state.useBiometricsOnUnlock);
    await prefs.setBool('privacyMode', state.privacyMode);

    await prefs.setBool(
        'skipOnboardingForReturningUsers', state.skipOnboarding);

    if (AppConfig.web3Enabled) {
      await prefs.setString('networkSelection', state.networkSelection);
    }
    if (AppConfig.web3Enabled) {
      await prefs.setBool('autoBackup', state.autoBackup);
    }

    await prefs.setString('profileVisibility', state.profileVisibility);
    await prefs.setBool('showAchievements', state.showAchievements);
    await prefs.setBool('showFriends', state.showFriends);
    await prefs.setBool('allowMessages', state.allowMessages);

    await prefs.setString('accountType', state.accountType);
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
      if (!keep.contains(key) &&
          (AppConfig.web3Enabled || !_isStorePreservedWalletPreference(key))) {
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
      if (AppConfig.web3Enabled && !preserveWallet) ...const [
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
    if (!AppConfig.web3Enabled) {
      final preservedWalletKeys =
          prefs.getKeys().where(_isStorePreservedWalletPreference).toSet();
      final keepBrowserLogout =
          prefs.getBool(PreferenceKeys.browserSessionPendingLogoutV1) == true;
      for (final key in prefs.getKeys()) {
        if (preservedWalletKeys.contains(key) ||
            (keepBrowserLogout &&
                key == PreferenceKeys.browserSessionPendingLogoutV1)) {
          continue;
        }
        await prefs.remove(key);
      }
      return;
    }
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
        key == OnboardingStateService.capabilityScopeKey;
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
  final bool loginNotifications;

  final bool dataCollection;
  final bool personalizedAds;
  final bool locationTracking;
  final String dataRetention;

  final bool twoFactorAuth;
  final bool sessionTimeout;
  final String autoLockTime;
  final int autoLockSeconds;
  final bool requirePin;
  final bool biometricAuth;
  final bool biometricsDeclined;
  final bool useBiometricsOnUnlock;
  final bool privacyMode;

  final bool skipOnboarding;

  final String networkSelection;
  final bool autoBackup;

  final String profileVisibility;
  final bool showAchievements;
  final bool showFriends;
  final bool allowMessages;

  final String accountType;
  final bool publicProfile;

  const SettingsState({
    required this.pushNotifications,
    required this.emailNotifications,
    required this.marketingEmails,
    required this.loginNotifications,
    required this.dataCollection,
    required this.personalizedAds,
    required this.locationTracking,
    required this.dataRetention,
    required this.twoFactorAuth,
    required this.sessionTimeout,
    required this.autoLockTime,
    required this.autoLockSeconds,
    required this.requirePin,
    required this.biometricAuth,
    required this.biometricsDeclined,
    required this.useBiometricsOnUnlock,
    required this.privacyMode,
    required this.skipOnboarding,
    required this.networkSelection,
    required this.autoBackup,
    required this.profileVisibility,
    required this.showAchievements,
    required this.showFriends,
    required this.allowMessages,
    required this.accountType,
    required this.publicProfile,
  });

  factory SettingsState.defaults({String? fallbackNetwork}) {
    return SettingsState(
      pushNotifications: true,
      emailNotifications: true,
      marketingEmails: false,
      loginNotifications: true,
      dataCollection: true,
      personalizedAds: true,
      locationTracking: true,
      dataRetention: '1 Year',
      twoFactorAuth: false,
      sessionTimeout: true,
      autoLockTime: '5 minutes',
      autoLockSeconds: _autoLockSecondsForLabel('5 minutes'),
      requirePin: false,
      biometricAuth: false,
      biometricsDeclined: false,
      useBiometricsOnUnlock: true,
      privacyMode: false,
      skipOnboarding: AppConfig.skipOnboardingForReturningUsers,
      networkSelection:
          AppConfig.web3Enabled ? fallbackNetwork ?? 'Mainnet' : '',
      autoBackup: true,
      profileVisibility: 'Public',
      showAchievements: true,
      showFriends: true,
      allowMessages: true,
      accountType: 'Standard',
      publicProfile: true,
    );
  }

  factory SettingsState.fromPrefs(SharedPreferences prefs,
      {String? fallbackNetwork}) {
    final defaults = SettingsState.defaults(fallbackNetwork: fallbackNetwork);

    final storedAutoLockLabel =
        prefs.getString('autoLockTime') ?? defaults.autoLockTime;
    final storedAutoLockSeconds = prefs.getInt('autoLockSeconds') ??
        _autoLockSecondsForLabel(storedAutoLockLabel);

    return SettingsState(
      pushNotifications:
          prefs.getBool('pushNotifications') ?? defaults.pushNotifications,
      emailNotifications:
          prefs.getBool('emailNotifications') ?? defaults.emailNotifications,
      marketingEmails:
          prefs.getBool('marketingEmails') ?? defaults.marketingEmails,
      loginNotifications:
          prefs.getBool('loginNotifications') ?? defaults.loginNotifications,
      dataCollection:
          prefs.getBool('dataCollection') ?? defaults.dataCollection,
      personalizedAds:
          prefs.getBool('personalizedAds') ?? defaults.personalizedAds,
      locationTracking:
          prefs.getBool('locationTracking') ?? defaults.locationTracking,
      dataRetention: prefs.getString('dataRetention') ?? defaults.dataRetention,
      twoFactorAuth: prefs.getBool('twoFactorAuth') ?? defaults.twoFactorAuth,
      sessionTimeout:
          prefs.getBool('sessionTimeout') ?? defaults.sessionTimeout,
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
      networkSelection: AppConfig.web3Enabled
          ? prefs.getString('networkSelection') ??
              prefs.getString('selected_network') ??
              defaults.networkSelection
          : '',
      autoBackup: AppConfig.web3Enabled
          ? prefs.getBool('autoBackup') ?? defaults.autoBackup
          : false,
      profileVisibility:
          prefs.getString('profileVisibility') ?? defaults.profileVisibility,
      showAchievements:
          prefs.getBool('showAchievements') ?? defaults.showAchievements,
      showFriends: prefs.getBool('showFriends') ?? defaults.showFriends,
      allowMessages: prefs.getBool('allowMessages') ?? defaults.allowMessages,
      accountType: prefs.getString('accountType') ?? defaults.accountType,
      publicProfile: prefs.getBool('publicProfile') ?? defaults.publicProfile,
    );
  }

  SettingsState copyWith({
    bool? pushNotifications,
    bool? emailNotifications,
    bool? marketingEmails,
    bool? loginNotifications,
    bool? dataCollection,
    bool? personalizedAds,
    bool? locationTracking,
    String? dataRetention,
    bool? twoFactorAuth,
    bool? sessionTimeout,
    String? autoLockTime,
    int? autoLockSeconds,
    bool? requirePin,
    bool? biometricAuth,
    bool? biometricsDeclined,
    bool? useBiometricsOnUnlock,
    bool? privacyMode,
    bool? skipOnboarding,
    String? networkSelection,
    bool? autoBackup,
    String? profileVisibility,
    bool? showAchievements,
    bool? showFriends,
    bool? allowMessages,
    String? accountType,
    bool? publicProfile,
  }) {
    return SettingsState(
      pushNotifications: pushNotifications ?? this.pushNotifications,
      emailNotifications: emailNotifications ?? this.emailNotifications,
      marketingEmails: marketingEmails ?? this.marketingEmails,
      loginNotifications: loginNotifications ?? this.loginNotifications,
      dataCollection: dataCollection ?? this.dataCollection,
      personalizedAds: personalizedAds ?? this.personalizedAds,
      locationTracking: locationTracking ?? this.locationTracking,
      dataRetention: dataRetention ?? this.dataRetention,
      twoFactorAuth: twoFactorAuth ?? this.twoFactorAuth,
      sessionTimeout: sessionTimeout ?? this.sessionTimeout,
      autoLockTime: autoLockTime ?? this.autoLockTime,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      requirePin: requirePin ?? this.requirePin,
      biometricAuth: biometricAuth ?? this.biometricAuth,
      biometricsDeclined: biometricsDeclined ?? this.biometricsDeclined,
      useBiometricsOnUnlock:
          useBiometricsOnUnlock ?? this.useBiometricsOnUnlock,
      privacyMode: privacyMode ?? this.privacyMode,
      skipOnboarding: skipOnboarding ?? this.skipOnboarding,
      networkSelection: networkSelection ?? this.networkSelection,
      autoBackup: autoBackup ?? this.autoBackup,
      profileVisibility: profileVisibility ?? this.profileVisibility,
      showAchievements: showAchievements ?? this.showAchievements,
      showFriends: showFriends ?? this.showFriends,
      allowMessages: allowMessages ?? this.allowMessages,
      accountType: accountType ?? this.accountType,
      publicProfile: publicProfile ?? this.publicProfile,
    );
  }
}

int _autoLockSecondsForLabel(String label) {
  switch (label.toLowerCase()) {
    case 'immediately':
      return -1;
    case '10 seconds':
      return 10;
    case '30 seconds':
      return 30;
    case '1 minute':
      return 60;
    case '5 minutes':
      return 5 * 60;
    case '15 minutes':
      return 15 * 60;
    case '30 minutes':
      return 30 * 60;
    case '1 hour':
      return 60 * 60;
    case '3 hours':
      return 3 * 60 * 60;
    case '6 hours':
      return 6 * 60 * 60;
    case '12 hours':
      return 12 * 60 * 60;
    case '1 day':
      return 24 * 60 * 60;
    case 'never':
      return 0;
    default:
      return 5 * 60;
  }
}
