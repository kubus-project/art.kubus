import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_offset_block.dart';

/// "N new posts" over the Feed: an ink-filled square (the same fill the active
/// section uses) standing on the offset block, no pill, radius or shadow. A
/// button with a 48 px target that speaks its label.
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
    final button = Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: roles.foreground,
        child: InkWell(
          onTap: onTap,
          // On the ink fill the ground shows focus; the theme's focus tint
          // would disappear.
          focusColor: roles.ground.withValues(alpha: 0.24),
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
                  style: KubusTypography.content(
                    fontSize: 15,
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
    // It floats over the list, so it stands on the solid offset block the
    // island stands on. The block is painted outside the button's box, so the
    // banner's box is the button alone and it centres on the screen.
    return KubusOffsetBlock(
      blockKey: const ValueKey<String>('new_posts_offset_block'),
      child: button,
    );
  }
}
