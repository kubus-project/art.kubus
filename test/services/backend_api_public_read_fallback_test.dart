import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The public-read failure matrix for a mirror-enabled read (`getArtwork`):
/// which failures may reach the Orbit mirror and public snapshot, and what the
/// caller sees when the configured API is down.
///
/// The defect these cover: when the primary API and its Orbit mirror both
/// answered with an outage status, the error text (`Orbit fallback failed:
/// 502`) was not recognised as an outage, so the snapshot was skipped and a
/// raw exception reached the page.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var sequence = 0;
  late String id;
  final primaryHost = Uri.parse(AppConfig.baseApiUrl).host;

  late List<http.Request> requests;

  setUpAll(() {
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PublicFallbackService().resetForTesting();
    // The public snapshot is unreachable too: no test touches the network.
    PublicFallbackService().bindHttpClient(
      MockClient((_) async => http.Response('down', 503)),
    );
    BackendApiService().setAuthTokenForTesting(null);
    requests = <http.Request>[];
    // The rate-limit window is per path and process-wide: one path per test.
    id = 'artwork-${++sequence}';
  });

  Map<String, Object?> artworkJson() => <String, Object?>{
        'id': id,
        'walletAddress': '0xabc',
        'title': 'Mirror title',
        'artist': 'Artist',
        'description': 'd',
        'latitude': 46.05,
        'longitude': 14.5,
        'rewards': 0,
        'createdAt': '2026-01-01T00:00:00.000Z',
      };

  http.Response ok() => http.Response(
        jsonEncode({
          'success': true,
          'data': {'artwork': artworkJson()},
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );

  bool isOrbit(http.Request r) => r.url.queryParameters['source'] == 'orbit';

  /// [answer] receives (host, isOrbitRequest).
  void backend(
      FutureOr<http.Response> Function(String host, bool orbit) answer) {
    BackendApiService().setHttpClient(
      MockClient((request) async {
        requests.add(request);
        return answer(request.url.host, isOrbit(request));
      }),
    );
  }

  Future<Object?> read() async {
    try {
      return await BackendApiService().getArtwork(id);
    } catch (e) {
      return e;
    }
  }

  List<String> trace() => requests
      .map((r) => '${r.url.host == primaryHost ? 'primary' : r.url.host}'
          '${isOrbit(r) ? '+orbit' : ''}')
      .toList();

  http.Response status(int code) => http.Response('{"error":"x"}', code);

  group('a healthy primary', () {
    test('answers directly with no mirror request', () async {
      backend((host, orbit) => ok());
      final result = await read();
      expect(result, isNot(isA<Exception>()));
      expect(trace(), ['primary']);
    });
  });

  group('no server and no public copy', () {
    BackendApiService api() => BackendApiService();
    final reads = <String, Future<Object?> Function()>{
      'artworks': () => api().getArtworks(limit: 10),
      'artwork comments': () => api().getArtworkComments(artworkId: id),
      'exhibitions': () => api().listExhibitions(limit: 10),
      'collections': () => api().getCollections(walletAddress: '0xabc'),
      'one event': () => api().getEvent(id),
      'one exhibition': () => api().getExhibition(id),
    };
    for (final MapEntry(key: name, value: read) in reads.entries) {
      test('$name: a failure, never an empty answer', () async {
        backend((host, orbit) => status(503));
        await expectLater(read(), throwsA(isNot(isA<TestFailure>())));
        expect(requests, isNotEmpty);
      });
    }

    test('several profiles: not a success without them', () async {
      backend((host, orbit) => status(503));
      final answer = await api().getProfilesBatch(['0xabc']);
      expect(answer['success'], isFalse);
    });
  });

  group('public author-profile artwork filter', () {
    const profileId = '10000000-0000-4000-8000-000000000010';

    test('accepts only a matching appliedFilters echo from PostgreSQL',
        () async {
      backend((host, orbit) => http.Response(
            jsonEncode({
              'success': true,
              'source': 'postgresql',
              'appliedFilters': {'authorProfileId': profileId},
              'data': [artworkJson()],
            }),
            200,
            headers: const {'content-type': 'application/json'},
          ));

      final artworks = await BackendApiService().getArtworks(
        authorProfileId: profileId,
        limit: 100,
      );

      expect(artworks.map((artwork) => artwork.id), [id]);
      expect(requests, hasLength(1));
      expect(requests.single.url.queryParameters['authorProfileId'], profileId);
      expect(isOrbit(requests.single), isFalse);
    });

    test('rejects an old server that ignores the filter without fallback',
        () async {
      backend((host, orbit) => http.Response(
            jsonEncode({
              'success': true,
              'data': [artworkJson()]
            }),
            200,
            headers: const {'content-type': 'application/json'},
          ));

      Object? result;
      try {
        await BackendApiService().getArtworks(authorProfileId: profileId);
      } catch (error) {
        result = error;
      }

      expect(result, isA<UnsupportedError>());
      expect(requests, hasLength(1));
      expect(isOrbit(requests.single), isFalse);
    });
  });

  group('outage statuses reach only the primary API and its Orbit mirror', () {
    for (final code in <int>[502, 503, 504]) {
      test('$code: the mirror answers', () async {
        backend((host, orbit) => orbit ? ok() : status(code));
        final result = await read();
        expect(result, isNot(isA<Exception>()));
        expect(trace(), ['primary', 'primary+orbit']);
      });

      test('$code on the primary and mirror surfaces the outage', () async {
        backend((host, orbit) => status(code));
        final result = await read();
        expect(result, isA<Exception>());
        expect(trace(), ['primary', 'primary+orbit']);
      });
    }

    test('everything down: one bounded pass, then a typed outage error',
        () async {
      backend((host, orbit) => status(503));
      final result = await read();
      expect(result, isA<Exception>());
      expect(
        result,
        isA<BackendApiRequestException>()
            .having((e) => e.statusCode, 'statusCode', 503),
      );
      expect(trace(), ['primary', 'primary+orbit'], reason: 'no retry loop');
    });

    test('a timeout reaches the mirror', () async {
      backend((host, orbit) {
        if (orbit) return ok();
        throw TimeoutException('slow');
      });
      expect(await read(), isNot(isA<Exception>()));
      expect(trace(), ['primary', 'primary+orbit']);
    });

    test('offline everywhere: an exception, never an uncaught error', () async {
      backend((host, orbit) => throw const SocketException('offline'));
      final result = await read();
      expect(result, isA<Exception>());
      expect(trace(), ['primary', 'primary+orbit']);
    });

    test('a 200 that is not JSON (a gateway page) is an outage, not a crash',
        () async {
      backend((host, orbit) => http.Response('<html>', 200));
      final result = await read();
      expect(result, isNot(isA<FormatException>()));
      expect(result, isA<Exception>());
      expect(trace(), ['primary', 'primary+orbit']);
    });

    test('an invalid mirror body is reported with the primary failure',
        () async {
      backend((host, orbit) =>
          orbit ? http.Response('not json', 200) : status(502));
      final result = await read();
      expect(result.toString(), contains('Request failed: 502'));
    });
  });

  group('answers are never overruled by the mirror or another host', () {
    for (final code in <int>[400, 401, 403, 404, 422]) {
      test('$code: no mirror, no other host', () async {
        backend((host, orbit) => status(code));
        final result = await read();
        expect(result.toString(), contains('Request failed: $code'));
        expect(trace(), ['primary']);
      });
    }

    test('429: rate limit surfaces, no mirror, no other host', () async {
      backend((host, orbit) =>
          http.Response('{}', 429, headers: const {'retry-after': '1'}));
      final result = await read();
      expect(result, isA<Exception>());
      expect(trace(), ['primary']);
    });

    test(
        'an authentication failure is surfaced as 401 and never reaches '
        'the mirror', () async {
      final coordinator = _SettlingCoordinator();
      BackendApiService().bindAuthCoordinator(coordinator);
      addTearDown(() => coordinator.resolving = false);
      backend((host, orbit) => ok());
      Object? result;
      try {
        result = await BackendApiService().getArtworks(
          walletAddress: '0xabc$id',
          includePrivateForWallet: true,
        );
      } catch (e) {
        result = e;
      }
      expect(
        result,
        isA<BackendApiRequestException>()
            .having((e) => e.statusCode, 'statusCode', 401),
      );
      expect(trace().where((t) => t.endsWith('+orbit')), isEmpty);
    });

    test(
        '500: the mirror is tried but a plain server error does not '
        'leave the primary API', () async {
      backend((host, orbit) => status(500));
      final result = await read();
      expect(result.toString(), contains('Request failed: 500'));
      expect(trace(), ['primary', 'primary+orbit']);
    });
  });

  test('community snapshot author filtering uses wallet identity rules',
      () async {
    const wallet = '0xABCDEF0123456789abcdef0123456789ABCDEF01';
    final snapshot = PublicFallbackService();
    for (var failure = 0;
        failure < AppConfig.backendOutageFailureThreshold;
        failure++) {
      snapshot.recordBackendFailure();
    }
    snapshot.bindHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/public-index.json')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'version': 'test',
            'datasets': <String, Object?>{
              for (final key in PublicFallbackService.requiredDatasetKeys)
                key: <String, String>{
                  'cid': key == 'communityFeed' ? 'feed-cid' : 'unused-$key',
                },
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/feed-cid')) {
        return http.Response(
          jsonEncode(<Map<String, Object?>>[
            <String, Object?>{
              'id': 'same-0x',
              'content': 'Same Ethereum wallet',
              'createdAt': '2026-01-03T00:00:00.000Z',
              'author': <String, Object?>{
                'walletAddress': wallet.toLowerCase(),
                'displayName': 'Same author',
              },
            },
            <String, Object?>{
              'id': 'other-0x',
              'content': 'Different Ethereum wallet',
              'createdAt': '2026-01-02T00:00:00.000Z',
              'author': <String, Object?>{
                'walletAddress': '0xabcdef0123456789abcdef0123456789abcdef02',
                'displayName': 'Other author',
              },
            },
            <String, Object?>{
              'id': 'walletless-account',
              'content': 'Another account without a wallet',
              'createdAt': '2026-01-01T00:00:00.000Z',
              'author': <String, Object?>{
                'userId': '44444444-4444-4444-8444-444444444444',
                'displayName': 'Different walletless author',
              },
            },
            <String, Object?>{
              'id': 'unknown-author',
              'content': 'An author without a usable identity',
              'createdAt': '2025-12-31T00:00:00.000Z',
              'author': <String, Object?>{'displayName': 'Unknown author'},
            },
          ]),
          200,
        );
      }
      return http.Response('{}', 404);
    }));
    BackendApiService().setHttpClient(
      MockClient((_) async => http.Response('offline', 503)),
    );

    final posts = await BackendApiService().getCommunityPosts(
      authorWallet: wallet,
    );

    expect(posts.map((post) => post.id), ['same-0x']);
  });

  // The public-entry marker read. The public marker snapshot holds no markers
  // (it is never served for markers), so a live outage must surface as an
  // outage, not as the snapshot's empty answer.
  group('public marker entry read (getArtMarkerOrThrow)', () {
    Future<Object?> readMarker() async {
      try {
        return await BackendApiService().getArtMarkerOrThrow(id);
      } catch (e) {
        return e;
      }
    }

    http.Response markerJson() => http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': id,
              'name': 'River Memory',
              'latitude': 46.05,
              'longitude': 14.5,
              'markerType': 'artwork',
              'isPublic': true,
              'isActive': true,
            },
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );

    PublicEntityLoadOutcome<ArtMarker> classify(Object? result) =>
        classifyPublicEntityLoadError<ArtMarker>(result!);

    test('primary and mirror both 503: a transient failure, never a null',
        () async {
      backend((host, orbit) => status(503));
      final result = await readMarker();
      expect(result, isA<Exception>());
      expect(classify(result), isA<PublicEntityTransientFailure<ArtMarker>>());
      expect(trace(), containsAll(['primary', 'primary+orbit']));
    });

    test('primary and mirror both time out: a transient failure', () async {
      backend((host, orbit) => throw TimeoutException('slow'));
      final result = await readMarker();
      expect(classify(result), isA<PublicEntityTransientFailure<ArtMarker>>());
    });

    test('primary 404: not found, and the mirror is not asked', () async {
      backend((host, orbit) => status(404));
      final result = await readMarker();
      expect(classify(result), isA<PublicEntityNotFound<ArtMarker>>());
      expect(trace(), ['primary']);
    });

    test("primary 503 and the mirror's explicit 404: not found", () async {
      backend((host, orbit) => orbit ? status(404) : status(503));
      final result = await readMarker();
      expect(classify(result), isA<PublicEntityNotFound<ArtMarker>>());
      expect(trace(), ['primary', 'primary+orbit'],
          reason: 'the mirror answered, so no further backend is asked');
    });

    test('the mirror answers with the marker when the primary is down',
        () async {
      backend((host, orbit) => orbit ? markerJson() : status(503));
      final result = await readMarker();
      expect(result, isA<ArtMarker>());
      expect((result as ArtMarker).id, id);
      expect(trace(), ['primary', 'primary+orbit']);
    });

    test('getArtMarker keeps its null contract on an outage', () async {
      backend((host, orbit) => status(503));
      expect(await BackendApiService().getArtMarker(id), isNull);
    });
  });
}

/// An auth layer whose in-flight re-authentication settles as failed.
class _SettlingCoordinator implements AuthSessionCoordinator {
  bool resolving = true;

  @override
  bool get isResolving => resolving;

  @override
  Future<AuthReauthResult> handleAuthFailure(
          AuthFailureContext context) async =>
      const AuthReauthResult(AuthReauthOutcome.failed);

  @override
  Future<AuthReauthResult?> waitForResolution() async =>
      const AuthReauthResult(AuthReauthOutcome.failed, message: 'expired');

  @override
  void reset() {}
}
