import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_flat_tap.dart';

class CommunityPostTokenChip extends StatelessWidget {
  const CommunityPostTokenChip({
    super.key,
    required this.label,
    this.onTap,
    this.flat = false,
  });

  final String label;
  final VoidCallback? onTap;

  /// The phone Feed's plain link word: active-colour text, a 48 px tap height,
  /// no border, fill or radius.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    if (flat) return _buildFlat(context, roles);
    final radius = BorderRadius.circular(KubusRadius.control);
    const padding = EdgeInsets.symmetric(
      horizontal: KubusSpacing.sm + KubusSpacing.xxs,
      vertical: KubusSpacing.xs,
    );
    final decoration = BoxDecoration(
      color: roles.surfaceRaised,
      borderRadius: radius,
      border: Border.all(color: roles.rule, width: KubusSizes.hairline),
    );
    final text = Text(
      label,
      style: KubusTextStyles.navMetaLabel.copyWith(
        fontWeight: FontWeight.w500,
        color: roles.foreground,
      ),
    );
    // A static chip has no Material of its own. Ink would paint on the nearest
    // Material ancestor, which inside a post card sits behind the card's opaque
    // surface and hides the fill and border, so it is an ordinary decorated box.
    if (onTap == null) {
      return Container(padding: padding, decoration: decoration, child: text);
    }
    final chip = Ink(padding: padding, decoration: decoration, child: text);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          hoverColor: roles.active.withValues(alpha: 0.08),
          focusColor: roles.active.withValues(alpha: 0.14),
          borderRadius: radius,
          child: chip,
        ),
      ),
    );
  }

  Widget _buildFlat(BuildContext context, KubusColorRoles roles) {
    final text = Padding(
      padding: const EdgeInsets.only(right: KubusSpacing.xs),
      child: Text(
        label,
        style: KubusTypography.content(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: roles.active,
        ),
      ),
    );
    const minTarget = BoxConstraints(minHeight: 48, minWidth: 48);
    if (onTap == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Semantics(
          container: true,
          child: Align(widthFactor: 1, child: text),
        ),
      );
    }
    return KubusFlatTap(
      onTap: onTap!,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: minTarget,
        // A word narrower than its target starts at the target's edge, so the
        // first one stands on the column's.
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          child: text,
        ),
      ),
    );
  }
}
