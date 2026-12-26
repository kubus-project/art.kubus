import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

part 'portrait_palette.g.dart';

/// Local, decorative fallback only. Never used as uploaded or account media.
class DefaultPortrait extends StatefulWidget {
  const DefaultPortrait({
    super.key,
    required this.subjectId,
    required this.isInstitution,
    required this.size,
    this.margin,
  });

  final String subjectId;
  final bool isInstitution;
  final double size;

  /// Desired clear edge around the drawing, in its 44 by 44 source units.
  /// Null keeps the original un-cropped drawing used by existing portraits.
  final double? margin;

  @override
  State<DefaultPortrait> createState() => _DefaultPortraitState();
}

class _DefaultPortraitState extends State<DefaultPortrait> {
  // A list rebuild or size change does not change the geometry. Keep only the
  // mounted tile's drawing, and release it with that tile.
  (String, bool, Brightness)? _last;
  late String _svg;

  @override
  Widget build(BuildContext context) {
    final mode = Theme.of(context).brightness;
    final key = (widget.subjectId, widget.isInstitution, mode);
    if (_last != key) {
      _svg = portraitSvg(widget.subjectId,
          isInstitution: widget.isInstitution, brightness: mode);
      _last = key;
    }
    final picture = SvgPicture.string(
      _svg,
      width: widget.size,
      height: widget.size,
      excludeFromSemantics: true,
    );
    final margin = widget.margin;
    if (margin == null) return picture;

    // The person's squares and place's cubes span source units 7 through 40.
    // Move and scale that 33-unit area into the requested 44-unit window.
    final scale = (44 - 2 * margin) / 33;
    final offset = (margin - 7 * scale) * widget.size / 44;
    return ClipRect(
      child: SizedBox.square(
        dimension: widget.size,
        child: Transform.translate(
          offset: Offset(offset, offset),
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.topLeft,
            child: picture,
          ),
        ),
      ),
    );
  }
}

typedef _Palette = ({
  String paper,
  String ink,
  String stop,
  List<String> faces,
  List<String> accents,
});

/// Native counterpart of tool/portraits/avatar.cjs. Tests compare complete
/// SVG digests so different surfaces agree on geometry, hue and projections.
@visibleForTesting
String portraitSvg(String subjectId,
    {required bool isInstitution, required Brightness brightness}) {
  final kind = isInstitution ? 'place' : 'person';
  final bytes = sha256.convert(utf8.encode('$kind:$subjectId')).bytes;
  var bit = 0;
  // The reference draws each byte least-significant bit first.
  int take(int count) {
    var value = 0;
    while (count-- > 0) {
      value = (value << 1) | ((bytes[bit >> 3] >> (bit % 8)) & 1);
      bit++;
    }
    return value;
  }

  final dark = brightness == Brightness.dark;
  final theme = dark ? _dark : _light;
  final accent = theme.accents[take(3) % 6];
  final drawing = isInstitution
      ? _place(take, theme, accent, dark)
      : _person(take, theme, accent);
  return '<svg xmlns="http://www.w3.org/2000/svg" width="44" height="44" viewBox="0 0 44 44">'
      '<rect width="44" height="44" fill="${theme.paper}"/>$drawing</svg>\n';
}

String _person(int Function(int) take, _Palette theme, String accent) {
  // A cell in the left half represents itself and its reflection.
  final cells = <int>{};
  final marked = <int>[];
  void fill(int cell) {
    cells.add(cell);
    cells.add(cell + 4 - 2 * (cell % 5));
  }

  for (var y = 0; y < 5; y++) {
    for (var x = 0; x < 3; x++) {
      if (take(x == 2 ? 2 : 1) == 0) continue;
      final cell = y * 5 + x;
      if (take(3) == 0) marked.add(cell);
      fill(cell);
    }
  }
  for (final cell in const [20, 0, 11, 21, 1, 15, 5, 6, 16, 10]) {
    if (cells.length >= 10) break;
    fill(cell);
  }
  final ordered = cells.toList()..sort();
  final available =
      marked.isEmpty ? ordered.where((i) => i % 5 <= 2).toList() : marked;
  final selected = available[take(16) % available.length];
  final mirror = selected + 4 - 2 * (selected % 5);
  final svg = StringBuffer();
  for (final cell in ordered) {
    final color = cell == selected || cell == mirror ? accent : theme.ink;
    svg.write(
        '<rect x="${7 + 6 * (cell % 5)}" y="${7 + 6 * (cell ~/ 5)}" width="5" height="5" fill="$color"/>');
  }
  svg.write('<rect x="37" y="37" width="3" height="3" fill="${theme.stop}"/>');
  return svg.toString();
}

typedef _Point = (int, int);
typedef _Triangle = ({List<_Point> points, int side, int roof});

String _place(
    int Function(int) take, _Palette theme, String accent, bool dark) {
  const levels = [0, 1, 1, 2, 2, 3, 1, 2];
  final heights = List.generate(9, (_) => levels[take(3)]);
  heights[4] = math.max(2, heights[4]);
  if (heights.reduce((a, b) => a + b) < 7) heights[6] = heights[2] = 2;
  final preferred = List.generate(2, (_) => take(2) % 3 + 3 * (take(2) % 3));

  // Paint from back to front on the integer lattice. Equal centroids mean
  // the nearer triangle occludes the farther one completely.
  const ring = [(0, -2), (1, -1), (1, 1), (0, 2), (-1, 1), (-1, -1)];
  const faces = [0, 2, 2, 1, 1, 0];
  final visible = <_Point, _Triangle>{};
  for (var cube = 0; cube < 9; cube++) {
    final x = cube % 3, y = cube ~/ 3;
    for (var z = 0; z < heights[cube]; z++) {
      final u = x - y, v = x + y - 2 * z;
      final vertices = [for (final (a, b) in ring) (u + a, v + b)];
      for (var i = 0; i < 6; i++) {
        final a = vertices[i], b = vertices[(i + 1) % 6];
        visible[(u + a.$1 + b.$1, v + a.$2 + b.$2)] = (
          points: [(u, v), a, b],
          side: faces[i],
          roof: z == heights[cube] - 1 ? cube : -1,
        );
      }
    }
  }
  final triangles = visible.values;
  final choices = <int>[];
  for (var i = 0; i < 9; i++) {
    final count = [0, 0, 0];
    for (final triangle in triangles) {
      if (triangle.roof == i) count[triangle.side]++;
    }
    if (count[0] == 2 && (count[1] == 2 || count[2] == 2)) choices.add(i);
  }
  final marked = preferred.firstWhere(choices.contains,
      orElse: () => choices[take(16) % choices.length]);
  final points = triangles.expand((triangle) => triangle.points);
  final xs = points.map((p) => p.$1), ys = points.map((p) => p.$2);
  final x0 = xs.reduce(math.min), x1 = xs.reduce(math.max);
  final y0 = ys.reduce(math.min), y1 = ys.reduce(math.max);
  final edge = math.min(7.48,
      math.min(29 / ((x1 - x0) * math.sqrt(3) / 2), 29 / ((y1 - y0) / 2)));
  String decimal(double v) => num.parse(v.toStringAsFixed(4))
      .toString()
      .replaceFirst(RegExp(r'\.0$'), '');
  final projected = <_Point, String>{};
  String project(_Point p) => projected.putIfAbsent(p, () {
        final x = 22 + (p.$1 - (x0 + x1) / 2) * edge * math.sqrt(3) / 2;
        final y = 22 + (p.$2 - (y0 + y1) / 2) * edge / 2;
        return '${decimal(x)},${decimal(y)}';
      });
  final paths = List.generate(6, (_) => StringBuffer());
  for (final triangle in triangles) {
    final index = triangle.side + (triangle.roof == marked ? 3 : 0);
    paths[index].write('M${triangle.points.map(project).join('L')}Z');
  }
  String shade(double ratio) {
    final channels = [1, 3, 5].map((i) {
      final channel = int.parse(accent.substring(i, i + 2), radix: 16);
      return (channel * ratio).round().toRadixString(16).padLeft(2, '0');
    });
    return '#${channels.join()}';
  }

  final colors = [
    ...theme.faces,
    accent,
    shade(dark ? .8 : .72),
    shade(dark ? .64 : .5)
  ];
  // A continuous silhouette seals the seams between antialiased planes.
  final svg =
      StringBuffer('<path fill="${theme.faces[1]}" d="${paths.join()}"/>');
  for (var i = 0; i < paths.length; i++) {
    if (i != 1 && paths[i].isNotEmpty) {
      svg.write('<path fill="${colors[i]}" d="${paths[i]}"/>');
    }
  }
  return svg.toString();
}
