import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:flutter/material.dart';
// The public mock accepts every write. Use its in-memory platform store to
// simulate refusal, as in notifications_settings_regression_test.dart.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store extends InMemorySharedPreferencesStore {
  _Store() : super.withData({});
  String? refuse;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.$refuse') return false;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Store store;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = _Store();
    SharedPreferencesStorePlatform.instance = store;
  });

  test(
      'Each appearance preference keeps the old value on refusal and can retry',
      () async {
    final theme = ThemeProvider();
    final effects = GlassCapabilitiesProvider();
    final locale = LocaleProvider();
    addTearDown(theme.dispose);
    addTearDown(effects.dispose);
    addTearDown(locale.dispose);
    await Future<void>.delayed(Duration.zero);
    final accent = ThemeProvider.availableAccentColors.last;
    Future<void> check<T>(String key, T Function() read, T target,
        Future<void> Function(T) save) async {
      final old = read();
      expect(old, isNot(target));
      store.refuse = key;
      await expectLater(save(target), throwsStateError);
      expect(read(), old, reason: key);
      store.refuse = null;
      await save(target);
      expect(read(), target, reason: key);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(prefs.containsKey(key), isTrue, reason: key);
    }

    await check('app_theme_mode', () => theme.themeMode, ThemeMode.dark,
        (v) => theme.setThemeMode(v, mustStore: true));
    await check('accent_color', () => theme.selectedAccentChoice, accent,
        (v) => theme.setAccentColor(v, mustStore: true));
    await check(PreferenceKeys.selectedLanguage, () => locale.languageCode,
        'sl', (v) => locale.setLanguageCode(v, mustStore: true));
    await check('kubus_reduce_effects', () => effects.reduceEffectsUserOverride,
        true, effects.setReduceEffects);
  });

  test('Outside Settings a refused theme or language still holds for the visit',
      () async {
    final theme = ThemeProvider();
    final locale = LocaleProvider();
    addTearDown(theme.dispose);
    addTearDown(locale.dispose);
    await Future<void>.delayed(Duration.zero);
    var told = 0;
    theme.addListener(() => told++);
    locale.addListener(() => told++);
    store.refuse = 'app_theme_mode';
    await theme.setThemeMode(ThemeMode.dark);
    store.refuse = 'accent_color';
    final accent = ThemeProvider.availableAccentColors.last;
    await theme.setAccentColor(accent);
    store.refuse = PreferenceKeys.selectedLanguage;
    await locale.setLanguageCode('sl');
    expect(theme.themeMode, ThemeMode.dark);
    expect(theme.selectedAccentChoice, accent);
    expect(locale.languageCode, 'sl');
    expect(told, 3);
  });

  test(
      'Consent stays off across a refused grant or withdrawal and supports retry',
      () async {
    final consent = OptionalAnalyticsConsent.forTesting(
        preferencesGetter: SharedPreferences.getInstance,
        familyContextGetter: () => null);
    final config = ConfigProvider(analyticsConsent: consent);
    addTearDown(consent.dispose);
    addTearDown(config.dispose);
    for (final value in [true, false]) {
      store.refuse = OptionalAnalyticsConsent.prefsKey;
      await config.setEnableAnalytics(value);
      expect(config.enableAnalytics, isFalse);
      expect(config.analyticsChoiceStored, isFalse);
      store.refuse = null;
      await config.setEnableAnalytics(value);
      expect(config.enableAnalytics, value);
      expect(config.analyticsChoiceStored, isTrue);
    }
  });

  test(
      'Security fields, debug onboarding and alerts take back refused writes and retry',
      () async {
    final prefs = await SharedPreferences.getInstance();
    Future<void> check<T>(String key, T Function(SettingsState) read, T target,
        SettingsState Function(SettingsState) update) async {
      final old = read(await SettingsService.loadSettings());
      expect(old, isNot(target));
      store.refuse = key;
      expect(read(await SettingsService.updateStoredSettings(update)), old,
          reason: key);
      store.refuse = null;
      expect(read(await SettingsService.updateStoredSettings(update)), target,
          reason: key);
      await prefs.reload();
      expect(read(await SettingsService.loadSettings()), target, reason: key);
    }

    await check('requirePin', (s) => s.requirePin, true,
        (s) => s.copyWith(requirePin: true));
    await check('biometricAuth', (s) => s.biometricAuth, true,
        (s) => s.copyWith(biometricAuth: true));
    await check('useBiometricsOnUnlock', (s) => s.useBiometricsOnUnlock, false,
        (s) => s.copyWith(useBiometricsOnUnlock: false));
    await check('autoLockSeconds', (s) => s.autoLockSeconds, 60,
        (s) => s.copyWith(autoLockSeconds: 60, autoLockTime: '1 minute'));
    await check('autoLockTime', (s) => s.autoLockSeconds, 30,
        (s) => s.copyWith(autoLockSeconds: 30, autoLockTime: '30 seconds'));
    store.refuse = 'pushNotifications';
    await expectLater(
        SettingsService.setPushNotificationsEnabled(false), throwsStateError);
    expect((await SettingsService.loadSettings()).pushNotifications, true);
    store.refuse = null;
    await SettingsService.setPushNotificationsEnabled(false);
    expect((await SettingsService.loadSettings()).pushNotifications, false);
    store.refuse = 'skipOnboardingForReturningUsers';
    expect(await SettingsService.setSkipOnboarding(false), isFalse);
    store.refuse = null;
    expect(await SettingsService.setSkipOnboarding(false), isTrue);
  });
  test('An unrelated security write preserves the current device preference',
      () async {
    SharedPreferences.setMockInitialValues({'pushNotifications': true});
    final prefs = await SharedPreferences.getInstance();
    late Future<bool> device;
    final result = await SettingsService.updateStoredSettings((state) {
      device = prefs.setBool('pushNotifications', false);
      return state.copyWith(requirePin: true);
    });
    expect(await device, isTrue);
    await prefs.reload();
    expect(prefs.getBool('pushNotifications'), isFalse);
    expect(result.pushNotifications, isFalse);
    expect(result.requirePin, isTrue);
    expect(prefs.containsKey('marketingEmails'), isFalse);
  });
}
