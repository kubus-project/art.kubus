// Events and exhibitions are public reads that a manager makes as themself.

import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/account_closure.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/programme_session_server.dart';

class _Coordinator implements AuthSessionCoordinator {
  int prompts = 0;

  @override
  bool get isResolving => false;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) {
    prompts++;
    return Future.value(const AuthReauthResult(AuthReauthOutcome.cancelled));
  }

  @override
  Future<AuthReauthResult?> waitForResolution() async => null;

  @override
  void reset() {}
}

/// Holds the write of the next session, so that the switch stays pending.
class _SlowStore extends AuthCredentialStore {
  final gate = Completer<bool>();

  @override
  Future<bool> saveSession(String token, String? refreshToken) => gate.future;
}

/// Another account takes over while the signed read is being prepared.
class _SwitchingStore extends AuthCredentialStore {
  @override
  Future<String?> readClosureReceipt() async {
    BackendApiService().setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'account-b'));
    return null;
  }
}

String _expired(String accountId) {
  final payload = base64Url.encode(utf8.encode(jsonEncode({
    'sub': accountId,
    'exp': DateTime.now()
            .subtract(const Duration(hours: 1))
            .millisecondsSinceEpoch ~/
        1000,
  })));
  return 'e30.${payload.replaceAll('=', '')}.';
}

http.Response _unavailable([String? code]) => http.Response(
    jsonEncode({
      'success': false,
      'error': 'Authentication is temporarily unavailable',
      if (code != null) 'errorCode': code,
    }),
    503);

Future<Object?> _failureOf(Future<Object?> read) async {
  try {
    await read;
  } catch (error) {
    return error;
  }
  return null;
}

var _sequence = 0;

/// Each test its own id: rate limits are remembered per address.
String _nextId() => 'record-${++_sequence}';

typedef _Read = ({
  String name,
  String Function(String id) path,
  Future<Object?> Function(String id) read,
});

final _exact = <_Read>[
  (
    name: 'getEvent',
    path: (id) => '/api/events/$id',
    read: (id) async => (await BackendApiService().getEvent(id))?.title,
  ),
  (
    name: 'getExhibition',
    path: (id) => '/api/exhibitions/$id',
    read: (id) async => (await BackendApiService().getExhibition(id))?.title,
  ),
];

final _relations = <_Read>[
  (
    name: 'listEventExhibitions',
    path: (id) => '/api/events/$id/exhibitions',
    read: (id) async =>
        (await BackendApiService().listEventExhibitions(id)).length,
  ),
  (
    name: 'listExhibitionEvents',
    path: (id) => '/api/exhibitions/$id/events',
    read: (id) async =>
        (await BackendApiService().listExhibitionEvents(id)).length,
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Coordinator coordinator;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    coordinator = _Coordinator();
    BackendApiService().bindAuthCoordinator(coordinator);
  });
  tearDown(() {
    AccountSessionFixture.end();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  for (final read in [..._exact, ..._relations]) {
    test('${read.name}: a guest reads anonymously', () async {
      final server = ProgrammeSessionServer(status: 'published')..install();
      final id = _nextId();
      await read.read(id);
      expect(server.readers(read.path(id)), [null]);
    });

    test('${read.name}: a signed-in reader sends the session', () async {
      final server = ProgrammeSessionServer()..install();
      AccountSessionFixture.start(accountId: programmeOwner);
      final id = _nextId();
      expect(await read.read(id), anyOf('Quiet currents', 1));
      expect(server.readers(read.path(id)), [programmeOwner]);
    });

    for (final status in const [401, 403]) {
      test('${read.name}: a session refused with $status reads as a guest',
          () async {
        final server =
            ProgrammeSessionServer(status: 'published', refuses: status)
              ..install();
        AccountSessionFixture.start(accountId: programmeOwner);
        final id = _nextId();
        expect(await read.read(id), anyOf('Quiet currents', 0));
        expect(server.readers(read.path(id)), [programmeOwner, null]);
        expect(coordinator.prompts, 0);
      });
    }

    test('${read.name}: a pending account closure reads as a guest', () async {
      final server = ProgrammeSessionServer(status: 'published')..install();
      AccountSessionFixture.start(accountId: programmeOwner);
      await BackendApiService().saveAccountClosureReceipt(AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000001',
        statusToken: 'a' * 64,
        accountId: programmeOwner,
      ));
      addTearDown(() async {
        BackendApiService().resetCredentialStoreForTesting();
      });
      final id = _nextId();
      expect(await read.read(id), anyOf('Quiet currents', 0));
      expect(server.readers(read.path(id)), [null]);
    });
  }

  for (final read in _exact) {
    test('${read.name}: a refused session never turns a draft into a 404',
        () async {
      ProgrammeSessionServer(refuses: 401).install();
      AccountSessionFixture.start(accountId: programmeOwner);
      Object? failure;
      try {
        await read.read(_nextId());
      } catch (error) {
        failure = error;
      }
      expect(failure, isNotNull);
      expect(isEntityNotFoundError(failure!), isFalse);
      expect(coordinator.prompts, 0);
    });

    test('${read.name}: an outage is not asked again as a guest', () async {
      final server = ProgrammeSessionServer(failsFor: (_) => true)..install();
      AccountSessionFixture.start(accountId: programmeOwner);
      final id = _nextId();
      try {
        await read.read(id);
      } catch (_) {}
      expect(server.readers(read.path(id)), isNot(contains(null)));
    });
  }

  for (final read in [..._exact, ..._relations]) {
    test('${read.name}: no session is sent while a switch is pending',
        () async {
      final server = ProgrammeSessionServer(status: 'published')..install();
      AccountSessionFixture.start(accountId: programmeOwner);
      final store = _SlowStore();
      BackendApiService().resetCredentialStoreForTesting(store: store);
      final commit = BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'account-b'));
      addTearDown(() async {
        if (!store.gate.isCompleted) store.gate.complete(true);
        await commit;
        BackendApiService().resetCredentialStoreForTesting();
      });
      // The first person's session ends before the next one is stored.
      await pumpEventQueue();
      expect(BackendApiService().hasPendingAccountSwitch, isTrue);
      final id = _nextId();
      await read.read(id);
      expect(server.readers(read.path(id)), [null]);
    });

    test('${read.name}: a session changed under the read reads as a guest',
        () async {
      final server = ProgrammeSessionServer(status: 'published')..install();
      AccountSessionFixture.start(accountId: programmeOwner);
      BackendApiService()
          .resetCredentialStoreForTesting(store: _SwitchingStore());
      addTearDown(BackendApiService().resetCredentialStoreForTesting);
      final id = _nextId();
      expect(await read.read(id), anyOf('Quiet currents', 0));
      expect(server.readers(read.path(id)), [null]);
    });

    test('${read.name}: AUTH_UNAVAILABLE is read once as a guest', () async {
      final server = ProgrammeSessionServer(status: 'published')
        ..extra = (request, reader) =>
            reader == null ? null : _unavailable('AUTH_UNAVAILABLE');
      server.install();
      AccountSessionFixture.start(accountId: programmeOwner);
      final id = _nextId();
      expect(await read.read(id), anyOf('Quiet currents', 0));
      expect(server.readers(read.path(id)), [programmeOwner, null]);
      expect(coordinator.prompts, 0);
    });

    test('${read.name}: any other 503 is not asked again as a guest', () async {
      final server = ProgrammeSessionServer(status: 'published')
        ..extra = (request, reader) => _unavailable();
      server.install();
      AccountSessionFixture.start(accountId: programmeOwner);
      final id = _nextId();
      await _failureOf(read.read(id));
      expect(server.readers(read.path(id)), isNot(contains(null)));
    });
  }

  for (final read in _exact) {
    test('${read.name}: AUTH_UNAVAILABLE never turns a draft into a 404',
        () async {
      (ProgrammeSessionServer()
            ..extra = (request, reader) =>
                reader == null ? null : _unavailable('AUTH_UNAVAILABLE'))
          .install();
      AccountSessionFixture.start(accountId: programmeOwner);
      final failure = await _failureOf(read.read(_nextId()));
      expect(failure, isNotNull);
      expect(isEntityNotFoundError(failure!), isFalse);
    });

    test('${read.name}: a 404 for an expired token is a load failure',
        () async {
      (ProgrammeSessionServer()
            ..extra = (request, reader) => http.Response('{}', 404))
          .install();
      BackendApiService().setAuthTokenForTesting(_expired(programmeOwner));
      final failure = await _failureOf(read.read(_nextId()));
      expect(failure, isNotNull);
      expect(isEntityNotFoundError(failure!), isFalse);
    });

    test(
        '${read.name}: a 404 for a token renewed on the way is a missing record',
        () async {
      (ProgrammeSessionServer()
            ..extra = (request, reader) {
              BackendApiService().setAuthTokenForTesting(
                  AccountSessionFixture.jwt(accountId: programmeOwner));
              return http.Response('{}', 404);
            })
          .install();
      BackendApiService().setAuthTokenForTesting(_expired(programmeOwner));
      final failure = await _failureOf(read.read(_nextId()));
      expect(isEntityNotFoundError(failure!), isTrue);
    });

    test('${read.name}: a 404 for a live token is a missing record', () async {
      (ProgrammeSessionServer()
            ..extra = (request, reader) => http.Response('{}', 404))
          .install();
      AccountSessionFixture.start(accountId: programmeOwner);
      final failure = await _failureOf(read.read(_nextId()));
      expect(isEntityNotFoundError(failure!), isTrue);
    });

    test('${read.name}: a closing account is told a draft is missing',
        () async {
      ProgrammeSessionServer().install();
      AccountSessionFixture.start(accountId: programmeOwner);
      await BackendApiService().saveAccountClosureReceipt(AccountClosureReceipt(
        operationId: '00000000-0000-4000-8000-000000000001',
        statusToken: 'a' * 64,
        accountId: programmeOwner,
      ));
      addTearDown(BackendApiService().resetCredentialStoreForTesting);
      final failure = await _failureOf(read.read(_nextId()));
      expect(isEntityNotFoundError(failure!), isTrue);
    });
  }
}
