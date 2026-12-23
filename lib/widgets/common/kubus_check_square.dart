import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_icon.dart';

/// The settings square: 24 px, filled with a tick when on, a frame when off.
/// A drawing only; the row around it speaks the state and takes the press.
class KubusCheckSquare extends StatelessWidget {
  const KubusCheckSquare({super.key, required this.value, this.enabled = true});

  final bool value;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    // Off duty it is pale, on or off.
    final tone = !enabled
        ? colors.secondary.withValues(alpha: 0.38)
        : value
            ? colors.active
            : colors.secondary;
    return SizedBox.square(
        key: const Key('settings_square'),
        dimension: 24,
        child: ColoredBox(
            color: tone,
            child: Padding(
                padding: const EdgeInsets.all(2),
                child: value
                    ? KubusIcon(KubusGlyph.check,
                        size: 20, color: colors.ground)
                    : ColoredBox(color: colors.ground))));
  }
}
