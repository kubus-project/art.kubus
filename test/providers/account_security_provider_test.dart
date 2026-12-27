import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/account_security.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(installEmptySecureStorage);

  group('AccountSecurityProvider', () {
    test('does not request account security for a guest', () async {
      var requests = 0;
      final provider = AccountSecurityProvider(fetch: () async {
        requests++;
        return <String, dynamic>{};
      });

      provider.bindAccount(
        accountId: null,
        isSignedIn: false,
        hasAccountToken: false,
      );
      await Future<void>.delayed(Duration.zero);

      expect(requests, 0);
      expect(provider.status, AccountSecurityLoad.signedOut);
      provider.dispose();
    });

    test('discards a late answer from the account that just changed', () async {
      final first = Completer<Map<String, dynamic>>();
      final second = Completer<Map<String, dynamic>>();
      var requests = 0;
      final api = BackendApiService();
      AccountSessionFixture.start(accountId: 'account-a');
      addTearDown(AccountSessionFixture.end);
      final provider = AccountSecurityProvider(
          api: api,
          fetch: () {
            requests++;
            return requests == 1 ? first.future : second.future;
          });

      provider.bindAccount(
        accountId: 'account-a',
        isSignedIn: true,
        hasAccountToken: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(requests, 1);
      AccountSessionFixture.start(accountId: 'account-b');
      provider.bindAccount(
        accountId: 'account-b',
        isSignedIn: true,
        hasAccountToken: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(requests, 2);
      second.complete(_securityResponse(lifetime: '1d'));
      await Future<void>.delayed(Duration.zero);
      first.complete(_securityResponse(lifetime: 'standard'));
      await Future<void>.delayed(Duration.zero);

      expect(provider.accountId, 'account-b');
      expect(provider.model?.sessions?.lifetime, AccountSessionLifetime.oneDay);
      provider.dispose();
    });

    test('checks the API credential epoch before the provider is rebound',
        () async {
      final api = BackendApiService();
      AccountSessionFixture.start(
          accountId: 'account-a', email: 'old@example.test');
      addTearDown(AccountSessionFixture.end);
      final signOut = Completer<void>();
      var reads = 0;
      final provider = AccountSecurityProvider(
        api: api,
        fetch: () async {
          reads++;
          return _securityResponse(lifetime: 'standard');
        },
        signOutEverywhere: () => signOut.future,
      )..bindAccount(
          accountId: 'account-a',
          isSignedIn: true,
          hasAccountToken: true,
          sessionEpoch: api.authSessionEpoch,
        );
      addTearDown(provider.dispose);
      await pumpEventQueue();

      final operation = provider.signOutEverywhere();
      await pumpEventQueue();
      api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
          accountId: 'account-a', email: 'new@example.test'));
      signOut.complete();

      expect(await operation, AccountSecuritySignOutResult.superseded);
      expect(reads, 2, reason: 'the new credential must be checked');
      expect(api.authAccountKey, 'account-a');
    });

    test('an unanswered credential check never authorizes local sign-out',
        () async {
      final api = BackendApiService();
      AccountSessionFixture.start(
          accountId: 'account-a', email: 'old@example.test');
      addTearDown(AccountSessionFixture.end);
      final signOut = Completer<void>();
      var reads = 0;
      final provider = AccountSecurityProvider(
        api: api,
        fetch: () async {
          reads++;
          if (reads > 1) throw TimeoutException('no answer');
          return _securityResponse(lifetime: 'standard');
        },
        signOutEverywhere: () => signOut.future,
      )..bindAccount(
          accountId: 'account-a',
          isSignedIn: true,
          hasAccountToken: true,
          sessionEpoch: api.authSessionEpoch,
        );
      addTearDown(provider.dispose);
      await pumpEventQueue();

      final operation = provider.signOutEverywhere();
      await pumpEventQueue();
      api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
          accountId: 'account-a', email: 'new@example.test'));
      signOut.completeError(TimeoutException('no answer'));

      expect(await operation, AccountSecuritySignOutResult.superseded);
      expect(reads, 2);
      expect(api.hasAuthSession, isTrue);
    });

    test('a 401 from the replacement credential check preserves the outcome',
        () async {
      final api = BackendApiService();
      AccountSessionFixture.start(
          accountId: 'account-a', email: 'old@example.test');
      addTearDown(AccountSessionFixture.end);
      final signOut = Completer<void>();
      var reads = 0;
      final provider = AccountSecurityProvider(
        api: api,
        fetch: () async {
          reads++;
          if (reads > 1) {
            throw BackendApiRequestException(
                statusCode: 401, path: '/security');
          }
          return _securityResponse(lifetime: 'standard');
        },
        signOutEverywhere: () => signOut.future,
      )..bindAccount(
          accountId: 'account-a',
          isSignedIn: true,
          hasAccountToken: true,
          sessionEpoch: api.authSessionEpoch,
        );
      addTearDown(provider.dispose);
      await pumpEventQueue();

      final operation = provider.signOutEverywhere();
      await pumpEventQueue();
      api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
          accountId: 'account-a', email: 'new@example.test'));
      signOut.complete();

      expect(await operation, AccountSecuritySignOutResult.completed);
      expect(reads, 2);
    });

    for (final during in [false, true]) {
      test(
          'another account arriving ${during ? 'during the credential check' : 'before the provider is rebound'} is never signed out',
          () async {
        final api = BackendApiService();
        AccountSessionFixture.start(accountId: 'account-a');
        addTearDown(AccountSessionFixture.end);
        final signOut = Completer<void>();
        final check = Completer<Map<String, dynamic>>();
        var reads = 0;
        final provider = AccountSecurityProvider(
          api: api,
          fetch: () async {
            reads++;
            if (reads == 1) return _securityResponse(lifetime: 'standard');
            return check.future;
          },
          signOutEverywhere: () => signOut.future,
        )..bindAccount(
            accountId: 'account-a',
            isSignedIn: true,
            hasAccountToken: true,
            sessionEpoch: api.authSessionEpoch,
          );
        addTearDown(provider.dispose);
        await pumpEventQueue();

        final operation = provider.signOutEverywhere();
        await pumpEventQueue();
        if (during) {
          api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
              accountId: 'account-a', email: 'new@example.test'));
          signOut.complete();
          await pumpEventQueue();
          api.refreshAuthSessionForTesting(
              AccountSessionFixture.jwt(accountId: 'account-b'));
        } else {
          api.refreshAuthSessionForTesting(
              AccountSessionFixture.jwt(accountId: 'account-b'));
          signOut.complete();
          await pumpEventQueue();
        }
        expect(reads, during ? 2 : 1);
        if (during) {
          check.completeError(
              BackendApiRequestException(statusCode: 401, path: '/security'));
        }

        expect(await operation, AccountSecuritySignOutResult.superseded);
      });
    }

    for (final (name, status, expected) in [
      ('succeeded', 200, 'completed'),
      ('failed', 503, 'uncertain'),
    ]) {
      test('a sign-out that $name and then lost its session is $expected',
          () async {
        final api = BackendApiService();
        AccountSessionFixture.start(accountId: 'account-a');
        addTearDown(AccountSessionFixture.end);
        var reads = 0;
        api.setHttpClient(MockClient((request) async {
          if (request.method == 'POST') {
            // The bearer is renewed while the sign-out is on its way.
            api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
                accountId: 'account-a', email: 'new@example.test'));
            return http.Response('{}', status);
          }
          if (++reads == 1) return _securityHttpResponse();
          await api.clearAuth();
          return http.Response('{}', 401);
        }));
        final provider = AccountSecurityProvider(api: api)
          ..bindAccount(
            accountId: 'account-a',
            isSignedIn: true,
            hasAccountToken: true,
            sessionEpoch: api.authSessionEpoch,
          );
        addTearDown(provider.dispose);
        await pumpEventQueue();

        expect((await provider.signOutEverywhere()).name, expected);
        expect(api.hasAuthSession, isFalse);
        expect(reads, 2);
      });
    }

    test('a session cleared before the sign-out answers is uncertain',
        () async {
      final api = BackendApiService();
      AccountSessionFixture.start(accountId: 'account-a');
      addTearDown(AccountSessionFixture.end);
      api.setHttpClient(MockClient((request) async {
        if (request.method != 'POST') return _securityHttpResponse();
        await api.clearAuth();
        return http.Response('{}', 401);
      }));
      final provider = AccountSecurityProvider(api: api)
        ..bindAccount(
          accountId: 'account-a',
          isSignedIn: true,
          hasAccountToken: true,
          sessionEpoch: api.authSessionEpoch,
        );
      addTearDown(provider.dispose);
      await pumpEventQueue();

      expect(await provider.signOutEverywhere(),
          AccountSecuritySignOutResult.uncertain);
    });

    test('one sign-out runs at a time and an account change releases it',
        () async {
      final answers = <Completer<void>>[];
      final provider = AccountSecurityProvider(
        fetch: () async => _securityResponse(lifetime: 'standard'),
        signOutEverywhere: () {
          answers.add(Completer<void>());
          return answers.last.future;
        },
      )..bindAccount(
          accountId: 'account-a', isSignedIn: true, hasAccountToken: true);
      addTearDown(provider.dispose);
      await pumpEventQueue();

      final first = provider.signOutEverywhere();
      expect(provider.isSigningOut, isTrue);
      expect(await provider.signOutEverywhere(),
          AccountSecuritySignOutResult.superseded);
      expect(answers, hasLength(1));

      provider.bindAccount(
          accountId: 'account-b', isSignedIn: true, hasAccountToken: true);
      expect(provider.isSigningOut, isFalse);
      await pumpEventQueue();
      final second = provider.signOutEverywhere();
      answers.first.complete();
      await first;
      expect(provider.isSigningOut, isTrue,
          reason: 'the old answer must not release the newer run');
      answers.last.completeError(const AccountSecurityHttpException(503));
      expect(await second, AccountSecuritySignOutResult.failed);
      expect(provider.isSigningOut, isFalse);
    });

    test('a reread keeps the old answer until the new one arrives', () async {
      final answers = <Completer<Map<String, dynamic>>>[];
      final provider = AccountSecurityProvider(fetch: () {
        answers.add(Completer<Map<String, dynamic>>());
        return answers.last.future;
      })
        ..bindAccount(
            accountId: 'account-a', isSignedIn: true, hasAccountToken: true);
      addTearDown(provider.dispose);
      await pumpEventQueue();
      answers.single.complete(_securityResponse(lifetime: '1d'));
      await pumpEventQueue();

      final reread = provider.reread();
      expect(answers, hasLength(2));
      expect(provider.status, AccountSecurityLoad.ready);
      expect(provider.model?.sessions?.lifetime, AccountSessionLifetime.oneDay);
      answers.last.completeError(const AccountSecurityHttpException(500));
      await reread;
      expect(provider.model?.sessions?.lifetime, AccountSessionLifetime.oneDay);
      expect(provider.readFailed, isTrue);
    });

    test('hides unsupported and incomplete session controls', () {
      expect(
        AccountSecurityModel.tryParse(<String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'capabilities': <String, dynamic>{'sessionControls': false},
          },
        })?.hasSessionControls,
        isFalse,
      );
      expect(
        AccountSecurityModel.tryParse(<String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'capabilities': <String, dynamic>{'sessionControls': true},
            'sessions': <String, dynamic>{'lifetime': 'standard'},
          },
        }),
        isNull,
      );
      expect(
        AccountSecurityModel.tryParse(<String, dynamic>{
          'success': true,
          'data': <String, dynamic>{'sessions': <String, dynamic>{}},
        })?.hasSessionControls,
        isFalse,
      );
    });

    test('records unavailable responses without inventing a value', () async {
      for (final status in [404, 503]) {
        final provider = AccountSecurityProvider(
          fetch: () async => throw AccountSecurityHttpException(status),
        );
        provider.bindAccount(
          accountId: 'account-a',
          isSignedIn: true,
          hasAccountToken: true,
        );
        await Future<void>.delayed(Duration.zero);

        expect(provider.model, isNull);
        expect(provider.model?.sessions, isNull);
        expect(
          provider.status,
          status == 404
              ? AccountSecurityLoad.unsupported
              : AccountSecurityLoad.unavailable,
        );
        // A server without the feature is not a failure to report.
        expect(provider.readFailed, status == 503);
        provider.dispose();
      }
    });

    test('a partial success remains unavailable without guessed controls',
        () async {
      final provider = AccountSecurityProvider(
        fetch: () async => <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'capabilities': <String, dynamic>{'sessionControls': true},
          },
        },
      );
      provider.bindAccount(
        accountId: 'account-a',
        isSignedIn: true,
        hasAccountToken: true,
      );
      await Future<void>.delayed(Duration.zero);

      expect(provider.model, isNull);
      expect(provider.hasSessionControls, isFalse);
      expect(provider.status, AccountSecurityLoad.unavailable);
      expect(provider.readFailed, isTrue);
      provider.dispose();
    });

    test('keeps the previous value when a change and read back fail', () async {
      var reads = 0;
      final provider = AccountSecurityProvider(
        fetch: () async {
          reads++;
          if (reads == 1) return _securityResponse(lifetime: 'standard');
          throw const AccountSecurityHttpException(503);
        },
        updateLifetime: (_) async {
          throw const AccountSecurityHttpException(503);
        },
      );
      provider.bindAccount(
        accountId: 'account-a',
        isSignedIn: true,
        hasAccountToken: true,
      );
      await Future<void>.delayed(Duration.zero);

      final changed = await provider.setSessionLifetime(
        AccountSessionLifetime.oneDay,
      );

      expect(changed, isFalse);
      expect(provider.hasSessionControls, isTrue);
      expect(
          provider.model?.sessions?.lifetime, AccountSessionLifetime.standard);
      expect(provider.changeFailed, isTrue);
      expect(provider.readFailed, isTrue);
      provider.dispose();
    });

    test('does not send a change under a different account token', () async {
      final api = BackendApiService();
      AccountSessionFixture.start(accountId: 'account-a');
      addTearDown(AccountSessionFixture.end);
      var updateCalls = 0;
      final provider = AccountSecurityProvider(
        api: api,
        fetch: () async => _securityResponse(lifetime: 'standard'),
        updateLifetime: (_) async {
          updateCalls++;
        },
      );
      provider.bindAccount(
        accountId: 'account-a',
        isSignedIn: true,
        hasAccountToken: true,
      );
      await Future<void>.delayed(Duration.zero);

      AccountSessionFixture.start(accountId: 'account-b');
      final changed = await provider.setSessionLifetime(
        AccountSessionLifetime.oneDay,
      );

      expect(changed, isFalse);
      expect(updateCalls, 0);
      expect(provider.status, AccountSecurityLoad.signedOut);
      expect(provider.model, isNull);
      provider.dispose();
    });

    for (final (name, account, epoch, answers, unclear, expected) in [
      ('the same sign-in', 'account-a', 1, true, false, 'completed'),
      ('an unclear answer', 'account-a', 1, true, true, 'uncertain'),
      ('another account', 'account-b', 2, true, false, 'superseded'),
      ('another account, unclear', 'account-b', 2, true, true, 'superseded'),
      (
        'another account that ended',
        'account-b',
        2,
        false,
        false,
        'superseded'
      ),
      ('a newer sign-in that works', 'account-a', 2, true, false, 'superseded'),
      ('a renewed one that ended', 'account-a', 2, false, false, 'completed'),
      ('a newer one, unclear', 'account-a', 2, true, true, 'failed'),
      ('an ended one, unclear', 'account-a', 2, false, true, 'uncertain'),
    ]) {
      test('a late sign-out answer with $name is $expected', () async {
        final answer = Completer<void>();
        var valid = true;
        final provider = AccountSecurityProvider(
          fetch: () async => valid
              ? _securityResponse(lifetime: 'standard')
              : throw const AccountSecurityHttpException(401),
          signOutEverywhere: () => answer.future,
        )..bindAccount(
            accountId: 'account-a',
            isSignedIn: true,
            hasAccountToken: true,
            sessionEpoch: 1,
          );
        addTearDown(provider.dispose);
        await Future<void>.delayed(Duration.zero);

        final result = provider.signOutEverywhere();
        provider.bindAccount(
          accountId: account,
          isSignedIn: true,
          hasAccountToken: true,
          sessionEpoch: epoch,
        );
        await Future<void>.delayed(Duration.zero);
        valid = answers;
        if (unclear) {
          answer.completeError(TimeoutException('no answer'));
        } else {
          answer.complete();
        }

        expect((await result).name, expected);
      });
    }
  });
}

http.Response _securityHttpResponse() =>
    http.Response(jsonEncode(_securityResponse(lifetime: 'standard')), 200,
        headers: <String, String>{'content-type': 'application/json'});

Map<String, dynamic> _securityResponse({required String lifetime}) =>
    <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'capabilities': <String, dynamic>{'sessionControls': true},
        'sessions': <String, dynamic>{
          'lifetime': lifetime,
          'options': <String>['standard', '1d'],
          'pendingLifetime': null,
          'pendingFrom': null,
          'signedOutEverywhereAt': null,
        },
      },
    };
