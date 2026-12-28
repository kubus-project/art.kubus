import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/map_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_pressable.dart';
import 'spatial_detail_sections.dart';
import 'spatial_marker_directory.dart';
import 'spatial_record_presentation.dart';

/// The "Linked to" section of a capture's detail screen.
///
/// The association is the point of the record, so it is shown as a
/// relationship the user can follow — not as two ids in a metadata table. A
/// reference that no longer resolves says so plainly and keeps the stored id,
/// because silently relinking a capture to something else destroys the only
/// evidence of what it was actually a scan of.
class SpatialLinkedEntities extends StatelessWidget {
  const SpatialLinkedEntities({
    super.key,
    required this.display,
    required this.artworkId,
    this.artwork,
    this.marker,
    this.onOpenArtwork,
    this.onOpenMarker,
  });

  final SpatialRecordDisplay display;
  final String artworkId;
  final Artwork? artwork;
  final ArtMarker? marker;

  /// Injectable for tests. Null uses the app's shared navigation helpers.
  final VoidCallback? onOpenArtwork;
  final VoidCallback? onOpenMarker;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final markerLabel = display.markerLabel;
    final canOpenMarker = marker != null &&
        markerHasMapLocation(marker!) &&
        display.markerResolved;

    return SpatialDetailSection(
      title: l10n.spatialLibraryLinkedTo,
      children: <Widget>[
        _LinkRow(
          label: l10n.spatialLibraryArtworkLabel,
          title: display.artworkLabel,
          subtitle: display.subtitle,
          resolved: display.artworkResolved,
          onTap: display.artworkResolved
              ? (onOpenArtwork ??
                  () => unawaited(
                        openArtwork(
                          context,
                          artworkId,
                          source: 'spatial_library',
                        ),
                      ))
              : null,
        ),
        if (markerLabel != null) ...<Widget>[
          const SizedBox(height: KubusSpace.s13),
          _LinkRow(
            label: l10n.spatialLibraryMarkerLabel,
            title: markerLabel,
            subtitle: display.markerResolved
                ? (canOpenMarker
                    ? l10n.spatialMarkerKindLocation
                    : l10n.spatialMarkerKindConfiguration)
                : null,
            resolved: display.markerResolved,
            trailingLabel: canOpenMarker ? l10n.spatialViewOnMap : null,
            onTap: canOpenMarker
                ? (onOpenMarker ??
                    () => MapNavigation.open(
                          context,
                          center: marker!.position,
                          initialMarkerId: marker!.id,
                          initialArtworkId: artworkId,
                          initialTargetLabel: marker!.name,
                        ))
                : null,
          ),
        ],
      ],
    );
  }
}

/// One thing the recording is linked to: what it is, its name, and the way
/// there where there is one.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.label,
    required this.title,
    required this.resolved,
    this.subtitle,
    this.trailingLabel,
    this.onTap,
  });

  final String label;
  final String title;
  final String? subtitle;
  final bool resolved;
  final String? trailingLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: type.small),
                Text(
                  title,
                  style: resolved
                      ? type.rowTitle
                      : type.rowTitle.copyWith(color: colors.secondary),
                ),
                if (subtitle != null) Text(subtitle!, style: type.small),
                if (trailingLabel != null)
                  Text(trailingLabel!, style: type.link),
              ],
            ),
          ),
          if (onTap != null) ...<Widget>[
            const SizedBox(width: KubusSpace.s13),
            const KubusIcon(KubusGlyph.chevron, size: 16),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return KubusPressable(
      label: <String>[
        label,
        title,
        if (subtitle != null) subtitle!,
        if (trailingLabel != null) trailingLabel!,
      ].join(', '),
      focusGap: 0,
      onPressed: onTap,
      child: row,
    );
  }
}
