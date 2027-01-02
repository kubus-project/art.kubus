import 'dart:math' as math;

import 'package:flutter/material.dart';

@immutable
class MapMarkerStyleConfig {
  /// Source pixel density for the 56 px family sprite. The web bridge registers
  /// PNG bytes with pixelRatio 1, so render at twice device density (bounded)
  /// and compensate in the symbol-size expression. Native bridges already
  /// apply platform image density semantics.
  static double markerIconRasterPixelRatio(
    double devicePixelRatio, {
    required bool web,
  }) {
    final dpr = devicePixelRatio.isFinite && devicePixelRatio > 0
        ? devicePixelRatio
        : 1.0;
    if (!web) return 1.0;
    return (dpr * 2).clamp(2.0, 4.0);
  }

  /// Unlike shared icons, covers are unique per record and cannot be removed
  /// from the style. Keep their raster ratio bounded; the epoch budget counts
  /// the renderer's full output, including programme-flag headroom.
  static double coverRasterPixelRatio(double symbolRatio) =>
      symbolRatio.clamp(1.0, 2.25);

  /// Cover downloads grow at street zoom so their short edge keeps detail as
  /// the artwork curve expands. The renderer still caps network dimensions.
  static double coverFetchRasterPixelRatio(double symbolRatio, double zoom) {
    final base = coverRasterPixelRatio(symbolRatio);
    if (zoom < streetImageMinZoom) return base;
    return math.max(base, symbolScale(21.0)).toDouble();
  }

  const MapMarkerStyleConfig({
    required this.brightness,
    required this.zoom,
  });

  final Brightness brightness;
  final double zoom;

  // ---------------------------------------------------------------------------
  // Zoom-responsive badge sizing
  // ---------------------------------------------------------------------------
  // Badges scale gently with camera zoom while staying legible at the far end.
  static const double stableFarZoom = 7.0;
  static const double stableNearZoom = 11.0;
  static const double stableFarScale = 0.58;
  static const double symbolBaseSizePx = 56.0;
  // The atlas uses a 56px square, bottom-centre anchored at the map point.
  static const double stableBaseScale = 0.72;
  static const double maxInstitutionSymbolScale = 7.5;
  static const double maxArtworkSymbolScale = 3.4;
  static const double streetImageMinZoom = 17.0;
  static const double largeImageRasterScale = maxInstitutionSymbolScale;
  static const List<(double, double)> _institutionStops = [
    (stableFarZoom, stableFarScale),
    (stableNearZoom, stableBaseScale),
    (14.0, 0.88),
    (16.0, 1.7),
    (17.0, 3.0),
    (18.0, 5.0),
    (19.0, 7.0),
    (21.0, maxInstitutionSymbolScale),
  ];
  static const List<(double, double)> _artworkStops = [
    (stableFarZoom, stableFarScale),
    (stableNearZoom, stableBaseScale),
    (14.0, 0.88),
    (16.0, 1.4),
    (17.0, 1.62),
    (18.0, 2.25),
    (19.0, 3.15),
    (21.0, 3.375),
  ];

  /// Same piecewise-linear curve as the MapLibre symbol, in screen pixels.
  /// Institutions use the building curve; every other marker uses the artwork
  /// curve, including events and exhibitions that have no venue.
  static double symbolScale(
    double zoom, {
    bool institution = false,
    bool pitched = false,
  }) =>
      _zoomScale(zoom, institution ? _institutionStops : _artworkStops) *
      (pitched ? pitchedSymbolScale : 1);

  static double symbolSquareWidthPx(
    double zoom, {
    bool institution = false,
    bool pitched = false,
  }) =>
      symbolBaseSizePx *
      symbolScale(zoom, institution: institution, pitched: pitched);

  /// Building curve stops. The artwork curve uses the same zoom levels, so
  /// both curves and their derived hitbox geometry remain aligned.
  static List<(double, double)> get symbolScaleStops =>
      List<(double, double)>.unmodifiable(_institutionStops);

  static double _zoomScale(double zoom, List<(double, double)> stops) {
    if (zoom <= stops.first.$1) return stops.first.$2;
    for (var i = 1; i < stops.length; i++) {
      final (end, to) = stops[i];
      if (zoom <= end) {
        final (start, from) = stops[i - 1];
        return _lerp(from, to, (zoom - start) / (end - start));
      }
    }
    return stops.last.$2;
  }

  // ---------------------------------------------------------------------------
  // Coordinate dot (precise geospatial point)
  // ---------------------------------------------------------------------------
  static const double dotRadiusPx = 4.5;

  // ---------------------------------------------------------------------------
  // Pulse ring (soft expanding ring emanating from the dot)
  // ---------------------------------------------------------------------------
  static const Duration pulsePeriod = Duration(milliseconds: 2600);
  static const double pulseMinRadiusPx = 5.0;
  static const double pulseMaxRadiusPx = 19.0;
  static const double pulseMaxOpacity = 0.30;

  static double pulseRadiusForPhase(double phase) {
    final t = phase.clamp(0.0, 1.0).toDouble();
    return pulseMinRadiusPx + (pulseMaxRadiusPx - pulseMinRadiusPx) * t;
  }

  static double pulseOpacityForPhase(double phase) {
    final t = phase.clamp(0.0, 1.0).toDouble();
    // Fade out as the ring expands; ease so it lingers softly near the dot.
    return pulseMaxOpacity * (1.0 - t) * (1.0 - t);
  }

  // ---------------------------------------------------------------------------
  // Grounded symbol compatibility with existing layer styles
  // ---------------------------------------------------------------------------
  static const Duration badgeBobPeriod = Duration(milliseconds: 2600);
  static const double badgeBobAmplitudePx = 0.0;

  /// The geographic anchor never moves for animation.
  static List<Object> badgeBobOffset(double bobPx) => <Object>[0.0, 0.0];

  static const Duration selectionPopDuration = Duration(milliseconds: 180);

  /// Zoom-responsive screen-space icon size expression.
  ///
  /// The slow continuous scale change makes markers read with map scale while
  /// retaining a useful minimum at overview zooms.
  ///
  /// [multiplier] (used for interaction/entry animations) is encoded inside the
  /// stop outputs so the top-level expression input stays `['zoom']`, which
  /// MapLibre GL JS requires.
  static List<Object> iconSizeExpression({
    double constantScale = 1.0,
    double rasterPixelRatio = 1.0,
    Object? multiplier,
    String largeImageScaleProperty = 'iconRasterScale',
  }) {
    final ratio = rasterPixelRatio.isFinite && rasterPixelRatio > 0
        ? rasterPixelRatio
        : 1.0;
    Object scaled(double zoom) {
      final institutionScale = _zoomScale(zoom, _institutionStops);
      final artworkScale = _zoomScale(zoom, _artworkStops);
      final scale = <Object>[
        'case',
        <Object>[
          '==',
          <Object>['get', 'symbolClass'],
          'institution'
        ],
        institutionScale,
        artworkScale,
      ];
      final normalized = <Object>[
        '/',
        <Object>['*', scale, constantScale],
        <Object>[
          '*',
          ratio,
          <Object>[
            'coalesce',
            <Object>['get', largeImageScaleProperty],
            1.0,
          ],
        ],
      ];
      if (multiplier == null) return normalized;
      return <Object>['*', normalized, multiplier];
    }

    return <Object>[
      'interpolate',
      <Object>['linear'],
      <Object>['zoom'],
      for (final (zoom, _) in _institutionStops) ...[zoom, scaled(zoom)],
    ];
  }

  // The atlas and its painted details share the same scale on a tilted map.
  static const double pitchedSymbolScale = 0.92;

  static List<Object> isometricBadgeOffset(double bobPx) => <Object>[0.0, 0.0];

  static double _lerp(double a, double b, double t) {
    final clamped = t.clamp(0.0, 1.0).toDouble();
    return a + (b - a) * clamped;
  }
}

/// Fixed canvas-paint colors for the marker cube renderer
/// (`art_marker_cube.dart`). Marker art is intentionally theme-fixed; keep
/// the values here so widgets carry no raw color literals.
class MarkerCubePalette {
  MarkerCubePalette._();

  /// Marker glyphs invert from the usual scheme by design:
  /// dark mode paints black glyphs, light mode paints white glyphs.
  static const Color glyphDarkMode = Color(0xFF000000);
  static const Color glyphLightMode = Color(0xFFFFFFFF);

  /// Featured-star badge: dark ink halo, gold fill, amber stroke.
  static const Color starHaloInk = Color(0xCC111827);
  static const Color starFill = Color(0xFFFFD54F);
  static const Color starStroke = Color(0xFFF59E0B);

  /// Fully transparent clear color for canvas initialisation.
  static const Color clear = Color(0x00000000);
}
