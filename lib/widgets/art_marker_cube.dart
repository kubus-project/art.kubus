import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'map_marker_style_config.dart';

import 'package:flutter/material.dart';

import '../models/art_marker.dart';
import '../utils/app_color_utils.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/map_marker_icon_ids.dart';
import 'rotatable_cube_painter.dart';
import 'map/map_cluster_stack.dart';
import 'map/marker_model.dart';

// Re-export rotatable cube components for convenience.
export 'rotatable_cube_painter.dart'
    show
        RotatableCubeMarker,
        RotatableCubePainter,
        RotatableCubePalette,
        RotatableCubeStyle,
        RotatableCubeTokens,
        CubeFaceVisibility,
        CubeFace;

/// Body silhouette of a floating map marker badge.
///
/// Different marker types get a slightly different badge shape (not only a
/// different color) so they stay distinguishable at a glance, Pokémon-Go-stop
/// style but cleaner / more premium.
enum ArtMapMarkerShape {
  roundedSquare,
  diamond,
  arch,
  pill,
  hexagon,
  capsule,
  portalHex,
  circle;

  static ArtMapMarkerShape forType(ArtMarkerType type) {
    switch (type) {
      case ArtMarkerType.artwork:
        return ArtMapMarkerShape.roundedSquare;
      case ArtMarkerType.streetArt:
        return ArtMapMarkerShape.diamond;
      case ArtMarkerType.institution:
        return ArtMapMarkerShape.arch;
      case ArtMarkerType.event:
        return ArtMapMarkerShape.pill;
      case ArtMarkerType.exhibition:
        return ArtMapMarkerShape.pill;
      case ArtMarkerType.residency:
        return ArtMapMarkerShape.hexagon;
      case ArtMarkerType.drop:
        return ArtMapMarkerShape.capsule;
      case ArtMarkerType.experience:
        return ArtMapMarkerShape.portalHex;
      case ArtMarkerType.other:
        return ArtMapMarkerShape.circle;
    }
  }
}

/// One category contained in a cluster, described by the silhouette + colour
/// used for that marker type. Used to render a combined cluster badge whose
/// pips communicate which categories (artwork, street art, events, …) are
/// bundled inside the cluster.
@immutable
class ClusterCategoryBadge {
  const ClusterCategoryBadge({
    required this.shape,
    required this.color,
    required this.count,
    required this.icon,
  });

  final ArtMapMarkerShape shape;
  final Color color;
  final int count;

  /// Glyph for this category, drawn inside the cluster pip / single-category
  /// badge so a cluster communicates not just the shape + colour but the
  /// category icon used by individual markers of that type.
  final IconData icon;
}

/// Design tokens for cube marker sizing.
///
/// For camera-relative 3D markers, use [RotatableCubeTokens] instead.
class CubeMarkerTokens {
  CubeMarkerTokens._();

  /// Base size for static isometric cube markers at zoom 15.
  /// This is the size used for pre-rendered PNG icons.
  static const double staticSizeAtZoom15 = 46.0;

  /// Base size for real-time rotatable cube markers at zoom 15.
  /// Reduced by ~12% from static markers for a cleaner overlay appearance.
  static const double rotatableSizeAtZoom15 =
      RotatableCubeTokens.baseSizeAtZoom15;

  /// Width of the pre-rendered marker PNG.
  static const double pngWidth = 56.0;

  /// Height of the pre-rendered marker PNG.
  static const double pngHeight = 72.0;

  /// Computes rotatable cube size for a given zoom level.
  static double sizeForZoom(double zoom) =>
      RotatableCubeTokens.sizeForZoom(zoom);
}

@immutable
class _MarkerPngCacheKey {
  const _MarkerPngCacheKey({
    required this.baseColorValue,
    required this.shapeIndex,
    required this.iconCodePoint,
    required this.iconFamily,
    required this.iconPackage,
    required this.tierIndex,
    required this.isDark,
    required this.forceGlow,
    required this.showPromotionStar,
    required this.shadowColorValue,
    required this.highlightColorValue,
    required this.legendaryRingValue,
    required this.pixelRatioKey,
    this.exhibitionFlagValue = 0,
    this.eventFlagValue = 0,
  });

  final int baseColorValue;
  final int shapeIndex;
  final int iconCodePoint;
  final String iconFamily;
  final String iconPackage;
  final int tierIndex;
  final bool isDark;
  final bool forceGlow;
  final bool showPromotionStar;
  final int shadowColorValue;
  final int highlightColorValue;
  final int legendaryRingValue;
  final int pixelRatioKey;

  /// Colour of the programme flag drawn on the badge, 0 when there is none.
  /// A flagged and an unflagged badge are different images.
  final int exhibitionFlagValue;
  final int eventFlagValue;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is _MarkerPngCacheKey &&
            other.baseColorValue == baseColorValue &&
            other.shapeIndex == shapeIndex &&
            other.iconCodePoint == iconCodePoint &&
            other.iconFamily == iconFamily &&
            other.iconPackage == iconPackage &&
            other.tierIndex == tierIndex &&
            other.isDark == isDark &&
            other.forceGlow == forceGlow &&
            other.showPromotionStar == showPromotionStar &&
            other.shadowColorValue == shadowColorValue &&
            other.highlightColorValue == highlightColorValue &&
            other.legendaryRingValue == legendaryRingValue &&
            other.pixelRatioKey == pixelRatioKey &&
            other.exhibitionFlagValue == exhibitionFlagValue &&
            other.eventFlagValue == eventFlagValue);
  }

  @override
  int get hashCode => Object.hash(
        baseColorValue,
        shapeIndex,
        iconCodePoint,
        iconFamily,
        iconPackage,
        tierIndex,
        isDark,
        forceGlow,
        showPromotionStar,
        shadowColorValue,
        highlightColorValue,
        legendaryRingValue,
        pixelRatioKey,
        exhibitionFlagValue,
        eventFlagValue,
      );
}

@immutable
class _ClusterPngCacheKey {
  const _ClusterPngCacheKey({
    required this.baseColorValue,
    required this.label,
    required this.isDark,
    required this.shadowColorValue,
    required this.pixelRatioKey,
    required this.labelStyleKey,
    required this.categoryKey,
  });

  final int baseColorValue;
  final String label;
  final bool isDark;
  final int shadowColorValue;
  final int pixelRatioKey;
  final int labelStyleKey;

  /// Encodes the combined-badge composition (per-category shape + colour) so
  /// mixed clusters with different category sets cache distinct icons.
  final String categoryKey;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is _ClusterPngCacheKey &&
            other.baseColorValue == baseColorValue &&
            other.label == label &&
            other.isDark == isDark &&
            other.shadowColorValue == shadowColorValue &&
            other.pixelRatioKey == pixelRatioKey &&
            other.labelStyleKey == labelStyleKey &&
            other.categoryKey == categoryKey);
  }

  @override
  int get hashCode => Object.hash(
        baseColorValue,
        label,
        isDark,
        shadowColorValue,
        pixelRatioKey,
        labelStyleKey,
        categoryKey,
      );
}

@immutable
class CubeMarkerStyle {
  static const double selectedScale = 1.08;
  static const double hoveredScale = 1.04;
  static const Duration animationDuration = Duration(milliseconds: 140);

  const CubeMarkerStyle({
    required this.shadowColor,
    required this.iconBackgroundColor,
    required this.iconShadowColor,
    required this.edgeColor,
    required this.highlightColor,
  });

  final Color shadowColor;
  final Color iconBackgroundColor;
  final Color iconShadowColor;
  final Color edgeColor;
  final Color highlightColor;

  factory CubeMarkerStyle.resolve(
    BuildContext context, {
    required Color baseColor,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return CubeMarkerStyle.fromScheme(
      scheme: scheme,
      isDark: isDark,
      baseColor: baseColor,
    );
  }

  factory CubeMarkerStyle.fromScheme({
    required ColorScheme scheme,
    required bool isDark,
    required Color baseColor,
  }) {
    final shadow = scheme.shadow;

    return CubeMarkerStyle(
      shadowColor: shadow,
      iconBackgroundColor:
          scheme.surface.withValues(alpha: isDark ? 0.92 : 0.96),
      iconShadowColor: shadow.withValues(alpha: 0.16),
      edgeColor: shadow.withValues(alpha: 0.35),
      highlightColor: AppColorUtils.shiftLightness(
        baseColor,
        isDark ? 0.28 : 0.20,
      ).withValues(alpha: 0.30),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CubeMarkerStyle &&
            other.shadowColor == shadowColor &&
            other.iconBackgroundColor == iconBackgroundColor &&
            other.iconShadowColor == iconShadowColor &&
            other.edgeColor == edgeColor &&
            other.highlightColor == highlightColor);
  }

  @override
  int get hashCode => Object.hash(
        shadowColor,
        iconBackgroundColor,
        iconShadowColor,
        edgeColor,
        highlightColor,
      );
}

/// Renders the cube marker visuals into PNG bytes for MapLibre symbol icons.
///
/// This keeps marker rendering native (no Flutter widget markers on top of the
/// map) while preserving the exact kubus cube styling.
///
/// For real-time camera-relative markers, use [RotatableCubeMarker] instead.
class ArtMarkerCubeIconRenderer {
  /// @deprecated Use [CubeMarkerTokens.staticSizeAtZoom15] instead.
  static const double markerCubeSizeAtZoom15 =
      CubeMarkerTokens.staticSizeAtZoom15;

  /// @deprecated Use [CubeMarkerTokens.pngWidth] instead.
  static const double markerWidthAtZoom15 = CubeMarkerTokens.pngWidth;

  /// @deprecated Use [CubeMarkerTokens.pngHeight] instead.
  static const double markerHeightAtZoom15 = CubeMarkerTokens.pngHeight;

  // ---------------------------------------------------------------------------
  // Floating badge geometry
  // ---------------------------------------------------------------------------
  // The full atlas cell includes its own antialias margin. Anchor its bottom
  // to the coordinate with no extra air below the artwork.
  static const double badgePngWidth = 56.0;
  static const double badgePngHeight = badgePngWidth;
  static const double badgeBodySize = 44.0;
  static const double badgeBottomGap = 0.0;

  /// Vertical center of the badge body inside the PNG canvas.
  static const double badgeBodyCenterY =
      badgePngHeight - badgeBottomGap - (badgeBodySize / 2.0);

  static const int _maxMarkerCacheEntries = 320;
  static const int _maxClusterCacheEntries = 180;

  static final LinkedHashMap<_MarkerPngCacheKey, Future<Uint8List>>
      _markerPngCache = LinkedHashMap<_MarkerPngCacheKey, Future<Uint8List>>();
  static final LinkedHashMap<_ClusterPngCacheKey, Future<Uint8List>>
      _clusterPngCache =
      LinkedHashMap<_ClusterPngCacheKey, Future<Uint8List>>();

  static Future<Uint8List> _cachedFuture<K>({
    required LinkedHashMap<K, Future<Uint8List>> cache,
    required K key,
    required int maxEntries,
    required Future<Uint8List> Function() render,
  }) {
    final existing = cache.remove(key);
    if (existing != null) {
      cache[key] = existing;
      return existing;
    }

    final created = render();
    cache[key] = created;
    if (cache.length > maxEntries) {
      cache.remove(cache.keys.first);
    }
    return created;
  }

  static int _pixelRatioKey(double pixelRatio) {
    final pr =
        pixelRatio.isFinite ? pixelRatio.clamp(1.0, 4.0).toDouble() : 2.0;
    return (pr * 100).round();
  }

  /// How large a glyph's em box is, as a fraction of the badge body's edge,
  /// tuned to each silhouette's own usable face.
  ///
  /// A Material glyph fills about 80% of its em box, so these land the visible
  /// glyph at roughly 55-70% of the face. They differ because the shapes do:
  /// a diamond and a pill have far less room than a rounded square or a
  /// hexagon, and a capsule is limited by its narrow width.
  @visibleForTesting
  static double glyphScaleFor(ArtMapMarkerShape shape) {
    switch (shape) {
      case ArtMapMarkerShape.roundedSquare:
        return 0.68;
      case ArtMapMarkerShape.diamond:
        return 0.54;
      case ArtMapMarkerShape.arch:
        return 0.62;
      case ArtMapMarkerShape.pill:
        return 0.50;
      case ArtMapMarkerShape.hexagon:
        return 0.64;
      case ArtMapMarkerShape.portalHex:
        return 0.64;
      case ArtMapMarkerShape.capsule:
        return 0.54;
      case ArtMapMarkerShape.circle:
        return 0.66;
    }
  }

  /// Optical vertical nudge for a glyph inside [shape]: the arch's rounded top
  /// leaves its visual mass low, so its glyph sits a little lower.
  static double _glyphNudgeY(ArtMapMarkerShape shape, double bodySize) {
    return shape == ArtMapMarkerShape.arch ? bodySize * 0.04 : 0.0;
  }

  /// The subject colour with its HSL lightness moved by [delta].
  static Color _shiftLightness(Color color, double delta) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness + delta).clamp(0.0, 1.0).toDouble())
        .toColor();
  }

  static double _contrastRatio(Color a, Color b) {
    final la = a.computeLuminance() + 0.05;
    final lb = b.computeLuminance() + 0.05;
    return la > lb ? la / lb : lb / la;
  }

  /// The glyph's tonal pair for a body of [field] colour: a tint of the
  /// category colour pushed toward white (light theme) or black (dark theme),
  /// lighter-to-deeper along the same diagonal as the body field.
  ///
  /// The theme polarity is the existing preference (white glyphs on the light
  /// map, black on the dark one). It is the starting point, not a rule: where a
  /// category colour cannot reach legible contrast that way (a pale yellow
  /// under a white glyph) the opposite polarity is used instead.
  @visibleForTesting
  static ({Color from, Color to}) glyphTintFor(
    Color field, {
    required bool isDark,
  }) {
    const double minContrast = 3.2;
    // The marker palette's own extremes, so no colour is declared here.
    const white = MarkerCubePalette.glyphLightMode;
    const black = MarkerCubePalette.glyphDarkMode;
    final preferred = isDark ? black : white;
    final opposite = isDark ? white : black;

    double reachable(Color target) =>
        _contrastRatio(Color.lerp(field, target, 0.96)!, field);

    final target = reachable(preferred) >= minContrast ||
            reachable(preferred) >= reachable(opposite)
        ? preferred
        : opposite;

    // Weakest acceptable tint: the further end of the pair.
    var t = 0.70;
    while (t < 0.96 &&
        _contrastRatio(Color.lerp(field, target, t)!, field) < minContrast) {
      t += 0.03;
    }
    return (
      // Never all the way to the extreme: a tint that reaches pure white or
      // black is just the plain ink this exists to replace.
      from: Color.lerp(field, target, math.min(0.97, t + 0.12))!,
      to: Color.lerp(field, target, t)!,
    );
  }

  /// The face glyph's tonal pair for a body of [field] colour, independent of
  /// the map theme: a light tint of the category colour (the light falls from
  /// the upper left, as on a stat card), or a deep shade of it where the
  /// category colour is too pale to carry a light glyph. Never plain black or
  /// white: the glyph is made of the category colour.
  @visibleForTesting
  static ({Color from, Color to}) faceGlyphTintFor(Color field) {
    const double minContrast = 3.0;
    const light = MarkerCubePalette.glyphLightMode;
    const dark = MarkerCubePalette.glyphDarkMode;
    double reach(Color target) =>
        _contrastRatio(Color.lerp(field, target, 0.9)!, field);
    final target = reach(light) >= minContrast ? light : dark;
    var t = 0.62;
    while (t < 0.92 &&
        _contrastRatio(Color.lerp(field, target, t)!, field) < minContrast) {
      t += 0.03;
    }
    return (
      from: Color.lerp(field, target, math.min(0.94, t + 0.14))!,
      to: Color.lerp(field, target, t)!,
    );
  }

  /// The PRODUCT v5 marker face: a [KubusStatCard] compressed into the
  /// category's cartographic silhouette.
  ///
  /// Inside [bodyPath]:
  /// * the category colour as a directional tonal field (light upper left,
  ///   deep lower right), with an atmospheric wash where the light falls;
  /// * the category glyph oversized and cropped off the trailing corner. At
  ///   map scale this ghost glyph *is* the category signal; there is no small
  ///   icon floating dead centre;
  /// * an accent rim: a light active edge on the lit side fading into a deep
  ///   edge on the shaded side.
  /// [selected] strengthens the field, the wash and the rim. [glyphOpacity]
  /// lets a cluster quieten the glyph under its count.
  static void _paintExpressiveFace({
    required Canvas canvas,
    required Path bodyPath,
    required Color color,
    required IconData? glyph,
    required ArtMapMarkerShape shape,
    bool selected = false,
    double glyphOpacity = 0.62,
    double glyphScale = 1.12,
    Offset glyphShift = const Offset(0.20, 0.17),
  }) {
    final bounds = bodyPath.getBounds();
    final lift = selected ? 0.13 : 0.10;
    canvas.drawPath(
      bodyPath,
      Paint()
        ..shader = ui.Gradient.linear(
          bounds.topLeft,
          bounds.bottomRight,
          <Color>[_shiftLightness(color, lift), _shiftLightness(color, -0.15)],
        ),
    );

    canvas.save();
    canvas.clipPath(bodyPath);

    // Atmospheric wash where the light falls (the stat card's field, inverted:
    // the whole body is already the category colour).
    final washCenter = Offset(
      bounds.left + bounds.width * 0.24,
      bounds.top + bounds.height * 0.20,
    );
    canvas.drawCircle(
      washCenter,
      bounds.longestSide * 0.78,
      Paint()
        ..shader = ui.Gradient.radial(
          washCenter,
          bounds.longestSide * 0.78,
          <Color>[
            MarkerCubePalette.glyphLightMode
                .withValues(alpha: selected ? 0.30 : 0.20),
            MarkerCubePalette.glyphLightMode.withValues(alpha: 0),
          ],
        ),
    );

    // Oversized ghost glyph, cropped off the trailing (lower-right) corner.
    if (glyph != null && glyph.codePoint != 0) {
      final tint = faceGlyphTintFor(color);
      final size = math.min(bounds.width, bounds.height) *
          _ghostGlyphFactor(shape) *
          glyphScale;
      final center = bounds.center +
          Offset(bounds.width * glyphShift.dx, bounds.height * glyphShift.dy) +
          Offset(0, _glyphNudgeY(shape, bounds.height));
      _paintTonalGlyph(
        canvas: canvas,
        center: center,
        glyph: glyph,
        size: size,
        from: tint.from.withValues(alpha: glyphOpacity),
        to: tint.to.withValues(alpha: glyphOpacity * 0.82),
      );
    }
    canvas.restore();

    // Accent rim: lit edge upper left, deep edge lower right.
    canvas.drawPath(
      bodyPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2.0 : 1.4
        ..shader = ui.Gradient.linear(
          bounds.topLeft,
          bounds.bottomRight,
          <Color>[
            Color.lerp(color, MarkerCubePalette.glyphLightMode,
                    selected ? 0.75 : 0.55)!
                .withValues(alpha: selected ? 0.95 : 0.80),
            _shiftLightness(color, -0.24).withValues(alpha: 0.75),
          ],
        ),
    );
  }

  /// Ghost glyph size as a fraction of the silhouette's shorter side. Larger
  /// than the face (so it crops), tuned per shape so the visible part keeps
  /// the glyph's recognisable mass.
  static double _ghostGlyphFactor(ArtMapMarkerShape shape) {
    switch (shape) {
      case ArtMapMarkerShape.roundedSquare:
      case ArtMapMarkerShape.circle:
        return 0.98;
      case ArtMapMarkerShape.hexagon:
      case ArtMapMarkerShape.portalHex:
        return 0.92;
      case ArtMapMarkerShape.arch:
        return 0.94;
      case ArtMapMarkerShape.diamond:
        return 0.80;
      case ArtMapMarkerShape.pill:
        return 1.02;
      case ArtMapMarkerShape.capsule:
        return 0.96;
    }
  }

  /// Paints [glyph] centred at [center] with a tonal gradient instead of a
  /// flat ink: the same diagonal as the body field, so the glyph reads as part
  /// of the face rather than a sticker on it.
  static void _paintTonalGlyph({
    required Canvas canvas,
    required Offset center,
    required IconData glyph,
    required double size,
    required Color from,
    required Color to,
  }) {
    if (glyph.codePoint == 0) return;
    TextPainter build(Paint? foreground) => TextPainter(
          text: TextSpan(
            text: String.fromCharCode(glyph.codePoint),
            style: TextStyle(
              fontSize: size,
              fontFamily: glyph.fontFamily ?? 'MaterialIcons',
              fontFamilyFallback: const <String>[
                'MaterialIcons',
                'Material Symbols Outlined',
              ],
              package: glyph.fontPackage,
              foreground: foreground,
              color: foreground == null ? from : null,
            ),
          ),
          textDirection: TextDirection.ltr,
        );

    final measure = build(null)..layout();
    final rect = Rect.fromCenter(
      center: center,
      width: measure.width,
      height: measure.height,
    );
    final painter = build(
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          <Color>[from, to],
        ),
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  /// Renders a marker as a flat top-down square (top face + shadow).
  static Future<Uint8List> renderModelPng({
    required String modelKey,
    required bool isDark,
    required double pixelRatio,
    ColorScheme? scheme,
    KubusColorRoles? roles,
    ArtMarker? marker,
    ui.Image? cover,
  }) async {
    final sheet = await MarkerModelSheet.load(isDark);
    final large =
        modelKey.endsWith('-street') || modelKey.endsWith('-street-selected');
    final largeEntry = large ? await sheet.largeEntry(modelKey) : null;
    final largeImage =
        large ? await MarkerModelSheet.loadLargeImage(isDark, modelKey) : null;
    final programme = marker?.programmeFlags;
    final flagged =
        programme != null && (programme.hasExhibition || programme.hasEvent);
    try {
      return await _renderPng(
        maxPixelRatio: MapMarkerStyleConfig.largeImageRasterScale,
        width: badgePngWidth,
        height: badgeImageHeight(flagged: flagged),
        pixelRatio:
            large ? MapMarkerStyleConfig.largeImageRasterScale : pixelRatio,
        paint: (canvas, size) {
          const center = Offset(badgePngWidth / 2, badgeBodyCenterY);
          if (flagged) {
            canvas.translate(0, flagHeadroom);
            final flags = _programmeFlagColors(
                scheme: scheme!,
                roles: roles!,
                exhibition: programme.hasExhibition,
                event: programme.hasEvent);
            paintProgrammeFlags(canvas,
                bodyBounds: Rect.fromCenter(
                    center: center,
                    width: badgeBodySize,
                    height: badgeBodySize),
                exhibitionColor: flags.exhibition,
                eventColor: flags.event,
                isDark: isDark);
          }
          sheet.paint(
            canvas,
            modelKey,
            cover: cover,
            largeImage: largeImage,
            largeEntry: largeEntry,
          );
          if (marker?.isPromoted ?? false) {
            _paintPromotionStar(canvas, center, badgeBodySize);
          }
        },
      );
    } finally {
      largeImage?.dispose();
    }
  }

  /// Physical RGBA size produced by [renderModelPng], using the same model,
  /// flag-headroom and raster-ratio rules as the renderer itself.
  static Size modelPngPixelSize({
    required String modelKey,
    required ArtMarker marker,
    required double pixelRatio,
  }) {
    final large =
        modelKey.endsWith('-street') || modelKey.endsWith('-street-selected');
    final programme = marker.programmeFlags;
    final flagged = programme.hasExhibition || programme.hasEvent;
    final requestedRatio =
        large ? MapMarkerStyleConfig.largeImageRasterScale : pixelRatio;
    final ratio = _rasterPixelRatio(
      requestedRatio,
      MapMarkerStyleConfig.largeImageRasterScale,
    );
    return Size(
      (badgePngWidth * ratio).roundToDouble(),
      (badgeImageHeight(flagged: flagged) * ratio).roundToDouble(),
    );
  }

  /// RGBA pixel bytes allocated by [renderModelPng]. PNG compression does not
  /// reduce the renderer's decoded image allocation held by MapLibre.
  static int modelPngPixelBytes({
    required String modelKey,
    required ArtMarker marker,
    required double pixelRatio,
  }) {
    final size = modelPngPixelSize(
      modelKey: modelKey,
      marker: marker,
      pixelRatio: pixelRatio,
    );
    return size.width.toInt() * size.height.toInt() * 4;
  }

  static Future<Uint8List> renderMarkerPng({
    required Color baseColor,
    required IconData icon,
    required ArtMarkerSignal tier,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required bool isDark,
    ArtMapMarkerShape shape = ArtMapMarkerShape.roundedSquare,
    bool forceGlow = false,
    bool showPromotionStar = false,
    double pixelRatio = 2.0,
    bool exhibitionFlag = false,
    bool eventFlag = false,
  }) async {
    final style = CubeMarkerStyle.fromScheme(
      scheme: scheme,
      isDark: isDark,
      baseColor: baseColor,
    );
    final flags = _programmeFlagColors(
      scheme: scheme,
      roles: roles,
      exhibition: exhibitionFlag,
      event: eventFlag,
    );

    final key = _MarkerPngCacheKey(
      baseColorValue: baseColor.toARGB32(),
      shapeIndex: shape.index,
      iconCodePoint: icon.codePoint,
      iconFamily: icon.fontFamily ?? 'MaterialIcons',
      iconPackage: icon.fontPackage ?? '',
      tierIndex: tier.index,
      isDark: isDark,
      forceGlow: forceGlow,
      showPromotionStar: showPromotionStar,
      shadowColorValue: scheme.shadow.toARGB32(),
      highlightColorValue: style.highlightColor.toARGB32(),
      legendaryRingValue: roles.achievementGold.toARGB32(),
      pixelRatioKey: _pixelRatioKey(pixelRatio),
      exhibitionFlagValue: flags.exhibition?.toARGB32() ?? 0,
      eventFlagValue: flags.event?.toARGB32() ?? 0,
    );

    return _cachedFuture<_MarkerPngCacheKey>(
      cache: _markerPngCache,
      key: key,
      maxEntries: _maxMarkerCacheEntries,
      render: () async {
        final showGlow = forceGlow ||
            tier == ArtMarkerSignal.featured ||
            tier == ArtMarkerSignal.legendary;

        return _renderFloatingBadgePng(
          baseColor: baseColor,
          icon: icon,
          shape: shape,
          tier: tier,
          style: style,
          roles: roles,
          showGlow: showGlow,
          forceGlow: forceGlow,
          showPromotionStar: showPromotionStar,
          isDark: isDark,
          pixelRatio: pixelRatio,
          exhibitionFlagColor: flags.exhibition,
          eventFlagColor: flags.event,
        );
      },
    );
  }

  /// Renders the canonical badge with an artwork [cover] inside its geometry.
  ///
  /// The silhouette (shape), category-colour rim, signal ring and promotion
  /// star are exactly the mid-level marker's; only the face changes from glyph
  /// to photograph, clipped to the shape inset by [coverRimWidth]. Covers are
  /// per marker and per URL, so the result is not cached here: the map's cover
  /// registry owns the bounded set of live cover images.
  static Future<Uint8List> renderCoverMarkerPng({
    required ui.Image cover,
    required Color baseColor,
    required ArtMarkerSignal tier,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required bool isDark,
    ArtMapMarkerShape shape = ArtMapMarkerShape.roundedSquare,
    bool forceGlow = false,
    bool showPromotionStar = false,
    double pixelRatio = 2.0,
    bool exhibitionFlag = false,
    bool eventFlag = false,
  }) {
    final style = CubeMarkerStyle.fromScheme(
      scheme: scheme,
      isDark: isDark,
      baseColor: baseColor,
    );
    final flags = _programmeFlagColors(
      scheme: scheme,
      roles: roles,
      exhibition: exhibitionFlag,
      event: eventFlag,
    );
    final showGlow = forceGlow ||
        tier == ArtMarkerSignal.featured ||
        tier == ArtMarkerSignal.legendary;
    return _renderFloatingBadgePng(
      baseColor: baseColor,
      icon: const IconData(0),
      shape: shape,
      tier: tier,
      style: style,
      roles: roles,
      showGlow: showGlow,
      forceGlow: forceGlow,
      showPromotionStar: showPromotionStar,
      isDark: isDark,
      pixelRatio: pixelRatio,
      cover: cover,
      exhibitionFlagColor: flags.exhibition,
      eventFlagColor: flags.event,
    );
  }

  /// Extra canvas above the badge that a flagged badge needs for its poles.
  /// The bottom of the image, and so the body's place above its coordinate,
  /// does not move: only transparent canvas is added on top.
  static const double flagHeadroom = 24.0;

  /// How far above the map point the flags reach: the pennant tops (64) and
  /// their hairline.
  static const double flagReachAboveBase = 66.0;

  /// Height of the badge image: taller by [flagHeadroom] when it carries flags.
  static double badgeImageHeight({required bool flagged}) =>
      badgePngHeight + (flagged ? flagHeadroom : 0.0);

  /// The colours of the programme flags, in the same roles the map uses for
  /// event and exhibition markers, so a flag and the marker of its kind agree.
  static ({Color? exhibition, Color? event}) _programmeFlagColors({
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required bool exhibition,
    required bool event,
  }) {
    Color colorFor(String type) => AppColorUtils.markerSubjectColor(
          markerType: type,
          scheme: scheme,
          roles: roles,
        );
    return (
      exhibition: exhibition ? colorFor('exhibition') : null,
      event: event ? colorFor('event') : null,
    );
  }

  /// Paints the programme flags of a badge: for each, a thin pole planted in
  /// the top of the body and a slanted-square pennant in the flag's colour.
  ///
  /// Flat fills only. A hairline of the map's ink keeps the flag legible on any
  /// basemap. The exhibition flag stands first (left), the event flag after it.
  /// Painted before the body, so the foot of each pole is under the badge.
  @visibleForTesting
  static void paintProgrammeFlags(
    Canvas canvas, {
    required Rect bodyBounds,
    required Color? exhibitionColor,
    required Color? eventColor,
    required bool isDark,
  }) {
    // The exhibition pennant is swallow-tailed and the event pennant is cut
    // straight, so the two read apart by shape and not by colour alone.
    final flags = <({Color color, bool swallowTail})>[
      if (exhibitionColor != null) (color: exhibitionColor, swallowTail: true),
      if (eventColor != null) (color: eventColor, swallowTail: false),
    ];
    if (flags.isEmpty) return;

    const poleHeight = 29.0;
    const poleWidth = 1.7;
    const clothWidth = 13.0;
    const clothHeight = 10.0;
    const clothLean = 3.0;
    const notchDepth = 4.5;
    const outline = 1.1;
    final ink = (isDark
            ? MarkerCubePalette.glyphDarkMode
            : MarkerCubePalette.glyphLightMode)
        .withValues(alpha: 0.92);

    final cx = bodyBounds.center.dx;
    final xs =
        flags.length == 1 ? <double>[cx - 4.0] : <double>[cx - 14.0, cx + 8.0];
    final footY = bodyBounds.top + 9.0;
    final topY = bodyBounds.top - (poleHeight - 9.0);

    for (var i = 0; i < flags.length; i++) {
      final x = xs[i];
      final color = flags[i].color;
      final left = x + poleWidth / 2;
      final right = left + clothWidth;
      final cloth = Path()
        ..moveTo(left, topY)
        ..lineTo(right, topY + clothLean);
      if (flags[i].swallowTail) {
        cloth.lineTo(right - notchDepth, topY + clothLean + clothHeight / 2);
      }
      cloth
        ..lineTo(right, topY + clothLean + clothHeight)
        ..lineTo(left, topY + clothHeight)
        ..close();
      final pole =
          Rect.fromLTRB(x - poleWidth / 2, topY, x + poleWidth / 2, footY);

      // Hairline first, so the fill sits cleanly inside it.
      final line = Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = outline * 2
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(cloth, line);
      canvas.drawRect(pole.inflate(outline), Paint()..color = ink);

      canvas.drawRect(pole, Paint()..color = _shiftLightness(color, -0.22));
      canvas.drawPath(cloth, Paint()..color = color);
    }
  }

  /// Width of the category-colour rim kept around a cover so photography never
  /// erases the marker's identity.
  static const double coverRimWidth = 2.5;

  /// Builds the body silhouette path for a badge [shape], centered on [center]
  /// with nominal extent [size].
  static Path _buildBadgePath(
    ArtMapMarkerShape shape,
    Offset center,
    double size,
  ) {
    final path = Path();
    final half = size / 2.0;

    switch (shape) {
      case ArtMapMarkerShape.roundedSquare:
        final r = math.min(KubusRadius.md, size * 0.30);
        path.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: size, height: size),
            Radius.circular(r),
          ),
        );
        break;
      case ArtMapMarkerShape.diamond:
        final d = half * 1.18;
        path
          ..moveTo(center.dx, center.dy - d)
          ..lineTo(center.dx + d, center.dy)
          ..lineTo(center.dx, center.dy + d)
          ..lineTo(center.dx - d, center.dy)
          ..close();
        break;
      case ArtMapMarkerShape.arch:
        // Portal / arch: semicircular top, straight sides, slightly rounded base.
        final w = size * 0.86;
        final h = size * 1.0;
        final left = center.dx - w / 2;
        final right = center.dx + w / 2;
        final top = center.dy - h / 2;
        final bottom = center.dy + h / 2;
        final baseR = w * 0.18;
        path
          ..moveTo(left, bottom - baseR)
          ..lineTo(left, top + w / 2)
          ..arcToPoint(
            Offset(right, top + w / 2),
            radius: Radius.circular(w / 2),
            clockwise: true,
          )
          ..lineTo(right, bottom - baseR)
          ..arcToPoint(
            Offset(right - baseR, bottom),
            radius: Radius.circular(baseR),
            clockwise: true,
          )
          ..lineTo(left + baseR, bottom)
          ..arcToPoint(
            Offset(left, bottom - baseR),
            radius: Radius.circular(baseR),
            clockwise: true,
          )
          ..close();
        break;
      case ArtMapMarkerShape.pill:
        // Horizontal ticket / stadium.
        final w = size * 1.08;
        final h = size * 0.66;
        path.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: w, height: h),
            Radius.circular(h / 2),
          ),
        );
        break;
      case ArtMapMarkerShape.hexagon:
        _addPolygon(path, center, half * 1.12,
            sides: 6, rotation: -math.pi / 2);
        break;
      case ArtMapMarkerShape.portalHex:
        // Flat-top hexagon (distinct orientation from the residency hexagon).
        _addPolygon(path, center, half * 1.12, sides: 6, rotation: 0);
        break;
      case ArtMapMarkerShape.capsule:
        // Vertical capsule (drop-like).
        final w = size * 0.66;
        final h = size * 1.04;
        path.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: w, height: h),
            Radius.circular(w / 2),
          ),
        );
        break;
      case ArtMapMarkerShape.circle:
        path.addOval(Rect.fromCircle(center: center, radius: half * 1.06));
        break;
    }
    return path;
  }

  static void _addPolygon(
    Path path,
    Offset center,
    double radius, {
    required int sides,
    required double rotation,
  }) {
    for (var i = 0; i < sides; i++) {
      final angle = rotation + (2 * math.pi / sides) * i;
      final point = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
  }

  /// Renders the floating badge (shaped body + glyph + shadow) into a tall PNG.
  ///
  /// The body lives in the upper region of the canvas with an intentional bottom
  /// gap, so the symbol layer (anchored at the icon's bottom) makes the badge
  /// hover above its coordinate dot.
  static Future<Uint8List> _renderFloatingBadgePng({
    required Color baseColor,
    required IconData icon,
    required ArtMapMarkerShape shape,
    required ArtMarkerSignal tier,
    required CubeMarkerStyle style,
    required KubusColorRoles roles,
    required bool showGlow,
    required bool forceGlow,
    required bool showPromotionStar,
    required bool isDark,
    double pixelRatio = 2.0,
    ui.Image? cover,
    Color? exhibitionFlagColor,
    Color? eventFlagColor,
  }) async {
    final flagged = exhibitionFlagColor != null || eventFlagColor != null;
    return _renderPng(
      width: badgePngWidth,
      height: badgeImageHeight(flagged: flagged),
      pixelRatio: pixelRatio,
      paint: (canvas, logicalSize) {
        // The extra headroom of a flagged badge is above the body: drawing
        // moves down by it, so the body keeps its place above the bottom edge.
        if (flagged) canvas.translate(0, flagHeadroom);
        final center = Offset(logicalSize.width / 2, badgeBodyCenterY);
        const bodySize = badgeBodySize;

        // Soft drop shadow beneath the floating body.
        final shadowPath = _buildBadgePath(
          shape,
          center + const Offset(0, 3.5),
          bodySize,
        );
        canvas.drawPath(
          shadowPath,
          Paint()
            ..color = style.shadowColor.withValues(alpha: 0.22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );

        // Optional colored glow for featured/legendary/selected badges.
        if (showGlow) {
          final glowPath = _buildBadgePath(shape, center, bodySize + 12);
          canvas.drawPath(
            glowPath,
            Paint()
              ..color = baseColor.withValues(alpha: forceGlow ? 0.42 : 0.30)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
          );
        }

        // Body: the expressive face (field, wash, cropped ghost glyph, rim).
        // A cover replaces the glyph; the rim and field stay around it.
        final bodyPath = _buildBadgePath(shape, center, bodySize);
        _paintExpressiveFace(
          canvas: canvas,
          bodyPath: bodyPath,
          color: baseColor,
          glyph: cover == null ? icon : null,
          shape: shape,
          selected: forceGlow,
        );

        if (cover != null) {
          // Artwork cover inside the canonical geometry: clipped to the shape
          // inset by the rim, scaled to fill (centre crop).
          final inner = _buildBadgePath(
            shape,
            center,
            bodySize - (coverRimWidth * 2),
          );
          final target = inner.getBounds();
          // Centre crop to the target's own aspect: pill, arch, capsule and
          // hexagon badges are not square, and a square crop drawn into them
          // would stretch the cover.
          final coverWidth = cover.width.toDouble();
          final coverHeight = cover.height.toDouble();
          final targetAspect =
              target.height > 0 ? target.width / target.height : 1.0;
          final coverAspect = coverHeight > 0 ? coverWidth / coverHeight : 1.0;
          final source = Rect.fromCenter(
            center: Offset(coverWidth / 2, coverHeight / 2),
            width: coverAspect > targetAspect
                ? coverHeight * targetAspect
                : coverWidth,
            height: coverAspect > targetAspect
                ? coverHeight
                : coverWidth / targetAspect,
          );
          canvas.save();
          canvas.clipPath(inner);
          canvas.drawImageRect(
            cover,
            source,
            target,
            Paint()..filterQuality = FilterQuality.medium,
          );
          canvas.restore();
        }

        if (cover != null) {
          // The category rim stays visible around the photograph.
          canvas.drawPath(
            bodyPath,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = forceGlow ? 2.0 : 1.4
              ..color = Color.lerp(baseColor, MarkerCubePalette.glyphLightMode,
                      forceGlow ? 0.55 : 0.25)!
                  .withValues(alpha: 0.9),
          );
        }

        // Signal ring follows the body silhouette.
        if (tier != ArtMarkerSignal.subtle) {
          _paintSignalRing(
            canvas,
            shape: shape,
            center: center,
            size: bodySize + 5,
            tier: tier,
            baseColor: baseColor,
            roles: roles,
          );
        }

        if (flagged) {
          // Over the glow and the signal ring, so a pole is never cut by them,
          // but not over the body: the poles stand behind it.
          canvas.save();
          canvas.clipPath(
            Path.combine(
              ui.PathOperation.difference,
              Path()
                ..addRect(
                  Rect.fromLTRB(
                    -100,
                    -100,
                    logicalSize.width + 100,
                    logicalSize.height + 100,
                  ),
                ),
              _buildBadgePath(shape, center, bodySize),
            ),
          );
          paintProgrammeFlags(
            canvas,
            bodyBounds: _buildBadgePath(shape, center, bodySize).getBounds(),
            exhibitionColor: exhibitionFlagColor,
            eventColor: eventFlagColor,
            isDark: isDark,
          );
          canvas.restore();
        }

        if (showPromotionStar) {
          _paintPromotionStar(canvas, center, bodySize);
        }
      },
    );
  }

  static void _paintPromotionStar(
      Canvas canvas, Offset center, double squareSize) {
    final starCenter = Offset(
      center.dx + (squareSize * 0.31),
      center.dy - (squareSize * 0.31),
    );
    final outerRadius = squareSize * 0.16;
    final innerRadius = outerRadius * 0.52;
    final path = Path();
    for (int i = 0; i < 10; i++) {
      final angle = (-math.pi / 2) + (math.pi / 5) * i;
      final radius = i.isEven ? outerRadius : innerRadius;
      final point = Offset(
        starCenter.dx + math.cos(angle) * radius,
        starCenter.dy + math.sin(angle) * radius,
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();

    canvas.drawCircle(
      starCenter,
      outerRadius + 2.5,
      Paint()..color = MarkerCubePalette.starHaloInk,
    );
    canvas.drawPath(
      path,
      Paint()..color = MarkerCubePalette.starFill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = MarkerCubePalette.starStroke,
    );
  }

  /// Paints a signal ring that follows the badge body silhouette.
  static void _paintSignalRing(
    Canvas canvas, {
    required ArtMapMarkerShape shape,
    required Offset center,
    required double size,
    required ArtMarkerSignal tier,
    required Color baseColor,
    required KubusColorRoles roles,
  }) {
    Color glowColor;
    double opacity;
    double strokeWidth;
    double blur;

    switch (tier) {
      case ArtMarkerSignal.legendary:
        glowColor = roles.achievementGold;
        opacity = 0.7;
        strokeWidth = 2.5;
        blur = 6;
        break;
      case ArtMarkerSignal.featured:
        glowColor = baseColor;
        opacity = 0.55;
        strokeWidth = 1.5;
        blur = 4;
        break;
      case ArtMarkerSignal.active:
        glowColor = baseColor;
        opacity = 0.35;
        strokeWidth = 1.5;
        blur = 3;
        break;
      case ArtMarkerSignal.subtle:
        return;
    }

    final ringPath = _buildBadgePath(shape, center, size);

    canvas.drawPath(
      ringPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = glowColor.withValues(alpha: opacity),
    );
    canvas.drawPath(
      ringPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = glowColor.withValues(alpha: opacity * 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  static Future<Uint8List> renderClusterPng({
    bool overview = false,
    required int count,
    required Color baseColor,
    required ColorScheme scheme,
    required bool isDark,
    double cubeSize = 54,
    double pixelRatio = 2.0,
    TextStyle? labelStyleOverride,
    List<ClusterCategoryBadge> categories = const <ClusterCategoryBadge>[],
  }) async {
    final label = '$count';
    final categoryKey = <String>[
      MapMarkerIconIds.clusterRendererVersion,
      overview ? 'world' : 'city',
      for (final c in categories)
        '${c.shape.index}:${c.color.toARGB32()}:${c.icon.codePoint}',
    ].join('|');

    final key = _ClusterPngCacheKey(
      baseColorValue: baseColor.toARGB32(),
      label: label,
      isDark: isDark,
      shadowColorValue: scheme.shadow.toARGB32(),
      pixelRatioKey: _pixelRatioKey(pixelRatio),
      labelStyleKey: _clusterLabelStyleKey(labelStyleOverride),
      categoryKey: categoryKey,
    );

    return _cachedFuture<_ClusterPngCacheKey>(
      cache: _clusterPngCache,
      key: key,
      maxEntries: _maxClusterCacheEntries,
      render: () async {
        final colors = categories.isEmpty
            ? [baseColor]
            : [for (final category in categories.take(3)) category.color];
        if (!overview) {
          return _renderPng(
              width: MapClusterStack.cityWidth(count),
              height: 56,
              pixelRatio: pixelRatio,
              paint: (canvas, size) => MapClusterStack.paintCity(canvas, size,
                  count: count, colors: colors, dark: isDark));
        }
        return _renderPng(
            width: MapClusterStack.width(count),
            height: MapClusterStack.height(count),
            pixelRatio: pixelRatio,
            paint: (canvas, size) => MapClusterStack.paint(canvas, size,
                count: count,
                colors: colors,
                dark: isDark,
                labelStyle: labelStyleOverride));
      },
    );
  }

  static int _clusterLabelStyleKey(TextStyle? style) {
    if (style == null) return 0;
    return Object.hash(
      style.fontFamily,
      Object.hashAll(style.fontFamilyFallback ?? const <String>[]),
      style.fontSize,
      style.fontWeight?.value,
      style.fontStyle?.index,
      style.letterSpacing,
      style.height,
    );
  }

  static Future<Uint8List> _renderPng({
    required double width,
    required double height,
    required double pixelRatio,
    required void Function(Canvas canvas, Size logicalSize) paint,
    double maxPixelRatio = 4.0,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final logicalSize = Size(width, height);

    final pr = _rasterPixelRatio(pixelRatio, maxPixelRatio);
    canvas.scale(pr, pr);

    // Clear canvas to fully transparent to prevent black box artifacts.
    // Without this, uninitialized pixels may render as black on some platforms.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()
        ..color = MarkerCubePalette.clear
        ..blendMode = BlendMode.clear,
    );

    paint(canvas, logicalSize);

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (width * pr).round(),
      (height * pr).round(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) {
      // Return a minimal 1x1 transparent PNG as fallback if rendering fails.
      return Uint8List.fromList(<int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR chunk
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, // 1x1 dimensions
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, // RGBA
        0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, // IDAT chunk
        0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01,
        0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, // IEND
        0xAE, 0x42, 0x60, 0x82,
      ]);
    }
    return bytes.buffer.asUint8List();
  }

  static double _rasterPixelRatio(double pixelRatio, double maxPixelRatio) =>
      pixelRatio.isFinite
          ? pixelRatio.clamp(1.0, maxPixelRatio).toDouble()
          : 2.0;
}
