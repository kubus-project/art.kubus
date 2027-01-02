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

/// The width of [text] set in one line, not rounded.
double kubusLineWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
