import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import 'kubus_family_brand.dart';
import 'kubus_icon.dart';
import 'kubus_stock_icon.dart';

/// A text link of the family's flat surfaces (the phone Feed): no border, fill
/// or radius (contract 12), the label at the Control size in the active
/// colour, and a target of at least 48 px.
class KubusFlatLink extends StatelessWidget {
  const KubusFlatLink({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.glyph,
    this.padding = const EdgeInsets.only(right: KubusSpacing.md),
    this.color,
    this.alignment,
  });

  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;
  final KubusGlyph? glyph;

  /// The default starts the label at the column's edge; a centred link passes
  /// the same padding on both sides.
  final EdgeInsetsGeometry padding;

  /// The label's colour on a filled block (the error banner), where the active
  /// colour cannot be read.
  final Color? color;

  /// Where the label stands inside its target; at its start when null.
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final style = TextButton.styleFrom(
      foregroundColor: color ?? roles.active,
      disabledForegroundColor: roles.foregroundMuted,
      minimumSize: const Size(48, 48),
      padding: padding,
      // A label narrower than the 48 px target still starts at the edge.
      alignment: alignment ?? AlignmentDirectional.centerStart,
      shape: const RoundedRectangleBorder(),
      textStyle: KubusTypography.content(
        fontSize: 15,
        fontWeight: FontWeight.w800,
      ).copyWith(
        decoration:
            onPressed == null ? TextDecoration.none : TextDecoration.underline,
        decorationColor: color,
      ),
    );
    final text = KubusFamilyBrandText(label);
    return icon == null && glyph == null
        ? TextButton(onPressed: onPressed, style: style, child: text)
        : TextButton.icon(
            onPressed: onPressed,
            style: style,
            icon: glyph != null
                ? KubusIcon(glyph!, size: 18, color: color ?? roles.active)
                : KubusStockIcon(icon, size: 18),
            label: text,
          );
  }
}
