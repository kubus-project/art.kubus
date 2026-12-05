import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final primaryHost = Uri.parse(AppConfig.baseApiUrl).host;
  const artworkId = 'retry-artwork';

  late BackendApiService api;
  late PublicFallbackService fallback;
  late List<http.Request> requests;
  late Duration fakeElapsed;
  late List<Duration> waits;

  setUpAll(() {
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fallback = PublicFallbackService();
    await fallback.resetForTesting();
    fallback.bindHttpClient(
      MockClient((_) async => http.Response('offline', 503)),
    );

    api = BackendApiService();
    api.setAuthTokenForTesting(null);
    requests = <http.Request>[];
    fakeElapsed = Duration.zero;
    waits = <Duration>[];
    api.setRestrictionReadRetryClockForTesting(
      now: () => DateTime.utc(2026, 12, 5),
      elapsed: () => fakeElapsed,
      delay: (duration) async {
        waits.add(duration);
        fakeElapsed += duration;
      },
    );
  });

  Map<String, Object?> artworkJson() => <String, Object?>{
        'id': artworkId,
        'walletAddress': '0xabc',
        'title': 'Retry artwork',
        'artist': 'Artist',
        'description': 'd',
        'latitude': 46.05,
        'longitude': 14.5,
        'rewards': 0,
        'createdAt': '2026-01-01T00:00:00.000Z',
      };

  http.Response ok() => http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <String, Object?>{'artwork': artworkJson()},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );

  http.Response retryRequired({String? retryAfter}) => http.Response(
        jsonEncode(<String, Object?>{
          'success': false,
          'errorCode': 'RESTRICTION_READ_RETRY_REQUIRED',
        }),
        503,
        headers: <String, String>{
          'cache-control': 'no-store',
          if (retryAfter != null) 'retry-after': retryAfter,
        },
      );

  http.Response recoveryRequired() => http.Response(
        jsonEncode(<String, Object?>{
          'success': false,
          'errorCode': 'RESTRICTION_RECOVERY_REQUIRED',
        }),
        503,
      );

  http.Response status(int code) => http.Response('{"error":"other"}', code);

  bool isOrbit(http.Request request) =>
      request.url.queryParameters['source'] == 'orbit';

  List<http.Request> primaryRequests() => requests
      .where((request) => request.url.host == primaryHost && !isOrbit(request))
      .toList(growable: false);

  void backend(FutureOr<http.Response> Function(http.Request) answer) {
    api.setHttpClient(
      MockClient((request) async {
        requests.add(request);
        return answer(request);
      }),
    );
  }

  test('waits without counting an outage, retries the GET, and succeeds',
      () async {
    final waiting = Completer<void>();
    final releaseWait = Completer<void>();
    var primaryCount = 0;
    backend((request) {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      return primaryCount == 1 ? retryRequired(retryAfter: '2') : ok();
    });
    api.setRestrictionReadRetryClockForTesting(
      now: () => DateTime.utc(2026, 12, 5),
      elapsed: () => fakeElapsed,
      delay: (duration) async {
        waits.add(duration);
        waiting.complete();
        await releaseWait.future;
        fakeElapsed += duration;
      },
    );

    final read = api.getArtwork(artworkId);
    await waiting.future;

    expect(primaryRequests(), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 0);
    expect(fallback.mode, AppRuntimeMode.live);

    releaseWait.complete();
    final artwork = await read;

    expect(artwork, isNotNull);
    expect(primaryRequests(), hasLength(2));
    final requestUris = primaryRequests().map((request) => request.url);
    expect(requestUris, everyElement(primaryRequests().first.url));
    expect(
        primaryRequests().every((request) => request.method == 'GET'), isTrue);
    expect(waits, const <Duration>[Duration(seconds: 2)]);
    expect(fallback.consecutiveBackendFailures, 0);
    expect(requests.any(isOrbit), isFalse);
  });

  test('parses Retry-After as an HTTP date', () async {
    var primaryCount = 0;
    backend((request) {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      return primaryCount == 1
          ? retryRequired(retryAfter: 'Sat, 05 Dec 2026 00:00:03 GMT')
          : ok();
    });

    final artwork = await api.getArtwork(artworkId);

    expect(artwork, isNotNull);
    expect(waits, const <Duration>[Duration(seconds: 3)]);
    expect(primaryRequests(), hasLength(2));
  });

  const retryAfterCases = <String?, Duration>{
    null: Duration(seconds: 1),
    'not a date': Duration(seconds: 1),
    '0': Duration(seconds: 1),
    '30': Duration(seconds: 5),
  };
  for (final entry in retryAfterCases.entries) {
    test('clamps Retry-After ${entry.key} to ${entry.value}', () async {
      var primaryCount = 0;
      backend((request) {
        if (isOrbit(request)) return status(503);
        primaryCount += 1;
        return primaryCount == 1 ? retryRequired(retryAfter: entry.key) : ok();
      });

      final artwork = await api.getArtwork(artworkId);

      expect(artwork, isNotNull);
      expect(waits, <Duration>[entry.value]);
      expect(primaryRequests(), hasLength(2));
    });
  }

  test('clamps waits and exhausts the whole sequence at eight seconds',
      () async {
    backend((request) {
      if (isOrbit(request)) return status(503);
      return retryRequired(retryAfter: '5');
    });

    try {
      await api.getArtwork(artworkId);
    } catch (_) {
      // The existing mirror and snapshot fallback both fail in this test.
    }

    expect(primaryRequests(), hasLength(2));
    expect(waits, const <Duration>[Duration(seconds: 5), Duration(seconds: 3)]);
    expect(fakeElapsed, const Duration(seconds: 8));
    expect(requests.where(isOrbit), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 1);
  });

  test('the deadline aborts an in-flight retry before existing fallback',
      () async {
    final aborted = Completer<void>();
    api.setRestrictionReadRetryClockForTesting(
      now: () => DateTime.utc(2026, 12, 5),
      elapsed: () => fakeElapsed,
      delay: (duration) async {
        waits.add(duration);
        // Simulate seven seconds of the eight-second budget being consumed
        // before the retry request starts.
        fakeElapsed = const Duration(seconds: 7);
      },
    );
    api.setHttpClient(
      MockClient.streaming((request, _) async {
        final httpRequest = request as http.Request;
        requests.add(httpRequest);
        if (isOrbit(httpRequest)) {
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode('{"error":"other"}')),
            503,
          );
        }
        if (request is http.Abortable) {
          final abortTrigger = (request as http.Abortable).abortTrigger;
          if (abortTrigger == null) {
            throw StateError('The retry request has no abort trigger.');
          }
          await abortTrigger;
          if (!aborted.isCompleted) aborted.complete();
          throw http.RequestAbortedException(request.url);
        }
        return http.StreamedResponse(
          Stream<List<int>>.value(
            utf8.encode(jsonEncode(<String, Object?>{
              'success': false,
              'errorCode': 'RESTRICTION_READ_RETRY_REQUIRED',
            })),
          ),
          503,
          headers: const <String, String>{'retry-after': '1'},
        );
      }),
    );

    try {
      await api.getArtwork(artworkId);
    } catch (_) {
      // The aborted retry is followed by the existing failing mirror path.
    }
    await aborted.future.timeout(const Duration(seconds: 3));

    expect(waits, const <Duration>[Duration(seconds: 1)]);
    expect(primaryRequests(), hasLength(2));
    expect(requests.where(isOrbit), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 1);
  });

  test('tries at most two retries, then counts one exhausted read failure',
      () async {
    backend((request) => isOrbit(request) ? status(503) : retryRequired());

    try {
      await api.getArtwork(artworkId);
    } catch (_) {
      // The existing mirror and snapshot fallback both fail in this test.
    }

    expect(primaryRequests(), hasLength(3));
    expect(waits, const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 1),
    ]);
    expect(requests.where(isOrbit), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 1);
  });

  test('does not retry RESTRICTION_RECOVERY_REQUIRED', () async {
    backend((request) => isOrbit(request) ? status(503) : recoveryRequired());

    try {
      await api.getArtwork(artworkId);
    } catch (_) {
      // Preserve the existing mirror and snapshot failure behavior.
    }

    expect(primaryRequests(), hasLength(1));
    expect(waits, isEmpty);
    expect(requests.where(isOrbit), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 1);
  });

  test('keeps the existing behavior for an ordinary 503', () async {
    backend((request) => status(503));

    try {
      await api.getArtwork(artworkId);
    } catch (_) {
      // The existing mirror and snapshot fallback both fail in this test.
    }

    expect(primaryRequests(), hasLength(1));
    expect(waits, isEmpty);
    expect(requests.where(isOrbit), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 1);
  });

  test('does not retry the restriction code on a non-503 response', () async {
    backend((request) {
      if (isOrbit(request)) return status(503);
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': false,
          'errorCode': 'RESTRICTION_READ_RETRY_REQUIRED',
        }),
        502,
      );
    });

    try {
      await api.getArtwork(artworkId);
    } catch (_) {
      // The existing mirror and snapshot fallback both fail in this test.
    }

    expect(primaryRequests(), hasLength(1));
    expect(waits, isEmpty);
    expect(requests.where(isOrbit), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 1);
  });

  test('does not retry an identical concurrent request sequence twice',
      () async {
    final waiting = Completer<void>();
    final releaseWait = Completer<void>();
    var primaryCount = 0;
    backend((request) {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      return primaryCount <= 2 ? retryRequired() : ok();
    });
    api.setRestrictionReadRetryClockForTesting(
      now: () => DateTime.utc(2026, 12, 5),
      elapsed: () => fakeElapsed,
      delay: (duration) async {
        waits.add(duration);
        if (!waiting.isCompleted) waiting.complete();
        await releaseWait.future;
        fakeElapsed += duration;
      },
    );

    final first = api.getArtwork(artworkId);
    final second = api.getArtwork(artworkId);
    await waiting.future;
    while (primaryCount < 2) {
      await Future<void>.delayed(Duration.zero);
    }
    await Future<void>.delayed(Duration.zero);

    expect(waits, const <Duration>[Duration(seconds: 1)]);
    expect(primaryRequests(), hasLength(2));

    releaseWait.complete();
    final artworks = await Future.wait(<Future<dynamic>>[first, second]);

    expect(artworks, hasLength(2));
    expect(primaryRequests(), hasLength(3));
    expect(primaryCount, 3);
  });

  test('a successful retry resets prior outage failures', () async {
    fallback.recordBackendFailure(notify: false);
    fallback.recordBackendFailure(notify: false);
    var primaryCount = 0;
    backend((request) {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      return primaryCount == 1 ? retryRequired() : ok();
    });

    final artwork = await api.getArtwork(artworkId);

    expect(artwork, isNotNull);
    expect(primaryRequests(), hasLength(2));
    expect(fallback.consecutiveBackendFailures, 0);
    expect(fallback.mode, AppRuntimeMode.live);
  });

  test('a public write never uses the restriction read retry', () async {
    backend((request) => retryRequired());

    await expectLater(
      api.sharePost('post-1'),
      throwsA(isA<BackendApiRequestException>()),
    );

    expect(requests.where((request) => request.method == 'POST'), hasLength(1));
    expect(waits, isEmpty);
  });

  test('a GET outside the public read path is not retried', () async {
    backend((_) => retryRequired());

    final result = await api.getPublicUserAchievements('0xabc');

    expect(result['success'], isFalse);
    expect(primaryRequests(), hasLength(1));
    expect(waits, isEmpty);
  });
}
