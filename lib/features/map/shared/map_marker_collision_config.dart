import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../../widgets/map_marker_style_config.dart';
import 'map_marker_lod.dart';
import 'map_screen_constants.dart';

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

  /// Markers that would stand on each other stay a counted stack from the zoom
  /// where the grid stops grouping them: in between they would only pile up.
  static const double crowdingStackMinZoom = MapScreenConstants.clusterMaxZoom;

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

  /// Radius used by the pre-rectangle web fallback. Keep it as an additional
  /// accepted area so replacing the rectangle does not drop existing taps.
  static double webFallbackPickRadiusForZoom(double zoom) => _interpolateStops(
        zoom,
        const <double>[3, 12, 15, 24],
        const <double>[14, 17, 20, 28],
      );

  /// Hit size keeps its platform floor and follows the painted marker square
  /// once that square grows beyond the floor.
  static double hitboxSizeForZoom(
    double zoom, {
    required bool web,
    bool cluster = false,
    bool institution = false,
  }) {
    final floorSizePx = _interpolateStops(
      zoom,
      _floorZoomStops,
      _hitboxFloors(web: web, cluster: cluster),
    );
    final drawnSizePx = MapMarkerStyleConfig.symbolSquareWidthPx(
      zoom,
      institution: !cluster && institution,
      pitched: true,
    );
    return math.max(floorSizePx, drawnSizePx);
  }

  /// MapLibre icon-size expression for the shared transparent hitbox sprite.
  static Object hitboxIconSizeExpression({required bool web}) =>
      _hitboxCameraExpression(web: web, divisor: 1);

  /// Circle fallback uses the same diameter as the symbol hitbox.
  static Object hitboxRadiusExpression({required bool web}) =>
      _hitboxCameraExpression(web: web, divisor: 2);

  /// Screen-space target rectangle matching the bottom-anchored marker symbol.
  static ui.Rect hitboxRectForProjectedPoint(
      math.Point<double> point, double zoom,
      {required bool web, bool institution = false}) {
    // MapLibre symbol sizes interpolate continuously at the real zoom between
    // covering tile-zoom stops; see evaluateSizeForZoom in symbol_size.ts
    // (v5.24.0):
    // https://github.com/maplibre/maplibre-gl-js/blob/v5.24.0/src/symbol/symbol_size.ts
    // The shared icon anchor is constant at the bottom, matching the marker
    // and cube symbols at every zoom.
    final size = hitboxSizeForZoom(
      zoom,
      web: web,
      institution: institution,
    );
    final top = point.y - size;
    return ui.Rect.fromLTWH(point.x - (size / 2), top, size, size);
  }

  /// Camera expression for a circle's vertical offset. The caller selects the
  /// individual-marker or cluster expression with a MapLibre layer filter.
  static Object hitboxCircleTranslateExpression({
    required bool web,
    bool cluster = false,
  }) {
    final stops = _hitboxZoomStops(web: web);
    return <Object>[
      'interpolate',
      <Object>['linear'],
      <Object>['zoom'],
      for (final zoom in stops) ...[
        zoom,
        _hitboxCircleOffsetAtZoom(zoom, web: web, cluster: cluster),
      ],
    ];
  }

  static Object _hitboxCircleOffsetAtZoom(
    double zoom, {
    required bool web,
    required bool cluster,
  }) {
    Object offset(bool institution) => <Object>[
          'literal',
          <double>[
            0,
            -hitboxSizeForZoom(
                  zoom,
                  web: web,
                  cluster: cluster,
                  institution: institution,
                ) /
                2,
          ],
        ];

    if (cluster) return offset(false);
    return <Object>[
      'case',
      <Object>[
        '==',
        <Object>['get', 'symbolClass'],
        'institution'
      ],
      offset(true),
      offset(false),
    ];
  }

  static Object _hitboxCameraExpression({
    required bool web,
    required double divisor,
  }) {
    final stops = _hitboxZoomStops(web: web);
    return <Object>[
      'interpolate',
      <Object>['linear'],
      <Object>['zoom'],
      for (final zoom in stops) ...[
        zoom,
        <Object>[
          'case',
          KubusMarkerLod.isCluster,
          hitboxSizeForZoom(zoom, web: web, cluster: true) / divisor,
          <Object>[
            'case',
            <Object>[
              '==',
              <Object>['get', 'symbolClass'],
              'institution'
            ],
            hitboxSizeForZoom(
                  zoom,
                  web: web,
                  institution: true,
                ) /
                divisor,
            hitboxSizeForZoom(zoom, web: web) / divisor,
          ],
        ],
      ],
    ];
  }

  static List<double> _hitboxZoomStops({required bool web}) {
    final stops = <double>{
      ..._floorZoomStops,
      ...MapMarkerStyleConfig.symbolScaleStops.map((stop) => stop.$1),
    }.toList()
      ..sort();

    final crossings = <double>[];
    for (final institution in [false, true]) {
      for (var index = 1; index < stops.length; index++) {
        final fromZoom = stops[index - 1];
        final toZoom = stops[index];
        final fromDifference =
            _scaledMarkerSize(fromZoom, institution: institution) -
                _interpolateStops(
                  fromZoom,
                  _floorZoomStops,
                  _hitboxFloors(web: web, cluster: false),
                );
        final toDifference =
            _scaledMarkerSize(toZoom, institution: institution) -
                _interpolateStops(
                  toZoom,
                  _floorZoomStops,
                  _hitboxFloors(web: web, cluster: false),
                );
        if ((fromDifference < 0 && toDifference > 0) ||
            (fromDifference > 0 && toDifference < 0)) {
          crossings.add(
            fromZoom +
                ((-fromDifference) *
                    (toZoom - fromZoom) /
                    (toDifference - fromDifference)),
          );
        }
      }
    }
    // Places and works can cross at the same zoom. The map refuses the whole
    // layer unless every step is above the one before it.
    final ordered = <double>[...stops, ...crossings]..sort();
    final ascending = <double>[];
    for (final zoom in ordered) {
      if (ascending.isEmpty || zoom - ascending.last > 0.001) {
        ascending.add(zoom);
      }
    }
    return ascending;
  }

  static double _scaledMarkerSize(
    double zoom, {
    required bool institution,
  }) =>
      MapMarkerStyleConfig.symbolSquareWidthPx(
        zoom,
        institution: institution,
        pitched: true,
      );

  static List<double> _hitboxFloors({
    required bool web,
    required bool cluster,
  }) {
    if (web) {
      return cluster ? _webClusterHitboxFloors : _webMarkerHitboxFloors;
    }
    return cluster ? _nativeClusterHitboxFloors : _nativeMarkerHitboxFloors;
  }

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
