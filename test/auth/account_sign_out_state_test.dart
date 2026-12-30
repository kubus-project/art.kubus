import 'dart:async';

import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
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
import '../support/account_session_fixture.dart';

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
  int disconnectCalls = 0;
  bool skipPlatformDisconnect = false;

  @override
  Future<bool> hasPin() async => false;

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

  @override
  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) {
    disconnectCalls++;
    expect(AccountIdentity.cleanupPending, isTrue);
    if (skipPlatformDisconnect) return Future<void>.value();
    return super.disconnectWallet(
      preserveAuthenticatedWallet: preserveAuthenticatedWallet,
      withinCleanup: withinCleanup,
    );
  }
}

class _HeldClearCredentialStore extends AuthCredentialStore {
  _HeldClearCredentialStore() : super(web: true);

  final started = Completer<void>();
  final release = Completer<CredentialCleanupResult>();
  int clearCalls = 0;

  @override
  Future<CredentialCleanupResult> clear() {
    clearCalls++;
    if (!started.isCompleted) started.complete();
    return release.future;
  }
}

class _NotificationResetProbe extends NotificationProvider {
  int resetCalls = 0;

  @override
  void reset() => resetCalls++;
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
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      secureValues = _installSecureStorage();
    });

    tearDown(_uninstallSecureStorage);

    test('SettingsService.logout keeps the wallet, its identity and its phrase',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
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
      BackendApiService().resetCredentialStoreForTesting();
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

    test('a new session waits for the full cleanup and keeps all of its values',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
      final api = BackendApiService();
      final heldStore = _HeldClearCredentialStore();
      api.resetCredentialStoreForTesting(store: heldStore);
      AccountSessionFixture.start(accountId: 'account-before-logout');
      final wallet = _Wallet();
      final profile = ProfileProvider();
      final notifications = _NotificationResetProbe();
      addTearDown(wallet.dispose);
      addTearDown(profile.dispose);
      addTearDown(notifications.dispose);
      profile.setCurrentUser(UserProfile(
        id: 'profile-before-logout',
        userId: 'account-before-logout',
        walletAddress: '',
        username: 'before',
        displayName: 'Before',
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ));

      final logout = SettingsService.logout(
        walletProvider: wallet,
        backendApi: api,
        notificationProvider: notifications,
        profileProvider: profile,
        preserveWallet: true,
        endBrowserSession: false,
      );
      await heldStore.started.future;

      var signInCompleted = false;
      final signIn = api
          .setAuthToken(
        AccountSessionFixture.jwt(accountId: 'account-after-logout'),
      )
          .then<void>((_) {
        signInCompleted = true;
      });
      expect(signInCompleted, isFalse);
      expect(api.authAccountKey, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('user_id'), isNull);

      heldStore.release.complete(
        const CredentialCleanupResult(complete: true, restartBlocked: true),
      );
      expect(await logout, isTrue);
      await signIn;
      expect(signInCompleted, isTrue);
      expect(api.authAccountKey, 'account-after-logout');
      expect(prefs.getBool('private_profile'), isNull,
          reason: 'A privacy preference was removed before B loaded');
      expect(prefs.getBool('allow_messages'), isNull,
          reason: 'A messaging preference was removed before B loaded');

      profile.setCurrentUser(UserProfile(
        id: 'profile-after-logout',
        userId: 'account-after-logout',
        walletAddress: '',
        username: 'after',
        displayName: 'After',
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ));
      notifications.setAuthenticatedSessionForTesting(
        accountId: 'account-after-logout',
      );
      final socket = SocketService();
      socket.debugSeedRoomsForTesting(accountId: 'account-after-logout');
      await prefs.setString('user_id', 'account-after-logout');
      await prefs.setBool('private_profile', false);
      await prefs.setBool('allow_messages', true);

      expect(profile.currentUser?.userId, 'account-after-logout');
      expect(profile.isSignedIn, isTrue);
      expect(notifications.resetCalls, 1);
      expect(
        socket.currentSubscribedAccountId,
        'account-after-logout',
      );
      expect(prefs.getString('user_id'), 'account-after-logout');
      expect(prefs.getBool('private_profile'), isFalse);
      expect(prefs.getBool('allow_messages'), isTrue);
    });

    test(
        'two clearAuth calls perform one credential cleanup and one epoch step',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
      final api = BackendApiService();
      final heldStore = _HeldClearCredentialStore();
      api.resetCredentialStoreForTesting(store: heldStore);
      AccountSessionFixture.start(accountId: 'account-before-clear');
      final before = api.authSessionEpoch;

      final first = api.clearAuth();
      await heldStore.started.future;
      final endedEpoch = api.authSessionEpoch;
      final second = api.clearAuth();

      expect(endedEpoch, before + 1);
      expect(api.authSessionEpoch, endedEpoch);
      expect(heldStore.clearCalls, 1);
      expect(identical(first, second), isTrue);

      heldStore.release.complete(
        const CredentialCleanupResult(complete: true, restartBlocked: true),
      );
      await first;
      await second;
      expect(heldStore.clearCalls, 1);
      expect(api.authSessionEpoch, before + 1);
    });

    test('resetApp extends a held clearAuth and clears preferences afterward',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
      final api = BackendApiService();
      final heldStore = _HeldClearCredentialStore();
      api.resetCredentialStoreForTesting(store: heldStore);
      SharedPreferences.setMockInitialValues(<String, Object>{
        ..._signedInPrefs(),
        'theme_mode': 'dark',
      });
      AccountSessionFixture.start(accountId: 'account-before-reset');
      final wallet = _Wallet()..skipPlatformDisconnect = true;
      addTearDown(wallet.dispose);

      final clearing = api.clearAuth();
      await heldStore.started.future;
      var resetFinished = false;
      final reset = SettingsService.resetApp(
        walletProvider: wallet,
        backendApi: api,
      );
      reset.then<void>(
        (_) => resetFinished = true,
        onError: (Object _, StackTrace __) {
          resetFinished = true;
        },
      );

      expect(resetFinished, isFalse);
      expect(
        (await SharedPreferences.getInstance()).getString('theme_mode'),
        'dark',
      );
      heldStore.release.complete(
        const CredentialCleanupResult(complete: true, restartBlocked: true),
      );
      await clearing;
      await reset;

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_mode'), isNull);
    });

    test('clearAuth joins a running sign-out without raising the epoch again',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
      final api = BackendApiService();
      final heldStore = _HeldClearCredentialStore();
      api.resetCredentialStoreForTesting(store: heldStore);
      AccountSessionFixture.start(accountId: 'account-before-signout');
      final wallet = _Wallet()..skipPlatformDisconnect = true;
      addTearDown(wallet.dispose);

      final logout = SettingsService.logout(
        walletProvider: wallet,
        backendApi: api,
        preserveWallet: true,
        endBrowserSession: false,
      );
      await heldStore.started.future;
      final endedEpoch = api.authSessionEpoch;
      final clearing = api.clearAuth();

      expect(api.authSessionEpoch, endedEpoch);
      expect(heldStore.clearCalls, 1);
      heldStore.release.complete(
        const CredentialCleanupResult(complete: true, restartBlocked: true),
      );
      await logout;
      await clearing;
      expect(api.authSessionEpoch, endedEpoch);
      expect(heldStore.clearCalls, 1);
    });

    test('logout completes when wallet disconnect is inside its cleanup',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
      final api = BackendApiService();
      AccountSessionFixture.start(
        accountId: 'account-before-wallet-disconnect',
      );
      final wallet = _Wallet();
      addTearDown(wallet.dispose);

      final logout = SettingsService.logout(
        walletProvider: wallet,
        backendApi: api,
        endBrowserSession: false,
      );
      expect(await logout.timeout(const Duration(seconds: 8)), isTrue);
      expect(wallet.disconnectCalls, 1);
    });
  });

  group('a response for a session that ended is discarded', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      _installSecureStorage();
    });

    tearDown(_uninstallSecureStorage);

    test('a security status fetched before sign-out does not write the email',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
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
      BackendApiService().resetCredentialStoreForTesting();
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
      SharedPreferences.setMockInitialValues(<String, Object>{});
      _installSecureStorage();
      await UserService.clearCache();
    });

    tearDown(_uninstallSecureStorage);

    test('the late write neither reaches memory nor the persisted cache',
        () async {
      BackendApiService().resetCredentialStoreForTesting();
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
      BackendApiService().resetCredentialStoreForTesting();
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
