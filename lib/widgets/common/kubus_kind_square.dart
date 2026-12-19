import 'package:flutter/material.dart';

import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';

/// The compact kind mark used beside event and exhibition names.
class KubusKindSquare extends StatelessWidget {
  const KubusKindSquare({super.key, required this.kind});

  final KubusEntityKind kind;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusEntitySemantics.of(context, kind),
        child: const SizedBox.square(dimension: KubusSpace.s13),
      );
}
