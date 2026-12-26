import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/shared/map_marker_collision_config.dart';
import 'package:art_kubus/features/map/shared/map_marker_lod.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

const _ids = MapLayersIds(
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
);

class _CapturedLayersController extends Fake implements MapLayersController {
  _CapturedLayersController({this.rejectHitboxSymbol = false});

  final bool rejectHitboxSymbol;
  final Map<String, Map<String, dynamic>> symbolLayers =
      <String, Map<String, dynamic>>{};
  final Map<String, Map<String, dynamic>> circleLayers =
      <String, Map<String, dynamic>>{};
  final Map<String, double?> circleMinZooms = <String, double?>{};
  final Map<String, double?> circleMaxZooms = <String, double?>{};

  @override
  Future<List<dynamic>> getLayerIds() async => <dynamic>[];

  @override
  Future<void> removeLayer(String id) async {}

  @override
  Future<void> removeSource(String id) async {}

  @override
  Future<void> addGeoJsonSource(
    String id,
    Map<String, dynamic> data, {
    String? promoteId,
  }) async {}

  @override
  Future<void> addFillExtrusionLayer(
    String sourceId,
    String layerId,
    ml.FillExtrusionLayerProperties properties,
  ) async {}

  @override
  Future<void> addSymbolLayer(
    String sourceId,
    String layerId,
    ml.SymbolLayerProperties properties,
  ) async {
    if (rejectHitboxSymbol && layerId == _ids.markerHitboxLayerId) {
      throw StateError('test: symbol hitbox rejected');
    }
    symbolLayers[layerId] = properties.toJson();
  }

  @override
  Future<void> addDecorativeSymbolLayer(
    String sourceId,
    String layerId,
    ml.SymbolLayerProperties properties,
  ) async {
    symbolLayers[layerId] = properties.toJson();
  }

  @override
  Future<void> addCircleLayer(
    String sourceId,
    String layerId,
    ml.CircleLayerProperties properties, {
    double? minzoom,
    double? maxzoom,
    dynamic filter,
  }) async {
    circleLayers[layerId] = properties.toJson();
    circleMinZooms[layerId] = minzoom;
    circleMaxZooms[layerId] = maxzoom;
  }

  @override
  Future<void> addFillLayer(
    String sourceId,
    String layerId,
    ml.FillLayerProperties properties,
  ) async {}

  @override
  Future<void> addLineLayer(
    String sourceId,
    String layerId,
    ml.LineLayerProperties properties, {
    dynamic filter,
  }) async {}

  @override
  Future<void> addImage(String name, Uint8List bytes) async {}

  @override
  Future<void> setGeoJsonSource(
    String sourceId,
    Map<String, dynamic> data,
  ) async {}

  @override
  Future<void> setLayerVisibility(String layerId, bool visible) async {}

  @override
  Future<void> setLayerProperties(
    String layerId,
    ml.LayerProperties properties,
  ) async {}

  @override
  Future<void> setPaintProperty(
      String layerId, String name, Object value) async {}

  @override
  Future<void> setLayoutProperty(
      String layerId, String name, Object value) async {}
}

Future<_CapturedLayersController> _captureLayers({
  required bool web,
  bool rejectHitboxSymbol = false,
}) async {
  final controller =
      _CapturedLayersController(rejectHitboxSymbol: rejectHitboxSymbol);
  final manager = MapLayersManager(
    controller: controller,
    ids: _ids,
    debugTracing: false,
    isWeb: web,
    symbolRasterPixelRatio: web ? 2 : 1,
  );
  manager.onNewStyle(styleEpoch: 1);
  manager.updateThemeSpec(
    const MapLayersThemeSpec(
      locationFill: Colors.blue,
      locationStroke: Colors.white,
    ),
  );
  await manager.ensureInitialized(styleEpoch: 1);
  await manager.syncGangPresence(
    styleEpoch: 1,
    featureCollection: <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <Map<String, dynamic>>[],
    },
    images: const <String, Uint8List>{},
    properties: MapLayersManager.gangSymbolProperties(),
  );
  return controller;
}

void main() {
  test('flat, cube and hitbox symbols share the painted bottom anchor',
      () async {
    for (final web in <bool>[true, false]) {
      final layers = await _captureLayers(web: web);
      for (final id in <String>[
        _ids.markerLayerId,
        _ids.cubeIconLayerId,
        _ids.markerHitboxLayerId,
      ]) {
        expect(
          layers.symbolLayers[id]!['icon-anchor'],
          'bottom',
          reason: '${web ? 'web' : 'native'} $id anchor',
        );
      }
    }
  });

  test('the validator rejects zoom hidden under a property operator', () {
    expect(
      () => _validateCameraZoomRule(<Object>[
        'case',
        true,
        <Object>[
          'interpolate',
          <Object>['linear'],
          <Object>['zoom'],
          0,
          1,
          1,
          2
        ],
        0,
      ]),
      throwsA(isA<StateError>()),
    );
  });

  test('every generated symbol and circle expression obeys MapLibre zoom rules',
      () async {
    for (final web in <bool>[true, false]) {
      for (final rejectHitboxSymbol in <bool>[false, true]) {
        final layers = await _captureLayers(
          web: web,
          rejectHitboxSymbol: rejectHitboxSymbol,
        );
        expect(layers.symbolLayers, isNotEmpty);
        expect(layers.symbolLayers.keys,
            contains(MapLayersManager.gangPresenceLayerId));
        expect(layers.circleLayers, isNotEmpty);
        for (final entry in layers.symbolLayers.entries) {
          for (final property in entry.value.entries) {
            _validateCameraZoomRule(
              property.value,
              propertyName:
                  '${web ? 'web' : 'native'} symbol ${entry.key}.${property.key}',
            );
          }
        }
        for (final entry in layers.circleLayers.entries) {
          for (final property in entry.value.entries) {
            _validateCameraZoomRule(
              property.value,
              propertyName:
                  '${web ? 'web' : 'native'} circle ${entry.key}.${property.key}',
            );
          }
        }
      }
    }
  });

  test('both platform hitbox expressions obey MapLibre zoom rules', () {
    for (final web in <bool>[true, false]) {
      _validateCameraZoomRule(
        MapMarkerCollisionConfig.hitboxIconSizeExpression(web: web),
        propertyName: '${web ? 'web' : 'native'} hitbox icon-size',
      );
      _validateCameraZoomRule(
        MapMarkerCollisionConfig.hitboxRadiusExpression(web: web),
        propertyName: '${web ? 'web' : 'native'} hitbox circle-radius',
      );
    }
  });

  test('runtime symbol style expressions obey MapLibre zoom rules', () {
    for (final web in <bool>[true, false]) {
      final state = KubusMarkerLayerStyleState(
        pressedMarkerId: null,
        hoveredMarkerId: null,
        selectedMarkerId: null,
        selectionPopAnimationValue: 0,
        cubeLayerVisible: false,
        rasterPixelRatio: web ? 2 : 1,
      );
      final expressions = <Object>[
        KubusMarkerLayerStyler.interactiveIconSizeExpression(state),
        KubusMarkerLayerStyler.interactiveIconSizeExpression(
          state,
          constantScale: MapMarkerStyleConfig.pitchedSymbolScale,
        ),
        KubusMarkerLayerStyler.interactiveIconSizeExpression(
          state,
          cover: true,
        ),
        KubusMarkerLod.markerOpacityExpression(
          entryOpacity: const <Object>[
            'coalesce',
            <Object>['get', 'entryOpacity'],
            1.0,
          ],
        ),
      ];
      for (final expression in expressions) {
        _validateCameraZoomRule(
          expression,
          propertyName: '${web ? 'web' : 'native'} runtime symbol expression',
        );
      }
    }
  });

  test('circle fallback center tracks its radius at z11, z16 and z18',
      () async {
    final layers = await _captureLayers(
      web: false,
      rejectHitboxSymbol: true,
    );
    final properties = layers.circleLayers[_ids.markerHitboxLayerId]!;
    final radiusExpression = properties['circle-radius'] as Object;
    final translateExpression = properties['circle-translate'] as Object;

    for (final zoom in <double>[11, 16, 18]) {
      for (final symbolClass in <String>['artwork', 'institution']) {
        final properties = <String, Object?>{'symbolClass': symbolClass};
        final radius = _evaluateExpression(
          radiusExpression,
          zoom,
          properties: properties,
        );
        final translate = _evaluateVectorExpression(
          translateExpression,
          zoom,
          properties: properties,
        );
        expect(
          translate[1],
          closeTo(-radius, 0.001),
          reason: '$symbolClass center at z$zoom',
        );
      }
    }
  });

  test('circle fallback stays bottom-aligned across far and mid zooms',
      () async {
    for (final web in <bool>[true, false]) {
      final layers = await _captureLayers(
        web: web,
        rejectHitboxSymbol: true,
      );
      final markerLayer = layers.circleLayers[_ids.markerHitboxLayerId]!;
      final radiusExpression = markerLayer['circle-radius'] as Object;
      final translateExpression = markerLayer['circle-translate'] as Object;

      expect(layers.circleMinZooms[_ids.markerHitboxLayerId], isNull);
      expect(layers.circleMaxZooms[_ids.markerHitboxLayerId], isNull);
      expect(layers.circleLayers.keys, isNot(contains('marker-hitbox_bottom')));
      for (final zoom in <double>[3, 5.75, 6, 12]) {
        for (final symbolClass in <String>['artwork', 'institution']) {
          final properties = <String, Object?>{'symbolClass': symbolClass};
          final radius = _evaluateExpression(
            radiusExpression,
            zoom,
            properties: properties,
          );
          final translate = _evaluateVectorExpression(
            translateExpression,
            zoom,
            properties: properties,
          );
          expect(
            translate[1],
            closeTo(-radius, 0.001),
            reason: '${web ? 'web' : 'native'} $symbolClass center at z$zoom',
          );
        }
      }
    }
  });

  test('prints web and native hitbox expressions as JSON', () async {
    final webSymbol = await _captureLayers(web: true);
    final webFallback =
        await _captureLayers(web: true, rejectHitboxSymbol: true);
    final nativeSymbol = await _captureLayers(web: false);
    final nativeFallback =
        await _captureLayers(web: false, rejectHitboxSymbol: true);
    final expressions = <String, Object>{
      'web': _platformHitboxExpressions(webSymbol, webFallback),
      'native': _platformHitboxExpressions(nativeSymbol, nativeFallback),
    };
    stdout.writeln('HITBOX_EXPRESSIONS_JSON_BEGIN');
    stdout.writeln(const JsonEncoder().convert(expressions));
    stdout.writeln('HITBOX_EXPRESSIONS_JSON_END');
  });
}

Map<String, Object> _platformHitboxExpressions(
  _CapturedLayersController symbolLayers,
  _CapturedLayersController layers,
) =>
    <String, Object>{
      'icon-anchor': symbolLayers
          .symbolLayers[_ids.markerHitboxLayerId]!['icon-anchor'] as Object,
      'icon-size': symbolLayers
          .symbolLayers[_ids.markerHitboxLayerId]!['icon-size'] as Object,
      'circle-radius': layers
          .circleLayers[_ids.markerHitboxLayerId]!['circle-radius'] as Object,
      'circle-translate':
          layers.circleLayers[_ids.markerHitboxLayerId]!['circle-translate']
              as Object,
      'cluster-circle-translate': layers.circleLayers[
          _ids.markerHitboxClusterLayerId]!['circle-translate'] as Object,
    };

void _validateCameraZoomRule(
  Object? expression, {
  String propertyName = 'expression',
}) {
  void visit(Object? node,
      {required bool isRoot, bool directZoomInput = false}) {
    if (node is! List) return;
    if (node.length == 1 && node.single == 'zoom') {
      if (!directZoomInput) {
        throw StateError(
            '$propertyName nests zoom outside the top-level camera input');
      }
      return;
    }

    final operator = node.isEmpty ? null : node.first;
    for (var index = 0; index < node.length; index++) {
      final isCameraInput = isRoot &&
          ((operator == 'interpolate' && index == 2) ||
              (operator == 'step' && index == 1));
      visit(node[index], isRoot: false, directZoomInput: isCameraInput);
    }
  }

  visit(expression, isRoot: true);
}

double _evaluateExpression(
  Object expression,
  double zoom, {
  Map<String, Object?> properties = const <String, Object?>{},
}) {
  if (expression is num) return expression.toDouble();
  final values = expression as List<Object>;
  switch (values.first) {
    case 'interpolate':
      final stops = values.skip(3).toList();
      final firstZoom = (stops[0] as num).toDouble();
      if (zoom <= firstZoom) {
        return _evaluateExpression(stops[1], zoom, properties: properties);
      }
      for (var index = 2; index < stops.length; index += 2) {
        final endZoom = (stops[index] as num).toDouble();
        if (zoom <= endZoom) {
          final startZoom = (stops[index - 2] as num).toDouble();
          final from = _evaluateExpression(
            stops[index - 1],
            zoom,
            properties: properties,
          );
          final to = _evaluateExpression(
            stops[index + 1],
            zoom,
            properties: properties,
          );
          final fraction = (zoom - startZoom) / (endZoom - startZoom);
          return from + ((to - from) * fraction);
        }
      }
      return _evaluateExpression(stops.last, zoom, properties: properties);
    case 'case':
      return _evaluateExpression(
        _caseBranch(values, properties),
        zoom,
        properties: properties,
      );
    case 'max':
      return values
          .skip(1)
          .map((value) =>
              _evaluateExpression(value, zoom, properties: properties))
          .reduce((a, b) => a > b ? a : b);
    case 'min':
      return values
          .skip(1)
          .map((value) =>
              _evaluateExpression(value, zoom, properties: properties))
          .reduce((a, b) => a < b ? a : b);
    case '*':
      return values
          .skip(1)
          .map((value) =>
              _evaluateExpression(value, zoom, properties: properties))
          .reduce((a, b) => a * b);
    case '/':
      return _evaluateExpression(values[1], zoom, properties: properties) /
          _evaluateExpression(values[2], zoom, properties: properties);
    default:
      throw StateError('Unsupported expression operator: ${values.first}');
  }
}

List<double> _evaluateVectorExpression(
  Object expression,
  double zoom, {
  Map<String, Object?> properties = const <String, Object?>{},
}) {
  if (expression is List &&
      expression.isNotEmpty &&
      expression.first == 'case') {
    return _evaluateVectorExpression(
      _caseBranch(expression, properties),
      zoom,
      properties: properties,
    );
  }
  if (expression is List &&
      expression.isNotEmpty &&
      expression.first == 'interpolate') {
    final values = expression;
    final stops = values.skip(3).toList();
    final firstZoom = (stops[0] as num).toDouble();
    if (zoom <= firstZoom) {
      return _evaluateVectorExpression(
        stops[1],
        zoom,
        properties: properties,
      );
    }
    for (var index = 2; index < stops.length; index += 2) {
      final endZoom = (stops[index] as num).toDouble();
      if (zoom <= endZoom) {
        final startZoom = (stops[index - 2] as num).toDouble();
        final from = _evaluateVectorExpression(
          stops[index - 1],
          zoom,
          properties: properties,
        );
        final to = _evaluateVectorExpression(
          stops[index + 1],
          zoom,
          properties: properties,
        );
        final fraction = (zoom - startZoom) / (endZoom - startZoom);
        return <double>[
          from[0] + ((to[0] - from[0]) * fraction),
          from[1] + ((to[1] - from[1]) * fraction),
        ];
      }
    }
    return _evaluateVectorExpression(
      stops.last,
      zoom,
      properties: properties,
    );
  }
  if (expression is List &&
      expression.length == 2 &&
      expression.first == 'literal') {
    return _evaluateVectorExpression(
      expression[1]!,
      zoom,
      properties: properties,
    );
  }
  final vector = expression as List<dynamic>;
  return <double>[
    (vector[0] as num).toDouble(),
    (vector[1] as num).toDouble(),
  ];
}

Object _caseBranch(
  List<dynamic> expression,
  Map<String, Object?> properties,
) {
  final condition = expression[1];
  if (condition is List && condition.length == 3 && condition.first == '==') {
    final left = condition[1];
    final right = condition[2];
    final leftValue = left is List &&
            left.length == 2 &&
            left.first == 'get' &&
            left[1] is String
        ? properties[left[1] as String]
        : left;
    return leftValue == right
        ? expression[2] as Object
        : expression[3] as Object;
  }
  return expression[3] as Object;
}
