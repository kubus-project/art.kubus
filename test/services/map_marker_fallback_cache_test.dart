import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/map_data_controller.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const markerId = 'synthetic-public-marker-1';
  const artworkId = 'synthetic-artwork-1';

  Map<String, Object?> markerJson() => <String, Object?>{
        'id': markerId,
        'name': 'Synthetic public marker',
        'description': 'Local cache fixture',
        'latitude': 46.0569,
        'longitude': 14.5058,
        'markerType': 'artwork',
        'artworkId': artworkId,
        'createdAt': '2026-10-23T00:00:00.000Z',
        'createdBy': 'synthetic-test',
        'isPublic': true,
        'isActive': true,
      };

  http.Response markerListResponse() => http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <Map<String, Object?>>[markerJson()],
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );

  http.Response singleMarkerResponse() => http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': markerJson()}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );

  void enterIpfsFallback() {
    final fallback = PublicFallbackService();
    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
      fallback.recordBackendFailure(notify: false);
    }
    expect(fallback.isIpfsFallbackMode, isTrue);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PublicFallbackService().resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    // A session that ends drops the markers read before; the tests are guests.
    AccountSessionFixture.start();
    AccountSessionFixture.end();
  });

  tearDown(() async {
    AccountSessionFixture.end();
    BackendApiService().setHttpClient(http.Client());
    await PublicFallbackService().resetForTesting();
  });

  test(
      'failed filter requests signal each caller and retry preserves cache semantics',
      () async {
    var fail = false;
    BackendApiService().setHttpClient(MockClient((request) async =>
        fail ? http.Response('{}', 400) : markerListResponse()));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.0569, 14.5058);
    const bounds = GeoBounds(south: 46, west: 14.4, north: 46.1, east: 14.6);
    var errors = 0;
    Future<List<ArtMarker>> radius() => service.loadMarkers(
        center: center, forceRefresh: true, onFailure: () => errors++);
    Future<List<ArtMarker>> area() => service.loadMarkersInBounds(
        center: center,
        bounds: bounds,
        forceRefresh: true,
        onFailure: () => errors++);
    expect(await radius(), hasLength(1));
    fail = true;
    final cached = await Future.wait([radius(), radius()]);
    expect(cached.every((r) => r.single.id == markerId), isTrue);
    expect(errors, 2);
    await area();
    expect(errors, 3);
    fail = false;
    expect(await area(), hasLength(1));
    expect(errors, 3);
  });

  test('a server that is away is a failed read, not an empty map', () async {
    // The public snapshot holds no markers and answers with an empty list.
    BackendApiService()
        .setHttpClient(MockClient((request) async => http.Response('{}', 503)));
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.0569, 14.5058);
    const bounds = GeoBounds(south: 46, west: 14.4, north: 46.1, east: 14.6);
    var errors = 0;
    expect(
        await service.loadMarkersInBounds(
            center: center, bounds: bounds, onFailure: () => errors++),
        isEmpty);
    expect(errors, 1);
    await PublicFallbackService().resetForTesting();
    expect(
        await service.loadMarkers(
            center: center, radiusKm: 5, onFailure: () => errors++),
        isEmpty);
    expect(errors, 2);
  });

  test('a marker written without an answer is found by the second try',
      () async {
    final own = <String, Object?>{
      ...markerJson(),
      'metadata': {'clientNonce': 'nonce-1'},
    };
    var writes = 0;
    BackendApiService().setAuthTokenForTesting('synthetic-token');
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') writes++;
      return http.Response(
          jsonEncode({
            'success': true,
            'data': [own],
          }),
          200,
          headers: const {'content-type': 'application/json'});
    }));
    Future<ArtMarker?> send(String nonce) =>
        MapMarkerService.createForTest().createMarker(
          location: const LatLng(46.0569, 14.5058),
          title: 'Fox',
          description: '',
          type: ArtMarkerType.streetArt,
          artworkId: artworkId,
          metadata: {'clientNonce': nonce},
        );
    expect((await send('nonce-1'))?.id, markerId);
    // Somebody else's marker for that work is still refused.
    expect(await send('nonce-2'), isNull);
    expect(writes, 0);
  });

  for (final linked in [true, false]) {
    test(
        'options changed after a lost answer are saved by the second try, '
        '${linked ? 'with' : 'without'} a work', () async {
      Map<String, Object?>? stored;
      var answers = false;
      var updatesWork = false;
      final updates = <Map<String, dynamic>>[];
      BackendApiService().setAuthTokenForTesting('synthetic-token');
      BackendApiService().setHttpClient(MockClient((request) async {
        http.Response json(Object? data) =>
            http.Response(jsonEncode({'success': true, 'data': data}), 200,
                headers: const {'content-type': 'application/json'});
        if (request.method == 'POST' &&
            request.url.path.endsWith('/art-markers')) {
          // The server keeps the first one for a repeated nonce.
          stored ??= <String, Object?>{
            ...markerJson(),
            ...jsonDecode(request.body) as Map<String, dynamic>,
            'id': markerId,
            'description': 'Tidied by the server',
          };
          return answers ? json(stored) : http.Response('{}', 500);
        }
        if (request.method == 'PUT') {
          if (!updatesWork) return http.Response('{}', 500);
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          updates.add(body);
          stored = {...stored!, ...body, 'id': markerId};
          return json(stored);
        }
        if (!answers) return http.Response('{}', 500);
        return json([if (stored != null) stored]);
      }));
      final service = MapMarkerService.createForTest();
      final shown = <ArtMarker>[];
      final listening = service.onMarkerCreated.listen(shown.add);
      addTearDown(listening.cancel);
      Future<ArtMarker?> send({required bool near, required double radius}) =>
          service.createMarker(
            location: const LatLng(46.0569, 14.5058),
            title: 'Fox',
            description: '',
            type: near ? ArtMarkerType.artwork : ArtMarkerType.experience,
            artworkId: linked ? artworkId : null,
            isActive: true,
            requiresProximity: near,
            activationRadius: radius,
            metadata: {'clientNonce': 'nonce-lost'},
          );

      expect(await send(near: true, radius: 50), isNull);
      answers = true;
      await PublicFallbackService().resetForTesting();
      // Changes that could not be saved are not reported as saved.
      expect(await send(near: false, radius: 120), isNull);
      expect(shown, isEmpty);
      updatesWork = true;
      await PublicFallbackService().resetForTesting();
      final saved = await send(near: false, radius: 120);
      expect(saved?.id, markerId);
      expect(saved?.requiresProximity, isFalse);
      expect(saved?.activationRadius, 120);
      expect(saved?.type, ArtMarkerType.experience);
      expect(updates, hasLength(1));
      expect(updates.single['metadata']['clientNonce'], 'nonce-lost');
      expect(updates.single.keys, isNot(contains('description')));
    });
  }

  test(
    'radius and bounds caches do not expose markers in IPFS fallback',
    () async {
      final requests = <Uri>[];
      BackendApiService().setHttpClient(
        MockClient((request) async {
          requests.add(request.url);
          return markerListResponse();
        }),
      );
      final service = MapMarkerService.createForTest();
      const center = LatLng(46.0569, 14.5058);
      const bounds = GeoBounds(
        south: 46.0,
        west: 14.4,
        north: 46.1,
        east: 14.6,
      );

      expect(
        await service.loadMarkers(center: center, radiusKm: 5),
        hasLength(1),
      );
      expect(
        await service.loadMarkersInBounds(center: center, bounds: bounds),
        hasLength(1),
      );
      expect(requests, hasLength(2));
      expect(service.cachedMarkers, hasLength(1));

      enterIpfsFallback();

      expect(await service.loadMarkers(center: center, radiusKm: 5), isEmpty);
      expect(
        await service.loadMarkersInBounds(center: center, bounds: bounds),
        isEmpty,
      );
      expect(service.cachedMarkers, isEmpty);
      expect(requests, hasLength(2));
      expect(service.debugStats.cacheHits, 0);
    },
  );

  test(
    'marker cache and artwork relations are withheld in IPFS fallback',
    () async {
      final requests = <Uri>[];
      BackendApiService().setHttpClient(
        MockClient((request) async {
          requests.add(request.url);
          if (request.url.path.endsWith('/$markerId')) {
            return singleMarkerResponse();
          }
          return markerListResponse();
        }),
      );
      final controller = MapDataController();

      expect(await controller.getArtMarkerById(markerId), isNotNull);
      expect(await controller.getArtMarkersForDirectTarget(artworkId),
          hasLength(1));
      expect(requests, hasLength(2));

      enterIpfsFallback();

      expect(await controller.getArtMarkerById(markerId), isNull);
      await expectLater(
          controller.getArtMarkersForDirectTarget(artworkId), throwsStateError);
      expect(requests, hasLength(2));
      expect(controller.debugStats.markerByIdCacheHits, 0);
    },
  );

  test('direct marker entry rechecks a moved pin despite a warm cache',
      () async {
    var lat = 46.0;
    BackendApiService().setHttpClient(MockClient((request) async {
      expect(request.headers.containsKey('authorization'), isFalse);
      return http.Response(
        jsonEncode({'data': markerJson()..['latitude'] = lat}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));
    final controller = MapDataController();
    expect(
        (await controller.getArtMarkerById(markerId))?.position.latitude, lat);
    lat = 46.1;
    final moved = await controller.getArtMarkerForDirectTarget(markerId);
    expect(moved?.position.latitude, lat);
  });

  test('private-aware marker caches do not cross account changes', () async {
    final controller = MapDataController();
    final service = MapMarkerService.createForTest();
    final authHeaders = <String?>[];
    var requestNumber = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      requestNumber += 1;
      final auth = request.headers['Authorization'];
      authHeaders.add(auth);
      final owner = requestNumber <= 2 ? 'owner-a' : 'owner-b';
      final row = markerJson()..['name'] = '$owner marker';
      if (request.url.path.endsWith('/$markerId')) {
        return http.Response(
          jsonEncode(<String, Object?>{'data': row}),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <Map<String, Object?>>[row],
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));

    AccountSessionFixture.start(accountId: 'owner-a');
    expect(
        (await controller.getArtMarkerById(markerId))?.name, 'owner-a marker');
    const center = LatLng(46.0569, 14.5058);
    expect((await service.loadMarkers(center: center)).single.name,
        'owner-a marker');

    AccountSessionFixture.start(accountId: 'owner-b');
    expect(
        (await controller.getArtMarkerById(markerId))?.name, 'owner-b marker');
    expect((await service.loadMarkers(center: center)).single.name,
        'owner-b marker');

    expect(authHeaders, hasLength(4));
    expect(authHeaders[0], startsWith('Bearer e30.'));
    expect(authHeaders[1], startsWith('Bearer e30.'));
    expect(authHeaders[0], isNot(authHeaders[2]));
    expect(authHeaders[1], isNot(authHeaders[3]));
  });

  for (final status in [429, 503]) {
    final after = status == 429 ? 'waits out its window' : 'reads again';
    test('direct relation preserves $status and $after', () async {
      var fail = true;
      var requests = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        requests++;
        return fail ? http.Response('{}', status) : markerListResponse();
      }));
      final controller = MapDataController();
      final id = '$artworkId-$status';
      final preserved = throwsA(isA<BackendApiRequestException>()
          .having((error) => error.statusCode, 'statusCode', status));
      await expectLater(controller.getArtMarkersForDirectTarget(id), preserved);
      fail = false;
      if (status == 429) {
        await expectLater(
            controller.getArtMarkersForDirectTarget(id), preserved);
        expect(requests, 1);
        return;
      }
      expect(await controller.getArtMarkersForDirectTarget(id), hasLength(1));
    });
  }

  test('fallback mode cannot confirm an empty direct relation', () async {
    enterIpfsFallback();
    await expectLater(
        MapDataController().getArtMarkersForDirectTarget(artworkId),
        throwsStateError);
  });

  test('direct artwork entry rechecks a withdrawn relation', () async {
    var listed = true;
    BackendApiService().setHttpClient(MockClient((request) async {
      expect(request.headers.containsKey('authorization'), isFalse);
      return listed
          ? markerListResponse()
          : http.Response('{"data":[]}', 200,
              headers: const {'content-type': 'application/json'});
    }));
    final controller = MapDataController();
    expect(
        await controller.getArtMarkersForDirectTarget(artworkId), hasLength(1));
    listed = false;
    expect(await controller.getArtMarkersForDirectTarget(artworkId), isEmpty);
  });

  test('socket and local marker upserts are withheld in IPFS fallback',
      () async {
    BackendApiService().setHttpClient(
      MockClient((_) async => markerListResponse()),
    );
    final service = MapMarkerService.createForTest();
    const center = LatLng(46.0569, 14.5058);
    await service.loadMarkers(center: center, radiusKm: 5);

    final emitted = <ArtMarker>[];
    final subscription = service.onMarkerCreated.listen(emitted.add);
    Map<String, dynamic> socketMarker(String id) => <String, dynamic>{
          'id': id,
          'name': 'Synthetic socket marker',
          'latitude': center.latitude,
          'longitude': center.longitude,
          'markerType': 'artwork',
          'createdAt': '2026-10-23T00:00:00.000Z',
          'createdBy': 'synthetic-test',
          'isPublic': true,
          'isActive': true,
        };

    service.debugHandleSocketMarker(socketMarker('synthetic-live-socket'));
    await Future<void>.delayed(Duration.zero);
    expect(
        emitted.map((marker) => marker.id), <String>['synthetic-live-socket']);

    enterIpfsFallback();
    service.debugHandleSocketMarker(socketMarker('synthetic-fallback-socket'));
    service.notifyMarkerUpserted(
      ArtMarker.fromMap(socketMarker('synthetic-fallback-local')),
    );
    await Future<void>.delayed(Duration.zero);

    expect(
        emitted.map((marker) => marker.id), <String>['synthetic-live-socket']);
    expect(service.cachedMarkers, isEmpty);

    await PublicFallbackService().resetForTesting();
    expect(
      service.cachedMarkers.map((marker) => marker.id),
      isNot(contains('synthetic-fallback-socket')),
    );
    expect(
      service.cachedMarkers.map((marker) => marker.id),
      isNot(contains('synthetic-fallback-local')),
    );
    await subscription.cancel();
  });
}
