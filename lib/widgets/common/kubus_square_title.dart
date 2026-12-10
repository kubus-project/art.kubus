import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A measured, rising family title with a member-coloured square stop.
///
/// The reserved box contains the ramp's full drop, so content below it never
/// moves into the title when the title is painted on the diagonal.
class KubusSquareTitle extends StatelessWidget {
  const KubusSquareTitle({
    super.key,
    required this.title,
    required this.stopColor,
    this.fontSize = 96,
    this.maxWidth = 300,
    this.fallbackStyle,
  });

  final String title;
  final Color stopColor;
  final double fontSize;
  final double maxWidth;
  final TextStyle? fallbackStyle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    TextStyle styleFor(double size) => TextStyle(
          fontFamily: 'kubus squares',
          fontSize: size,
          height: 1.08,
          color: scheme.onSurface,
        );
    TextSpan textFor(TextStyle style) => TextSpan(
          style: style,
          children: [
            TextSpan(text: title),
            TextSpan(text: '.', style: TextStyle(color: stopColor)),
          ],
        );
    TextPainter measure(TextStyle style) => TextPainter(
          text: textFor(style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();

    var resolvedFontSize = fontSize;
    var baseStyle = styleFor(resolvedFontSize);
    var painter = measure(baseStyle);
    if (painter.width > maxWidth && resolvedFontSize > 77) {
      resolvedFontSize = 76.9;
      baseStyle = styleFor(resolvedFontSize);
      painter = measure(baseStyle);
    }
    if (painter.width > maxWidth) {
      return Semantics(
        header: true,
        label: '$title.',
        child: ExcludeSemantics(
          child: Text(
            '$title.',
            maxLines: 2,
            overflow: TextOverflow.visible,
            style: fallbackStyle ??
                TextStyle(
                  fontFamily: 'Sofia Sans',
                  fontSize: 34,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
          ),
        ),
      );
    }

    final text = textFor(baseStyle);
    const angle = math.pi / 6;
    final drop = math.max(0.0, (painter.width - 42) * math.tan(angle));
    final lineHeight = painter.height;
    return Semantics(
      header: true,
      label: '$title.',
      child: ExcludeSemantics(
        child: SizedBox(
          key: const ValueKey<String>('kubus_square_title_reservation'),
          width: painter.width,
          height: drop + lineHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: drop,
                child: Transform(
                  alignment: Alignment.topLeft,
                  transform: Matrix4.skewY(-angle),
                  child: Text.rich(
                    text,
                    maxLines: 1,
                    softWrap: false,
                    style: baseStyle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
