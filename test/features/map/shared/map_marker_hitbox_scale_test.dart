import 'dart:math' as math;

import 'package:art_kubus/features/map/shared/map_marker_collision_config.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cases = <(double, double, double)>[
    (11, 33.333333, 43.111111),
    (14, 38, 52),
    (16, 41.777778, 58.222222),
    (18, 45.333333, 62.666667),
    (19, 47.111111, 64.888889),
    (21, 50.666667, 69.333333),
  ];
  test('every size step stands above the one before it', () {
    // MapLibre refuses the whole layer otherwise, and markers lose their reach.
    for (final web in [true, false]) {
      for (final expression in <Object>[
        MapMarkerCollisionConfig.hitboxIconSizeExpression(web: web),
        MapMarkerCollisionConfig.hitboxRadiusExpression(web: web),
        MapMarkerCollisionConfig.hitboxCircleTranslateExpression(web: web),
      ]) {
        final stops = (expression as List<Object>).skip(3).toList();
        for (var index = 2; index < stops.length; index += 2) {
          expect(stops[index] as double,
              greaterThan((stops[index - 2] as double) + 0.0005));
        }
      }
    }
  });

  test('native and web hit sizes follow icon stops above current floors', () {
    for (final (zoom, webFloorPx, nativeFloorPx) in cases) {
      for (final (web, floorPx) in <(bool, double)>[
        (true, webFloorPx),
        (false, nativeFloorPx),
      ]) {
        final expected = math.max(
          floorPx,
          MapMarkerStyleConfig.symbolSquareWidthPx(zoom, pitched: true),
        );
        expect(
          MapMarkerCollisionConfig.hitboxSizeForZoom(zoom, web: web),
          closeTo(expected, 0.001),
          reason: '${web ? 'web' : 'native'} hit size at z$zoom',
        );
        expect(
          _evaluateMapExpression(
            MapMarkerCollisionConfig.hitboxIconSizeExpression(web: web),
            zoom,
            'artwork',
          ),
          closeTo(expected, 0.001),
          reason: '${web ? 'web' : 'native'} renderer expression at z$zoom',
        );
        expect(
          _evaluateMapExpression(
            MapMarkerCollisionConfig.hitboxRadiusExpression(web: web),
            zoom,
            'artwork',
          ),
          closeTo(expected / 2, 0.001),
          reason: '${web ? 'web' : 'native'} circle fallback at z$zoom',
        );
      }
    }
  });

  test('hitbox sizing follows the public icon scale between zoom stops', () {
    for (final zoom in <double>[11, 14, 15, 16, 17, 18, 19, 20, 21]) {
      for (final web in <bool>[true, false]) {
        final floor = _markerFloorAt(zoom, web: web);
        final expected = math.max(
          floor,
          MapMarkerStyleConfig.symbolSquareWidthPx(zoom, pitched: true),
        );
        expect(
          MapMarkerCollisionConfig.hitboxSizeForZoom(zoom, web: web),
          closeTo(expected, 0.001),
          reason: '${web ? 'web' : 'native'} hit size at z$zoom',
        );
        final expressionSize = _evaluateMapExpression(
          MapMarkerCollisionConfig.hitboxIconSizeExpression(web: web),
          zoom,
          'artwork',
        );
        expect(
          expressionSize,
          closeTo(expected, 0.001),
          reason: '${web ? 'web' : 'native'} expression at z$zoom',
        );
        expect(
          expressionSize,
          greaterThanOrEqualTo(floor - 0.001),
          reason: '${web ? 'web' : 'native'} floor at z$zoom',
        );
        expect(
          _evaluateMapExpression(
            MapMarkerCollisionConfig.hitboxRadiusExpression(web: web),
            zoom,
            'artwork',
          ),
          closeTo(expected / 2, 0.001),
          reason: '${web ? 'web' : 'native'} circle radius at z$zoom',
        );
      }
    }
  });

  test('cluster stack hit area follows its count drawing above the floor', () {
    for (final (zoom, webFloorPx, nativeFloorPx) in cases) {
      for (final (web, floorPx) in <(bool, double)>[
        (true, webFloorPx),
        (false, nativeFloorPx),
      ]) {
        final expression =
            MapMarkerCollisionConfig.hitboxIconSizeExpression(web: web);
        final expectedCluster = math.max(
          _clusterFloorAt(zoom, web: web),
          MapMarkerStyleConfig.symbolSquareWidthPx(zoom, pitched: true),
        );
        expect(
          MapMarkerCollisionConfig.hitboxSizeForZoom(
            zoom,
            web: web,
            cluster: true,
          ),
          closeTo(expectedCluster, 0.001),
          reason: 'cluster floor at z$zoom (${web ? 'web' : 'native'})',
        );
        expect(
          _evaluateMapExpression(expression, zoom, 'cluster'),
          closeTo(expectedCluster, 0.001),
        );
        expect(floorPx, greaterThan(0));
      }
    }
  });

  test('street tap areas match the building and artwork square table', () {
    const table = <(double, double, double)>[
      (16, 88, 72),
      (17, 155, 83),
      (18, 258, 116),
      (19, 361, 162),
      (21, 386, 174),
    ];
    for (final (zoom, buildingWidth, artworkWidth) in table) {
      expect(
        MapMarkerCollisionConfig.hitboxSizeForZoom(
          zoom,
          web: false,
          institution: true,
        ),
        closeTo(buildingWidth, .5),
        reason: 'native building tap size at z$zoom',
      );
      expect(
        MapMarkerCollisionConfig.hitboxRectForProjectedPoint(
          const math.Point<double>(100, 100),
          zoom,
          web: false,
          institution: true,
        ).height,
        closeTo(buildingWidth, .5),
        reason: 'native building hit rectangle at z$zoom',
      );
      expect(
        MapMarkerCollisionConfig.hitboxSizeForZoom(zoom, web: true),
        closeTo(artworkWidth, .5),
        reason: 'web artwork tap size at z$zoom',
      );
    }
  });
}

double _markerFloorAt(double zoom, {required bool web}) {
  const stops = <double>[3, 12, 15, 24];
  final values =
      web ? const <double>[28, 34, 40, 56] : const <double>[36, 44, 56, 76];
  final clamped = zoom.clamp(stops.first, stops.last).toDouble();
  for (var index = 1; index < stops.length; index++) {
    if (clamped <= stops[index]) {
      final fraction =
          (clamped - stops[index - 1]) / (stops[index] - stops[index - 1]);
      return values[index - 1] +
          ((values[index] - values[index - 1]) * fraction);
    }
  }
  return values.last;
}

double _clusterFloorAt(double zoom, {required bool web}) {
  const stops = <double>[3, 12, 15, 24];
  final values =
      web ? const <double>[44, 52, 62, 74] : const <double>[50, 64, 76, 84];
  final clamped = zoom.clamp(stops.first, stops.last).toDouble();
  for (var index = 1; index < stops.length; index++) {
    if (clamped <= stops[index]) {
      final fraction =
          (clamped - stops[index - 1]) / (stops[index] - stops[index - 1]);
      return values[index - 1] +
          ((values[index] - values[index - 1]) * fraction);
    }
  }
  return values.last;
}

double _evaluateMapExpression(Object expression, double zoom, String kind) {
  if (expression is num) return expression.toDouble();
  final values = expression as List<Object>;
  switch (values.first) {
    case 'interpolate':
      final stops = values.skip(3).toList();
      final firstZoom = (stops[0] as num).toDouble();
      if (zoom <= firstZoom) {
        return _evaluateMapExpression(stops[1], zoom, kind);
      }
      for (var index = 2; index < stops.length; index += 2) {
        final endZoom = (stops[index] as num).toDouble();
        if (zoom <= endZoom) {
          final startZoom = (stops[index - 2] as num).toDouble();
          final from = _evaluateMapExpression(stops[index - 1], zoom, kind);
          final to = _evaluateMapExpression(stops[index + 1], zoom, kind);
          final fraction = (zoom - startZoom) / (endZoom - startZoom);
          return from + ((to - from) * fraction);
        }
      }
      return _evaluateMapExpression(stops.last, zoom, kind);
    case 'case':
      final condition = values[1] as List<Object>;
      final property = condition[1] as List<Object>;
      final propertyName = property.length > 1 ? property[1] : null;
      final matchesCluster = condition[0] == '==' &&
          property.first == 'get' &&
          ((propertyName == 'kind' && kind == condition[2]) ||
              (propertyName == 'markerType' && kind == condition[2]) ||
              (propertyName == 'symbolClass' && kind == condition[2]));
      return _evaluateMapExpression(
        matchesCluster ? values[2] : values[3],
        zoom,
        kind,
      );
    case 'max':
      return values
          .skip(1)
          .map((value) => _evaluateMapExpression(value, zoom, kind))
          .reduce(math.max);
    case 'min':
      return values
          .skip(1)
          .map((value) => _evaluateMapExpression(value, zoom, kind))
          .reduce(math.min);
    case '*':
      return values
          .skip(1)
          .map((value) => _evaluateMapExpression(value, zoom, kind))
          .reduce((a, b) => a * b);
    case '/':
      return _evaluateMapExpression(values[1], zoom, kind) /
          _evaluateMapExpression(values[2], zoom, kind);
    default:
      throw StateError('Unsupported test expression: ${values.first}');
  }
}
