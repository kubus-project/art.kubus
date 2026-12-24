import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../models/art_marker.dart';
import '../../utils/family_picture_variant.dart';
import '../map_marker_style_config.dart';
import 'marker_photo_planes.g.dart';
import '../../models/marker_vocabulary.g.dart';

/// The same shape key is used by pre-registration, late markers and covers.
class MarkerModel {
  const MarkerModel._(this.key);
  final String key;
  bool get hasPhotoPlane => markerPhotoPlanes.contains(key);
  String image({
    required bool selected,
    bool cover = false,
    double zoom = 0,
  }) {
    if (!cover && zoom >= MapMarkerStyleConfig.streetImageMinZoom) {
      return '$key-street${selected ? "-selected" : ""}';
    }
    return '$key-${selected ? "selected" : cover && hasPhotoPlane ? "close" : "mid"}';
  }

  static const _variants = {'institution', 'artsCentre', 'painting', 'mosaic'};
  static final _spaces = RegExp(r'[^a-z0-9]+');
  static String _normal(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
      .replaceAll('š', 's')
      .replaceAll('č', 'c')
      .replaceAll('ž', 'z')
      .replaceAll(_spaces, ' ')
      .trim();

  static String? _medium(Iterable<String> values) {
    final hits = values
        .map((value) => markerWorkKinds[_normal(value)])
        .whereType<String>()
        .toSet();
    if (hits.isEmpty) return null;
    return hits.length == 1 ? hits.single : '';
  }

  static String _kind(ArtMarker marker) {
    final meta = marker.metadata;
    if (marker.type == ArtMarkerType.institution) {
      String? venue(String value) {
        final normalized = _normal(value);
        return switch (normalized) {
          'art gallery' => 'gallery',
          'artscentre' || 'arts center' => 'artsCentre',
          _ => markerVenueKinds[normalized],
        };
      }

      final exact = meta?['institutionKind'] ??
          meta?['institution_kind'] ??
          meta?['kind'];
      if (exact is String && exact.trim().isNotEmpty) {
        return venue(exact) ?? 'institution';
      }
      return venue(marker.subjectCategory ?? '') ??
          venue(marker.category) ??
          'institution';
    }
    if (marker.type != ArtMarkerType.artwork &&
        marker.type != ArtMarkerType.streetArt) {
      return marker.type.name;
    }
    final source = meta?['sourceCategory'] ?? meta?['source_category'];
    final medium = _medium([marker.subjectCategory ?? '']) ??
        _medium([if (source is String) source]) ??
        _medium([marker.category]) ??
        _medium(marker.tags);
    if (medium == null &&
        source is String &&
        const {'street art', 'streetart'}.contains(_normal(source))) {
      return ArtMarkerType.streetArt.name;
    }
    if (medium == null &&
        [
          marker.subjectCategory,
          if (source is String) source,
          marker.category,
          ...marker.tags,
        ].any(ArtMarker.isGenericPublicArt)) {
      return ArtMarkerType.artwork.name;
    }
    return medium == null || medium.isEmpty ? marker.type.name : medium;
  }

  static MarkerModel forMarker(ArtMarker marker) {
    final metadata = marker.metadata;
    final correction = marker.publicWorkMedium;
    final kind = correction == null || correction == 'public_art'
        ? _kind(marker)
        : correction;
    final family = switch (correction) {
      'mural' => 'streetArt',
      'sculpture' || 'painting' => 'artwork',
      _ => kind == 'artwork' || kind == 'streetArt' ? kind : marker.type.name,
    };
    final stem = kind != family &&
            (marker.type == ArtMarkerType.artwork ||
                marker.type == ArtMarkerType.streetArt)
        ? '$family-$kind'
        : kind;
    if (!_variants.contains(kind)) return MarkerModel._('$stem-1');
    final explicit = metadata?['markerVariant'] ?? metadata?['marker_variant'];
    for (var i = 1; i <= 3; i++) {
      if (explicit == '$kind-$i' || explicit == '$stem-$i') {
        return MarkerModel._('$stem-$i');
      }
    }
    final id = [marker.artworkId, marker.subjectId, marker.id]
        .whereType<String>()
        .firstWhere((s) => s.isNotEmpty, orElse: () => marker.id);
    return MarkerModel._('$stem-${familyPictureVariant(id)}');
  }

  /// Join only the public work's typed fields. The order of these tiers is
  /// significant. A title, biography or photo never decides a map model.
  static ArtMarker withWorkFields(
      ArtMarker marker, String category, List<String> tags) {
    if (marker.type != ArtMarkerType.artwork &&
        marker.type != ArtMarkerType.streetArt) {
      return marker;
    }
    if (_medium([marker.subjectCategory ?? '']) != null) return marker;
    if (_medium([category]) != null) return marker.copyWith(category: category);
    if (ArtMarker.isGenericPublicArt(category) &&
        _medium([marker.category]) == null) {
      return marker.copyWith(category: category, tags: tags);
    }
    if (_medium([marker.category]) != null || _medium(tags) == null) {
      return marker;
    }
    return marker.copyWith(tags: tags);
  }
}

/// One decoded sheet per theme instead of hundreds of per-pin asset requests.
class MarkerModelSheet {
  MarkerModelSheet._(this._sheet, this._entries, this._dark);
  final ui.Image _sheet;
  final Map<String, dynamic> _entries;
  final bool _dark;
  static final _loaded = <bool, Future<MarkerModelSheet>>{};
  static final _ready = <bool, MarkerModelSheet>{};

  /// Returns a sheet already decoded for map presentation, without starting
  /// late asset work for a decorative arrival.
  static MarkerModelSheet? cached(bool dark) => _ready[dark];

  static final _largeEntries = <bool, Future<Map<String, dynamic>>>{};

  static Future<Map<String, dynamic>> _loadLargeEntries(bool dark) =>
      _largeEntries.putIfAbsent(dark, () async {
        final path = 'assets/map_models/large/${dark ? 'dark' : 'light'}';
        return jsonDecode(await rootBundle.loadString('$path/manifest.json'))
            as Map<String, dynamic>;
      });

  static Future<ui.Image> loadLargeImage(bool dark, String key) async {
    final path = 'assets/map_models/large/${dark ? 'dark' : 'light'}/$key.png';
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  static Future<MarkerModelSheet> load(bool dark) =>
      _loaded.putIfAbsent(dark, () async {
        final path = 'assets/map_models/${dark ? 'dark' : 'light'}';
        final data = await rootBundle.load('$path.png');
        final entries = jsonDecode(await rootBundle.loadString('$path.json'))
            as Map<String, dynamic>;
        final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        try {
          final sheet = MarkerModelSheet._(
              (await codec.getNextFrame()).image, entries, dark);
          _ready[dark] = sheet;
          return sheet;
        } finally {
          codec.dispose();
        }
      });

  Widget drawing(String key) => CustomPaint(
        size: const Size.square(56),
        painter: _MarkerModelPainter(this, key),
      );

  Future<Map<String, dynamic>> largeEntry(String key) async =>
      (await _loadLargeEntries(_dark))[key] as Map<String, dynamic>;

  void paint(
    ui.Canvas canvas,
    String key, {
    ui.Image? cover,
    ui.Image? largeImage,
    Map<String, dynamic>? largeEntry,
  }) {
    final item = largeEntry ?? (_entries[key] as Map<String, dynamic>);
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;
    if (largeImage != null) {
      canvas.drawImageRect(
        largeImage,
        ui.Rect.fromLTWH(
            0, 0, largeImage.width.toDouble(), largeImage.height.toDouble()),
        const ui.Rect.fromLTWH(0, 0, 56, 56),
        paint,
      );
    } else {
      final source = ui.Rect.fromLTWH((item['x'] as num).toDouble(),
          (item['y'] as num).toDouble(), 168, 168);
      canvas.drawImageRect(
          _sheet, source, const ui.Rect.fromLTWH(0, 0, 56, 56), paint);
    }
    final plane = item['plane'];
    if (cover == null || plane is! List) return;
    final m = plane.cast<num>().map((e) => e.toDouble()).toList();
    final w = math.sqrt(m[0] * m[0] + m[1] * m[1]),
        h = math.sqrt(m[2] * m[2] + m[3] * m[3]);
    final scale = math.min(cover.width / w, cover.height / h);
    final crop = ui.Rect.fromCenter(
        center: ui.Offset(cover.width / 2, cover.height / 2),
        width: w * scale,
        height: h * scale);
    canvas.save();
    canvas.transform(Float64List.fromList(
        [m[0], m[1], 0, 0, m[2], m[3], 0, 0, 0, 0, 1, 0, m[4], m[5], 0, 1]));
    canvas.drawImageRect(
        cover, crop, const ui.Rect.fromLTWH(0, 0, 1, 1), paint);
    canvas.restore();
  }
}

class _MarkerModelPainter extends CustomPainter {
  const _MarkerModelPainter(this.sheet, this.key);

  final MarkerModelSheet sheet;
  final String key;

  @override
  void paint(ui.Canvas canvas, Size size) => sheet.paint(canvas, key);

  @override
  bool shouldRepaint(_MarkerModelPainter oldDelegate) =>
      !identical(sheet, oldDelegate.sheet) || key != oldDelegate.key;
}
