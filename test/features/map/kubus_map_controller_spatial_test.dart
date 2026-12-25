import 'dart:math' as math;

import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/shared/map_marker_collision_config.dart';
import 'package:art_kubus/features/map/shared/map_marker_lod.dart';
import 'package:art_kubus/features/map/shared/map_screen_constants.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

class _ZoomMap extends Fake implements ml.MapLibreMapController {
  _ZoomMap({
    this.zoom = 4,
    this.tilt = 0,
    this.projectedPointsByLatitude = const <double, math.Point<double>>{},
  });

  final double zoom;
  final double tilt;
  final Map<double, math.Point<double>> projectedPointsByLatitude;
  final math.Point<double> projectedPoint = const math.Point<double>(100, 100);

  @override
  ml.CameraPosition get cameraPosition => ml.CameraPosition(
        target: const ml.LatLng(53, 14),
        zoom: zoom,
        tilt: tilt,
      );

  @override
  final onFeatureTapped = <ml.OnFeatureInteractionCallback>[];
  int jumps = 0, flights = 0;
  @override
  Future<bool?> moveCamera(ml.CameraUpdate cameraUpdate) async {
    jumps++;
    return true;
  }

  @override
  Future<bool?> animateCamera(ml.CameraUpdate cameraUpdate,
      {Duration? duration}) async {
    flights++;
    return true;
  }

  @override
  Future<List> getLayerIds() async => <dynamic>[];

  @override
  Future<math.Point<double>> toScreenLocation(ml.LatLng latLng) async =>
      projectedPointsByLatitude[latLng.latitude] ?? projectedPoint;
}

/// Wave 5B: the selected marker is a map invariant, not a UI state. These
/// tests pin the controller side of it (the screens' viewport-refresh side is
/// covered by markersPreservedAcrossViewportRefresh).
void main() {
  late KubusMapController controller;
  late List<KubusMarkerSelectionState> selectionChanges;
  late int styleUpdates;
  late int markerInteractions;

  ArtMarker marker(
    String id,
    double lat, {
    double lng = 14.5,
    ArtMarkerType type = ArtMarkerType.artwork,
  }) =>
      ArtMarker(
        id: id,
        name: 'Marker $id',
        description: 'd',
        position: LatLng(lat, lng),
        type: type,
        artworkId: 'artwork-$id',
        createdAt: DateTime(2026, 10, 3),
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
        onSelectionChanged: (state) => selectionChanges.add(state),
        onUserMarkerInteraction: () => markerInteractions += 1,
        onRequestMarkerLayerStyleUpdate: () => styleUpdates += 1,
      );

  setUp(() {
    selectionChanges = <KubusMarkerSelectionState>[];
    styleUpdates = 0;
    markerInteractions = 0;
    controller = build();
  });

  tearDown(() => controller.dispose());
  test('opening frame preserves follow but the first real pan cancels it', () {
    final map = _ZoomMap();
    controller.attachMapController(map);
    controller.handleCameraMove(map.cameraPosition);
    expect(controller.autoFollow, isTrue);
    controller.handleCameraMove(
        const ml.CameraPosition(target: ml.LatLng(53, 13), zoom: 4));
    expect(controller.autoFollow, isFalse);
  });
  test('a camera move with no duration jumps instead of flying', () async {
    final map = _ZoomMap();
    controller.attachMapController(map);
    controller.setReduceMotion(true);
    // The same zoom: only the marker moves out from under its card.
    await controller.animateTo(const LatLng(46, 14),
        zoom: 4, duration: Duration.zero);
    expect(map.jumps, 1);
    expect(map.flights, 0);
  });
  test('reduced world zoom jumps without replaying marker selection', () async {
    final map = _ZoomMap();
    controller.attachMapController(map);
    controller.setReduceMotion(true);
    await controller.animateTo(const LatLng(46, 14), zoom: 2);
    expect(map.jumps, 1);
    expect(map.flights, 0);
    expect(selectionChanges, isEmpty);
    controller.setReduceMotion(false);
    await controller.animateTo(const LatLng(46, 14), zoom: 4);
    expect(map.flights, 1);
  });

  test('native fallback selects within the bottom anchored z18 hitbox',
      () async {
    final map = _ZoomMap(zoom: 18);
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[marker('hit', 46.05)]);

    await controller.handleMapClick(
      const math.Point<double>(100, 40),
      isWeb: false,
    );

    expect(controller.selectedMarkerId, 'hit');
  });

  test('native fallback unions the z18 hitbox with its previous radius',
      () async {
    final map = _ZoomMap(zoom: 18);
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[marker('hit', 46.05)]);

    await controller.handleMapClick(
      const math.Point<double>(100, 110),
      isWeb: false,
    );
    expect(controller.selectedMarkerId, 'hit');

    controller.dismissSelection();
    await controller.handleMapClick(
      const math.Point<double>(100, 130),
      isWeb: false,
    );

    expect(controller.selectedMarkerId, isNull);
  });

  test('native fallback keeps taps inside the original z11 radius', () async {
    final map = _ZoomMap(zoom: 11);
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[marker('hit', 46.05)]);

    await controller.handleMapClick(
      const math.Point<double>(100, 111),
      isWeb: false,
    );

    expect(controller.selectedMarkerId, 'hit');
  });

  test('native fallback resolves equal-distance ties by visible draw order',
      () async {
    final map = _ZoomMap(zoom: 18);
    controller.attachMapController(map);
    final a = marker('a', 46.05);
    final b = marker('b', 46.06);
    controller.setMarkers(<ArtMarker>[a, b]);
    controller.selectMarker(a);

    await controller.handleMapClick(
      const math.Point<double>(100, 99),
      isWeb: false,
    );
    expect(controller.selectedMarkerId, 'a');

    controller.dismissSelection();
    await controller.handleMapClick(
      const math.Point<double>(100, 99),
      isWeb: false,
    );
    expect(controller.selectedMarkerId, 'b');
  });

  test('native fallback follows the renderer pitch threshold', () async {
    final threshold = MapScreenConstants.cubePitchThreshold;
    final a = marker('a', 46.05);
    final b = marker('b', 46.06);
    final map = _ZoomMap(
      zoom: 18,
      tilt: threshold - 1,
      projectedPointsByLatitude: <double, math.Point<double>>{
        46.05: const math.Point<double>(100, 99),
        46.06: const math.Point<double>(100, 101),
      },
    );
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[a, b]);
    controller.selectMarker(a);

    await controller.handleMapClick(
      const math.Point<double>(100, 100),
      isWeb: false,
    );
    expect(controller.selectedMarkerId, 'a');

    controller.handleCameraMove(
      ml.CameraPosition(
        target: const ml.LatLng(53, 14),
        zoom: 18,
        tilt: threshold + 1,
      ),
    );
    await controller.handleMapClick(
      const math.Point<double>(100, 100),
      isWeb: false,
    );

    expect(controller.selectedMarkerId, 'b');
  });

  test('native isometric equal-Y ties favor earlier source order', () async {
    final a = marker('a', 46.05);
    final b = marker('b', 46.06);
    final map = _ZoomMap(
      zoom: 18,
      tilt: MapScreenConstants.cubePitchThreshold + 1,
      projectedPointsByLatitude: <double, math.Point<double>>{
        46.05: const math.Point<double>(101, 100),
        46.06: const math.Point<double>(99, 100),
      },
    );
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[b, a]);
    controller.selectMarker(a);

    await controller.handleMapClick(
      const math.Point<double>(100, 100),
      isWeb: false,
    );

    expect(controller.selectedMarkerId, 'b');
  });

  test('native isometric ties compare whole screen rows like the renderer',
      () async {
    // B is earlier in the source and a quarter pixel higher, A is later and a
    // quarter pixel lower: both round to row 100, so the renderer draws the
    // earlier B on top.
    final a = marker('a', 46.05);
    final b = marker('b', 46.06);
    final map = _ZoomMap(
      zoom: 18,
      tilt: MapScreenConstants.cubePitchThreshold + 1,
      projectedPointsByLatitude: <double, math.Point<double>>{
        46.05: const math.Point<double>(100, 100.25),
        46.06: const math.Point<double>(100, 99.75),
      },
    );
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[b, a]);
    controller.selectMarker(a);

    await controller.handleMapClick(
      const math.Point<double>(100, 100),
      isWeb: false,
    );

    expect(controller.selectedMarkerId, 'b');
  });

  test('native fallback keeps selected hidden types and skips unselected ones',
      () async {
    final map = _ZoomMap(zoom: 18);
    final hidden = marker('hidden-event', 46.05, type: ArtMarkerType.event);
    controller.attachMapController(map);
    controller.setMarkers(<ArtMarker>[hidden]);
    controller.setMarkerTypeVisibility(
      const <ArtMarkerType, bool>{ArtMarkerType.event: false},
    );
    controller.selectMarker(hidden);

    expect(
      controller.buildRenderedMarkers().map((entry) => entry.marker.id),
      contains('hidden-event'),
    );

    await controller.handleMapClick(
      const math.Point<double>(100, 100),
      isWeb: false,
    );

    expect(markerInteractions, 1);
    controller.dismissSelection();
    markerInteractions = 0;
    expect(controller.buildRenderedMarkers(), isEmpty);

    await controller.handleMapClick(
      const math.Point<double>(100, 100),
      isWeb: false,
    );

    expect(markerInteractions, 0);
    expect(controller.selectedMarkerId, isNull);
  });

  test('native fallback size interpolates continuously at z17.9', () {
    const point = math.Point<double>(100, 100);
    const zoom = 17.9;
    final fractionalRect = MapMarkerCollisionConfig.hitboxRectForProjectedPoint(
      point,
      zoom,
      web: false,
    );
    expect(fractionalRect.height, closeTo(112.67424, 0.0001));
    expect(fractionalRect.top, closeTo(point.y - 112.67424, 0.0001));
  });

  test('individual hit rectangle follows painted badge bounds at all LODs', () {
    const point = math.Point<double>(100, 100);
    for (final web in <bool>[false, true]) {
      for (final zoom in <double>[3, 5.75, 6, 12]) {
        final rect = MapMarkerCollisionConfig.hitboxRectForProjectedPoint(
          point,
          zoom,
          web: web,
        );
        final scale = MapMarkerStyleConfig.symbolScale(zoom);
        final far = zoom < KubusMarkerLod.blendStartZoom;
        final flatTop = point.y -
            (far ? MapMarkerStyleConfig.symbolBaseSizePx - (137 / 3) : 44.0) *
                scale;
        final flatBottom = point.y -
            (far ? MapMarkerStyleConfig.symbolBaseSizePx - (163 / 3) : 0.0) *
                scale;
        final cubeTop = point.y -
            (far ? MapMarkerStyleConfig.symbolBaseSizePx - (137 / 3) : 44.0) *
                scale *
                MapMarkerStyleConfig.pitchedSymbolScale;
        final cubeBottom = point.y -
            (far ? MapMarkerStyleConfig.symbolBaseSizePx - (163 / 3) : 0.0) *
                scale *
                MapMarkerStyleConfig.pitchedSymbolScale;

        expect(rect.top, lessThanOrEqualTo(flatTop),
            reason: 'flat top at z$zoom, web=$web');
        expect(rect.bottom, greaterThanOrEqualTo(flatBottom),
            reason: 'flat bottom at z$zoom, web=$web');
        expect(rect.top, lessThanOrEqualTo(cubeTop),
            reason: 'cube top at z$zoom, web=$web');
        expect(rect.bottom, greaterThanOrEqualTo(cubeBottom),
            reason: 'cube bottom at z$zoom, web=$web');
        expect(rect.bottom, closeTo(point.y, 0.001),
            reason: 'no hit area below the painted anchor at z$zoom, web=$web');
      }
    }
  });

  test('a marker refresh that still contains the selection keeps it', () {
    controller.setMarkers(<ArtMarker>[marker('a', 46.05), marker('b', 46.06)]);
    controller.selectMarker(marker('a', 46.05));
    expect(controller.selectedMarkerId, 'a');

    // A viewport refresh delivers new instances of the same records.
    controller.setMarkers(<ArtMarker>[
      marker('a', 46.05),
      marker('b', 46.06),
      marker('c', 46.07),
    ]);

    expect(controller.selectedMarkerId, 'a');
    expect(controller.selectedMarkerData?.id, 'a');
  });

  test('a refresh that drops the selected record clears the selection', () {
    controller.setMarkers(<ArtMarker>[marker('a', 46.05), marker('b', 46.06)]);
    controller.selectMarker(marker('a', 46.05));

    controller.setMarkers(<ArtMarker>[marker('b', 46.06)]);

    // The screens carry the selected marker across bounds refreshes, so this
    // only happens when the record really no longer exists.
    expect(controller.selectedMarkerId, isNull);
  });

  test('hiding the selected marker\'s layer does not hide the selection', () {
    controller.setMarkers(<ArtMarker>[
      marker('a', 46.05, type: ArtMarkerType.event),
      marker('b', 46.06),
    ]);
    controller.selectMarker(marker('a', 46.05, type: ArtMarkerType.event));

    controller.setMarkerTypeVisibility(<ArtMarkerType, bool>{
      ArtMarkerType.event: false,
    });

    final rendered =
        controller.buildRenderedMarkers().map((m) => m.marker.id).toList();
    expect(rendered, contains('a'),
        reason: 'the selected marker stays rendered');
    expect(rendered, contains('b'));
    expect(controller.selectedMarkerId, 'a');
  });

  test('a hidden layer still hides every marker that is not selected', () {
    controller.setMarkers(<ArtMarker>[
      marker('a', 46.05, type: ArtMarkerType.event),
      marker('b', 46.06, type: ArtMarkerType.event),
      marker('c', 46.07),
    ]);
    controller.selectMarker(marker('a', 46.05, type: ArtMarkerType.event));
    controller.setMarkerTypeVisibility(<ArtMarkerType, bool>{
      ArtMarkerType.event: false,
    });

    final rendered =
        controller.buildRenderedMarkers().map((m) => m.marker.id).toSet();
    expect(rendered, <String>{'a', 'c'});
  });

  test('once the selection is dismissed its hidden layer hides it again', () {
    controller.setMarkers(<ArtMarker>[
      marker('a', 46.05, type: ArtMarkerType.event),
      marker('c', 46.07),
    ]);
    controller.selectMarker(marker('a', 46.05, type: ArtMarkerType.event));
    controller.setMarkerTypeVisibility(<ArtMarkerType, bool>{
      ArtMarkerType.event: false,
    });
    controller.dismissSelection();

    expect(
      controller.buildRenderedMarkers().map((m) => m.marker.id),
      <String>['c'],
    );
  });

  test('selecting asks for a restyle so the badge opacity pins the selection',
      () {
    controller.setMarkers(<ArtMarker>[marker('a', 46.05)]);
    final before = styleUpdates;

    controller.selectMarker(marker('a', 46.05));

    expect(styleUpdates, greaterThan(before));
    expect(selectionChanges.last.selectedMarkerId, 'a');
  });

  test(
      'same-coordinate records stay a reachable stack with the selection '
      'first', () {
    final a = marker('a', 46.05);
    final b = marker('b', 46.05);
    final c = marker('c', 46.05);
    controller.setMarkers(<ArtMarker>[a, b, c, marker('far', 47)]);

    controller.selectMarker(b);

    final state = controller.selectionState;
    expect(state.stackedMarkers.map((m) => m.id), <String>['b', 'a', 'c']);
    expect(state.selectedMarkerId, 'b');
  });

  test('visibleMarkerIds is empty until a viewport pass has run', () {
    controller.setMarkers(<ArtMarker>[marker('a', 46.05)]);
    expect(controller.visibleMarkerIds, isEmpty);
  });

  test('a programmatic camera move flag is owned by the controller', () {
    expect(controller.programmaticCameraMove, isFalse);
    controller.setProgrammaticCameraMove(true);
    expect(controller.programmaticCameraMove, isTrue);
    controller.setProgrammaticCameraMove(false);
    expect(controller.programmaticCameraMove, isFalse);
  });

  test('a background web tap dismisses the selection (explicit user act)',
      () async {
    controller.setMarkers(<ArtMarker>[marker('a', 46.05)]);
    controller.selectMarker(marker('a', 46.05));

    await controller.handleMapClick(const math.Point<double>(10, 10),
        isWeb: true);

    expect(controller.selectedMarkerId, isNull);
  });

  group('visible bounds on a far-out globe', () {
    ml.LatLngBounds bounds(double s, double w, double n, double e) =>
        ml.LatLngBounds(
          southwest: ml.LatLng(s, w),
          northeast: ml.LatLng(n, e),
        );

    test('a zero-width span means the whole world is in view', () {
      // Measured from the web globe at zoom 0.8 / 1.5.
      expect(
        KubusMapController.isDegenerateVisibleBounds(
          bounds(-34.6, -180.0, 90.0, -180.0),
        ),
        isTrue,
      );
    });

    test('ordinary and dateline-wrapping viewports are not degenerate', () {
      expect(
        KubusMapController.isDegenerateVisibleBounds(
          bounds(45.0, 13.0, 47.0, 16.0),
        ),
        isFalse,
      );
      // Flat world view at zoom 0.8 wraps the dateline (west > east).
      expect(
        KubusMapController.isDegenerateVisibleBounds(
          bounds(-71.1, 172.6, 85.1, -143.6),
        ),
        isFalse,
      );
    });
  });

  test('marking a style reload makes the controller not-initialised', () {
    controller.markStyleReloading();
    expect(controller.styleInitialized, isFalse);
  });
}
