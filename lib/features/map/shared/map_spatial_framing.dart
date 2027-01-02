import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:latlong2/latlong.dart';

/// The one vocabulary the map uses for "how far in are we".
///
/// Both renderers (globe on web, flat Mercator elsewhere) share the Mercator
/// zoom scale, so the same boundaries describe world, region, country, city,
/// neighbourhood, street and artwork everywhere. Nothing here moves the
/// camera: framing levels are read by marker level of detail, copy and
/// telemetry, and by the programmatic targets (search, deep link, cluster).
enum MapFramingLevel {
  world,
  region,
  country,
  city,
  neighbourhood,
  street,
  artwork,
}

abstract final class MapSpatialFraming {
  // Lower bound (inclusive) of each level. Reference values come from the
  // WORLD camera contract (opening 2.55, discover 4.2 EN / 5.6 SL, record
  // 7-9, inspect up to 11.5); the product map tunes the upper levels to the
  // existing street-scale constants (cluster limit 12, spiderfy 15).
  static const double regionMinZoom = 3.5;
  static const double countryMinZoom = 5.5;
  static const double cityMinZoom = 8.5;
  static const double neighbourhoodMinZoom = 12.5;
  static const double streetMinZoom = 15.0;
  static const double artworkMinZoom = 17.0;

  static MapFramingLevel levelForZoom(double zoom) {
    if (!zoom.isFinite) return MapFramingLevel.world;
    if (zoom >= artworkMinZoom) return MapFramingLevel.artwork;
    if (zoom >= streetMinZoom) return MapFramingLevel.street;
    if (zoom >= neighbourhoodMinZoom) return MapFramingLevel.neighbourhood;
    if (zoom >= cityMinZoom) return MapFramingLevel.city;
    if (zoom >= countryMinZoom) return MapFramingLevel.country;
    if (zoom >= regionMinZoom) return MapFramingLevel.region;
    return MapFramingLevel.world;
  }

  /// How far in either map goes.
  static const double maxZoom = 24.0;

  /// Flat map minimum zoom (unchanged from the pre-5B map).
  static const double flatMinZoom = 3.0;

  /// Fraction of the shorter viewport side the visible globe disc must cover at
  /// the minimum zoom. Below this the globe would read as a small ball in an
  /// empty field, the "tiny globe" defect the WORLD camera work removed.
  static const double globeFillFraction = 0.92;

  static const double _globeMinZoomFloor = 1.0;
  static const double _globeMinZoomCeiling = 3.2;

  /// MapLibre's default vertical field of view (radians) is 0.6435, which puts
  /// the camera `0.5 / tan(fov / 2) = 1.5` viewport heights from the surface
  /// point under the centre.
  static const double _cameraDistanceInViewportHeights = 1.5;

  /// Smallest zoom at which the visible globe disc still fills
  /// [globeFillFraction] of the shorter side of [viewport].
  ///
  /// The globe is drawn with a perspective camera, so the silhouette is smaller
  /// than the sphere's front-surface diameter `Df = 512 * 2^z / pi` (z being the
  /// zoom at the equator, which is what MapLibre's minimum zoom constrains):
  /// with camera distance `f`, the disc is `S = Df * sqrt(f / (f + Df))`. Solving
  /// for `Df` given the wanted disc `S` gives the closed form used here, so the
  /// result tracks the viewport height as well as its shorter side. Measured in
  /// Chromium at 1440x900: the formula predicts 0.787 and the render shows 0.786.
  static double globeMinZoomFor(Size viewport) {
    final shortSide = math.min(viewport.width, viewport.height);
    if (!shortSide.isFinite ||
        shortSide <= 0 ||
        !viewport.height.isFinite ||
        viewport.height <= 0) {
      return _globeMinZoomFloor;
    }
    final disc = shortSide * globeFillFraction;
    final f = _cameraDistanceInViewportHeights * viewport.height;
    // Df^2 * f = S^2 * (f + Df)  =>  f*Df^2 - S^2*Df - S^2*f = 0
    final surfaceDiameter =
        (disc * disc + disc * math.sqrt(disc * disc + 4 * f * f)) / (2 * f);
    final zoom = math.log(math.pi * surfaceDiameter / 512.0) / math.ln2;
    return zoom.clamp(_globeMinZoomFloor, _globeMinZoomCeiling).toDouble();
  }

  /// The camera centre that puts [target] [below] logical pixels under the
  /// middle of the screen (over it when negative).
  ///
  /// On a pitched map a step on the ground looks shorter the farther away it
  /// is, so a shift read off the screen falls short. This solves the
  /// perspective for the ground distance instead.
  static LatLng cameraCenterFor(
    LatLng target, {
    required double below,
    required double viewportHeight,
    required double zoom,
    required double bearing,
    required double pitch,
  }) {
    final distance = _cameraDistanceInViewportHeights * viewportHeight;
    final tilt = pitch * math.pi / 180;
    final depth = distance * math.cos(tilt) + below * math.sin(tilt);
    if (!depth.isFinite || depth <= 1) return target;
    final ground = below * distance / depth;
    final turn = bearing * math.pi / 180;
    final world = 512.0 * math.pow(2, zoom);
    final latitude = target.latitude * math.pi / 180;
    final x = target.longitude / 360 + ground * math.sin(turn) / world;
    final y = math.log(math.tan(math.pi / 4 + latitude / 2)) +
        2 * math.pi * ground * math.cos(turn) / world;
    return LatLng(
      ((2 * math.atan(math.exp(y)) - math.pi / 2) * 180 / math.pi)
          .clamp(-85.0, 85.0),
      ((x * 360 + 180) % 360) - 180,
    );
  }

  /// The camera that shows a whole box inside [free] of the screen on a turned
  /// and tilted map.
  ///
  /// MapLibre's own fit reckons with a flat map. On a tilted one the ground
  /// in front is drawn larger, so the near end of the box runs off the screen.
  static ({LatLng center, double zoom}) cameraForBox({
    required LatLng southWest,
    required LatLng northEast,
    required Rect free,
    required Size viewport,
    required double bearing,
    required double pitch,
    double maxZoom = artworkMinZoom + 1,
  }) {
    // Less room than this shows nothing; what covers the map may take the rest.
    final room = Size(math.max(free.width, 89), math.max(free.height, 89));
    final wanted = free.center - viewport.center(Offset.zero);
    final distance = _cameraDistanceInViewportHeights * viewport.height;
    final tilt = pitch * math.pi / 180, turn = bearing * math.pi / 180;
    double north(LatLng at) =>
        math.log(math.tan(math.pi / 4 + at.latitude * math.pi / 360)) /
        (2 * math.pi);
    final west = southWest.longitude / 360, east = northEast.longitude / 360;
    final south = north(southWest), top = north(northEast);

    (Offset, bool) at(double zoom) {
      final world = 512.0 * math.pow(2, zoom);
      var x = (west + east) / 2, y = (south + top) / 2;
      var fits = false;
      for (var i = 0; i < 48; i++) {
        var left = double.infinity, up = double.infinity;
        var right = -double.infinity, down = -double.infinity;
        for (final (cx, cy) in [
          (west, south),
          (west, top),
          (east, south),
          (east, top)
        ]) {
          final dx = (cx - x) * world, dy = (y - cy) * world;
          final across = dx * math.cos(turn) + dy * math.sin(turn);
          final near = dy * math.cos(turn) - dx * math.sin(turn);
          final depth = distance - near * math.sin(tilt);
          // Beside or behind the camera: much too close.
          if (depth < distance * .2) return (Offset(x, y), false);
          final sx = across * distance / depth;
          final sy = near * math.cos(tilt) * distance / depth;
          left = math.min(left, sx);
          right = math.max(right, sx);
          up = math.min(up, sy);
          down = math.max(down, sy);
        }
        fits = right - left <= room.width && down - up <= room.height;
        final off = Offset((left + right) / 2, (up + down) / 2) - wanted;
        if (off.distance < .5) break;
        // Half a step: near the camera one pixel of ground is more than one
        // of the screen.
        final across = off.dx * .5, near = off.dy / math.cos(tilt) * .5;
        x += (across * math.cos(turn) - near * math.sin(turn)) / world;
        y -= (across * math.sin(turn) + near * math.cos(turn)) / world;
      }
      return (Offset(x, y), fits);
    }

    var low = flatMinZoom, high = maxZoom;
    if (at(high).$2) low = high;
    for (var i = 0; i < 16 && high - low > .01; i++) {
      final middle = (low + high) / 2;
      at(middle).$2 ? low = middle : high = middle;
    }
    final center = at(low).$1;
    return (
      center: LatLng(
          ((2 * math.atan(math.exp(center.dy * 2 * math.pi)) - math.pi / 2) *
                  180 /
                  math.pi)
              .clamp(-85.0, 85.0),
          center.dx * 360),
      zoom: low
    );
  }

  /// Diameter (logical px) of the visible globe disc at equator-zoom [zoom].
  static double globeDiscDiameter(double zoom, Size viewport) {
    final surface = 512.0 * math.pow(2, zoom) / math.pi;
    final f = _cameraDistanceInViewportHeights * viewport.height;
    return surface * math.sqrt(f / (f + surface));
  }

  /// Minimum zoom the map view should enforce for [viewport].
  static double minZoomFor({required bool globe, required Size viewport}) =>
      globe ? globeMinZoomFor(viewport) : flatMinZoom;
}
