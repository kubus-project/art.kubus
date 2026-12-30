import 'dart:async';

import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/security/pin_auth_service.dart';
import 'package:art_kubus/services/security/pin_management.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

final Map<String, int> _secureStorageDeleteFailures = <String, int>{};

/// Everything a sign-out must leave behind on this device, and everything it
/// must keep. Account data (email, verification, status, privacy mirrors) goes;
/// the wallet, its identity and its recovery material stay.
const List<String> _accountScopedKeys = <String>[
  'jwt_token',
  'secure_account_email',
  'secure_account_email_verified_v1',
  'secure_account_status_cache_v1',
  'secure_account_status_cache_ts_v1',
  'private_profile',
  'allow_messages',
  'show_activity_status',
  'show_achievements',
  'showAchievements',
  'share_last_visited_location',
  'show_collection',
  'profile_critical_cache_v3',
];

const MethodChannel _secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

Map<String, String> _installSecureStorage() {
  final values = <String, String>{'cached_mnemonic': 'alpha beta gamma'};
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_secureStorageChannel, (call) async {
    final args = (call.arguments as Map?) ?? const {};
    final key = args['key'] as String?;
    switch (call.method) {
      case 'read':
        return values[key];
      case 'write':
        values[key!] = args['value'] as String;
        return null;
      case 'delete':
        final failures = _secureStorageDeleteFailures[key] ?? 0;
        if (failures > 0) {
          _secureStorageDeleteFailures[key!] = failures - 1;
          throw PlatformException(code: 'unavailable');
        }
        values.remove(key);
        return null;
    }
    return null;
  });
  return values;
}

void _uninstallSecureStorage() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_secureStorageChannel, null);
}

Map<String, Object> _signedInPrefs() => <String, Object>{
      'jwt_token': 'pre-signout.jwt',
      'wallet_address': 'WalletAddr111',
      'has_wallet': true,
      'secure_account_email': 'person@example.com',
      'secure_account_email_verified_v1': true,
      'secure_account_status_cache_v1':
          '{"hasEmail":true,"hasPassword":true,"email":"person@example.com"}',
      'secure_account_status_cache_ts_v1': 1700000000000,
      'private_profile': true,
      'allow_messages': false,
      'show_activity_status': false,
      'show_achievements': false,
      'showAchievements': false,
      'share_last_visited_location': true,
      'show_collection': false,
      'profile_critical_cache_v3': '{"0xabc":{}}',
      'requirePin': true,
      'biometricAuth': true,
      'useBiometricsOnUnlock': true,
      'lock_timeout_seconds': 300,
    };

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  bool phraseMayRemain = true;
  bool phraseCheckThrows = false;
  bool pinPresent = true;
  bool clearPinThrowsAfterDelete = false;
  bool pinStoreHangs = false;
  int clearPinCalls = 0;

  @override
  Future<bool> cachedMnemonicMayRemain() async {
    if (phraseCheckThrows) {
      throw StateError('recovery phrase status unavailable');
    }
    return phraseMayRemain;
  }

  @override
  Future<void> disconnectWallet(
      {bool preserveAuthenticatedWallet = true}) async {}

  @override
  Future<void> clearAccountSessionKeepWallet() async {}

  @override
  Future<void> clearPin({Duration? timeout}) async {
    clearPinCalls += 1;
    pinPresent = false;
    if (clearPinThrowsAfterDelete) {
      throw StateError('PIN counters could not be cleared');
    }
  }

  @override
  Future<bool> hasPin() async => pinPresent;

  @override
  Future<bool> hasPinOrThrow() =>
      pinStoreHangs ? Completer<bool>().future : Future.value(pinPresent);

  @override
  Future<bool> hasStoredPinOrThrow() => hasPinOrThrow();

  @override
  Future<bool> canUseBiometrics() async => false;
}

Map<String, dynamic> _securityBody({
  required String email,
  required bool verified,
}) =>
    <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'securityStatus': <String, dynamic>{
          'hasEmail': true,
          'hasPassword': true,
          'email': email,
          'emailVerified': verified,
          'emailAuthEnabled': true,
        },
      },
    };

User _user(String id) => User(
      id: id,
      name: 'Name $id',
      username: id,
      bio: '',
      followersCount: 1,
      followingCount: 1,
      postsCount: 1,
      isFollowing: false,
      isVerified: false,
      isArtist: false,
      isInstitution: false,
      isArtistSpecified: false,
      isInstitutionSpecified: false,
      isVerifiedSpecified: false,
      joinedDate: 'Joined recently',
      profileImageUrl: null,
    );

/// The persisted profile cache is stored per account under this key.
const String _userCacheKey = 'account_cache_v1.user_cache_v1';

Future<void> _settleWrites() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sign-out removes account-scoped local data', () {
    late Map<String, String> secureValues;

    setUp(() {
      _secureStorageDeleteFailures.clear();
      BackendApiService().resetCredentialStoreForTesting();
      SharedPreferences.setMockInitialValues(_signedInPrefs());
      secureValues = _installSecureStorage();
    });

    tearDown(_uninstallSecureStorage);

    test('SettingsService.logout keeps the wallet, its identity and its phrase',
        () async {
      final wallet = _Wallet();
      wallet.setCurrentWalletAddressForTesting('WalletAddr111');

      await SettingsService.logout(
        walletProvider: wallet,
        backendApi: BackendApiService(),
        preserveWallet: true,
      );

      final prefs = await SharedPreferences.getInstance();
      for (final key in _accountScopedKeys) {
        expect(prefs.get(key), isNull, reason: '$key survived sign-out');
      }
      expect(prefs.getString('wallet_address'), 'WalletAddr111');
      expect(prefs.getBool('has_wallet'), isTrue);
      expect(secureValues['cached_mnemonic'], 'alpha beta gamma');
      expect(wallet.currentWalletAddress, 'WalletAddr111');
      expect(wallet.clearPinCalls, 0);
      expect(prefs.getBool('requirePin'), isTrue);
      expect(prefs.getBool('biometricAuth'), isTrue);
      expect(prefs.getBool('useBiometricsOnUnlock'), isTrue);
      expect(prefs.getInt('lock_timeout_seconds'), 300);
      expect(
        prefs.getBool(WalletProvider.localSecurityPurgeOwedKey),
        isNull,
        reason: 'server-ended sign-out preserves, but does not owe, security',
      );
    });

    test(
        'user sign-out clears the local PIN and lock switches without a phrase',
        () async {
      final wallet = _Wallet()..phraseMayRemain = false;

      await SettingsService.logout(
        walletProvider: wallet,
        backendApi: BackendApiService(),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(wallet.clearPinCalls, 1);
      expect(wallet.pinPresent, isFalse);
      expect(prefs.getBool('requirePin'), isNull);
      expect(prefs.getBool('biometricAuth'), isNull);
      expect(prefs.getBool('useBiometricsOnUnlock'), isNull);
      expect(prefs.getInt('lock_timeout_seconds'), isNull);
    });

    test(
        'a removed PIN does not leave the lock switches after counter cleanup fails',
        () async {
      final wallet = _Wallet()
        ..phraseMayRemain = false
        ..clearPinThrowsAfterDelete = true;

      await SettingsService.logout(
        walletProvider: wallet,
        backendApi: BackendApiService(),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(wallet.clearPinCalls, 1);
      expect(wallet.pinPresent, isFalse);
      expect(prefs.getBool('requirePin'), isNull);
      expect(prefs.getBool('biometricAuth'), isNull);
      expect(prefs.getBool('useBiometricsOnUnlock'), isNull);
    });

    test('a PIN store that never answers does not hold up the sign-out',
        () async {
      final wallet = _Wallet()
        ..phraseMayRemain = false
        ..pinStoreHangs = true;

      await SettingsService.logout(
        walletProvider: wallet,
        backendApi: BackendApiService(),
      ).timeout(const Duration(seconds: 20));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('jwt_token'), isNull);
      expect(prefs.getBool('requirePin'), isNull);
      expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue,
          reason: 'nobody knows whether the PIN is gone');
    });

    test('reset keeps the PIN, not the lock switches, while a phrase remains',
        () async {
      final wallet = _Wallet();

      await SettingsService.resetApp(
        walletProvider: wallet,
        backendApi: BackendApiService(),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(wallet.clearPinCalls, 0);
      expect(wallet.pinPresent, isTrue);
      expect(prefs.getBool('requirePin'), isNull);
      expect(prefs.getBool('biometricAuth'), isNull);
      expect(prefs.getBool('useBiometricsOnUnlock'), isNull);
      expect(
        prefs.getBool(WalletProvider.localSecurityPurgeOwedKey),
        isTrue,
      );
    });

    test('reset keeps the PIN when phrase removal is unknown', () async {
      final wallet = _Wallet()..phraseCheckThrows = true;

      await SettingsService.resetApp(
        walletProvider: wallet,
        backendApi: BackendApiService(),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(wallet.clearPinCalls, 0);
      expect(wallet.pinPresent, isTrue);
      expect(prefs.getBool('requirePin'), isNull);
      expect(prefs.getBool('biometricAuth'), isNull);
      expect(prefs.getBool('useBiometricsOnUnlock'), isNull);
      expect(
        prefs.getBool(WalletProvider.localSecurityPurgeOwedKey),
        isTrue,
      );
    });

    for (final failedDeleteKey in <String>[
      PinAuthService.pinHashKey,
      PinAuthService.lockoutUntilMsKey,
    ]) {
      test(
        'reset keeps owed PIN cleanup after deleting $failedDeleteKey fails',
        () async {
          await PinAuthService.resetQueueForTesting();
          addTearDown(PinAuthService.resetQueueForTesting);
          secureValues.clear();
          final pinAuth = PinAuthService(
            store: SecureStoragePinStore(const FlutterSecureStorage()),
          );
          final wallet = WalletProvider(
            deferInit: true,
            pinAuthService: pinAuth,
          );
          addTearDown(wallet.dispose);
          await wallet.setPin('1234');
          secureValues[PinAuthService.failedAttemptsKey] = '4';
          secureValues[PinAuthService.lockoutStageKey] = '2';
          secureValues[PinAuthService.lockoutUntilMsKey] = '1900000000000';
          secureValues[PinAuthService.lockoutWrittenMsKey] = '1800000000000';
          _secureStorageDeleteFailures[failedDeleteKey] = 1;

          await SettingsService.resetApp(
            walletProvider: wallet,
            backendApi: BackendApiService(),
          );

          final prefs = await SharedPreferences.getInstance();
          await prefs.reload();
          expect(
            prefs.getBool(WalletProvider.localSecurityPurgeOwedKey),
            isTrue,
          );
          expect(prefs.getBool('requirePin'), isNull);
          expect(
            secureValues[PinAuthService.pinHashKey],
            isNotNull,
            reason: 'a failed removal leaves the PIN available for retry',
          );
          expect(
            secureValues[PinAuthService.failedAttemptsKey],
            failedDeleteKey == PinAuthService.pinHashKey ? isNull : '4',
            reason: 'counter cleanup runs before the hash deletion',
          );

          final reloaded = WalletProvider(
            deferInit: true,
            pinAuthService: PinAuthService(
              store: SecureStoragePinStore(const FlutterSecureStorage()),
            ),
          );
          addTearDown(reloaded.dispose);
          final gate = SecurityGateProvider();
          addTearDown(gate.dispose);
          final result = await PinManagement(wallet: reloaded, gate: gate)
              .setOrReplacePin('5678', '5678');

          expect(result.isSuccess, isTrue);
          expect(await reloaded.matchesStoredPin('5678'), isTrue);
          expect(await reloaded.matchesStoredPin('1234'), isFalse);
          for (final counterKey in <String>[
            PinAuthService.failedAttemptsKey,
            PinAuthService.lockoutStageKey,
            PinAuthService.lockoutUntilMsKey,
            PinAuthService.lockoutWrittenMsKey,
          ]) {
            expect(secureValues[counterKey], isNull, reason: counterKey);
          }
          expect(
            prefs.getBool(WalletProvider.localSecurityPurgeOwedKey),
            isNull,
          );
        },
      );
    }

    test('clearAuth ends the session epoch and removes the account status',
        () async {
      final api = BackendApiService();
      final before = api.authSessionEpoch;

      await api.clearAuth();

      expect(api.authSessionEpoch, before + 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('secure_account_email'), isNull);
      expect(prefs.getBool('secure_account_email_verified_v1'), isNull);
      expect(prefs.getString('secure_account_status_cache_v1'), isNull);
      expect(prefs.getInt('secure_account_status_cache_ts_v1'), isNull);
      expect(prefs.getString('wallet_address'), 'WalletAddr111');
      expect(prefs.getBool('has_wallet'), isTrue);
    });
  });

  group('a response for a session that ended is discarded', () {
    setUp(() {
      BackendApiService().resetCredentialStoreForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      _installSecureStorage();
    });

    tearDown(_uninstallSecureStorage);

    test('a security status fetched before sign-out does not write the email',
        () async {
      final api = BackendApiService();
      final requestEpoch = api.authSessionEpoch;
      await api.clearAuth(); // Sign-out lands while the request is in flight.

      await api.syncSecureAccountStatusFromResponse(
        _securityBody(email: 'previous@example.com', verified: true),
        fetchIfMissing: false,
        sessionEpoch: requestEpoch,
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('secure_account_email'), isNull);
      expect(prefs.getBool('secure_account_email_verified_v1'), isNull);
      expect(prefs.getString('secure_account_status_cache_v1'), isNull);
    });

    test('sign-in repopulates the email and status for the new session',
        () async {
      final api = BackendApiService();
      await api.clearAuth();

      await api.syncSecureAccountStatusFromResponse(
        _securityBody(email: 'new@example.com', verified: true),
        fetchIfMissing: false,
        sessionEpoch: api.authSessionEpoch,
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('secure_account_email'), 'new@example.com');
      expect(prefs.getBool('secure_account_email_verified_v1'), isTrue);
      expect(
        prefs.getString('secure_account_status_cache_v1'),
        contains('new@example.com'),
      );
    });
  });

  group('a profile fetched for a session that ended is not cached', () {
    setUp(() async {
      BackendApiService().resetCredentialStoreForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      _installSecureStorage();
      await UserService.clearCache();
    });

    tearDown(_uninstallSecureStorage);

    test('the late write neither reaches memory nor the persisted cache',
        () async {
      final requestEpoch = BackendApiService().authSessionEpoch;
      await BackendApiService().clearAuth(); // Sign-out during the fetch.

      UserService.setUsersInCacheAuthoritative(
        [_user('late-profile')],
        sessionEpoch: requestEpoch,
      );
      await _settleWrites();

      expect(UserService.getCachedUser('late-profile'), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_userCacheKey), isNull);
    });

    test('a write for the current session is cached and persisted', () async {
      final epoch = BackendApiService().authSessionEpoch;

      UserService.setUsersInCacheAuthoritative(
        [_user('current-profile')],
        sessionEpoch: epoch,
      );
      await _settleWrites();

      expect(
          UserService.getCachedUser('current-profile')?.id, 'current-profile');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_userCacheKey), contains('current-profile'));
    });
  });

  group('the socket handshake carries the current token', () {
    test('a socket created for a new sign-in uses the new token', () {
      const url = 'https://handshake-fresh.example.test';

      final before = io.io(
        url,
        SocketService.handshakeOptionsFor('pre-suspension.jwt'),
      );
      expect(before.auth, {'token': 'pre-suspension.jwt'});

      final after = io.io(
        url,
        SocketService.handshakeOptionsFor('post-reactivation.jwt'),
      );
      expect(identical(before, after), isFalse);
      expect(after.auth, {'token': 'post-reactivation.jwt'});
    });

    test('without forceNew the cached socket keeps the old token', () {
      // The root cause: socket_io_client returns the Socket it already holds for
      // this URL, and that Socket keeps the auth it was constructed with.
      const url = 'https://handshake-cache-check.example.test';
      Map<String, dynamic> withoutForceNew(String token) =>
          Map<String, dynamic>.from(SocketService.handshakeOptionsFor(token))
            ..remove('forceNew');

      final first = io.io(url, withoutForceNew('old.jwt'));
      final second = io.io(url, withoutForceNew('new.jwt'));

      expect(identical(first, second), isTrue);
      expect(second.auth, {'token': 'old.jwt'});
    });

    test('handshake options force a fresh manager and carry the token', () {
      final options = SocketService.handshakeOptionsFor('current.jwt');
      expect(options['forceNew'], isTrue);
      expect(options['autoConnect'], isFalse);
      expect(options['auth'], {'token': 'current.jwt'});
      expect(SocketService.handshakeOptionsFor('')['auth'], isEmpty);
    });
  });
}
