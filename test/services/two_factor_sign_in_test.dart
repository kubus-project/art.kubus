import 'dart:async';
import '../support/account_session_fixture.dart';
import 'package:art_kubus/config/config.dart';
import 'dart:convert';

import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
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
    api = BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null);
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

  test('confirmation authorizes only one retry and leaves credentials alone',
      () async {
    AccountSessionFixture.start(accountId: 'A', email: 'a@example.test');
    final original = api.getAuthToken();
    final proof = AccountSessionFixture.jwt(accountId: 'A');
    final epoch = api.authSessionEpoch;
    final sent = <String?>[];
    var refused = false;
    api.setHttpClient(MockClient((request) async {
      sent.add(request.headers['Authorization']);
      if (!refused) {
        refused = true;
        return reauthRequired();
      }
      return jsonAnswer(200, {
        'data': {if (request.url.path.endsWith('/login/email')) 'token': proof}
      });
    }));
    final attempt = AuthAttempt();
    await expectLater(attempt.run(() => api.getAccountPasskeyRegisterOptions()),
        throwsA(predicate<Object>(isRecentSignInRequired)));
    final answer = await attempt
        .confirm(() => _firstSteps()['/api/auth/login/email']!.$2(api));
    expect(answer.toString(), isNot(contains(proof)));
    expect(api.authSessionEpoch, epoch);
    expect(api.getAuthToken(), original);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(PreferenceKeys.authLastSignInMethodV1), isFalse);
    await attempt.retry(() async {
      await api.getAccountSecurityStatus();
      await api.fetchAccountDataExport();
      await api.getAccountPasskeyRegisterOptions();
      await api.verifyAccountPasskeyRegister(responsePayload: const {});
    });
    await expectLater(
        attempt.retry(() => api.getAccountPasskeyRegisterOptions()),
        throwsA(isA<ConfirmationExpiredException>()));
    await api.getAccountPasskeyRegisterOptions();
    expect(sent, [
      'Bearer $original',
      'Bearer $original',
      'Bearer $original',
      'Bearer $original',
      'Bearer $proof',
      'Bearer $proof',
      'Bearer $original',
    ]);
  });

  test('a new login to the same account discards an unused proof', () async {
    AccountSessionFixture.start(accountId: 'A');
    final owner = AuthAttempt();
    api.setHttpClient(MockClient((_) async => jsonAnswer(200, {
          'data': {'token': AccountSessionFixture.jwt(accountId: 'A')}
        })));
    await owner.confirm(() => _firstSteps()['/api/auth/login/email']!.$2(api));
    expect(owner.hasProof, isTrue);
    await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'A'));
    expect(owner.hasProof, isFalse);
    await expectLater(owner.retry(() => api.fetchAccountDataExport()),
        throwsA(isA<ConfirmationExpiredException>()));
  });

  for (final (name, method, path) in <(String, String, String)>[
    ('backup creation', 'PUT', '/api/wallet-backup'),
    ('backup deletion', 'DELETE', '/api/wallet-backup'),
    (
      'recovery passkey deletion',
      'DELETE',
      '/api/wallet-backup/passkey-recovery/credentials/credential-a',
    ),
  ]) {
    test('$name carries the confirmed bearer on one matching retry', () async {
      AccountSessionFixture.start(accountId: 'A');
      final original = api.getAuthToken()!;
      final proof = AccountSessionFixture.jwt(accountId: 'A');
      final definition = EncryptedWalletBackupDefinition(
        walletAddress: 'wallet-a',
        version: 1,
        kdfName: 'argon2id',
        kdfParams: const <String, dynamic>{},
        salt: 'made-up-salt',
        wrappedDekNonce: 'made-up-dek-nonce',
        wrappedDekCiphertext: 'made-up-dek-ciphertext',
        mnemonicNonce: 'made-up-mnemonic-nonce',
        mnemonicCiphertext: 'made-up-mnemonic-ciphertext',
      );
      var mutationRequests = 0;
      final mutationAuthorization = <String?>[];
      final readAuthorization = <String?>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/auth/login/email') {
          return jsonAnswer(200, {
            'data': {'token': proof},
          });
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/wallet-backup') {
          readAuthorization.add(request.headers['Authorization']);
          return http.Response('', 404);
        }
        if (request.method == method && request.url.path == path) {
          mutationRequests += 1;
          mutationAuthorization.add(request.headers['Authorization']);
          if (mutationRequests == 1) return reauthRequired();
          return method == 'PUT'
              ? jsonAnswer(200, {'data': definition.toApiPayload()})
              : http.Response('', 204);
        }
        return http.Response('unexpected request', 404);
      }));

      Future<void> action() async {
        if (method == 'PUT') {
          await api.getEncryptedWalletBackup(walletAddress: 'wallet-a');
          await api.putEncryptedWalletBackup(definition);
        } else if (path == '/api/wallet-backup') {
          await api.deleteEncryptedWalletBackup(walletAddress: 'wallet-a');
        } else {
          await api.revokeWalletRecoveryPasskey(
            id: 'credential-a',
            walletAddress: 'wallet-a',
          );
        }
      }

      final attempt = AuthAttempt();
      await expectLater(
        attempt.run(action),
        throwsA(predicate<Object>(isRecentSignInRequired)),
      );
      await attempt.confirm(() => api.loginWithEmail(
            email: 'person@example.test',
            password: 'made-up-password',
          ));
      await attempt.retry(action);
      await expectLater(
        attempt.retry(action),
        throwsA(isA<ConfirmationExpiredException>()),
      );
      await action();

      expect(mutationAuthorization, <String?>[
        'Bearer $original',
        'Bearer $proof',
        'Bearer $original',
      ]);
      if (method == 'PUT') {
        expect(
            readAuthorization,
            <String?>[
              'Bearer $original',
              'Bearer $original',
              'Bearer $original',
            ],
            reason: 'the backup read does not receive the write proof');
      }
    });
  }

  test('a recovery credential path with an extra segment gets no proof',
      () async {
    AccountSessionFixture.start(accountId: 'A');
    final original = api.getAuthToken()!;
    final proof = AccountSessionFixture.jwt(accountId: 'A');
    final authorizations = <String?>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/auth/login/email') {
        return jsonAnswer(200, {
          'data': {'token': proof},
        });
      }
      authorizations.add(request.headers['Authorization']);
      return http.Response('', 204);
    }));

    final attempt = AuthAttempt();
    await attempt.confirm(() => api.loginWithEmail(
          email: 'person@example.test',
          password: 'made-up-password',
        ));
    await attempt.retry(() => api.revokeWalletRecoveryPasskey(
          id: 'credential-a/extra',
          walletAddress: 'wallet-a',
        ));

    expect(authorizations, <String?>['Bearer $original']);
  });

  for (final account in ['A', 'B']) {
    test('native replacement must still name A (answer $account)', () async {
      AccountSessionFixture.start(accountId: 'A');
      final before = api.getAuthToken();
      final owner = AuthAttempt();
      final replacement = AccountSessionFixture.jwt(
          accountId: account, wallet: 'made-up-wallet');
      api.setHttpClient(MockClient((request) async => jsonAnswer(200, {
            'data': {
              'token': request.url.path.endsWith('bind-wallet')
                  ? replacement
                  : AccountSessionFixture.jwt(
                      accountId: 'A', email: 'a@example.test')
            }
          })));
      await owner
          .confirm(() => _firstSteps()['/api/auth/login/email']!.$2(api));
      final answer = owner.retry(() => api.bindAuthenticatedWallet('sample'));
      if (account == 'B') {
        await expectLater(answer, throwsA(isA<DifferentAccountException>()));
        expect(api.getAuthToken(), before);
      } else {
        await answer;
        expect(api.getAuthToken(), replacement);
      }
    });
  }

  test('a wallet claim alone cannot prove account identity', () async {
    AccountSessionFixture.start(accountId: 'A');
    final before = api.getAuthToken();
    final payload = base64Url.encode(utf8.encode('{"walletAddress":"A"}'));
    api.setHttpClient(MockClient((_) async => jsonAnswer(200, {
          'data': {'token': 'e30.$payload.'}
        })));
    await expectLater(
        AuthAttempt()
            .confirm(() => _firstSteps()['/api/auth/login/email']!.$2(api)),
        throwsA(isA<DifferentAccountException>()));
    expect(api.getAuthToken(), before);
  });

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

  test('a first factor answered after sign-out cannot mint a pending token',
      () async {
    AccountSessionFixture.start();
    final late = Completer<http.Response>();
    final sent = Completer<void>();
    api.setHttpClient(MockClient((_) {
      sent.complete();
      return late.future;
    }));
    final login = _firstSteps()['/api/auth/login/email']!.$2(api);
    await sent.future;
    await api.clearAuth();
    late.complete(twoFactorChallenge());
    await expectLater(login, throwsA(isA<ConfirmationExpiredException>()));
    expect(api.getAuthToken(), isNull);
  });

  test('work that a new session starts outlives the page that signed in',
      () async {
    var pageOpen = true;
    final later = Completer<void>();
    Future<void>? work;
    void sessionStarted() {
      work = later.future.then((_) async => api.getMyProfile());
    }

    AccountIdentity.addSessionStartListener(sessionStarted);
    addTearDown(
        () => AccountIdentity.removeSessionStartListener(sessionStarted));
    var profileReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/profiles/me') {
        profileReads++;
        return jsonAnswer(200, {
          'success': true,
          'data': {'id': 'A'},
        });
      }
      return request.url.path == '/api/auth/two-factor/sign-in'
          ? jsonAnswer(200, {
              'success': true,
              'data': {'token': AccountSessionFixture.jwt(accountId: 'A')},
            })
          : twoFactorChallenge();
    }));
    final pending =
        await challengeOf(_firstSteps()['/api/auth/login/email']!.$2);
    await AuthAttempt().run(
        () => api.completeTwoFactorSignIn(challenge: pending, code: '123456'),
        open: () => pageOpen);
    expect(work, isNotNull);

    pageOpen = false;
    later.complete();
    await work;
    expect(profileReads, 1);
  });

  test('a pending token cannot be reused after another session starts',
      () async {
    var calls = 0;
    api.setHttpClient(MockClient((_) async {
      calls++;
      return twoFactorChallenge();
    }));
    final pending =
        await challengeOf(_firstSteps()['/api/auth/login/email']!.$2);
    await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'B'));
    await expectLater(
        api.completeTwoFactorSignIn(challenge: pending, code: '123456'),
        throwsA(isA<ConfirmationExpiredException>()));
    expect(calls, 1);
  });

  test(
      'verification for A leaves the session and security preferences of B intact',
      () async {
    AccountSessionFixture.start(accountId: 'B');
    final before = api.getAuthToken();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferenceKeys.secureAccountEmail, 'b@example.test');
    await prefs.setString(
        PreferenceKeys.secureAccountStatusCacheV1, 'B status');
    await prefs.setBool(PreferenceKeys.secureAccountEmailVerifiedV1, false);
    api.setHttpClient(
        MockClient((request) async => request.url.path.endsWith('verify-email')
            ? twoFactorChallenge()
            : jsonAnswer(200, {
                'data': {
                  'token': AccountSessionFixture.jwt(accountId: 'A'),
                  'securityStatus': {
                    'email': 'a@example.test',
                    'emailVerified': true
                  },
                },
              })));
    final pending =
        await challengeOf(_firstSteps()['/api/auth/verify-email']!.$2);
    await api.completeTwoFactorSignIn(challenge: pending, code: '123456');
    expect(api.getAuthToken(), before);
    expect(
        prefs.getString(PreferenceKeys.secureAccountEmail), 'b@example.test');
    expect(
        prefs.getString(PreferenceKeys.secureAccountStatusCacheV1), 'B status');
    expect(prefs.getBool(PreferenceKeys.secureAccountEmailVerifiedV1), isFalse);
  });

  for (final confirming in [true, false]) {
    test('recovery start preserves confirmation context ($confirming)',
        () async {
      if (confirming) {
        AccountSessionFixture.start(accountId: 'A');
      }
      final before = api.getAuthToken();
      late http.Request sent;
      api.setHttpClient(MockClient((request) async {
        if (!request.url.path.endsWith('/recovery/start')) {
          return twoFactorChallenge();
        }
        sent = request;
        if (request.headers['Authorization'] != null) {
          return jsonAnswer(401, {'errorCode': 'AUTH_REQUIRED'});
        }
        return jsonAnswer(202, {
          'data': {
            'requestedAt': '2027-01-01T10:00:00Z',
            'availableAt': '2027-01-04T10:00:00Z',
            'expiresAt': '2027-01-05T10:00:00Z',
          },
        });
      }));
      Future<void> start() async {
        final pending =
            await challengeOf(_firstSteps()['/api/auth/login/email']!.$2);
        await api.startTwoFactorRecovery(pending);
      }

      final reset = confirming ? AuthAttempt().confirm(start) : start();
      if (confirming) {
        await expectLater(reset, throwsA(isA<ConfirmationExpiredException>()));
        expect(sent.headers['Authorization'], 'Bearer $before');
        expect(jsonDecode(sent.body)['confirmAccountId'], 'A');
        expect(api.getAuthToken(), isNull);
      } else {
        await reset;
        expect(sent.headers['Authorization'], isNull);
        expect(jsonDecode(sent.body), {'pendingToken': samplePendingToken});
      }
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
