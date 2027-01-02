import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/collectible.dart';
import '../../utils/kubus_family_tokens.dart';
import '../artwork_creator_byline.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_link.dart';
import '../kubus_button.dart';
import 'edition_views.dart';
import 'edition_words.dart';
import 'marketplace_listing_card.dart';

/// One edition the reader holds, and what they may do with it now.
class OwnedEdition {
  const OwnedEdition({
    required this.collectible,
    required this.value,
    this.onOffer,
    this.onTakeOff,
  });

  final Collectible collectible;
  final MarketplaceDisplayValue? value;

  /// Null when the wallet may not offer it.
  final VoidCallback? onOffer;

  /// Null when the wallet may not take it off sale.
  final VoidCallback? onTakeOff;

  /// What it is offered for, or that it is not offered.
  String priceLine(AppLocalizations l10n) {
    if (!collectible.isForSale) return l10n.marketplaceNotForSale;
    return marketplaceRecordedAmount(value) ?? l10n.commonForSale;
  }
}

/// The body of an edition's sheet: picture, maker, facts as label and value,
/// the description, the one thing this person can do, and the rest as links.
class EditionSheetBody extends StatelessWidget {
  const EditionSheetBody({
    super.key,
    required this.entry,
    required this.owned,
    required this.onShare,
    this.focus,
    this.onReconnect,
  });

  final MarketplaceArtworkEntry entry;

  /// The reader's editions of this work.
  final List<OwnedEdition> owned;

  /// The one edition the sheet was opened from, in "Mine".
  final OwnedEdition? focus;
  final VoidCallback onShare;

  /// Set while the wallet can be read but not sign.
  final VoidCallback? onReconnect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final target = focus ?? (owned.length == 1 ? owned.first : null);
    final collectible = target?.collectible;
    final series = entry.series;
    final made = entry.mintedCount;
    final total = entry.totalSupply;
    final value = target?.value ?? entry.displayValue;
    final amount = marketplaceRecordedAmount(value);
    final description = (series?.description.trim().isNotEmpty ?? false)
        ? series!.description.trim()
        : entry.artwork.description.trim();

    final facts = <(String, String)>[
      // The sheet is titled with the edition: a name that only repeats it is
      // left out.
      if (entry.artwork.title != entry.title)
        (l10n.marketplaceDetailArtworkLabel, entry.artwork.title),
      if (series != null &&
          series.name != entry.title &&
          series.name != entry.artwork.title)
        (l10n.marketplaceDetailCollectionLabel, series.name),
      if (collectible != null)
        (l10n.marketplaceNumberLabel, collectible.tokenId),
      if (collectible?.mintedAt case final date?)
        (l10n.marketplaceMadeOnLabel, editionDate(context, date)),
      if (entry.rarity case final rarity?)
        (l10n.marketplaceRarityLabel, editionRarityLabel(rarity, l10n)),
      if (total != null) (l10n.marketplaceTotalSupplyLabel, '$total'),
      if (made != null) (l10n.marketplaceMadeLabel, '$made'),
      if (made != null && total != null)
        (l10n.commonAvailable, '${total - made}'),
      if (entry.requiresArInteraction)
        (l10n.marketplaceArBadgeLabel, l10n.commonEnabled),
      if (amount != null) (marketplaceValueSourceLabel(l10n, value), amount),
      if (collectible != null)
        (l10n.commonStatus, editionStatusLabel(collectible.status, l10n)),
      if (collectible != null)
        for (final MapEntry(:key, :value) in collectible.properties.entries)
          if ((editionPropertyLabel(key, l10n), value)
              case (final label?, final String text)
              when text.trim().isNotEmpty)
            (label, text.trim()),
    ];

    final Widget? action;
    if (onReconnect != null) {
      action = KubusButton(
        form: true,
        isFullWidth: true,
        onPressed: onReconnect,
        label: l10n.commonReconnect,
      );
    } else if (target?.onOffer case final offer?) {
      action = KubusButton(
        form: true,
        isFullWidth: true,
        onPressed: offer,
        label: l10n.marketplaceListNftForSaleTitle,
      );
    } else if (target?.onTakeOff case final takeOff?) {
      // The same link as under the edition on the page.
      action = KubusFlatLink(
        label: l10n.marketplaceRemoveFromSaleTitle,
        onPressed: takeOff,
      );
    } else {
      action = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        EditionPicture(
          recordId: entry.id,
          url: entry.coverUrl,
          title: entry.title,
          width: 280,
          height: 210,
          fit: BoxFit.contain,
        ),
        const SizedBox(height: KubusSpace.s13),
        if (editionMaker(entry).isNotEmpty)
          ArtworkCreatorByline(artwork: entry.artwork, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        for (final (label, text) in facts) _Fact(label: label, value: text),
        if (description.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          KubusFamilyBrandText(description, style: type.body),
        ],
        if (action != null) ...[
          const SizedBox(height: KubusSpace.s21),
          action,
        ],
        // With several editions each one has its own link.
        if (focus == null && owned.length > 1) ...[
          const SizedBox(height: KubusSpace.s21),
          Text(l10n.marketplaceYoursTitle, style: type.subheading),
          for (final edition in owned)
            Wrap(
              spacing: KubusSpace.s21,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.marketplaceNumber(edition.collectible.tokenId),
                  style: type.rowTitle,
                ),
                Text(edition.priceLine(l10n), style: type.small),
                if (edition.onOffer != null)
                  KubusFlatLink(
                    label: l10n.marketplaceListNftForSaleTitle,
                    onPressed: edition.onOffer,
                  ),
                if (edition.onTakeOff != null)
                  KubusFlatLink(
                    label: l10n.marketplaceRemoveFromSaleTitle,
                    onPressed: edition.onTakeOff,
                  ),
              ],
            ),
        ],
        KubusFlatLink(label: l10n.marketplaceShareTooltip, onPressed: onShare),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: KubusFamilyColors.of(context).offset),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: Text(label, style: type.small)),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              flex: 3,
              child: KubusFamilyBrandText(value, style: type.smallStrong),
            ),
          ],
        ),
      ),
    );
  }
}
