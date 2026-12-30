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
