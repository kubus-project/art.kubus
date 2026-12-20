import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/email_preferences.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/held_session_credential_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  test('late account A email write cannot change account B provider state',
      () async {
    final api = BackendApiService();
    final tokenA = AccountSessionFixture.jwt(accountId: 'account-a');
    final tokenB = AccountSessionFixture.jwt(accountId: 'account-b');
    final oldWriteStarted = Completer<void>();
    final oldWriteResponse = Completer<http.Response>();
    http.Response payload(EmailPreferences preferences) => http.Response(
          jsonEncode(<String, dynamic>{
            'emailPreferences': preferences.toJson(),
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );

    api.setAuthTokenForTesting(tokenA);
    api.setHttpClient(MockClient((request) async {
      final authorization = request.headers['authorization'];
      if (request.method == 'GET') {
        return payload(
          authorization == 'Bearer $tokenB'
              ? EmailPreferences.defaults().copyWith(
                  marketingProductUpdates: true,
                )
              : EmailPreferences.defaults(),
        );
      }
      if (request.method == 'PATCH' && authorization == 'Bearer $tokenA') {
        oldWriteStarted.complete();
        return oldWriteResponse.future;
      }
      return payload(EmailPreferences.defaults());
    }));
    addTearDown(() => api.setAuthTokenForTesting(null));
    final provider = EmailPreferencesProvider(backendApi: api);
    addTearDown(provider.dispose);

    provider.bindSession(
      hasSession: true,
      accountKey: 'account-a',
    );
    await provider.initialize();
    expect(provider.preferences.marketingNewsletter, isFalse);

    final lateWrite = provider.updatePreferences(
      provider.preferences.copyWith(marketingNewsletter: true),
    );
    await oldWriteStarted.future;
    expect(provider.isUpdating, isTrue);

    api.setAuthTokenForTesting(tokenB);
    provider.bindSession(
      hasSession: true,
      accountKey: 'account-b',
    );
    expect(provider.preferences.marketingProductUpdates, isFalse);
    expect(provider.initialized, isFalse);
    expect(provider.isUpdating, isFalse);
    expect(provider.lastErrorMessage, isNull);

    await provider.initialize();
    expect(provider.preferences.marketingProductUpdates, isTrue);
    expect(provider.initialized, isTrue);
    oldWriteResponse.complete(
      payload(
        EmailPreferences.defaults().copyWith(marketingNewsletter: true),
      ),
    );

    expect(await lateWrite, isFalse);
    expect(provider.preferences.marketingProductUpdates, isTrue);
    expect(provider.preferences.marketingNewsletter, isFalse);
    expect(provider.initialized, isTrue);
    expect(provider.isUpdating, isFalse);
    expect(provider.lastErrorMessage, isNull);
  });

  test('same-account token refresh keeps initialized email preferences',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final api = BackendApiService();
    final token = AccountSessionFixture.jwt(
      accountId: 'account-a',
      email: 'before@example.test',
    );
    final refreshedToken = AccountSessionFixture.jwt(
      accountId: 'account-a',
      email: 'after@example.test',
    );
    var reads = 0;
    http.Response payload(EmailPreferences preferences) => http.Response(
          jsonEncode(<String, dynamic>{
            'emailPreferences': preferences.toJson(),
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );

    api.setAuthTokenForTesting(token);
    api.setHttpClient(MockClient((request) async {
      reads += 1;
      return payload(
        EmailPreferences.defaults().copyWith(marketingProductUpdates: true),
      );
    }));
    addTearDown(() => api.setAuthTokenForTesting(null));
    final provider = EmailPreferencesProvider(backendApi: api);
    addTearDown(provider.dispose);

    provider.bindSession(hasSession: true, accountKey: 'account-a');
    await provider.initialize();
    expect(provider.preferences.marketingProductUpdates, isTrue);
    expect(provider.initialized, isTrue);
    expect(provider.canManage, isTrue);

    final priorEpoch = api.authSessionEpoch;
    await api.setAuthToken(refreshedToken);
    expect(api.authSessionEpoch, greaterThan(priorEpoch));
    provider.bindSession(hasSession: true, accountKey: 'account-a');

    expect(provider.preferences.marketingProductUpdates, isTrue);
    expect(provider.initialized, isTrue);
    expect(provider.isUpdating, isFalse);
    expect(provider.canManage, isTrue);
    expect(reads, 1, reason: 'the same account is not reloaded');

    provider.bindSession(hasSession: false, accountKey: 'account-a');
    expect(provider.preferences, EmailPreferences.defaults());
    expect(provider.initialized, isFalse);
    expect(provider.canManage, isFalse);
  });

  test('same-account token refresh lets an in-flight write finish', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final api = BackendApiService();
    final token = AccountSessionFixture.jwt(
      accountId: 'account-a',
      email: 'before@example.test',
    );
    final refreshedToken = AccountSessionFixture.jwt(
      accountId: 'account-a',
      email: 'after@example.test',
    );
    final writeStarted = Completer<void>();
    final writeResponse = Completer<http.Response>();
    http.Response payload(EmailPreferences preferences) => http.Response(
          jsonEncode(<String, dynamic>{
            'emailPreferences': preferences.toJson(),
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );

    api.setAuthTokenForTesting(token);
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'PATCH') {
        writeStarted.complete();
        return writeResponse.future;
      }
      return payload(EmailPreferences.defaults());
    }));
    addTearDown(() => api.setAuthTokenForTesting(null));
    final provider = EmailPreferencesProvider(backendApi: api);
    addTearDown(provider.dispose);

    provider.bindSession(hasSession: true, accountKey: 'account-a');
    await provider.initialize();
    final next = provider.preferences.copyWith(marketingNewsletter: true);
    final write = provider.updatePreferences(next);
    await writeStarted.future;

    final priorEpoch = api.authSessionEpoch;
    await api.setAuthToken(refreshedToken);
    expect(api.authSessionEpoch, greaterThan(priorEpoch));
    provider.bindSession(hasSession: true, accountKey: 'account-a');
    expect(provider.canManage, isTrue);
    expect(provider.isUpdating, isTrue);

    writeResponse.complete(payload(next));
    expect(await write, isTrue);
    expect(provider.preferences.marketingNewsletter, isTrue);
    expect(provider.initialized, isTrue);
    expect(provider.isUpdating, isFalse);
  });

  test(
      'email preferences require a successful read and can retry after failure',
      () async {
    final api = BackendApiService();
    final token = AccountSessionFixture.jwt(accountId: 'account-a');
    final readStarted = Completer<void>();
    final firstRead = Completer<http.Response>();
    var reads = 0;
    var writes = 0;
    final serverPreferences = EmailPreferences.defaults().copyWith(
      marketingProductUpdates: true,
      activityArt: false,
    );
    http.Response payload(EmailPreferences preferences) => http.Response(
          jsonEncode(<String, dynamic>{
            'emailPreferences': preferences.toJson(),
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );

    api.setAuthTokenForTesting(token);
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET') {
        reads += 1;
        if (reads == 1) {
          readStarted.complete();
          return firstRead.future;
        }
        return payload(serverPreferences);
      }
      if (request.method == 'PATCH') {
        writes += 1;
        return payload(serverPreferences);
      }
      return http.Response('not found', 404);
    }));
    addTearDown(() => api.setAuthTokenForTesting(null));
    final provider = EmailPreferencesProvider(backendApi: api);
    addTearDown(provider.dispose);

    provider.bindSession(hasSession: true, accountKey: 'account-a');
    final pendingRead = provider.initialize();
    await readStarted.future;
    expect(provider.canEdit, isFalse);
    expect(
      await provider.updatePreferences(
        EmailPreferences.defaults().copyWith(marketingNewsletter: true),
      ),
      isFalse,
    );
    expect(writes, 0);

    firstRead.complete(http.Response('unavailable', 503));
    await pendingRead;
    expect(provider.lastErrorMessage, isNotNull);
    expect(provider.canEdit, isFalse);
    expect(
      await provider.updatePreferences(
        EmailPreferences.defaults().copyWith(marketingNewsletter: true),
      ),
      isFalse,
    );
    expect(writes, 0);

    await provider.initialize();
    expect(reads, 2);
    expect(provider.canEdit, isTrue);
    expect(provider.preferences.marketingProductUpdates, isTrue);
    expect(provider.preferences.activityArt, isFalse);
    final saved = await provider.updatePreferences(
      serverPreferences.copyWith(marketingNewsletter: true),
    );
    expect(saved, isTrue);
    expect(writes, 1);
  });

  test('email preferences take no change once another sign-in starts',
      () async {
    final api = BackendApiService();
    final tokenB = AccountSessionFixture.jwt(accountId: 'account-b');
    final store = HeldSessionCredentialStore(tokenB);
    api.resetCredentialStoreForTesting(store: store);
    addTearDown(api.resetCredentialStoreForTesting);
    api.setAuthTokenForTesting(
      AccountSessionFixture.jwt(accountId: 'account-a'),
    );
    addTearDown(() => api.setAuthTokenForTesting(null));
    var writes = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.method != 'GET') writes += 1;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'emailPreferences': EmailPreferences.defaults().toJson(),
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));
    final provider = EmailPreferencesProvider(backendApi: api);
    addTearDown(provider.dispose);
    provider.bindSession(hasSession: true, accountKey: 'account-a');
    await provider.initialize();
    expect(provider.canEdit, isTrue);

    final commit = api.setAuthToken(tokenB).then((_) {}, onError: (_) {});
    final editable = provider.canEdit;
    final changed = await provider.updatePreferences(
      EmailPreferences.defaults().copyWith(marketingNewsletter: true),
    );
    store.release.complete();
    await commit;

    expect(editable, isFalse);
    expect(changed, isFalse);
    expect(writes, 0);
  });

  test('an answer without email preferences never stands in for them',
      () async {
    final api = BackendApiService();
    final stored = EmailPreferences.defaults().copyWith(
      marketingNewsletter: true,
      activityArt: false,
    );
    var readBody = <String, dynamic>{};
    var writes = 0;
    http.Response ok(Map<String, dynamic> body) => http.Response(
          jsonEncode(body),
          200,
          headers: const {'content-type': 'application/json'},
        );
    api.setAuthTokenForTesting(
      AccountSessionFixture.jwt(accountId: 'account-a'),
    );
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET') return ok(readBody);
      writes += 1;
      return ok(<String, dynamic>{'success': true});
    }));
    addTearDown(() => api.setAuthTokenForTesting(null));
    final provider = EmailPreferencesProvider(backendApi: api);
    addTearDown(provider.dispose);
    provider.bindSession(hasSession: true, accountKey: 'account-a');

    for (final body in <Map<String, dynamic>>[
      <String, dynamic>{},
      <String, dynamic>{'success': true, 'data': <String, dynamic>{}},
      <String, dynamic>{'emailPreferences': null},
    ]) {
      readBody = body;
      await provider.initialize();
      expect(provider.initialized, isFalse, reason: '$body');
      expect(provider.canEdit, isFalse, reason: '$body');
      expect(provider.lastErrorMessage, isNotNull, reason: '$body');
      expect(await provider.updatePreferences(stored), isFalse);
    }
    expect(writes, 0);

    readBody = <String, dynamic>{'emailPreferences': stored.toJson()};
    await provider.initialize();
    expect(provider.canEdit, isTrue);
    final next = stored.copyWith(marketingProductUpdates: true);
    expect(await provider.updatePreferences(next), isTrue);
    expect(writes, 1);
    expect(provider.preferences.toJson(), next.toJson());
  });

  test('forced email read does not cross an in-flight preference write',
      () async {
    final api = BackendApiService();
    final token = AccountSessionFixture.jwt(accountId: 'account-a');
    final writeStarted = Completer<void>();
    final writeResponse = Completer<http.Response>();
    var reads = 0;
    http.Response payload(EmailPreferences preferences) => http.Response(
          jsonEncode(<String, dynamic>{
            'emailPreferences': preferences.toJson(),
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );

    api.setAuthTokenForTesting(token);
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET') {
        reads += 1;
        return payload(EmailPreferences.defaults());
      }
      writeStarted.complete();
      return writeResponse.future;
    }));
    addTearDown(() => api.setAuthTokenForTesting(null));
    final provider = EmailPreferencesProvider(backendApi: api);
    addTearDown(provider.dispose);

    provider.bindSession(hasSession: true, accountKey: 'account-a');
    await provider.initialize();
    final savedPreferences = EmailPreferences.defaults().copyWith(
      marketingNewsletter: true,
    );
    final write = provider.updatePreferences(savedPreferences);
    await writeStarted.future;

    await provider.initialize(forceRefresh: true);
    expect(reads, 1, reason: 'a forced read cannot overlap a write');
    writeResponse.complete(payload(savedPreferences));
    expect(await write, isTrue);
    expect(provider.preferences.marketingNewsletter, isTrue);
    expect(provider.initialized, isTrue);
    expect(provider.isUpdating, isFalse);
  });
}
