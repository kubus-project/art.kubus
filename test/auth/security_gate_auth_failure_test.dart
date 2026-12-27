import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regression coverage for the "Google/email signup ejects to /sign-in" bug:
/// SecurityGateProvider.handleAuthFailure used to wipe the navigator stack to
/// /sign-in on ANY 401/403 whenever the user had a local account but no app
/// lock — including seconds after a successful Google registration with a
/// perfectly valid session, and mid-onboarding wallet linking.
String _jwt({DateTime? expiry, String id = 'user-gate-test'}) {
  final payload = <String, Object>{
    'sub': id,
    if (expiry != null) 'exp': expiry.millisecondsSinceEpoch ~/ 1000,
  };
  final encoded =
      base64Url.encode(utf8.encode(jsonEncode(payload))).replaceAll('=', '');
  return 'e30.$encoded.';
}

class _SlowStore extends AuthCredentialStore {
  final release = Completer<void>();

  @override
  Future<bool> saveSession(String access, String? refresh) async {
    await release.future;
    return true;
  }
}

AuthFailureContext _failure(String path) {
  return AuthFailureContext(
    statusCode: 401,
    method: 'GET',
    path: path,
    body: '{"error":"Unauthorized"}',
  );
}

Future<void> _pumpHost(
  WidgetTester tester, {
  String homeRouteName = '/main',
}) async {
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: appNavigatorKey,
      onGenerateRoute: (settings) => MaterialPageRoute(
        settings: settings,
        builder: (_) => Scaffold(body: Text('route:${settings.name}')),
      ),
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute(
          settings: RouteSettings(name: homeRouteName),
          builder: (_) => Scaffold(body: Text('route:$homeRouteName')),
        ),
      ],
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
  });

  testWidgets(
      'valid fresh session + random 401 never redirects to /sign-in '
      '(post-Google-signup ejection regression)', (tester) async {
    final validToken = _jwt(
      expiry: DateTime.now().add(const Duration(hours: 1)),
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': validToken,
      'user_id': 'user-gate-test',
    });
    BackendApiService().setAuthTokenForTesting(validToken);

    await _pumpHost(tester);
    final gate = SecurityGateProvider();

    final result = await gate.handleAuthFailure(
      _failure('/api/saved/items'),
    );
    await tester.pumpAndSettle();

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(find.text('route:/sign-in'), findsNothing);
    expect(find.text('route:/main'), findsOneWidget);
    expect(gate.isLocked, isFalse);
  });

  for (final (name, status, body, ended) in [
    (
      'ended by the server',
      401,
      '{"success":false,"error":"Invalid or expired token",'
          '"errorCode":"AUTH_REQUIRED"}',
      true
    ),
    ('known to the server', 200, '{"success":true,"data":{}}', false),
    ('without a profile', 404, '{"success":false}', false),
    ('refused without the reason', 401, '{"error":"Unauthorized"}', false),
    ('asked during an outage', 503, '{"success":false}', false),
  ]) {
    testWidgets('a session $name ${ended ? 'asks to sign in again' : 'stays'}',
        (tester) async {
      final token = _jwt(expiry: DateTime.now().add(const Duration(days: 7)));
      final api = BackendApiService();
      final asked = <http.Request>[];
      api.setHttpClient(MockClient((request) async {
        asked.add(request);
        return http.Response(body, status,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }));
      addTearDown(() => api.setHttpClient(http.Client()));
      api.setAuthTokenForTesting(token);
      await _pumpHost(tester);
      final gate = SecurityGateProvider();

      // Several requests are refused at the same moment: one question.
      final results = await tester.runAsync(() => Future.wait([
            gate.handleAuthFailure(_failure('/api/saved/items')),
            gate.handleAuthFailure(_failure('/api/notifications')),
          ]));
      await tester.pumpAndSettle();

      expect(
          asked
              .map((r) => r.url.path)
              .where((p) => !p.contains('/diagnostics/')),
          ['/api/profiles/me']);
      expect(asked.first.headers['Authorization'], 'Bearer $token');
      expect(api.hasAuthSession, !ended);
      expect(
          find.text('route:/sign-in'), ended ? findsOneWidget : findsNothing);
      expect(
          results!.map((r) => r.outcome),
          contains(
              ended ? AuthReauthOutcome.failed : AuthReauthOutcome.notEnabled));
      expect(gate.isLocked, isFalse);
    });
  }

  const refusal = '{"success":false,"error":"Invalid or expired token",'
      '"errorCode":"AUTH_REQUIRED"}';
  String session(String id) =>
      _jwt(expiry: DateTime.now().add(const Duration(days: 7)), id: id);

  test('a refusal of the old session does not cancel a sign-in being stored',
      () async {
    final store = _SlowStore();
    final api = BackendApiService()
      ..resetCredentialStoreForTesting(store: store);
    addTearDown(api.resetCredentialStoreForTesting);
    var asked = 0;
    api.setHttpClient(MockClient((request) async {
      asked++;
      return http.Response(refusal, 401);
    }));
    addTearDown(() => api.setHttpClient(http.Client()));
    api.setAuthTokenForTesting(session('old'));
    final next = session('new');
    final stored = api.setAuthToken(next);

    expect(await api.isSessionRefused(), isFalse);
    expect(asked, 0);

    store.release.complete();
    await stored;
    expect(api.getAuthToken(), next);
  });

  test('a refusal of the old session waits while somebody signs in', () async {
    final api = BackendApiService();
    var asked = 0;
    api.setHttpClient(MockClient((request) async {
      asked++;
      return http.Response(refusal, 401);
    }));
    addTearDown(() => api.setHttpClient(http.Client()));
    api.setAuthTokenForTesting(session('old'));
    final gate = SecurityGateProvider();
    addTearDown(gate.dispose);
    final answer = Completer<void>();
    final attempt = AuthAttempt();
    final signIn = attempt.run(() => answer.future);

    await gate.handleAuthFailure(_failure('/api/saved/items'));
    expect(asked, 0);
    expect(api.hasAuthSession, isTrue);
    expect(attempt.current, isTrue);

    // Given up: the next refusal is judged at once, without the pause.
    answer.complete();
    await signIn;
    final result = await gate.handleAuthFailure(_failure('/api/saved/items'));
    expect(result.outcome, AuthReauthOutcome.failed);
    expect(api.hasAuthSession, isFalse);
  });

  test('a new sign-in of the same person is judged without the old pause',
      () async {
    final api = BackendApiService();
    final asked = <String?>[];
    var body = '{"success":true,"data":{}}';
    var status = 200;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/profiles/me') {
        asked.add(request.headers['Authorization']);
      }
      return http.Response(body, status);
    }));
    addTearDown(() => api.setHttpClient(http.Client()));
    final gate = SecurityGateProvider();
    addTearDown(gate.dispose);
    api.setAuthTokenForTesting(session('same'));
    await gate.handleAuthFailure(_failure('/api/saved/items'));
    expect(asked, hasLength(1));

    api.setAuthTokenForTesting(
        _jwt(expiry: DateTime.now().add(const Duration(days: 6)), id: 'same'));
    body = refusal;
    status = 401;
    final result = await gate.handleAuthFailure(_failure('/api/saved/items'));
    expect(asked, hasLength(2));
    expect(result.outcome, AuthReauthOutcome.failed);
    expect(api.hasAuthSession, isFalse);
  });

  test('a slow question of one session is no answer for the next', () async {
    final first = Completer<http.Response>();
    final old = session('old');
    final next = session('new');
    final asked = <String?>[];
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) {
      if (request.url.path.contains('/diagnostics/')) {
        return Future.value(http.Response('{}', 200));
      }
      asked.add(request.headers['Authorization']);
      return asked.length == 1
          ? first.future
          : Future.value(http.Response(refusal, 401));
    }));
    addTearDown(() => api.setHttpClient(http.Client()));
    api.setAuthTokenForTesting(old);
    final slow = api.isSessionRefused();
    await pumpEventQueue();
    api.setAuthTokenForTesting(next);

    expect(await api.isSessionRefused(), isTrue);
    first.complete(http.Response(refusal, 401));
    expect(await slow, isFalse);
    expect(asked, ['Bearer $old', 'Bearer $next']);
  });

  testWidgets(
      'active account-link guard suppresses the sign-in redirect even '
      'without a valid token', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': _jwt(
        expiry: DateTime.now().subtract(const Duration(hours: 1)),
      ),
      'user_id': 'user-gate-test',
    });
    await OnboardingStateService.markAccountLinkStarted(
      userId: 'user-gate-test',
    );

    await _pumpHost(tester, homeRouteName: '/onboarding');
    final gate = SecurityGateProvider();

    final result = await gate.handleAuthFailure(
      _failure('/api/auth/bind-wallet'),
    );
    await tester.pumpAndSettle();

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(find.text('route:/sign-in'), findsNothing);
    expect(find.text('route:/onboarding'), findsOneWidget);
  });

  testWidgets('401 from /api/auth/google is left to the auth screen',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': _jwt(
        expiry: DateTime.now().subtract(const Duration(hours: 1)),
      ),
    });

    await _pumpHost(tester);
    final gate = SecurityGateProvider();

    final result = await gate.handleAuthFailure(
      _failure('/api/auth/google'),
    );
    await tester.pumpAndSettle();

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(find.text('route:/sign-in'), findsNothing);
  });

  testWidgets(
      'truly expired session without app lock still forces /sign-in from '
      'a normal shell route', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': _jwt(
        expiry: DateTime.now().subtract(const Duration(hours: 1)),
      ),
      'user_id': 'user-gate-test',
    });

    await _pumpHost(tester);
    final gate = SecurityGateProvider();

    final result = await gate.handleAuthFailure(
      _failure('/api/saved/items'),
    );
    await tester.pumpAndSettle();

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(find.text('route:/sign-in'), findsOneWidget);
  });

  testWidgets('truly expired session does not hijack the onboarding route',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': _jwt(
        expiry: DateTime.now().subtract(const Duration(hours: 1)),
      ),
      'user_id': 'user-gate-test',
    });

    await _pumpHost(tester, homeRouteName: '/onboarding');
    final gate = SecurityGateProvider();

    final result = await gate.handleAuthFailure(
      _failure('/api/saved/items'),
    );
    await tester.pumpAndSettle();

    expect(result.outcome, AuthReauthOutcome.notEnabled);
    expect(find.text('route:/sign-in'), findsNothing);
    expect(find.text('route:/onboarding'), findsOneWidget);
  });
}
