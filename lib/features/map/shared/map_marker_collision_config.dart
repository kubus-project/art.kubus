import 'dart:math' as math;

import '../../../widgets/map_marker_style_config.dart';
import 'map_marker_lod.dart';

/// Shared tuning constants for same-location marker behavior and marker
/// entrance animation. Centralized here so mobile and desktop stay in sync.
abstract final class MapMarkerCollisionConfig {
  /// Number of decimal places used to build a stable same-coordinate key.
  /// 6 decimals ~= 0.11m precision at the equator.
  static const int coordinateKeyDecimals = 6;

  /// Auto-expand same-location markers when zoom reaches this threshold.
  static const double spiderfyAutoExpandZoom = 17.0;

  /// Base spiderfy ring radius in screen pixels.
  static const double spiderfyBaseRadiusPx = 34.0;

  /// Additional radius per ring in screen pixels.
  static const double spiderfyRadiusStepPx = 24.0;

  /// Minimum desired marker separation in screen pixels.
  static const double spiderfyMinSeparationPx = 24.0;

  /// Minimum capacity for the first spiderfy ring.
  static const int spiderfyMinFirstRingCount = 6;

  /// Enable adaptive spiderfy spacing once stacked markers exceed this count.
  static const int spiderfyAdaptiveSpacingStartCount = 10;

  /// Additional spiderfy radius scale applied per marker above the threshold.
  static const double spiderfyRadiusScalePerExtraMarker = 0.015;

  /// Upper bound for additive radius scale boost (e.g. 0.65 => up to 1.65x).
  static const double spiderfyRadiusScaleMaxBoost = 0.65;

  /// Additional min-separation scale per marker above the threshold.
  static const double spiderfySeparationScalePerExtraMarker = 0.01;

  /// Upper bound for additive min-separation scale boost.
  static const double spiderfySeparationScaleMaxBoost = 0.35;

  /// Radial expansion/collapse duration. Matches the app's medium map motion
  /// role while remaining available to the UI-independent map controller.
  static const int spiderfyMotionDurationMs = 280;

  /// Position interpolation cadence; source writes remain independently
  /// throttled by [entrySyncThrottleMs].
  static const int spiderfyMotionFrameIntervalMs = 32;

  /// Marker entrance animation starting scale.
  static const double entryStartScale = 0.78;

  /// Marker entrance animation duration in milliseconds.
  static const int entryDurationMs = 220;

  /// Additional stagger per marker for sequential pop-in.
  static const int entryStaggerMs = 36;

  /// Cold entries join one short reveal window, rather than a visibly delayed
  /// per-tile staircase. Spatial topology motion has its own shared clock.
  static const int entryStaggerMaxSpreadMs = 48;

  /// Longest a regroup wave may span (clusters dissolving into markers at the
  /// street threshold, or merging back). Shorter than a first entrance: the
  /// visitor is mid-zoom and the arrangement must keep up with the camera.
  static const int entryRegroupStaggerMaxSpreadMs = 0;

  /// Soft re-entry (cluster regroup) starting scale. Higher floor than a full
  /// entry so an already-visible arrangement shimmers into its new grouping
  /// instead of blinking out.
  static const double entryRegroupStartScale = 0.88;

  /// Soft re-entry (cluster regroup) starting opacity.
  static const double entryRegroupStartOpacity = 0.55;

  /// Soft re-entry (cluster regroup) duration in milliseconds — shorter than a
  /// full entry so rapid zooming across grid levels stays calm.
  static const int entryRegroupDurationMs = 170;

  /// Debounce for viewport visibility checks while moving/zooming.
  static const int viewportVisibilityDebounceMs = 120;

  /// Retry delay for first viewport visibility bootstrap on web.
  ///
  /// On first route entry, MapLibre can briefly report an empty visible region
  /// before layout settles. We retry a few times before falling back.
  static const int viewportInitRetryDelayMs = 140;

  /// Maximum retries for initial viewport visibility bootstrap.
  static const int viewportInitMaxRetries = 6;

  /// Debounce for nearby radius slider fetches.
  static const int nearbyRadiusDebounceMs = 400;

  /// Upper bound for animation-driven marker data syncs.
  ///
  /// Roughly 20fps gives cluster regrouping enough intermediate positions to
  /// communicate continuity while avoiding a full GeoJSON write every display
  /// frame. Identical payloads are additionally suppressed by MapLayersManager.
  static const int entrySyncThrottleMs = 48;

  static const double hitboxSymbolFraction = 0.8;
  static const double _markerHitboxBaseSizePx =
      MapMarkerStyleConfig.symbolBaseSizePx * hitboxSymbolFraction;
  static const List<double> _floorZoomStops = <double>[3, 12, 15, 24];
  static const List<double> _webMarkerHitboxFloors = <double>[28, 34, 40, 56];
  static const List<double> _webClusterHitboxFloors = <double>[44, 52, 62, 74];
  static const List<double> _nativeMarkerHitboxFloors = <double>[
    36,
    44,
    56,
    76
  ];
  static const List<double> _nativeClusterHitboxFloors = <double>[
    50,
    64,
    76,
    84
  ];

  /// Hit size is at least the existing per-platform target and grows with the
  /// exact shared marker stops. Clusters keep their current target geometry.
  static double hitboxSizeForZoom(
    double zoom, {
    required bool web,
    bool cluster = false,
  }) {
    final floors = _hitboxFloors(web: web, cluster: cluster);
    final floorSizePx = _interpolateStops(zoom, _floorZoomStops, floors);
    if (cluster) return floorSizePx;
    final scale = MapMarkerStyleConfig.symbolScale(zoom)
        .clamp(0.0, MapMarkerStyleConfig.maxSymbolScale)
        .toDouble();
    return math.max(floorSizePx, _markerHitboxBaseSizePx * scale);
  }

  /// MapLibre icon-size expression for the shared transparent hitbox sprite.
  static Object hitboxIconSizeExpression({required bool web}) {
    final floor = _hitboxFloorExpression(web: web);
    final markerFloor = _markerFloorExpression(web: web);
    return <Object>[
      'case',
      KubusMarkerLod.isCluster,
      floor,
      <Object>[
        'min',
        _markerHitboxBaseSizePx * MapMarkerStyleConfig.maxSymbolScale,
        <Object>[
          'max',
          markerFloor,
          <Object>[
            '*',
            _markerHitboxBaseSizePx,
            MapMarkerStyleConfig.symbolScaleExpression(),
          ],
        ],
      ],
    ];
  }

  /// Circle fallback uses the same diameter as the symbol hitbox.
  static Object hitboxRadiusExpression({required bool web}) => <Object>[
        '/',
        hitboxIconSizeExpression(web: web),
        2,
      ];

  static List<double> _hitboxFloors({
    required bool web,
    required bool cluster,
  }) {
    if (web) {
      return cluster ? _webClusterHitboxFloors : _webMarkerHitboxFloors;
    }
    return cluster ? _nativeClusterHitboxFloors : _nativeMarkerHitboxFloors;
  }

  static Object _hitboxFloorExpression({required bool web}) => <Object>[
        'interpolate',
        <Object>['linear'],
        <Object>['zoom'],
        for (var index = 0; index < _floorZoomStops.length; index++) ...[
          _floorZoomStops[index],
          <Object>[
            'case',
            KubusMarkerLod.isCluster,
            _hitboxFloors(web: web, cluster: true)[index],
            _hitboxFloors(web: web, cluster: false)[index],
          ],
        ],
      ];

  static Object _markerFloorExpression({required bool web}) => <Object>[
        'interpolate',
        <Object>['linear'],
        <Object>['zoom'],
        for (var index = 0; index < _floorZoomStops.length; index++) ...[
          _floorZoomStops[index],
          _hitboxFloors(web: web, cluster: false)[index],
        ],
      ];

  static double _interpolateStops(
    double zoom,
    List<double> stops,
    List<double> values,
  ) {
    if (stops.isEmpty || values.isEmpty || stops.length != values.length) {
      return 0.0;
    }
    final clamped = zoom.clamp(stops.first, stops.last).toDouble();
    for (var i = 1; i < stops.length; i++) {
      final currentStop = stops[i];
      if (clamped > currentStop) continue;
      final previousStop = stops[i - 1];
      final previousValue = values[i - 1];
      final currentValue = values[i];
      final span = currentStop - previousStop;
      if (span <= 0) return currentValue;
      final t = (clamped - previousStop) / span;
      return previousValue + ((currentValue - previousValue) * t);
    }
    return values.last;
  }
}
