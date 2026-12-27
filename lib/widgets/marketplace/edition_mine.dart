import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/collectible.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_flat_link.dart';
import 'edition_sheet.dart';
import 'edition_views.dart';

/// One of the reader's editions beside the work it belongs to.
typedef MineEdition = ({MarketplaceArtworkEntry entry, OwnedEdition edition});

/// "For sale" or "Yours": ruled rows on a phone, the wall on a wide page. Each
/// shows its number, what it is offered for, and one link.
class MineEditions extends StatelessWidget {
  const MineEditions({
    super.key,
    required this.items,
    required this.wide,
    required this.onOpen,
  });

  final List<MineEdition> items;
  final bool wide;
  final ValueChanged<MineEdition> onOpen;

  Widget? _link(AppLocalizations l10n, OwnedEdition edition) {
    if (edition.onOffer case final offer?) {
      return KubusFlatLink(
        label: l10n.marketplaceListNftForSaleTitle,
        onPressed: offer,
      );
    }
    if (edition.onTakeOff case final takeOff?) {
      return KubusFlatLink(
        label: l10n.marketplaceRemoveFromSaleTitle,
        onPressed: takeOff,
      );
    }
    return null;
  }

  List<Widget> _lines(BuildContext context, OwnedEdition edition) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return [
      Text(
        l10n.marketplaceNumber(edition.collectible.tokenId),
        style: type.small,
      ),
      Text(edition.priceLine(l10n), style: type.smallStrong),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (wide) {
      return ArtworkWall(
        items: [
          for (final item in items)
            ArtworkWallItem(
              id: item.edition.collectible.id,
              title: item.entry.title,
              imageUrl: item.entry.coverUrl,
              onOpen: () => onOpen(item),
              below: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ..._lines(context, item.edition),
                  if (_link(l10n, item.edition) case final link?) link,
                ],
              ),
            ),
        ],
      );
    }
    return Column(
      children: [
        for (final item in items)
          EditionRow(
            recordId: item.edition.collectible.id,
            imageUrl: item.entry.coverUrl,
            title: item.entry.title,
            semanticLabel: l10n.marketplaceOpenCollectibleDetailsSemantic(
              item.entry.title,
              item.edition.collectible.tokenId,
            ),
            lines: _lines(context, item.edition),
            action: _link(l10n, item.edition),
            onOpen: () => onOpen(item),
          ),
      ],
    );
  }
}
