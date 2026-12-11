import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';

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

  /// The offset block of a floating object on a phone (contract 3.6).
  static const double offsetBlockExtent = 6;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final offsetColor = Theme.of(context).brightness == Brightness.dark
        ? KubusProductPalette.offsetBlockDark
        : KubusProductPalette.offsetBlockLight;
    final button = Semantics(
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
                  style: KubusTypography.content(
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
    // island stands on: one block of the offset colour, 6 px right and 6 px
    // down, no blur or shadow.
    return Stack(
      children: [
        Positioned(
          left: offsetBlockExtent,
          top: offsetBlockExtent,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: ColoredBox(
              key: const ValueKey<String>('new_posts_offset_block'),
              color: offsetColor,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            right: offsetBlockExtent,
            bottom: offsetBlockExtent,
          ),
          child: button,
        ),
      ],
    );
  }
}
