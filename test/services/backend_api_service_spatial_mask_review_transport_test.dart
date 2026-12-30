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

/// The digest of the set the decisions and pictures belong to: 64 lowercase
/// hex digits, as the backend writes it.
const _digest =
    'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

/// The address the artist's read gives for a picture: this API's own route for
/// the picture, with the set it belongs to in its `set` query parameter.
const _thumbUrl =
    '/api/spatial/reconstructions/attempt-1/mask-review/images/thumb/photo_00000?set=$_digest';

/// The decisions have their own route. The bare review route only answers the
/// read, so a decision sent there is refused as not found.
const _decisionsPath =
    '/api/spatial/reconstructions/attempt-1/mask-review/decisions';

/// Answers a decision send the way the backend does: only a POST to the
/// decisions route is a decision, and anything else is not found.
http.Response _decisionAnswer(http.Request request, Map<String, Object?> data) {
  if (request.method != 'POST' || request.url.path != _decisionsPath) {
    return http.Response('{"success":false,"code":"NOT_FOUND"}', 404,
        headers: {'content-type': 'application/json'});
  }
  return http.Response(jsonEncode({'success': true, 'data': data}), 200,
      headers: {'content-type': 'application/json'});
}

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
        api.setHttpClient(MockClient(
            (request) async => _decisionAnswer(request, {'state': state})));
        await api.submitSpatialMaskReview(
            'attempt-1', {'manifestSha256': _digest, 'images': {}});
      });
    }

    // The route and the verb are the contract (mask-review/decisions, POST). A
    // send to the bare review route, or with another verb, is not a decision.
    test('the decision is a POST to the decisions route, with its set digest',
        () async {
      final sent = <http.Request>[];
      api.setHttpClient(MockClient((request) async {
        sent.add(request);
        return _decisionAnswer(request, {'state': 'decided'});
      }));
      await api.submitSpatialMaskReview(
          'attempt-1', {'manifestSha256': _digest, 'images': {}});
      expect(sent, hasLength(1));
      expect(sent.single.method, 'POST');
      expect(sent.single.url.path, _decisionsPath);
      expect(jsonDecode(sent.single.body)['manifestSha256'], _digest,
          reason: 'the body names the set the decisions were made on');
    });

    test('any other answer is refused', () async {
      api.setHttpClient(MockClient(
          (request) async => _decisionAnswer(request, {'state': 'awaiting'})));
      await expectLater(
        api.submitSpatialMaskReview(
            'attempt-1', {'manifestSha256': _digest, 'images': {}}),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('the decision digest', () {
    // The digest is the only thing that ties a decision to the set it was made
    // on. A decision without one must never reach the backend.
    test('a decision that names no set digest is refused unsent', () async {
      var sent = 0;
      api.setHttpClient(MockClient((request) async {
        sent += 1;
        return http.Response('{}', 200);
      }));
      for (final bad in <Object?>[null, '', 'A' * 64, 'a' * 63]) {
        await expectLater(
          api.submitSpatialMaskReview('attempt-1', {
            'manifestSha256': bad,
            'images': {},
          }),
          throwsArgumentError,
        );
      }
      expect(sent, 0);
    });
  });

  group('the review read', () {
    // The bearer goes only to this API's review route. A server error from the
    // configured host is surfaced without trying another host.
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
        // A repeat to any other API host would succeed, so the one-request
        // assertion below catches an accidental reroute.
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
    test('the picture is asked at the address the read gave, naming its set',
        () async {
      http.Request? sent;
      api.setHttpClient(MockClient((request) async {
        sent = request;
        return _jpeg();
      }));
      await api.getSpatialMaskReviewImage('attempt-1',
          url: _thumbUrl,
          kind: 'thumb',
          name: 'photo_00000',
          reviewSet: _digest);
      expect(sent!.method, 'GET');
      expect(sent!.url.path,
          '/api/spatial/reconstructions/attempt-1/mask-review/images/thumb/photo_00000');
      expect(sent!.url.queryParameters, {'set': _digest});
      expect(sent!.headers['Authorization'], startsWith('Bearer '));
    });

    // The bearer goes only to the route the read named for this picture and set.
    // An address that names another picture, kind, set or host, or that carries
    // anything else, is refused before a request is sent.
    test('an address the read did not give for this picture and set is refused',
        () async {
      var sent = 0;
      api.setHttpClient(MockClient((request) async {
        sent += 1;
        return _jpeg();
      }));
      const route = '/api/spatial/reconstructions/attempt-1/mask-review/images';
      final otherSet = 'b' * 64;
      for (final bad in <String>[
        '$route/thumb/photo_00001?set=$_digest',
        '$route/original/photo_00000?set=$_digest',
        '$route/thumb/photo_00000?set=$otherSet',
        '$route/thumb/photo_00000',
        '$route/thumb/photo_00000?set=$_digest&token=leak',
        '$route/thumb/photo_00000?set=$_digest#frag',
        'https://evil.example$route/thumb/photo_00000?set=$_digest',
        '/api/spatial/reconstructions/attempt-2/mask-review/images/thumb/photo_00000?set=$_digest',
      ]) {
        await expectLater(
          api.getSpatialMaskReviewImage('attempt-1',
              url: bad, kind: 'thumb', name: 'photo_00000', reviewSet: _digest),
          throwsA(isA<ArgumentError>()),
          reason: bad,
        );
      }
      expect(sent, 0);
    });

    test('a picture of a set the Node has replaced is refused with its answer',
        () async {
      api.setHttpClient(MockClient((request) async => http.Response(
            jsonEncode({
              'success': false,
              'code': 'SPATIAL_MASK_REVIEW_SET_SUPERSEDED',
            }),
            409,
            headers: {'content-type': 'application/json'},
          )));
      await expectLater(
        api.getSpatialMaskReviewImage('attempt-1',
            url: _thumbUrl,
            kind: 'thumb',
            name: 'photo_00000',
            reviewSet: _digest),
        throwsA(isA<BackendApiRequestException>()
            .having((e) => e.statusCode, 'statusCode', 409)
            .having((e) => e.apiCode, 'apiCode',
                'SPATIAL_MASK_REVIEW_SET_SUPERSEDED')),
      );
    });

    test(
        'a bearer refreshed for the same account during the read still delivers the image',
        () async {
      api.setHttpClient(MockClient((request) async {
        // What the pre-send restore does: the same account, a new bearer.
        api.setAuthTokenForTesting(_jwt('owner', nonce: 'refreshed'));
        return _jpeg();
      }));
      final bytes = await api.getSpatialMaskReviewImage('attempt-1',
          url: _thumbUrl,
          kind: 'thumb',
          name: 'photo_00000',
          reviewSet: _digest);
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
            url: _thumbUrl,
            kind: 'thumb',
            name: 'photo_00000',
            reviewSet: _digest),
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
            url: _thumbUrl,
            kind: 'thumb',
            name: 'photo_00000',
            reviewSet: _digest),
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
        expect(api.getAuthToken(), isNull,
            reason: "another account's sign-in ends the owner's session first");
        return _jpeg();
      }));
      await expectLater(
        api.getSpatialMaskReviewImage('attempt-1',
            url: _thumbUrl,
            kind: 'thumb',
            name: 'photo_00000',
            reviewSet: _digest),
        throwsA(isA<StateError>()),
      );
      store.release.complete();
      await commit;
      expect(api.getAuthToken(), _jwt('someone-else'));
    });

    // Each check below refuses the image on its own, so a response that fails
    // one of them never reaches the screen. Each has its own test.
    Future<Uint8List> readThumb() => api.getSpatialMaskReviewImage('attempt-1',
        url: _thumbUrl, kind: 'thumb', name: 'photo_00000', reviewSet: _digest);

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
            url: _thumbUrl,
            kind: 'crop',
            name: 'photo_00000',
            reviewSet: _digest),
        throwsA(isA<ArgumentError>()),
      );
      expect(sent, 0);
    });
  });
}
