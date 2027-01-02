import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';

/// The compact kind mark used beside event and exhibition names.
class KubusKindSquare extends StatelessWidget {
  const KubusKindSquare({super.key, required this.kind});

  final KubusEntityKind kind;

  /// How far under the top of its [words] a 13 px square stands, so that it is
  /// level with the middle of their first line, however large the letters.
  static double topBeside(BuildContext context, TextStyle words) => math.max(
        0,
        (MediaQuery.textScalerOf(context).scale(words.fontSize!) *
                    (words.height ?? 1) -
                KubusSpace.s13) /
            2,
      );

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusEntitySemantics.of(context, kind),
        child: const SizedBox.square(dimension: KubusSpace.s13),
      );
}

/// Words behind their 13 px square, which stands level with the first line.
/// The square carries a [color], or the colour of a [kind].
class KubusSquareLine extends StatelessWidget {
  const KubusSquareLine({
    super.key,
    this.color,
    this.kind,
    required this.style,
    required this.child,
    this.gap = KubusSpace.s8,
    this.shrink = false,
    this.squareKey,
  }) : assert((color == null) != (kind == null));

  final Color? color;
  final KubusEntityKind? kind;

  /// The style of the first line of [child].
  final TextStyle style;
  final Widget child;
  final double gap;

  /// The line is only as wide as its square and words.
  final bool shrink;
  final Key? squareKey;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: shrink ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding:
                EdgeInsets.only(top: KubusKindSquare.topBeside(context, style)),
            child: kind != null
                ? KubusKindSquare(key: squareKey, kind: kind!)
                : ColoredBox(
                    key: squareKey,
                    color: color!,
                    child: const SizedBox.square(dimension: KubusSpace.s13),
                  ),
          ),
          SizedBox(width: gap),
          shrink ? Flexible(child: child) : Expanded(child: child),
        ],
      );
}
