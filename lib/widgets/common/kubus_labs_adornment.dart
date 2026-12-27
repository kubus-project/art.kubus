import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_labs_feature.dart';
import 'kubus_stock_icon.dart';

enum KubusLabsAdornmentMode {
  inlinePill,
  compactOverlay,
}

class KubusLabsAdornment extends StatelessWidget {
  const KubusLabsAdornment.inlinePill({
    super.key,
    required this.feature,
    this.emphasized = false,
  }) : mode = KubusLabsAdornmentMode.inlinePill;

  const KubusLabsAdornment.compactOverlay({
    super.key,
    required this.feature,
    this.emphasized = false,
  }) : mode = KubusLabsAdornmentMode.compactOverlay;

  final KubusLabsFeature feature;
  final KubusLabsAdornmentMode mode;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    if (!feature.showLabsMarker) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    // The word and its small icon in secondary ink: no ground, no border.
    final color = KubusFamilyColors.of(context).secondary;
    final label = l10n?.commonLabLabel ?? 'Lab';
    final semanticsLabel = l10n == null ? label : feature.semanticsLabel(l10n);
    final compact = mode == KubusLabsAdornmentMode.compactOverlay;

    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KubusStockIcon(Icons.science_outlined, size: 15, color: color),
            if (!compact) ...[
              const SizedBox(width: KubusSpace.s8),
              Text(
                label,
                style: KubusFamilyType.of(context).small.copyWith(color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
