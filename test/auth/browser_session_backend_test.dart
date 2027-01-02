import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import 'package:art_kubus/services/browser_session/browser_session_logout_intent_store.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Reads the plugin's platform store behind the preferences cache.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../support/account_session_fixture.dart';

const _secureChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

String jwt(String id) => 'e30.${base64Url.encode(utf8.encode(jsonEncode({
          'id': id,
          'exp': 2100000000,
        }))).replaceAll('=', '')}.synthetic';

String sessionJwt(String id,
        {String account = 'acct-1',
        String family = 'browser-session-family'}) =>
    'e30.${base64Url.encode(utf8.encode(jsonEncode({
              'id': account,
              'bsid': family,
              'exp': 2100000000,
              'nonce': id,
            }))).replaceAll('=', '')}.synthetic';

String expiredSessionJwt(String id,
        {String account = 'acct-1',
        String family = 'browser-session-family'}) =>
    'e30.${base64Url.encode(utf8.encode(jsonEncode({
              'id': account,
              'bsid': family,
              'exp': 1000,
              'nonce': id,
            }))).replaceAll('=', '')}.synthetic';

/// Holds just the selected hint, leaving credential IO functional.
class HeldSignInPreference extends InMemorySharedPreferencesStore {
  HeldSignInPreference(this.name) : super.empty();
  final String name;
  bool started = false;
  final release = Completer<void>();

  void install() => SharedPreferencesStorePlatform.instance = this;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.$name') {
      started = true;
      await release.future;
    }
    return super.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if ((name.startsWith('onboarding_persona_draft_v3.') &&
            key == 'flutter.$name') ||
        (key == 'flutter.secure_account_email' &&
            (name == 'remove' || name == 'failed remove'))) {
      started = true;
      await release.future;
    }
    return super.remove(key);
  }
}

class _RejectAdoption extends InMemorySharedPreferencesStore {
  _RejectAdoption() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.browser_session_adopted_v1' && value == true) {
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

class _StalledStore extends AuthCredentialStore {
  _StalledStore(this.step) : super(web: true);
  final String step;
  bool held = false;
  Future<T> hold<T>() {
    held = true;
    return Completer<T>().future;
  }

  @override
  Future<String?> readClosureReceipt() =>
      step == 'receipt' ? hold<String?>() : super.readClosureReceipt();

  @override
  Future<bool> saveSession(String access, String? refresh) {
    if (step == 'save') return hold<bool>();
    if (step.startsWith('failed')) return Future.value(false);
    return super.saveSession(access, refresh);
  }

  @override
  Future<CredentialCleanupResult> clear() => step == 'failed cleanup'
      ? hold<CredentialCleanupResult>()
      : super.clear();
}

class _StalledMarker extends FlakyIntentStore {
  _StalledMarker(this.step);
  final String step;
  bool held = false;
  int writes = 0;
  int clears = 0;

  @override
  Future<bool> writePendingLogout({bool sharedMarkerWritten = false}) {
    writes++;
    if (step == 'write' || (step == 'failed write' && writes == 2)) {
      held = true;
      return Completer<bool>().future;
    }
    return super.writePendingLogout(sharedMarkerWritten: sharedMarkerWritten);
  }

  @override
  Future<bool> clear() {
    clears++;
    if (step == 'clear' || (step == 'failed clear' && clears == 2)) {
      held = true;
      return Completer<bool>().future;
    }
    return super.clear();
  }
}

class _HeldStore extends AuthCredentialStore {
  _HeldStore() : super(web: true);
  final started = Completer<void>();
  final result = Completer<bool>();

  @override
  Future<bool> saveSession(String access, String? refresh) {
    started.complete();
    return result.future;
  }
}

class _LogoutWallet implements WalletProvider {
  @override
  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Scripted browser-session API: every outcome is set by the test.
class ScriptedSessionApi implements BrowserSessionApi {
  int issueCalls = 0;
  int restoreCalls = 0;
  int logoutCalls = 0;
  String? lastLoginToken;
  Completer<void>? restoreGate;
  Completer<void>? issueGate;
  Completer<void>? logoutGate;
  void Function()? onLogout;
  BrowserSessionResult Function() logoutScript =
      () => BrowserSessionResult.success({'success': true});

  BrowserSessionResult Function() issueScript =
      () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': jwt('session'),
              'user': {'id': 'acct-1'}
            },
          });
  BrowserSessionResult Function() restoreScript =
      () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': jwt('restored'),
              'user': {'id': 'acct-1'}
            },
          });

  @override
  Future<BrowserSessionResult> issue({required String loginToken}) async {
    issueCalls += 1;
    lastLoginToken = loginToken;
    final gate = issueGate;
    if (gate != null) await gate.future;
    return issueScript();
  }

  @override
  Future<BrowserSessionResult> restore() async {
    restoreCalls += 1;
    final gate = restoreGate;
    if (gate != null) await gate.future;
    return restoreScript();
  }

  @override
  Future<BrowserSessionResult> logout() async {
    logoutCalls += 1;
    onLogout?.call();
    final gate = logoutGate;
    if (gate != null) await gate.future;
    return logoutScript();
  }
}

/// Marker storage whose writes or reads can be made to fail, modelling browser
/// storage that refuses a write (quota, disabled) and later accepts it again.
class FlakyIntentStore implements BrowserSessionLogoutIntentStore {
  FlakyIntentStore() : _inner = createBrowserSessionLogoutIntentStore();

  final BrowserSessionLogoutIntentStore _inner;
  bool writesFail = false;
  bool readsFail = false;

  @override
  Future<bool> writePendingLogout({bool sharedMarkerWritten = false}) async =>
      writesFail
          ? false
          : _inner.writePendingLogout(sharedMarkerWritten: sharedMarkerWritten);

  @override
  Future<bool> readDependsOnSharedMarker() =>
      _inner.readDependsOnSharedMarker();

  @override
  Future<bool?> readPendingLogout() async =>
      readsFail ? null : _inner.readPendingLogout();

  @override
  Future<bool> clear() => _inner.clear();
}

/// Shared marker whose writes after the first [freeWrites] wait for [gate],
/// modelling a preference write that has not landed yet.
class GatedWriteIntentStore implements BrowserSessionLogoutIntentStore {
  GatedWriteIntentStore(
    this._inner, {
    required this.gate,
    this.freeWrites = 1,
  });

  final BrowserSessionLogoutIntentStore _inner;
  final Completer<void> gate;
  final int freeWrites;
  int _writes = 0;

  @override
  Future<bool> writePendingLogout({bool sharedMarkerWritten = false}) async {
    _writes += 1;
    if (_writes > freeWrites) await gate.future;
    return _inner.writePendingLogout(sharedMarkerWritten: sharedMarkerWritten);
  }

  @override
  Future<bool> readDependsOnSharedMarker() =>
      _inner.readDependsOnSharedMarker();

  @override
  Future<bool?> readPendingLogout() => _inner.readPendingLogout();

  @override
  Future<bool> clear() => _inner.clear();
}

const String _sharedLogoutKey = 'browser_session_pending_logout_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;
  late ScriptedSessionApi session;
  late Map<String, String> secure;
  late List<String> secureWrites;

  setUp(() {
    api = BackendApiService();
    SharedPreferences.setMockInitialValues({});
    secure = {};
    secureWrites = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureChannel, (call) async {
      final args = call.arguments as Map;
      final key = args['key'] as String;
      if (call.method == 'read') return secure[key];
      if (call.method == 'delete') {
        secure.remove(key);
        return null;
      }
      if (call.method == 'write') {
        final value = args['value'] as String;
        secureWrites.add(value);
        secure[key] = value;
        return null;
      }
      throw StateError('Unexpected credential operation');
    });
    // Web credential semantics: the bearer lives in tab memory only.
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    api.setAuthTokenForTesting(null);
    // The clean-up queue is process-wide. A widget test below can leave one
    // held in its own dead zone, and every later sign-in would wait for it.
    AccountIdentity.resetForTesting();
    AccountCacheStore.discardQueueForTesting();
    session = ScriptedSessionApi();
    api.debugSetBrowserSessionForTesting(
      BrowserSessionController(
          api: session, lock: InProcessBrowserSessionLock()),
      isWeb: () => true,
    );
  });

  tearDown(() {
    api.debugSetBrowserSessionForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureChannel, null);
  });

  /// Email login endpoint answering with [loginToken].
  void serveEmailLogin(String loginToken) {
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/api/auth/login/email')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'token': loginToken,
              'user': {'id': 'acct-1'},
              'authProvider': 'email',
            },
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    }));
  }

  /// No credential may reach preferences or any storage the web app writes.
  Future<void> expectNoCredentialStorage(String token) async {
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('jwt_token'), isFalse);
    expect(prefs.containsKey('refresh_token'), isFalse);
    for (final key in prefs.getKeys()) {
      expect('${prefs.get(key)}', isNot(contains(token)));
    }
    expect(secure.values.where((v) => v.contains(token)), isEmpty);
    expect(secureWrites.where((v) => v.startsWith('e30.')), isEmpty);
  }

  group('email login on web', () {
    test(
        'Settings starts browser logout before held records cleanup and B issue',
        () async {
      final lock = InProcessBrowserSessionLock();
      api.debugSetBrowserSessionForTesting(
        BrowserSessionController(api: session, lock: lock),
        isWeb: () => true,
      );
      serveEmailLogin(jwt('login-a'));
      session.issueScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token':
                  sessionJwt('a', account: 'account-a', family: 'family-a'),
              'user': {'id': 'account-a'}
            },
          });
      await api.loginWithEmail(
        email: 'a@example.invalid',
        password: 'synthetic-password',
      );
      expect(api.authAccountKey, 'account-a');

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('browser_session_adopted_v1', true);
      final recordsStarted = Completer<void>();
      final releaseRecords = Completer<void>();
      final records = AccountIdentity.runCleanup(
        AccountCleanupKind.records,
        () async {
          recordsStarted.complete();
          await releaseRecords.future;
        },
      );
      await recordsStarted.future;

      // A's own sign-in already ended the browser session before it.
      final logoutsBeforeTap = session.logoutCalls;
      final signOut = SettingsService.logout(
        walletProvider: _LogoutWallet(),
        backendApi: api,
      );
      try {
        await Future<void>.delayed(Duration.zero);
        expect(session.logoutCalls, logoutsBeforeTap + 1,
            reason: 'the tap starts cookie revocation before records cleanup');
        expect(api.getAuthToken(), isNull);
        expect(await signOut, isFalse,
            reason: 'Settings keeps its five-second exit while cleanup runs');

        final nextTab = BackendApiService.forBrowserTabTest()
          ..resetCredentialStoreForTesting(
            store: AuthCredentialStore(web: true),
          )
          ..debugSetBrowserSessionForTesting(
            BrowserSessionController(api: session, lock: lock),
            isWeb: () => true,
          );
        session.restoreScript = () => BrowserSessionResult.success({
              'success': true,
              'data': {
                'token': sessionJwt('restored-a',
                    account: 'account-a', family: 'family-a'),
                'user': {'id': 'account-a'}
              },
            });
        expect(await nextTab.restoreBrowserSessionForStart(), isFalse);
        expect(session.restoreCalls, 0,
            reason: 'the earlier adoption is no longer available on reload');

        serveEmailLogin(jwt('login-b'));
        session.issueScript = () => BrowserSessionResult.success({
              'success': true,
              'data': {
                'token':
                    sessionJwt('b', account: 'account-b', family: 'family-b'),
                'user': {'id': 'account-b'}
              },
            });
        var installed = false;
        final signIn = api
            .loginWithEmail(
              email: 'b@example.invalid',
              password: 'synthetic-password',
            )
            .then<void>((_) => installed = true);
        await pumpEventQueue();
        expect(session.issueCalls, 2);
        expect(installed, isFalse);
        expect(api.authAccountKey, isEmpty);

        releaseRecords.complete();
        await records;
        await signIn;
        expect(api.authAccountKey, 'account-b');
        expect(session.logoutCalls, logoutsBeforeTap + 2,
            reason: 'only B\'s own sign-in ends a browser session again: '
                'A logout does not run later against B\'s cookie');
      } finally {
        if (!releaseRecords.isCompleted) releaseRecords.complete();
      }
    });

    test('only an explicit invalid family settles a refused logout', () async {
      session.logoutScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.invalid,
          statusCode: 401);
      expect(await api.endBrowserSessionForLogout(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(_sharedLogoutKey), isTrue);
      session.logoutScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.invalid,
          statusCode: 401,
          errorCode: 'BROWSER_SESSION_INVALID');
      expect(await api.endBrowserSessionForLogout(), isTrue);
      expect(prefs.containsKey(_sharedLogoutKey), isFalse);
    });

    test('a disabled logout cannot leave a marker against a new cookie',
        () async {
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      session.logoutScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.disabled,
          statusCode: 404);
      serveEmailLogin(jwt('acct-1'));
      await api.loginWithEmail(
          email: 'b@example.invalid', password: 'synthetic-password');
      expect(session.issueCalls, 0);
      expect(api.browserSessionBearerActive, isFalse);
      expect((await SharedPreferences.getInstance()).getBool(_sharedLogoutKey),
          isTrue);
    });

    test('a legacy cookie migrates once and missing adoption denies restore',
        () async {
      var restores = 0;
      final lock = InProcessBrowserSessionLock();
      final legacy = HttpBrowserSessionApi(
        endpointUri: (path) => Uri.parse('https://example.invalid/$path'),
        client: MockClient((request) async {
          if (request.url.path == '/restore') restores++;
          return http.Response(
              jsonEncode({
                'data': {'token': sessionJwt('legacy')}
              }),
              200);
        }),
      );
      api.debugSetBrowserSessionForTesting(
          BrowserSessionController(api: legacy, lock: lock),
          isWeb: () => true);
      expect(await api.restoreBrowserSessionForStart(), isTrue);
      expect(api.getAuthToken(), sessionJwt('legacy'));
      final prefs = await SharedPreferences.getInstance();
      await pumpEventQueue();
      await prefs.reload();
      const key = 'browser_session_adopted_v1';
      expect(prefs.getBool(key), isTrue);
      await prefs.remove(key);
      final other = BackendApiService.forBrowserTabTest()
        ..resetCredentialStoreForTesting(store: AuthCredentialStore(web: true))
        ..debugSetBrowserSessionForTesting(
            BrowserSessionController(api: legacy, lock: lock),
            isWeb: () => true);
      expect(await other.restoreBrowserSessionForStart(), isFalse);
      expect(other.hasAuthSession, isFalse);
      expect(restores, 1);
    });

    for (final (name, status, again) in [
      ('busy', 503, true),
      ('too many', 429, true),
      ('refused', 401, false),
      ('lost', null, false),
    ]) {
      test('the one restore of an old session after an answer: $name',
          () async {
        var restores = 0;
        final lock = InProcessBrowserSessionLock();
        final legacy = HttpBrowserSessionApi(
          endpointUri: (path) => Uri.parse('https://example.invalid/$path'),
          client: MockClient((request) async {
            if (++restores == 1) {
              if (status == null) throw http.ClientException('lost');
              return http.Response('{}', status);
            }
            return http.Response(
                jsonEncode({
                  'data': {'token': sessionJwt('legacy')}
                }),
                200);
          }),
        );
        api.debugSetBrowserSessionForTesting(
            BrowserSessionController(api: legacy, lock: lock),
            isWeb: () => true);
        expect(await api.restoreBrowserSessionForStart(), isFalse);
        await pumpEventQueue();
        final next = BackendApiService.forBrowserTabTest()
          ..resetCredentialStoreForTesting(
              store: AuthCredentialStore(web: true))
          ..debugSetBrowserSessionForTesting(
              BrowserSessionController(api: legacy, lock: lock),
              isWeb: () => true);
        expect(await next.restoreBrowserSessionForStart(), again);
        expect(restores, again ? 2 : 1);
      });
    }

    for (final (wait, signedOut) in [
      ('request', false),
      ('start', false),
      ('start', true),
    ]) {
      test(
          'a busy answer after the $wait wait gives the restore back, '
          'unless a sign-out came first ($signedOut)', () async {
        final held = Completer<http.Response>();
        var restores = 0;
        final lock = InProcessBrowserSessionLock();
        final legacy = HttpBrowserSessionApi(
          endpointUri: (path) => Uri.parse('https://example.invalid/$path'),
          client: MockClient((request) async {
            if (++restores == 1) return held.future;
            return http.Response(
                jsonEncode({
                  'data': {'token': sessionJwt('legacy')}
                }),
                200);
          }),
        );
        api.debugSetBrowserSessionForTesting(
            BrowserSessionController(api: legacy, lock: lock),
            isWeb: () => true);
        const short = Duration(milliseconds: 20);
        if (wait == 'request') {
          api.debugSetBrowserSessionWaitsForTesting(restore: short);
          expect(await api.restoreBrowserSessionForStart(), isFalse);
        } else {
          expect(await api.restoreBrowserSessionForStart(waitLimit: short),
              isFalse);
        }
        if (signedOut) await api.clearAuth();
        held.complete(http.Response('{}', 503));
        await pumpEventQueue();
        final next = BackendApiService.forBrowserTabTest()
          ..resetCredentialStoreForTesting(
              store: AuthCredentialStore(web: true))
          ..debugSetBrowserSessionForTesting(
              BrowserSessionController(api: legacy, lock: lock),
              isWeb: () => true);
        expect(await next.restoreBrowserSessionForStart(), !signedOut);
      });
    }

    for (final reject in [false, true]) {
      test('another tab needs a durable adoption (write refused $reject)',
          () async {
        if (reject) SharedPreferencesStorePlatform.instance = _RejectAdoption();
        final lock = InProcessBrowserSessionLock();
        final other = BackendApiService.forBrowserTabTest();
        final calls = <String>[];
        final httpApi = HttpBrowserSessionApi(
          endpointUri: (path) => Uri.parse('https://example.invalid/$path'),
          client: MockClient((request) async {
            calls.add(request.url.path);
            return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {'token': sessionJwt('issued')}
                }),
                request.url.path == '/issue' ? 201 : 200);
          }),
        );
        for (final tab in [api, other]) {
          tab.resetCredentialStoreForTesting(
              store: AuthCredentialStore(web: true));
          tab.debugSetBrowserSessionForTesting(
              BrowserSessionController(api: httpApi, lock: lock),
              isWeb: () => true);
        }
        serveEmailLogin(jwt('acct-1'));
        await api.loginWithEmail(
            email: 'a@example.invalid', password: 'synthetic-password');
        expect(api.getAuthToken(), sessionJwt('issued'));
        expect(await other.restoreBrowserSessionForStart(), !reject);
        expect(calls, ['/logout', '/issue', if (!reject) '/restore']);
        expect(other.hasAuthSession, !reject);
      });
    }

    for (final failure in ['owed', 'unreadable', 'write refused']) {
      final unreadable = failure == 'unreadable';
      test('queued startup refuses abandoned issue ($failure)', () async {
        final lock = InProcessBrowserSessionLock();
        final shared = FlakyIntentStore();
        final store = _HeldStore();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('browser_session_adoption_started_v1', true);
        await prefs.setBool('browser_session_adopted_v1', true);
        var logouts = 0;
        var restores = 0;
        var issues = 0;
        final httpApi = HttpBrowserSessionApi(
          endpointUri: (path) => Uri.parse('https://example.invalid/$path'),
          client: MockClient((request) async {
            if (request.url.path == '/logout') {
              if (++logouts == 1) return http.Response('{}', 200);
              shared.readsFail = unreadable;
              return http.Response('{}', 503);
            }
            if (request.url.path == '/restore') restores++;
            if (request.url.path == '/issue') issues++;
            return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {'token': sessionJwt('abandoned')}
                }),
                request.url.path == '/issue' ? 201 : 200);
          }),
        );
        api.resetCredentialStoreForTesting(store: store);
        final other = BackendApiService.forBrowserTabTest();
        other.resetCredentialStoreForTesting(
            store: AuthCredentialStore(web: true));
        for (final tab in [api, other]) {
          tab.debugSetBrowserSessionForTesting(
              BrowserSessionController(api: httpApi, lock: lock),
              isWeb: () => true);
          tab.debugSetBrowserSessionLogoutIntentStoresForTesting(
              primary: shared, fallback: FlakyIntentStore());
        }
        serveEmailLogin(jwt('login'));
        final failed = api
            .loginWithEmail(
                email: 'a@example.invalid', password: 'made-up-password')
            .then<Object?>((_) => null, onError: (Object error) => error);
        await store.started.future;
        expect(issues, 1);
        expect(await shared.readPendingLogout(), isFalse);
        final queued = other.restoreBrowserSessionForStart();
        await pumpEventQueue();
        expect(restores, 0);
        shared.writesFail = failure == 'write refused';
        store.result.complete(false);
        expect(await failed, isNotNull);
        expect(await queued, isFalse);
        shared.readsFail = false;
        expect(await shared.readPendingLogout(), !shared.writesFail);
        await prefs.reload();
        expect(prefs.getBool('browser_session_adopted_v1'), isFalse);
        expect(logouts, 2);
        expect(restores, 0);
        expect(other.hasAuthSession, isFalse);
      });
    }

    test('a queued logout rechecks the shared marker inside the cookie lock',
        () async {
      final lock = InProcessBrowserSessionLock();
      api.debugSetBrowserSessionForTesting(
          BrowserSessionController(api: session, lock: lock),
          isWeb: () => true);
      final shared = FlakyIntentStore();
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
          primary: shared, fallback: FlakyIntentStore());
      await shared.writePendingLogout();
      final otherTab = Completer<void>();
      final held = lock.run(() => otherTab.future);
      final start = api.restoreBrowserSessionForStart();
      await pumpEventQueue();
      // Another tab confirmed the old revocation and issued its own cookie.
      await shared.clear();
      otherTab.complete();
      await held;
      expect(await start, isFalse);
      expect(session.logoutCalls, 0);
      expect(session.restoreCalls, 0);
    });

    test('a late marker write cannot land against a replacement cookie',
        () async {
      final gate = Completer<void>();
      final shared = FlakyIntentStore();
      final tab = FlakyIntentStore();
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
          primary: GatedWriteIntentStore(shared, gate: gate, freeWrites: 0),
          fallback: tab);
      api.debugSetBrowserSessionWaitsForTesting(
          operation: const Duration(milliseconds: 50));
      serveEmailLogin(jwt('acct-1'));
      Future<void> login() async {
        await api.loginWithEmail(
            email: 'b@example.invalid', password: 'synthetic-password');
      }

      await expectLater(login(), throwsStateError);
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
          primary: shared, fallback: tab);
      await expectLater(login(), throwsStateError);
      expect(session.issueCalls, 0);
      gate.complete();
      await pumpEventQueue();
      await login();
      expect(session.issueCalls, 1);
      expect(await shared.readPendingLogout(), isFalse);
    });

    test('a stalled sign-in cannot erase a previous device logout', () async {
      final marker = _StalledMarker('failed write');
      final tab = FlakyIntentStore();
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
          primary: marker, fallback: tab);
      api.debugSetBrowserSessionWaitsForTesting(
          operation: const Duration(milliseconds: 50));
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      serveEmailLogin(jwt('acct-1'));
      Future<void> login() async {
        await api.loginWithEmail(
            email: 'b@example.invalid', password: 'synthetic-password');
      }

      await expectLater(login(), throwsStateError);
      expect(marker.held, isTrue);
      expect(await marker.readPendingLogout(), isTrue);
      expect(await tab.readDependsOnSharedMarker(), isTrue);
      expect(session.issueCalls, 0);
      api.debugSimulateTabReloadForTesting();
      session.logoutScript = () => BrowserSessionResult.success({});
      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(session.logoutCalls, 2);
      expect(session.restoreCalls, 0);
      expect(await marker.readPendingLogout(), isFalse);
      await login();
      final before = session.logoutCalls;
      api.debugSimulateTabReloadForTesting();
      api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
      expect(await api.restoreBrowserSessionForStart(), isTrue);
      expect(session.restoreCalls, 1);
      expect(session.logoutCalls, before);
    });

    for (final step in [
      'receipt',
      'save',
      'failed cleanup',
      'remove',
      'failed remove',
      'write',
      'clear',
      'failed write',
      'failed clear',
      'sign_in_device_id_v1',
      'auth_onboarding_completed',
      'auth_last_sign_in_method_v1',
      'secure_account_email',
      'secure_account_email_verified_v1',
      'secure_account_status_cache_v1',
      'secure_account_status_cache_ts_v1',
    ]) {
      testWidgets('a stalled $step settles and frees the cookie lock',
          (tester) async {
        final preference = HeldSignInPreference(step)..install();
        final store = _StalledStore(step);
        final marker = _StalledMarker(step);
        final lock = InProcessBrowserSessionLock();
        final second = BrowserSessionController(api: session, lock: lock);
        api.resetCredentialStoreForTesting(store: store);
        api.debugSetBrowserSessionForTesting(
            BrowserSessionController(api: session, lock: lock),
            isWeb: () => true);
        api.debugSetBrowserSessionLogoutIntentStoresForTesting(
            primary: marker, fallback: FlakyIntentStore());
        api.debugSetBrowserSessionWaitsForTesting(
            operation: const Duration(seconds: 1));
        final token = sessionJwt('issued');
        session.issueScript = () => BrowserSessionResult.success({
              'data': {
                'token': token,
                'user': {'id': 'acct-1', 'email': 'a@example.invalid'},
              }
            });
        serveEmailLogin(jwt('acct-1'));
        bool? signedIn;
        unawaited(api
            .loginWithEmail(
                email: 'a@example.invalid', password: 'made-up-password')
            .then<void>((_) {
          signedIn = true;
        }, onError: (Object _) {
          signedIn = false;
        }));
        await tester.pump();
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(preference.started || marker.held || store.held, isTrue);
        expect(signedIn, isNotNull);
        if (step.startsWith('failed') ||
            const {'receipt', 'save', 'write', 'clear'}.contains(step)) {
          expect(signedIn, isFalse);
        } else {
          expect(signedIn, isTrue);
        }
        expect(api.getAuthToken(), signedIn == true ? token : isNull);
        if (signedIn == false && session.issueCalls > 0) {
          expect(session.logoutCalls, 2);
        }
        var renewed = false;
        unawaited(second.restore().then<void>((r) => renewed = r.isSuccess));
        await tester.pump();
        expect(renewed, isTrue);
      });
    }

    for (final timeout in [false, true]) {
      test(
          'uncommitted first issue is revoked across reload (timeout $timeout)',
          () async {
        final store = _HeldStore();
        api.resetCredentialStoreForTesting(store: store);
        final marker = FlakyIntentStore();
        api.debugSetBrowserSessionLogoutIntentStoresForTesting(
            primary: marker, fallback: FlakyIntentStore());
        serveEmailLogin(jwt('login'));
        final failed = expectLater(
            api.loginWithEmail(
                email: 'a@example.invalid', password: 'made-up-password'),
            throwsA(anything));
        await store.started.future;
        session.logoutScript = () => const BrowserSessionResult.unavailable();
        if (!timeout) store.result.complete(false);
        await failed;
        await pumpEventQueue();
        expect(session.issueCalls, 1);
        expect(session.logoutCalls, 2);
        expect(await marker.readPendingLogout(), isTrue);
        api.debugSimulateTabReloadForTesting();
        session.logoutScript =
            () => BrowserSessionResult.success({'success': true});
        expect(await api.restoreBrowserSessionForStart(), isFalse);
        expect(session.restoreCalls, 0);
        expect(await marker.readPendingLogout(), isFalse);
        expect(api.getAuthToken(), isNull);
      });
    }

    test(
        'cancel before adoption revokes, cancel after adoption keeps the cookie',
        () async {
      final store = _HeldStore();
      api.resetCredentialStoreForTesting(store: store);
      serveEmailLogin(jwt('login'));
      Future<Map<String, dynamic>> login() => api.loginWithEmail(
          email: 'a@example.invalid', password: 'made-up-password');
      final first = AuthAttempt();
      final cancelled = expectLater(first.run(login), throwsA(anything));
      await store.started.future;
      first.cancel();
      store.result.complete(true);
      await cancelled;
      await pumpEventQueue();
      expect(api.getAuthToken(), isNull);
      expect(session.logoutCalls, 2);
      api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
      final second = AuthAttempt();
      await second.run(login);
      second.cancel();
      await pumpEventQueue();
      expect(api.getAuthToken(), jwt('session'));
      expect(session.logoutCalls, 3);
    });

    test('issues a session and keeps only the session-bound bearer', () async {
      serveEmailLogin(jwt('login'));

      await api.loginWithEmail(
          email: 'a@example.invalid', password: 'pw-pw-pw-pw');

      expect(session.issueCalls, 1);
      expect(session.lastLoginToken, jwt('login'));
      expect(api.getAuthToken(), jwt('session'));
      expect(api.getAuthToken(), isNot(jwt('login')));
      expect(api.browserSessionBearerActive, isTrue);
      await expectNoCredentialStorage(jwt('session'));
      await expectNoCredentialStorage(jwt('login'));
    });

    test('when issue fails the user stays signed in for this tab only',
        () async {
      serveEmailLogin(jwt('login'));
      session.issueScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.disabled,
          statusCode: 404);

      await api.loginWithEmail(
          email: 'a@example.invalid', password: 'pw-pw-pw-pw');

      expect(api.getAuthToken(), jwt('login'));
      expect(api.browserSessionBearerActive, isFalse);
      await expectNoCredentialStorage(jwt('login'));
    });

    test('a transient issue failure does not throw out of the sign-in',
        () async {
      serveEmailLogin(jwt('login'));
      session.issueScript = () => const BrowserSessionResult.unavailable();

      final result = await api.loginWithEmail(
          email: 'a@example.invalid', password: 'pw-pw-pw-pw');

      expect(result['success'], isTrue);
      expect(api.getAuthToken(), jwt('login'));
    });

    test('A to B issue failure confirms cookie revocation before fallback',
        () async {
      serveEmailLogin(jwt('login-a'));
      await api.loginWithEmail(
          email: 'a@example.invalid', password: 'pw-pw-pw-pw');
      session.onLogout = () {
        session.restoreScript = () => BrowserSessionResult.failure(
            BrowserSessionOutcome.invalid,
            statusCode: 401);
      };
      session.issueScript = () => const BrowserSessionResult.unavailable();
      serveEmailLogin(jwt('login-b'));

      await api.loginWithEmail(
          email: 'b@example.invalid', password: 'pw-pw-pw-pw');
      expect(api.getAuthToken(), jwt('login-b'));
      expect(session.logoutCalls, 3);
      await api.clearAuth();
      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(api.getAuthToken(), isNull);
    });

    test('failed cookie revocation denies an email account switch', () async {
      serveEmailLogin(jwt('login-a'));
      await api.loginWithEmail(
          email: 'a@example.invalid', password: 'pw-pw-pw-pw');
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      serveEmailLogin(jwt('login-b'));

      await expectLater(
        api.loginWithEmail(email: 'b@example.invalid', password: 'pw-pw-pw-pw'),
        throwsStateError,
      );
      expect(api.getAuthToken(), jwt('session'));
      expect(session.issueCalls, 1);
    });

    test('native never calls the session client', () async {
      api.debugSetBrowserSessionForTesting(
        BrowserSessionController(
            api: session, lock: InProcessBrowserSessionLock()),
        isWeb: () => false,
      );
      serveEmailLogin(jwt('login'));

      await api.loginWithEmail(
          email: 'a@example.invalid', password: 'pw-pw-pw-pw');
      expect(api.getAuthToken(), jwt('login'));

      // With no bearer, a native start must not restore either.
      await api.clearAuth();
      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);
      await api.endBrowserSessionForLogout();

      expect(session.issueCalls, 0);
      expect(session.restoreCalls, 0);
      expect(session.logoutCalls, 0);
      expect(api.getAuthToken(), isNull);
    });
  });

  group('restore on start', () {
    test('a successful restore hydrates the bearer like an email sign-in',
        () async {
      expect(api.getAuthToken(), isNull);

      final restored = await api.restoreBrowserSessionForStart();

      expect(restored, isTrue);
      expect(session.restoreCalls, 1);
      expect(api.getAuthToken(), jwt('restored'));
      expect(api.browserSessionBearerActive, isTrue);
      await expectNoCredentialStorage(jwt('restored'));
    });

    test('a refused restore settles to guest and is not retried', () async {
      session.restoreScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.invalid,
          statusCode: 401);

      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);
      expect(api.getAuthToken(), isNull);
      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);

      expect(session.restoreCalls, 1);
      expect(api.getAuthToken(), isNull);
    });

    test(
        'a session ended elsewhere asks to sign in, also when the check ends it',
        () async {
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': sessionJwt('restored'),
              'user': {'id': 'acct-1'}
            },
          });
      expect(await api.restoreBrowserSessionForStart(), isTrue);
      expect(api.browserSessionBearerActive, isTrue);
      api.setHttpClient(MockClient((request) async => http.Response(
          '{"success":false,"error":"Invalid or expired token",'
          '"errorCode":"AUTH_REQUIRED"}',
          401)));
      session.restoreScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.invalid,
          statusCode: 401,
          errorCode: 'BROWSER_SESSION_INVALID');
      final gate = SecurityGateProvider();
      addTearDown(gate.dispose);

      final result = await gate.handleAuthFailure(const AuthFailureContext(
        statusCode: 401,
        method: 'POST',
        path: '/api/community/posts',
        body: '{"errorCode":"AUTH_REQUIRED"}',
      ));

      expect(result.outcome, AuthReauthOutcome.failed);
      expect(api.hasAuthSession, isFalse);
    });

    test('a 503 keeps the tab signed out and backs off before retrying',
        () async {
      session.restoreScript = () => const BrowserSessionResult.unavailable();

      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);
      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);

      expect(session.restoreCalls, 1);
      expect(api.getAuthToken(), isNull);
    });

    for (final pageFirst in [true, false]) {
      for (final duringSave in [true, false]) {
        test(
            'cancel only one waiter (page first $pageFirst, saving $duringSave)',
            () async {
          final lock = InProcessBrowserSessionLock();
          final gate = Completer<void>();
          unawaited(lock.run(() => gate.future));
          final store = _HeldStore();
          api.resetCredentialStoreForTesting(store: store);
          api.debugSetBrowserSessionForTesting(
              BrowserSessionController(api: session, lock: lock),
              isWeb: () => true);
          api.setAuthTokenForTesting(expiredSessionJwt('old'));
          session.restoreScript = () => BrowserSessionResult.success({
                'data': {'token': sessionJwt('next')}
              });
          final owner = AuthAttempt();
          Future<bool> page() => owner.run(() => api.restoreExistingSession());
          final first = pageFirst ? page() : api.restoreExistingSession();
          await pumpEventQueue();
          final second = pageFirst ? api.restoreExistingSession() : page();
          await pumpEventQueue();
          if (!duringSave) owner.cancel();
          gate.complete();
          await store.started.future;
          if (duringSave) owner.cancel();
          store.result.complete(true);
          expect(await first, !pageFirst);
          expect(await second, pageFirst);
          expect(session.restoreCalls, 1);
          expect(api.getAuthToken(), sessionJwt('next'));
          expect(api.browserSessionRestoreUnavailable, isFalse);
        });
      }
    }

    test('overlapping restores in one tab make a single restore call',
        () async {
      session.restoreGate = Completer<void>();

      final first = api.restoreExistingSession(allowRefresh: false);
      final second = api.restoreExistingSession(allowRefresh: false);
      session.restoreGate!.complete();

      expect(await Future.wait([first, second]), [true, true]);
      expect(session.restoreCalls, 1);
      expect(api.getAuthToken(), jwt('restored'));
    });

    test('a start restore remains pending until the cookie request settles',
        () async {
      session.restoreGate = Completer<void>();

      var settled = false;
      final restore = api.restoreBrowserSessionForStart().then((value) {
        settled = true;
        return value;
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(settled, isFalse);
      expect(api.getAuthToken(), isNull);
      session.restoreGate!.complete();
      expect(await restore, isTrue);
      expect(api.getAuthToken(), jwt('restored'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(api.getAuthToken(), jwt('restored'));
    });

    test('settled restore failure is visible and is not replayed automatically',
        () async {
      session.restoreScript = () => const BrowserSessionResult.unavailable();
      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(api.browserSessionRestoreUnavailable, isTrue);
      expect(session.restoreCalls, 1);
      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);
      expect(session.restoreCalls, 1);
    });

    test(
        'startup wait expiry fences late restore while its cookie lock remains held',
        () async {
      session.restoreGate = Completer<void>();
      expect(
        await api.restoreBrowserSessionForStart(
          waitLimit: const Duration(milliseconds: 20),
        ),
        isFalse,
      );
      expect(api.browserSessionRestoreUnavailable, isTrue);
      expect(api.getAuthToken(), isNull);
      final logout = api.endBrowserSessionForLogout();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(session.logoutCalls, 0);
      session.restoreGate!.complete();
      await logout;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(api.getAuthToken(), isNull);
      expect(session.restoreCalls, 1);
      expect(session.logoutCalls, 1);
    });
  });

  group('logout', () {
    test('revokes the session and blocks restoration until the next sign-in',
        () async {
      await api.restoreBrowserSessionForStart();
      expect(api.browserSessionBearerActive, isTrue);

      await api.endBrowserSessionForLogout();
      await api.clearAuth();

      expect(session.logoutCalls, 1);
      expect(api.getAuthToken(), isNull);
      expect(api.browserSessionBearerActive, isFalse);
      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);
      expect(session.restoreCalls, 1);
    });

    test('a failed revoke still clears local state', () async {
      await api.restoreBrowserSessionForStart();
      session.logoutScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.unavailable,
          statusCode: 503);

      expect(await api.endBrowserSessionForLogout(), isFalse);
      await api.clearAuth();

      expect(api.getAuthToken(), isNull);
      expect(
        (await SharedPreferences.getInstance())
            .getBool('browser_session_pending_logout_v1'),
        isTrue,
      );
      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(session.restoreCalls, 1);
      expect(session.logoutCalls, 2);
    });

    test('404 retains pending revocation through feature re-enable', () async {
      session.logoutScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.disabled,
          statusCode: 404);
      expect(await api.endBrowserSessionForLogout(requireConfirmation: true),
          isTrue);
      expect(
        (await SharedPreferences.getInstance())
            .getBool('browser_session_pending_logout_v1'),
        isTrue,
      );
      session.logoutScript =
          () => BrowserSessionResult.success({'success': true});
      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(session.restoreCalls, 0);
      expect(
        (await SharedPreferences.getInstance())
            .getBool('browser_session_pending_logout_v1'),
        isNull,
      );
    });
  });

  group('other sign-ins on web', () {
    /// Every request answers [body]: each sign-in below makes one request.
    void serveAll(Map<String, dynamic> body, {int status = 200}) {
      api.setHttpClient(MockClient((request) async {
        return http.Response(jsonEncode(body), status);
      }));
    }

    Map<String, dynamic> bearerBody(String token) => {
          'success': true,
          'data': {
            'token': token,
            'user': {'id': 'acct-2'},
          },
        };

    test('wallet sign-in ends the browser session before its bearer is kept',
        () async {
      String? tokenDuringRevoke = 'not revoked';
      session.onLogout = () => tokenDuringRevoke = api.getAuthToken();
      serveAll(bearerBody(jwt('wallet')));

      await api.loginWithWallet(
          walletAddress: 'wallet-1', signature: 'sig', message: 'msg');

      expect(session.logoutCalls, 1);
      expect(tokenDuringRevoke, isNull);
      expect(session.issueCalls, 0);
      expect(session.restoreCalls, 0);
      expect(api.getAuthToken(), jwt('wallet'));
      expect(api.browserSessionBearerActive, isFalse);
      await expectNoCredentialStorage(jwt('wallet'));
    });

    test('Google, passkey and email registration each end the browser session',
        () async {
      serveAll(bearerBody(jwt('google')));
      await api.loginWithGoogle(code: 'one-time-code', origin: 'web');
      expect(session.logoutCalls, 1);
      expect(api.getAuthToken(), jwt('google'));

      serveAll(bearerBody(jwt('passkey')));
      await api.verifyPasskeyLogin(responsePayload: {'id': 'credential-1'});
      expect(session.logoutCalls, 2);
      expect(api.getAuthToken(), jwt('passkey'));

      serveAll(bearerBody(jwt('register')), status: 201);
      await api.registerWithEmail(
          email: 'b@example.invalid', password: 'pw-pw-pw-pw');
      expect(session.logoutCalls, 3);
      expect(api.getAuthToken(), jwt('register'));
      expect(session.issueCalls, 0);
      expect(session.restoreCalls, 0);
    });

    test('a registration that returns no bearer ends nothing', () async {
      serveAll({
        'success': true,
        'data': {
          'user': {'id': 'acct-2'}
        },
      }, status: 201);

      await api.registerWithEmail(
          email: 'b@example.invalid', password: 'pw-pw-pw-pw');

      expect(session.logoutCalls, 0);
      expect(api.getAuthToken(), isNull);
    });

    test('email registration sends the selected terms version and locale',
        () async {
      Map<String, dynamic>? sentBody;
      api.setHttpClient(MockClient((request) async {
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode(bearerBody(jwt('register-terms'))),
          201,
        );
      }));

      await api.registerWithEmail(
        email: 'terms@example.invalid',
        password: 'synthetic-password',
        termsAccepted: const <String, String>{
          'version': '2026-12-24',
          'locale': 'sl',
        },
      );

      expect(
        sentBody?['termsAccepted'],
        const <String, String>{'version': '2026-12-24', 'locale': 'sl'},
      );
    });

    test('provider terms acceptance only reports a matching server receipt',
        () async {
      api.setAuthTokenForTesting(jwt('terms-owner'));
      const terms = <String, String>{
        'version': '2026-12-24',
        'locale': 'en',
      };
      api.setHttpClient(MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/auth/terms');
        expect(
          (jsonDecode(request.body) as Map<String, dynamic>)['termsAccepted'],
          terms,
        );
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{'termsAccepted': terms},
          }),
          200,
        );
      }));

      expect(
        await api.recordTermsAcceptance(termsAccepted: terms),
        isTrue,
      );

      api.setHttpClient(MockClient((_) async => http.Response('{}', 404)));
      expect(
        await api.recordTermsAcceptance(termsAccepted: terms),
        isFalse,
        reason: 'the not-yet-live endpoint does not become an auth failure',
      );

      api.setHttpClient(MockClient((_) async => http.Response(
            jsonEncode(<String, dynamic>{'success': true}),
            200,
          )));
      expect(
        await api.recordTermsAcceptance(termsAccepted: terms),
        isFalse,
        reason:
            'a successful response without a matching echo is not acceptance',
      );
    });

    test('provider terms receipt fields confirm only their matching version',
        () async {
      AccountSessionFixture.start(
        accountId: 'terms-owner-production-receipt',
      );
      const terms = <String, String>{
        'version': '2026-12-24',
        'locale': 'sl',
      };
      api.setHttpClient(MockClient((_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'termsAcceptedVersion': '2026-12-24',
                'termsAcceptedAt': '2026-12-25T10:00:00.000Z',
              },
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          )));

      expect(await api.recordTermsAcceptance(termsAccepted: terms), isTrue);

      api.setHttpClient(MockClient((_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'termsAcceptedVersion': '2026-12-23',
                'termsAcceptedAt': '2026-12-25T10:00:00.000Z',
              },
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          )));

      expect(await api.recordTermsAcceptance(termsAccepted: terms), isFalse,
          reason:
              'a receipt for another version cannot confirm this acceptance');
    });

    test('a failed revoke denies wallet sign-in and preserves current account',
        () async {
      await api.restoreBrowserSessionForStart();
      final previousToken = api.getAuthToken();
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      serveAll(bearerBody(jwt('wallet')));

      await expectLater(
        api.loginWithWallet(
            walletAddress: 'wallet-1', signature: 'sig', message: 'msg'),
        throwsStateError,
      );

      expect(session.logoutCalls, 1);
      expect(api.getAuthToken(), previousToken);
      expect(api.browserSessionBearerActive, isTrue);
    });

    test('a disabled browser-session endpoint keeps legacy wallet sign-in',
        () async {
      session.logoutScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.disabled,
          statusCode: 404);
      serveAll(bearerBody(jwt('wallet')));

      final result = await api.loginWithWallet(
          walletAddress: 'wallet-1', signature: 'sig', message: 'msg');

      expect(session.logoutCalls, 1);
      expect(result['success'], isTrue);
      expect(api.getAuthToken(), jwt('wallet'));
    });

    test('native sign-in never calls the session client', () async {
      api.debugSetBrowserSessionForTesting(
        BrowserSessionController(
            api: session, lock: InProcessBrowserSessionLock()),
        isWeb: () => false,
      );
      serveAll(bearerBody(jwt('wallet')));

      await api.loginWithWallet(
          walletAddress: 'wallet-1', signature: 'sig', message: 'msg');

      expect(session.logoutCalls, 0);
      expect(api.getAuthToken(), jwt('wallet'));
    });

    test(
        'a direct bind returning an older plain token keeps its browser family',
        () async {
      final original = sessionJwt('before');
      final renewed = sessionJwt('after');
      var restores = 0;
      final endpoints = HttpBrowserSessionApi(
          endpointUri: (path) => Uri.parse('https://example.invalid/$path'),
          client: MockClient((request) async => http.Response(
              jsonEncode({
                'data': {'token': ++restores == 1 ? original : renewed}
              }),
              200)));
      api.debugSetBrowserSessionForTesting(
          BrowserSessionController(
              api: endpoints, lock: InProcessBrowserSessionLock()),
          isWeb: () => true);
      expect(await api.restoreBrowserSessionForStart(), isTrue);
      serveAll({
        'success': true,
        'data': {
          'token':
              AccountSessionFixture.jwt(accountId: 'acct-1', wallet: 'sample'),
          'user': {'id': 'acct-1'},
        },
      });
      final answer =
          await api.bindAuthenticatedWallet('sample', signature: 'test');
      expect(restores, 2);
      expect(answer['data']['token'], renewed);
      expect(api.getAuthToken(), renewed);
      expect(api.browserSessionBearerActive, isTrue);
    });

    test('a proof bind restores the family and never installs a plain JWT',
        () async {
      final original = sessionJwt('original');
      final renewed = sessionJwt('linked');
      final proof = jwt('acct-1');
      session.restoreScript = () => BrowserSessionResult.success({
            'data': {'token': original}
          });
      expect(await api.restoreBrowserSessionForStart(), isTrue);
      final attempt = AuthAttempt();
      serveEmailLogin(proof);
      await attempt.confirm(() => api.loginWithEmail(
          email: 'person@example.test', password: 'made-up-password'));
      expect(api.getAuthToken(), original);
      session.restoreScript = () => BrowserSessionResult.success({
            'data': {'token': renewed}
          });
      String? bearer;
      api.setHttpClient(MockClient((request) async {
        bearer = request.headers['Authorization'];
        return http.Response(
            jsonEncode(bearerBody(AccountSessionFixture.jwt(
                accountId: 'acct-1', wallet: 'sample'))),
            200);
      }));
      final answer = await attempt.retry(
          () => api.bindAuthenticatedWallet('sample', signature: 'made-up'));
      expect(bearer, 'Bearer $proof');
      expect(answer['data']['token'], renewed);
      expect(api.getAuthToken(), renewed);
      expect(api.browserSessionBearerActive, isTrue);
      expect(session.logoutCalls, 0);
      expect(session.issueCalls, 0);
      expect(session.restoreCalls, 2);
    });

    test('a proof bind in a tab without a browser family takes the wallet',
        () async {
      final original = jwt('acct-1');
      serveAll(bearerBody(original));
      await api.loginWithWallet(
          walletAddress: 'first', signature: 'sig', message: 'msg');
      final logouts = session.logoutCalls;
      final attempt = AuthAttempt();
      serveEmailLogin(jwt('acct-1'));
      await attempt.confirm(() => api.loginWithEmail(
          email: 'person@example.test', password: 'made-up-password'));
      expect(api.getAuthToken(), original);
      final linked =
          AccountSessionFixture.jwt(accountId: 'acct-1', wallet: 'sample');
      serveAll(bearerBody(linked));
      await attempt.retry(
          () => api.bindAuthenticatedWallet('sample', signature: 'made-up'));
      expect(api.getAuthToken(), linked);
      expect(attempt.current, isTrue);
      expect(session.issueCalls, 0);
      expect(session.logoutCalls, logouts);
    });

    test('bind-wallet from a session-bound bearer keeps the browser session',
        () async {
      await api.restoreBrowserSessionForStart();
      expect(api.browserSessionBearerActive, isTrue);
      serveAll(bearerBody(jwt('restored-bound')));

      await api.bindAuthenticatedWallet('wallet-1', signature: 'sig');

      expect(session.logoutCalls, 0);
      expect(api.getAuthToken(), jwt('restored-bound'));
      expect(api.browserSessionBearerActive, isTrue);
    });

    test('the signature of the signed-in account keeps the browser session',
        () async {
      session.restoreScript = () => BrowserSessionResult.success({
            'data': {'token': sessionJwt('restored')}
          });
      await api.restoreBrowserSessionForStart();
      expect(api.browserSessionBearerActive, isTrue);
      final signed =
          AccountSessionFixture.jwt(accountId: 'acct-1', wallet: 'sample');
      serveAll(bearerBody(signed));

      for (var signature = 1; signature <= 2; signature++) {
        await api.loginWithWallet(
            walletAddress: 'sample',
            signature: 'sig-$signature',
            message: 'msg',
            signedInAs: api.getAuthToken());
        expect(api.getAuthToken(), signed);
        expect(session.logoutCalls, 0);
      }

      // What a new page would find: nothing is owed and the cookie is usable.
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(prefs.getBool('browser_session_adopted_v1'), isNot(isFalse));
      expect(await api.endBrowserSessionForLogout(), isTrue);
      expect(session.logoutCalls, 1);
    });

    test('the signature of another account still ends the browser session',
        () async {
      session.restoreScript = () => BrowserSessionResult.success({
            'data': {'token': sessionJwt('restored')}
          });
      await api.restoreBrowserSessionForStart();
      final other =
          AccountSessionFixture.jwt(accountId: 'acct-2', wallet: 'sample');
      serveAll(bearerBody(other));

      await api.loginWithWallet(
          walletAddress: 'sample', signature: 'sig', message: 'msg');

      expect(api.getAuthToken(), other);
      expect(session.logoutCalls, 1);
    });

    test('bind-wallet from an unbound bearer ends the browser session',
        () async {
      serveAll(bearerBody(jwt('wallet')));
      await api.loginWithWallet(
          walletAddress: 'wallet-1', signature: 'sig', message: 'msg');
      serveAll(bearerBody(jwt('bound-wallet')));

      await api.bindAuthenticatedWallet('wallet-2', signature: 'sig');

      expect(session.logoutCalls, 2);
      expect(api.getAuthToken(), jwt('bound-wallet'));
      expect(api.browserSessionBearerActive, isFalse);
    });
  });

  group('401 from the normal API', () {
    test('one restore then one retry with the restored bearer', () async {
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {'token': sessionJwt('restored')},
          });
      await api.restoreBrowserSessionForStart();
      var calls = 0;
      final seen = <String>[];
      api.setHttpClient(MockClient((request) async {
        // The client also reports the failed call to diagnostics; not counted.
        if (request.url.path != '/api/profiles/me') {
          return http.Response('{}', 200);
        }
        calls += 1;
        seen.add(
            '${request.method} ${request.url.path} ${request.headers['Authorization']}');
        if (calls == 1) {
          expect(request.headers['Authorization'],
              'Bearer ${sessionJwt('restored')}');
          return http.Response('{"success":false}', 401);
        }
        expect(request.headers['Authorization'],
            'Bearer ${sessionJwt('rotated')}');
        return http.Response('{"success":true,"data":{"id":"acct-1"}}', 200);
      }));
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {'token': sessionJwt('rotated')},
          });

      final profile = await api.getMyProfile();

      expect(profile['success'], isTrue, reason: '$seen');
      expect(calls, 2, reason: '$seen');
      expect(session.restoreCalls, 2);
      expect(api.getAuthToken(), sessionJwt('rotated'));
    });

    for (final code in ['REAUTH_REQUIRED', 'REAUTH_FAILED']) {
      for (final gap in ['', '  ']) {
        test('$code with ${gap.length} spaces keeps the browser session',
            () async {
          session.restoreScript = () => BrowserSessionResult.success({
                'success': true,
                'data': {'token': sessionJwt('restored')},
              });
          await api.restoreBrowserSessionForStart();
          var calls = 0;
          api.setHttpClient(MockClient((request) async {
            if (request.url.path != '/api/account/data-export') {
              return http.Response('{}', 200);
            }
            calls++;
            return http.Response('{"errorCode":$gap"$code"}', 401);
          }));
          await expectLater(
              api.fetchAccountDataExport(),
              throwsA(isA<BackendApiRequestException>()
                  .having((e) => e.apiCode, 'code', code)));
          expect(calls, 1);
          expect(session.restoreCalls, 1);
          expect(api.getAuthToken(), sessionJwt('restored'));
        });
      }
    }

    test('a request for a fresh sign-in neither restores nor repeats',
        () async {
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {'token': sessionJwt('restored')},
          });
      await api.restoreBrowserSessionForStart();
      var calls = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/account/data-export') {
          return http.Response('{}', 200);
        }
        calls += 1;
        return http.Response(
            '{"success":false,"errorCode":"REAUTH_REQUIRED"}', 401);
      }));

      await expectLater(
        api.fetchAccountDataExport(),
        throwsA(isA<BackendApiRequestException>()
            .having((e) => e.apiCode, 'apiCode', 'REAUTH_REQUIRED')),
      );

      expect(calls, 1);
      expect(session.restoreCalls, 1);
      expect(api.getAuthToken(), sessionJwt('restored'));
    });

    test('a bounded private read stays bounded after the restore', () async {
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {'token': sessionJwt('restored')},
          });
      await api.restoreBrowserSessionForStart();
      var calls = 0;
      api.setHttpClient(MockClient((request) async {
        if (!request.url.path.endsWith('/images/thumb/photo_00000')) {
          return http.Response('{}', 200);
        }
        calls += 1;
        if (calls == 1) return http.Response('{"success":false}', 401);
        // The retry sends back more than the image limit. It must be refused
        // unread, as the first attempt's bound would refuse it.
        return http.Response.bytes(Uint8List(2 * 1024 * 1024), 200, headers: {
          'content-type': 'image/jpeg',
          'cache-control': 'private, no-store',
        });
      }));
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {'token': sessionJwt('rotated')},
          });

      final digest = 'a' * 64;
      await expectLater(
        api.getSpatialMaskReviewImage('attempt-1',
            url:
                '/api/spatial/reconstructions/attempt-1/mask-review/images/thumb/photo_00000?set=$digest',
            kind: 'thumb',
            name: 'photo_00000',
            reviewSet: digest),
        throwsA(isA<FormatException>()),
      );
      expect(calls, 2);
      expect(session.restoreCalls, 2);
    });

    for (final mutation in [false, true]) {
      test('delayed A ${mutation ? 'POST' : 'GET'} 401 is not replayed as B',
          () async {
        session.restoreScript = () => BrowserSessionResult.success({
              'success': true,
              'data': {'token': sessionJwt('account-a')},
            });
        await api.restoreBrowserSessionForStart();
        final entered = Completer<void>();
        final response = Completer<http.Response>();
        var protectedCalls = 0;
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/api/auth/login/email')) {
            return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'token': jwt('login-b'),
                    'user': {'id': 'acct-2'}
                  },
                }),
                200);
          }
          protectedCalls += 1;
          if (protectedCalls == 1) {
            entered.complete();
            return response.future;
          }
          return http.Response('{}', 200);
        }));
        session.issueScript = () => BrowserSessionResult.success({
              'success': true,
              'data': {
                'token': sessionJwt('account-b',
                    account: 'acct-2', family: 'family-b'),
              },
            });

        final Future<dynamic> pending = mutation
            ? api.createArtworkComment(artworkId: 'art-1', content: 'hello')
            : api.getMyProfile();
        await entered.future;
        await api.loginWithEmail(
            email: 'b@example.invalid', password: 'pw-pw-pw-pw');
        response.complete(http.Response('{"success":false}', 401));
        if (mutation) {
          await expectLater(pending, throwsA(anything));
        } else {
          expect((await pending)['success'], isFalse);
        }
        expect(protectedCalls, 1);
        expect(
          api.getAuthToken(),
          sessionJwt('account-b', account: 'acct-2', family: 'family-b'),
        );
      });
    }

    test('a refused restore ends the session instead of retrying forever',
        () async {
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {'token': sessionJwt('restored')},
          });
      await api.restoreBrowserSessionForStart();
      var calls = 0;
      api.setHttpClient(MockClient((_) async {
        calls += 1;
        return http.Response('{"success":false}', 401);
      }));
      session.restoreScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.invalid,
          statusCode: 401);

      final profile = await api.getMyProfile();

      expect(profile['success'], isFalse);
      expect(calls, 1);
      expect(session.restoreCalls, 2);
      expect(api.getAuthToken(), isNull);
    });
  });

  Map<String, dynamic> bearerBodyFor(String token) => {
        'success': true,
        'data': {
          'token': token,
          'user': {'id': 'acct-2'},
        },
      };

  /// A tab holding the session-bound bearer [token], restored from the cookie.
  Future<void> startTabWithSession(String token) async {
    session.restoreScript = () => BrowserSessionResult.success({
          'success': true,
          'data': {
            'token': token,
            'user': {'id': 'acct-1'}
          },
        });
    expect(await api.restoreBrowserSessionForStart(), isTrue);
    expect(api.getAuthToken(), token);
  }

  group('cross-tab 401 recovery', () {
    final tabAToken = sessionJwt('a1', account: 'acct-1', family: 'family-a');
    final tabAReturnToken =
        sessionJwt('a2', account: 'acct-1', family: 'family-a');
    final tabBToken = sessionJwt('b1', account: 'acct-2', family: 'family-b');

    setUp(() {
      api.debugSetBrowserSessionWaitsForTesting(
        restore: const Duration(seconds: 2),
        operation: const Duration(seconds: 2),
      );
    });

    /// Tab B signs in elsewhere: the shared cookie now belongs to B's family and
    /// A's family is revoked. Only that cookie-level effect reaches tab A. Tab
    /// A's memory is untouched, exactly as with a second browser tab.
    void tabBSignsInElsewhere() {
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': tabBToken,
              'user': {'id': 'acct-2'}
            },
          });
    }

    test(
        'a delayed A GET 401 after B signs in elsewhere is not replayed or adopted as B',
        () async {
      await startTabWithSession(tabAToken);
      final sent = <String>[];
      final entered = Completer<void>();
      final release = Completer<http.Response>();
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/profiles/me') {
          return http.Response('{}', 200);
        }
        sent.add(request.headers['Authorization'] ?? '');
        if (sent.length == 1) {
          entered.complete();
          return release.future;
        }
        return http.Response('{"success":true,"data":{"id":"acct-2"}}', 200);
      }));

      final pending = api.getMyProfile();
      await entered.future;
      tabBSignsInElsewhere();
      release.complete(http.Response('{"success":false}', 401));
      final profile = await pending;

      expect(profile['success'], isFalse);
      expect(sent, ['Bearer $tabAToken']);
      expect(api.getAuthToken(), isNull);
      expect(api.browserSessionBearerActive, isFalse);
      expect(session.restoreCalls, 2);
    });

    test(
        'a delayed A POST 401 after B signs in elsewhere is never replayed as B',
        () async {
      await startTabWithSession(tabAToken);
      final sent = <String>[];
      final entered = Completer<void>();
      final release = Completer<http.Response>();
      api.setHttpClient(MockClient((request) async {
        if (request.method != 'POST') return http.Response('{}', 200);
        sent.add(request.headers['Authorization'] ?? '');
        if (sent.length == 1) {
          entered.complete();
          return release.future;
        }
        return http.Response('{"success":true,"data":{}}', 201);
      }));

      // likeArtwork is an authenticated POST marked idempotent, so it is the
      // replay-safe kind that may take the one recovery retry.
      final pending = api.likeArtwork('art-1');
      await entered.future;
      tabBSignsInElsewhere();
      release.complete(http.Response('{"success":false}', 401));
      await pending.catchError((Object _) => null);

      // The public-action fallback may send an unauthenticated request; no
      // request may carry B's bearer, and A's POST is not replayed with A.
      expect(sent.first, 'Bearer $tabAToken');
      expect(sent.where((h) => h.contains(tabBToken)), isEmpty);
      expect(sent.where((h) => h == 'Bearer $tabAToken'), hasLength(1));
      expect(api.getAuthToken(), isNull);
      expect(session.restoreCalls, 2);
    });

    test(
        'an expired A bearer restored after B signs in elsewhere is refused, not replaced by B',
        () async {
      api.setAuthTokenForTesting(
          expiredSessionJwt('a0', account: 'acct-1', family: 'family-a'));
      tabBSignsInElsewhere();
      final sent = <String>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/profiles/me') {
          return http.Response('{}', 200);
        }
        sent.add(request.headers['Authorization'] ?? '');
        return http.Response('{"success":false}', 401);
      }));

      final profile = await api.getMyProfile();

      expect(profile['success'], isFalse);
      expect(sent.any((h) => h.contains(tabBToken)), isFalse);
      expect(api.getAuthToken(), isNull);
      expect(session.restoreCalls, 1);
    });

    test('concurrent A 401s share one restore and both refuse B without replay',
        () async {
      await startTabWithSession(tabAToken);
      session.restoreGate = Completer<void>();
      final sent = <String>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/profiles/me') {
          return http.Response('{}', 200);
        }
        sent.add(request.headers['Authorization'] ?? '');
        return http.Response('{"success":false}', 401);
      }));

      final first = api.getMyProfile();
      final second = api.getMyProfile();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      tabBSignsInElsewhere();
      session.restoreGate!.complete();
      final results = await Future.wait([first, second]);

      expect(results.map((r) => r['success']), [false, false]);
      expect(sent, hasLength(2));
      expect(sent.any((h) => h.contains(tabBToken)), isFalse);
      expect(session.restoreCalls, 2);
      expect(api.getAuthToken(), isNull);
    });

    test(
        'same-family refresh serves concurrent A 401s with one restore and retries both',
        () async {
      await startTabWithSession(tabAToken);
      session.restoreGate = Completer<void>();
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': tabAReturnToken,
              'user': {'id': 'acct-1'}
            },
          });
      final sent = <String>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/profiles/me') {
          return http.Response('{}', 200);
        }
        sent.add(request.headers['Authorization'] ?? '');
        if (sent.length <= 2) return http.Response('{"success":false}', 401);
        return http.Response('{"success":true,"data":{"id":"acct-1"}}', 200);
      }));

      final first = api.getMyProfile();
      final second = api.getMyProfile();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      session.restoreGate!.complete();
      final results = await Future.wait([first, second]);

      expect(results.map((r) => r['success']), [true, true]);
      expect(session.restoreCalls, 2);
      expect(api.getAuthToken(), tabAReturnToken);
      expect(sent.sublist(2), [
        'Bearer $tabAReturnToken',
        'Bearer $tabAReturnToken',
      ]);
    });

    test(
        'a restore that settles late after its wait never adopts, even when a sign-in follows',
        () async {
      api.debugSetBrowserSessionWaitsForTesting(
        restore: const Duration(milliseconds: 30),
        operation: const Duration(seconds: 2),
      );
      session.restoreGate = Completer<void>();
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': tabAToken,
              'user': {'id': 'acct-1'}
            },
          });

      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(api.browserSessionRestoreUnavailable, isTrue);

      serveEmailLogin(jwt('login-c'));
      session.issueScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': sessionJwt('c1', account: 'acct-3', family: 'family-c'),
              'user': {'id': 'acct-3'}
            },
          });
      final signIn = api.loginWithEmail(
        email: 'c@example.invalid',
        password: 'pw-pw-pw-pw',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      session.restoreGate!.complete();
      await signIn;

      expect(
        api.getAuthToken(),
        sessionJwt('c1', account: 'acct-3', family: 'family-c'),
      );
      expect(api.getAuthToken(), isNot(tabAToken));
      expect(session.restoreCalls, 1);
    });
  });

  group('bounded browser-session waits', () {
    setUp(() {
      api.debugSetBrowserSessionWaitsForTesting(
        restore: const Duration(milliseconds: 30),
        operation: const Duration(milliseconds: 30),
      );
    });

    test('a never-settling pending-logout revoke cannot hold startup',
        () async {
      SharedPreferences.setMockInitialValues({
        'browser_session_pending_logout_v1': true,
      });
      session.logoutGate = Completer<void>();

      final restored = await api
          .restoreBrowserSessionForStart()
          .timeout(const Duration(seconds: 2));

      expect(restored, isFalse);
      expect(api.browserSessionRestoreUnavailable, isTrue);
      expect(session.restoreCalls, 0);
      expect(api.getAuthToken(), isNull);
      session.logoutGate!.complete();
    });

    test('a never-settling startup restore settles unavailable and stays inert',
        () async {
      session.restoreGate = Completer<void>();
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': jwt('late'),
              'user': {'id': 'acct-1'}
            },
          });

      expect(
        await api.restoreBrowserSessionForStart().timeout(
              const Duration(seconds: 2),
            ),
        isFalse,
      );
      expect(api.browserSessionRestoreUnavailable, isTrue);
      session.restoreGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(api.getAuthToken(), isNull);
      expect(session.restoreCalls, 1);
    });

    test(
        'a never-settling sign-in issue settles and its late session is revoked, not adopted',
        () async {
      serveEmailLogin(jwt('login-b'));
      session.issueGate = Completer<void>();

      await expectLater(
        api
            .loginWithEmail(
              email: 'b@example.invalid',
              password: 'pw-pw-pw-pw',
            )
            .timeout(const Duration(seconds: 2)),
        throwsA(isA<StateError>()),
      );
      expect(api.getAuthToken(), isNull);

      session.issueGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(api.getAuthToken(), isNull);
      expect(session.issueCalls, 1);
      expect(session.logoutCalls, 2);
    });

    test(
        'a never-settling sign-in revoke denies wallet sign-in within its bound',
        () async {
      session.logoutGate = Completer<void>();
      api.setHttpClient(MockClient((request) async {
        return http.Response(jsonEncode(bearerBodyFor(jwt('wallet'))), 200);
      }));

      await expectLater(
        api
            .loginWithWallet(
              walletAddress: 'wallet-1',
              signature: 'sig',
              message: 'msg',
            )
            .timeout(const Duration(seconds: 2)),
        throwsStateError,
      );
      expect(api.getAuthToken(), isNull);
      expect(session.issueCalls, 0);

      session.logoutGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(api.getAuthToken(), isNull);
    });

    test(
        'an unconfirmed sign-out reports false without claiming cancellation; the late confirmed revoke clears the marker',
        () async {
      SharedPreferences.setMockInitialValues({});
      session.logoutGate = Completer<void>();

      expect(
        await api
            .endBrowserSessionForLogout()
            .timeout(const Duration(seconds: 2)),
        isFalse,
      );
      expect(
        (await SharedPreferences.getInstance())
            .getBool('browser_session_pending_logout_v1'),
        isTrue,
      );
      expect(api.browserSessionLogoutUnresolved, isTrue);

      session.logoutGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        (await SharedPreferences.getInstance())
            .getBool('browser_session_pending_logout_v1'),
        isNull,
      );
      expect(api.browserSessionLogoutUnresolved, isFalse);
    });
  });

  group('logout intent durability', () {
    final tabAToken = sessionJwt('a1', account: 'acct-1', family: 'family-a');
    late FlakyIntentStore primary;
    late FlakyIntentStore fallback;

    setUp(() {
      api.debugSetBrowserSessionWaitsForTesting(
        restore: const Duration(seconds: 2),
        operation: const Duration(seconds: 2),
      );
      primary = FlakyIntentStore();
      fallback = FlakyIntentStore();
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
        primary: primary,
        fallback: fallback,
      );
    });

    test(
        'a failed shared marker write keeps the owed logout in the tab marker across a reload',
        () async {
      await startTabWithSession(tabAToken);
      primary.writesFail = true;
      session.logoutScript = () => const BrowserSessionResult.unavailable();

      expect(await api.endBrowserSessionForLogout(), isFalse);
      expect(api.browserSessionLogoutUnresolved, isTrue);
      expect(await fallback.readPendingLogout(), isTrue);
      await api.clearAuth();

      // Storage is readable again and the tab reloads; the server is back.
      primary.writesFail = false;
      session.logoutScript =
          () => BrowserSessionResult.success({'success': true});
      api.debugSimulateTabReloadForTesting();
      final restoresBefore = session.restoreCalls;

      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(session.restoreCalls, restoresBefore);
      expect(api.getAuthToken(), isNull);
      expect(api.browserSessionLogoutUnresolved, isFalse);
      expect(await primary.readPendingLogout(), isFalse);
      expect(await fallback.readPendingLogout(), isFalse);
      await expectNoCredentialStorage(tabAToken);
    });

    test(
        'a logout intent no store accepts is unresolved and blocks restore until the write lands',
        () async {
      await startTabWithSession(tabAToken);
      primary.writesFail = true;
      fallback.writesFail = true;
      session.logoutScript = () => const BrowserSessionResult.unavailable();

      expect(await api.endBrowserSessionForLogout(), isFalse);
      expect(api.browserSessionLogoutUnresolved, isTrue);
      await api.clearAuth();
      final restoresBefore = session.restoreCalls;

      // Storage accepts writes again in this tab: the next restore decision
      // retries the write once, then refuses to restore while unconfirmed.
      primary.writesFail = false;
      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(session.restoreCalls, restoresBefore);
      expect(await primary.readPendingLogout(), isTrue);
      expect(api.browserSessionLogoutUnresolved, isTrue);
      expect(api.getAuthToken(), isNull);

      // The server recovers; a reload sees the durable marker and revokes first.
      session.logoutScript =
          () => BrowserSessionResult.success({'success': true});
      api.debugSimulateTabReloadForTesting();

      expect(await api.restoreBrowserSessionForStart(), isFalse);
      expect(session.restoreCalls, restoresBefore);
      expect(await primary.readPendingLogout(), isFalse);
      expect(api.browserSessionLogoutUnresolved, isFalse);
    });

    test(
        'a late confirmed revoke of an older intent never clears a newer unconfirmed one',
        () async {
      api.debugSetBrowserSessionWaitsForTesting(
        restore: const Duration(seconds: 2),
        operation: const Duration(milliseconds: 30),
      );
      await startTabWithSession(tabAToken);
      session.logoutGate = Completer<void>();
      session.logoutScript = () => session.logoutCalls == 1
          ? BrowserSessionResult.success({'success': true})
          : const BrowserSessionResult.unavailable();

      final first = api.endBrowserSessionForLogout();
      expect(await first, isFalse);
      primary.writesFail = true;
      fallback.writesFail = true;
      final second = api.endBrowserSessionForLogout();
      expect(await second, isFalse);

      session.logoutGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(session.logoutCalls, 2);
      expect(await primary.readPendingLogout(), isTrue);
      expect(await fallback.readPendingLogout(), isTrue);
      expect(api.browserSessionLogoutUnresolved, isTrue);
    });

    test(
        'a stale tab marker never revokes a newer account signed in by another tab',
        () async {
      // Tab 1 signs out of account A; the server is down, so both the shared
      // marker and tab 1's own marker are written.
      await startTabWithSession(tabAToken);
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      expect(await primary.readPendingLogout(), isTrue);
      expect(await fallback.readPendingLogout(), isTrue);
      await api.clearAuth();

      // Tab 2 signs in as B: its confirmed logout clears the shared marker
      // (tab 2 has its own sessionStorage, so tab 1's marker stays) and B's
      // cookie is issued.
      expect(await primary.clear(), isTrue);
      final tabBToken = sessionJwt('b1', account: 'acct-2', family: 'family-b');
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': tabBToken,
              'user': {'id': 'acct-2'}
            },
          });
      session.logoutScript =
          () => BrowserSessionResult.success({'success': true});

      // Tab 1 reloads with no bearer.
      api.debugSimulateTabReloadForTesting();
      final logoutsBefore = session.logoutCalls;

      await api.restoreBrowserSessionForStart();

      expect(session.logoutCalls, logoutsBefore,
          reason: 'the newer account cookie family must not be revoked');
      expect(await fallback.readPendingLogout(), isFalse);
      expect(await primary.readPendingLogout(), isFalse);
    });

    test(
        'a tab marker written while the shared write failed is still owed after a reload',
        () async {
      await startTabWithSession(tabAToken);
      primary.writesFail = true;
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      await api.clearAuth();

      primary.writesFail = false;
      session.logoutScript =
          () => BrowserSessionResult.success({'success': true});
      api.debugSimulateTabReloadForTesting();
      final logoutsBefore = session.logoutCalls;

      expect(await api.restoreBrowserSessionForStart(), isFalse);

      expect(session.logoutCalls, logoutsBefore + 1);
      expect(await fallback.readPendingLogout(), isFalse);
    });

    test('an unreadable shared marker keeps a shared-dependent tab marker',
        () async {
      await startTabWithSession(tabAToken);
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      await api.clearAuth();

      primary.readsFail = true;
      api.debugSimulateTabReloadForTesting();

      expect(await api.restoreBrowserSessionForStart(), isFalse);

      // Unreadable is never a verdict: the marker is neither cleared nor used
      // to authorize a restore.
      expect(await fallback.readPendingLogout(), isTrue);
      expect(api.browserSessionRestoreUnavailable, isTrue);
    });

    test('an unreadable marker never authorizes a restore', () async {
      primary.readsFail = true;

      expect(await api.restoreBrowserSessionForStart(), isFalse);

      expect(session.restoreCalls, 0);
      expect(api.getAuthToken(), isNull);
      expect(api.browserSessionRestoreUnavailable, isTrue);
    });

    test(
        'a long-lived tab with a stale cached shared marker never revokes the account another tab signed in',
        () async {
      await startTabWithSession(tabAToken);
      // The real preferences-backed shared marker, read through tab 1's cache.
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
          fallback: fallback);
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      expect(await fallback.readPendingLogout(), isTrue);
      await api.clearAuth();
      expect(
        (await SharedPreferences.getInstance()).getBool(_sharedLogoutKey),
        isTrue,
      );

      // Tab 2 confirms the revocation, removes the marker behind tab 1's cache
      // and signs in as B. Tab 1 never reloads.
      await SharedPreferencesStorePlatform.instance
          .remove('flutter.$_sharedLogoutKey');
      session.logoutScript =
          () => BrowserSessionResult.success({'success': true});
      final logoutsBefore = session.logoutCalls;
      final restoresBefore = session.restoreCalls;

      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);

      expect(session.logoutCalls, logoutsBefore,
          reason: 'the newer account cookie family must not be revoked');
      expect(session.restoreCalls, restoresBefore);
      expect(api.getAuthToken(), isNull);
      expect(api.browserSessionBearerActive, isFalse);
      expect(await fallback.readPendingLogout(), isFalse);
    });

    test('a shared marker still present in a long-lived tab stays owed',
        () async {
      await startTabWithSession(tabAToken);
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
          fallback: fallback);
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      await api.clearAuth();
      final logoutsBefore = session.logoutCalls;

      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);

      expect(session.logoutCalls, logoutsBefore + 1,
          reason: 'a marker that is still present must be settled');
      expect(
        (await SharedPreferences.getInstance()).getBool(_sharedLogoutKey),
        isTrue,
      );
      expect(await fallback.readPendingLogout(), isTrue);
    });

    test(
        'a feature-disabled logout while a marker is owed backs off instead of posting /logout on every request',
        () async {
      await startTabWithSession(tabAToken);
      session.logoutScript = () => const BrowserSessionResult.unavailable();
      expect(await api.endBrowserSessionForLogout(), isFalse);
      await api.clearAuth();
      // The feature is off on the server; the marker stays owed for re-enable.
      session.logoutScript = () => BrowserSessionResult.failure(
          BrowserSessionOutcome.disabled,
          statusCode: 404);
      final logoutsBefore = session.logoutCalls;
      final restoresBefore = session.restoreCalls;

      for (var i = 0; i < 3; i++) {
        expect(await api.restoreExistingSession(allowRefresh: false), isFalse);
      }

      expect(session.logoutCalls, logoutsBefore + 1);
      expect(session.restoreCalls, restoresBefore);
      expect(await primary.readPendingLogout(), isTrue);
      expect(await fallback.readPendingLogout(), isTrue);
    });

    test('a 401 on the bound bearer never restores while a logout is owed',
        () async {
      await startTabWithSession(tabAToken);
      // Another tab signed out and its revocation is still owed.
      expect(await primary.writePendingLogout(), isTrue);
      final restoredToken =
          sessionJwt('after-owed', account: 'acct-1', family: 'family-a');
      session.restoreScript = () => BrowserSessionResult.success({
            'success': true,
            'data': {
              'token': restoredToken,
              'user': {'id': 'acct-1'}
            },
          });
      final restoresBefore = session.restoreCalls;
      final sent = <String>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/profiles/me') {
          return http.Response('{}', 200);
        }
        sent.add(request.headers['Authorization'] ?? '');
        return http.Response('{"success":false}', 401);
      }));

      final profile = await api.getMyProfile();

      expect(profile['success'], isFalse);
      expect(session.restoreCalls, restoresBefore,
          reason: 'an owed logout must be settled before any restore');
      expect(sent, ['Bearer $tabAToken']);
      expect(api.getAuthToken(), isNot(restoredToken));
    });

    test(
        'a restore that starts right after a timed-out sign-in is refused before its cleanup revoke is written',
        () async {
      api.debugSetBrowserSessionWaitsForTesting(
        restore: const Duration(milliseconds: 30),
        operation: const Duration(milliseconds: 30),
      );
      serveEmailLogin(jwt('login-b'));
      session.issueGate = Completer<void>();
      final writeGate = Completer<void>();
      api.debugSetBrowserSessionLogoutIntentStoresForTesting(
        primary: GatedWriteIntentStore(
          createBrowserSessionLogoutIntentStore(),
          gate: writeGate,
        ),
        fallback: fallback,
      );

      await expectLater(
        api
            .loginWithEmail(
              email: 'b@example.invalid',
              password: 'pw-pw-pw-pw',
            )
            .timeout(const Duration(seconds: 2)),
        throwsA(isA<StateError>()),
      );
      // The cleanup revoke is queued, but its marker write has not landed yet,
      // so the restore sees no owed logout. Only the blocked flag can refuse it.
      expect(await api.restoreExistingSession(allowRefresh: false), isFalse);
      // Releasing the hung issue and the write only then lets the queue run.
      session.issueGate!.complete();
      writeGate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(session.restoreCalls, 0,
          reason: 'a restore queued behind the timed-out issue must not run');
      expect(api.getAuthToken(), isNull);
    });
  });
}
