import 'dart:async';

import 'dart:math' as math;

import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/telemetry/map_engagement_tracker.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/utils/map_touch_witness.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

class _TapCamera extends Fake implements ml.MapLibreMapController {
  @override
  final onFeatureTapped = <ml.OnFeatureInteractionCallback>[];
  int moves = 0;
  int flights = 0;

  @override
  ml.CameraPosition get cameraPosition => ml.CameraPosition(
        target: const ml.LatLng(46.05, 14.5),
        zoom: 18,
      );

  @override
  Future<bool?> moveCamera(ml.CameraUpdate cameraUpdate) async {
    moves += 1;
    return true;
  }

  @override
  Future<bool?> animateCamera(ml.CameraUpdate cameraUpdate,
      {Duration? duration}) async {
    flights += 1;
    return true;
  }
}

/// A phone's map: a tap is answered by asking what is drawn under it.
class _NativeTapCamera extends _TapCamera {
  List<dynamic> drawn = const <dynamic>[];
  int queries = 0;

  @override
  Future<List> queryRenderedFeaturesInRect(
      Rect rect, List<String> layerIds, String? filter) async {
    queries += 1;
    return drawn;
  }

  @override
  Future<List> getLayerIds() async => <dynamic>['marker-hitbox'];

  // Style setup only: sources, layers and pictures are accepted as they come.
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<Null>.value();
}

/// `map_engaged` ownership: the controller owns every *user* marker tap, so the
/// web feature-tap path (whose follow-up `onMapClick` is suppressed) and the
/// native hit-test path feed one bounded tracker, and nothing programmatic does.
void main() {
  late List<String> engaged;
  late MapEngagementTracker tracker;
  late int rawInteractions;
  late KubusMapController controller;

  ArtMarker marker(
    String id,
    double lat, {
    ArtMarkerType type = ArtMarkerType.streetArt,
  }) =>
      ArtMarker(
        id: id,
        name: 'Marker $id',
        description: 'd',
        position: LatLng(lat, 14.5),
        type: type,
        artworkId: 'artwork-$id',
        createdAt: DateTime(2026, 10, 2),
        createdBy: 'wallet-1',
      );

  KubusMapController build() => KubusMapController(
        ids: const KubusMapControllerIds(
          layers: MapLayersIds(
            markerSourceId: 'markers',
            markerLayerId: 'marker-layer',
            markerHitboxLayerId: 'marker-hitbox',
            markerHitboxImageId: 'marker-hitbox-image',
            markerDotLayerId: 'marker-dot',
            markerPulseLayerId: 'marker-pulse',
            cubeLayerId: 'cube-layer',
            cubeIconLayerId: 'cube-icon-layer',
            locationSourceId: 'location',
            locationLayerId: 'location-layer',
          ),
        ),
        debugTracing: false,
        tapConfig: const KubusMapTapConfig(),
        distance: const Distance(),
        dismissSelectionOnUserGesture: false,
        onUserMarkerInteraction: () {
          rawInteractions += 1;
          tracker.markerOpened();
        },
      );

  test('a detached map releases whoever waits for the camera', () async {
    final waiting = build();
    var done = false;
    unawaited(waiting
        .awaitCameraArrival(const LatLng(45.5, 13.7), 16)
        .then((_) => done = true));
    await Future<void>.delayed(Duration.zero);
    expect(done, isFalse);
    waiting.detachMapController();
    await Future<void>.delayed(Duration.zero);
    expect(done, isTrue);
    waiting.dispose();
  });

  setUp(() {
    engaged = <String>[];
    rawInteractions = 0;
    tracker = MapEngagementTracker(onEngaged: engaged.add);
    controller = build();
    controller.setMarkers(<ArtMarker>[marker('a', 46.05), marker('b', 46.06)]);
  });

  tearDown(() => controller.dispose());

  const point = math.Point<double>(120, 220);
  const coords = <String, double>{'lat': 46.05, 'lng': 14.5};

  testWidgets('a marker behind a control is not chosen by its touch',
      (tester) async {
    MapTouchWitness.watch();
    addTearDown(MapTouchWitness.stop);
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(children: [
        const Positioned.fill(
          child: MapTouchArea(child: ColoredBox(color: Color(0xff000000))),
        ),
        Align(
          alignment: Alignment.topLeft,
          child: GestureDetector(
            onTap: () {},
            child: const ColoredBox(
              color: Color(0xffffffff),
              child: SizedBox(width: 48, height: 48),
            ),
          ),
        ),
      ]),
    ));

    await tester.tapAt(const Offset(24, 24));
    controller.debugHandleMapFeatureTapped(point, coords, 'a');
    expect(rawInteractions, 0);

    await tester.tapAt(const Offset(300, 300));
    controller.debugHandleMapFeatureTapped(point, coords, 'a');
    expect(rawInteractions, 1);
  });

  test('a web feature tap on a marker emits map_engaged once', () {
    controller.debugHandleMapFeatureTapped(point, coords, 'a');

    expect(controller.selectedMarkerId, 'a');
    expect(engaged, <String>['marker_open']);
  });

  test('the suppressed map click that follows does not emit a duplicate',
      () async {
    controller.debugHandleMapFeatureTapped(point, coords, 'a');
    expect(rawInteractions, 1);

    // Same gesture: MapLibre delivers onMapClick right after the feature tap
    // and MapTapGating swallows it.
    await controller.handleMapClick(const math.Point<double>(124, 224),
        isWeb: true);

    expect(rawInteractions, 1);
    expect(engaged, <String>['marker_open']);
    expect(controller.selectedMarkerId, 'a',
        reason: 'the suppressed click must not dismiss the opened marker');
  });

  test('a second marker tap in the same session does not emit again', () {
    controller.debugHandleMapFeatureTapped(point, coords, 'a');
    controller.debugHandleMapFeatureTapped(
      point,
      const <String, double>{'lat': 46.06, 'lng': 14.5},
      'b',
    );

    expect(controller.selectedMarkerId, 'b');
    expect(engaged, <String>['marker_open'], reason: 'tracker is once-only');
  });

  test('a cluster tap is a deliberate interaction too', () {
    controller.debugHandleMapFeatureTapped(
      point,
      coords,
      '${const KubusMapTapConfig().clusterIdPrefix}cluster-1',
    );

    expect(engaged, <String>['marker_open']);
  });

  test('a crowd stack tap opens its current records without a camera move', () {
    final building =
        marker('building-z', 46.05, type: ArtMarkerType.institution);
    final muralA = marker('mural-a', 46.051);
    final muralB = marker('mural-b', 46.052);
    const stackId = 'cluster:crowd:building-z|mural-a|mural-b|omitted';
    final map = _TapCamera();
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[building, muralB, muralA]);
    controller.setRenderedCrowdStackMemberIds(<String, List<String>>{
      stackId: <String>['mural-b', 'omitted', 'building-z', 'mural-a'],
    });
    final cameraBefore = controller.camera;

    controller.debugHandleMapFeatureTapped(point, coords, stackId);

    expect(controller.selectionState.selectedMarkerId, 'building-z');
    expect(
      controller.selectionState.stackedMarkers.map((item) => item.id),
      <String>['building-z', 'mural-a', 'mural-b'],
      reason:
          'the pager follows current cluster member IDs in building/id order',
    );
    expect(controller.camera.center, cameraBefore.center);
    expect(controller.camera.zoom, cameraBefore.zoom);
    expect(map.moves, 0);
    expect(map.flights, 0);
    expect(engaged, <String>['marker_open']);
  });

  test('string member IDs open a crowd pager and survive a map refresh', () {
    final building =
        marker('building-z', 46.05, type: ArtMarkerType.institution);
    final muralA = marker('mural-a', 46.051);
    final muralB = marker('mural-b', 46.052);
    const stackId = 'cluster:crowd:building-z|mural-a|mural-b';
    controller.attachMapController(_TapCamera());
    controller.setMarkers(<ArtMarker>[building, muralB, muralA]);

    controller.debugHandleMapFeatureTapped(
      point,
      coords,
      stackId,
      clusterMemberIds: '["mural-b","building-z","mural-a"]',
    );
    controller.handleCameraMove(
      const ml.CameraPosition(target: ml.LatLng(46.06, 14.51), zoom: 19),
    );
    controller.setMarkers(
      <ArtMarker>[building],
      crowdPagerCandidates: <ArtMarker>[building, muralA, muralB],
    );

    expect(controller.selectionState.selectedMarkerId, 'building-z');
    expect(
      controller.selectionState.stackedMarkers.map((item) => item.id),
      <String>['building-z', 'mural-a', 'mural-b'],
      reason: 'camera-driven data refreshes retain the open pager records',
    );
  });

  test('a tap on a phone opens the whole crowd pager without a camera move',
      () async {
    final building =
        marker('building-z', 46.05, type: ArtMarkerType.institution);
    final muralA = marker('mural-a', 46.051);
    final muralB = marker('mural-b', 46.052);
    final map = _NativeTapCamera()
      ..drawn = <dynamic>[
        <String, dynamic>{
          'properties': <String, dynamic>{
            'kind': 'cluster',
            'id': 'cluster:crowd:building-z|mural-a|mural-b',
            'lat': 46.051,
            'lng': 14.5,
            'clusterMemberIds': '["mural-b","building-z","mural-a"]',
          },
        },
      ];
    controller.attachMapController(map);
    await controller.handleStyleLoaded(
      themeSpec: const MapLayersThemeSpec(
        locationFill: Color(0xFF1F5FD0),
        locationStroke: Color(0xFFF4F5F2),
      ),
    );
    controller.setMarkers(<ArtMarker>[building, muralB, muralA]);
    map
      ..moves = 0
      ..flights = 0;

    await controller.handleMapClick(point, isWeb: false);

    expect(map.queries, 1, reason: 'the native path asked the map');
    expect(controller.hasCrowdPager, isTrue);
    expect(
      controller.selectionState.stackedMarkers.map((item) => item.id),
      <String>['building-z', 'mural-a', 'mural-b'],
    );
    expect(map.moves, 0);
    expect(map.flights, 0);
    expect(engaged, <String>['marker_open']);
  });

  test('a member refused by the current marker list leaves the pager', () {
    final building = marker('building', 46.05, type: ArtMarkerType.institution);
    final muralA = marker('mural-a', 46.051);
    final muralB = marker('mural-b', 46.052);
    const stackId = 'cluster:crowd:building|mural-a|mural-b';
    controller.setMarkers(<ArtMarker>[building, muralA, muralB]);
    controller.debugHandleMapFeatureTapped(point, coords, stackId);

    controller.setMarkers(<ArtMarker>[building, muralA]);

    expect(
      controller.selectedMarkerStack.map((item) => item.id),
      <String>['building', 'mural-a'],
      reason: 'a filter or deletion must not reuse a stale record',
    );

    controller.setMarkers(<ArtMarker>[building]);

    expect(controller.selectedMarkerStack.map((item) => item.id),
        <String>['building']);
    expect(controller.hasCrowdPager, isFalse);
  });

  test('removing the selected member advances to the next pager member', () {
    final building = marker('building', 46.05, type: ArtMarkerType.institution);
    final muralA = marker('mural-a', 46.051);
    final muralB = marker('mural-b', 46.052);
    const stackId = 'cluster:crowd:building|mural-a|mural-b';
    controller.setMarkers(<ArtMarker>[building, muralA, muralB]);
    controller.debugHandleMapFeatureTapped(point, coords, stackId);

    controller.setMarkers(<ArtMarker>[muralA, muralB]);

    expect(controller.selectedMarkerId, 'mural-a');
    expect(
      controller.selectedMarkerStack.map((item) => item.id),
      <String>['mural-a', 'mural-b'],
    );
  });

  test('an account change closes the active crowd pager', () {
    final previousAccount = AccountIdentity.accountKey;
    AccountIdentity.setAccountKey('pager-owner-a');
    final building = marker('building', 46.05, type: ArtMarkerType.institution);
    final mural = marker('mural-a', 46.051);
    controller.setMarkers(<ArtMarker>[building, mural]);
    controller.debugHandleMapFeatureTapped(
      point,
      coords,
      'cluster:crowd:building|mural-a',
    );

    AccountIdentity.setAccountKey('pager-owner-b');
    AccountIdentity.notifyListenersChanged();

    expect(controller.selectedMarkerId, isNull);
    expect(controller.selectedMarkerStack, isEmpty);
    AccountIdentity.setAccountKey(previousAccount);
  });

  test('programmatic selection never emits', () {
    controller.selectMarker(marker('a', 46.05));

    expect(controller.selectedMarkerId, 'a');
    expect(rawInteractions, 0);
    expect(engaged, isEmpty);
  });

  test('an unusable feature tap is not an interaction', () {
    controller.debugHandleMapFeatureTapped(null, coords, 'a');
    controller.debugHandleMapFeatureTapped(point, null, 'a');
    controller.debugHandleMapFeatureTapped(point, coords, '');

    expect(rawInteractions, 0);
  });

  test('a web background click is not a marker interaction', () async {
    await controller.handleMapClick(point, isWeb: true);

    expect(rawInteractions, 0);
    expect(engaged, isEmpty);
  });
}
