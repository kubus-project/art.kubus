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
    expect(expression, contains(19.0));
    expect(expression, contains(0.58));
    expect(expression, contains(0.72));
    expect(expression, contains(MapMarkerStyleConfig.stableCloseScale));
    for (final pitched in [false, true]) {
      double size(double zoom) =>
          MapMarkerStyleConfig.symbolScale(zoom, pitched: pitched);
      expect(size(19) / size(12), greaterThanOrEqualTo(2.0));
      expect(size(18) / size(15), greaterThan(1.35));
      expect(size(20), greaterThan(size(19)));
      expect(size(24), lessThanOrEqualTo(2.0));
    }
    expect(expression[2], <Object>['zoom']);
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
    for (var i = 4; i < one.length; i += 2) {
      expect(two[i], closeTo((one[i] as num) / 2, 1e-12));
      expect((two[i] as num) * 2, closeTo(one[i] as num, 1e-12));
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
      expect(cover.iconSize, canonical.iconSize);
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
