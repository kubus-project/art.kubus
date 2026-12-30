import 'dart:async';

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
import '../../utils/kubus_family_tokens.dart';
import '../../utils/map_destination_actions.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/map/map_record_drawing.dart';
import '../../features/map/shared/map_marker_overlay_presentation.dart';
import '../../widgets/map/panels/marker_info_detail_view.dart';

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

    final colors = KubusFamilyColors.of(context);
    final cover = AspectRatio(
      aspectRatio: 16 / 9,
      child: coverUrl != null && coverUrl.isNotEmpty
          ? KubusCachedImage(
              imageUrl: coverUrl,
              fit: BoxFit.cover,
              cacheVersion: KubusCachedImage.versionTokenFromDate(
                detail.coverUpdatedAt,
              ),
              errorBuilder: (_, __, ___) => _drawing(detail),
            )
          : _drawing(detail),
    );

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        // The arrow stands on the page's margin.
        leadingWidth: 2 * (KubusSpace.s21 - 12) + 48,
        leading: Navigator.of(context).canPop()
            ? IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
                icon: KubusIcon(KubusGlyph.back, color: colors.ink),
              )
            : null,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            key: const ValueKey<String>('marker_info_detail_screen_body'),
            padding: const EdgeInsets.fromLTRB(
              KubusSpace.s21,
              0,
              KubusSpace.s21,
              KubusSpace.s34,
            ),
            children: [
              cover,
              MarkerInfoDetailSections(
                detail: detail,
                artwork: artwork,
                kindColor: accent,
                padding: const EdgeInsets.only(top: KubusSpace.s21),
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
            ],
          ),
        ),
      ),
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
