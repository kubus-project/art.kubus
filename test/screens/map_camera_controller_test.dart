import 'dart:ui';

import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/screens/map_core/map_camera_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _Map extends Fake implements KubusMapController {
  final List<(LatLng, double?, double?)> moves = [];

  @override
  ({LatLng center, double zoom, double bearing, double pitch}) cameraForBox(
    LatLng southWest,
    LatLng northEast, {
    required Rect free,
    required Size viewport,
    required bool isometric,
  }) =>
      (center: const LatLng(46.05, 14.505), zoom: 16, bearing: 18, pitch: 54);

  @override
  Future<void> animateTo(
    LatLng target, {
    double? zoom,
    double? rotation,
    double? tilt,
    Duration duration = const Duration(milliseconds: 320),
    double? compositionYOffsetPx,
    double? viewportHeight,
  }) async =>
      moves.add((target, zoom, tilt));
}

void main() {
  const destination = LatLng(46.047, 14.507);
  Future<void> overview(MapCameraController camera) =>
      camera.showBox(const LatLng(46.047, 14.504), const LatLng(46.051, 14.507),
          free: const Rect.fromLTRB(513, 74, 1318, 811),
          viewport: const Size(1440, 900),
          isometric: true);

  test('the whole way outlives the move to the destination that waited', () {
    final map = _Map();
    var ready = false;
    final camera =
        MapCameraController(mapController: map, isReady: () => ready);
    camera.animateTo(destination, zoom: 15); // asked for before the map stands
    overview(camera);
    expect(map.moves, isEmpty);
    ready = true;
    camera.flushQueuedIfReady();
    camera.flushQueuedIfReady();
    expect(map.moves, [(const LatLng(46.05, 14.505), 16.0, 54.0)]);
  });

  test('on a map that is ready it moves at once', () {
    final map = _Map();
    final camera = MapCameraController(mapController: map, isReady: () => true);
    overview(camera);
    expect(map.moves, [(const LatLng(46.05, 14.505), 16.0, 54.0)]);
  });
}
