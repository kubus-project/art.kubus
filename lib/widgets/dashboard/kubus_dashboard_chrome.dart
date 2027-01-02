import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';

/// PRODUCT v5 chrome for the advanced dashboards (Artist Studio, Institution
/// Hub, DAO). Flat surfaces, hairline rules, a structural notion line, and
/// semantic status tones instead of per-feature accent tints. No glass, no
/// tinted icon tiles, no gradients.

/// Status tone for role/application and proposal states.
enum KubusStatusTone { neutral, positive, warning, negative }

Color kubusStatusToneColor(KubusColorRoles roles, KubusStatusTone tone) {
  return switch (tone) {
    KubusStatusTone.neutral => roles.foregroundMuted,
    KubusStatusTone.positive => roles.success,
    KubusStatusTone.warning => roles.warning,
    KubusStatusTone.negative => roles.error,
  };
}

/// Status as a dot plus a structural label; the text carries the meaning.
class KubusStatusText extends StatelessWidget {
  const KubusStatusText({super.key, required this.label, required this.tone});

  final String label;
  final KubusStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final color = kubusStatusToneColor(roles, tone);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: KubusSpacing.xs + KubusSpacing.xxs),
        Flexible(
          child: Text(
            label.toUpperCase(),
            style: KubusTextStyles.structuralLabel.copyWith(
              color: roles.foreground,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }
}
