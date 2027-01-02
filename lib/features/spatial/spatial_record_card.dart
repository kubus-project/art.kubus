import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../services/spatial_library_store.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/spatial/spatial_library_parts.dart';
import 'spatial_artwork_thumbnail.dart';
import 'spatial_marker_directory.dart';
import 'spatial_record_presentation.dart';
import 'spatial_status_presentation.dart';

/// One capture as a row of a list: picture, name, state, size and date. The
/// whole row opens the record.
class SpatialRecordCard extends StatelessWidget {
  const SpatialRecordCard({
    super.key,
    required this.record,
    required this.onTap,
    this.artworkOverride,
    this.markerDirectory,
  });

  final SpatialLibraryRecord record;
  final VoidCallback onTap;

  /// Injectable for tests. Null resolves the live provider for *this record's*
  /// artwork id.
  final Artwork? artworkOverride;

  final SpatialMarkerDirectory? markerDirectory;

  static const double pictureWidth = 144;
  static const double pictureHeight = 89;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    // Selected per record, by this record's own id. A `watch` here would
    // rebuild every card in the list — and, worse, invites reaching for one
    // shared "current artwork" instead of the one this record names.
    final artwork = artworkOverride ??
        context.select<ArtworkProvider, Artwork?>(
          (provider) => provider.getArtworkById(record.artworkId),
        );
    final ArtMarker? marker = (record.markerId ?? '').isEmpty
        ? null
        : (markerDirectory ?? SpatialMarkerDirectory())
            .resolve(record.markerId);

    final display = SpatialRecordDisplay.resolve(
      l10n,
      record,
      artwork: artwork,
      marker: marker,
    );
    final status = SpatialStatusPresentation.forRecord(l10n, record);
    final state = record.isPublished && record.version != null
        ? '${status.label} · '
            '${l10n.spatialLibraryVersionLabel(record.version!)}'
        : status.label;
    final meta = <String>[
      NodeStatePresentation.formatBytes(record.totalBytes,
          locale: l10n.localeName),
      MaterialLocalizations.of(context).formatMediumDate(record.capturedAt),
    ].join(' · ');

    final picture = SizedBox(
      width: pictureWidth,
      height: pictureHeight,
      child: SpatialArtworkThumbnail(
        record: record,
        capturePath: display.thumbnailPath,
        artwork: artwork,
        semanticLabel: display.artworkLabel,
      ),
    );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        KubusFamilyBrandText(display.title, style: type.rowTitle),
        if (display.subtitle != null)
          Text(display.subtitle!, style: type.small),
        if (display.markerLabel != null)
          Text(display.markerLabel!, style: type.small),
        SpatialStateLine(
          state,
          status.accent(context),
          style: type.smallStrong,
        ),
        Text(meta, style: type.small),
      ],
    );

    return KubusPressable(
      label: <String>[
        display.title,
        if (display.subtitle != null) display.subtitle!,
        if (display.markerLabel != null) display.markerLabel!,
        state,
        meta,
      ].join(', '),
      focusGap: 0,
      onPressed: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Large text on a narrow phone puts the picture above the words.
          final stacked = constraints.maxWidth - pictureWidth - KubusSpace.s13 <
              MediaQuery.textScalerOf(context).scale(130);
          return Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            mainAxisSize: stacked ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: KubusSpace.s13,
            children: <Widget>[
              picture,
              if (stacked) words else Expanded(child: words),
            ],
          );
        },
      ),
    );
  }
}
