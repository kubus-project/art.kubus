import 'package:art_kubus/services/security/pin_management.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PinStorage implements PinStoragePort {
  String? pin;

  @override
  Future<bool> hasPin() async => pin != null;
  @override
  Future<void> setPin(String value) async => pin = value;
  @override
  Future<void> clearPin() async => pin = null;
  @override
  Future<bool> matchesPin(String value) async => pin == value;
}

class _AllowGate implements PinGatePort {
  @override
  Future<bool> requireSensitiveActionVerification() async => true;
  @override
  Future<void> reloadSettings() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('auto-lock loosening: longer or never is looser, shorter is not', () {
    expect(SettingsService.isAutoLockLoosening(300, 0), isTrue);
    expect(SettingsService.isAutoLockLoosening(300, 3600), isTrue);
    expect(SettingsService.isAutoLockLoosening(60, 300), isTrue);
    expect(SettingsService.isAutoLockLoosening(-1, 10), isTrue);
    expect(SettingsService.isAutoLockLoosening(0, 300), isFalse);
    expect(SettingsService.isAutoLockLoosening(300, 60), isFalse);
    expect(SettingsService.isAutoLockLoosening(300, -1), isFalse);
    expect(SettingsService.isAutoLockLoosening(300, 300), isFalse);
    expect(SettingsService.isAutoLockLoosening(0, 0), isFalse);
  });

  test('updateStoredSettings writes one field and reads it back', () async {
    final before = await SettingsService.loadSettings();
    expect(before.requirePin, isFalse);

    final stored = await SettingsService.updateStoredSettings(
      (current) => current.copyWith(requirePin: true),
    );

    expect(stored.requirePin, isTrue);
    expect((await SettingsService.loadSettings()).requirePin, isTrue);
  });

  test('loading removes retired settings and forces the wallet network',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accountType', 'Premium');
    await prefs.setBool('twoFactorAuth', true);
    await prefs.setBool('sessionTimeout', false);
    await prefs.setBool('loginNotifications', false);
    await prefs.setString('dataRetention', 'Forever');
    await prefs.setString('selected_network', 'Testnet');
    await prefs.setString('networkSelection', 'Mainnet');

    await SettingsService.loadSettings();

    for (final key in [
      'accountType',
      'twoFactorAuth',
      'sessionTimeout',
      'loginNotifications',
      'dataRetention',
      'selected_network',
    ]) {
      expect(prefs.containsKey(key), isFalse, reason: '$key is retired');
    }
    expect(prefs.getString('networkSelection'), 'devnet');
  });

  test('a stored Testnet selection is also rewritten to Devnet', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'networkSelection': 'Testnet',
    });
    final prefs = await SharedPreferences.getInstance();

    await SettingsService.loadSettings();

    expect(prefs.getString('networkSelection'), 'devnet');
  });

  test('loading legacy auto-lock labels keeps their stored seconds', () async {
    const storedLabels = <String, int>{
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

    for (final entry in storedLabels.entries) {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'autoLockTime': entry.key,
      });
      final settings = await SettingsService.loadSettings();
      expect(settings.autoLockSeconds, entry.value, reason: entry.key);
    }
  });

  test('phone, desktop and migration share one auto-lock mapping', () {
    const storedLabels = <String, int>{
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

    expect(SettingsService.autoLockSecondsByLabel, storedLabels);
    for (final entry in storedLabels.entries) {
      expect(SettingsService.autoLockSecondsForLabel(entry.key), entry.value);
    }
    expect(
      () => SettingsService.autoLockSecondsForLabel('unknown label'),
      throwsAssertionError,
    );
  });

  test('an unknown stored auto-lock label keeps its stored seconds', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'autoLockTime': 'Future label',
      'autoLockSeconds': 42,
    });

    final settings = await SettingsService.loadSettings();

    expect(settings.autoLockTime, 'Future label');
    expect(settings.autoLockSeconds, 42);
  });

  test('unknown label without seconds survives load and unrelated save',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'autoLockTime': 'Future label',
    });
    final prefs = await SharedPreferences.getInstance();

    final settings = await SettingsService.loadSettings();

    expect(settings.autoLockTime, 'Future label');
    expect(settings.autoLockSeconds, SettingsService.defaultAutoLockSeconds);
    expect(prefs.containsKey('autoLockSeconds'), isFalse);

    await SettingsService.saveSettings(
      settings.copyWith(marketingEmails: !settings.marketingEmails),
    );

    expect(prefs.getString('autoLockTime'), 'Future label');
    expect(prefs.containsKey('autoLockSeconds'), isFalse);
  });

  test('save does not persist the behavior fallback for an unknown label',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'autoLockTime': 'Future label',
    });
    final prefs = await SharedPreferences.getInstance();

    await SettingsService.saveSettings(
      SettingsState.defaults().copyWith(autoLockTime: 'Future label'),
    );

    expect(prefs.getString('autoLockTime'), 'Future label');
    expect(prefs.containsKey('autoLockSeconds'), isFalse);
  });

  test('a stale generic save keeps stored security fields', () async {
    // Stored state as the Security Hub left it.
    final stored = await SettingsService.updateStoredSettings(
      (current) => current.copyWith(
        requirePin: true,
        biometricAuth: true,
        autoLockTime: 'Never',
        autoLockSeconds: 0,
      ),
    );

    // A settings screen loaded before the change still holds the old values,
    // and a derived biometric value (false here) must not be persisted either.
    final staleScreenState = stored.copyWith(
      pushNotifications: !stored.pushNotifications,
      requirePin: false,
      biometricAuth: false,
      autoLockTime: '5 minutes',
      autoLockSeconds: 300,
    );
    await SettingsService.saveSettings(
      SettingsService.withStoredSecurityFields(
        staleScreenState,
        await SettingsService.loadSettings(),
      ),
    );

    final after = await SettingsService.loadSettings();
    expect(after.requirePin, isTrue);
    expect(after.biometricAuth, isTrue);
    expect(after.autoLockTime, 'Never');
    expect(after.autoLockSeconds, 0);
    expect(after.pushNotifications, staleScreenState.pushNotifications,
        reason: 'non-security fields still come from the screen');
  });

  test('PIN set in the Security Hub survives an unrelated generic save',
      () async {
    // The screen loaded while no PIN existed.
    final screenSnapshot = await SettingsService.loadSettings();
    expect(screenSnapshot.requirePin, isFalse);

    // The Hub sets the first PIN, which turns the requirement on in storage.
    final pins = PinManagement.withPorts(
      storage: _PinStorage(),
      gate: _AllowGate(),
    );
    final result = await pins.setOrReplacePin('1234', '1234');
    expect(result.isSuccess, isTrue);
    expect((await SettingsService.loadSettings()).requirePin, isTrue);

    // Then an unrelated toggle on the stale screen saves its whole state.
    await SettingsService.saveSettings(
      SettingsService.withStoredSecurityFields(
        screenSnapshot.copyWith(pushNotifications: false),
        await SettingsService.loadSettings(),
      ),
    );

    final after = await SettingsService.loadSettings();
    expect(after.requirePin, isTrue);
    expect(after.pushNotifications, isFalse);
  });
}
