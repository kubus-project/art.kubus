import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/collectible.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_flat_link.dart';
import 'edition_controls.dart';
import 'edition_views.dart';
import 'marketplace_listing_card.dart';

/// What the Editions and Trending lists show once they have been read: the
/// wall or the rows, or one sentence about why there is nothing.
class EditionResults extends StatelessWidget {
  const EditionResults({
    super.key,
    required this.entries,
    required this.view,
    required this.onOpen,
    required this.onClear,
  });

  final List<MarketplaceArtworkEntry> entries;
  final EditionView view;
  final ValueChanged<MarketplaceArtworkEntry> onOpen;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    if (entries.isEmpty) {
      return Column(
        key: const ValueKey<String>('desktop-editions-empty'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.marketplaceNothingMatches, style: type.body),
          KubusFlatLink(
            label: l10n.marketplaceClearFilter,
            onPressed: onClear,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.marketplaceResultCount(entries.length), style: type.small),
        const SizedBox(height: KubusSpace.s13),
        if (view == EditionView.wall)
          EditionWall(entries: entries, onOpen: onOpen)
        else
          Column(
            key: const Key('desktop-editions-list'),
            children: [
              for (final entry in entries)
                EditionRow(
                  recordId: entry.id,
                  imageUrl: entry.coverUrl,
                  title: entry.title,
                  semanticLabel:
                      l10n.marketplaceOpenSeriesDetailsSemantic(entry.title),
                  onOpen: () => onOpen(entry),
                  lines: [
                    if (editionMaker(entry).isNotEmpty)
                      Text(editionMaker(entry), style: type.small),
                    MarketplaceListingSummary(entry: entry),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}
