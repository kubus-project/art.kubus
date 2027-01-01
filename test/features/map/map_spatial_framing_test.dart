import 'dart:math' as math;
import 'dart:ui';

import 'package:art_kubus/features/map/capabilities/kubus_map_capabilities.dart';
import 'package:art_kubus/features/map/shared/map_spatial_framing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('framing levels', () {
    test('world to artwork is monotonic over zoom', () {
      const expected = <(double, MapFramingLevel)>[
        (0.0, MapFramingLevel.world),
        (2.55, MapFramingLevel.world),
        (3.5, MapFramingLevel.region),
        (4.0, MapFramingLevel.region),
        (5.5, MapFramingLevel.country),
        (7.0, MapFramingLevel.country),
        (8.5, MapFramingLevel.city),
        (12.0, MapFramingLevel.city),
        (12.5, MapFramingLevel.neighbourhood),
        (14.9, MapFramingLevel.neighbourhood),
        (15.0, MapFramingLevel.street),
        (16.9, MapFramingLevel.street),
        (17.0, MapFramingLevel.artwork),
        (21.0, MapFramingLevel.artwork),
      ];
      for (final (zoom, level) in expected) {
        expect(MapSpatialFraming.levelForZoom(zoom), level, reason: 'z=$zoom');
      }
    });

    test('the locale openings land where the product says they do', () {
      // EN: wide Europe (z4) is a region; SL: Slovenia (z7) is a country.
      expect(MapSpatialFraming.levelForZoom(4.0), MapFramingLevel.region);
      expect(MapSpatialFraming.levelForZoom(7.0), MapFramingLevel.country);
    });

    test('a non-finite zoom is the world, never a crash', () {
      expect(MapSpatialFraming.levelForZoom(double.nan), MapFramingLevel.world);
    });
  });

  group('globe minimum zoom', () {
    test('keeps the visible globe disc filling the shorter side', () {
      for (final size in const <Size>[
        Size(320, 568),
        Size(390, 844),
        Size(768, 1024),
        Size(1220, 900),
        Size(1440, 900),
        Size(1920, 1080),
      ]) {
        final z = MapSpatialFraming.globeMinZoomFor(size);
        final disc = MapSpatialFraming.globeDiscDiameter(z, size);
        final wanted = size.shortestSide * MapSpatialFraming.globeFillFraction;
        if (z > 1.0 && z < 3.2) {
          expect(disc, closeTo(wanted, wanted * 0.01),
              reason: '$size z=$z disc=$disc wanted=$wanted');
        } else {
          // Clamped: a view that wants less than the floor is larger than
          // wanted, one that wants more than the ceiling is not allowed.
          expect(z, inInclusiveRange(1.0, 3.2));
        }
      }
    });

    test('matches the measured Chromium render at 1440x900', () {
      // Equator zoom 2.35 renders a visible disc of about 653 px on a 900 px
      // tall view (measured in the Wave 5B browser QA).
      expect(
        MapSpatialFraming.globeDiscDiameter(2.35, const Size(1440, 900)),
        closeTo(653, 8),
      );
    });

    test('a bigger view needs a higher floor than a phone', () {
      expect(
        MapSpatialFraming.globeMinZoomFor(const Size(1920, 1080)),
        greaterThan(MapSpatialFraming.globeMinZoomFor(const Size(390, 844))),
      );
    });

    test('degenerate sizes get the floor', () {
      expect(MapSpatialFraming.globeMinZoomFor(Size.zero), 1.0);
      expect(
        MapSpatialFraming.globeMinZoomFor(const Size(double.nan, 200)),
        1.0,
      );
    });

    test('the flat map keeps its own minimum', () {
      expect(
        MapSpatialFraming.minZoomFor(
          globe: false,
          viewport: const Size(1440, 900),
        ),
        MapSpatialFraming.flatMinZoom,
      );
      expect(
        MapSpatialFraming.minZoomFor(
          globe: true,
          viewport: const Size(1440, 900),
        ),
        MapSpatialFraming.globeMinZoomFor(const Size(1440, 900)),
      );
    });
  });

  group('capability matrix', () {
    test('only the web renderer with the flag on draws a globe', () {
      expect(
        KubusMapCapabilities.resolve(isWeb: true, globeEnabled: true),
        KubusMapCapabilities.globe,
      );
      expect(
        KubusMapCapabilities.resolve(isWeb: true, globeEnabled: false),
        KubusMapCapabilities.flat,
      );
      // Android (MapLibre Native 13.3.0) and iOS render flat Mercator.
      expect(
        KubusMapCapabilities.resolve(isWeb: false, globeEnabled: true),
        KubusMapCapabilities.flat,
      );
      expect(
        KubusMapCapabilities.resolve(isWeb: false, globeEnabled: false),
        KubusMapCapabilities.flat,
      );
    });

    test('the test override is restorable', () {
      addTearDown(() => KubusMapCapabilities.debugOverride(null));
      KubusMapCapabilities.debugOverride(KubusMapCapabilities.globe);
      expect(KubusMapCapabilities.current.supportsGlobe, isTrue);
      KubusMapCapabilities.debugOverride(null);
      // Host test runs are not web.
      expect(KubusMapCapabilities.current.supportsGlobe, isFalse);
    });
  });

  group('a whole route on a turned and tilted map', () {
    // 445 m through Ljubljana, and five kilometres across it.
    const near = (LatLng(46.0478, 14.5040), LatLng(46.0513, 14.5069));
    const far = (LatLng(46.0300, 14.4700), LatLng(46.0700, 14.5200));
    // Wall Street to the corner: closer than the walker is ever followed.
    const corner = (LatLng(46.05000, 14.50600), LatLng(46.05002, 14.50603));

    // Where MapLibre draws [point] from the middle of the screen.
    Offset drawn(LatLng point, LatLng center, double zoom, double bearing,
        double pitch, double height) {
      final world = 512 * math.pow(2, zoom);
      double north(LatLng at) =>
          math.log(math.tan(math.pi / 4 + at.latitude * math.pi / 360)) /
          (2 * math.pi) *
          world;
      final east = (point.longitude - center.longitude) / 360 * world;
      final up = north(point) - north(center);
      final turn = bearing * math.pi / 180, tilt = pitch * math.pi / 180;
      final ahead = east * math.sin(turn) + up * math.cos(turn);
      final across = east * math.cos(turn) - up * math.sin(turn);
      final depth = 1.5 * height + ahead * math.sin(tilt);
      return Offset(across * 1.5 * height / depth,
          -ahead * math.cos(tilt) * 1.5 * height / depth);
    }

    for (final (name, size, free) in const [
      ('a phone', Size(390, 844), Rect.fromLTRB(34, 143, 300, 430)),
      ('a short phone', Size(390, 669), Rect.fromLTRB(34, 143, 300, 278)),
      ('a phone on its side', Size(844, 390), Rect.fromLTRB(421, 58, 754, 290)),
      ('a laptop', Size(1440, 900), Rect.fromLTRB(513, 74, 1318, 811)),
      (
        'a very wide screen',
        Size(3440, 1440),
        Rect.fromLTRB(700, 74, 3318, 1351)
      ),
    ]) {
      for (final box in [near, far]) {
        for (final (bearing, pitch) in const [
          (18.0, 54.736),
          (-130.0, 54.736),
          (0.0, 0.0)
        ]) {
          test('is inside $free on $name at $bearing and $pitch', () {
            final camera = MapSpatialFraming.cameraForBox(
                southWest: box.$1,
                northEast: box.$2,
                free: free,
                viewport: size,
                bearing: bearing,
                pitch: pitch);
            final corners = [
              for (final lat in [box.$1.latitude, box.$2.latitude])
                for (final lng in [box.$1.longitude, box.$2.longitude])
                  drawn(LatLng(lat, lng), camera.center, camera.zoom, bearing,
                          pitch, size.height) +
                      size.center(Offset.zero)
            ];
            var shown = Rect.fromPoints(corners[0], corners[1]);
            for (final c in corners) {
              expect(free.inflate(1.5).contains(c), isTrue,
                  reason: '$c, ${camera.zoom}');
              shown = shown.expandToInclude(Rect.fromPoints(c, c));
            }
            // And as large as the place allows.
            if (camera.zoom < 18) {
              expect(
                  math.max(
                      shown.width / free.width, shown.height / free.height),
                  greaterThan(.97));
            }
          });
        }
      }
    }

    test('a few steps are not shown closer than the walk itself', () {
      final camera = MapSpatialFraming.cameraForBox(
          southWest: corner.$1,
          northEast: corner.$2,
          free: const Rect.fromLTRB(34, 143, 300, 430),
          viewport: const Size(390, 844),
          bearing: 18,
          pitch: 54.736);
      expect(camera.zoom, 18);
    });

    test('a place without room still gets a camera', () {
      final camera = MapSpatialFraming.cameraForBox(
          southWest: near.$1,
          northEast: near.$2,
          free: const Rect.fromLTRB(34, 180, 230, 150),
          viewport: const Size(320, 568),
          bearing: 18,
          pitch: 54.736);
      expect(camera.zoom, greaterThan(12));
      expect(camera.center.latitude, closeTo(46.05, .02));
    });
  });

  group('a target beside the middle of a pitched map', () {
    const fountain = LatLng(46.05004, 14.50699);

    // Where MapLibre draws [point] below the middle, with the camera 1.5
    // screen heights away from [center].
    double drawnBelow(LatLng point, LatLng center,
        {required double zoom,
        required double bearing,
        required double pitch,
        required double height}) {
      final world = 512 * math.pow(2, zoom);
      double north(LatLng at) =>
          math.log(math.tan(math.pi / 4 + at.latitude * math.pi / 360)) /
          (2 * math.pi) *
          world;
      final east = (point.longitude - center.longitude) / 360 * world;
      final up = north(point) - north(center);
      final turn = bearing * math.pi / 180, tilt = pitch * math.pi / 180;
      final ahead = east * math.sin(turn) + up * math.cos(turn);
      return -1.5 *
          height *
          ahead *
          math.cos(tilt) /
          (1.5 * height + ahead * math.sin(tilt));
    }

    for (final (height, below, bearing) in const [
      (641.0, -172.0, 0.0), // the short phone that came to rest too low
      (915.0, -137.0, 45.0),
      (900.0, 210.0, -30.0),
    ]) {
      test('lands $below px from the middle of $height px', () {
        final center = MapSpatialFraming.cameraCenterFor(fountain,
            below: below,
            viewportHeight: height,
            zoom: 17.2,
            bearing: bearing,
            pitch: 54.736);
        expect(
            drawnBelow(fountain, center,
                zoom: 17.2, bearing: bearing, pitch: 54.736, height: height),
            closeTo(below, 0.5));
      });
    }

    test('a flat map moves by the same number of pixels', () {
      final center = MapSpatialFraming.cameraCenterFor(fountain,
          below: -120, viewportHeight: 800, zoom: 15, bearing: 0, pitch: 0);
      expect(
          drawnBelow(fountain, center,
              zoom: 15, bearing: 0, pitch: 0, height: 800),
          closeTo(-120, 0.1));
      expect(center.longitude, closeTo(fountain.longitude, 1e-9));
    });
  });
}
