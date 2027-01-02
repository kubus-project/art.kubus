import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_tap.dart';

class CommunityPostTokenChip extends StatelessWidget {
  const CommunityPostTokenChip({
    super.key,
    required this.label,
    this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final text = Padding(
      padding: const EdgeInsets.only(right: KubusSpacing.xs),
      child: KubusFamilyBrandText(
        label,
        style: KubusTypography.content(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: roles.active,
        ),
      ),
    );
    if (onTap == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Semantics(
          container: true,
          child: Align(widthFactor: 1, child: text),
        ),
      );
    }
    // The word is as wide as it is, so the gap between tags follows the words;
    // a short one is still pressed across 44 px.
    return KubusPressRoom(
      child: KubusFlatTap(
        onTap: onTap!,
        semanticLabel: label,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            child: text,
          ),
        ),
      ),
    );
  }
}
