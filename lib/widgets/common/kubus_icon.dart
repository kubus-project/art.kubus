import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_glyph.dart';

export 'kubus_glyph.dart';

/// One icon of the family set.
///
/// The squares land on whole device pixels, so the drawing stays crisp at every
/// size the boards use: 16, 20, 24, 32 and 40.
class KubusIcon extends StatelessWidget {
  const KubusIcon(
    this.glyph, {
    super.key,
    this.size,
    this.color,
    this.quarterTurns = 0,
    this.semanticLabel,
  });

  /// Full arrows share the back drawing. Chevrons are for disclosure.
  const KubusIcon.arrow(
    AxisDirection direction, {
    super.key,
  })  : glyph = KubusGlyph.back,
        size = null,
        color = null,
        semanticLabel = null,
        quarterTurns = direction == AxisDirection.left
            ? 0
            : direction == AxisDirection.up
                ? 1
                : direction == AxisDirection.right
                    ? 2
                    : 3;

  final KubusGlyph glyph;

  /// Defaults to the surrounding [IconTheme], else 24.
  final double? size;

  /// Defaults to the colour the surrounding control sets, else the ink colour.
  final Color? color;

  /// Clockwise quarter turns. The chevron is drawn pointing down: 3 turns make
  /// the one that opens a row, 1 goes back and 2 closes.
  final int quarterTurns;

  /// Names the icon for a screen reader. Leave it out when the control or the
  /// text beside the icon already says it.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 24;
    // Flutter's theme always names an icon colour, which is not the family ink.
    final fromControl =
        theme.color == Theme.of(context).iconTheme.color ? null : theme.color;
    Widget icon = CustomPaint(
      size: Size.square(side),
      painter: KubusGlyphPainter(
        glyph: glyph,
        color: color ?? fromControl ?? KubusFamilyColors.of(context).ink,
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      ),
    );
    if (quarterTurns % 4 != 0) {
      icon = RotatedBox(quarterTurns: quarterTurns, child: icon);
    }
    // A field or a control may hand the icon a larger box: the drawing keeps
    // its own size in the middle of it, as Flutter's own icons do.
    icon = SizedBox.square(dimension: side, child: Center(child: icon));
    return semanticLabel == null
        ? ExcludeSemantics(child: icon)
        : Semantics(image: true, label: semanticLabel, child: icon);
  }
}

/// Paints a [KubusGlyph], its squares centred on the canvas.
class KubusGlyphPainter extends CustomPainter {
  const KubusGlyphPainter({
    required this.glyph,
    required this.color,
    this.pixelRatio,
  });

  final KubusGlyph glyph;
  final Color color;

  /// Device pixels per logical pixel, to put every edge on a whole pixel. Null
  /// on a slanted face, where no edge can be on one and edges are smoothed.
  final double? pixelRatio;

  /// The offset of grid line [index] from the edge, in logical pixels.
  double edge(int index, double side) {
    final exact = index * side / glyph.cells;
    final ratio = pixelRatio;
    return ratio == null ? exact : (exact * ratio).round() / ratio;
  }

  /// How far the drawing moves so that its squares, not its grid, are centred.
  /// Most drawings stand at the top of the grid with empty rows under them.
  Offset inkShift(Size size) {
    final ink = glyph.ink;
    double shift(int first, int last, double side) {
      final exact = (side - edge(first, side) - edge(last + 1, side)) / 2;
      final ratio = pixelRatio;
      return ratio == null ? exact : (exact * ratio).round() / ratio;
    }

    return Offset(
      shift(ink.left, ink.right, size.width),
      shift(ink.top, ink.bottom, size.height),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cells = glyph.cells;
    final path = Path();
    for (var row = 0; row < cells; row++) {
      for (var column = 0; column < cells; column++) {
        if (!glyph.isSquare(column, row)) continue;
        final start = column;
        while (column + 1 < cells && glyph.isSquare(column + 1, row)) {
          column++;
        }
        path.addRect(Rect.fromLTRB(
          edge(start, size.width),
          edge(row, size.height),
          edge(column + 1, size.width),
          edge(row + 1, size.height),
        ));
      }
    }
    canvas.drawPath(
      path.shift(inkShift(size)),
      Paint()
        ..color = color
        ..isAntiAlias = pixelRatio == null,
    );
  }

  @override
  bool shouldRepaint(KubusGlyphPainter old) =>
      old.glyph != glyph || old.color != color || old.pixelRatio != pixelRatio;
}
