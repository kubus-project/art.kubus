import 'package:flutter/material.dart';

import '../../models/collectible.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_pressable.dart';
import 'marketplace_listing_card.dart';

/// The maker under a title: the recorded artist. A series without an artwork
/// record carries its creator's wallet there, which is not a name.
String editionMaker(MarketplaceArtworkEntry entry) {
  final artist = entry.artistName.trim();
  return artist == entry.series?.creatorAddress ? '' : artist;
}

/// The editions as the family's stepped wall.
class EditionWall extends StatelessWidget {
  const EditionWall({
    super.key,
    required this.entries,
    required this.onOpen,
  });

  final List<MarketplaceArtworkEntry> entries;
  final ValueChanged<MarketplaceArtworkEntry> onOpen;

  @override
  Widget build(BuildContext context) => ArtworkWall(
        key: const Key('desktop-editions-grid'),
        items: [
          for (final entry in entries)
            ArtworkWallItem(
              id: entry.id,
              title: entry.title,
              credit: editionMaker(entry),
              imageUrl: entry.coverUrl,
              onOpen: () => onOpen(entry),
              below: MarketplaceListingSummary(entry: entry),
            ),
        ],
      );
}

/// A work without a photograph shows its drawn default.
class EditionPicture extends StatelessWidget {
  const EditionPicture({
    super.key,
    required this.recordId,
    required this.url,
    required this.title,
    required this.width,
    required this.height,
    this.fit = BoxFit.cover,
  });

  final String recordId;
  final String? url;
  final String title;
  final double width;
  final double height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final drawing = ArtworkWallDrawing(
      recordId: recordId,
      width: width,
      height: height,
    );
    return SizedBox(
      width: width,
      height: height,
      child: (url ?? '').trim().isEmpty
          ? drawing
          : KubusCachedImage(
              imageUrl: url,
              width: width,
              height: height,
              fit: fit,
              alignment: Alignment.bottomLeft,
              semanticLabel: title,
              errorBuilder: (_, __, ___) => drawing,
            ),
    );
  }
}

/// One ruled row: a small picture, the words, and under them at most one link.
class EditionRow extends StatelessWidget {
  const EditionRow({
    super.key,
    required this.recordId,
    required this.imageUrl,
    required this.title,
    required this.lines,
    required this.onOpen,
    this.action,
    this.semanticLabel,
  });

  final String recordId;
  final String? imageUrl;
  final String title;
  final List<Widget> lines;
  final VoidCallback onOpen;
  final Widget? action;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.offset)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KubusPressable(
              label: semanticLabel ?? title,
              onPressed: onOpen,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EditionPicture(
                    recordId: recordId,
                    url: imageUrl,
                    title: title,
                    width: KubusSpace.s89,
                    height: KubusSpace.s89,
                  ),
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KubusFamilyBrandText(title, style: type.rowTitle),
                        ...lines,
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (action != null)
              Padding(
                // Under the words, not under the picture.
                padding: const EdgeInsetsDirectional.only(
                  start: KubusSpace.s89 + KubusSpace.s13,
                ),
                child: action,
              ),
          ],
        ),
      ),
    );
  }
}
