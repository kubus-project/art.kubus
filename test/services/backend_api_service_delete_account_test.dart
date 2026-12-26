import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/account_closure_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/models/account_closure.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const receiptId = '00000000-0000-4000-8000-000000000001';
final receiptToken = 'a' * 64;
http.Response preparedReceipt() => http.Response(
    jsonEncode({
      'success': true,
      'closure': {'operationId': receiptId, 'statusToken': receiptToken}
    }),
    200);

String _jwtFor(String userId) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(<String, Object?>{
        'id': userId,
        'sub': userId,
        'exp': (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600,
      })))
      .replaceAll('=', '');
  return 'e30.$payload.';
}

String walletJwt(String wallet, {String level = 'wallet_signed'}) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'id': 'synthetic-user',
        'walletAddress': wallet,
        'authLevel': level,
        'exp': 2100000000
      })))
      .replaceAll('=', '');
  return 'e30.$payload.';
}

/// In-memory secure storage. The platform plugin is not available to tests.
class _MemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};
  int failingReads = 0;
  bool keepReceipt = false;
  int receiptDeletes = 0;

  @override
  Future<void> write(
      {required String key,
      required String? value,
      IOSOptions? iOptions,
      AndroidOptions? aOptions,
      LinuxOptions? lOptions,
      WebOptions? webOptions,
      MacOsOptions? mOptions,
      WindowsOptions? wOptions}) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read(
      {required String key,
      IOSOptions? iOptions,
      AndroidOptions? aOptions,
      LinuxOptions? lOptions,
      WebOptions? webOptions,
      MacOsOptions? mOptions,
      WindowsOptions? wOptions}) async {
    if (key == AuthCredentialStore.closureReceiptKey && failingReads > 0) {
      failingReads--;
      throw StateError('read failed');
    }
    return values[key];
  }

  @override
  Future<void> delete(
      {required String key,
      IOSOptions? iOptions,
      AndroidOptions? aOptions,
      LinuxOptions? lOptions,
      WebOptions? webOptions,
      MacOsOptions? mOptions,
      WindowsOptions? wOptions}) async {
    if (key == AuthCredentialStore.closureReceiptKey) {
      receiptDeletes++;
      if (keepReceipt) return;
    }
    values.remove(key);
  }
}

class FailedReceiptStore extends AuthCredentialStore {
  FailedReceiptStore()
      : super(web: false, secureStorage: _MemorySecureStorage());
  @override
  Future<void> saveClosureReceipt(String receipt) async =>
      throw StateError('synthetic storage unavailable');
}

class _HeldReceiptStore extends AuthCredentialStore {
  _HeldReceiptStore()
      : super(web: false, secureStorage: _MemorySecureStorage());
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> saveClosureReceipt(String receipt) async {
    entered.complete();
    await release.future;
    await super.saveClosureReceipt(receipt);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.resetCredentialStoreForTesting(
        store: AuthCredentialStore(
            web: false, secureStorage: _MemorySecureStorage()));
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
  });

  test(
      'deleteMyAccount sends DELETE /api/auth/me with Authorization and no '
      'wallet parameter', () async {
    final token = _jwtFor('user-google-1');
    api.setAuthTokenForTesting(token);

    http.Request? captured;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/prepare')) return preparedReceipt();
      captured = request;
      return http.Response(
        jsonEncode(<String, Object?>{'success': true}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    await api.deleteMyAccount();

    expect(captured, isNotNull);
    expect(captured!.method, 'DELETE');
    expect(captured!.url.path, '/api/auth/me');
    expect(captured!.headers['Authorization'], 'Bearer $token');
    expect(captured!.url.queryParameters.containsKey('walletAddress'), isFalse,
        reason: 'account deletion must never select an account by wallet');
    expect(captured!.body, isEmpty);
  });

  test('deleteMyAccount throws without an auth token and sends nothing',
      () async {
    var requests = 0;
    api.setHttpClient(MockClient((request) async {
      requests += 1;
      return http.Response('should not be called', 500);
    }));

    await expectLater(api.deleteMyAccount(), throwsA(isA<Exception>()));
    expect(requests, 0);
  });

  test('deleteMyAccount surfaces backend rejection instead of false success',
      () async {
    api.setAuthTokenForTesting(_jwtFor('user-google-1'));
    api.setHttpClient(MockClient(
      (_) async => http.Response('{"success":false}', 401),
    ));

    await expectLater(
      api.deleteMyAccount(),
      throwsA(isA<BackendApiRequestException>()),
    );
  });

  test('deleteMyAccount clears the local auth token after backend success',
      () async {
    api.setAuthTokenForTesting(_jwtFor('user-google-1'));
    api.setHttpClient(MockClient(
      (request) async => request.url.path.endsWith('/prepare')
          ? preparedReceipt()
          : http.Response('{"success":true}', 200),
    ));

    await api.deleteMyAccount();

    expect((api.getAuthToken() ?? '').isEmpty, isTrue);
  });

  test('closure receipt survives logout and status uses its own bearer',
      () async {
    api.setAuthTokenForTesting(_jwtFor('synthetic-user'));
    final requests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/prepare')) return preparedReceipt();
      if (request.method == 'DELETE') {
        return http.Response('{"success":true}', 200);
      }
      return http.Response(
          '{"success":true,"data":{"state":"review_required","lawfulRetention":true}}',
          200);
    }));
    await api.deleteMyAccount();
    expect(requests.map((r) => r.url.path),
        ['/api/auth/account-closure/prepare', '/api/auth/me']);
    final receipt = await api.loadAccountClosureReceipt();
    expect(receipt?.operationId, receiptId);
    expect(api.getAuthToken(), isNull);
    final status = await api.getAccountClosureStatus(receipt!);
    expect(status.state, AccountClosureState.reviewRequired);
    expect(status.lawfulRetention, isTrue);
    expect(requests.last.headers['Authorization'], 'Bearer $receiptToken');
    expect(requests.last.url.query, isEmpty);
    expect(jsonDecode(requests.last.body), {'operationId': receiptId});
  });

  test('invalid receipt prevents account deletion', () async {
    api.setAuthTokenForTesting(_jwtFor('synthetic-user'));
    final methods = <String>[];
    api.setHttpClient(MockClient((request) async {
      methods.add(request.method);
      return http.Response(
          '{"success":true,"closure":{"operationId":"invalid","statusToken":"invalid"}}',
          200);
    }));
    await expectLater(api.deleteMyAccount(), throwsFormatException);
    expect(methods, ['POST']);
    expect(api.getAuthToken(), isNotNull);
  });

  test('unrecognized closure state cannot become completed', () async {
    api.setHttpClient(MockClient((request) async =>
        http.Response('{"data":{"state":"all_erased"}}', 200)));
    await expectLater(
        api.getAccountClosureStatus(AccountClosureReceipt(
            operationId: receiptId,
            statusToken: receiptToken,
            accountId: 'synthetic-user')),
        throwsFormatException);
  });

  test('a late prepare cannot delete a different account', () async {
    api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
    final waiting = Completer<http.Response>();
    final entered = Completer<void>();
    var deletes = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/prepare')) {
        entered.complete();
        return waiting.future;
      }
      deletes++;
      return http.Response('{"success":true}', 200);
    }));
    final pending = api.deleteMyAccount();
    await entered.future;
    final other = _jwtFor('synthetic-B');
    api.setAuthTokenForTesting(other);
    waiting.complete(preparedReceipt());
    await expectLater(pending, throwsStateError);
    expect(deletes, 0);
    expect(api.getAuthToken(), other);
  });

  for (final (name, next) in <(String, String?)>[
    ('signed out', null),
    ('its bearer renewed', 'user-a'),
  ]) {
    test(
        'a closure $name while the receipt was stored leaves no receipt behind',
        () async {
      final store = _HeldReceiptStore();
      api.resetCredentialStoreForTesting(store: store);
      api.setAuthTokenForTesting(_jwtFor('user-a'));
      var deletes = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        deletes++;
        return http.Response('{"success":true}', 200);
      }));

      final closing = api.deleteMyAccount();
      final refused = expectLater(closing, throwsA(anything));
      await store.entered.future;
      api.setAuthTokenForTesting(next == null ? null : '${_jwtFor(next)}x');
      store.release.complete();
      await refused;

      expect(deletes, 0);
      api.setAuthTokenForTesting(null);
      expect(await api.loadAccountClosureReceipt(), isNull);
      // The next sign-in for this account is not refused as half closed.
      await api.setAuthToken(_jwtFor('user-a'));
    });
  }

  for (final abandoned in [true, false]) {
    for (final readFailure in [true, false]) {
      test(
          'receipt cleanup survives restart (abandoned $abandoned, read failure $readFailure)',
          () async {
        final secure = _MemorySecureStorage();
        final token = _jwtFor('user-a');
        void reopen() {
          api.setAuthTokenForTesting(null);
          api.resetCredentialStoreForTesting(
              store: AuthCredentialStore(web: false, secureStorage: secure));
        }

        reopen();
        api.setAuthTokenForTesting(token);
        var deletes = 0;
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/prepare')) {
            if (abandoned) secure.failingReads = readFailure ? 2 : 1;
            return preparedReceipt();
          }
          deletes++;
          if (readFailure) secure.failingReads = 1;
          return http.Response('{"errorCode":"REAUTH_REQUIRED"}', 401);
        }));
        secure.keepReceipt = !readFailure;
        await expectLater(api.deleteMyAccount(), throwsA(anything));
        expect(deletes, abandoned ? 0 : 1);
        reopen();
        await api.setAuthToken(token);
        expect(api.getAuthToken(), token);
        expect(await api.loadAccountClosureReceipt(), isNull);
        secure.keepReceipt = false;
        await api.setAuthToken(token);
        expect(secure.values[AuthCredentialStore.closureReceiptKey], isNull);
        expect(
            secure.receiptDeletes, greaterThanOrEqualTo(readFailure ? 1 : 2));
      });
    }
  }

  test('failed receipt persistence prevents DELETE', () async {
    api.setAuthTokenForTesting(_jwtFor('synthetic-user'));
    api.resetCredentialStoreForTesting(store: FailedReceiptStore());
    final methods = <String>[];
    api.setHttpClient(MockClient((request) async {
      methods.add(request.method);
      return preparedReceipt();
    }));
    await expectLater(api.deleteMyAccount(), throwsStateError);
    expect(methods, ['POST']);
    expect(api.getAuthToken(), isNotNull);
  });

  for (final deprecated in [false, true]) {
    test(
        'wallet closure alias (deprecated=$deprecated) shares prepared account closure',
        () async {
      const wallet = '11111111111111111111111111111111';
      api.setAuthTokenForTesting(walletJwt(wallet));
      final paths = <String>[];
      api.setHttpClient(MockClient((request) async {
        paths.add(request.url.path);
        return request.url.path.endsWith('/prepare')
            ? preparedReceipt()
            : http.Response('{"success":true}', 200);
      }));
      if (deprecated) {
        // Intentionally exercise the existing deprecated public entry point.
        // ignore: deprecated_member_use_from_same_package
        await api.deleteMyAccountData(walletAddress: wallet);
      } else {
        await api.deleteMyWalletScopedData(walletAddress: wallet);
      }
      expect(paths, ['/api/auth/account-closure/prepare', '/api/auth/me']);
      expect((await api.loadAccountClosureReceipt())?.operationId, receiptId);
      expect(api.getAuthToken(), isNull);
    });
  }

  test('wallet alias rejects another wallet without switching auth or sending',
      () async {
    final original = walletJwt('11111111111111111111111111111111');
    api.setAuthTokenForTesting(original);
    var requests = 0;
    api.setHttpClient(MockClient((_) async {
      requests++;
      return preparedReceipt();
    }));
    await expectLater(
        api.deleteMyWalletScopedData(
            walletAddress: '22222222222222222222222222222222'),
        throwsStateError);
    expect(requests, 0);
    expect(api.getAuthToken(), original);
  });

  test('wallet alias retains wallet-signed authority requirement', () async {
    api.setAuthTokenForTesting(
        walletJwt('11111111111111111111111111111111', level: 'account_linked'));
    var requests = 0;
    api.setHttpClient(MockClient((_) async {
      requests++;
      return preparedReceipt();
    }));
    await expectLater(api.deleteMyWalletScopedData(), throwsStateError);
    expect(requests, 0);
  });

  group('account-bound closure receipt', () {
    late AuthCredentialStore store;

    setUp(() {
      store = AuthCredentialStore(
          web: false, secureStorage: _MemorySecureStorage());
      api.resetCredentialStoreForTesting(store: store);
    });

    http.Response acceptedOrPrepared(http.Request request) =>
        request.url.path.endsWith('/prepare')
            ? preparedReceipt()
            : http.Response('{"success":true}', 200);

    Future<void> closeAccount(String userId) async {
      api.setAuthTokenForTesting(_jwtFor(userId));
      api.setHttpClient(MockClient((r) async => acceptedOrPrepared(r)));
      await api.deleteMyAccount();
    }

    test('the stored receipt is bound to the account that requested it',
        () async {
      await closeAccount('synthetic-A');

      final receipt = await api.loadAccountClosureReceipt();
      expect(receipt?.operationId, receiptId);
      expect(receipt?.accountId, 'synthetic-A');
    });

    test(
        'web closure keeps the receipt in tab memory only and a lost DELETE leaves a pending, account-bound receipt',
        () async {
      api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      final paths = <String>[];
      api.setHttpClient(MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        throw TimeoutException('response lost');
      }));
      await expectLater(
          api.deleteMyAccount(), throwsA(isA<TimeoutException>()));
      expect(paths, ['/api/auth/account-closure/prepare', '/api/auth/me']);
      final receipt = await api.loadAccountClosureReceipt();
      expect(receipt?.accountId, 'synthetic-A');
      // Nothing is written to persistent web storage.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => k.contains('closure')), isEmpty);
    });

    test('ordinary authenticated requests are blocked while DELETE is pending',
        () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      final waiting = Completer<http.Response>();
      final sent = Completer<void>();
      final paths = <String>[];
      api.setHttpClient(MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        sent.complete();
        return waiting.future;
      }));
      final closure = api.deleteMyAccount();
      await sent.future;
      await expectLater(api.updateMyEmailPreferences({}), throwsStateError);
      expect(paths, ['/api/auth/account-closure/prepare', '/api/auth/me']);
      waiting.completeError(TimeoutException('lost'));
      await expectLater(closure, throwsA(isA<TimeoutException>()));
    });

    test('signed in as another account, a stored receipt is never recovered',
        () async {
      await closeAccount('synthetic-A');

      api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
      expect(await api.loadAccountClosureReceipt(), isNull);

      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      expect((await api.loadAccountClosureReceipt())?.operationId, receiptId,
          reason: 'the receipt stays recoverable for its own account');
    });

    test('signing in as another account preserves the originating receipt',
        () async {
      await closeAccount('synthetic-A');

      await api.setAuthToken(_jwtFor('synthetic-B'));
      await api.clearAuth();

      expect((await api.loadAccountClosureReceipt())?.accountId, 'synthetic-A');
      expect(await store.readClosureReceipt(), isNotNull);
    });

    test('an unbound stored receipt fails closed', () async {
      await store.saveClosureReceipt(
          '{"operationId":"$receiptId","statusToken":"$receiptToken"}');

      await expectLater(api.loadAccountClosureReceipt(), throwsStateError);
      expect(await store.readClosureReceipt(), isNotNull);
    });

    test('signed in, a foreign receipt cannot be saved', () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-B'));

      await expectLater(
        api.saveAccountClosureReceipt(AccountClosureReceipt(
            operationId: receiptId,
            statusToken: receiptToken,
            accountId: 'synthetic-A')),
        throwsStateError,
      );
      expect(await store.readClosureReceipt(), isNull);
    });

    test('signed in, a foreign status receipt cannot be used', () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
      var requests = 0;
      api.setHttpClient(MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }));
      await expectLater(
          api.getAccountClosureStatus(AccountClosureReceipt(
              operationId: receiptId,
              statusToken: receiptToken,
              accountId: 'synthetic-A')),
          throwsStateError);
      expect(requests, 0);
    });

    test(
        'a lost DELETE response keeps the receipt, sends DELETE once, and '
        'reports deleting rather than refused', () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      var deletes = 0;
      final stages = <AccountClosureStage>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        deletes += 1;
        throw TimeoutException('synthetic lost response');
      }));

      await expectLater(
        api.deleteMyAccount(onStage: (stage, _) => stages.add(stage)),
        throwsA(isA<TimeoutException>()),
      );

      expect(deletes, 1, reason: 'the service never retries DELETE itself');
      expect(stages,
          [AccountClosureStage.preparing, AccountClosureStage.deleting]);
      expect((await api.loadAccountClosureReceipt())?.accountId, 'synthetic-A',
          reason: 'the status receipt survives so the closure can be checked');
      await expectLater(api.deleteMyAccount(), throwsStateError);
      expect(deletes, 1,
          reason: 'an uncertain closure cannot send DELETE again');
    });

    test('node-not-writable response does not replay the closure DELETE',
        () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      var deletes = 0;
      final hosts = <String>{};
      api.setHttpClient(MockClient((request) async {
        hosts.add(request.url.host);
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        deletes++;
        return http.Response(
            jsonEncode({
              'code': 'NODE_NOT_WRITABLE',
              'preferredWriteBaseUrl': 'https://other.example.test',
            }),
            503);
      }));
      await expectLater(
          api.deleteMyAccount(), throwsA(isA<BackendApiRequestException>()));
      expect(deletes, 1);
      expect(hosts, <String>{Uri.parse(AppConfig.baseApiUrl).host});
      expect((await api.loadAccountClosureReceipt())?.accountId, 'synthetic-A');
    });

    for (final status in [401, 404, 408, 409, 500, 503]) {
      test(
          'ambiguous DELETE answer $status is not a refusal: receipt kept, '
          'stage stays deleting', () async {
        api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
        final stages = <AccountClosureStage>[];
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/prepare')) return preparedReceipt();
          return http.Response('{"success":false}', status);
        }));

        await expectLater(
          api.deleteMyAccount(onStage: (stage, _) => stages.add(stage)),
          throwsA(isA<BackendApiRequestException>()),
        );

        expect(stages.last, AccountClosureStage.deleting);
        expect(
            (await api.loadAccountClosureReceipt())?.accountId, 'synthetic-A');
      });
    }

    test(
        'a definitive DELETE refusal discards the receipt, reports refused, '
        'and keeps the session', () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      final stages = <AccountClosureStage>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        return http.Response('{"success":false}', 403);
      }));

      await expectLater(
        api.deleteMyAccount(onStage: (stage, _) => stages.add(stage)),
        throwsA(isA<BackendApiRequestException>()),
      );

      expect(stages, [
        AccountClosureStage.preparing,
        AccountClosureStage.deleting,
        AccountClosureStage.refused,
      ]);
      expect(await api.loadAccountClosureReceipt(), isNull,
          reason: 'a refused closure must not quarantine a live account');
      expect(api.getAuthToken(), isNotNull);
    });

    for (final refused in [true, false]) {
      testWidgets('DELETE after HTTP deadline, definitive refusal = $refused',
          (tester) async {
        final secure = _MemorySecureStorage();
        void reopen() => api.resetCredentialStoreForTesting(
            store: AuthCredentialStore(web: false, secureStorage: secure));
        reopen();
        final token = _jwtFor('synthetic-A');
        api.setAuthTokenForTesting(token);
        final answer = Completer<http.Response>();
        var deletes = 0;
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/prepare')) return preparedReceipt();
          if (request.method == 'DELETE') deletes++;
          return answer.future;
        }));
        final stages = <AccountClosureStage>[];
        // Not expectLater: a widget test may not pump while one is pending.
        Object? failure;
        final done = api
            .deleteMyAccount(onStage: (stage, _) => stages.add(stage))
            .then<void>((_) {}, onError: (Object e) => failure = e);
        for (var i = 0; i < 20 && deletes == 0; i++) {
          await tester.pump();
        }
        expect(deletes, 1);
        await tester
            .pump(AppConfig.requestTimeout + const Duration(seconds: 1));
        await done;
        expect(failure, isA<TimeoutException>());
        await api.clearAuth();
        expect(await api.loadAccountClosureReceipt(), isNotNull);
        answer.complete(refused
            ? http.Response('{"errorCode":"REAUTH_REQUIRED"}', 401)
            : http.Response('{}', 502));
        await tester.pump();
        expect(stages.last, AccountClosureStage.deleting);
        reopen();
        expect(await api.loadAccountClosureReceipt(),
            refused ? isNull : isNotNull);
        if (refused) {
          await api.setAuthToken(token);
          expect(api.authAccountKey, 'synthetic-A');
        } else {
          await expectLater(api.setAuthToken(token), throwsStateError);
        }
      });

      test('DELETE after sign-out, definitive refusal = $refused', () async {
        final secure = _MemorySecureStorage();
        void reopen() => api.resetCredentialStoreForTesting(
            store: AuthCredentialStore(web: false, secureStorage: secure));
        reopen();
        final token = _jwtFor('synthetic-A');
        api.setAuthTokenForTesting(token);
        final sent = Completer<void>();
        final answer = Completer<http.Response>();
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/prepare')) return preparedReceipt();
          if (request.url.path == '/api/diagnostics/error') {
            return http.Response('', 204);
          }
          expect(request.method, 'DELETE');
          sent.complete();
          return answer.future;
        }));
        final stages = <AccountClosureStage>[];
        final attempt = AuthAttempt();
        final done = expectLater(
            attempt.run(() =>
                api.deleteMyAccount(onStage: (stage, _) => stages.add(stage))),
            throwsA(isA<ConfirmationExpiredException>()));
        await sent.future;
        await api.clearAuth();
        answer.complete(refused
            ? http.Response('{"errorCode":"REAUTH_REQUIRED"}', 401)
            : http.Response('{}', 502));
        await done;
        expect(stages.last, AccountClosureStage.deleting);
        reopen();
        expect(await api.loadAccountClosureReceipt(),
            refused ? isNull : isNotNull);
        if (refused) {
          await api.setAuthToken(token);
          expect(api.authAccountKey, 'synthetic-A');
        } else {
          await expectLater(api.setAuthToken(token), throwsStateError);
        }
      });
    }

    test('a late refusal cannot invite deletion of the replacement account',
        () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      final sent = Completer<void>();
      final late = Completer<http.Response>();
      final methods = <String>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/diagnostics/error') {
          return http.Response('', 204);
        }
        methods.add(request.method);
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        sent.complete();
        return late.future;
      }));
      final coordinator = AccountClosureCoordinator(api: api);
      final result = coordinator.run();
      await sent.future;
      await api.setAuthToken(_jwtFor('synthetic-B'));
      late.complete(http.Response('{"errorCode":"REAUTH_REQUIRED"}', 401));
      final outcome = await result;
      expect((outcome as AccountClosureFailed).reason,
          AccountClosureFailure.sessionChanged);
      expect(methods, ['POST', 'DELETE']);
      expect(api.authAccountKey, 'synthetic-B');
    });

    for (final (field, code, refused) in [
      ('errorCode', 'AUTH_UNAVAILABLE', true),
      ('code', 'NODE_NOT_WRITABLE', true),
      ('code', 'NODE_WRITABLE_CHECK_FAILED', true),
      ('errorCode', 'AUTH_DB_UNAVAILABLE', false),
      ('code', 'UNKNOWN', false),
    ]) {
      test('DELETE 503 $code only discards a pre-admission receipt', () async {
        api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/prepare')) return preparedReceipt();
          return http.Response(
              jsonEncode({'success': false, field: code}), 503);
        }));
        final outcome = await AccountClosureCoordinator(api: api).run();
        expect(
            outcome,
            refused
                ? isA<AccountClosureFailed>()
                : isA<AccountClosurePending>());
        expect(await api.loadAccountClosureReceipt(),
            refused ? isNull : isNotNull);
        expect(api.authAccountKey, 'synthetic-A');
      });
    }

    test('a sign-in too old for closing is a refusal: nothing was closed',
        () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      final stages = <AccountClosureStage>[];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        return http.Response(
            '{"success":false,"errorCode":"REAUTH_REQUIRED"}', 401);
      }));

      await expectLater(
        api.deleteMyAccount(onStage: (stage, _) => stages.add(stage)),
        throwsA(predicate(isRecentSignInRequired)),
      );

      expect(stages.last, AccountClosureStage.refused);
      expect(await api.loadAccountClosureReceipt(), isNull,
          reason: 'a live account must not be quarantined');
      expect(api.getAuthToken(), isNotNull);
    });

    test(
        'a pending closure refuses sign-in for its account before any secret '
        'is written, and a different account is still accepted', () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        throw TimeoutException('synthetic lost response');
      }));
      await expectLater(
          api.deleteMyAccount(), throwsA(isA<TimeoutException>()));
      await api.clearAuth();

      await expectLater(
          api.setAuthToken(_jwtFor('synthetic-A')), throwsStateError);
      expect(api.getAuthToken(), isNull);
      expect(await store.readAccess(), isNull);
      expect(await api.loadAccountClosureReceipt(), isNotNull,
          reason: 'refusal keeps the receipt');

      await api.setAuthToken(_jwtFor('synthetic-B'));
      expect(api.getAuthToken(), _jwtFor('synthetic-B'));
    });

    test(
        'a restored session for an account with a pending receipt is not '
        'restored', () async {
      await closeAccount('synthetic-A');
      await store.saveSession(_jwtFor('synthetic-A'), null);
      api.setAuthTokenForTesting(null);
      expect(await api.loadAccountClosureReceipt(), isNotNull);

      await api.loadAuthToken();

      expect(api.getAuthToken(), isNull);
    });

    test('removing the receipt cannot lift the quarantine', () async {
      await closeAccount('synthetic-A');
      await expectLater(api.clearAccountClosureReceipt(), throwsStateError);
      await expectLater(
          api.setAuthToken(_jwtFor('synthetic-A')), throwsStateError);
      expect(api.getAuthToken(), isNull);
    });
  });
}
