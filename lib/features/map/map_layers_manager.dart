import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'shared/map_marker_collision_config.dart';
import 'shared/map_marker_lod.dart';
import '../../utils/maplibre_style_utils.dart';
import '../../widgets/map_marker_style_config.dart';

/// Minimal controller surface used by [MapLayersManager].
///
/// This keeps [MapLayersManager] unit-testable without requiring the concrete
/// plugin controller implementation.
abstract class MapLayersController {
  Future<List<dynamic>> getLayerIds();

  Future<void> removeLayer(String id);
  Future<void> removeSource(String id);

  Future<void> addGeoJsonSource(
    String id,
    Map<String, dynamic> data, {
    String? promoteId,
  });

  Future<void> addFillExtrusionLayer(
    String sourceId,
    String layerId,
    ml.FillExtrusionLayerProperties properties,
  );

  Future<void> addSymbolLayer(
    String sourceId,
    String layerId,
    ml.SymbolLayerProperties properties,
  );

  /// Adds a paint-only symbol layer that must not receive map presses.
  ///
  /// Test controllers can keep the default implementation; the production
  /// MapLibre adapter explicitly disables feature interaction.
  Future<void> addDecorativeSymbolLayer(
    String sourceId,
    String layerId,
    ml.SymbolLayerProperties properties,
  ) =>
      addSymbolLayer(sourceId, layerId, properties);

  Future<void> addCircleLayer(
    String sourceId,
    String layerId,
    ml.CircleLayerProperties properties, {
    double? minzoom,
    double? maxzoom,
    dynamic filter,
  });

  Future<void> addFillLayer(
    String sourceId,
    String layerId,
    ml.FillLayerProperties properties,
  );

  Future<void> addLineLayer(
    String sourceId,
    String layerId,
    ml.LineLayerProperties properties, {
    dynamic filter,
  });

  Future<void> addImage(String name, Uint8List bytes);

  Future<void> setGeoJsonSource(String sourceId, Map<String, dynamic> data);
  Future<void> setLayerVisibility(String layerId, bool visible);
  Future<void> setLayerProperties(
    String layerId,
    ml.LayerProperties properties,
  );

  /// Optional API: implemented via dynamic invocation to tolerate plugin
  /// version differences.
  Future<void> setPaintProperty(String layerId, String name, Object value);
  Future<void> setLayoutProperty(String layerId, String name, Object value);
}

class MapLibreLayersController implements MapLayersController {
  MapLibreLayersController(this._controller);

  final ml.MapLibreMapController _controller;

  @override
  Future<void> addFillLayer(
    String sourceId,
    String layerId,
    ml.FillLayerProperties properties,
  ) =>
      _controller.addFillLayer(
        sourceId,
        layerId,
        properties,
        enableInteraction: false,
      );

  @override
  Future<List<dynamic>> getLayerIds() => _controller.getLayerIds();

  @override
  Future<void> removeLayer(String id) => _controller.removeLayer(id);

  @override
  Future<void> removeSource(String id) => _controller.removeSource(id);

  @override
  Future<void> addGeoJsonSource(
    String id,
    Map<String, dynamic> data, {
    String? promoteId,
  }) {
    return _controller.addGeoJsonSource(id, data, promoteId: promoteId);
  }

  @override
  Future<void> addFillExtrusionLayer(
    String sourceId,
    String layerId,
    ml.FillExtrusionLayerProperties properties,
  ) {
    return _controller.addFillExtrusionLayer(sourceId, layerId, properties);
  }

  @override
  Future<void> addSymbolLayer(
    String sourceId,
    String layerId,
    ml.SymbolLayerProperties properties,
  ) {
    return _controller.addSymbolLayer(sourceId, layerId, properties);
  }

  @override
  Future<void> addDecorativeSymbolLayer(
    String sourceId,
    String layerId,
    ml.SymbolLayerProperties properties,
  ) {
    return _controller.addSymbolLayer(
      sourceId,
      layerId,
      properties,
      enableInteraction: false,
    );
  }

  @override
  Future<void> addCircleLayer(
    String sourceId,
    String layerId,
    ml.CircleLayerProperties properties, {
    double? minzoom,
    double? maxzoom,
    dynamic filter,
  }) {
    return _controller.addCircleLayer(
      sourceId,
      layerId,
      properties,
      minzoom: minzoom,
      maxzoom: maxzoom,
      filter: filter,
      // Circle layers stay interactive, as before: on web a tap is delivered
      // only for interactive layers, and the circle hit areas are the tap
      // target when the symbol hit layer cannot be installed.
    );
  }

  @override
  Future<void> addLineLayer(
    String sourceId,
    String layerId,
    ml.LineLayerProperties properties, {
    dynamic filter,
  }) {
    return _controller.addLineLayer(
      sourceId,
      layerId,
      properties,
      filter: filter,
      enableInteraction: false,
    );
  }

  @override
  Future<void> addImage(String name, Uint8List bytes) {
    return _controller.addImage(name, bytes);
  }

  @override
  Future<void> setGeoJsonSource(String sourceId, Map<String, dynamic> data) {
    return _controller.setGeoJsonSource(sourceId, data);
  }

  @override
  Future<void> setLayerVisibility(String layerId, bool visible) {
    return _controller.setLayerVisibility(layerId, visible);
  }

  @override
  Future<void> setLayerProperties(
    String layerId,
    ml.LayerProperties properties,
  ) {
    return _controller.setLayerProperties(layerId, properties);
  }

  @override
  Future<void> setPaintProperty(
    String layerId,
    String name,
    Object value,
  ) async {
    final dyn = _controller as dynamic;
    final Future<dynamic> future = dyn.setPaintProperty(layerId, name, value);
    await future;
  }

  @override
  Future<void> setLayoutProperty(
    String layerId,
    String name,
    Object value,
  ) async {
    final dyn = _controller as dynamic;
    final Future<dynamic> future = dyn.setLayoutProperty(layerId, name, value);
    await future;
  }
}

/// Complete accuracy style: layer updates replace paint properties on web.
ml.CircleLayerProperties kubusLocationAccuracyProperties({
  required Color color,
  double pulsePhase = 0,
}) =>
    ml.CircleLayerProperties(
      circleRadius: const <Object>[
        'interpolate',
        <Object>['exponential', 2],
        <Object>['zoom'],
        0,
        <Object>[
          'coalesce',
          <Object>['get', 'accuracyRadiusZ0'],
          0,
        ],
        24,
        <Object>[
          '*',
          16777216,
          <Object>[
            'coalesce',
            <Object>['get', 'accuracyRadiusZ0'],
            0,
          ],
        ],
      ],
      circleColor: MapLibreStyleUtils.hexRgb(color),
      circleOpacity: 0.12,
      circleStrokeColor: MapLibreStyleUtils.hexRgb(color),
      circleStrokeWidth: 1,
      circleStrokeOpacity: 0.24,
      circlePitchAlignment: 'map',
    );

/// Decorative pulse, independent of positional uncertainty. Paint only.
ml.CircleLayerProperties kubusLocationPulseProperties({
  required double phase,
  required bool reduceMotion,
}) =>
    ml.CircleLayerProperties(
      circleRadius: MapMarkerStyleConfig.pulseRadiusForPhase(phase),
      circleStrokeOpacity:
          reduceMotion ? 0 : MapMarkerStyleConfig.pulseOpacityForPhase(phase),
    );

@immutable
class KubusMarkerLayerStyleState {
  const KubusMarkerLayerStyleState({
    required this.pressedMarkerId,
    required this.hoveredMarkerId,
    required this.selectedMarkerId,
    required this.selectionPopAnimationValue,
    required this.cubeLayerVisible,
    this.markerPulsePhase = 0.0,
    this.reduceMotion = false,
    this.locationAccentColor,
    this.markerBadgeBobOffsetPx = 0.0,
    this.rasterPixelRatio = 1.0,
  });

  final String? pressedMarkerId;
  final String? hoveredMarkerId;
  final String? selectedMarkerId;

  /// 0..1 from the marker selection pop animation controller.
  final double selectionPopAnimationValue;

  final bool cubeLayerVisible;

  /// 0..1 ambient pulse phase driving the soft ring around each dot.
  final double markerPulsePhase;
  final bool reduceMotion;
  final Color? locationAccentColor;

  /// Current vertical bob offset (screen px) of the floating marker badge.
  final double markerBadgeBobOffsetPx;
  final double rasterPixelRatio;
}

/// Centralizes marker/cube icon layer styling updates.
///
/// Both mobile and desktop map screens were previously maintaining duplicated
/// logic to:
/// - build interaction expressions (hover/press/selection)
/// - throttle style updates
/// - queue updates when MapLibre rejects concurrent calls
///
/// This helper keeps behavior stable while making styling a single source of
/// truth.
/// The SDK otherwise serializes every absent property as null, resetting
/// unrelated layout/paint. A patch must contain only the supplied properties.
class _KubusLayerPropertyPatch implements ml.LayerProperties {
  _KubusLayerPropertyPatch(this.values);
  final Map<String, dynamic> values;
  @override
  Map<String, dynamic> toJson({bool skipNulls = true}) => Map.of(values);
}

class KubusMarkerLayerStyler {
  ml.MapLibreMapController? _cachedController;
  int? _cachedEpoch;
  final Map<String, Map<String, String>> _appliedProperties = {};

  Future<void> _setChangedProperties(
    ml.MapLibreMapController controller,
    String layerId,
    ml.LayerProperties properties,
  ) async {
    final previous = _appliedProperties[layerId] ?? <String, String>{};
    final supplied = properties.toJson();
    final signatures = supplied.map(
      (key, value) => MapEntry(key, jsonEncode(value)),
    );
    final changes = <String, dynamic>{
      for (final entry in supplied.entries)
        if (previous[entry.key] != signatures[entry.key])
          entry.key: entry.value,
    };
    if (changes.isEmpty) return;
    await controller.setLayerProperties(
      layerId,
      _KubusLayerPropertyPatch(changes),
    );
    if (identical(_cachedController, controller)) {
      _appliedProperties[layerId] = {...previous, ...signatures};
    }
  }

  KubusMarkerLayerStyler({
    Duration minInterval = const Duration(milliseconds: 66),
  }) : _minIntervalMs = minInterval.inMilliseconds;

  final int _minIntervalMs;

  int _lastMarkerLayerStyleUpdateMs = 0;
  bool _markerLayerStyleUpdateInFlight = false;
  bool _markerLayerStyleUpdateQueued = false;

  void requestUpdate({
    required ml.MapLibreMapController? controller,
    required bool styleInitialized,
    required int styleEpoch,
    required int Function() getCurrentStyleEpoch,
    required Set<String> managedLayerIds,
    required String markerLayerId,
    required String cubeIconLayerId,
    required KubusMarkerLayerStyleState state,
    String? pulseLayerId,
    String? locationAccuracyLayerId,
    String? locationHeadingLayerId,
    String? locationPulseLayerId,
    bool force = false,
  }) {
    if (controller == null) return;
    if (!styleInitialized) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!force && nowMs - _lastMarkerLayerStyleUpdateMs < _minIntervalMs) {
      return;
    }
    _lastMarkerLayerStyleUpdateMs = nowMs;

    if (_markerLayerStyleUpdateInFlight) {
      _markerLayerStyleUpdateQueued = true;
      return;
    }

    _markerLayerStyleUpdateInFlight = true;
    unawaited(
      _applyMarkerLayerStyle(
        controller: controller,
        styleEpoch: styleEpoch,
        getCurrentStyleEpoch: getCurrentStyleEpoch,
        styleInitialized: styleInitialized,
        managedLayerIds: managedLayerIds,
        markerLayerId: markerLayerId,
        cubeIconLayerId: cubeIconLayerId,
        pulseLayerId: pulseLayerId,
        locationAccuracyLayerId: locationAccuracyLayerId,
        locationHeadingLayerId: locationHeadingLayerId,
        locationPulseLayerId: locationPulseLayerId,
        state: state,
      ).whenComplete(() {
        _markerLayerStyleUpdateInFlight = false;
        if (_markerLayerStyleUpdateQueued) {
          _markerLayerStyleUpdateQueued = false;
          requestUpdate(
            controller: controller,
            styleInitialized: styleInitialized,
            styleEpoch: getCurrentStyleEpoch(),
            getCurrentStyleEpoch: getCurrentStyleEpoch,
            managedLayerIds: managedLayerIds,
            markerLayerId: markerLayerId,
            cubeIconLayerId: cubeIconLayerId,
            pulseLayerId: pulseLayerId,
            locationAccuracyLayerId: locationAccuracyLayerId,
            locationHeadingLayerId: locationHeadingLayerId,
            locationPulseLayerId: locationPulseLayerId,
            state: state,
            force: true,
          );
        }
      }),
    );
  }

  static Object interactiveIconSizeExpression(
    KubusMarkerLayerStyleState state, {
    double constantScale = 1.0,
    bool cover = false,
  }) {
    final entryScale = <Object>[
      'coalesce',
      <Object>['get', 'entryScale'],
      1.0,
    ];

    return MapMarkerStyleConfig.iconSizeExpression(
      constantScale: constantScale,
      rasterPixelRatio: cover
          ? MapMarkerStyleConfig.coverRasterPixelRatio(state.rasterPixelRatio)
          : state.rasterPixelRatio,
      multiplier: entryScale,
      largeImageScaleProperty: cover ? 'coverRasterScale' : 'iconRasterScale',
    );
  }

  static Object interactiveIconImageExpression(
    KubusMarkerLayerStyleState state, {
    bool cover = false,
  }) {
    final base = cover ? 'coverIcon' : 'icon';
    final Object baseImage = cover
        ? <Object>[
            'coalesce',
            <Object>['get', base],
            '',
          ]
        : <Object>['get', base];
    return baseImage;
  }

  Future<void> _applyMarkerLayerStyle({
    required ml.MapLibreMapController controller,
    required int styleEpoch,
    required int Function() getCurrentStyleEpoch,
    required bool styleInitialized,
    required Set<String> managedLayerIds,
    required String markerLayerId,
    required String cubeIconLayerId,
    required KubusMarkerLayerStyleState state,
    String? pulseLayerId,
    String? locationAccuracyLayerId,
    String? locationHeadingLayerId,
    String? locationPulseLayerId,
  }) async {
    if (!styleInitialized) return;
    if (styleEpoch != getCurrentStyleEpoch()) return;
    if (!identical(_cachedController, controller) ||
        _cachedEpoch != styleEpoch) {
      _cachedController = controller;
      _cachedEpoch = styleEpoch;
      _appliedProperties.clear();
    }

    final canStyleMarkerLayer = managedLayerIds.contains(markerLayerId);
    final canStyleCubeIconLayer = managedLayerIds.contains(cubeIconLayerId);
    final canStylePulseLayer =
        pulseLayerId != null && managedLayerIds.contains(pulseLayerId);
    final canStyleAccuracyLayer = locationAccuracyLayerId != null &&
        managedLayerIds.contains(locationAccuracyLayerId) &&
        state.locationAccentColor != null;
    if (!canStyleMarkerLayer &&
        !canStyleCubeIconLayer &&
        !canStylePulseLayer &&
        !canStyleAccuracyLayer) {
      return;
    }

    final iconImage = interactiveIconImageExpression(state);
    final iconSize = interactiveIconSizeExpression(state);
    final cubeIconSize = interactiveIconSizeExpression(
      state,
      constantScale: MapMarkerStyleConfig.pitchedSymbolScale,
    );
    // Clusters carry entryScale/entryOpacity like markers, so both share the
    // same entry/regroup animation; features without the property stay opaque.
    // The marker keeps the same opacity curve while selection changes.
    final iconOpacity = KubusMarkerLod.markerOpacityExpression(
      entryOpacity: const <Object>[
        'coalesce',
        <Object>['get', 'entryOpacity'],
        1.0,
      ],
    );

    final markerVisible = !state.cubeLayerVisible;
    final cubeIconVisible = state.cubeLayerVisible;

    // Lift the selected badge above its neighbours (lower sort key draws first).
    final selectedId = state.selectedMarkerId;
    final Object symbolSortKey = selectedId == null
        ? 1.0
        : <Object>[
            'case',
            <Object>[
              '==',
              <Object>['id'],
              selectedId,
            ],
            2.0,
            1.0,
          ];

    try {
      if (canStyleMarkerLayer) {
        if (!styleInitialized || styleEpoch != getCurrentStyleEpoch()) return;
        await _setChangedProperties(
          controller,
          markerLayerId,
          ml.SymbolLayerProperties(
            iconImage: iconImage,
            iconSize: iconSize,
            iconOpacity: iconOpacity,
            iconAllowOverlap: true,
            iconIgnorePlacement: true,
            // The badge body meets the geographic point and stays upright in
            // screen space while the map is pitched or rotated.
            iconAnchor: KubusMarkerLod.hitboxAnchor,
            iconPitchAlignment: 'viewport',
            iconRotationAlignment: 'viewport',
            // Ambient movement is paint, not layout. Updating iconOffset each
            // frame re-builds symbol buckets and can invalidate feature queries
            // while a camera/source update is in flight.
            iconOffset: MapMarkerStyleConfig.badgeBobOffset(0),
            iconTranslate: MapMarkerStyleConfig.badgeBobOffset(0),
            iconTranslateAnchor: 'viewport',
            symbolSortKey: symbolSortKey,
            visibility: markerVisible ? 'visible' : 'none',
          ),
        );
      }

      if (canStylePulseLayer) {
        if (!styleInitialized || styleEpoch != getCurrentStyleEpoch()) return;
        await _setChangedProperties(
          controller,
          pulseLayerId,
          ml.CircleLayerProperties(
            circleRadius: MapMarkerStyleConfig.pulseRadiusForPhase(
              state.markerPulsePhase,
            ),
            circleColor: const <Object>['get', 'color'],
            circleOpacity: 0.0,
            circleBlur: 0.35,
            circleStrokeWidth: 0.0,
            circlePitchAlignment: 'map',
          ),
        );
      }

      if (canStyleAccuracyLayer) {
        if (!styleInitialized || styleEpoch != getCurrentStyleEpoch()) return;
        await _setChangedProperties(
          controller,
          locationAccuracyLayerId,
          kubusLocationAccuracyProperties(
            color: state.locationAccentColor!,
            pulsePhase: state.markerPulsePhase,
          ),
        );
      }

      if (locationPulseLayerId != null &&
          managedLayerIds.contains(locationPulseLayerId)) {
        if (!styleInitialized || styleEpoch != getCurrentStyleEpoch()) return;
        await _setChangedProperties(
          controller,
          locationPulseLayerId,
          kubusLocationPulseProperties(
            phase: state.markerPulsePhase,
            reduceMotion: state.reduceMotion,
          ),
        );
      }

      if (canStyleCubeIconLayer) {
        if (!styleInitialized || styleEpoch != getCurrentStyleEpoch()) return;
        await _setChangedProperties(
          controller,
          cubeIconLayerId,
          ml.SymbolLayerProperties(
            iconImage: iconImage,
            iconSize: cubeIconSize,
            iconOpacity: iconOpacity,
            iconAllowOverlap: true,
            iconIgnorePlacement: true,
            iconAnchor: KubusMarkerLod.hitboxAnchor,
            iconPitchAlignment: 'viewport',
            iconRotationAlignment: 'viewport',
            iconOffset: MapMarkerStyleConfig.badgeBobOffset(0),
            iconTranslate: MapMarkerStyleConfig.badgeBobOffset(0),
            iconTranslateAnchor: 'viewport',
            visibility: cubeIconVisible ? 'visible' : 'none',
          ),
        );
      }
      final coverLayerId = '${markerLayerId}_cover';
      if (managedLayerIds.contains(coverLayerId)) {
        if (!styleInitialized || styleEpoch != getCurrentStyleEpoch()) return;
        await _setChangedProperties(
          controller,
          coverLayerId,
          ml.SymbolLayerProperties(
            iconImage: interactiveIconImageExpression(state, cover: true),
            iconSize: interactiveIconSizeExpression(state,
                cover: true,
                constantScale: cubeIconVisible
                    ? MapMarkerStyleConfig.pitchedSymbolScale
                    : 1),
            iconOpacity: KubusMarkerLod.markerOpacityExpression(
              entryOpacity: const <Object>[
                '*',
                <Object>[
                  'coalesce',
                  <Object>['get', 'entryOpacity'],
                  1.0,
                ],
                <Object>[
                  'coalesce',
                  <Object>['get', 'coverReveal'],
                  0.0,
                ],
              ],
            ),
            iconAllowOverlap: true,
            iconIgnorePlacement: true,
            iconAnchor: KubusMarkerLod.hitboxAnchor,
            iconPitchAlignment: 'viewport',
            iconRotationAlignment: 'viewport',
            iconOffset: cubeIconVisible
                ? MapMarkerStyleConfig.isometricBadgeOffset(0)
                : MapMarkerStyleConfig.badgeBobOffset(0),
            iconTranslate: MapMarkerStyleConfig.badgeBobOffset(0),
            iconTranslateAnchor: 'viewport',
            symbolSortKey: symbolSortKey,
          ),
        );
      }
    } catch (_) {
      // Best-effort: style swaps or platform limitations can reject updates.
    }
  }
}

enum MapRenderMode {
  /// Marker symbols (2D) are visible; cube layers are hidden.
  twoD,

  /// Cube extrusion + floating icons (3D) are visible; marker symbols hidden.
  threeD,
}

/// Why a walking-route map mutation succeeded or failed.
///
/// Walking-navigation route rendering is the one map surface that must be
/// observable and retryable: a silently swallowed failure leaves the user with
/// no route line and no recovery path.
enum WalkingRouteMutationStatus {
  success,

  /// The route GeoJSON source is not present in the active style.
  sourceMissing,

  /// One or more required route layers are not present in the active style.
  layerMissing,

  /// Layer installation has not completed for any style epoch yet.
  styleNotReady,

  /// The caller asked for an epoch that is no longer the installed one.
  staleStyleEpoch,

  /// Geometry was rejected before reaching MapLibre.
  invalidGeometry,

  /// MapLibre accepted the call but reported a failure.
  controllerRejected,

  /// An unexpected platform or plugin error.
  platformError,
}

/// Typed outcome of a walking-route source or layer mutation.
@immutable
class WalkingRouteMutationResult {
  const WalkingRouteMutationResult(this.status, {this.detail});

  const WalkingRouteMutationResult.success()
      : status = WalkingRouteMutationStatus.success,
        detail = null;

  final WalkingRouteMutationStatus status;

  /// Coordinate-free diagnostic detail (layer id, error type name).
  final String? detail;

  bool get isSuccess => status == WalkingRouteMutationStatus.success;

  @override
  String toString() => detail == null
      ? 'WalkingRouteMutationResult(${status.name})'
      : 'WalkingRouteMutationResult(${status.name}: $detail)';
}

class MapLayersIds {
  const MapLayersIds({
    required this.markerSourceId,
    required this.markerLayerId,
    required this.markerHitboxLayerId,
    required this.markerHitboxImageId,
    required this.markerDotLayerId,
    required this.markerPulseLayerId,
    required this.cubeLayerId,
    required this.cubeIconLayerId,
    required this.locationSourceId,
    required this.locationLayerId,
    this.walkingRouteSourceId = 'kubus_walking_route',
    this.walkingRouteCasingLayerId = 'kubus_walking_route_casing_layer',
    this.walkingRouteLayerId = 'kubus_walking_route_layer',
    this.walkingRouteConnectorLayerId = 'kubus_walking_route_connector_layer',
    this.walkingLocationSymbolLayerId = 'kubus_walking_location_symbol_layer',
    this.walkingLocationImageId = 'kubus_walking_location_person',
    this.pendingSourceId,
    this.pendingLayerId,
  });

  final String markerSourceId;
  final String markerLayerId;
  String get markerCoverLayerId => '${markerLayerId}_cover';
  final String markerHitboxLayerId;
  String get markerHitboxClusterLayerId => '${markerHitboxLayerId}_cluster';
  final String markerHitboxImageId;

  /// Precise coordinate dot rendered at each marker/cluster point.
  final String markerDotLayerId;

  /// Soft pulsing ring rendered beneath the dot.
  final String markerPulseLayerId;

  final String cubeLayerId;
  final String cubeIconLayerId;

  final String locationSourceId;
  final String locationLayerId;
  String get locationAccuracyLayerId => '${locationLayerId}_accuracy';
  String get locationHeadingLayerId => '${locationLayerId}_heading';
  String get locationPulseLayerId => '${locationLayerId}_pulse';
  String get locationHeadingImageId => '${locationLayerId}_heading_image';

  final String walkingRouteSourceId;
  final String walkingRouteCasingLayerId;
  final String walkingRouteLayerId;
  final String walkingRouteConnectorLayerId;
  final String walkingLocationSymbolLayerId;
  final String walkingLocationImageId;

  final String? pendingSourceId;
  final String? pendingLayerId;

  bool get supportsPending => pendingSourceId != null && pendingLayerId != null;
}

@immutable
class MapLayersThemeSpec {
  const MapLayersThemeSpec({
    required this.locationFill,
    required this.locationStroke,
    this.walkingRouteColor,
    this.walkingRouteCasingColor,
    this.walkingLocationGlyphColor,
    this.walkingLocationGlyphStrokeColor,
    this.isometricPedestalTop,
    this.isometricPedestalLeft,
    this.isometricPedestalRight,
    this.isometricPedestalStroke,
    this.pendingFill,
    this.pendingStroke,
  });

  final Color locationFill;
  final Color locationStroke;

  final Color? walkingRouteColor;
  final Color? walkingRouteCasingColor;
  final Color? walkingLocationGlyphColor;
  final Color? walkingLocationGlyphStrokeColor;
  final Color? isometricPedestalTop;
  final Color? isometricPedestalLeft;
  final Color? isometricPedestalRight;
  final Color? isometricPedestalStroke;

  final Color? pendingFill;
  final Color? pendingStroke;

  /// The same spec with a new accent; every other colour is carried over.
  MapLayersThemeSpec withLocationFill(Color fill) => MapLayersThemeSpec(
        locationFill: fill,
        locationStroke: locationStroke,
        walkingRouteColor: walkingRouteColor,
        walkingRouteCasingColor: walkingRouteCasingColor,
        walkingLocationGlyphColor: walkingLocationGlyphColor,
        walkingLocationGlyphStrokeColor: walkingLocationGlyphStrokeColor,
        isometricPedestalTop: isometricPedestalTop,
        isometricPedestalLeft: isometricPedestalLeft,
        isometricPedestalRight: isometricPedestalRight,
        isometricPedestalStroke: isometricPedestalStroke,
        pendingFill: pendingFill,
        pendingStroke: pendingStroke,
      );

  Color get resolvedWalkingRouteColor => walkingRouteColor ?? locationFill;
  Color get resolvedWalkingRouteCasingColor =>
      walkingRouteCasingColor ?? locationStroke;
  Color get resolvedWalkingLocationGlyphColor =>
      walkingLocationGlyphColor ?? locationFill;
  Color get resolvedWalkingLocationGlyphStrokeColor =>
      walkingLocationGlyphStrokeColor ?? locationStroke;
  Color get resolvedIsometricPedestalTop =>
      isometricPedestalTop ??
      Color.alphaBlend(locationFill.withValues(alpha: 0.18), locationStroke);
  Color get resolvedIsometricPedestalLeft =>
      isometricPedestalLeft ??
      Color.alphaBlend(locationFill.withValues(alpha: 0.10), locationStroke);
  Color get resolvedIsometricPedestalRight =>
      isometricPedestalRight ??
      Color.alphaBlend(locationFill.withValues(alpha: 0.26), locationStroke);
  Color get resolvedIsometricPedestalStroke =>
      isometricPedestalStroke ?? locationFill.withValues(alpha: 0.48);
}

@immutable
class MapLayersManagerStats {
  const MapLayersManagerStats({
    required this.addSourceCalls,
    required this.addLayerCalls,
    required this.removeLayerCalls,
    required this.removeSourceCalls,
    required this.sourceUpdateCalls,
    required this.sourceUpdateSkips,
    required this.layerPropertiesCalls,
    required this.visibilityCalls,
    required this.modeToggles,
  });

  final int addSourceCalls;
  final int addLayerCalls;
  final int removeLayerCalls;
  final int removeSourceCalls;
  final int sourceUpdateCalls;

  /// GeoJSON writes avoided because the canonical payload was unchanged.
  final int sourceUpdateSkips;
  final int layerPropertiesCalls;
  final int visibilityCalls;
  final int modeToggles;
}

class _MarkerSourceWriteRequest {
  _MarkerSourceWriteRequest({
    required this.featureCollection,
    required this.fingerprint,
    required this.styleEpoch,
  });

  final Map<String, dynamic> featureCollection;
  final String fingerprint;
  final int styleEpoch;
  final Completer<bool> completer = Completer<bool>();
}

class _MarkerSourceWriteQueue {
  bool isDraining = false;
  _MarkerSourceWriteRequest? pending;
}

/// Single source of truth for MapLibre source/layer lifecycle.
///
/// Key design constraints:
/// - Screens still own the controller lifecycle (incremental safety).
/// - Initialization is idempotent and guarded against re-entry.
/// - Style swaps are handled by resetting per styleEpoch.
/// - Runtime errors are prevented by design:
///   - missing layer/source operations are best-effort no-ops
///   - all MapLibre calls are wrapped in try/catch
///
/// Note: This manager currently installs the same set of layers/sources that
/// were previously duplicated in `MapScreen` and `DesktopMapScreen`.
class MapLayersManager {
  static const String gangPresenceSourceId = 'kubus_gang_presence_source';
  static const String gangPresenceLayerId = 'kubus_gang_presence_layer';

  MapLayersManager({
    required MapLayersController controller,
    required MapLayersIds ids,
    required bool debugTracing,
    Set<String>? managedLayerIdsOut,
    Set<String>? managedSourceIdsOut,
    Set<String>? registeredMapImagesOut,
    this.symbolRasterPixelRatio = 1,
    @visibleForTesting bool? isWeb,
  })  : _controller = controller,
        _ids = ids,
        _debugTracing = debugTracing,
        isWeb = isWeb ?? kIsWeb,
        _managedLayerIdsOut = managedLayerIdsOut,
        _managedSourceIdsOut = managedSourceIdsOut,
        _registeredMapImagesOut = registeredMapImagesOut;

  /// MapLibre's Flutter bridge registers custom images at pixelRatio 1.
  /// Raster icons use device-density pixels, so symbol size compensates to
  /// preserve the established logical footprint.
  final double symbolRasterPixelRatio;

  @visibleForTesting
  final bool isWeb;

  final MapLayersController _controller;
  final MapLayersIds _ids;
  final bool _debugTracing;

  final Set<String>? _managedLayerIdsOut;
  final Set<String>? _managedSourceIdsOut;
  final Set<String>? _registeredMapImagesOut;

  final Set<String> _layerIds = <String>{};
  final Set<String> _sourceIds = <String>{};
  final Set<String> _registeredImages = <String>{};

  // Retain the exact canonical payload rather than a lossy integer hash: a
  // collision must never suppress marker selection, entry, or spiderfy state.
  // Map keys are sorted while feature/list order remains significant.
  final Map<String, String> _sourceFingerprints = <String, String>{};
  // MapLibre source writes are asynchronous. Keeping every intermediate
  // animation frame in a FIFO queue makes a busy renderer show stale marker
  // topology long after the camera has settled. Each source therefore has one
  // in-flight write and, at most, the latest requested frame waiting behind it.
  final Map<String, _MarkerSourceWriteQueue> _markerSourceWriteQueues =
      <String, _MarkerSourceWriteQueue>{};

  int? _initializedForStyleEpoch;
  MapRenderMode _currentMode = MapRenderMode.twoD;
  MapLayersThemeSpec? _themeSpec;
  // The accent the pulse paint and the heading cone were built with. Both are
  // baked at creation, so a later accent change has to refresh them explicitly.
  Color? _locationDecorationFill;
  Map<String, dynamic> _walkingRouteData = _emptyFeatureCollection();
  bool _walkingNavigationVisible = false;

  /// Runtime type of the error that aborted walking-route layer installation
  /// for the current style, or null when installation succeeded.
  String? _walkingRouteInstallError;

  String get _isometricPedestalImageId =>
      '${_ids.cubeLayerId}_screen_space_image';

  Completer<void>? _initCompleter;

  int _addSourceCalls = 0;
  int _addLayerCalls = 0;
  int _removeLayerCalls = 0;
  int _removeSourceCalls = 0;

  Color? get locationAccentColor => _themeSpec?.locationFill;
  int _sourceUpdateCalls = 0;
  int _sourceUpdateSkips = 0;
  int _layerPropertiesCalls = 0;
  int _visibilityCalls = 0;
  int _modeToggles = 0;

  MapLayersManagerStats get stats => MapLayersManagerStats(
        addSourceCalls: _addSourceCalls,
        addLayerCalls: _addLayerCalls,
        removeLayerCalls: _removeLayerCalls,
        removeSourceCalls: _removeSourceCalls,
        sourceUpdateCalls: _sourceUpdateCalls,
        sourceUpdateSkips: _sourceUpdateSkips,
        layerPropertiesCalls: _layerPropertiesCalls,
        visibilityCalls: _visibilityCalls,
        modeToggles: _modeToggles,
      );

  bool hasLayer(String id) => _layerIds.contains(id);

  bool hasSource(String id) => _sourceIds.contains(id);

  void updateThemeSpec(MapLayersThemeSpec spec) {
    _themeSpec = spec;
  }

  /// The heading cone is a bitmap, so each accent gets its own image id.
  String _locationHeadingImageIdFor(Color fill) =>
      '${_ids.locationHeadingImageId}_${fill.toARGB32().toRadixString(16)}';

  /// Re-colours the location pulse and heading cone after an accent change that
  /// did not reload the style. The dot and accuracy circle are re-coloured by
  /// the caller; these two keep their creation-time colour otherwise.
  Future<void> refreshLocationAccent(Color fill) async {
    final spec = _themeSpec;
    if (spec == null) return;
    _themeSpec = spec.withLocationFill(fill);
    if (_locationDecorationFill == null || _locationDecorationFill == fill) {
      return;
    }
    final epoch = _initializedForStyleEpoch;
    final hex = MapLibreStyleUtils.hexRgb(fill);
    await safeSetLayerProperties(
      _ids.locationPulseLayerId,
      ml.CircleLayerProperties(circleColor: hex, circleStrokeColor: hex),
    );
    if (!hasLayer(_ids.locationHeadingLayerId)) return;
    await _ensureLocationHeadingImageRegistered(_themeSpec!);
    if (_initializedForStyleEpoch != epoch) return;
    await safeSetLayoutProperty(
      _ids.locationHeadingLayerId,
      'icon-image',
      _locationHeadingImageIdFor(fill),
    );
    _locationDecorationFill = fill;
  }

  /// Call this whenever the style is (re)loaded and `styleEpoch` increments.
  ///
  /// This resets cached layer/source knowledge so initialization can safely
  /// re-install everything once per style.
  void onNewStyle({required int styleEpoch}) {
    if (_initializedForStyleEpoch == styleEpoch) return;
    _initializedForStyleEpoch = null;
    _layerIds.clear();
    _sourceIds.clear();
    _registeredImages.clear();
    _sourceFingerprints.clear();
    for (final queue in _markerSourceWriteQueues.values) {
      final pending = queue.pending;
      if (pending != null && !pending.completer.isCompleted) {
        pending.completer.complete(false);
      }
      queue.pending = null;
    }
    _mirrorToScreenSets();
  }

  /// Idempotent initializer.
  ///
  /// - If called multiple times for the same styleEpoch, only the first call
  ///   will perform MapLibre mutations.
  /// - If a previous call is in flight, subsequent calls await it.
  Future<void> ensureInitialized({required int styleEpoch}) async {
    if (_initializedForStyleEpoch == styleEpoch) return;
    final inFlight = _initCompleter;
    if (inFlight != null) return inFlight.future;

    final completer = Completer<void>();
    _initCompleter = completer;

    try {
      if (_themeSpec == null) {
        // Without theme colors we can't configure location/pending layers.
        // Treat as a hard precondition (but don't crash the app).
        if (_debugTracing && kDebugMode) {
          // ignore: avoid_print
          debugPrint('MapLayersManager: missing themeSpec; init skipped');
        }
        return;
      }

      await _installLayersForStyle(styleEpoch: styleEpoch);
      _initializedForStyleEpoch = styleEpoch;
      _mirrorToScreenSets();

      if (_debugTracing && kDebugMode) {
        final s = stats;
        // ignore: avoid_print
        debugPrint(
          'MapLayersManager: initialized styleEpoch=$styleEpoch '
          '(sources=${_sourceIds.length} layers=${_layerIds.length}) '
          'calls(addSource=${s.addSourceCalls} addLayer=${s.addLayerCalls} ',
        );
      }
    } finally {
      completer.complete();
      _initCompleter = null;
    }
  }

  /// Writes marker GeoJSON only when its complete rendered payload changed.
  ///
  /// Returns true after a material write succeeds. Failed writes are not
  /// fingerprinted, and concurrent requests serialize so duplicates can skip.
  Future<bool> upsertMarkerData(Map<String, dynamic> featureCollection) {
    return _upsertMarkerData(featureCollection);
  }

  Future<bool> _upsertMarkerData(Map<String, dynamic> featureCollection) {
    final sourceId = _ids.markerSourceId;
    if (!hasSource(sourceId)) return Future<bool>.value(false);

    final requestedStyleEpoch = _initializedForStyleEpoch;
    if (requestedStyleEpoch == null) return Future<bool>.value(false);
    final fingerprint = _canonicalSourceFingerprint(featureCollection);
    final request = _MarkerSourceWriteRequest(
      featureCollection: featureCollection,
      fingerprint: fingerprint,
      styleEpoch: requestedStyleEpoch,
    );
    final queue = _markerSourceWriteQueues.putIfAbsent(
      sourceId,
      _MarkerSourceWriteQueue.new,
    );

    // Supersede an obsolete queued animation frame. The in-flight write is
    // retained because platform APIs do not support cancellation safely.
    final superseded = queue.pending;
    if (superseded != null && !superseded.completer.isCompleted) {
      superseded.completer.complete(false);
    }
    queue.pending = request;

    if (!queue.isDraining) {
      queue.isDraining = true;
      unawaited(_drainMarkerSourceWrites(sourceId, queue));
    }

    return request.completer.future;
  }

  Future<void> _drainMarkerSourceWrites(
    String sourceId,
    _MarkerSourceWriteQueue queue,
  ) async {
    try {
      while (queue.pending != null) {
        final request = queue.pending!;
        queue.pending = null;
        bool didWrite = false;

        // A style swap/source recreation while queued invalidates this frame.
        if (_initializedForStyleEpoch == request.styleEpoch &&
            hasSource(sourceId)) {
          if (_sourceFingerprints[sourceId] == request.fingerprint) {
            _sourceUpdateSkips += 1;
          } else {
            try {
              _sourceUpdateCalls += 1;
              await _controller.setGeoJsonSource(
                sourceId,
                request.featureCollection,
              );
              if (_initializedForStyleEpoch == request.styleEpoch &&
                  hasSource(sourceId)) {
                _sourceFingerprints[sourceId] = request.fingerprint;
                didWrite = true;
              }
            } catch (_) {
              // Do not commit the fingerprint so a later frame can retry.
            }
          }
        }
        if (!request.completer.isCompleted) {
          request.completer.complete(didWrite);
        }
      }
    } finally {
      queue.isDraining = false;
      if (queue.pending != null) {
        queue.isDraining = true;
        unawaited(_drainMarkerSourceWrites(sourceId, queue));
      } else if (identical(_markerSourceWriteQueues[sourceId], queue)) {
        _markerSourceWriteQueues.remove(sourceId);
      }
    }
  }

  static String _canonicalSourceFingerprint(Object? value) {
    Object? canonicalize(Object? current) {
      if (current is Map) {
        final entries = current.entries.toList()
          ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
        return <String, Object?>{
          for (final entry in entries)
            entry.key.toString(): canonicalize(entry.value),
        };
      }
      if (current is List) {
        return <Object?>[for (final item in current) canonicalize(item)];
      }
      return current;
    }

    return jsonEncode(canonicalize(value));
  }

  Future<void> upsertUserLocationData(
    Map<String, dynamic> featureCollection,
  ) async {
    if (!hasSource(_ids.locationSourceId)) return;
    try {
      _sourceUpdateCalls += 1;
      await _controller.setGeoJsonSource(
        _ids.locationSourceId,
        featureCollection,
      );
    } catch (_) {
      // Best-effort.
    }
  }

  /// Style epoch the currently installed layers belong to, or null when no
  /// installation has completed yet.
  int? get initializedStyleEpoch => _initializedForStyleEpoch;

  /// Route layers that must all exist before a route can be considered drawn.
  List<String> get requiredWalkingRouteLayerIds => <String>[
        _ids.walkingRouteCasingLayerId,
        _ids.walkingRouteLayerId,
        _ids.walkingRouteConnectorLayerId,
      ];

  /// Retains and renders the complete walking route FeatureCollection.
  ///
  /// Route features use `properties.kind == "route"`; short connectors from
  /// the exact user/artwork coordinates to the routable graph use
  /// `properties.kind == "connector"`. Retaining the payload here lets a
  /// MapLibre style reload restore an active navigation session without
  /// waiting for another location or route calculation event.
  ///
  /// Unlike the generic best-effort map mutations, this reports a typed result
  /// so the walking-navigation coordinator can retry instead of caching a
  /// write that never reached MapLibre.
  Future<WalkingRouteMutationResult> upsertWalkingRouteData(
    Map<String, dynamic> featureCollection, {
    int? expectedStyleEpoch,
  }) async {
    // Retain first: the payload is replayed when the next style installs its
    // sources, even if this write cannot land right now.
    _walkingRouteData = Map<String, dynamic>.from(featureCollection);

    if (_initializedForStyleEpoch == null) {
      return const WalkingRouteMutationResult(
        WalkingRouteMutationStatus.styleNotReady,
      );
    }
    if (expectedStyleEpoch != null &&
        expectedStyleEpoch != _initializedForStyleEpoch) {
      return const WalkingRouteMutationResult(
        WalkingRouteMutationStatus.staleStyleEpoch,
      );
    }
    if (!hasSource(_ids.walkingRouteSourceId)) {
      return WalkingRouteMutationResult(
        WalkingRouteMutationStatus.sourceMissing,
        detail: _walkingRouteInstallError ?? _ids.walkingRouteSourceId,
      );
    }

    try {
      _sourceUpdateCalls += 1;
      await _controller.setGeoJsonSource(
        _ids.walkingRouteSourceId,
        _walkingRouteData,
      );
    } catch (error) {
      return WalkingRouteMutationResult(
        WalkingRouteMutationStatus.platformError,
        detail: error.runtimeType.toString(),
      );
    }

    // A style swap that completed while the write was in flight means the
    // payload landed in a source that no longer exists.
    if (expectedStyleEpoch != null &&
        expectedStyleEpoch != _initializedForStyleEpoch) {
      return const WalkingRouteMutationResult(
        WalkingRouteMutationStatus.staleStyleEpoch,
      );
    }
    return const WalkingRouteMutationResult.success();
  }

  /// Shows or hides the route and walking-person marker as one UI state.
  ///
  /// The ordinary location dot remains visible and is shared by navigation;
  /// only the floating walking glyph is toggled here. Reports a typed result so
  /// a rejected visibility write is retried rather than assumed applied.
  Future<WalkingRouteMutationResult> setWalkingNavigationVisibility(
    bool visible, {
    int? expectedStyleEpoch,
  }) async {
    _walkingNavigationVisible = visible;

    if (_initializedForStyleEpoch == null) {
      return const WalkingRouteMutationResult(
        WalkingRouteMutationStatus.styleNotReady,
      );
    }
    if (expectedStyleEpoch != null &&
        expectedStyleEpoch != _initializedForStyleEpoch) {
      return const WalkingRouteMutationResult(
        WalkingRouteMutationStatus.staleStyleEpoch,
      );
    }

    final missing = requiredWalkingRouteLayerIds
        .where((id) => !hasLayer(id))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      return WalkingRouteMutationResult(
        WalkingRouteMutationStatus.layerMissing,
        detail: missing.join(','),
      );
    }

    return _applyWalkingNavigationVisibility(visible);
  }

  /// Applies visibility to whichever walking layers currently exist.
  ///
  /// Used directly during style installation, where the epoch is not published
  /// yet and the public guards would refuse the very write that seeds the
  /// freshly created layers.
  Future<WalkingRouteMutationResult> _applyWalkingNavigationVisibility(
    bool visible,
  ) async {
    // The walking glyph layer is optional: it is skipped when the glyph image
    // could not be rasterized, and its absence must not block the route line.
    final targets = <String>[
      ...requiredWalkingRouteLayerIds.where(hasLayer),
      if (hasLayer(_ids.walkingLocationSymbolLayerId))
        _ids.walkingLocationSymbolLayerId,
    ];
    for (final layerId in targets) {
      try {
        _visibilityCalls += 1;
        await _controller.setLayerVisibility(layerId, visible);
      } catch (error) {
        return WalkingRouteMutationResult(
          WalkingRouteMutationStatus.platformError,
          detail: '$layerId:${error.runtimeType}',
        );
      }
    }
    return const WalkingRouteMutationResult.success();
  }

  Future<void> upsertPendingMarkerData(
    Map<String, dynamic> featureCollection,
  ) async {
    final sourceId = _ids.pendingSourceId;
    if (sourceId == null) return;
    if (!hasSource(sourceId)) return;
    try {
      _sourceUpdateCalls += 1;
      await _controller.setGeoJsonSource(sourceId, featureCollection);
    } catch (_) {
      // Best-effort.
    }
  }

  /// Size, step and fade of the animals. The layer is added once; everything
  /// that changes travels in the feature, and the camera zoom stays the input
  /// of top-level interpolations, as MapLibre requires.
  static ml.SymbolLayerProperties gangSymbolProperties() {
    double width(double zoom) =>
        MapMarkerStyleConfig.symbolSquareWidthPx(zoom, institution: true);
    final stops = <double>[
      for (final (zoom, _) in MapMarkerStyleConfig.symbolScaleStops) zoom,
    ];
    // The zooms where a flat or pitched marker is 60 and 68 px wide.
    double zoomAt(double target) {
      var low = stops.first, high = stops.last;
      for (var i = 0; i < 40; i++) {
        final middle = (low + high) / 2;
        width(middle) < target ? low = middle : high = middle;
      }
      return high;
    }

    final fadeStops = <double>{
      ...stops,
      for (final scale in <double>[1, MapMarkerStyleConfig.pitchedSymbolScale])
        for (final px in <double>[60, 68]) zoomAt(px / scale),
    }.toList()
      ..sort();
    return ml.SymbolLayerProperties(
      iconImage: const <Object>['get', 'icon'],
      iconSize: <Object>[
        'interpolate',
        <Object>['linear'],
        <Object>['zoom'],
        for (final zoom in stops) ...<Object>[
          zoom,
          <Object>[
            '*',
            width(zoom),
            <Object>['get', 'gangSizePerPx'],
          ],
        ],
      ],
      iconOpacity: <Object>[
        'interpolate',
        <Object>['linear'],
        <Object>['zoom'],
        for (final zoom in fadeStops) ...<Object>[
          zoom,
          <Object>[
            'max',
            0,
            <Object>[
              'min',
              1,
              <Object>[
                '/',
                <Object>[
                  '-',
                  <Object>[
                    '*',
                    width(zoom),
                    <Object>['get', 'gangPitchScale'],
                  ],
                  60,
                ],
                8,
              ],
            ],
          ],
        ],
      ],
      iconOffset: const <Object>['get', 'gangOffset'],
      iconAnchor: 'bottom',
      iconAllowOverlap: true,
      iconIgnorePlacement: true,
      iconPitchAlignment: 'viewport',
      iconRotationAlignment: 'viewport',
    );
  }

  /// Paints the single selected-or-nearest gang presence through the shared
  /// marker manager. The source is independent of marker hitboxes and the
  /// decorative symbol layer never receives a press.
  ///
  /// True only when the collection is on the style and the layer is visible.
  Future<bool> syncGangPresence({
    required int styleEpoch,
    required Map<String, dynamic> featureCollection,
    required Map<String, Uint8List> images,
    required ml.SymbolLayerProperties properties,
  }) async {
    if (_initializedForStyleEpoch != styleEpoch) return false;
    try {
      for (final entry in images.entries) {
        if (_registeredImages.contains(entry.key)) continue;
        await _controller.addImage(entry.key, entry.value);
        if (_initializedForStyleEpoch != styleEpoch) return false;
        _registeredImages.add(entry.key);
        _registeredMapImagesOut?.add(entry.key);
      }

      if (!hasSource(gangPresenceSourceId)) {
        await _controller.addGeoJsonSource(
          gangPresenceSourceId,
          featureCollection,
        );
        if (_initializedForStyleEpoch != styleEpoch) return false;
        _sourceIds.add(gangPresenceSourceId);
        _managedSourceIdsOut?.add(gangPresenceSourceId);
        _addSourceCalls += 1;
        _sourceFingerprints[gangPresenceSourceId] =
            jsonEncode(featureCollection);
      } else {
        final next = jsonEncode(featureCollection);
        if (_sourceFingerprints[gangPresenceSourceId] == next) {
          _sourceUpdateSkips += 1;
        } else {
          await _controller.setGeoJsonSource(
            gangPresenceSourceId,
            featureCollection,
          );
          if (_initializedForStyleEpoch != styleEpoch) return false;
          _sourceFingerprints[gangPresenceSourceId] = next;
          _sourceUpdateCalls += 1;
        }
      }

      if (!hasLayer(gangPresenceLayerId)) {
        await _controller.addDecorativeSymbolLayer(
          gangPresenceSourceId,
          gangPresenceLayerId,
          properties,
        );
        if (_initializedForStyleEpoch != styleEpoch) return false;
        _layerIds.add(gangPresenceLayerId);
        _managedLayerIdsOut?.add(gangPresenceLayerId);
        _addLayerCalls += 1;
      }
      if (_initializedForStyleEpoch != styleEpoch) return false;
      await _controller.setLayerVisibility(gangPresenceLayerId, true);
      return true;
    } catch (_) {
      // The public markers remain usable if an optional decorative asset fails.
      if (_initializedForStyleEpoch == styleEpoch &&
          hasLayer(gangPresenceLayerId)) {
        try {
          await _controller.setLayerVisibility(gangPresenceLayerId, false);
        } catch (_) {
          // A failed decorative layer must not interfere with map interaction.
        }
      }
      return false;
    }
  }

  Future<void> setMode(MapRenderMode mode) async {
    if (_currentMode == mode) return;
    _currentMode = mode;
    _modeToggles += 1;

    // Deterministic and safe visibility switching.
    final show3d = mode == MapRenderMode.threeD;
    // Keep the 3-D symbol renderer for pitched views, but never show the
    // decorative pedestal/extrusion beneath the geographic point.
    await safeSetLayerVisibility(_ids.cubeLayerId, false);
    await safeSetLayerVisibility(_ids.cubeIconLayerId, show3d);
    await safeSetLayerVisibility(_ids.markerLayerId, !show3d);
  }

  Future<void> setVisibility({
    bool? markers2d,
    bool? markers3d,
    bool? userLocation,
    bool? pendingMarker,
  }) async {
    if (markers2d != null) {
      await safeSetLayerVisibility(_ids.markerLayerId, markers2d);
    }
    if (markers3d != null) {
      await safeSetLayerVisibility(_ids.cubeLayerId, false);
      await safeSetLayerVisibility(_ids.cubeIconLayerId, markers3d);
    }
    if (userLocation != null) {
      await safeSetLayerVisibility(_ids.locationLayerId, userLocation);
      await safeSetLayerVisibility(_ids.locationAccuracyLayerId, userLocation);
      await safeSetLayerVisibility(_ids.locationPulseLayerId, userLocation);
      await safeSetLayerVisibility(_ids.locationHeadingLayerId, userLocation);
    }
    if (pendingMarker != null && _ids.pendingLayerId != null) {
      await safeSetLayerVisibility(_ids.pendingLayerId!, pendingMarker);
    }
  }

  Future<void> safeSetLayerVisibility(String layerId, bool visible) async {
    if (!hasLayer(layerId)) return;
    try {
      _visibilityCalls += 1;
      await _controller.setLayerVisibility(layerId, visible);
    } catch (_) {
      // Best-effort.
    }
  }

  Future<void> safeSetLayerProperties(
    String layerId,
    ml.LayerProperties properties,
  ) async {
    if (!hasLayer(layerId)) return;
    try {
      _layerPropertiesCalls += 1;
      await _controller.setLayerProperties(layerId, properties);
    } catch (_) {
      // Best-effort.
    }
  }

  /// Best-effort paint property setter. Uses dynamic invocation so it works
  /// across maplibre_gl plugin versions.
  Future<void> safeSetPaintProperty(
    String layerId,
    String name,
    Object value,
  ) async {
    if (!hasLayer(layerId)) return;
    try {
      await _controller.setPaintProperty(layerId, name, value);
    } catch (_) {
      // If the plugin doesn't support paint property mutation, ignore.
    }
  }

  /// Best-effort layout property setter. Uses dynamic invocation so it works
  /// across maplibre_gl plugin versions.
  Future<void> safeSetLayoutProperty(
    String layerId,
    String name,
    Object value,
  ) async {
    if (!hasLayer(layerId)) return;
    try {
      await _controller.setLayoutProperty(layerId, name, value);
    } catch (_) {
      // Ignore.
    }
  }

  Future<void> _installLayersForStyle({required int styleEpoch}) async {
    final theme = _themeSpec!;

    // If the style swapped, previous layers might still be present under the
    // same IDs. Clear them best-effort.
    final existingLayerIds = await _fetchExistingLayerIds();
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.markerLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.markerCoverLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.markerHitboxLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.markerDotLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.markerPulseLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.cubeLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.cubeIconLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.locationLayerId);
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.locationPulseLayerId);
    await _safeRemoveLayerIfExists(
      existingLayerIds,
      _ids.locationHeadingLayerId,
    );
    await _safeRemoveLayerIfExists(
      existingLayerIds,
      _ids.locationAccuracyLayerId,
    );
    await _safeRemoveLayerIfExists(
      existingLayerIds,
      _ids.walkingLocationSymbolLayerId,
    );
    await _safeRemoveLayerIfExists(
      existingLayerIds,
      _ids.walkingRouteConnectorLayerId,
    );
    await _safeRemoveLayerIfExists(existingLayerIds, _ids.walkingRouteLayerId);
    await _safeRemoveLayerIfExists(
      existingLayerIds,
      _ids.walkingRouteCasingLayerId,
    );
    if (_ids.pendingLayerId != null) {
      await _safeRemoveLayerIfExists(existingLayerIds, _ids.pendingLayerId!);
    }

    await _safeRemoveSource(_ids.markerSourceId);
    await _safeRemoveSource(_ids.locationSourceId);
    await _safeRemoveSource(_ids.walkingRouteSourceId);
    if (_ids.pendingSourceId != null) {
      await _safeRemoveSource(_ids.pendingSourceId!);
    }

    await _controller.addGeoJsonSource(
      _ids.markerSourceId,
      const <String, dynamic>{
        'type': 'FeatureCollection',
        'features': <dynamic>[],
      },
      promoteId: 'id',
    );
    _addSourceCalls += 1;
    _sourceIds.add(_ids.markerSourceId);

    // Walking route source and layers are installed inside their own guard.
    // A route-layer failure must degrade to a typed, retryable navigation state
    // instead of aborting the whole style and leaving the map with no markers.
    _walkingRouteInstallError = null;
    try {
      await _installWalkingRouteLayers(theme);
    } catch (error) {
      _walkingRouteInstallError = error.runtimeType.toString();
      if (_debugTracing && kDebugMode) {
        debugPrint('MapLayersManager: walking route install failed: $error');
      }
    }

    await _installMarkerAndLocationLayers(theme, styleEpoch: styleEpoch);
  }

  /// Installs the walking-route source and its casing/route/connector layers.
  ///
  /// Route layers sit below all art markers and the user location. A separate
  /// casing preserves contrast over both light and dark map styles, while
  /// approach connectors remain visibly distinct from routable paths.
  Future<void> _installWalkingRouteLayers(MapLayersThemeSpec theme) async {
    await _controller.addGeoJsonSource(
      _ids.walkingRouteSourceId,
      _walkingRouteData,
    );
    _addSourceCalls += 1;
    _sourceIds.add(_ids.walkingRouteSourceId);

    await _controller.addLineLayer(
      _ids.walkingRouteSourceId,
      _ids.walkingRouteCasingLayerId,
      ml.LineLayerProperties(
        lineColor: MapLibreStyleUtils.hexRgb(
          theme.resolvedWalkingRouteCasingColor,
        ),
        lineWidth: const <Object>[
          'interpolate',
          <Object>['linear'],
          <Object>['zoom'],
          11,
          6.0,
          16,
          9.0,
          20,
          12.0,
        ],
        lineOpacity: 0.9,
        lineCap: 'round',
        lineJoin: 'round',
        visibility: _walkingNavigationVisible ? 'visible' : 'none',
      ),
      filter: const <Object>[
        '==',
        <Object>['get', 'kind'],
        'route',
      ],
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.walkingRouteCasingLayerId);

    await _controller.addLineLayer(
      _ids.walkingRouteSourceId,
      _ids.walkingRouteLayerId,
      ml.LineLayerProperties(
        lineColor: MapLibreStyleUtils.hexRgb(theme.resolvedWalkingRouteColor),
        lineWidth: const <Object>[
          'interpolate',
          <Object>['linear'],
          <Object>['zoom'],
          11,
          3.0,
          16,
          5.0,
          20,
          7.0,
        ],
        lineOpacity: 1.0,
        lineCap: 'round',
        lineJoin: 'round',
        visibility: _walkingNavigationVisible ? 'visible' : 'none',
      ),
      filter: const <Object>[
        '==',
        <Object>['get', 'kind'],
        'route',
      ],
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.walkingRouteLayerId);

    await _controller.addLineLayer(
      _ids.walkingRouteSourceId,
      _ids.walkingRouteConnectorLayerId,
      ml.LineLayerProperties(
        lineColor: MapLibreStyleUtils.hexRgb(theme.resolvedWalkingRouteColor),
        lineWidth: const <Object>[
          'interpolate',
          <Object>['linear'],
          <Object>['zoom'],
          11,
          2.0,
          16,
          3.5,
          20,
          5.0,
        ],
        lineOpacity: 0.8,
        lineDasharray: const <double>[1.2, 1.2],
        lineCap: 'round',
        lineJoin: 'round',
        visibility: _walkingNavigationVisible ? 'visible' : 'none',
      ),
      filter: const <Object>[
        '==',
        <Object>['get', 'kind'],
        'connector',
      ],
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.walkingRouteConnectorLayerId);
  }

  Future<void> _installMarkerAndLocationLayers(
    MapLayersThemeSpec theme, {
    required int styleEpoch,
  }) async {
    // Layer order (bottom to top):
    // 1) isometric screen-space pedestal (hidden outside pitched mode)
    // 2) marker pulse ring (flat on the ground, below the dot)
    // 3) marker coordinate dot (flat on the ground)
    // 4) marker floating badge symbol (hovers above the dot)
    // 5) cube floating icon (experimental; hidden by default)
    // 6) marker hitbox (transparent, on top for reliable taps)

    await _ensureIsometricPedestalImageRegistered(theme);
    await _controller.addSymbolLayer(
      _ids.markerSourceId,
      _ids.cubeLayerId,
      ml.SymbolLayerProperties(
        iconImage: _isometricPedestalImageId,
        iconSize: MapMarkerStyleConfig.iconSizeExpression(
          constantScale: MapMarkerStyleConfig.pitchedSymbolScale,
          multiplier: <Object>[
            'coalesce',
            <Object>['get', 'entryScale'],
            1.0,
          ],
        ),
        iconOpacity: _lodMarkerOpacity(),
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconAnchor: KubusMarkerLod.hitboxAnchor,
        iconPitchAlignment: 'viewport',
        iconRotationAlignment: 'viewport',
        visibility: 'none',
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.cubeLayerId);

    // Soft pulse ring beneath the dot. Radius/opacity are animated at runtime by
    // the marker layer styler; it lies flat on the ground so it reads correctly
    // when the map is pitched (isometric view).
    await _controller.addCircleLayer(
      _ids.markerSourceId,
      _ids.markerPulseLayerId,
      ml.CircleLayerProperties(
        circleRadius: MapMarkerStyleConfig.pulseMinRadiusPx,
        circleColor: const <Object>['get', 'color'],
        circleOpacity: 0.0,
        circleBlur: 0.35,
        circleStrokeWidth: 0.0,
        circlePitchAlignment: 'map',
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.markerPulseLayerId);

    // Keep the stable coordinate-dot layer id, but do not paint a second face:
    // each marker image already meets the geographic point.
    await _controller.addCircleLayer(
      _ids.markerSourceId,
      _ids.markerDotLayerId,
      ml.CircleLayerProperties(
        circleRadius: KubusMarkerLod.dotRadiusExpression(
            dotRadius: MapMarkerStyleConfig.dotRadiusPx),
        circleColor: const <Object>['get', 'color'],
        // Marker geometry already carries its own ground contact. A second
        // contrasting coordinate pin beneath every floating model reads as a
        // white anchor dot and visually doubles the marker at dense zooms.
        // Keep this stable layer id for source/layer lifecycle compatibility,
        // but do not paint a second marker face.
        circleOpacity: 0.0,
        circleStrokeOpacity: 0.0,
        circleStrokeWidth: 0.0,
        circleStrokeColor: MapLibreStyleUtils.hexRgb(theme.locationStroke),
        circlePitchAlignment: 'map',
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.markerDotLayerId);

    await _controller.addSymbolLayer(
      _ids.markerSourceId,
      _ids.markerLayerId,
      ml.SymbolLayerProperties(
        iconImage: const <Object>['get', 'icon'],
        iconSize: MapMarkerStyleConfig.iconSizeExpression(
          rasterPixelRatio: symbolRasterPixelRatio,
          multiplier: <Object>[
            'coalesce',
            <Object>['get', 'entryScale'],
            1.0,
          ],
        ),
        iconOpacity: _lodMarkerOpacity(),
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        // Every icon tier shares the bottom anchor and stays upright in screen
        // space so it remains readable under pitch + bearing rotation.
        iconAnchor: KubusMarkerLod.hitboxAnchor,
        iconPitchAlignment: 'viewport',
        iconRotationAlignment: 'viewport',
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.markerLayerId);

    await _controller.addSymbolLayer(
      _ids.markerSourceId,
      _ids.cubeIconLayerId,
      ml.SymbolLayerProperties(
        iconImage: const <Object>['get', 'icon'],
        iconSize: MapMarkerStyleConfig.iconSizeExpression(
          constantScale: MapMarkerStyleConfig.pitchedSymbolScale,
          rasterPixelRatio: symbolRasterPixelRatio,
          multiplier: <Object>[
            'coalesce',
            <Object>['get', 'entryScale'],
            1.0,
          ],
        ),
        iconOpacity: _lodMarkerOpacity(),
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconAnchor: KubusMarkerLod.hitboxAnchor,
        iconPitchAlignment: 'viewport',
        iconRotationAlignment: 'viewport',
        iconOffset: MapMarkerStyleConfig.isometricBadgeOffset(0),
        visibility: 'none',
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.cubeIconLayerId);

    // One cover paint pass over the same canonical features. Its geometry,
    // identity and hitbox never change when an asynchronous image arrives.
    await _controller.addSymbolLayer(
      _ids.markerSourceId,
      _ids.markerCoverLayerId,
      ml.SymbolLayerProperties(
        iconImage: const <Object>[
          'coalesce',
          <Object>['get', 'coverIcon'],
          '',
        ],
        iconSize: MapMarkerStyleConfig.iconSizeExpression(
          rasterPixelRatio: MapMarkerStyleConfig.coverRasterPixelRatio(
              symbolRasterPixelRatio),
          largeImageScaleProperty: 'coverRasterScale',
          multiplier: const <Object>[
            'coalesce',
            <Object>['get', 'entryScale'],
            1.0,
          ],
        ),
        iconOpacity: KubusMarkerLod.markerOpacityExpression(
          entryOpacity: const <Object>[
            '*',
            <Object>[
              'coalesce',
              <Object>['get', 'entryOpacity'],
              1.0,
            ],
            <Object>[
              'coalesce',
              <Object>['get', 'coverReveal'],
              0.0,
            ],
          ],
        ),
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconAnchor: KubusMarkerLod.hitboxAnchor,
        iconPitchAlignment: 'viewport',
        iconRotationAlignment: 'viewport',
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.markerCoverLayerId);

    await _ensureHitboxImageRegistered();

    final Object hitboxIconSize =
        MapMarkerCollisionConfig.hitboxIconSizeExpression(web: isWeb);

    try {
      await _controller.addSymbolLayer(
        _ids.markerSourceId,
        _ids.markerHitboxLayerId,
        ml.SymbolLayerProperties(
          iconImage: _ids.markerHitboxImageId,
          iconSize: hitboxIconSize,
          iconOpacity: 0.0,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          iconAnchor: KubusMarkerLod.hitboxAnchor,
          iconPitchAlignment: 'viewport',
          iconRotationAlignment: 'viewport',
        ),
      );
      _addLayerCalls += 1;
    } catch (_) {
      final Object hitboxRadius =
          MapMarkerCollisionConfig.hitboxRadiusExpression(web: isWeb);
      await _controller.addCircleLayer(
        _ids.markerSourceId,
        _ids.markerHitboxLayerId,
        ml.CircleLayerProperties(
          circleColor: '#000000',
          circleOpacity: 0.0,
          circleStrokeOpacity: 0.0,
          circleStrokeWidth: 0.0,
          circleRadius: hitboxRadius,
          circleTranslate:
              MapMarkerCollisionConfig.hitboxCircleTranslateExpression(
            web: isWeb,
          ),
          circleTranslateAnchor: 'viewport',
          circlePitchScale: 'viewport',
          circlePitchAlignment: 'viewport',
        ),
        filter: const <Object>[
          '!=',
          <Object>['get', 'kind'],
          'cluster',
        ],
      );
      _addLayerCalls += 1;
      _layerIds.add(_ids.markerHitboxLayerId);

      await _controller.addCircleLayer(
        _ids.markerSourceId,
        _ids.markerHitboxClusterLayerId,
        ml.CircleLayerProperties(
          circleColor: '#000000',
          circleOpacity: 0.0,
          circleStrokeOpacity: 0.0,
          circleStrokeWidth: 0.0,
          circleRadius: hitboxRadius,
          circleTranslateAnchor: 'viewport',
          circlePitchScale: 'viewport',
          circlePitchAlignment: 'viewport',
          circleTranslate:
              MapMarkerCollisionConfig.hitboxCircleTranslateExpression(
            web: isWeb,
            cluster: true,
          ),
        ),
        filter: const <Object>[
          '==',
          <Object>['get', 'kind'],
          'cluster',
        ],
      );
      _addLayerCalls += 1;
      _layerIds.add(_ids.markerHitboxClusterLayerId);
    }
    _layerIds.add(_ids.markerHitboxLayerId);

    await _controller.addGeoJsonSource(
      _ids.locationSourceId,
      const <String, dynamic>{
        'type': 'FeatureCollection',
        'features': <dynamic>[],
      },
      promoteId: 'id',
    );
    _addSourceCalls += 1;
    _sourceIds.add(_ids.locationSourceId);

    await _controller.addCircleLayer(
      _ids.locationSourceId,
      _ids.locationAccuracyLayerId,
      kubusLocationAccuracyProperties(color: theme.locationFill),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.locationAccuracyLayerId);

    // One bounded symbol, sharing the real fix, rotates relative to north.
    // Missing heading hides it; walking course and camera bearing are not inputs.
    await _ensureLocationHeadingImageRegistered(theme);
    await _controller.addSymbolLayer(
      _ids.locationSourceId,
      _ids.locationHeadingLayerId,
      ml.SymbolLayerProperties(
        iconImage: _locationHeadingImageIdFor(theme.locationFill),
        iconSize: 0.5,
        iconRotate: const <Object>[
          'coalesce',
          <Object>['get', 'headingDegrees'],
          0,
        ],
        iconOpacity: const <Object>[
          'case',
          <Object>['has', 'headingDegrees'],
          1,
          0,
        ],
        iconRotationAlignment: 'map',
        iconPitchAlignment: 'viewport',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.locationHeadingLayerId);
    await _controller.addCircleLayer(
      _ids.locationSourceId,
      _ids.locationPulseLayerId,
      ml.CircleLayerProperties(
        circleRadius: 6,
        circleColor: MapLibreStyleUtils.hexRgb(theme.locationFill),
        circleOpacity: 0,
        circleStrokeWidth: 1.5,
        circleStrokeColor: MapLibreStyleUtils.hexRgb(theme.locationFill),
        circleStrokeOpacity: 0,
        circleBlur: 0.25,
        circlePitchAlignment: 'viewport',
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.locationPulseLayerId);
    _locationDecorationFill = theme.locationFill;

    await _controller.addCircleLayer(
      _ids.locationSourceId,
      _ids.locationLayerId,
      ml.CircleLayerProperties(
        circleRadius: 6,
        circleColor: MapLibreStyleUtils.hexRgb(theme.locationFill),
        circleOpacity: 1.0,
        circleStrokeWidth: 2,
        circleStrokeColor: MapLibreStyleUtils.hexRgb(theme.locationStroke),
      ),
    );
    _addLayerCalls += 1;
    _layerIds.add(_ids.locationLayerId);

    await _ensureWalkingLocationImageRegistered(theme);
    if (_registeredImages.contains(_ids.walkingLocationImageId)) {
      await _controller.addSymbolLayer(
        _ids.locationSourceId,
        _ids.walkingLocationSymbolLayerId,
        ml.SymbolLayerProperties(
          iconImage: _ids.walkingLocationImageId,
          iconOpacity: const <Object>[
            'case',
            <Object>[
              '==',
              <Object>['geometry-type'],
              'Point',
            ],
            1.0,
            0.0,
          ],
          iconSize: 0.6,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          iconAnchor: 'bottom',
          iconOffset: const <double>[0, -0.35],
          iconPitchAlignment: 'viewport',
          iconRotationAlignment: 'viewport',
          visibility: _walkingNavigationVisible ? 'visible' : 'none',
        ),
      );
      _addLayerCalls += 1;
      _layerIds.add(_ids.walkingLocationSymbolLayerId);
    }

    if (_ids.supportsPending) {
      final pendingSourceId = _ids.pendingSourceId!;
      final pendingLayerId = _ids.pendingLayerId!;
      await _controller.addGeoJsonSource(
        pendingSourceId,
        const <String, dynamic>{
          'type': 'FeatureCollection',
          'features': <dynamic>[],
        },
        promoteId: 'id',
      );
      _addSourceCalls += 1;
      _sourceIds.add(pendingSourceId);

      final pendingFill = theme.pendingFill ?? theme.locationFill;
      final pendingStroke = theme.pendingStroke ?? theme.locationStroke;
      await _controller.addCircleLayer(
        pendingSourceId,
        pendingLayerId,
        ml.CircleLayerProperties(
          circleRadius: 7,
          circleColor: MapLibreStyleUtils.hexRgb(pendingFill),
          circleOpacity: 0.92,
          circleStrokeWidth: 2,
          circleStrokeColor: MapLibreStyleUtils.hexRgb(pendingStroke),
        ),
      );
      _addLayerCalls += 1;
      _layerIds.add(pendingLayerId);
    }

    // Default mode is 2D: ensure 3D layers hidden.
    _currentMode = MapRenderMode.twoD;
    await safeSetLayerVisibility(_ids.cubeLayerId, false);
    await safeSetLayerVisibility(_ids.cubeIconLayerId, false);
    await safeSetLayerVisibility(_ids.markerLayerId, true);
    await _applyWalkingNavigationVisibility(_walkingNavigationVisible);
  }

  /// Opacity of the canonical marker layers before any selection exists:
  /// entry animation, faded in across the far->mid band.
  static Object _lodMarkerOpacity() => KubusMarkerLod.markerOpacityExpression(
        entryOpacity: const <Object>[
          'coalesce',
          <Object>['get', 'entryOpacity'],
          1.0,
        ],
      );

  Future<Set<String>> _fetchExistingLayerIds() async {
    final result = <String>{};
    try {
      final raw = await _controller.getLayerIds();
      for (final id in raw) {
        if (id is String) result.add(id);
      }
    } catch (_) {
      // Ignore.
    }
    return result;
  }

  Future<void> _safeRemoveLayerIfExists(Set<String> existing, String id) async {
    if (!existing.contains(id)) return;
    try {
      await _controller.removeLayer(id);
      _removeLayerCalls += 1;
    } catch (_) {
      // Ignore.
    }
    existing.remove(id);
  }

  Future<void> _safeRemoveSource(String id) async {
    _sourceFingerprints.remove(id);
    try {
      await _controller.removeSource(id);
      _removeSourceCalls += 1;
    } catch (_) {
      // Ignore.
    }
  }

  Future<void> _ensureHitboxImageRegistered() async {
    if (_registeredImages.contains(_ids.markerHitboxImageId)) return;
    try {
      final bytes = _createTransparentSquareImage();
      await _controller.addImage(_ids.markerHitboxImageId, bytes);
      _registeredImages.add(_ids.markerHitboxImageId);
    } catch (_) {
      // Ignore; hitbox symbol layer might fallback to circle.
    }
  }

  Future<void> _ensureWalkingLocationImageRegistered(
    MapLayersThemeSpec theme,
  ) async {
    if (_registeredImages.contains(_ids.walkingLocationImageId)) return;
    try {
      final bytes = await _createWalkingLocationImage(theme);
      await _controller.addImage(_ids.walkingLocationImageId, bytes);
      _registeredImages.add(_ids.walkingLocationImageId);
    } catch (_) {
      // The route remains usable if a renderer cannot create the glyph.
    }
  }

  Future<void> _ensureIsometricPedestalImageRegistered(
    MapLayersThemeSpec theme,
  ) async {
    if (_registeredImages.contains(_isometricPedestalImageId)) return;
    try {
      final bytes = await _createIsometricPedestalImage(theme);
      await _controller.addImage(_isometricPedestalImageId, bytes);
      _registeredImages.add(_isometricPedestalImageId);
    } catch (_) {
      // Marker badges remain usable if a renderer cannot create the pedestal.
    }
  }

  Future<Uint8List> _createIsometricPedestalImage(
    MapLayersThemeSpec theme,
  ) async {
    const logicalWidth = 58.0;
    const logicalHeight = 38.0;
    const pixelRatio = 2.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(pixelRatio, pixelRatio);

    final top = ui.Path()
      ..moveTo(29, 1)
      ..lineTo(56, 13)
      ..lineTo(29, 25)
      ..lineTo(2, 13)
      ..close();
    final left = ui.Path()
      ..moveTo(2, 13)
      ..lineTo(29, 25)
      ..lineTo(29, 37)
      ..lineTo(2, 25)
      ..close();
    final right = ui.Path()
      ..moveTo(56, 13)
      ..lineTo(29, 25)
      ..lineTo(29, 37)
      ..lineTo(56, 25)
      ..close();

    ui.Paint fill(Color color) => ui.Paint()
      ..color = color
      ..style = ui.PaintingStyle.fill;
    final stroke = ui.Paint()
      ..color = theme.resolvedIsometricPedestalStroke
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = ui.StrokeJoin.round;

    canvas.drawPath(left, fill(theme.resolvedIsometricPedestalLeft));
    canvas.drawPath(right, fill(theme.resolvedIsometricPedestalRight));
    canvas.drawPath(top, fill(theme.resolvedIsometricPedestalTop));
    canvas.drawPath(left, stroke);
    canvas.drawPath(right, stroke);
    canvas.drawPath(top, stroke);

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (logicalWidth * pixelRatio).round(),
      (logicalHeight * pixelRatio).round(),
    );
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw StateError('Unable to rasterize isometric pedestal');
      }
      return bytes.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _ensureLocationHeadingImageRegistered(
    MapLayersThemeSpec theme,
  ) async {
    final id = _locationHeadingImageIdFor(theme.locationFill);
    if (_registeredImages.contains(id)) return;
    final epoch = _initializedForStyleEpoch;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final path = ui.Path()
      ..moveTo(48, 48)
      ..arcTo(
        const ui.Rect.fromLTWH(4, 4, 88, 88),
        -math.pi / 2 - 25 * math.pi / 180,
        50 * math.pi / 180,
        false,
      )
      ..close();
    canvas.drawPath(
      path,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          const ui.Offset(48, 48),
          const ui.Offset(48, 4),
          [
            theme.locationFill.withValues(alpha: 0.32),
            theme.locationFill.withValues(alpha: 0.02),
          ],
        ),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(96, 96);
    picture.dispose();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null || _initializedForStyleEpoch != epoch) return;
      await _controller.addImage(id, bytes.buffer.asUint8List());
      if (_initializedForStyleEpoch == epoch) _registeredImages.add(id);
    } finally {
      image.dispose();
    }
  }

  Future<Uint8List> _createWalkingLocationImage(
    MapLayersThemeSpec theme,
  ) async {
    const logicalWidth = 24.0;
    const logicalHeight = 34.0;
    const pixelRatio = 2.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(pixelRatio, pixelRatio);

    final outline = ui.Paint()
      ..color = theme.resolvedWalkingLocationGlyphStrokeColor
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round;
    final glyph = ui.Paint()
      ..color = theme.resolvedWalkingLocationGlyphColor
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round;
    final outlineFill = ui.Paint()
      ..color = theme.resolvedWalkingLocationGlyphStrokeColor
      ..style = ui.PaintingStyle.fill;
    final glyphFill = ui.Paint()
      ..color = theme.resolvedWalkingLocationGlyphColor
      ..style = ui.PaintingStyle.fill;

    void drawPerson(ui.Paint stroke, ui.Paint fill) {
      canvas.drawCircle(const ui.Offset(12, 5), 3.0, fill);
      final path = ui.Path()
        ..moveTo(12, 10)
        ..lineTo(11, 20)
        ..moveTo(11.6, 13)
        ..lineTo(5.5, 18)
        ..moveTo(11.6, 13)
        ..lineTo(18.5, 16.5)
        ..moveTo(11, 20)
        ..lineTo(5.5, 30)
        ..moveTo(11, 20)
        ..lineTo(19, 29.5);
      canvas.drawPath(path, stroke);
    }

    drawPerson(outline, outlineFill);
    drawPerson(glyph, glyphFill);

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (logicalWidth * pixelRatio).round(),
      (logicalHeight * pixelRatio).round(),
    );
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw StateError('Unable to rasterize walking location glyph');
      }
      return bytes.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Uint8List _createTransparentSquareImage() {
    const String base64Png =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
    return Uint8List.fromList(base64Decode(base64Png));
  }

  static Map<String, dynamic> _emptyFeatureCollection() => <String, dynamic>{
        'type': 'FeatureCollection',
        'features': <dynamic>[],
      };

  void _mirrorToScreenSets() {
    // Preserve existing guards in screens during incremental refactor.
    _managedLayerIdsOut
      ?..clear()
      ..addAll(_layerIds);
    _managedSourceIdsOut
      ?..clear()
      ..addAll(_sourceIds);
    _registeredMapImagesOut
      ?..clear()
      ..addAll(_registeredImages);
  }
}
