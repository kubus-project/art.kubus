import 'package:flutter/widgets.dart';

/// The size [words] take in [style] at the reader's text size, for a layout
/// that has to know before it is built whether two things fit beside each
/// other.
Size kubusTextSize(
  BuildContext context,
  String words,
  TextStyle style, {
  double maxWidth = double.infinity,
}) {
  final painter = TextPainter(
    text: TextSpan(text: words, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: maxWidth);
  final size = Size(painter.width.ceilToDouble(), painter.height);
  painter.dispose();
  return size;
}
