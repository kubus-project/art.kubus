import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/account_closure_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/models/account_closure.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const receiptId = '00000000-0000-4000-8000-000000000001';
final receiptToken = 'a' * 64;
http.Response preparedReceipt({String? operationId, String? statusToken}) =>
    http.Response(
        jsonEncode({
          'success': true,
          'closure': {
            'operationId': operationId ?? receiptId,
            'statusToken': statusToken ?? receiptToken,
          }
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
  Completer<void>? receiptWriteGate;
  Completer<void>? receiptWriteEntered;
  Completer<void>? receiptDeleteGate;
  Completer<void>? receiptDeleteEntered;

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
    if (key == AuthCredentialStore.closureReceiptKey &&
        receiptWriteGate != null) {
      if (!(receiptWriteEntered?.isCompleted ?? true)) {
        receiptWriteEntered!.complete();
      }
      await receiptWriteGate!.future;
      receiptWriteGate = null;
    }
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
      if (receiptDeleteGate != null) {
        if (!(receiptDeleteEntered?.isCompleted ?? true)) {
          receiptDeleteEntered!.complete();
        }
        await receiptDeleteGate!.future;
        receiptDeleteGate = null;
      }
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

class _CountingWebReceiptStore extends AuthCredentialStore {
  _CountingWebReceiptStore() : super(web: true);

  int discardCalls = 0;
  final List<Completer<void>> _settlements = <Completer<void>>[];
  Completer<void> _settlementRegistered = Completer<void>();
  final settlementStarted = Completer<void>();
  final settlementFinished = Completer<void>();
  final restorationStarted = Completer<void>();
  final restorationFinished = Completer<void>();

  Future<void> waitForSettlement(int call) async {
    while (_settlements.length < call) {
      await _settlementRegistered.future;
    }
    await _settlements[call - 1].future;
  }

  @override
  Future<void> settleClosureReceipt(String raw, {String? replacement}) async {
    discardCalls++;
    final settled = Completer<void>();
    _settlements.add(settled);
    final registered = _settlementRegistered;
    _settlementRegistered = Completer<void>();
    if (!registered.isCompleted) registered.complete();
    if (!settlementStarted.isCompleted) settlementStarted.complete();
    try {
      await super.settleClosureReceipt(raw, replacement: replacement);
      if (!settlementFinished.isCompleted) settlementFinished.complete();
    } finally {
      if (!settled.isCompleted) settled.complete();
    }
  }

  @override
  Future<bool> restoreClosureReceiptIfEmpty(
    String raw, {
    String? replacing,
    bool restoreIfMissing = true,
  }) async {
    if (!restorationStarted.isCompleted) restorationStarted.complete();
    final restored = await super.restoreClosureReceiptIfEmpty(
      raw,
      replacing: replacing,
      restoreIfMissing: restoreIfMissing,
    );
    if (!restorationFinished.isCompleted) restorationFinished.complete();
    return restored;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService();
    api.setAuthTokenForTesting(null);
    // Process-wide: a finished check or queue of an earlier test belongs to
    // that test's zone, and a widget test's fake clock never runs it.
    AccountIdentity.resetForTesting();
    AccountCacheStore.discardQueueForTesting();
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

    test('a receipt storage timeout ends before DELETE and queues its cleanup',
        () async {
      final secure = _MemorySecureStorage();
      secure.receiptWriteGate = Completer<void>();
      secure.receiptWriteEntered = Completer<void>();
      final heldStore = AuthCredentialStore(
        web: false,
        secureStorage: secure,
      );
      api.resetCredentialStoreForTesting(store: heldStore);
      api.closureReceiptStorageTimeout = const Duration(milliseconds: 5);
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      var deletes = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        if (request.method == 'DELETE') deletes++;
        return http.Response('{"success":true}', 200);
      }));

      final closing = api.deleteMyAccount();
      await secure.receiptWriteEntered!.future;
      await expectLater(closing, throwsA(isA<TimeoutException>()));
      expect(deletes, 0);

      secure.receiptWriteGate!.complete();
      expect(await heldStore.readClosureReceipt(), isNull,
          reason: 'late receipt writes are removed by the same storage queue');
    });

    test('a slow refusal cleanup cannot hold the DELETE outcome', () async {
      final secure = _MemorySecureStorage();
      secure.receiptDeleteGate = Completer<void>();
      secure.receiptDeleteEntered = Completer<void>();
      final heldStore = AuthCredentialStore(
        web: false,
        secureStorage: secure,
      );
      api.resetCredentialStoreForTesting(store: heldStore);
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        return http.Response('{"error":"refused"}', 403);
      }));

      await expectLater(
        api.deleteMyAccount(),
        throwsA(isA<BackendApiRequestException>()),
      );
      await secure.receiptDeleteEntered!.future;
      expect(secure.values[AuthCredentialStore.closureReceiptKey],
          contains(receiptId));

      secure.receiptDeleteGate!.complete();
      expect(await heldStore.readClosureReceipt(), isNull);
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

    group('the next account on the same device closes too', () {
      const nextId = '00000000-0000-4000-8000-000000000002';
      final recorded = http.Response(
          '{"data":{"state":"processing","lawfulRetention":false}}', 200);
      final unknown = http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
      late List<String> paths;
      late _MemorySecureStorage device;

      /// A has closed; B now asks. [first] is the server's word on A's closure,
      /// [deleted] its answer to B.
      Future<void> closeNext(
          {required http.Response first,
          required http.Response deleted}) async {
        final secure = device = _MemorySecureStorage();
        final preparingStore = AuthCredentialStore(
          web: false,
          secureStorage: secure,
        );
        api.resetCredentialStoreForTesting(store: preparingStore);
        await closeAccount('synthetic-A');
        await preparingStore.readClosureReceipt();
        api.resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: false, secureStorage: secure),
        );
        api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
        paths = <String>[];
        api.setHttpClient(MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path.endsWith('/status')) {
            expect(request.headers['Authorization'], 'Bearer $receiptToken');
            return first;
          }
          if (request.url.path.endsWith('/prepare')) {
            return preparedReceipt(operationId: nextId, statusToken: 'b' * 64);
          }
          return deleted;
        }));
        await api.deleteMyAccount();
      }

      Future<AccountClosureReceipt?> keptOnDevice() async {
        api.setAuthTokenForTesting(null);
        return api.loadAccountClosureReceipt();
      }

      for (final (name, first) in [
        ('a recorded closure', recorded),
        ('an accepted closure later reported missing', unknown),
      ]) {
        test('$name gives way to the new receipt', () async {
          await closeNext(
              first: first, deleted: http.Response('{"success":true}', 200));

          expect(paths.last, '/api/auth/me');
          final kept = await keptOnDevice();
          expect(kept?.accountId, 'synthetic-B');
          expect(kept?.operationId, nextId);
        });
      }

      for (final unclear in [
        http.Response('{"errorCode":"TEMPORARY_FAILURE"}', 503),
        http.Response('not found', 404),
      ]) {
        test(
            'an unclear ${unclear.statusCode} keeps the first receipt and '
            'sends nothing', () async {
          await expectLater(
            closeNext(first: unclear, deleted: http.Response('{}', 200)),
            throwsA(isA<BackendApiRequestException>()),
          );

          expect(paths, isNot(contains('/api/auth/me')));
          expect((await keptOnDevice())?.operationId, receiptId);
        });
      }

      for (final (name, first, operationId) in [
        ('brings a recorded one back', recorded, receiptId),
        ('keeps accepted A after a later missing answer', unknown, receiptId),
      ]) {
        test('a refused closure $name', () async {
          await expectLater(
            closeNext(
                first: first, deleted: http.Response('{"success":false}', 403)),
            throwsA(isA<BackendApiRequestException>()),
          );

          expect(paths.last, '/api/auth/me');
          expect((await keptOnDevice())?.operationId, operationId);
          expect(device.values[AuthCredentialStore.closureReceiptKey],
              contains(operationId));
        });
      }

      test('positive status survives restart and manual missing refresh',
          () async {
        final secure = _MemorySecureStorage();
        final firstStore = AuthCredentialStore(
          web: false,
          secureStorage: secure,
        );
        final receipt = AccountClosureReceipt(
          operationId: receiptId,
          statusToken: receiptToken,
          accountId: 'synthetic-A',
        );
        api.resetCredentialStoreForTesting(store: firstStore);
        api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
        await api.saveAccountClosureReceipt(receipt);
        api.setHttpClient(MockClient((request) async => recorded));
        await api.getAccountClosureStatus(receipt);
        expect((await firstStore.readClosureReceipt()),
            contains('"accepted":true'));

        final restartedStore = AuthCredentialStore(
          web: false,
          secureStorage: secure,
        );
        api.resetCredentialStoreForTesting(store: restartedStore);
        api.setAuthTokenForTesting(null);
        final restored = await api.loadAccountClosureReceipt();
        expect(restored?.accepted, isTrue);
        api.setHttpClient(MockClient((request) async => unknown));
        await expectLater(
          api.getAccountClosureStatus(restored!, allowNotStarted: true),
          throwsA(isA<BackendApiRequestException>()),
        );
        expect((await api.loadAccountClosureReceipt())?.accepted, isTrue);

        final nextStore = AuthCredentialStore(
          web: false,
          secureStorage: secure,
        );
        api.resetCredentialStoreForTesting(store: nextStore);
        api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/status')) return unknown;
          if (request.url.path.endsWith('/prepare')) {
            return preparedReceipt(operationId: nextId, statusToken: 'b' * 64);
          }
          return http.Response('{"success":false}', 403);
        }));
        await expectLater(
          api.deleteMyAccount(),
          throwsA(isA<BackendApiRequestException>()),
        );
        await nextStore.readClosureReceipt();
        api.resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: false, secureStorage: secure),
        );
        api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
        final restoredA = await api.loadAccountClosureReceipt();
        expect(restoredA?.operationId, receiptId);
        expect(restoredA?.accepted, isTrue);
      });

      test('a missing answer releases an unanswered predecessor', () async {
        final lateDelete = Completer<http.Response>();
        final secure = _MemorySecureStorage();
        final firstStore = AuthCredentialStore(
          web: false,
          secureStorage: secure,
        );
        api.resetCredentialStoreForTesting(store: firstStore);
        addTearDown(() {
          if (!lateDelete.isCompleted) {
            lateDelete.complete(
              http.Response('{"errorCode":"DELETE_REFUSED"}', 403),
            );
          }
        });
        api.closureDeleteTimeoutForTesting = const Duration(milliseconds: 5);
        api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.endsWith('/prepare')) return preparedReceipt();
          return lateDelete.future;
        }));
        await expectLater(
          api.deleteMyAccount(),
          throwsA(isA<TimeoutException>()),
        );

        await firstStore.readClosureReceipt();
        final restartedStore = AuthCredentialStore(
          web: false,
          secureStorage: secure,
        );
        api.resetCredentialStoreForTesting(store: restartedStore);
        api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
        paths = <String>[];
        api.setHttpClient(MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path.endsWith('/status')) return unknown;
          if (request.url.path.endsWith('/prepare')) {
            return preparedReceipt(operationId: nextId, statusToken: 'b' * 64);
          }
          return http.Response('{"success":false}', 403);
        }));
        await expectLater(
          api.deleteMyAccount(),
          throwsA(isA<BackendApiRequestException>()),
        );

        expect(paths, contains('/api/auth/me'));
        await restartedStore.readClosureReceipt();
        api.resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: false, secureStorage: secure),
        );
        api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
        expect(await keptOnDevice(), isNull,
            reason: 'A never received an accepted DELETE answer');
      });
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

    test('a closure the server never got is let go only on an explicit check',
        () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        if (request.url.path.endsWith('/api/auth/me')) {
          throw TimeoutException('lost before the server received DELETE');
        }
        return http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
      }));
      await expectLater(
          api.deleteMyAccount(), throwsA(isA<TimeoutException>()));
      final receipt = (await api.loadAccountClosureReceipt())!;
      await api.clearAuth();
      final again = _jwtFor('synthetic-A');

      await expectLater(
        api.getAccountClosureStatus(receipt),
        throwsA(isA<BackendApiRequestException>()),
      );
      expect(await api.loadAccountClosureReceipt(), isNotNull,
          reason: 'the slow DELETE can still be on its way');
      await expectLater(api.setAuthToken(again), throwsStateError);

      await expectLater(
        api.getAccountClosureStatus(receipt, allowNotStarted: true),
        throwsA(isA<AccountClosureNotStartedException>()),
      );
      expect(await api.loadAccountClosureReceipt(), isNull);
      await api.setAuthToken(again);
      expect(api.getAuthToken(), again);
    });

    test('an explicit check keeps the receipt on every other answer', () async {
      api.setAuthTokenForTesting(_jwtFor('synthetic-A'));
      late http.Response status;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) return preparedReceipt();
        if (request.url.path.endsWith('/api/auth/me')) {
          throw TimeoutException('lost response');
        }
        return status;
      }));
      await expectLater(
          api.deleteMyAccount(), throwsA(isA<TimeoutException>()));
      final receipt = (await api.loadAccountClosureReceipt())!;

      for (final unclear in [
        http.Response('not found', 404),
        http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 503),
        http.Response('{}', 401),
      ]) {
        status = unclear;
        await expectLater(
          api.getAccountClosureStatus(receipt, allowNotStarted: true),
          throwsA(isA<BackendApiRequestException>()),
        );
        expect((await api.loadAccountClosureReceipt())?.operationId, receiptId);
      }

      status = http.Response(
          '{"data":{"state":"received","lawfulRetention":false}}', 200);
      final read =
          await api.getAccountClosureStatus(receipt, allowNotStarted: true);
      expect(read.state, AccountClosureState.received);
      expect((await api.loadAccountClosureReceipt())?.operationId, receiptId);
    });

    test('a late refusal stays bound to B and leaves the slot ready for C',
        () async {
      final older = AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000011',
        statusToken: 'b' * 64,
        accountId: 'synthetic-A',
      );
      final bReceipt = AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000012',
        statusToken: 'c' * 64,
        accountId: 'synthetic-B',
      );
      final cReceipt = AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000013',
        statusToken: 'd' * 64,
        accountId: 'synthetic-C',
      );
      final store = _CountingWebReceiptStore();
      api.resetCredentialStoreForTesting(store: store);
      api.setAuthTokenForTesting(null);
      await api.saveAccountClosureReceipt(older);
      final lateBDelete = Completer<http.Response>();
      addTearDown(() {
        if (!lateBDelete.isCompleted) {
          lateBDelete.complete(http.Response('{"error":"late refusal"}', 403));
        }
      });
      api.closureDeleteTimeoutForTesting = const Duration(milliseconds: 5);
      var aStatusReads = 0;
      var deleteCount = 0;
      api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/status')) {
          final requested =
              (jsonDecode(request.body) as Map<String, dynamic>)['operationId'];
          if (requested == older.operationId) {
            aStatusReads++;
            return aStatusReads == 1
                ? http.Response(
                    '{"data":{"state":"processing","lawfulRetention":false}}',
                    200,
                  )
                : http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
          }
          return http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
        }
        if (request.url.path.endsWith('/prepare')) {
          final prepared = deleteCount == 0 ? bReceipt : cReceipt;
          return preparedReceipt(
            operationId: prepared.operationId,
            statusToken: prepared.statusToken,
          );
        }
        deleteCount++;
        if (deleteCount == 1) return lateBDelete.future;
        return http.Response('{"success":true}', 200);
      }));

      AccountClosureReceipt? captured;
      AccountClosureReceipt? replaced;
      await expectLater(
        api.deleteMyAccount(onReceipt: (receipt, predecessor) {
          captured = receipt;
          replaced = predecessor;
        }),
        throwsA(isA<TimeoutException>()),
      );
      expect(captured?.operationId, bReceipt.operationId);
      expect(replaced?.operationId, older.operationId);

      lateBDelete.complete(http.Response('{"error":"refused"}', 403));
      await store.settlementStarted.future.timeout(const Duration(seconds: 1));
      await store.settlementFinished.future.timeout(const Duration(seconds: 1));
      expect((await store.readClosureReceipt()),
          older.copyWith(accepted: true).encode());
      expect(store.discardCalls, 1,
          reason: 'the DELETE response settles B exactly once');

      await expectLater(
        api.getAccountClosureStatus(
          bReceipt,
          allowNotStarted: true,
          replacedReceipt: older,
        ),
        throwsA(isA<AccountClosureNotStartedException>()),
      );
      expect((await store.readClosureReceipt()),
          older.copyWith(accepted: true).encode(),
          reason: 'checking B never adopts or discards A');
      expect(store.discardCalls, 1);

      api.setAuthTokenForTesting(_jwtFor('synthetic-C'));
      await api.deleteMyAccount();
      expect(deleteCount, 2,
          reason: 'C reaches its first DELETE although A is missing');
      expect(await store.readClosureReceipt(), contains(cReceipt.operationId));
      expect(store.discardCalls, 1,
          reason: 'A was once recorded at the server: C takes its place, '
              'nothing throws it away');
    });

    test('C starts its first DELETE while a replaced B DELETE is unresolved',
        () async {
      final bReceipt = AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000032',
        statusToken: 'f' * 64,
        accountId: 'synthetic-B',
      );
      final cReceipt = AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000033',
        statusToken: '1' * 64,
        accountId: 'synthetic-C',
      );
      final store = _CountingWebReceiptStore();
      api.resetCredentialStoreForTesting(store: store);
      final lateBDelete = Completer<http.Response>();
      var deleteDispatched = false;
      var cCheckedB = false;
      addTearDown(() async {
        if (!lateBDelete.isCompleted) {
          lateBDelete.complete(
            http.Response('{"error":"late refusal"}', 403),
          );
        }
        if (deleteDispatched) {
          await store.waitForSettlement(cCheckedB ? 2 : 1);
        }
      });
      api.closureDeleteTimeoutForTesting = const Duration(milliseconds: 5);
      var deleteCount = 0;
      final statusOperationIds = <String>[];
      api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/status')) {
          final requested =
              (jsonDecode(request.body) as Map<String, dynamic>)['operationId'];
          statusOperationIds.add(requested as String);
          if (requested == bReceipt.operationId) {
            cCheckedB = true;
          }
          return http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
        }
        if (request.url.path.endsWith('/prepare')) {
          final prepared = deleteCount == 0 ? bReceipt : cReceipt;
          return preparedReceipt(
            operationId: prepared.operationId,
            statusToken: prepared.statusToken,
          );
        }
        deleteCount++;
        deleteDispatched = true;
        if (deleteCount == 1) return lateBDelete.future;
        return http.Response('{"success":true}', 200);
      }));

      AccountClosureReceipt? captured;
      AccountClosureReceipt? replaced;
      await expectLater(
        api.deleteMyAccount(onReceipt: (receipt, previous) {
          captured = receipt;
          replaced = previous;
        }),
        throwsA(isA<TimeoutException>()),
      );
      expect(captured?.operationId, bReceipt.operationId);
      expect(replaced, isNull,
          reason: 'this case has no older unresolved receipt in the slot');
      api.setAuthTokenForTesting(_jwtFor('synthetic-C'));
      await api.deleteMyAccount();

      expect(deleteCount, 2,
          reason: 'C can replace B after B is confirmed not found');
      expect(statusOperationIds, [bReceipt.operationId],
          reason: 'C confirms B is absent before it starts a new closure');
      expect(await store.readClosureReceipt(), contains(cReceipt.operationId));
      lateBDelete.complete(http.Response('{"error":"late refusal"}', 403));
      await store.waitForSettlement(2);
      expect(await store.readClosureReceipt(), contains(cReceipt.operationId),
          reason: 'the late B response cannot remove C receipt');
      expect(store.discardCalls, 2);
    });

    test('a late success restores only an empty receipt slot', () async {
      final operation = AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000021',
        statusToken: 'd' * 64,
        accountId: 'synthetic-B',
      );
      final store = _CountingWebReceiptStore();
      api.resetCredentialStoreForTesting(store: store);
      final lateDelete = Completer<http.Response>();
      final heldStatus = Completer<http.Response>();
      final statusStarted = Completer<void>();
      final nextReceipt = AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000022',
        statusToken: 'e' * 64,
        accountId: 'synthetic-C',
      );
      addTearDown(() {
        if (!lateDelete.isCompleted) {
          lateDelete.complete(http.Response('{"success":true}', 200));
        }
        if (!heldStatus.isCompleted) {
          heldStatus.complete(
              http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404));
        }
      });
      api.closureDeleteTimeoutForTesting = const Duration(milliseconds: 5);
      var statusReads = 0;
      var deleteCount = 0;
      var prepared = operation;
      api.setAuthTokenForTesting(_jwtFor('synthetic-B'));
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/prepare')) {
          return preparedReceipt(
            operationId: prepared.operationId,
            statusToken: prepared.statusToken,
          );
        }
        if (request.method == 'DELETE') {
          deleteCount++;
          return deleteCount == 1
              ? lateDelete.future
              : http.Response('{"success":false}', 403);
        }
        statusReads++;
        if (statusReads == 1) {
          statusStarted.complete();
          return heldStatus.future;
        }
        // Every later read says missing: the server's answer must not be what
        // keeps A's accepted receipt.
        return http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
      }));

      await expectLater(
          api.deleteMyAccount(), throwsA(isA<TimeoutException>()));
      final pendingReceipt = (await api.loadAccountClosureReceipt())!;
      final olderRead = expectLater(
        api.getAccountClosureStatus(pendingReceipt, allowNotStarted: true),
        throwsA(isA<BackendApiRequestException>()),
      );
      await statusStarted.future.timeout(const Duration(seconds: 1));

      lateDelete.complete(http.Response('{"success":true}', 200));
      await store.restorationStarted.future.timeout(const Duration(seconds: 1));
      await store.restorationFinished.future
          .timeout(const Duration(seconds: 1));
      heldStatus
          .complete(http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404));
      await olderRead;
      expect((await api.loadAccountClosureReceipt())?.operationId,
          operation.operationId);
      expect(store.discardCalls, 0,
          reason: 'not-found cannot discard a receipt after DELETE acceptance');

      prepared = nextReceipt;
      api.setAuthTokenForTesting(_jwtFor('synthetic-C'));
      await expectLater(
        api.deleteMyAccount(),
        throwsA(isA<BackendApiRequestException>()),
      );
      expect(deleteCount, 2,
          reason: 'B sends DELETE on the first attempt after A is accepted');
      // Another account's receipt is shown to nobody else: read it signed out.
      api.setAuthTokenForTesting(null);
      final restoredA = await api.loadAccountClosureReceipt();
      expect(restoredA?.sameStatusCapability(operation), isTrue);
      expect(restoredA?.accepted, isTrue,
          reason: 'B refusal restores A with its acceptance');
      await expectLater(
        api.getAccountClosureStatus(restoredA!, allowNotStarted: true),
        throwsA(isA<BackendApiRequestException>()),
      );
      expect((await api.loadAccountClosureReceipt())?.accepted, isTrue);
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
        // The clean-up of the receipt is queued behind the answer.
        await pumpEventQueue();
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
