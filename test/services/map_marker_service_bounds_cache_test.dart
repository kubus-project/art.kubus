import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final markerMaps = <Map<String, Object?>>[
    <String, Object?>{
      'id': 'cache-marker-a',
      'name': 'A',
      'latitude': 46.05,
      'longitude': 14.45,
      'markerType': 'artwork',
      'createdAt': '2026-10-23T00:00:00.000Z',
      'createdBy': 'synthetic-test',
      'isPublic': true,
      'isActive': true,
    },
    <String, Object?>{
      'id': 'cache-marker-b',
      'name': 'B',
      'latitude': 46.12,
      'longitude': 14.70,
      'markerType': 'artwork',
      'createdAt': '2026-10-23T00:00:00.000Z',
      'createdBy': 'synthetic-test',
      'isPublic': true,
      'isActive': true,
    },
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PublicFallbackService().resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() async {
    BackendApiService().setHttpClient(http.Client());
    await PublicFallbackService().resetForTesting();
  });

  test('reuses a larger bounds response and returns only the requested area',
      () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': markerMaps}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.1, 14.55);
    const broad = GeoBounds(south: 46, west: 14.3, north: 46.3, east: 14.9);
    const narrow = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);

    final first = await service.loadMarkersInBounds(
      center: center,
      bounds: broad,
      zoomBucket: 13,
      limit: 100,
    );
    final second = await service.loadMarkersInBounds(
      center: center,
      bounds: narrow,
      zoomBucket: 13,
      limit: 100,
    );

    expect(
        first.map((marker) => marker.id),
        containsAll(<String>[
          'cache-marker-a',
          'cache-marker-b',
        ]));
    expect(second.map((marker) => marker.id), <String>['cache-marker-a']);
    expect(requests, hasLength(1));
    expect(service.debugStats.cacheHits, 1);
    final buffered = service.forViewportPaint(
      second,
      bounds: narrow,
      zoomBucket: 13,
      limit: 100,
      filtersKey: null,
    );
    expect(buffered.map((marker) => marker.id),
        ['cache-marker-a', 'cache-marker-b']);
    expect(service.cachedMarkers, second);
    expect(
        service.forViewportPaint(second,
            bounds: narrow, zoomBucket: 13, limit: 100, filtersKey: 'other'),
        second);
    expect(
        service.forViewportPaint(second,
            bounds: narrow, zoomBucket: 15, limit: 100, filtersKey: null),
        second);
    // Missing inside the current query is authoritative.
    final edge = service.forViewportPaint(const <ArtMarker>[],
        bounds: narrow, zoomBucket: 13, limit: 100, filtersKey: null);
    expect(edge.map((marker) => marker.id), ['cache-marker-b']);
    service.clearCache();
    expect(
        service.forViewportPaint(second,
            bounds: narrow, zoomBucket: 13, limit: 100, filtersKey: null),
        second);
  });

  test('a complete detailed viewport serves zoom and warm-up across buckets',
      () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      return http.Response(
        jsonEncode({'success': true, 'data': markerMaps}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.05, 14.45);
    const broad = GeoBounds(south: 45.9, west: 14.1, north: 46.4, east: 15);
    const narrow = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);
    await service.loadMarkersInBounds(
        center: center, bounds: broad, zoomBucket: 15, limit: 1700);
    for (final (bucket, limit) in [(17, 2200), (19, 2600), (15, 1700)]) {
      final visible = await service.loadMarkersInBounds(
          center: center, bounds: narrow, zoomBucket: bucket, limit: limit);
      expect(visible.map((m) => m.id), ['cache-marker-a']);
      await service.prefetchAdjacentBounds(
          bounds: narrow, zoomBucket: bucket, limit: limit);
    }
    expect(requests, hasLength(1));
    await service.loadMarkersInBounds(
        center: center,
        bounds: narrow,
        zoomBucket: 17,
        limit: 2200,
        filtersKey: 'other');
    expect(requests, hasLength(2));
    await service.loadMarkersInBounds(
        center: center,
        bounds: narrow,
        zoomBucket: 19,
        limit: 2600,
        forceRefresh: true);
    expect(requests, hasLength(3));
  });

  test('a selected margin pin survives a new search until withdrawn', () async {
    var rows = markerMaps;
    BackendApiService().setHttpClient(MockClient((request) async =>
        http.Response(jsonEncode({'success': true, 'data': rows}), 200,
            headers: const {'content-type': 'application/json'})));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.1, 14.55);
    const broad = GeoBounds(south: 46, west: 14.3, north: 46.3, east: 14.9);
    const narrow = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);
    Future<List<ArtMarker>> load(String key) => service.loadMarkersInBounds(
        center: center,
        bounds: broad,
        zoomBucket: 13,
        limit: 100,
        filtersKey: key);
    final first = await load('all');
    final active = [first.first];
    final pin = service
        .forViewportPaint(active,
            bounds: narrow, zoomBucket: 13, limit: 100, filtersKey: 'all')
        .last;
    expect(pin.id, 'cache-marker-b');
    List<ArtMarker> paint() => service.forViewportPaint(active,
        selected: pin,
        bounds: narrow,
        zoomBucket: 13,
        limit: 100,
        filtersKey: 'search');
    expect(paint().map((m) => m.id), ['cache-marker-a', 'cache-marker-b']);
    List<ArtMarker> nearMe() => service.forViewportPaint(const [],
        selected: pin,
        bounds: null,
        zoomBucket: null,
        limit: null,
        filtersKey: 'near');
    expect(nearMe(), [pin], reason: 'scope changes clear the viewport bounds');
    expect(active, hasLength(1));
    expect(
        service.forViewportPaint(first,
            selected: pin,
            bounds: narrow,
            zoomBucket: 13,
            limit: 100,
            filtersKey: 'search'),
        first);

    rows = [markerMaps.first];
    await load('newer');
    expect(paint(), active, reason: 'a complete newer read omitted this pin');
    rows = markerMaps;
    await load('again');
    expect(paint(), hasLength(2));
    service.clearCache();
    expect(paint(), active, reason: 'account reset');
    expect(nearMe(), isEmpty);
    await load('fresh');
    service.notifyMarkerDeleted(pin.id);
    expect(paint(), active, reason: 'socket withdrawal');
    expect(nearMe(), isEmpty);
  });

  test('prefetches one bounded adjacent area without changing active state',
      () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      final qp = request.url.queryParameters;
      final minLat = double.parse(qp['minLat']!);
      final maxLat = double.parse(qp['maxLat']!);
      final minLng = double.parse(qp['minLng']!);
      final maxLng = double.parse(qp['maxLng']!);
      final data = markerMaps.where((marker) {
        final lat = marker['latitude']! as double;
        final lng = marker['longitude']! as double;
        return lat >= minLat && lat <= maxLat && lng >= minLng && lng <= maxLng;
      }).toList(growable: false);
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': data}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.05, 14.45);
    const visible = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);
    const adjacent =
        GeoBounds(south: 46.1, west: 14.6, north: 46.14, east: 14.73);

    final first = await service.loadMarkersInBounds(
      center: center,
      bounds: visible,
      zoomBucket: 13,
      limit: 100,
    );
    await service.prefetchAdjacentBounds(
      bounds: visible,
      zoomBucket: 13,
      limit: 100,
      paddingFraction: 0.45,
    );
    final returned = await service.loadMarkersInBounds(
      center: center,
      bounds: adjacent,
      zoomBucket: 13,
      limit: 100,
    );

    expect(first.map((marker) => marker.id), <String>['cache-marker-a']);
    expect(returned.map((marker) => marker.id), <String>['cache-marker-b']);
    expect(requests, hasLength(2));
    expect(service.lastQueryRadiusKm, 5.0);
  });

  test('deletion removes markers from retained coverage entries', () async {
    BackendApiService().setHttpClient(MockClient((request) async {
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': markerMaps}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.1, 14.55);
    const broad = GeoBounds(south: 46, west: 14.3, north: 46.3, east: 14.9);

    await service.loadMarkersInBounds(center: center, bounds: broad);
    service.notifyMarkerDeleted('cache-marker-a');

    final returned = await service.loadMarkersInBounds(
      center: center,
      bounds: const GeoBounds(
        south: 46,
        west: 14.3,
        north: 46.1,
        east: 14.6,
      ),
    );
    expect(returned.map((marker) => marker.id), <String>[]);
  });

  test('does not treat a limit-sized response as complete coverage', () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': markerMaps}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.1, 14.55);
    const broad = GeoBounds(south: 46, west: 14.3, north: 46.3, east: 14.9);
    const edge = GeoBounds(south: 46.1, west: 14.6, north: 46.14, east: 14.73);

    await service.loadMarkersInBounds(
      center: center,
      bounds: broad,
      limit: 2,
      zoomBucket: 13,
    );
    await service.loadMarkersInBounds(
      center: center,
      bounds: edge,
      limit: 2,
      zoomBucket: 13,
    );

    expect(requests, hasLength(2));
  });

  test('newer empty overlap wins over an older broad snapshot', () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      final data = requests.length == 1
          ? <Map<String, Object?>>[markerMaps.first]
          : <Map<String, Object?>>[];
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': data}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.1, 14.55);
    const broad = GeoBounds(south: 46, west: 14.3, north: 46.3, east: 14.9);
    const refreshed = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);
    const insideRefreshed =
        GeoBounds(south: 46.01, west: 14.31, north: 46.09, east: 14.59);

    await service.loadMarkersInBounds(center: center, bounds: broad);
    await service.loadMarkersInBounds(
      center: center,
      bounds: refreshed,
      forceRefresh: true,
    );
    final result = await service.loadMarkersInBounds(
      center: center,
      bounds: insideRefreshed,
    );

    expect(result, isEmpty);
    expect(requests, hasLength(2));
    expect(await service.loadMarkersInBounds(center: center, bounds: broad),
        isEmpty);
    expect(
        await service.loadMarkersInBounds(
            center: center,
            bounds: const GeoBounds(
                south: 46, west: 14.4, north: 46.13, east: 14.65)),
        isEmpty);
    expect(requests, hasLength(2));
  });

  test('a capped refresh invalidates previously complete coverage', () async {
    var count = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      final rows = switch (++count) {
        1 => [markerMaps.first],
        2 => [markerMaps.last, markerMaps.last],
        _ => <Map<String, Object?>>[],
      };
      return http.Response(jsonEncode({'success': true, 'data': rows}), 200,
          headers: const {'content-type': 'application/json'});
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.1, 14.55);
    const area = GeoBounds(south: 46, west: 14.3, north: 46.3, east: 14.9);
    Future<List<ArtMarker>> load(bool force) => service.loadMarkersInBounds(
        center: center, bounds: area, limit: 2, forceRefresh: force);
    expect(await load(false), hasLength(1));
    expect(await load(true), hasLength(1));
    expect(await load(false), isEmpty);
    expect(count, 3);
  });

  test('older warm reply cannot re-seed coverage after truncation', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      final index = ++requests;
      if (index == 1) {
        entered.complete();
        await release.future;
      }
      final rows = switch (index) {
        1 => [markerMaps.first],
        2 => [markerMaps.last, markerMaps.last],
        _ => <Map<String, Object?>>[],
      };
      return http.Response(jsonEncode({'success': true, 'data': rows}), 200,
          headers: const {'content-type': 'application/json'});
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.1, 14.55);
    const bounds = GeoBounds(south: 46, west: 14.3, north: 46.3, east: 14.9);
    final pending = service.prefetchAdjacentBounds(bounds: bounds, limit: 2);
    await entered.future;
    await service.loadMarkersInBounds(center: center, bounds: bounds, limit: 2);
    release.complete();
    await pending;
    expect(
        await service.loadMarkersInBounds(
            center: center, bounds: bounds, limit: 2),
        isEmpty);
    expect(requests, 3);
  });

  test('a new or moved pin invalidates an empty destination', () async {
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      final rows = ++requests == 1 ? [] : [markerMaps.first];
      return http.Response(jsonEncode({'success': true, 'data': rows}), 200,
          headers: const {'content-type': 'application/json'});
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.05, 14.45);
    const bounds = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);
    expect(await service.loadMarkersInBounds(center: center, bounds: bounds),
        isEmpty);
    service.notifyMarkerUpserted(ArtMarker.fromMap(markerMaps.first));
    expect(service.cachedMarkers, isEmpty);
    expect(await service.loadMarkersInBounds(center: center, bounds: bounds),
        hasLength(1));
    expect(requests, 2);
  });

  test('withdrawn pins are removals for listeners and the paint margin',
      () async {
    final service = MapMarkerService.createForTest();
    final deleted = <String>[];
    final painted = <String>[];
    final removed = service.onMarkerDeleted.listen(deleted.add);
    final created = service.onMarkerCreated.listen((m) => painted.add(m.id));
    addTearDown(removed.cancel);
    addTearDown(created.cancel);
    service.notifyMarkerUpserted(ArtMarker.fromMap({
      ...markerMaps.first,
      'isPublic': false,
    }));
    service.notifyMarkerUpserted(ArtMarker.fromMap({
      ...markerMaps.last,
      'isActive': false,
    }));
    service.debugHandleSocketMarker({...markerMaps.first, 'isActive': false});
    service.debugHandleSocketMarker(
        {...markerMaps.last, 'is_active': false}..remove('isActive'));
    await Future<void>.delayed(Duration.zero);
    expect(deleted, [
      'cache-marker-a',
      'cache-marker-b',
      'cache-marker-a',
      'cache-marker-b'
    ]);
    expect(painted, isEmpty);
  });

  test('late visible reads cannot resurrect a deleted marker', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      requests += 1;
      if (!entered.isCompleted) entered.complete();
      await release.future;
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': [markerMaps.first]
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const bounds = GeoBounds(south: 46, west: 14.3, north: 46.2, east: 14.7);
    final pending = service.loadMarkersInBounds(
      center: const LatLng(46.1, 14.5),
      bounds: bounds,
    );
    await entered.future;
    service.notifyMarkerDeleted('cache-marker-a');
    release.complete();

    expect(await pending, isEmpty);
    await service.loadMarkersInBounds(
      center: const LatLng(46.1, 14.5),
      bounds: bounds,
    );
    expect(requests, 2);
  });

  test('late adjacent prefetch cannot resurrect a deleted marker', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      requests += 1;
      if (!entered.isCompleted) entered.complete();
      await release.future;
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': [markerMaps.first]
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const bounds = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);
    final pending = service.prefetchAdjacentBounds(
      bounds: bounds,
      paddingFraction: 0.3,
    );
    await entered.future;
    service.notifyMarkerDeleted('cache-marker-a');
    release.complete();
    await pending;

    await service.loadMarkersInBounds(
      center: const LatLng(46.05, 14.45),
      bounds: const GeoBounds(
        south: 46,
        west: 14.3,
        north: 46.1,
        east: 14.6,
      ),
    );
    expect(requests, 2);
  });

  test('clearCache rejects a response from the previous account generation',
      () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (!entered.isCompleted) entered.complete();
      await release.future;
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': markerMaps}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    final pending = service.loadMarkersInBounds(
      center: const LatLng(46.1, 14.5),
      bounds: const GeoBounds(
        south: 46,
        west: 14.3,
        north: 46.2,
        east: 14.7,
      ),
    );
    await entered.future;
    service.clearCache();
    release.complete();

    expect(await pending, isEmpty);
  });

  test('a moved existing pin is removed from old coverage and not added anew',
      () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': [markerMaps.first]
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.05, 14.45);
    const oldArea = GeoBounds(south: 46, west: 14.3, north: 46.1, east: 14.6);
    await service.loadMarkersInBounds(center: center, bounds: oldArea);

    final moved = ArtMarker.fromMap(<String, dynamic>{
      ...markerMaps.first,
      'latitude': 47.0,
      'longitude': 16.0,
    });
    service.notifyMarkerUpserted(moved);

    final returned = await service.loadMarkersInBounds(
      center: center,
      bounds: oldArea,
    );
    expect(returned, isEmpty);
    expect(requests, hasLength(2));
  });
}
