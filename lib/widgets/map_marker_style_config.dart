import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/design_tokens.dart';

enum MapMarkerInteractionState {
  idle,
  hovered,
  pressed,
  selected,
}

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
  /// from the style. Keep 320 RGBA images within 20 MiB (126 × 126 each).
  static double coverRasterPixelRatio(double symbolRatio) =>
      symbolRatio.clamp(1.0, 2.25);

  const MapMarkerStyleConfig({
    required this.subjectColor,
    required this.brightness,
    required this.zoom,
    required this.interaction,
  });

  final Color subjectColor;
  final Brightness brightness;
  final double zoom;
  final MapMarkerInteractionState interaction;

  static const double minZoom = 3.0;
  static const double midZoom = 15.0;
  static const double maxZoom = 24.0;

  static const double minScale = 0.5;
  static const double midScale = 1.0;
  static const double maxScale = 1.5;

  // ---------------------------------------------------------------------------
  // Zoom-responsive badge sizing
  // ---------------------------------------------------------------------------
  // Badges scale gently with camera zoom while staying legible at the far end.
  static const double stableFarZoom = 7.0;
  static const double stableNearZoom = 11.0;
  static const double stableFarScale = 0.58;
  // The atlas uses a 56px square, bottom-centre anchored at the map point.
  static const double stableBaseScale = 0.72;
  static const double stableCloseZoom = 19.0;
  static const double stableCloseScale = 1.94;
  static const _stops = [
    (stableFarZoom, stableFarScale),
    (stableNearZoom, stableBaseScale),
    // At street scale let the object grow with its surroundings. Preserve
    // the city overview footprint and cap the sprite at two atlas widths.
    (14.0, 0.88),
    (16.0, 1.4),
    (18.0, 1.84),
    (stableCloseZoom, stableCloseScale),
    (21.0, 2.0),
  ];

  /// Same piecewise-linear curve as the MapLibre symbol, in screen pixels.
  static double symbolScale(double zoom, {bool pitched = false}) =>
      _zoomScale(zoom) * (pitched ? pitchedSymbolScale : 1);

  static double _zoomScale(double zoom) {
    if (zoom <= _stops.first.$1) return _stops.first.$2;
    for (var i = 1; i < _stops.length; i++) {
      final (end, to) = _stops[i];
      if (zoom <= end) {
        final (start, from) = _stops[i - 1];
        return _lerp(from, to, (zoom - start) / (end - start));
      }
    }
    return _stops.last.$2;
  }

  // ---------------------------------------------------------------------------
  // Coordinate dot (precise geospatial point)
  // ---------------------------------------------------------------------------
  static const double dotRadiusPx = 4.5;
  static const double dotStrokeWidthPx = 1.5;
  static const double clusterDotRadiusPx = 5.5;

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

  static const double markerBodySizeAtZoom15 = 46.0;
  static const double markerPngCanvasSizeAtZoom15 = 56.0;

  static const Duration interactionDuration = Duration(milliseconds: 140);
  static const Duration selectionPopDuration = Duration(milliseconds: 180);

  static const double hoverScaleFactor = 1.04;
  static const double pressedScaleFactor = 0.97;
  static const double selectedPopScaleFactor = 1.06;

  static double scaleForZoom(double zoom) {
    if (zoom <= minZoom) return minScale;
    if (zoom <= midZoom) {
      return _lerp(minScale, midScale, (zoom - minZoom) / (midZoom - minZoom));
    }
    if (zoom <= maxZoom) {
      return _lerp(midScale, maxScale, (zoom - midZoom) / (maxZoom - midZoom));
    }
    return maxScale;
  }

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
  }) {
    final ratio = rasterPixelRatio.isFinite && rasterPixelRatio > 0
        ? rasterPixelRatio
        : 1.0;
    Object scaled(double base) {
      final value = base * constantScale / ratio;
      if (multiplier == null) return value;
      return <Object>['*', value, multiplier];
    }

    return <Object>[
      'interpolate',
      <Object>['linear'],
      <Object>['zoom'],
      for (final (zoom, scale) in _stops) ...[zoom, scaled(scale)],
    ];
  }

  double get markerScale => scaleForZoom(zoom);

  double get markerBodySizePx => markerBodySizeAtZoom15 * markerScale;

  double get markerCanvasSizePx => markerPngCanvasSizeAtZoom15 * markerScale;

  double get markerOverlayVerticalOffsetPx =>
      (markerBodySizePx / 2.0) + math.min(14.0, markerBodySizePx * 0.28);

  double get markerCornerRadiusPx =>
      math.min(KubusRadius.md, markerBodySizePx * 0.28);

  Color get iconForegroundColor => bestForegroundOn(subjectColor, brightness);

  Color get hoverOutlineColor {
    final isDark = brightness == Brightness.dark;
    final base = iconForegroundColor;
    return base.withValues(alpha: isDark ? 0.60 : 0.42);
  }

  Color get pressOutlineColor {
    final isDark = brightness == Brightness.dark;
    final base = iconForegroundColor;
    return base.withValues(alpha: isDark ? 0.70 : 0.50);
  }

  Color get selectionPulseColor => subjectColor.withValues(alpha: 0.90);

  double get hoverScale => hoverScaleFactor;

  double get pressedScale => pressedScaleFactor;

  double get selectedPopScale => selectedPopScaleFactor;

  // The atlas and its painted details share the same scale on a tilted map.
  static const double pitchedSymbolScale = 0.92;
  static const double isometricBadgeLiftPx = 0.0;

  static List<Object> isometricBadgeOffset(double bobPx) => <Object>[0.0, 0.0];

  static Color bestForegroundOn(Color background, Brightness brightness) {
    final white = const Color(0xFFFFFFFF);
    final black = const Color(0xFF000000);
    final whiteScore = _contrastRatio(background, white);
    final blackScore = _contrastRatio(background, black);

    // Prefer the theme-appropriate foreground when it has acceptable contrast.
    // This keeps marker icons feeling consistent when the app toggles between
    // light/dark themes (e.g. dark mode favors white glyphs).
    const minPreferredContrast = 2.4;
    if (brightness == Brightness.dark) {
      if (whiteScore >= minPreferredContrast) return white;
      return black;
    }
    if (blackScore >= minPreferredContrast) return black;
    return white;
  }

  static double _lerp(double a, double b, double t) {
    final clamped = t.clamp(0.0, 1.0).toDouble();
    return a + (b - a) * clamped;
  }

  static double _contrastRatio(Color a, Color b) {
    final la = _relativeLuminance(a);
    final lb = _relativeLuminance(b);
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
  }

  static double _relativeLuminance(Color c) {
    double f(double channel) {
      final v = channel.clamp(0.0, 1.0).toDouble();
      return v <= 0.03928
          ? (v / 12.92)
          : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    final r = f(c.r);
    final g = f(c.g);
    final b = f(c.b);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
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
