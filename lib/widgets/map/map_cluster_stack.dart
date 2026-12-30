import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';

/// Ranked square counts in the city, height-coded stacks at world scale.
/// [colors] is ranked by frequency. A stack is anchored at its bottom centre.
abstract final class MapClusterStack {
  static double cityWidth(int count) =>
      math.max(56, count.toString().length * 14.0 + 26);

  /// The square with the count inside that width; it is [cityFaceHeight] high.
  static double cityFaceWidth(int count) => math.max(32, cityWidth(count) - 26);
  static const double cityFaceHeight = 32;

  /// How far right of the anchor the count stands: its colours show beneath it,
  /// to the lower left.
  static double cityFaceShift(int kinds) => 3.0 * math.min(3, kinds);

  static void paintCity(
    Canvas canvas,
    Size size, {
    required int count,
    required List<Color> colors,
    required bool dark,
  }) {
    final theme = dark ? KubusFamilyColors.dark : KubusFamilyColors.light;
    final paper =
        dark ? KubusFamilyColors.light.ink : KubusFamilyColors.dark.ink;
    final layers = colors.take(3).toList();
    final width = cityFaceWidth(count);
    final face = Rect.fromLTWH(
        (size.width - width) / 2 + cityFaceShift(layers.length),
        3,
        width,
        cityFaceHeight);
    final paint = Paint();
    void tile(Rect rect, Color color) {
      canvas.drawRect(rect.inflate(1.5), paint..color = paper);
      canvas.drawRect(rect, paint..color = color);
    }

    for (var i = layers.length - 1; i >= 0; i--) {
      final step = (i + 1) * 6.0;
      tile(face.translate(-step, step), layers[i]);
    }
    tile(face, theme.ink);
    final text = TextPainter(
        text: TextSpan(
            text: '$count',
            style: KubusTypography.content(
                fontSize: 21,
                height: 1,
                fontWeight: FontWeight.w800,
                color: paper)),
        textDirection: TextDirection.ltr)
      ..layout();
    text.paint(canvas, face.center - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }

  static int levels(int count) => switch (count) {
        < 12 => 3,
        < 30 => 4,
        < 46 => 5,
        < 90 => 6,
        < 200 => 8,
        _ => 10
      };
  static double _edge(int count) =>
      (26 + math.max(0, math.sqrt(count) - 4) * 1.5).clamp(26, 44).toDouble();
  static double width(int count) =>
      math.max(_edge(count) + 3, count.toString().length * 11.0 + 4);
  static double height(int count) =>
      _edge(count) * (.57735 + .285 * levels(count)) + 3;

  static void paint(Canvas canvas, Size size,
      {required int count,
      required List<Color> colors,
      required bool dark,
      TextStyle? labelStyle}) {
    final family = dark ? KubusFamilyColors.dark : KubusFamilyColors.light;
    final x = size.width / 2,
        edge = _edge(count),
        half = edge / 2,
        dy = edge * .288675,
        step = edge * .285;
    final paint = Paint();
    void face(Color color, List<Offset> corners) {
      canvas.drawPath(Path()..addPolygon(corners, true), paint..color = color);
    }

    for (int level = levels(count) - 1; level >= 0; level--) {
      final y = dy + level * step;
      final color =
          level < 3 && level < colors.length ? colors[level] : family.offset;
      final left = Offset(x - half, y),
          front = Offset(x, y + dy),
          right = Offset(x + half, y),
          back = Offset(x, y - dy);
      final down = Offset(0, step);
      face(color, [left, front, front + down, left + down]);
      face(Color.lerp(color, KubusFamilyColors.light.ink, .22)!,
          [front, right, right + down, front + down]);
      face(Color.lerp(color, KubusFamilyColors.dark.ink, .38)!,
          [left, back, right, front]);
    }
    final style = labelStyle ??
        KubusTypography.content(
            fontSize: 19,
            height: 1,
            fontWeight: FontWeight.w800,
            color: KubusFamilyColors.light.ink);
    final text = TextPainter(
        text: TextSpan(text: '$count', style: style),
        textDirection: TextDirection.ltr)
      ..layout();
    text.paint(
        canvas, Offset(x - text.width / 2, math.max(0, dy - text.height / 2)));
    text.dispose();
  }
}
