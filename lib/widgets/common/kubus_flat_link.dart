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
  });

  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;

  /// The default starts the label at the column's edge; a centred link passes
  /// the same padding on both sides.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final style = TextButton.styleFrom(
      foregroundColor: roles.active,
      disabledForegroundColor: roles.foregroundMuted,
      minimumSize: const Size(48, 48),
      padding: padding,
      shape: const RoundedRectangleBorder(),
      textStyle: KubusTypography.content(
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    );
    return icon == null
        ? TextButton(onPressed: onPressed, style: style, child: Text(label))
        : TextButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 18),
            label: Text(label),
          );
  }
}
