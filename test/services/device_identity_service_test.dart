import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Keychain extends Fake implements FlutterSecureStorage {
  final kept = <String, String>{};
  final accessibility = <String?>{};
  bool broken = false;
  bool keepsOnDelete = false;

  void _note(IOSOptions? options) {
    if (broken) throw PlatformException(code: 'no keychain');
    accessibility.add(options?.toMap()['accessibility']);
  }

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _note(iOptions);
    return kept[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _note(iOptions);
    kept[key] = value!;
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _note(iOptions);
    if (keepsOnDelete) throw PlatformException(code: 'locked');
    kept.remove(key);
  }
}

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  @override
  Future<bool> cachedMnemonicMayRemain() async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('makes a random 128-bit id at first use and keeps it', () async {
    final first = await DeviceIdentityService().current();
    final again = await DeviceIdentityService().current();

    expect(first!.id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(again!.id, first.id);
    expect(first.toJson().keys, ['id', 'platform']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DeviceIdentityService.storageKey), first.id);
  });

  test('two calls at the same moment give one id', () async {
    final service = DeviceIdentityService();
    final both = await Future.wait([service.current(), service.current()]);

    expect(both.first!.id, both.last!.id);
  });

  test('gives no device when storage cannot be read', () async {
    final service = DeviceIdentityService(
        preferences: () async => throw StateError('no storage'));

    expect(await service.current(), isNull);
  });

  group('on iOS', () {
    late _Keychain keychain;
    DeviceIdentityService service() =>
        DeviceIdentityService(secureStorage: keychain);
    Future<String?> inPreferences() async =>
        (await SharedPreferences.getInstance())
            .getString(DeviceIdentityService.storageKey);

    setUp(() {
      keychain = _Keychain();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('keeps the id in the keychain of this device only', () async {
      final first = await service().current();
      final again = await service().current();

      expect(again!.id, first!.id);
      expect(keychain.kept[DeviceIdentityService.storageKey], first.id);
      expect(keychain.accessibility, {'first_unlock_this_device'});
      expect(await inPreferences(), isNull);
    });

    test('moves an id it kept in preferences, once', () async {
      const old = '0123456789abcdef0123456789abcdef';
      SharedPreferences.setMockInitialValues(
          {DeviceIdentityService.storageKey: old});

      expect((await service().current())!.id, old);

      expect(keychain.kept[DeviceIdentityService.storageKey], old);
      expect(await inPreferences(), isNull);
    });

    Future<void> resetPreferences() {
      DeviceIdentityService.instance = service();
      addTearDown(
          () => DeviceIdentityService.instance = DeviceIdentityService());
      // The step "Reset app" and account closure share.
      return SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
          walletProvider: _Wallet());
    }

    test('a reset removes the keychain id, so the next one is new', () async {
      final before = (await service().current())!.id;

      await resetPreferences();

      expect(keychain.kept, isEmpty);
      expect(keychain.accessibility, {'first_unlock_this_device'});
      expect((await service().current())!.id, isNot(before));
    });

    test('a keychain that fails does not stop the reset', () async {
      await service().current();
      (await SharedPreferences.getInstance()).setString('other', 'value');
      keychain.keepsOnDelete = true;

      await resetPreferences();

      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });

    test('gives no device when the keychain fails', () async {
      keychain.broken = true;

      expect(await service().current(), isNull);
    });
  });

  test('names each platform the server knows', () async {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    FlutterSecureStorage.setMockInitialValues({});
    for (final (platform, name) in [
      (TargetPlatform.android, 'android'),
      (TargetPlatform.iOS, 'ios'),
      (TargetPlatform.windows, 'windows'),
      (TargetPlatform.macOS, 'macos'),
      (TargetPlatform.linux, 'linux'),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      expect((await DeviceIdentityService().current())!.platform, name);
    }
  });
}
