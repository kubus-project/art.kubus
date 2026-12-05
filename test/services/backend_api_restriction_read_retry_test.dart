import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fallback = PublicFallbackService();
    await fallback.resetForTesting();
    fallback.bindHttpClient(
      MockClient((_) async => http.Response('offline', 503)),
    );

    api = BackendApiService();
    api.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: true),
    );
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

  String authTokenFor(
    String userId, {
    String? browserSessionId,
    String nonce = '',
  }) {
    final payload = base64Url
        .encode(utf8.encode(jsonEncode(<String, Object?>{
          'id': userId,
          'sub': userId,
          'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
          if (browserSessionId != null) 'bsid': browserSessionId,
          if (nonce.isNotEmpty) 'nonce': nonce,
        })))
        .replaceAll('=', '');
    return 'header.$payload.signature';
  }

  Future<Object?> outcome(Future<dynamic> future) async {
    try {
      return await future;
    } catch (error) {
      return error;
    }
  }

  bool isOrbit(http.Request request) =>
      request.url.queryParameters['source'] == 'orbit';

  List<http.Request> primaryRequests() => requests
      .where((request) => request.url.host == primaryHost && !isOrbit(request))
      .toList(growable: false);

  String? authorization(http.Request request) {
    for (final entry in request.headers.entries) {
      if (entry.key.toLowerCase() == 'authorization') return entry.value;
    }
    return null;
  }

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
        if (!waiting.isCompleted) waiting.complete();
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

  test('returns immediately when Retry-After exceeds the remaining budget',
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
    expect(waits, const <Duration>[Duration(seconds: 5)]);
    expect(fakeElapsed, const Duration(seconds: 5));
    expect(requests.where(isOrbit), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 1);
  });

  test('does not retry when the session changes during the first GET',
      () async {
    final firstRequestReceived = Completer<void>();
    final initialResponse = Completer<http.Response>();
    final oldToken = authTokenFor('account-before-first-response');
    final newToken = authTokenFor('account-after-first-response');
    await api.setAuthToken(oldToken);
    var primaryCount = 0;
    backend((request) async {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      if (primaryCount == 1) {
        firstRequestReceived.complete();
        return initialResponse.future;
      }
      return ok();
    });

    final read = outcome(api.getArtworks(mine: true));
    await firstRequestReceived.future;

    expect(primaryRequests(), hasLength(1));
    expect(authorization(primaryRequests().single), 'Bearer $oldToken');

    await api.setAuthToken(newToken);
    initialResponse.complete(retryRequired(retryAfter: '1'));
    final result = await read;

    expect(result, isA<Exception>());
    expect(result.toString(), contains('503'));
    expect(primaryRequests(), hasLength(1));
    expect(authorization(primaryRequests().single), 'Bearer $oldToken');
    expect(waits, isEmpty);
  });

  test('each retry recursion door preserves the originating session epoch',
      () async {
    const doors = <String>[
      'restriction retry request',
      'nested retry response',
      'browser-session recovery',
      'coordinator reauthentication',
    ];

    for (final door in doors) {
      api.debugSetBrowserSessionForTesting(null);
      api.resetCredentialStoreForTesting(
        store: AuthCredentialStore(web: true),
      );
      api.setAuthTokenForTesting(null);
      requests.clear();
      fakeElapsed = Duration.zero;
      waits.clear();
      await fallback.resetForTesting();
      fallback.bindHttpClient(
        MockClient((_) async => http.Response('offline', 503)),
      );

      final isBrowserDoor = door == 'browser-session recovery';
      final oldToken = authTokenFor(
        'retry-recursion-account',
        browserSessionId: isBrowserDoor ? 'retry-browser-family' : null,
        nonce: 'old',
      );
      final newToken = authTokenFor(
        'retry-recursion-account',
        browserSessionId: isBrowserDoor ? 'retry-browser-family' : null,
        nonce: 'refreshed',
      );
      _RetryTestBrowserSessionApi? browserApi;
      if (isBrowserDoor) {
        browserApi = _RetryTestBrowserSessionApi(
          <String>[oldToken, newToken],
          userId: 'retry-recursion-account',
        );
        api.debugSetBrowserSessionForTesting(
          BrowserSessionController(
            api: browserApi,
            lock: InProcessBrowserSessionLock(),
          ),
          isWeb: () => true,
        );
        expect(await api.restoreExistingSession(), isTrue);
        expect(api.browserSessionBearerActive, isTrue);
      } else {
        await api.setAuthToken(oldToken);
      }

      final initialEpoch = api.authSessionEpoch;
      var coordinator = _RetryTestAuthCoordinator(
        onWaitForResolution: door == 'restriction retry request'
            ? () => api.setAuthToken(newToken)
            : null,
      );
      api.bindAuthCoordinator(coordinator);
      if (door == 'coordinator reauthentication') {
        coordinator = _RetryTestAuthCoordinator(
          onFailure: () => api.setAuthToken(newToken),
        );
        api.bindAuthCoordinator(coordinator);
      }

      var primaryCount = 0;
      backend((request) {
        if (isOrbit(request)) return status(503);
        primaryCount += 1;
        if (primaryCount == 1) return retryRequired(retryAfter: '1');
        if (door == 'nested retry response' && primaryCount == 2) {
          return retryRequired(retryAfter: '1');
        }
        if (primaryCount == 2) return status(401);
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{'artworks': <Object?>[]},
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });
      api.setRestrictionReadRetryClockForTesting(
        now: () => DateTime.utc(2026, 12, 5),
        elapsed: () => fakeElapsed,
        delay: (duration) async {
          waits.add(duration);
          if (door == 'restriction retry request') {
            coordinator.resolving = true;
          }
          if (door == 'nested retry response' && waits.length == 2) {
            await api.setAuthToken(newToken);
          }
          fakeElapsed += duration;
        },
      );

      final result = await outcome(api.getArtworks(mine: true));

      expect(result, isA<Exception>(), reason: door);
      expect(result.toString(), contains('503'), reason: door);
      expect(
        primaryRequests(),
        hasLength(door == 'restriction retry request' ? 1 : 2),
        reason: '$door must not send under the later epoch',
      );
      expect(
        primaryRequests().map(authorization),
        everyElement('Bearer $oldToken'),
        reason: '$door must not send the refreshed bearer to the old caller',
      );
      expect(
        waits,
        door == 'nested retry response'
            ? const <Duration>[Duration(seconds: 1), Duration(seconds: 1)]
            : const <Duration>[Duration(seconds: 1)],
        reason: door,
      );
      expect(api.authSessionEpoch, greaterThan(initialEpoch), reason: door);
      if (door == 'coordinator reauthentication') {
        expect(coordinator.failures, 1);
        expect(await api.getArtworks(mine: true), isEmpty);
        expect(
          authorization(primaryRequests().last),
          'Bearer $newToken',
        );
      }
      if (isBrowserDoor) {
        expect(browserApi!.restoreCalls, 2);
      }
    }
  });

  test('a different-epoch caller does not join a stale retry flight', () async {
    final firstRequestReceived = Completer<void>();
    final oldInitialResponse = Completer<http.Response>();
    final secondRequestReceived = Completer<void>();
    final newInitialResponse = Completer<http.Response>();
    final oldRetryWaiting = Completer<void>();
    final releaseOldRetry = Completer<void>();
    final oldCallFinished = Completer<void>();
    final newRetryWaiting = Completer<void>();
    final oldToken = authTokenFor('flight-account-before-switch');
    final newToken = authTokenFor('flight-account-after-switch');
    await api.setAuthToken(oldToken);
    var primaryCount = 0;
    backend((request) {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      if (primaryCount == 1) {
        firstRequestReceived.complete();
        return oldInitialResponse.future;
      }
      if (primaryCount == 2) {
        secondRequestReceived.complete();
        return newInitialResponse.future;
      }
      return ok();
    });
    api.setRestrictionReadRetryClockForTesting(
      now: () => DateTime.utc(2026, 12, 5),
      elapsed: () => fakeElapsed,
      delay: (duration) async {
        waits.add(duration);
        if (!oldCallFinished.isCompleted) {
          if (!oldRetryWaiting.isCompleted) oldRetryWaiting.complete();
          await releaseOldRetry.future;
        } else if (!newRetryWaiting.isCompleted) {
          newRetryWaiting.complete();
        }
        fakeElapsed += duration;
      },
    );

    final oldRead = outcome(api.getArtworks(mine: true));
    oldRead.then((_) {
      if (!oldCallFinished.isCompleted) oldCallFinished.complete();
    });
    await firstRequestReceived.future;
    expect(authorization(primaryRequests().single), 'Bearer $oldToken');

    await api.setAuthToken(newToken);
    final newRead = outcome(api.getArtworks(mine: true));
    await secondRequestReceived.future;
    expect(authorization(primaryRequests().last), 'Bearer $newToken');

    oldInitialResponse.complete(retryRequired(retryAfter: '1'));
    await Future.any<void>(<Future<void>>[
      oldRetryWaiting.future,
      oldCallFinished.future,
    ]);
    newInitialResponse.complete(retryRequired(retryAfter: '1'));
    var startedNewRetry = false;
    try {
      await newRetryWaiting.future.timeout(const Duration(seconds: 2));
      startedNewRetry = true;
    } on TimeoutException {
      // Release a mistakenly shared old flight below so both callers settle.
    }
    if (!releaseOldRetry.isCompleted) releaseOldRetry.complete();

    final oldResult = await oldRead;
    final newResult = await newRead;

    expect(oldResult, isA<Exception>());
    expect(oldResult.toString(), contains('503'));
    expect(newResult, isEmpty);
    expect(startedNewRetry, isTrue);
    expect(oldRetryWaiting.isCompleted, isFalse);
    expect(primaryRequests(), hasLength(3));
    expect(
      primaryRequests().map(authorization),
      <String?>['Bearer $oldToken', 'Bearer $newToken', 'Bearer $newToken'],
    );
    expect(waits, const <Duration>[Duration(seconds: 1)]);
  });

  test('cleans the retry flight when its wait throws', () async {
    var primaryCount = 0;
    var delayCount = 0;
    backend((request) {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      return primaryCount == 3 ? ok() : retryRequired();
    });
    api.setRestrictionReadRetryClockForTesting(
      now: () => DateTime.utc(2026, 12, 5),
      elapsed: () => fakeElapsed,
      delay: (duration) async {
        waits.add(duration);
        delayCount += 1;
        if (delayCount == 1) throw StateError('fake wait failed');
        fakeElapsed += duration;
      },
    );

    await outcome(api.getArtwork(artworkId));
    expect(primaryRequests(), hasLength(1));

    final artwork = await api.getArtwork(artworkId);

    expect(artwork, isNotNull);
    expect(primaryRequests(), hasLength(3));
    expect(waits, const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 1),
    ]);
  });

  test('does not retry after sign-out while a public read is waiting',
      () async {
    final waiting = Completer<void>();
    final releaseWait = Completer<void>();
    final oldToken = authTokenFor('signing-out-account');
    await api.setAuthToken(oldToken);
    backend((request) {
      if (isOrbit(request)) return status(503);
      return retryRequired(retryAfter: '1');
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

    final read = outcome(api.getArtworks(mine: true));
    await waiting.future;
    expect(primaryRequests(), hasLength(1));
    expect(fallback.consecutiveBackendFailures, 0);

    await api.clearAuth();
    releaseWait.complete();
    final result = await read;

    expect(result, isA<Exception>());
    expect(result.toString(), contains('503'));
    expect(primaryRequests(), hasLength(1));
    expect(authorization(primaryRequests().single), 'Bearer $oldToken');
    expect(waits, const <Duration>[Duration(seconds: 1)]);
  });

  test('session switch returns 503 to shared callers and starts a new flight',
      () async {
    final waiting = Completer<void>();
    final releaseWait = Completer<void>();
    final oldToken = authTokenFor('account-before-switch');
    final newToken = authTokenFor('account-after-switch');
    await api.setAuthToken(oldToken);
    final oldEpoch = api.authSessionEpoch;
    var primaryCount = 0;
    var newReadCanStart = false;
    backend((request) {
      if (isOrbit(request)) return status(503);
      primaryCount += 1;
      if (primaryCount <= 2) return retryRequired(retryAfter: '1');
      if (!newReadCanStart) return ok();
      return primaryCount == 3 ? retryRequired(retryAfter: '1') : ok();
    });
    api.setRestrictionReadRetryClockForTesting(
      now: () => DateTime.utc(2026, 12, 5),
      elapsed: () => fakeElapsed,
      delay: (duration) async {
        waits.add(duration);
        if (!waiting.isCompleted) waiting.complete();
        if (waits.length == 1) await releaseWait.future;
        fakeElapsed += duration;
      },
    );

    final first = outcome(api.getArtworks(mine: true));
    final second = outcome(api.getArtworks(mine: true));
    await waiting.future;
    while (primaryCount < 2) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(primaryRequests(), hasLength(2));
    expect(fallback.consecutiveBackendFailures, 0);

    await api.setAuthToken(newToken);
    expect(api.authSessionEpoch, greaterThan(oldEpoch));
    releaseWait.complete();
    final oldCallerResults =
        await Future.wait(<Future<Object?>>[first, second]);

    newReadCanStart = true;
    fakeElapsed = Duration.zero;
    final newArtworks = await api.getArtworks(mine: true);
    final primary = primaryRequests();

    expect(
      oldCallerResults,
      everyElement(isA<Exception>()),
    );
    expect(
      oldCallerResults.map((error) => error.toString()),
      everyElement(contains('503')),
    );
    expect(newArtworks, isEmpty);
    expect(primary, hasLength(4));
    expect(
      primary.take(2).map(authorization),
      everyElement('Bearer $oldToken'),
    );
    expect(
      primary.skip(2).map(authorization),
      everyElement('Bearer $newToken'),
    );
    expect(waits, const <Duration>[Duration(seconds: 1), Duration(seconds: 1)]);
    expect(fallback.consecutiveBackendFailures, 0);
  });

  test('the deadline aborts an in-flight retry before existing fallback',
      () async {
    final aborted = Completer<void>();
    final secondRetryAborted = Completer<void>();
    var abortedRetryCount = 0;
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
          abortedRetryCount += 1;
          if (!aborted.isCompleted) aborted.complete();
          if (abortedRetryCount == 2 && !secondRetryAborted.isCompleted) {
            secondRetryAborted.complete();
          }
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

    fakeElapsed = Duration.zero;
    await outcome(api.getArtwork(artworkId));
    await secondRetryAborted.future.timeout(const Duration(seconds: 3));

    expect(primaryRequests(), hasLength(4));
    expect(waits, const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 1),
    ]);
  });

  test(
      'tries at most two retries within the eight-second budget, then counts one exhausted read failure',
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
    expect(fakeElapsed, lessThanOrEqualTo(const Duration(seconds: 8)));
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

class _RetryTestAuthCoordinator implements AuthSessionCoordinator {
  _RetryTestAuthCoordinator({this.onFailure, this.onWaitForResolution});

  final Future<void> Function()? onFailure;
  final Future<void> Function()? onWaitForResolution;
  int failures = 0;
  bool resolving = false;

  @override
  bool get isResolving => resolving;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    failures += 1;
    await onFailure?.call();
    return AuthReauthResult(
      onFailure == null ? AuthReauthOutcome.failed : AuthReauthOutcome.success,
    );
  }

  @override
  Future<AuthReauthResult?> waitForResolution() async {
    final resolve = onWaitForResolution;
    if (resolve == null) return null;
    await resolve();
    resolving = false;
    return const AuthReauthResult(AuthReauthOutcome.success);
  }

  @override
  void reset() {}
}

class _RetryTestBrowserSessionApi implements BrowserSessionApi {
  _RetryTestBrowserSessionApi(this.tokens, {required this.userId});

  final List<String> tokens;
  final String userId;
  int restoreCalls = 0;

  @override
  Future<BrowserSessionResult> issue({required String loginToken}) async =>
      BrowserSessionResult.failure(
        BrowserSessionOutcome.disabled,
        statusCode: 404,
      );

  @override
  Future<BrowserSessionResult> restore() async {
    final index = restoreCalls++;
    if (index >= tokens.length) {
      return const BrowserSessionResult.unavailable();
    }
    return BrowserSessionResult.success(<String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'token': tokens[index],
        'user': <String, dynamic>{'id': userId},
      },
    });
  }

  @override
  Future<BrowserSessionResult> logout() async => BrowserSessionResult.failure(
        BrowserSessionOutcome.disabled,
        statusCode: 404,
      );
}
