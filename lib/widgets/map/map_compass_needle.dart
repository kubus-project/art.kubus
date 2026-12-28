import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../utils/kubus_family_tokens.dart';

/// The compass as a north needle drawn in whole square cells at every bearing:
/// the north half is solid, the south half is its outline.
///
/// The squares never turn; the needle is drawn again for the bearing, so it
/// stays as sharp at 45 degrees as at 0.
class MapCompassNeedle extends StatelessWidget {
  const MapCompassNeedle({super.key, this.bearing = 0, this.size = 24});

  final double bearing;
  final double size;

  static const int cells = 12;

  /// The filled cells for [bearing], as row-major booleans.
  static List<bool> cellsFor(double bearing) {
    const half = cells / 2;
    const length = 6.0;
    const width = 3.2;
    const samples = 4;
    final angle = bearing * math.pi / 180;
    final cos = math.cos(angle);
    final sin = math.sin(angle);

    // Which half of the needle a cell mostly belongs to: 1 north, -1 south.
    int side(int column, int row) {
      if (column < 0 || column >= cells || row < 0 || row >= cells) return 0;
      var north = 0;
      var south = 0;
      for (var i = 0; i < samples; i++) {
        for (var j = 0; j < samples; j++) {
          final x = column + (i + 0.5) / samples - half;
          final y = row + (j + 0.5) / samples - half;
          // Back into the needle's own space (it is turned by -bearing).
          final dx = x * cos - y * sin;
          final dy = x * sin + y * cos;
          if (dy.abs() > length) continue;
          if (dx.abs() > width * (1 - dy.abs() / length)) continue;
          dy < 0 ? north++ : south++;
        }
      }
      if ((north + south) * 2 < samples * samples) return 0;
      return north >= south ? 1 : -1;
    }

    return <bool>[
      for (var row = 0; row < cells; row++)
        for (var column = 0; column < cells; column++)
          switch (side(column, row)) {
            1 => true,
            -1 => side(column - 1, row) == 0 ||
                side(column + 1, row) == 0 ||
                side(column, row - 1) == 0 ||
                side(column, row + 1) == 0,
            _ => false,
          }
    ];
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size),
      painter:
          _NeedlePainter(cellsFor(bearing), KubusFamilyColors.of(context).ink));
}

class _NeedlePainter extends CustomPainter {
  const _NeedlePainter(this.filled, this.color);

  final List<bool> filled;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const cells = MapCompassNeedle.cells;
    final step = size.shortestSide / cells;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    for (var i = 0; i < filled.length; i++) {
      if (!filled[i]) continue;
      canvas.drawRect(
          Rect.fromLTWH((i % cells) * step, (i ~/ cells) * step, step, step),
          paint);
    }
  }

  @override
  bool shouldRepaint(_NeedlePainter old) =>
      old.color != color || !listEquals(old.filled, filled);

  static bool listEquals(List<bool> a, List<bool> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
