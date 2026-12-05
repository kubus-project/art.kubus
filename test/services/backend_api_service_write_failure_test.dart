import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/telemetry/kubus_client_context.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

String? _headerValue(http.Request request, String name) {
  final normalized = name.toLowerCase();
  for (final entry in request.headers.entries) {
    if (entry.key.toLowerCase() == normalized) return entry.value;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // The MockClients below assert on every request; fire-and-forget HTTP
    // failure reports (triggered by the intentional 503s) must not race them.
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    BackendApiService().resetCredentialStoreForTesting();
    await OptionalAnalyticsConsent.instance.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{
      OptionalAnalyticsConsent.prefsKey:
          '{"v":2,"granted":true,"revision":"campaign-fixture"}'
    });
    await OptionalAnalyticsConsent.instance.refresh();
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
    KubusClientContext.instance.setEnabled(true);
    KubusClientContext.instance.update(
      sessionId: 'session-1',
      screenName: 'Community',
      screenRoute: '/community',
      flowStage: 'submit',
    );
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    KubusClientContext.instance.setEnabled(false);
  });

  test('a read-only API error is surfaced after one primary write request',
      () async {
    final requestHosts = <String>[];
    final primaryHost = Uri.parse(AppConfig.baseApiUrl).host;

    BackendApiService().setHttpClient(MockClient((request) async {
      requestHosts.add(request.url.host);
      expect(request.url.path, '/api/community/posts');
      expect(request.method, 'POST');
      expect(_headerValue(request, 'Authorization'), 'Bearer $_validAuthToken');
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': false,
          'error': 'API is not writable',
          'code': 'NODE_NOT_WRITABLE',
          // A server hint cannot choose where the bearer token is sent.
          'preferredWriteBaseUrl': 'https://other.example.test',
          'nodeApiBaseUrl': 'https://other.example.test',
        }),
        503,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    await expectLater(
      BackendApiService().createCommunityPost(content: 'hello kubus'),
      throwsA(
        isA<BackendApiRequestException>()
            .having((error) => error.statusCode, 'statusCode', 503)
            .having(
                (error) => error.body, 'body', contains('NODE_NOT_WRITABLE')),
      ),
    );
    expect(requestHosts, <String>[primaryHost]);
  });
  for (final group in [false, true]) {
    test('creation group=$group retains a long rate limit without retry',
        () async {
      var attempts = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        attempts++;
        return http.Response('{"error":"rate limited"}', 429,
            headers: {'retry-after': '45'});
      }));
      final operation = group
          ? BackendApiService().createGroupPost('group-1', content: 'draft')
          : BackendApiService().createCommunityPost(content: 'draft');
      await expectLater(
          operation,
          throwsA(isA<BackendApiRequestException>().having(
              (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 45))));
      expect(attempts, 1);
    });
  }
  for (final group in [false, true]) {
    for (final lost in [false, true]) {
      test(
          'creation group=$group connectionLost=$lost never implicitly replays a committed post',
          () async {
        var attempts = 0;
        BackendApiService().setHttpClient(MockClient((request) async {
          if (request.url.path != '/api/community/posts' &&
              !request.url.path.endsWith('/posts')) {
            return http.Response('{"success":true,"data":[]}', 200);
          }
          attempts++;
          expect(jsonDecode(request.body)['idempotencyKey'],
              'stable-submission-key');
          if (lost) {
            throw http.ClientException('connection dropped after commit');
          }
          return http.Response('{"success":false}', 500);
        }));
        final operation = group
            ? BackendApiService().createGroupPost('group-1',
                content: 'committed', idempotencyKey: 'stable-submission-key')
            : BackendApiService().createCommunityPost(
                content: 'committed', idempotencyKey: 'stable-submission-key');
        await expectLater(operation, throwsException);
        expect(attempts, 1);
      });
    }
  }
}
