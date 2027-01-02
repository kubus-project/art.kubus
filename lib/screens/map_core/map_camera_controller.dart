import 'dart:ui' show Rect, Size;

import 'package:latlong2/latlong.dart';

import '../../features/map/map_view_mode_prefs.dart';
import '../../features/map/controller/kubus_map_controller.dart';

class MapCameraController {
  MapCameraController({
    required KubusMapController mapController,
    required bool Function() isReady,
  })  : _mapController = mapController,
        _isReady = isReady;

  final KubusMapController _mapController;
  final bool Function() _isReady;

  _QueuedCameraRequest? _queued;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _queued = null;
  }

  void flushQueuedIfReady() {
    if (_disposed) return;
    if (!_isReady()) return;

    final queued = _queued;
    if (queued == null) return;
    _queued = null;
    // Fire and forget; caller doesn't need to await.
    // ignore: discarded_futures
    animateTo(
      queued.target,
      zoom: queued.zoom,
      rotation: queued.rotation,
      tilt: queued.tilt,
      duration: queued.duration,
      compositionYOffsetPx: queued.compositionYOffsetPx,
      queueIfNotReady: false,
    );
  }

  Future<void> animateTo(
    LatLng target, {
    double? zoom,
    double? rotation,
    double? tilt,
    Duration duration = const Duration(milliseconds: 320),
    double compositionYOffsetPx = 0.0,
    bool queueIfNotReady = true,
  }) async {
    if (_disposed) return;

    if (!_isReady()) {
      if (queueIfNotReady) {
        _queued = _QueuedCameraRequest(
          target: target,
          zoom: zoom,
          rotation: rotation,
          tilt: tilt,
          duration: duration,
          compositionYOffsetPx: compositionYOffsetPx,
        );
      }
      return;
    }

    await _mapController.animateTo(
      target,
      zoom: zoom,
      rotation: rotation,
      tilt: tilt,
      duration: duration,
      compositionYOffsetPx:
          compositionYOffsetPx.abs() > 0.5 ? compositionYOffsetPx : null,
    );
  }

  /// Shows a whole box inside [free] of the screen. Asked for before the map
  /// is ready it takes the place of an older move that still waits.
  Future<void> showBox(
    LatLng southWest,
    LatLng northEast, {
    required Rect free,
    required Size viewport,
    required bool isometric,
  }) {
    final camera = _mapController.cameraForBox(southWest, northEast,
        free: free, viewport: viewport, isometric: isometric);
    return animateTo(camera.center,
        zoom: camera.zoom,
        rotation: camera.bearing,
        tilt: camera.pitch,
        duration: const Duration(milliseconds: 550));
  }

  /// Animates the camera into/out of isometric mode.
  ///
  /// The zoom stays as it is: only the pitch and the bearing change.
  Future<void> applyIsometricCamera({
    required bool enabled,
    required LatLng center,
    required double zoom,
    required double bearing,
    Duration duration = const Duration(milliseconds: 320),
    bool queueIfNotReady = true,
  }) async {
    final shouldEnable = enabled && MapViewModePrefs.enabled;
    final targetPitch = shouldEnable ? MapViewModePrefs.initialPitch : 0.0;
    final targetBearing = shouldEnable
        ? (bearing.abs() < 1.0 ? MapViewModePrefs.initialBearing : bearing)
        : 0.0;

    await animateTo(
      center,
      zoom: zoom,
      rotation: targetBearing,
      tilt: targetPitch,
      duration: duration,
      queueIfNotReady: queueIfNotReady,
    );
  }
}

class _QueuedCameraRequest {
  _QueuedCameraRequest({
    required this.target,
    required this.zoom,
    required this.rotation,
    required this.tilt,
    required this.duration,
    required this.compositionYOffsetPx,
  });

  final LatLng target;
  final double? zoom;
  final double? rotation;
  final double? tilt;
  final Duration duration;
  final double compositionYOffsetPx;
}
