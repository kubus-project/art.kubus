import 'package:flutter/material.dart';

import '../common/kubus_icon.dart';
import '../common/kubus_sheet.dart';

/// A token in a list of choices: the chosen one carries the family's check.
class KubusTokenChoiceRow extends StatelessWidget {
  const KubusTokenChoiceRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        child: Row(
          children: <Widget>[
            Expanded(child: KubusOptionRow(label: label, onTap: onTap)),
            if (selected) const KubusIcon(KubusGlyph.check),
          ],
        ),
      );
}
