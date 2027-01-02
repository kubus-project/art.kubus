import 'package:flutter/material.dart';

/// The four corner brackets over a camera that looks for a code.
class KubusScanCorners extends CustomPainter {
  const KubusScanCorners(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.square;
    final inset = 13.0;
    final length = size.shortestSide * 0.14;
    final left = inset;
    final top = inset;
    final right = size.width - inset;
    final bottom = size.height - inset;
    canvas
      ..drawLine(Offset(left, top), Offset(left + length, top), paint)
      ..drawLine(Offset(left, top), Offset(left, top + length), paint)
      ..drawLine(Offset(right, top), Offset(right - length, top), paint)
      ..drawLine(Offset(right, top), Offset(right, top + length), paint)
      ..drawLine(Offset(left, bottom), Offset(left + length, bottom), paint)
      ..drawLine(Offset(left, bottom), Offset(left, bottom - length), paint)
      ..drawLine(Offset(right, bottom), Offset(right - length, bottom), paint)
      ..drawLine(Offset(right, bottom), Offset(right, bottom - length), paint);
  }

  @override
  bool shouldRepaint(KubusScanCorners oldDelegate) =>
      oldDelegate.color != color;
}
