import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';

/// The work as a cube: its picture lies in the plane of the right face, once,
/// whole and unbent, over the family's offset block.
class FoundWorkCube extends StatelessWidget {
  const FoundWorkCube({super.key, required this.edge, required this.picture});

  /// The length of one edge of the cube.
  final double edge;

  /// Fills a square of [edge]; it is laid into the right face.
  final Widget picture;

  static const double _block = 8;
  static final double _cos = math.cos(math.pi / 6);

  static Size sizeFor(double edge) => Size(2 * _cos * edge, 2 * edge);

  @override
  Widget build(BuildContext context) {
    final size = sizeFor(edge);
    final colors = KubusFamilyColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: SizedBox(
        width: size.width + _block,
        height: size.height + _block,
        child: CustomPaint(
          painter: _Faces(
            edge: edge,
            block: colors.offset,
            top: dark
                ? KubusProductPalette.offsetBlockLight
                : KubusProductPalette.cubeTopLight,
            left: dark ? KubusProductPalette.cubeSideDark : colors.secondary,
          ),
          foregroundPainter: _Outline(edge: edge, ink: colors.ink),
          child: Align(
            alignment: Alignment.topLeft,
            child: Transform(
              // The square's x runs up the face at 30 degrees, its y down.
              transform: Matrix4(_cos, -0.5, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0,
                  size.width / 2, edge, 0, 1),
              child: SizedBox.square(
                dimension: edge,
                child: ClipRect(child: picture),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Path _polygon(List<Offset> points) => Path()..addPolygon(points, true);

class _Faces extends CustomPainter {
  const _Faces({
    required this.edge,
    required this.block,
    required this.top,
    required this.left,
  });

  final double edge;
  final Color block, top, left;

  @override
  void paint(Canvas canvas, Size size) {
    final e = edge;
    final w = FoundWorkCube.sizeFor(e).width;
    const s = FoundWorkCube._block;
    canvas.drawPath(
      _polygon([
        Offset(s, e / 2 + s),
        Offset(w / 2 + s, s),
        Offset(w + s, e / 2 + s),
        Offset(w + s, 1.5 * e + s),
        Offset(w / 2 + s, 2 * e + s),
        Offset(s, 1.5 * e + s),
      ]),
      Paint()..color = block,
    );
    canvas.drawPath(
      _polygon([
        Offset(0, e / 2),
        Offset(w / 2, 0),
        Offset(w, e / 2),
        Offset(w / 2, e)
      ]),
      Paint()..color = top,
    );
    canvas.drawPath(
      _polygon([
        Offset(0, e / 2),
        Offset(w / 2, e),
        Offset(w / 2, 2 * e),
        Offset(0, 1.5 * e),
      ]),
      Paint()..color = left,
    );
  }

  @override
  bool shouldRepaint(_Faces old) =>
      old.edge != edge ||
      old.block != block ||
      old.top != top ||
      old.left != left;
}

class _Outline extends CustomPainter {
  const _Outline({required this.edge, required this.ink});

  final double edge;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = FoundWorkCube.sizeFor(edge).width;
    canvas.drawPath(
      _polygon([
        Offset(w / 2, edge),
        Offset(w, edge / 2),
        Offset(w, 1.5 * edge),
        Offset(w / 2, 2 * edge),
      ]),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Outline old) => old.edge != edge || old.ink != ink;
}
