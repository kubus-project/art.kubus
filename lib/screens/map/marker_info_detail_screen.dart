import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../features/map/detail/marker_info_detail_presentation.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/map_destination_actions.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/map/map_record_drawing.dart';
import '../../features/map/shared/map_marker_overlay_actions.dart';
import '../../features/map/shared/map_marker_overlay_presentation.dart';
import '../../widgets/map/panels/marker_info_detail_view.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/navigation/kubus_rail_ground.dart';

/// Mobile full-detail page for a map marker whose canonical linked entity is
/// absent, orphaned, or unreachable.
///
/// Mirrors the desktop [MarkerInfoDetailPanel] section-for-section (both render
/// [MarkerInfoDetailSections]) so mobile and desktop present the same marker
/// information. Replaces the obsolete marker-info alert dialog.
class MarkerInfoDetailScreen extends StatelessWidget {
  const MarkerInfoDetailScreen({
    super.key,
    required this.marker,
    this.artwork,
    this.event,
    this.exhibition,
    this.distanceLabel,
    this.linkedSubjectUnavailable = true,
    this.sourceScreen = 'map_marker_info',
  });

  final ArtMarker marker;
  final Artwork? artwork;
  final KubusEvent? event;
  final Exhibition? exhibition;
  final String? distanceLabel;
  final bool linkedSubjectUnavailable;
  final String sourceScreen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final detail = resolveMarkerInfoDetail(
      marker: marker,
      l10n: l10n,
      artwork: artwork,
      event: event,
      exhibition: exhibition,
      distanceLabel: distanceLabel,
      linkedSubjectUnavailable: linkedSubjectUnavailable,
    );
    final accent = AppColorUtils.markerSubjectColor(
      markerType: marker.type.name,
      metadata: marker.metadata,
      scheme: scheme,
      roles: KubusColorRoles.of(context),
    );
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      detail.coverUrl,
      maxWidth: MediaUrlResolver.cardMaxWidth,
    );

    final photographed = coverUrl != null && coverUrl.isNotEmpty;
    // As wide as the window and never more than half as high as it.
    final cover = LayoutBuilder(
      builder: (context, box) => SizedBox(
        width: box.maxWidth,
        height: math.min(
          box.maxWidth * 9 / 16,
          MediaQuery.sizeOf(context).height / 2,
        ),
        child: KubusRailPicture(
          photograph: photographed,
          child: photographed
              ? KubusCachedImage(
                  imageUrl: coverUrl,
                  fit: BoxFit.cover,
                  cacheVersion: KubusCachedImage.versionTokenFromDate(
                    detail.coverUpdatedAt,
                  ),
                  errorBuilder: (_, __, ___) => _drawing(detail),
                )
              : _drawing(detail),
        ),
      ),
    );

    return KubusPage(
      title: detail.title,
      place: KubusPlace.map,
      cover: cover,
      coverFullWidth: true,
      coverHasPhoto: photographed,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: MarkerInfoDetailSections(
                key: const ValueKey<String>('marker_info_detail_screen_body'),
                detail: detail,
                artwork: artwork,
                kindColor: accent,
                padding: EdgeInsets.zero,
                actions: <MarkerInfoDetailAction>[
                  if (marker.hasValidPosition)
                    MarkerInfoDetailAction(
                      icon: Icons.map_outlined,
                      glyph: KubusGlyph.map,
                      label: l10n.commonOpenOnMap,
                      onTap: () => Navigator.of(context).pop(),
                      tooltip: l10n.commonOpenOnMap,
                      semanticsLabel: l10n.commonOpenOnMap,
                    ),
                  if (MapDestination.isValidCoordinate(marker.position))
                    MarkerInfoDetailAction(
                      icon: Icons.directions,
                      glyph: KubusGlyph.directions,
                      label: l10n.commonNavigate,
                      onTap: () => unawaited(
                        MapDestination(
                          id: marker.id,
                          title: detail.title,
                          position: marker.position,
                        ).showNavigationOptions(context),
                      ),
                      tooltip: l10n.commonGetDirections,
                      semanticsLabel:
                          l10n.artDetailNavigateToTitle(detail.title),
                    ),
                  if (markerCanBeShared(marker))
                    MarkerInfoDetailAction(
                      icon: Icons.share_outlined,
                      glyph: KubusGlyph.share,
                      label: l10n.commonShare,
                      onTap: () => _shareMarker(context),
                      tooltip: l10n.commonShare,
                      semanticsLabel: l10n.commonShare,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _drawing(MarkerInfoDetail detail) => MapRecordDrawing(
        type: marker.type,
        exhibition:
            detail.linkedKind == MapMarkerOverlayLinkedSubjectKind.exhibition,
        recordId: marker.subjectId ?? marker.id,
      );

  void _shareMarker(BuildContext context) {
    ShareService().showShareSheet(
      context,
      target: ShareTarget.marker(markerId: marker.id, title: marker.name),
      sourceScreen: sourceScreen,
    );
  }

  /// Position helper kept for callers that focus the map after returning.
  LatLng get position => marker.position;
}
