import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../models/collectible.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/marketplace_value_formatter.dart';

/// What the marketplace says about an edition, in words.
///
/// The cultural object (picture, title, maker) is the wall's caption. This file
/// holds the second layer: is it for sale, for how many KUB8, and how many
/// editions were made. Which amount it is (listing, last sale, edition price)
/// comes from [MarketplaceDisplayValue.source]; only an active listing is ever
/// written as a price under a picture.

/// Where the displayed amount comes from, in words.
String marketplaceValueSourceLabel(
  AppLocalizations l10n,
  MarketplaceDisplayValue? value,
) {
  switch (value?.source) {
    case MarketplaceValueSource.listing:
    case MarketplaceValueSource.artworkListing:
      return l10n.marketplaceListedForLabel;
    case MarketplaceValueSource.lastSale:
      return l10n.marketplaceValueLastSaleLabel;
    case MarketplaceValueSource.mint:
      return l10n.marketplaceValueMintPriceLabel;
    case null:
      return l10n.marketplaceNotForSale;
  }
}

/// An amount that was really recorded, or null. No zero is shown as a price.
String? marketplaceRecordedAmount(MarketplaceDisplayValue? value) {
  final amount = value?.amount;
  if (amount == null || amount <= 0) return null;
  return '${MarketplaceValueFormatter.formatAmount(amount)} ${value!.currency}';
}

/// Whether something is actually for sale right now: a minted edition
/// listed for resale ([MarketplaceArtworkEntry.isListed]), or the artwork's
/// own listing when that is the value shown.
///
/// This is SECONDARY availability. It is independent of PRIMARY supply
/// ([MarketplaceArtworkEntry.isSoldOut] = every edition has been issued):
/// a fully issued series can still have an edition listed for resale.
bool marketplaceHasActiveListing(MarketplaceArtworkEntry entry) {
  return entry.isListed ||
      entry.displayValue?.source == MarketplaceValueSource.artworkListing;
}

/// The listing state as text (never colour alone).
String marketplaceListingStateLabel(
  AppLocalizations l10n,
  MarketplaceArtworkEntry entry,
) {
  if (marketplaceHasActiveListing(entry)) return l10n.commonForSale;
  if (entry.isSoldOut) return l10n.marketplaceSoldOutLabel;
  return l10n.marketplaceNotForSale;
}

/// Primary supply state shown beside an active listing ("Primary sold out"),
/// or null when the listing state already says everything.
String? marketplacePrimarySupplyLabel(
  AppLocalizations l10n,
  MarketplaceArtworkEntry entry,
) {
  if (entry.isSoldOut && marketplaceHasActiveListing(entry)) {
    return l10n.marketplacePrimarySoldOutLabel;
  }
  return null;
}

/// The lines under a picture on the wall: the price when it is listed
/// (otherwise "Not for sale"), how many editions were made, and "AR".
class MarketplaceListingSummary extends StatelessWidget {
  const MarketplaceListingSummary({super.key, required this.entry});

  final MarketplaceArtworkEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final value = entry.displayValue;
    final listed = marketplaceHasActiveListing(entry);
    final price = listed ? marketplaceRecordedAmount(value) : null;
    final stateLabel = marketplaceListingStateLabel(l10n, entry);
    final primaryLabel = marketplacePrimarySupplyLabel(l10n, entry);
    final stateText =
        primaryLabel == null ? stateLabel : '$stateLabel. $primaryLabel';
    final made = entry.mintedCount;
    final total = entry.totalSupply;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          label: price == null
              ? stateText
              : l10n.marketplaceListingValueSemantic(
                  marketplaceValueSourceLabel(l10n, value),
                  MarketplaceValueFormatter.formatAmount(value!.amount!),
                  value.currency,
                  stateText,
                ),
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                price ??
                    (listed ? l10n.commonForSale : l10n.marketplaceNotForSale),
                style: price == null ? type.small : type.smallStrong,
              ),
              if (primaryLabel != null) Text(primaryLabel, style: type.small),
              if (!listed && entry.isSoldOut)
                Text(l10n.marketplaceSoldOutLabel, style: type.small),
            ],
          ),
        ),
        if (made != null && total != null)
          Text(l10n.marketplaceMadeOf(made, total), style: type.small),
        if (entry.requiresArInteraction)
          Text(l10n.marketplaceArBadgeLabel, style: type.small),
      ],
    );
  }
}
