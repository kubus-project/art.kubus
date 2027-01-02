import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';

/// Strokes [path] in dashes of [dash] with [gap] between them.
void drawDashed(
    Canvas canvas, Path path, Paint paint, double dash, double gap) {
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += dash + gap) {
      canvas.drawPath(
          metric.extractPath(at, math.min(at + dash, metric.length)), paint);
    }
  }
}

/// A dashed rectangle round the edge, [inset] inside it. The dashes run round
/// it in one go, or with [bySide] start again at the left or top of each side.
class KubusDashedOutline extends CustomPainter {
  const KubusDashedOutline(
    this.color, {
    this.dash = 6,
    this.gap = 4,
    this.inset = 0,
    this.bySide = false,
  });

  final Color color;
  final double dash;
  final double gap;
  final double inset;
  final bool bySide;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = KubusBorders.outlineWidth;
    final rect = (Offset.zero & size).deflate(inset);
    final path = Path();
    if (bySide) {
      for (final (from, to) in [
        (rect.topLeft, rect.topRight),
        (rect.bottomLeft, rect.bottomRight),
        (rect.topLeft, rect.bottomLeft),
        (rect.topRight, rect.bottomRight),
      ]) {
        path
          ..moveTo(from.dx, from.dy)
          ..lineTo(to.dx, to.dy);
      }
    } else {
      path.addRect(rect);
    }
    drawDashed(canvas, path, paint, dash, gap);
  }

  @override
  bool shouldRepaint(KubusDashedOutline old) =>
      old.color != color ||
      old.dash != dash ||
      old.gap != gap ||
      old.inset != inset ||
      old.bySide != bySide;
}
