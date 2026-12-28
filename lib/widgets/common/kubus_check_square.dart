import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_icon.dart';
import 'kubus_pressable.dart';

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

/// A whole-row on/off control. The row speaks once, including its checked
/// state; the square remains a drawing inside that control.
class KubusCheckRow extends StatelessWidget {
  const KubusCheckRow({
    super.key,
    required this.label,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.leading,
    this.trailing,
  });

  final String label;
  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final enabled = onChanged != null;

    return KubusPressable(
      label: label,
      checked: value,
      onPressed: enabled ? () => onChanged!(!value) : null,
      focusGap: 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: KubusSpace.s55),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
          child: Row(
            children: [
              ExcludeSemantics(
                child: KubusCheckSquare(value: value, enabled: enabled),
              ),
              if (leading != null) ...[
                const SizedBox(width: KubusSpace.s13),
                SizedBox.square(dimension: KubusSpace.s55, child: leading),
              ],
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    DefaultTextStyle(
                      style: type.rowTitle.copyWith(color: colors.ink),
                      child: title,
                    ),
                    if (subtitle != null)
                      DefaultTextStyle(
                        style: type.small.copyWith(color: colors.secondary),
                        child: subtitle!,
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: KubusSpace.s13),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
