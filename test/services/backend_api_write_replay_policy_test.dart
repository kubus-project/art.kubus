import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _jsonHeaders = <String, String>{'content-type': 'application/json'};
const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

http.Response _json(Object body, int status) =>
    http.Response(jsonEncode(body), status, headers: _jsonHeaders);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final primaryHost = Uri.parse(AppConfig.baseApiUrl).host;

  setUpAll(() {
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  setUp(() async {
    // A successful login persists the session through the platform store.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PublicFallbackService().resetForTesting();
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
  });

  group('writes stay on the configured API', () {
    late List<String> hosts;

    void oneApi(
        {required FutureOr<http.Response> Function(http.Request) send}) {
      hosts = <String>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        hosts.add(request.url.host);
        return send(request);
      }));
    }

    Future<void> attempt(Future<Object?> Function() write) async {
      try {
        await write();
      } catch (_) {
        // Whether and how the failure is shown is the caller's concern; the
        // assertion is that no second backend received the write.
      }
    }

    final writes = <String, Future<Object?> Function()>{
      'comment': () => BackendApiService()
          .createComment(postId: 'post-1', content: 'once only'),
      'support reply': () =>
          BackendApiService().replyToSupportTicket('ticket-1', 'once'),
      'marker': () => BackendApiService().createArtMarkerRecord(
            <String, dynamic>{
              'title': 'Marker',
              'description': 'd',
              'latitude': 46.05,
              'longitude': 14.5,
              'modelCID': 'QmTestCid',
            },
          ),
    };

    for (final entry in writes.entries) {
      for (final status in [500, 502, 503, 504, 522, 523, 530]) {
        test('a ${entry.key} the primary answers $status for is not resent',
            () async {
          oneApi(send: (_) => _json(<String, Object?>{}, status));
          await attempt(entry.value);
          expect(hosts, <String>[primaryHost]);
        });
      }

      test('a ${entry.key} whose connection drops is not resent', () async {
        oneApi(send: (_) => throw http.ClientException('Connection closed'));
        await attempt(entry.value);
        expect(hosts, <String>[primaryHost]);
      });

      test('a ${entry.key} whose primary times out is not resent', () async {
        oneApi(send: (_) => throw TimeoutException('no answer'));
        await attempt(entry.value);
        expect(hosts, <String>[primaryHost]);
      });

      for (final status in [401, 403, 409]) {
        test('a ${entry.key} answered $status stays on the configured API',
            () async {
          oneApi(
              send: (_) => _json(
                  <String, Object?>{'success': false, 'error': 'no'}, status));
          await attempt(entry.value);
          expect(hosts, <String>[primaryHost]);
        });
      }
    }

    test('an email login 503 surfaces after one request to the configured API',
        () async {
      BackendApiService().setAuthTokenForTesting(null);
      oneApi(send: (_) => _json(<String, Object?>{'success': false}, 503));

      await expectLater(
        BackendApiService().loginWithEmail(
          email: 'person@example.com',
          password: 'Password123',
        ),
        throwsA(isA<BackendApiRequestException>()
            .having((error) => error.statusCode, 'statusCode', 503)),
      );
      expect(hosts, <String>[primaryHost]);
    });

    for (final status in [503, 504]) {
      test('a message attachment upload is not resent after a primary $status',
          () async {
        oneApi(send: (_) => _json(<String, Object?>{}, status));
        await attempt(() => BackendApiService().uploadMessageAttachment(
              'conversation-1',
              <int>[1, 2, 3, 4],
              'image.png',
              'image/png',
            ));
        expect(hosts, <String>[primaryHost]);
      });
    }

    for (final failure in <Object>[
      503,
      504,
      TimeoutException('after commit'),
      http.ClientException('connection reset')
    ]) {
      test('file upload never retries an ambiguous $failure', () async {
        oneApi(send: (_) {
          if (failure is int) return _json(<String, Object?>{}, failure);
          throw failure;
        });
        await attempt(() => BackendApiService().uploadFile(
              fileBytes: <int>[1, 2, 3],
              fileName: 'test.png',
              fileType: 'post-image',
              compress: false,
            ));
        expect(hosts, <String>[primaryHost]);
      });
    }

    test('a wallet login cannot replay a consumed challenge after a 504',
        () async {
      BackendApiService().setAuthTokenForTesting(null);
      oneApi(send: (_) => _json(<String, Object?>{'success': false}, 504));
      await attempt(() => BackendApiService().loginWithWallet(
            walletAddress: 'WalletTest111111111111111111111111111111111',
            signature: 'sig',
            message: 'msg',
          ));
      expect(hosts, <String>[primaryHost]);
    });

    test(
        'Google authorization-code exchange is never replayed after a lost response',
        () async {
      BackendApiService().setAuthTokenForTesting(null);
      oneApi(send: (_) => _json(<String, Object?>{'success': false}, 504));
      await attempt(() => BackendApiService()
          .loginWithGoogle(code: 'one-time-code', origin: 'web'));
      expect(hosts, <String>[primaryHost]);
    });

    test('a read 504 stays on the primary and surfaces the outage', () async {
      oneApi(send: (_) => _json(<String, Object?>{}, 504));
      Object? result;
      try {
        result = await BackendApiService().getArtwork('artwork-1');
      } catch (error) {
        result = error;
      }
      expect(result, isA<Exception>());
      expect(result.toString(), contains('Request failed: 504'));
      expect(hosts, <String>[primaryHost, primaryHost]);
    });
  });
}
