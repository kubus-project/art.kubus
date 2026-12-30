import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';

class _Coordinator implements AuthSessionCoordinator {
  final List<AuthFailureContext> failures = [];

  @override
  bool get isResolving => false;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    failures.add(context);
    return const AuthReauthResult(AuthReauthOutcome.notEnabled);
  }

  @override
  Future<AuthReauthResult?> waitForResolution() async => null;

  @override
  void reset() {}
}

/// A made-up address: no key belongs to it.
const String _wallet = 'So11111111111111111111111111111111111111112';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;
  late List<String> paths;
  late _Coordinator coordinator;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    api = BackendApiService()..resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(wallet: _wallet));
    paths = [];
    coordinator = _Coordinator();
    api.bindAuthCoordinator(coordinator);
    api.setHttpClient(MockClient((request) async {
      paths.add(request.url.path);
      return switch (request.url.path) {
        '/api/auth/challenge' => jsonAnswer(200, {
            'success': true,
            'data': {
              'message': 'made-up message',
              'challenge': 'made-up message',
              'nonce': 'n',
              'expiresAt': '2027-01-01T00:00:00Z',
            },
          }),
        '/api/auth/login' => twoFactorChallenge(),
        _ => jsonAnswer(404, {'success': false}),
      };
    }));
  });
  tearDown(() => api.setAuthTokenForTesting(null));

  int signed = 0;
  Future<Object> attempt() async {
    try {
      return await api.ensureSessionForActiveSigner(
        walletAddress: _wallet,
        signMessage: (_) async {
          signed++;
          return 'made-up-signature';
        },
      );
    } catch (error) {
      return error;
    }
  }

  int logins() => paths.where((path) => path == '/api/auth/login').length;

  test('after the question nothing is signed or sent again', () async {
    signed = 0;

    expect(await attempt(), isA<TwoFactorRequiredException>());
    expect(await attempt(), isA<TwoFactorRequiredException>());
    expect(await attempt(), isA<TwoFactorRequiredException>());

    expect(signed, 1);
    expect(logins(), 1);
    expect(paths.where((path) => path == '/api/auth/challenge'), hasLength(1));
  });

  test('the app is told once that a sign-in is needed', () async {
    await attempt();
    await attempt();

    expect(coordinator.failures, hasLength(1));
    expect(coordinator.failures.single.statusCode, 401);
  });

  test('a person at a screen is asked again, and nothing else is said',
      () async {
    await api.askingSecondStep(attempt);
    await api.askingSecondStep(attempt);

    expect(logins(), 2);
    expect(coordinator.failures, isEmpty);
  });
}
