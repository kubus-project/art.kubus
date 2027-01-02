import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'map_marker_style_config.dart';

import 'package:flutter/material.dart';

import '../models/art_marker.dart';
import '../utils/app_color_utils.dart';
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

@immutable
class _ClusterPngCacheKey {
  const _ClusterPngCacheKey({
    required this.baseColorValue,
    required this.label,
    required this.isDark,
    required this.shadowColorValue,
    required this.pixelRatioKey,
    required this.categoryKey,
  });

  final int baseColorValue;
  final String label;
  final bool isDark;
  final int shadowColorValue;
  final int pixelRatioKey;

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
            other.categoryKey == categoryKey);
  }

  @override
  int get hashCode => Object.hash(
        baseColorValue,
        label,
        isDark,
        shadowColorValue,
        pixelRatioKey,
        categoryKey,
      );
}

/// Renders the map's marker and cluster images into PNG bytes for MapLibre
/// symbol icons.
///
/// This keeps marker rendering native (no Flutter widget markers on top of the
/// map).
///
/// For real-time camera-relative markers, use [RotatableCubeMarker] instead.
class ArtMarkerCubeIconRenderer {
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

  static const int _maxClusterCacheEntries = 180;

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

  /// The subject colour with its HSL lightness moved by [delta].
  static Color _shiftLightness(Color color, double delta) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness + delta).clamp(0.0, 1.0).toDouble())
        .toColor();
  }

  /// Renders one marker of the model sheet, with its programme flags and
  /// promotion star.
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

  static Future<Uint8List> renderClusterPng({
    bool overview = false,
    required int count,
    required Color baseColor,
    required ColorScheme scheme,
    required bool isDark,
    double pixelRatio = 2.0,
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
                count: count, colors: colors, dark: isDark));
      },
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
