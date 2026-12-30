import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/pin_hashing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/account_session_fixture.dart';

/// A signed-in account whose access token has expired: the credential sits in
/// the platform store, the preferences only carry the non-secret account hints.
String _expiredJwt([String account = 'u1']) {
  final exp = DateTime.now()
          .subtract(const Duration(hours: 1))
          .millisecondsSinceEpoch ~/
      1000;
  final payload = base64Url
      .encode(
          utf8.encode(jsonEncode(<String, Object>{'sub': account, 'exp': exp})))
      .replaceAll('=', '');
  return 'e30.$payload.';
}

void _seedExpiredSession(Map<String, Object> prefs) {
  FlutterSecureStorage.setMockInitialValues(
      <String, String>{'jwt_token': _expiredJwt()});
  BackendApiService().resetCredentialStoreForTesting();
  SharedPreferences.setMockInitialValues(<String, Object>{
    'user_id': 'user-1',
    'auth_onboarding_completed': true,
    ...prefs,
  });
}

/// The gate restores credentials and reads preferences before it decides, so
/// the lock is not open after a single event-loop turn.
Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _NoWalletPinProvider extends WalletProvider {
  _NoWalletPinProvider() : super(deferInit: true);

  @override
  String? get currentWalletAddress => null;

  @override
  Future<bool> hasPinOrThrow() async => true;

  @override
  Future<PinVerifyResult> verifyPinDetailed(String pin) async =>
      const PinVerifyResult(PinVerifyOutcome.success);

  @override
  Future<bool> canUseBiometrics() async => true;

  @override
  Future<BiometricAuthOutcome> authenticateWithBiometricsDetailed({
    String? localizedReason,
  }) async =>
      BiometricAuthOutcome.success;
}

class _StaleSessionWalletPinProvider extends _NoWalletPinProvider {
  @override
  String? get currentWalletAddress => 'wallet-with-expired-session';

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async =>
      true;
}

/// A wallet whose key is on the device and signs without asking anybody.
class _DeviceWalletPinProvider extends _NoWalletPinProvider {
  _DeviceWalletPinProvider({this.pin = true});

  final bool pin;
  String address = 'wallet-on-this-device';

  @override
  String? get currentWalletAddress => address;

  @override
  bool get hasLocalSigner => true;

  @override
  Future<bool> hasPinOrThrow() async => pin;

  @override
  Future<bool> isManagedReconnectEligible() async => false;
}

/// Its session cannot be renewed in the background.
class _UnusableDeviceWalletPinProvider extends _DeviceWalletPinProvider {
  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async =>
      false;
}

const _refused = AuthFailureContext(
  statusCode: 401,
  method: 'GET',
  path: '/api/profiles/me',
);

SecurityGateProvider _gateWith(WalletProvider wallet) =>
    SecurityGateProvider(promptCooldown: Duration.zero)
      ..bindDependencies(
        profileProvider: ProfileProvider(),
        walletProvider: wallet,
        notificationProvider: NotificationProvider(),
      );

/// An app with a named sign-in page of its own below the gate.
Widget _app() => MaterialApp(
      navigatorKey: appNavigatorKey,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(body: Text('page ${settings.name}')),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Credentials are restored from the platform store, never from preferences;
    // without the mock the restore waits on a missing plugin channel.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    _seedExpiredSession(<String, Object>{'requirePin': true});
  });

  test('SecurityGateProvider coalesces concurrent auth failures', () async {
    final gate = SecurityGateProvider(promptCooldown: Duration.zero);

    final f1 = gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/test',
      ),
    );
    final f2 = gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/test',
      ),
    );

    await _until(() => gate.isResolving);
    expect(gate.isResolving, isTrue);
    // Clearing the HTTP session never opens a token-expired lock.
    gate.reset();
    expect(gate.isResolving, isTrue);
    gate.completeForTesting(localAuthentication: true);

    final r1 = await f1;
    final r2 = await f2;
    expect(r1.outcome, AuthReauthOutcome.success);
    expect(r2.outcome, AuthReauthOutcome.success);
    expect(gate.isResolving, isFalse);
    expect(gate.isLocked, isFalse);
  });

  test('SecurityGateProvider does not prompt reauth on cold start wallet-only',
      () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': 'wallet-only',
      'has_wallet': true,
    });

    final gate = SecurityGateProvider(promptCooldown: Duration.zero);
    final result = await gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/profiles/me',
      ),
    );

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(gate.isResolving, isFalse);
    expect(gate.isLocked, isFalse);
  });

  test(
      'SecurityGateProvider does not prompt reauth on first onboarding with no session',
      () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final gate = SecurityGateProvider(promptCooldown: Duration.zero);
    final result = await gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/profiles/me',
      ),
    );

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(gate.isResolving, isFalse);
    expect(gate.isLocked, isFalse);
  });

  testWidgets(
      'SecurityGateProvider routes to sign-in when token expires with app lock off',
      (tester) async {
    _seedExpiredSession(<String, Object>{
      'requirePin': false,
      'biometricAuth': false,
    });

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        routes: {
          '/sign-in': (_) => const Scaffold(body: Text('SignIn')),
        },
        home: const Scaffold(body: Text('Home')),
      ),
    );

    final gate = SecurityGateProvider(promptCooldown: Duration.zero);
    final result = await gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/profiles/me',
      ),
    );

    await tester.pumpAndSettle();

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(find.text('SignIn'), findsOneWidget);
    expect(gate.isLocked, isFalse);
  });

  test('SecurityGateProvider locks on token expiry when app lock enabled',
      () async {
    _seedExpiredSession(<String, Object>{'requirePin': true});

    final gate = SecurityGateProvider(promptCooldown: Duration.zero);
    final future = gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/profiles/me',
      ),
    );

    await _until(() => gate.isLocked);

    expect(gate.isLocked, isTrue);
    expect(gate.lockReason, SecurityLockReason.tokenExpired);

    gate.reset();
    expect(gate.isLocked, isTrue);
    gate.completeForTesting(localAuthentication: true);
    await future;
  });

  test('correct PIN on an expired walletless session leads to sign-in',
      () async {
    _seedExpiredSession(<String, Object>{'requirePin': true});
    final wallet = _NoWalletPinProvider();
    final gate = SecurityGateProvider(promptCooldown: Duration.zero)
      ..bindDependencies(
        profileProvider: ProfileProvider(),
        walletProvider: wallet,
        notificationProvider: NotificationProvider(),
      );
    final waiting = gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/profiles/me',
      ),
    );
    await _until(() => gate.isLocked);

    final result = await gate.unlockWithPin('1234');

    expect(result.isSuccess, isTrue);
    expect(gate.isLocked, isTrue);
    expect(gate.requiresSignIn, isTrue);
    expect(gate.isBusy, isFalse);

    gate.completeForTesting(localAuthentication: true);
    await waiting;
  });

  test('correct biometrics on an expired walletless session leads to sign-in',
      () async {
    _seedExpiredSession(<String, Object>{
      'requirePin': true,
      'biometricAuth': true,
      'useBiometricsOnUnlock': true,
    });
    final wallet = _NoWalletPinProvider();
    final gate = SecurityGateProvider(promptCooldown: Duration.zero)
      ..bindDependencies(
        profileProvider: ProfileProvider(),
        walletProvider: wallet,
        notificationProvider: NotificationProvider(),
      );
    final waiting = gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/profiles/me',
      ),
    );
    await _until(() => gate.isLocked);

    final result = await gate.unlockWithBiometrics();

    expect(result, BiometricAuthOutcome.success);
    expect(gate.isLocked, isTrue);
    expect(gate.requiresSignIn, isTrue);
    expect(gate.isBusy, isFalse);

    gate.completeForTesting(localAuthentication: true);
    await waiting;
  });

  test('a nonempty expired token is not accepted after signer renewal',
      () async {
    _seedExpiredSession(<String, Object>{'requirePin': true});
    final gate = SecurityGateProvider(promptCooldown: Duration.zero)
      ..bindDependencies(
        profileProvider: ProfileProvider(),
        walletProvider: _StaleSessionWalletPinProvider(),
        notificationProvider: NotificationProvider(),
      );
    final waiting = gate.handleAuthFailure(
      const AuthFailureContext(
        statusCode: 401,
        method: 'GET',
        path: '/api/profiles/me',
      ),
    );
    await _until(() => gate.isLocked);

    final result = await gate.unlockWithPin('1234');

    expect(result.isSuccess, isTrue);
    expect(gate.isLocked, isTrue);
    expect(gate.requiresSignIn, isTrue);

    gate.completeForTesting(localAuthentication: true);
    await waiting;
  });

  test('the PIN opens the app when the session was renewed meanwhile',
      () async {
    BackendApiService().setAuthTokenForTesting(_expiredJwt());
    final gate = _gateWith(_NoWalletPinProvider());
    final waiting = gate.handleAuthFailure(_refused);
    await _until(() => gate.isLocked);
    BackendApiService().refreshAuthSessionForTesting(
        AccountSessionFixture.jwt(accountId: 'u1'));

    final result = await gate.unlockWithPin('1234');

    expect(result.isSuccess, isTrue);
    expect(gate.isLocked, isFalse);
    expect(gate.requiresSignIn, isFalse);
    expect((await waiting).isSuccess, isTrue);
  });

  testWidgets(
      'an expired session found after the PIN does not ask for it again',
      (tester) async {
    await tester.pumpWidget(_app());
    final gate = _gateWith(_NoWalletPinProvider());
    await gate.reloadSettings();
    await gate.lock(SecurityLockReason.autoLock);
    expect((await gate.unlockWithPin('1234')).isSuccess, isTrue);
    expect(gate.isLocked, isFalse);

    final result = await gate.handleAuthFailure(_refused);
    await tester.pumpAndSettle();

    expect(gate.isLocked, isFalse);
    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(find.text('page /sign-in'), findsOneWidget);
    gate.dispose();
  });

  group('signing in from the lock', () {
    Future<SecurityGateProvider> openSignIn(
      WidgetTester tester,
      SecurityLockReason reason,
    ) async {
      await tester.pumpWidget(_app());
      final gate = _gateWith(_NoWalletPinProvider());
      await gate.reloadSettings();
      await gate.lock(reason);
      return gate;
    }

    testWidgets('a session alone does not open a lock nobody signed in from',
        (tester) async {
      final gate = await openSignIn(tester, SecurityLockReason.autoLock);
      BackendApiService().refreshAuthSessionForTesting(
          AccountSessionFixture.jwt(accountId: 'u1'));

      await gate.completeSignInFromLock();

      expect(gate.isLocked, isTrue);
      gate.dispose();
    });

    testWidgets('the session that was locked opens nothing without the PIN',
        (tester) async {
      BackendApiService().refreshAuthSessionForTesting(
          AccountSessionFixture.jwt(accountId: 'u1'));
      final gate = await openSignIn(tester, SecurityLockReason.tokenExpired);
      unawaited(gate.unlockWithSignIn());
      expect(gate.isSigningInFromLock, isTrue);

      // The same session renewed is still not a new sign-in.
      BackendApiService().refreshAuthSessionForTesting(
          AccountSessionFixture.jwt(accountId: 'u1', email: 'a@example.si'));
      var decided = false;
      unawaited(gate.completeSignInFromLock().then((_) => decided = true));
      await tester.idle();

      expect(gate.isLocked, isTrue);
      expect(gate.isSigningInFromLock, isFalse, reason: 'the page is covered');
      expect(gate.lockReason, SecurityLockReason.autoLock);
      expect(decided, isFalse);

      expect((await gate.unlockWithPin('1234')).isSuccess, isTrue);
      await tester.idle();
      expect(gate.isLocked, isFalse);
      expect(decided, isTrue);
      gate.dispose();
    });

    testWidgets('a sign-in without a session that holds leads back to the lock',
        (tester) async {
      final gate = await openSignIn(tester, SecurityLockReason.tokenExpired);
      unawaited(gate.unlockWithSignIn());
      BackendApiService().refreshAuthSessionForTesting(_expiredJwt());

      unawaited(gate.completeSignInFromLock());

      expect(gate.isLocked, isTrue);
      expect(gate.isSigningInFromLock, isFalse);
      expect(gate.lockReason, SecurityLockReason.tokenExpired);
      gate.dispose();
    });

    /// Locked by a refused request of [account], whose expired credential is
    /// in memory; null is a cold start that never read one.
    Future<(SecurityGateProvider, Future<AuthReauthResult>)> refusedAndLocked(
      WidgetTester tester, {
      String? account,
      WalletProvider? wallet,
    }) async {
      await tester.pumpWidget(_app());
      if (account != null) {
        BackendApiService().setAuthTokenForTesting(_expiredJwt(account));
      }
      final gate = _gateWith(wallet ?? _NoWalletPinProvider());
      final waiting = gate.handleAuthFailure(_refused);
      for (var i = 0; i < 20 && !gate.isLocked; i++) {
        await tester.pump();
      }
      expect(gate.isLocked, isTrue);
      expect(gate.lockReason, SecurityLockReason.tokenExpired);
      return (gate, waiting);
    }

    testWidgets('a new sign-in opens it and answers whoever waited',
        (tester) async {
      final (gate, waiting) = await refusedAndLocked(tester, account: 'u1');
      unawaited(gate.unlockWithSignIn());
      expect(gate.isBusy, isFalse, reason: 'the lock stays usable');

      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'u1'));
      await gate.completeSignInFromLock();

      expect(gate.isLocked, isFalse);
      expect(gate.isResolving, isFalse);
      expect(gate.isSigningInFromLock, isFalse);
      expect((await waiting).isSuccess, isTrue);
      gate.dispose();
    });

    for (final locked in <String?>['u1', null]) {
      testWidgets(
          'another account may sign in, but repeats nothing of the first '
          '(${locked == null ? 'unknown' : 'known'})', (tester) async {
        final (gate, waiting) = await refusedAndLocked(tester, account: locked);
        unawaited(gate.unlockWithSignIn());

        await BackendApiService()
            .setAuthToken(AccountSessionFixture.jwt(accountId: 'u2'));
        await gate.completeSignInFromLock();

        expect(gate.isLocked, isFalse);
        expect((await waiting).isSuccess, isFalse);
        gate.dispose();
      });
    }

    testWidgets('the sign-in itself does not wait for the lock',
        (tester) async {
      final (gate, _) = await refusedAndLocked(tester, account: 'u1');
      expect(gate.isResolving, isTrue);

      unawaited(gate.unlockWithSignIn());

      expect(gate.isResolving, isFalse);
      final refused = await gate.handleAuthFailure(_refused);
      expect(refused.isSuccess, isFalse);
      expect(gate.isLocked, isTrue);
      gate.dispose();
    });

    testWidgets('the wallet kept on the device does not replace the PIN',
        (tester) async {
      final (gate, waiting) = await refusedAndLocked(tester,
          account: 'u1', wallet: _DeviceWalletPinProvider());
      unawaited(gate.unlockWithSignIn());

      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'u1'));
      unawaited(gate.completeSignInFromLock(byWallet: true));
      await tester.idle();

      expect(gate.isLocked, isTrue);
      expect(gate.isSigningInFromLock, isFalse, reason: 'the page is covered');
      expect(gate.lockReason, SecurityLockReason.autoLock);

      expect((await gate.unlockWithPin('1234')).isSuccess, isTrue);
      expect(gate.isLocked, isFalse);
      expect((await waiting).isSuccess, isTrue);
      gate.dispose();
    });

    testWidgets('after the right PIN the wallet of the device signs in',
        (tester) async {
      final (gate, _) = await refusedAndLocked(tester,
          account: 'u1', wallet: _UnusableDeviceWalletPinProvider());
      expect((await gate.unlockWithPin('1234')).isSuccess, isTrue);
      expect(gate.requiresSignIn, isTrue);
      unawaited(gate.unlockWithSignIn());

      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'u1'));
      await gate.completeSignInFromLock(byWallet: true);

      expect(gate.isLocked, isFalse);
      gate.dispose();
    });

    testWidgets('a wallet made or entered on the page opens it',
        (tester) async {
      final wallet = _DeviceWalletPinProvider();
      final (gate, _) =
          await refusedAndLocked(tester, account: 'u1', wallet: wallet);
      unawaited(gate.unlockWithSignIn());

      wallet.address = 'wallet-entered-now';
      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'u2'));
      await gate.completeSignInFromLock(byWallet: true);

      expect(gate.isLocked, isFalse);
      gate.dispose();
    });

    testWidgets('a password opens it whatever wallet is on the device',
        (tester) async {
      final (gate, _) = await refusedAndLocked(tester,
          account: 'u1', wallet: _DeviceWalletPinProvider());
      unawaited(gate.unlockWithSignIn());

      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'u1'));
      await gate.completeSignInFromLock();

      expect(gate.isLocked, isFalse);
      gate.dispose();
    });

    testWidgets('without a PIN or biometrics the wallet of the device opens it',
        (tester) async {
      final (gate, _) = await refusedAndLocked(tester,
          account: 'u1', wallet: _DeviceWalletPinProvider(pin: false));
      unawaited(gate.unlockWithSignIn());

      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'u1'));
      await gate.completeSignInFromLock(byWallet: true);

      expect(gate.isLocked, isFalse);
      gate.dispose();
    });

    testWidgets('an earlier PIN is forgotten when the page is left or the app',
        (tester) async {
      final (gate, _) = await refusedAndLocked(tester, account: 'u1');
      await gate.unlockWithPin('1234');
      expect(gate.requiresSignIn, isTrue);
      await gate.lock(SecurityLockReason.autoLock);
      expect(gate.requiresSignIn, isFalse);

      await gate.unlockWithPin('1234');
      expect(gate.requiresSignIn, isTrue);
      unawaited(gate.unlockWithSignIn());
      await tester.idle();
      appNavigatorKey.currentState!.pop();
      await tester.idle();
      expect(gate.requiresSignIn, isFalse);
      expect(gate.isLocked, isTrue);
      gate.dispose();
    });
  });

  testWidgets('nothing locks after a sign-out cleared the lock settings',
      (tester) async {
    _seedExpiredSession(
        <String, Object>{'requirePin': true, 'autoLockSeconds': 10});
    final gate = _gateWith(_NoWalletPinProvider());
    await gate.reloadSettings();
    gate.onUserInteraction();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('requirePin');

    await tester.pump(const Duration(seconds: 11));
    await tester.pump();

    expect(gate.isLocked, isFalse);
    gate.dispose();
  });

  testWidgets('the app still locks by itself while the lock is set',
      (tester) async {
    _seedExpiredSession(
        <String, Object>{'requirePin': true, 'autoLockSeconds': 10});
    final gate = _gateWith(_NoWalletPinProvider());
    await gate.reloadSettings();
    gate.onUserInteraction();

    await tester.pump(const Duration(seconds: 11));
    await tester.pump();

    expect(gate.isLocked, isTrue);
    expect(gate.lockReason, SecurityLockReason.autoLock);
    gate.dispose();
  });
}
