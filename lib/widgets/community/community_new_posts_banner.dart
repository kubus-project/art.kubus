import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';

/// "N new posts" over the Feed: an ink-filled square (the same fill the active
/// section uses), no pill, radius or shadow. A button with a 48 px target that
/// speaks its label.
class CommunityNewPostsBanner extends StatelessWidget {
  const CommunityNewPostsBanner({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: roles.foreground,
        child: InkWell(
          onTap: onTap,
          splashColor: roles.ground.withValues(alpha: 0.2),
          highlightColor: roles.ground.withValues(alpha: 0.1),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KubusSpacing.md,
                vertical: KubusSpacing.sm,
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: KubusTypography.inter(
                    color: roles.ground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
