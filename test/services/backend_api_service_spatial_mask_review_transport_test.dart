import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/held_session_credential_store.dart';

/// A bearer for [account]. [nonce] changes the bearer without changing the
/// account, as a token refresh for the same person does.
String _jwt(String account, {String nonce = 'first'}) =>
    'e30.${base64Url.encode(utf8.encode(jsonEncode({
              'id': account,
              'exp': 2100000000,
              'nonce': nonce,
            }))).replaceAll('=', '')}.synthetic';

final Uint8List _jpegBytes = Uint8List.fromList(List<int>.filled(64, 7));

http.Response _jpeg() => http.Response.bytes(_jpegBytes, 200, headers: {
      'content-type': 'image/jpeg',
      'cache-control': 'private, no-store',
    });

void main() {
  // The credential store and preferences use platform channels.
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() {
    // Created inside a test zone: the client it holds needs one.
    api = BackendApiService();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A fresh credential store per test, so one test's pending storage read
    // cannot hold up the next test's requests.
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(_jwt('owner'));
  });

  tearDown(() => api.setAuthTokenForTesting(null));

  group('the decision send', () {
    for (final state in const ['decided', 'applied']) {
      test('a "$state" answer is a sent decision', () async {
        api.setHttpClient(MockClient((request) async => http.Response(
              jsonEncode({
                'success': true,
                'data': {'state': state},
              }),
              200,
              headers: {'content-type': 'application/json'},
            )));
        await api.submitSpatialMaskReview('attempt-1', {'images': {}});
      });
    }

    test('any other answer is refused', () async {
      api.setHttpClient(MockClient((request) async => http.Response(
            jsonEncode({
              'success': true,
              'data': {'state': 'awaiting'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          )));
      await expectLater(
        api.submitSpatialMaskReview('attempt-1', {'images': {}}),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('the review read', () {
    // The bearer goes only to this API's review route. A server error from the
    // primary host must not be repeated on another host with the same bearer,
    // which a 5xx on an ordinary read would do.
    test('a server error is not repeated on another host with the bearer',
        () async {
      final primaryHost = Uri.parse(AppConfig.baseApiUrl).host;
      final hosts = <String>[];
      api.setHttpClient(MockClient((request) async {
        hosts.add(request.url.host);
        if (request.url.host == primaryHost) {
          return http.Response('{"success":false}', 500,
              headers: {'content-type': 'application/json'});
        }
        // A standby that would answer, so a repeated read would succeed.
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'state': 'closed',
              'noticeVersion': 'mask-review-notice/1',
              'images': <Object>[],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }));
      await expectLater(
        api.getSpatialMaskReview('attempt-1'),
        throwsA(isA<BackendApiRequestException>()
            .having((error) => error.statusCode, 'statusCode', 500)),
      );
      expect(hosts, [primaryHost],
          reason: 'the review is read once, from the host the bearer is for');
    });
  });

  group('the image read', () {
    test(
        'a bearer refreshed for the same account during the read still delivers the image',
        () async {
      api.setHttpClient(MockClient((request) async {
        // What the pre-send restore does: the same account, a new bearer.
        api.setAuthTokenForTesting(_jwt('owner', nonce: 'refreshed'));
        return _jpeg();
      }));
      final bytes = await api.getSpatialMaskReviewImage('attempt-1',
          kind: 'thumb', name: 'photo_00000');
      expect(bytes, _jpegBytes);
    });

    test('a different account signed in during the read refuses the image',
        () async {
      api.setHttpClient(MockClient((request) async {
        api.setAuthTokenForTesting(_jwt('someone-else'));
        return _jpeg();
      }));
      await expectLater(
        api.getSpatialMaskReviewImage('attempt-1',
            kind: 'thumb', name: 'photo_00000'),
        throwsA(isA<StateError>()),
      );
    });

    test('a sign-out during the read refuses the image', () async {
      api.setHttpClient(MockClient((request) async {
        api.setAuthTokenForTesting(null);
        return _jpeg();
      }));
      await expectLater(
        api.getSpatialMaskReviewImage('attempt-1',
            kind: 'thumb', name: 'photo_00000'),
        throwsA(isA<StateError>()),
      );
    });

    // The window the test above does not reach: another account's sign-in has
    // started its commit, so its account is the pending one, but the live
    // token is still the owner's until the commit has stored. The owner's read
    // must be refused across that whole window.
    test('another account whose sign-in is still committing refuses the image',
        () async {
      installEmptySecureStorage();
      final store = HeldSessionCredentialStore(_jwt('someone-else'));
      api.resetCredentialStoreForTesting(store: store);
      Future<int>? commit;
      api.setHttpClient(MockClient((request) async {
        commit = api.setAuthToken(_jwt('someone-else'));
        await store.entered.future;
        expect(api.pendingAuthAccountKey, 'someone-else');
        expect(api.getAuthToken(), _jwt('owner'));
        return _jpeg();
      }));
      await expectLater(
        api.getSpatialMaskReviewImage('attempt-1',
            kind: 'thumb', name: 'photo_00000'),
        throwsA(isA<StateError>()),
      );
      store.release.complete();
      await commit;
      expect(api.getAuthToken(), _jwt('someone-else'));
    });

    // Each check below refuses the image on its own, so a response that fails
    // one of them never reaches the screen. Each has its own test.
    Future<Uint8List> readThumb() => api.getSpatialMaskReviewImage('attempt-1',
        kind: 'thumb', name: 'photo_00000');

    test('a body that is not a JPEG is refused', () async {
      api.setHttpClient(MockClient((request) async => http.Response.bytes(
            _jpegBytes,
            200,
            headers: {
              'content-type': 'image/png',
              'cache-control': 'private, no-store',
            },
          )));
      await expectLater(readThumb(), throwsA(isA<FormatException>()));
    });

    // Both words are needed. A response that may be stored by a cache, or that
    // is private but stored anyway, is refused.
    for (final cacheControl in const [
      'no-store',
      'private',
      'public, max-age=60',
    ]) {
      test('a response with cache-control "$cacheControl" is refused',
          () async {
        api.setHttpClient(MockClient((request) async => http.Response.bytes(
              _jpegBytes,
              200,
              headers: {
                'content-type': 'image/jpeg',
                'cache-control': cacheControl,
              },
            )));
        await expectLater(readThumb(), throwsA(isA<FormatException>()));
      });
    }

    test('an empty body is refused', () async {
      api.setHttpClient(MockClient((request) async => http.Response.bytes(
            Uint8List(0),
            200,
            headers: {
              'content-type': 'image/jpeg',
              'cache-control': 'private, no-store',
            },
          )));
      await expectLater(readThumb(), throwsA(isA<FormatException>()));
    });

    // The limit is one MiB: a body of exactly that size is read, and one byte
    // more is refused before it is collected.
    test('a body at the one MiB limit is read', () async {
      api.setHttpClient(MockClient((request) async => http.Response.bytes(
            Uint8List(1024 * 1024),
            200,
            headers: {
              'content-type': 'image/jpeg',
              'cache-control': 'private, no-store',
            },
          )));
      expect((await readThumb()).length, 1024 * 1024);
    });

    test('a body over the one MiB limit is refused', () async {
      api.setHttpClient(MockClient((request) async => http.Response.bytes(
            Uint8List(1024 * 1024 + 1),
            200,
            headers: {
              'content-type': 'image/jpeg',
              'cache-control': 'private, no-store',
            },
          )));
      await expectLater(readThumb(), throwsA(isA<FormatException>()));
    });

    test('an answer other than 200 is refused with its status', () async {
      api.setHttpClient(MockClient((request) async => http.Response(
            '{"success":false}',
            404,
            headers: {'content-type': 'application/json'},
          )));
      await expectLater(
        readThumb(),
        throwsA(isA<BackendApiRequestException>()
            .having((error) => error.statusCode, 'statusCode', 404)),
      );
    });

    test('an image kind other than thumb or original is refused unsent',
        () async {
      var sent = 0;
      api.setHttpClient(MockClient((request) async {
        sent += 1;
        return _jpeg();
      }));
      await expectLater(
        api.getSpatialMaskReviewImage('attempt-1',
            kind: 'crop', name: 'photo_00000'),
        throwsA(isA<ArgumentError>()),
      );
      expect(sent, 0);
    });
  });
}
