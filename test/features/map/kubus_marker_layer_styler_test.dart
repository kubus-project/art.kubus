import 'dart:async';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:flutter_test/flutter_test.dart';

import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/widgets/art_marker_cube.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';

class _AccuracyStyleController implements ml.MapLibreMapController {
  final applied = Completer<ml.CircleLayerProperties>();
  @override
  Future<void> setLayerProperties(
      String id, ml.LayerProperties properties) async {
    applied.complete(
        ml.CircleLayerProperties.fromJson(properties.toJson(skipNulls: false)));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CoverStyleController implements ml.MapLibreMapController {
  final layers = <String, ml.SymbolLayerProperties>{};
  final updates = <Map<String, dynamic>>[];
  final snapshots = <String, Map<String, dynamic>>{};
  final completed = Completer<void>();
  @override
  Future<void> setLayerProperties(
      String id, ml.LayerProperties properties) async {
    final values = properties.toJson(skipNulls: false);
    updates.add(values);
    snapshots[id] = {...?snapshots[id], ...values};
    layers[id] = ml.SymbolLayerProperties.fromJson(snapshots[id]!);
    if (id == 'marker_cover' && !completed.isCompleted) completed.complete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('marker badge body terminates at the geographic ground point', () {
    expect(ArtMarkerCubeIconRenderer.badgePngHeight,
        ArtMarkerCubeIconRenderer.badgePngWidth);
    expect(ArtMarkerCubeIconRenderer.badgeBottomGap, 0);
    expect(
      ArtMarkerCubeIconRenderer.badgeBodyCenterY,
      ArtMarkerCubeIconRenderer.badgePngHeight -
          ArtMarkerCubeIconRenderer.badgeBodySize / 2,
    );
    expect(MapMarkerStyleConfig.isometricBadgeOffset(10), <Object>[0.0, 0.0]);
    expect(
      ArtMarkerCubeIconRenderer.badgeImageHeight(flagged: true),
      ArtMarkerCubeIconRenderer.badgePngHeight +
          ArtMarkerCubeIconRenderer.flagHeadroom,
      reason: 'programme flags extend above the face without lifting it',
    );
  });

  test('marker icon size scales continuously with zoom', () {
    final expression = MapMarkerStyleConfig.iconSizeExpression();
    expect(expression, contains(7.0));
    expect(expression, contains(11.0));
    expect(expression, contains(17.0));
    expect(expression, contains(19.0));
    expect(_containsExpressionNumber(expression, 0.58), isTrue);
    expect(_containsExpressionNumber(expression, 0.72), isTrue);
    expect(
      _containsExpressionNumber(
        expression,
        MapMarkerStyleConfig.maxInstitutionSymbolScale,
      ),
      isTrue,
    );
    expect(_containsExpressionNumber(expression, 3.375), isTrue);
    for (final pitched in [false, true]) {
      double building(double zoom) => MapMarkerStyleConfig.symbolScale(
            zoom,
            institution: true,
            pitched: pitched,
          );
      double artwork(double zoom) => MapMarkerStyleConfig.symbolScale(
            zoom,
            pitched: pitched,
          );
      expect(building(19) / building(12), greaterThanOrEqualTo(2.0));
      expect(building(18) / building(15), greaterThan(1.35));
      expect(building(20), greaterThan(building(19)));
      expect(building(24), lessThanOrEqualTo(7.5));
      expect(artwork(24), lessThanOrEqualTo(3.4));
    }
    expect(expression[2], <Object>['zoom']);
    expect(_evaluateIconSize(expression, 18, 'institution'), 5.0);
    expect(_evaluateIconSize(expression, 18, 'artwork'), 2.25);
  });

  test('density rasterization preserves marker logical size', () {
    expect(MapMarkerStyleConfig.markerIconRasterPixelRatio(1, web: true), 2);
    expect(MapMarkerStyleConfig.markerIconRasterPixelRatio(2, web: true), 4);
    expect(MapMarkerStyleConfig.markerIconRasterPixelRatio(3, web: true), 4);
    expect(MapMarkerStyleConfig.markerIconRasterPixelRatio(2, web: false), 1);
    final one = MapMarkerStyleConfig.iconSizeExpression();
    final two = MapMarkerStyleConfig.iconSizeExpression(
      rasterPixelRatio: 2,
    );
    for (final zoom in [14.0, 16.0, 17.0, 18.0, 19.0, 21.0]) {
      for (final kind in ['institution', 'artwork']) {
        final oneSize = _evaluateIconSize(one, zoom, kind);
        final twoSize = _evaluateIconSize(two, zoom, kind);
        expect(twoSize, closeTo(oneSize / 2, 1e-12));
        expect(twoSize * 2, closeTo(oneSize, 1e-12));
      }
    }
    expect(
      MapMarkerStyleConfig.iconSizeExpression(rasterPixelRatio: double.nan),
      one,
    );
  });

  test('high density icons leave the separately rendered cover at full size',
      () {
    const state = KubusMarkerLayerStyleState(
        pressedMarkerId: null,
        hoveredMarkerId: null,
        selectedMarkerId: 'selected',
        selectionPopAnimationValue: 0,
        cubeLayerVisible: true,
        rasterPixelRatio: 4);
    for (final scale in [1.0, MapMarkerStyleConfig.pitchedSymbolScale]) {
      final cover = KubusMarkerLayerStyler.interactiveIconSizeExpression(state,
          constantScale: scale, cover: true);
      final icon = KubusMarkerLayerStyler.interactiveIconSizeExpression(state,
          constantScale: scale);
      expect(icon, isNot(cover));
      expect(
          cover,
          MapMarkerStyleConfig.iconSizeExpression(
              constantScale: scale,
              rasterPixelRatio: 2.25,
              largeImageScaleProperty: 'coverRasterScale',
              multiplier: const [
                'coalesce',
                ['get', 'entryScale'],
                1.0
              ]));
    }
  });

  test(
      'ambient ticks send only changed paint and replay layout after style reset',
      () async {
    final controller = _CoverStyleController();
    final styler = KubusMarkerLayerStyler();
    var epoch = 1;
    void update(double bob) => styler.requestUpdate(
          controller: controller,
          styleInitialized: true,
          styleEpoch: epoch,
          getCurrentStyleEpoch: () => epoch,
          managedLayerIds: {'marker', 'cube', 'marker_cover'},
          markerLayerId: 'marker',
          cubeIconLayerId: 'cube',
          force: true,
          state: KubusMarkerLayerStyleState(
              pressedMarkerId: null,
              hoveredMarkerId: null,
              selectedMarkerId: 'selected',
              selectionPopAnimationValue: 0,
              cubeLayerVisible: false,
              markerBadgeBobOffsetPx: bob),
        );
    update(2);
    await controller.completed.future;
    await Future<void>.delayed(Duration.zero);
    expect(
        controller.updates
            .every((patch) => patch.values.every((value) => value != null)),
        isTrue,
        reason: 'SDK skipNulls:false must not reset unrequested properties');
    final before = controller.updates.length;
    update(4);
    await Future<void>.delayed(Duration.zero);
    final paintPatches = controller.updates.skip(before).toList();
    expect(paintPatches, isEmpty,
        reason: 'marker frames cannot move or flash the selected artwork');
    final settled = controller.updates.length;
    update(0);
    await Future<void>.delayed(Duration.zero);
    expect(controller.updates.length, settled,
        reason: 'unchanged frames write nothing');
    epoch = 2;
    update(0);
    await Future<void>.delayed(Duration.zero);
    expect(controller.updates.last, contains('icon-image'),
        reason: 'a new style needs its complete layout again');
  });
  test('cover paint follows selected badge geometry in 2D and 3D', () async {
    for (final cubeVisible in <bool>[false, true]) {
      final controller = _CoverStyleController();
      KubusMarkerLayerStyler().requestUpdate(
        controller: controller,
        styleInitialized: true,
        styleEpoch: 1,
        getCurrentStyleEpoch: () => 1,
        managedLayerIds: {'marker', 'cube', 'marker_cover'},
        markerLayerId: 'marker',
        cubeIconLayerId: 'cube',
        force: true,
        state: KubusMarkerLayerStyleState(
            pressedMarkerId: null,
            hoveredMarkerId: null,
            selectedMarkerId: 'selected',
            selectionPopAnimationValue: 0.6,
            cubeLayerVisible: cubeVisible,
            markerBadgeBobOffsetPx: 2),
      );
      await controller.completed.future.timeout(const Duration(seconds: 10));
      final cover = controller.layers['marker_cover']!;
      final canonical = controller.layers[cubeVisible ? 'cube' : 'marker']!;
      // The photograph has its own raster scale; everything else is one size.
      expect(cover.iconSize.toString(), contains('coverRasterScale'));
      expect(
        cover.iconSize
            .toString()
            .replaceAll('coverRasterScale', 'iconRasterScale'),
        canonical.iconSize.toString(),
      );
      expect(cover.iconOffset, canonical.iconOffset);
      expect(cover.iconTranslate, canonical.iconTranslate);
      expect(cover.iconTranslate, <Object>[0.0, 0.0]);
      expect(cover.iconTranslateAnchor, 'viewport');
      expect(cover.iconOffset, <Object>[0.0, 0.0],
          reason: 'marker artwork stays grounded in both render modes');
      expect(cover.iconAnchor, canonical.iconAnchor);
      expect(cover.iconRotationAlignment, canonical.iconRotationAlignment);
      expect(cover.iconImage.toString(), contains('coverIcon'));
      expect((cover.iconOpacity as List).first, 'interpolate');
      expect(cover.iconOpacity.toString(), contains('coverReveal'));
      expect(cover.iconOpacity.toString(), contains('entryOpacity'));
    }
  });
  test('accuracy stays static across decorative pulse phases', () async {
    for (final phase in <double>[0, 0.5]) {
      final controller = _AccuracyStyleController();
      KubusMarkerLayerStyler().requestUpdate(
        controller: controller,
        styleInitialized: true,
        styleEpoch: 1,
        getCurrentStyleEpoch: () => 1,
        managedLayerIds: <String>{'accuracy'},
        markerLayerId: 'marker',
        cubeIconLayerId: 'cube',
        locationAccuracyLayerId: 'accuracy',
        state: KubusMarkerLayerStyleState(
          pressedMarkerId: null,
          hoveredMarkerId: null,
          selectedMarkerId: null,
          selectionPopAnimationValue: 0,
          cubeLayerVisible: false,
          markerPulsePhase: phase,
          locationAccentColor: const Color(0xff00766a),
        ),
        force: true,
      );
      final properties =
          await controller.applied.future.timeout(const Duration(seconds: 10));
      expect(properties.circleRadius, isNotNull);
      expect(properties.circleColor, '#00766a');
      expect(properties.circleStrokeColor, '#00766a');
      expect(properties.circleStrokeWidth, 1);
      expect(properties.circlePitchAlignment, 'map');
      expect(properties.circleOpacity, 0.12);
    }
  });
  group('KubusMarkerLayerStyler', () {
    test('interactiveIconImageExpression uses base icon when no selection', () {
      const state = KubusMarkerLayerStyleState(
        pressedMarkerId: null,
        hoveredMarkerId: null,
        selectedMarkerId: null,
        selectionPopAnimationValue: 0.0,
        cubeLayerVisible: false,
      );

      final expr = KubusMarkerLayerStyler.interactiveIconImageExpression(state);
      expect(expr, equals(const <Object>['get', 'icon']));
    });

    test('selection preserves the same marker artwork', () {
      const state = KubusMarkerLayerStyleState(
        pressedMarkerId: null,
        hoveredMarkerId: null,
        selectedMarkerId: 'm1',
        selectionPopAnimationValue: 0.0,
        cubeLayerVisible: false,
      );

      final expr = KubusMarkerLayerStyler.interactiveIconImageExpression(state);
      expect(expr, equals(const <Object>['get', 'icon']));
    });

    test('interactiveIconSizeExpression matches base expression when idle', () {
      const state = KubusMarkerLayerStyleState(
        pressedMarkerId: null,
        hoveredMarkerId: null,
        selectedMarkerId: null,
        selectionPopAnimationValue: 0.0,
        cubeLayerVisible: false,
      );

      final expr = KubusMarkerLayerStyler.interactiveIconSizeExpression(state);
      expect(
        expr,
        equals(
          MapMarkerStyleConfig.iconSizeExpression(
            constantScale: 1.0,
            multiplier: <Object>[
              'coalesce',
              <Object>['get', 'entryScale'],
              1.0,
            ],
          ),
        ),
      );
    });

    test('selection and pointer feedback keep marker size stable', () {
      const state = KubusMarkerLayerStyleState(
        pressedMarkerId: 'p',
        hoveredMarkerId: 'h',
        selectedMarkerId: 's',
        // At rest a selected model returns to its native 44 px body.
        selectionPopAnimationValue: 0.0,
        cubeLayerVisible: false,
      );

      final expr = KubusMarkerLayerStyler.interactiveIconSizeExpression(state);
      expect(
        expr,
        equals(MapMarkerStyleConfig.iconSizeExpression(
          multiplier: <Object>[
            'coalesce',
            <Object>['get', 'entryScale'],
            1.0,
          ],
        )),
      );
    });
  });
}

double _evaluateIconSize(Object expression, double zoom, String markerType) {
  double evaluate(Object value) {
    if (value is num) return value.toDouble();
    final parts = value as List<Object>;
    switch (parts.first) {
      case 'get':
        return markerType == 'institution' ? 1 : 0;
      case 'coalesce':
        for (final item in parts.skip(1)) {
          if (item is num) return item.toDouble();
        }
        return 1;
      case 'case':
        final condition = parts[1] as List<Object>;
        final get = condition[1] as List<Object>;
        final matches = get.first == 'get' &&
            get[1] == 'symbolClass' &&
            markerType == condition[2];
        return evaluate(matches ? parts[2] : parts[3]);
      case '*':
        return parts.skip(1).map(evaluate).reduce((a, b) => a * b);
      case '/':
        return evaluate(parts[1]) / evaluate(parts[2]);
      case 'interpolate':
        final stops = parts.skip(3).toList();
        final firstZoom = (stops[0] as num).toDouble();
        if (zoom <= firstZoom) return evaluate(stops[1]);
        for (var index = 2; index < stops.length; index += 2) {
          final endZoom = (stops[index] as num).toDouble();
          if (zoom <= endZoom) {
            final startZoom = (stops[index - 2] as num).toDouble();
            final fraction = (zoom - startZoom) / (endZoom - startZoom);
            final from = evaluate(stops[index - 1]);
            final to = evaluate(stops[index + 1]);
            return from + ((to - from) * fraction);
          }
        }
        return evaluate(stops.last);
      default:
        throw StateError('Unsupported icon size expression: ${parts.first}');
    }
  }

  return evaluate(expression);
}

bool _containsExpressionNumber(Object? expression, double expected) {
  if (expression is num) return expression.toDouble() == expected;
  if (expression is Iterable) {
    return expression.any(
      (value) => _containsExpressionNumber(value, expected),
    );
  }
  return false;
}
