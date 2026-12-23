import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../models/promotion.dart';
import '../../utils/kubus_family_tokens.dart';
import 'promotion_parts.dart';

/// One placement, as a row: the square says whether it is the chosen one.
class TierSelectionCard extends StatelessWidget {
  const TierSelectionCard({
    super.key,
    required this.rateCard,
    required this.isSelected,
    required this.onTap,
  });

  final PromotionRateCard rateCard;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tier = rateCard.placementTier;
    final muted = promotionText(context, 15, FontWeight.w500, muted: true);

    return Semantics(
      button: true,
      selected: isSelected,
      child: MergeSemantics(
        child: InkWell(
          onTap: onTap,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: PromotionSquare(filled: isSelected),
              ),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tierDisplayName(l10n, tier),
                      style: promotionText(context, 17, FontWeight.w800),
                    ),
                    Text(
                      l10n.promotionBuilderPerDay(
                        '€${rateCard.fiatPricePerDay.toStringAsFixed(2)}',
                      ),
                      style: promotionText(context, 15, FontWeight.w700),
                    ),
                    Text(_tierDescription(l10n, tier), style: muted),
                    if (rateCard.isSlotBased)
                      Text(
                        l10n.promotionBuilderGuaranteedSlots(
                          rateCard.slotCount ?? 3,
                        ),
                        style: muted,
                      ),
                    for (final discount in rateCard.volumeDiscounts)
                      Text(
                        '${l10n.promotionBuilderDiscountBadge(discount.discountPercent.toStringAsFixed(0))} · ${l10n.promotionBuilderDurationDays(discount.minDays)}+',
                        style: muted,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _tierDisplayName(
    AppLocalizations l10n,
    PromotionPlacementTier tier,
  ) {
    switch (tier) {
      case PromotionPlacementTier.premium:
        return l10n.promotionBuilderTierPremium;
      case PromotionPlacementTier.featured:
        return l10n.promotionBuilderTierFeatured;
      case PromotionPlacementTier.boost:
        return l10n.promotionBuilderTierBoost;
    }
  }

  String _tierDescription(
    AppLocalizations l10n,
    PromotionPlacementTier tier,
  ) {
    switch (tier) {
      case PromotionPlacementTier.premium:
        return l10n.promotionBuilderTierPremiumDesc;
      case PromotionPlacementTier.featured:
        return l10n.promotionBuilderTierFeaturedDesc;
      case PromotionPlacementTier.boost:
        return l10n.promotionBuilderTierBoostDesc;
    }
  }
}
