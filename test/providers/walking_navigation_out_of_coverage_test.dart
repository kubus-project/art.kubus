import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/services/walking_directions_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const _intent = WalkingNavigationIntent(
  destinationId: 'artwork-1',
  destinationLabel: 'Artwork',
  destination: LatLng(45.65, 13.77),
);
const _origin = LatLng(45.649, 13.768);
const _farOrigin = LatLng(45.70, 13.80);

class _CountingApi implements WalkingDirectionsApi {
  _CountingApi(this.error);

  final Object error;
  int calls = 0;

  @override
  Future<WalkingRoute> route({
    required LatLng origin,
    required LatLng destination,
  }) {
    calls += 1;
    return Future<WalkingRoute>.error(error);
  }

  @override
  void dispose() {}
}

/// Answers the first request with a route and every later one with [error].
class _RouteThenRefusalApi implements WalkingDirectionsApi {
  _RouteThenRefusalApi(this.error);

  final Object error;
  int calls = 0;

  @override
  Future<WalkingRoute> route({
    required LatLng origin,
    required LatLng destination,
  }) {
    calls += 1;
    if (calls == 1) {
      return Future<WalkingRoute>.value(
        WalkingRoute(
          points: <LatLng>[origin, destination],
          steps: const <WalkingRouteStep>[],
          distanceMeters: 200,
          durationSeconds: 150,
        ),
      );
    }
    return Future<WalkingRoute>.error(error);
  }

  @override
  void dispose() {}
}

const _outOfCoverage = WalkingDirectionsException(
  'not covered',
  type: WalkingDirectionsErrorType.outOfCoverage,
  statusCode: 422,
);

void main() {
  test('out of coverage is a distinct permanent failure', () async {
    final api = _CountingApi(_outOfCoverage);
    final provider = WalkingNavigationProvider(directionsApi: api);
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin);

    expect(provider.status, WalkingNavigationStatus.error);
    expect(
        provider.failureKind, WalkingNavigationFailureKind.routeOutOfCoverage);
    expect(provider.isOutOfCoverage, isTrue);
    expect(api.calls, 1);
  });

  test('later fixes, retry and a location report never re-request', () async {
    final api = _CountingApi(_outOfCoverage);
    final provider = WalkingNavigationProvider(directionsApi: api);
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin);
    await provider.updatePosition(const LatLng(45.6491, 13.7681));
    await provider.updatePosition(const LatLng(45.6492, 13.7682));
    await provider.retry();
    provider.reportLocationUnavailable();

    expect(api.calls, 1);
    expect(
        provider.failureKind, WalkingNavigationFailureKind.routeOutOfCoverage);
  });

  test('a new session for the same destination is answered from memory',
      () async {
    final api = _CountingApi(_outOfCoverage);
    final provider = WalkingNavigationProvider(directionsApi: api);
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin);
    provider.stop();
    provider.start(_intent);
    await provider.updatePosition(const LatLng(45.6495, 13.7685));

    expect(api.calls, 1);
    expect(provider.status, WalkingNavigationStatus.error);
    expect(
        provider.failureKind, WalkingNavigationFailureKind.routeOutOfCoverage);
  });

  test('a start point in another area is not refused from memory', () async {
    final api = _CountingApi(_outOfCoverage);
    final provider = WalkingNavigationProvider(directionsApi: api);
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin);
    provider.stop();
    provider.start(_intent);
    await provider.updatePosition(_farOrigin);

    expect(api.calls, 2);
  });

  test(
      'a reroute refused as out of coverage is remembered: one request in '
      'total while the walker stays off route on uncovered ground', () async {
    var now = DateTime(2026, 1, 1);
    final api = _RouteThenRefusalApi(_outOfCoverage);
    final provider = WalkingNavigationProvider(
      directionsApi: api,
      now: () => now,
    );
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin, accuracyMeters: 5);
    expect(provider.status, WalkingNavigationStatus.active);
    expect(api.calls, 1);

    Future<void> offRouteCycle(LatLng at) async {
      now = now.add(WalkingNavigationProvider.minimumRerouteInterval);
      for (var i = 0;
          i < WalkingNavigationProvider.offRouteSamplesBeforeReroute;
          i += 1) {
        await provider.updatePosition(at, accuracyMeters: 5);
      }
      await Future<void>.delayed(Duration.zero);
    }

    await offRouteCycle(_farOrigin); // the one reroute: refused with 422
    expect(api.calls, 2);
    expect(provider.status, WalkingNavigationStatus.active);
    expect(provider.route, isNotNull);

    await offRouteCycle(_farOrigin);
    await offRouteCycle(
        const LatLng(45.7004, 13.8004)); // same area, still refused
    await offRouteCycle(_farOrigin);
    expect(api.calls, 2); // the permanent answer is not asked for again
    expect(provider.status, WalkingNavigationStatus.active);
    expect(provider.route, isNotNull);

    await offRouteCycle(
        const LatLng(45.80, 13.90)); // another area is asked once
    expect(api.calls, 3);
  });

  test('the unavailable failure stays retryable and re-requests', () async {
    final api = _CountingApi(
      const WalkingDirectionsException(
        'unavailable',
        type: WalkingDirectionsErrorType.sourceHttp,
        statusCode: 503,
      ),
    );
    final provider = WalkingNavigationProvider(directionsApi: api);
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin);
    expect(provider.failureKind, WalkingNavigationFailureKind.routeNetwork);
    expect(provider.isOutOfCoverage, isFalse);

    await provider.retry();
    expect(api.calls, 2);
    provider.stop();
    provider.start(_intent);
    await provider.updatePosition(_origin);
    expect(api.calls, 3);
  });

  test('an unknown backend failure keeps the generic handling', () async {
    final api = _CountingApi(StateError('unexpected'));
    final provider = WalkingNavigationProvider(directionsApi: api);
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin);

    expect(provider.failureKind, WalkingNavigationFailureKind.routeNetwork);
    await provider.retry();
    expect(api.calls, 2);
  });

  test('end to end: one HTTP request for a 422 refusal across retries',
      () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests += 1;
      return http.Response(
        '{"errorCode":"WALKING_GRAPH_OUT_OF_COVERAGE","retryable":false}',
        422,
      );
    });
    final service = WalkingDirectionsService(
      client: client,
      firstPartyEndpoint:
          Uri.parse('https://first-party.test/api/walking-graph'),
      endpoints: const <String>['https://overpass.test/api/interpreter'],
      minimumRequestInterval: Duration.zero,
    );
    final provider = WalkingNavigationProvider(directionsApi: service);
    addTearDown(provider.dispose);

    provider.start(_intent);
    await provider.updatePosition(_origin);
    await provider.updatePosition(const LatLng(45.6491, 13.7681));
    await provider.retry();
    provider.stop();
    provider.start(_intent);
    await provider.updatePosition(const LatLng(45.6493, 13.7683));

    expect(requests, 1);
    expect(
        provider.failureKind, WalkingNavigationFailureKind.routeOutOfCoverage);
  });
}
