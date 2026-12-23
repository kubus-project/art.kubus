import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import 'promotion_parts.dart';

/// A slider for selecting promotion duration with quick pick chips
class DurationSlider extends StatelessWidget {
  const DurationSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.discountPercent = 0,
    this.quickPicks = const [3, 7, 14, 30],
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final double discountPercent;
  final List<int> quickPicks;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final muted = promotionText(context, 15, FontWeight.w500, muted: true);

    String pick(int days) => switch (days) {
          3 => l10n.promotionBuilderQuickPick3Days,
          7 => l10n.promotionBuilderQuickPick1Week,
          14 => l10n.promotionBuilderQuickPick2Weeks,
          30 => l10n.promotionBuilderQuickPick1Month,
          _ => l10n.promotionBuilderDurationDays(days),
        };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.promotionBuilderDurationTitle,
          style: promotionText(context, 17, FontWeight.w800),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.promotionBuilderDurationDays(value),
          style: promotionText(context, 34, FontWeight.w800),
        ),
        if (discountPercent > 0)
          Text(
            l10n.promotionBuilderDiscountBadge(
              discountPercent.toStringAsFixed(0),
            ),
            style: muted,
          ),
        const SizedBox(height: KubusSpace.s8),
        Wrap(
          spacing: KubusSpace.s8,
          runSpacing: KubusSpace.s8,
          children: [
            for (final days in quickPicks.where((d) => d >= min && d <= max))
              PromotionChoice(
                selected: value == days,
                onTap: () => onChanged(days),
                child: Text(pick(days)),
              ),
          ],
        ),
        const SizedBox(height: KubusSpace.s13),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
            activeTrackColor: colors.ink,
            inactiveTrackColor: colors.offset,
            thumbColor: colors.ink,
            overlayColor: colors.offset,
            activeTickMarkColor: colors.ink,
            inactiveTickMarkColor: colors.offset,
          ),
          child: Slider(
            value: value.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: max > min ? (max - min) : null,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l10n.promotionBuilderDurationDays(min), style: muted),
            Text(l10n.promotionBuilderDurationDays(max), style: muted),
          ],
        ),
      ],
    );
  }
}
