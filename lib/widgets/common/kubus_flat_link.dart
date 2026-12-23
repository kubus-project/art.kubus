import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';

/// A text link of the family's flat surfaces (the phone Feed): no border, fill
/// or radius (contract 12), the label at the Control size in the active
/// colour, and a target of at least 48 px.
class KubusFlatLink extends StatelessWidget {
  const KubusFlatLink({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.padding = const EdgeInsets.only(right: KubusSpacing.md),
    this.color,
    this.underline = false,
    this.alignment,
  });

  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;

  /// The default starts the label at the column's edge; a centred link passes
  /// the same padding on both sides.
  final EdgeInsetsGeometry padding;

  /// The label's colour on a filled block (the error banner), where the active
  /// colour cannot be read. The label is underlined there, since its colour no
  /// longer tells it from the text beside it.
  final Color? color;

  /// Underlines the label, where a page sets its text actions that way.
  final bool underline;

  /// Where the label stands inside its target; centred when null.
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final style = TextButton.styleFrom(
      foregroundColor: color ?? roles.active,
      disabledForegroundColor: roles.foregroundMuted,
      minimumSize: const Size(48, 48),
      padding: padding,
      alignment: alignment,
      shape: const RoundedRectangleBorder(),
      textStyle: KubusTypography.content(
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    );
    final text = Text(
      label,
      style: color == null && !underline
          ? null
          : TextStyle(
              decoration: TextDecoration.underline,
              decorationColor: color,
            ),
    );
    return icon == null
        ? TextButton(onPressed: onPressed, style: style, child: text)
        : TextButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 18),
            label: text,
          );
  }
}
