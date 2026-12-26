import 'dart:convert';

import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/two_factor_answers.dart';

typedef _Step = Future<Map<String, dynamic>> Function(BackendApiService api);

/// Every first step, by the path it posts to.
Map<String, (TwoFactorFirstFactor, _Step)> _firstSteps() => {
      '/api/auth/login/email': (
        TwoFactorFirstFactor.email,
        (api) => api.loginWithEmail(
            email: 'person@example.test', password: 'not-real'),
      ),
      '/api/auth/login': (
        TwoFactorFirstFactor.wallet,
        (api) => api.loginWithWallet(
            walletAddress: 'sample-wallet', signature: 's', message: 'm'),
      ),
      '/api/auth/register': (
        TwoFactorFirstFactor.wallet,
        (api) => api.registerWallet(walletAddress: 'sample-wallet'),
      ),
      '/api/auth/login/google': (
        TwoFactorFirstFactor.google,
        (api) => api.loginWithGoogle(idToken: 'x'),
      ),
      '/api/auth/login/google/code': (
        TwoFactorFirstFactor.google,
        (api) => api.loginWithGoogle(code: 'x'),
      ),
      '/api/auth/passkey/login/verify': (
        TwoFactorFirstFactor.passkey,
        (api) =>
            api.verifyPasskeyLogin(responsePayload: const {'id': 'sample'}),
      ),
      '/api/auth/verify-email': (
        TwoFactorFirstFactor.verificationLink,
        (api) => api.verifyEmail(token: 'sample'),
      ),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;

  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({});
    DeviceIdentityService.instance = DeviceIdentityService();
    api = BackendApiService()..setAuthTokenForTesting(null);
  });
  tearDown(() => api.setAuthTokenForTesting(null));

  Future<TwoFactorRequiredException> challengeOf(_Step step) async {
    try {
      await step(api);
    } on TwoFactorRequiredException catch (challenge) {
      return challenge;
    }
    fail('the first step did not ask for the second');
  }

  for (final entry in _firstSteps().entries) {
    test('${entry.key}: a challenge is typed and stores no token', () async {
      api.setHttpClient(MockClient((_) async => twoFactorChallenge()));

      final challenge = await challengeOf(entry.value.$2);

      expect(challenge.firstFactor, entry.value.$1);
      expect(challenge.pendingToken, samplePendingToken);
      expect(challenge.methods, {'totp', 'recovery_code'});
      expect(challenge.expiresAt.isAfter(DateTime.now()), isTrue);
      expect(api.getAuthToken(), anyOf(isNull, isEmpty));
      expect('$challenge', isNot(contains(samplePendingToken)));
    });
  }

  for (final path in [
    '/api/auth/login/email',
    '/api/auth/login',
    '/api/auth/login/google',
    '/api/auth/passkey/login/verify',
  ]) {
    test('$path: the code finishes the sign-in', () async {
      Map<String, dynamic>? sent;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/auth/two-factor/sign-in') {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
          expect(request.headers['Authorization'], isNull);
          return signInSuccess();
        }
        return twoFactorChallenge();
      }));
      final challenge = await challengeOf(_firstSteps()[path]!.$2);

      final result = await api.completeTwoFactorSignIn(
          challenge: challenge, code: '000000');

      expect(sent!['pendingToken'], samplePendingToken);
      expect(sent!['code'], '000000');
      expect(sent!.containsKey('recoveryCode'), isFalse);
      expect((sent!['device'] as Map).keys, ['id', 'platform']);
      expect(api.getAuthToken(), 'made-up-session-token');
      expect((result['data'] as Map)['user'], isNotNull);
    });
  }

  test('a recovery code goes in its own field', () async {
    Map<String, dynamic>? sent;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/auth/two-factor/sign-in') {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return signInSuccess();
      }
      return twoFactorChallenge();
    }));
    final challenge =
        await challengeOf(_firstSteps()['/api/auth/login/email']!.$2);

    await api.completeTwoFactorSignIn(
        challenge: challenge, recoveryCode: 'AAAAA11111');

    expect(sent!['recoveryCode'], 'AAAAA11111');
    expect(sent!.containsKey('code'), isFalse);
  });

  test('each refusal is read and stores no token', () async {
    late http.Response answer;
    api.setHttpClient(MockClient((request) async =>
        request.url.path == '/api/auth/two-factor/sign-in'
            ? answer
            : twoFactorChallenge()));
    final challenge =
        await challengeOf(_firstSteps()['/api/auth/login/email']!.$2);

    Future<TwoFactorFailure> refused(
        int status, Map<String, dynamic> body) async {
      answer = jsonAnswer(status, body);
      try {
        await api.completeTwoFactorSignIn(challenge: challenge, code: '000000');
      } catch (error) {
        expect(api.getAuthToken(), anyOf(isNull, isEmpty));
        return TwoFactorFailure.from(error);
      }
      fail('not refused');
    }

    final wrong = await refused(
        400, {'errorCode': 'TWO_FACTOR_CODE_INVALID', 'attemptsRemaining': 3});
    expect(wrong.kind, TwoFactorFailureKind.invalidCode);
    expect(wrong.attemptsRemaining, 3);
    final locked = await refused(429, {
      'errorCode': 'TWO_FACTOR_LOCKED',
      'retryAfterSeconds': 900,
      'recoveryCodeAllowed': true,
    });
    expect(locked.kind, TwoFactorFailureKind.locked);
    expect(locked.retryAfter, const Duration(seconds: 900));
    expect(locked.recoveryCodeAllowed, isTrue);
    expect(
        (await refused(401, {'errorCode': 'TWO_FACTOR_PENDING_EXPIRED'})).kind,
        TwoFactorFailureKind.expired);
    expect((await refused(503, {'errorCode': 'TWO_FACTOR_UNAVAILABLE'})).kind,
        TwoFactorFailureKind.authenticatorUnavailable);
    expect((await refused(503, {'errorCode': 'AUTH_DB_UNAVAILABLE'})).kind,
        TwoFactorFailureKind.other);
    expect(TwoFactorFailure.from(http.ClientException('offline')).kind,
        TwoFactorFailureKind.offline);
  });

  test('an unverified email is still its own answer', () async {
    api.setHttpClient(MockClient((_) async => jsonAnswer(
        403, {'success': false, 'requiresEmailVerification': true})));

    await expectLater(
      api.loginWithEmail(email: 'person@example.test', password: 'not-real'),
      throwsA(isA<BackendApiRequestException>()),
    );
  });
}
