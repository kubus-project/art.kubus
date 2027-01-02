import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';

/// The compact numeric counter pill (unread counts). Colors must come from
/// roles/scheme via [accent] — this widget never invents hues.
class KubusBadge extends StatelessWidget {
  const KubusBadge({
    super.key,
    required this.text,
    this.accent,
  });

  final String text;

  /// Contextual accent (from KubusColorRoles / scheme). Defaults to
  /// scheme.primary.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? Theme.of(context).colorScheme.primary;
    final style = KubusTextStyles.badgeCount
        .copyWith(color: color, fontWeight: FontWeight.w600);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.sm,
        vertical: KubusSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(KubusRadius.xl),
        border: KubusBorders.accentTint(color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Flexible, not a bare Text: a Wrap hands its children the row's
          // full width as a hard constraint, so a long status at a large text
          // scale used to overflow the badge instead of wrapping inside it.
          Flexible(
            child: Text(
              text,
              style: style,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
