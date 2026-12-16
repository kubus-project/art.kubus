import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../features/map/nearby/nearby_art_controller.dart';
import '../../../features/map/filters/map_filter_state.dart';
import '../../../features/map/shared/map_marker_filtering.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';
import '../../../utils/app_color_utils.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../common/programme_source_credit.dart';
import '../../common/kubus_offset_block.dart';
import '../map_family_chrome.dart';
import 'kubus_nearby_art_panel_header.dart';
import 'kubus_nearby_art_panel_items.dart';
import 'kubus_nearby_art_panel_states.dart';
import 'kubus_nearby_art_panel_types.dart';

class KubusNearbyArtPanelBody extends StatelessWidget {
  const KubusNearbyArtPanelBody({
    super.key,
    required this.controller,
    required this.layout,
    required this.artworks,
    required this.markers,
    required this.basePosition,
    required this.isLoading,
    required this.viewportScope,
    required this.radiusKm,
    required this.titleKey,
    required this.headerMeasurementKey,
    required this.discoveryProgress,
    required this.sort,
    required this.useGrid,
    required this.accentColor,
    required this.onClose,
    required this.onRadiusTap,
    required this.onExpand,
    required this.scrollController,
    required this.onSortChanged,
    required this.onToggleGrid,
    this.programmeVenues = const <PublicVenueProjection>[],
    required this.filterState,
    required this.searchQuery,
  });

  final NearbyArtController controller;
  final KubusNearbyArtPanelLayout layout;
  final List<Artwork> artworks;
  final List<ArtMarker> markers;
  final LatLng? basePosition;
  final bool isLoading;
  final bool viewportScope;
  final double radiusKm;
  final Key? titleKey;
  final Key? headerMeasurementKey;
  final double? discoveryProgress;
  final KubusNearbyArtSort sort;
  final bool useGrid;
  final Color accentColor;
  final VoidCallback? onClose;
  final VoidCallback? onRadiusTap;
  final VoidCallback? onExpand;
  final ScrollController scrollController;
  final ValueChanged<KubusNearbyArtSort> onSortChanged;
  final VoidCallback onToggleGrid;
  final List<PublicVenueProjection> programmeVenues;
  final KubusMapFilterState filterState;
  final String searchQuery;

  List<PublicVenueProjection> _filteredProgrammeVenues() {
    final markersById = <String, ArtMarker>{
      for (final marker in markers) marker.id: marker,
    };
    final context = KubusMapFilterContext(
      state: filterState,
      query: '',
      basePosition: basePosition,
      strictNearMeWithoutBase: true,
    );
    final query = searchQuery.trim().toLowerCase();
    final distance = const Distance();
    final filtered = <PublicVenueProjection>[];
    for (final venue in programmeVenues) {
      final marker = markersById[venue.markerId];
      final passesMarkerFilters = marker == null
          ? (filterState.discoveryStatus == KubusMapDiscoveryStatus.all &&
              !filterState.arOnly &&
              !filterState.favoritesOnly &&
              filterState.visibleContentLayers
                  .contains(ArtMarkerType.institution) &&
              (filterState.scope == KubusMapScope.currentViewport ||
                  basePosition != null &&
                      distance.as(
                            LengthUnit.Meter,
                            basePosition!,
                            LatLng(venue.latitude, venue.longitude),
                          ) <=
                          filterState.nearMeRadiusKm * 1000))
          : mapMarkerMatchesFilters(
              marker: marker,
              context: context,
              isDiscovered: (candidate) => artworks.any(
                (artwork) =>
                    artwork.id == candidate.artworkId && artwork.isDiscovered,
              ),
              isFavorite: (candidate) => artworks.any(
                (artwork) =>
                    artwork.id == candidate.artworkId &&
                    (artwork.isFavoriteByCurrentUser || artwork.isFavorite),
              ),
              isArCapable: (candidate) =>
                  defaultMarkerIsArCapable(candidate) ||
                  artworks.any(
                    (artwork) =>
                        artwork.id == candidate.artworkId && artwork.arEnabled,
                  ),
            );
      if (!passesMarkerFilters) continue;
      final venueMatchesQuery =
          query.isNotEmpty && venue.name.toLowerCase().contains(query);
      final items = venue.items.where((item) {
        final itemLayer = switch (item.type) {
          'event' => ArtMarkerType.event,
          'exhibition' => ArtMarkerType.exhibition,
          _ => null,
        };
        if (itemLayer == null ||
            !filterState.visibleContentLayers.contains(itemLayer)) {
          return false;
        }
        return query.isEmpty ||
            venueMatchesQuery ||
            item.title.toLowerCase().contains(query);
      }).toList(growable: false);
      if (items.isEmpty) continue;
      filtered.add(PublicVenueProjection(
        markerId: venue.markerId,
        institutionId: venue.institutionId,
        name: venue.name,
        latitude: venue.latitude,
        longitude: venue.longitude,
        items: List<PublicVenueItemProjection>.unmodifiable(items),
      ));
    }
    return List<PublicVenueProjection>.unmodifiable(filtered);
  }

  List<Artwork> _sorted(List<Artwork> input, LatLng? base) {
    if (input.isEmpty) return input;

    final list = List<Artwork>.of(input);

    switch (sort) {
      case KubusNearbyArtSort.nearest:
        if (base != null) {
          list.sort(
            (a, b) =>
                a.getDistanceFrom(base).compareTo(b.getDistanceFrom(base)),
          );
        }
        break;
      case KubusNearbyArtSort.newest:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case KubusNearbyArtSort.popular:
        list.sort((a, b) => b.viewsCount.compareTo(a.viewsCount));
        break;
    }

    return list;
  }

  Color _subjectColorFor(
    BuildContext context,
    Artwork artwork,
    ArtMarker? marker,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);

    if (marker != null) {
      return AppColorUtils.markerSubjectColor(
        markerType: marker.type.name,
        metadata: marker.metadata,
        scheme: scheme,
        roles: roles,
      );
    }

    return AppColorUtils.markerSubjectColor(
      markerType: ArtMarkerType.artwork.name,
      metadata: <String, dynamic>{
        if (artwork.metadata != null) ...artwork.metadata!,
        'subjectCategory': artwork.category,
      },
      scheme: scheme,
      roles: roles,
    );
  }

  Future<void> _handlePrimaryTap(Artwork artwork, LatLng fallback) async {
    await controller.handleArtworkTap(
      artwork: artwork,
      markers: markers,
      fallbackPosition: fallback,
      minZoom: 15.0,
      compositionYOffsetPx:
          layout == KubusNearbyArtPanelLayout.mobileBottomSheet ? 0.0 : null,
    );
  }

  Widget _artworkSection(
    BuildContext context,
    List<Artwork> section, {
    required bool grid,
  }) {
    if (grid) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid(
          delegate: SliverChildBuilderDelegate((context, index) {
            final artwork = section[index];
            final marker = controller.findMarkerForArtwork(artwork, markers);
            final distanceText = basePosition == null
                ? ''
                : controller.formatDistance(controller.distanceMeters(
                    from: basePosition!, to: artwork.position));
            return KubusNearbyArtArtworkGridItem(
              key: ValueKey<String>('nearby-art-${artwork.id}'),
              artwork: artwork,
              distanceText: distanceText,
              accentColor: _subjectColorFor(context, artwork, marker),
              onTap: () => _handlePrimaryTap(artwork, artwork.position),
            );
          }, childCount: section.length),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            mainAxisExtent: 180 + MediaQuery.textScalerOf(context).scale(72),
            crossAxisCount: 2,
            mainAxisSpacing: KubusSpacing.md,
            crossAxisSpacing: KubusSpacing.md,
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(21, 0, 21, 21),
      sliver: SliverList.separated(
        itemCount: section.length,
        separatorBuilder: (_, __) => const SizedBox(height: 13),
        itemBuilder: (context, index) {
          final artwork = section[index];
          final marker = controller.findMarkerForArtwork(artwork, markers);
          final distanceText = basePosition == null
              ? ''
              : controller.formatDistance(controller.distanceMeters(
                  from: basePosition!, to: artwork.position));
          return KubusNearbyArtArtworkListItem(
            key: ValueKey<String>('nearby-art-${artwork.id}'),
            artwork: artwork,
            distanceText: distanceText,
            accentColor: _subjectColorFor(context, artwork, marker),
            onTap: () => _handlePrimaryTap(artwork, artwork.position),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = layout == KubusNearbyArtPanelLayout.mobileBottomSheet;
    final sorted = _sorted(artworks, basePosition);
    final visibleProgrammeVenues = _filteredProgrammeVenues();

    return LayoutBuilder(builder: (context, box) {
      final peek = isMobile &&
          onExpand != null &&
          box.maxHeight <= MediaQuery.textScalerOf(context).scale(64) + 12;
      return Stack(clipBehavior: Clip.none, children: [
// Keep the collapsed measurement valid when the viewport changes mid-drag.
        if (!peek &&
            isMobile &&
            onExpand != null &&
            headerMeasurementKey != null)
          Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Offstage(
                  child: MapNearbyPeek(
                      key: headerMeasurementKey,
                      count: artworks.length,
                      expand: onExpand!))),
        if (!peek)
          const Positioned.fill(
              child: KubusOffsetBlock(child: SizedBox.expand())),
        CustomScrollView(
            key: const ValueKey('map.nearby.scroll'),
            clipBehavior: peek ? Clip.none : Clip.hardEdge,
            physics: const AlwaysScrollableScrollPhysics(),
            controller: scrollController,
            slivers: [
              if (peek)
                SliverToBoxAdapter(
                    child: MapNearbyPeek(
                        key: headerMeasurementKey,
                        count: artworks.length,
                        expand: onExpand!,
                        titleKey: titleKey))
              else ...[
                SliverToBoxAdapter(
                  child: KubusNearbyArtPanelHeader(
                    layout: layout,
                    titleKey: titleKey,
                    measurementKey:
                        onExpand == null ? headerMeasurementKey : null,
                    artworkCount: artworks.length,
                    discoveryProgress: discoveryProgress,
                    viewportScope: viewportScope,
                    radiusKm: radiusKm,
                    useGrid: useGrid,
                    sort: sort,
                    accentColor: accentColor,
                    onClose: onClose,
                    onRadiusTap: onRadiusTap,
                    onExpand: onExpand,
                    onToggleGrid: onToggleGrid,
                    onSortChanged: onSortChanged,
                  ),
                ),
                // A reload with rows already on screen keeps them: a viewport change
                // reloads artworks, and replacing the rows would unmount the focused
                // row (keyboard focus then cannot return to the card's opener).
                if (isLoading && sorted.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: KubusNearbyArtLoadingState(),
                  )
                else if (sorted.isEmpty && visibleProgrammeVenues.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: KubusNearbyArtEmptyState(),
                  )
                else if (sorted.isNotEmpty)
                  _artworkSection(
                    context,
                    sorted.take(4).toList(growable: false),
                    grid: useGrid,
                  ),
                if (visibleProgrammeVenues.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _ProgrammeDiscovery(
                      venues: visibleProgrammeVenues,
                      onTap: (venue, item) => controller.handleProgrammeTap(
                        venue: venue,
                        item: item,
                        markers: markers,
                        compositionYOffsetPx: isMobile ? 0 : null,
                      ),
                    ),
                  ),
                if (sorted.length > 4)
                  _artworkSection(
                    context,
                    sorted.skip(4).toList(growable: false),
                    grid: useGrid,
                  ),
                if (isMobile)
                  // The sheet already stands above the island.
                  const SliverToBoxAdapter(
                      child: SizedBox(height: KubusSpacing.xl)),
              ]
            ]),
      ]);
    });
  }
}

class _ProgrammeDiscovery extends StatelessWidget {
  const _ProgrammeDiscovery({required this.venues, required this.onTap});
  final List<PublicVenueProjection> venues;
  final Future<void> Function(PublicVenueProjection, PublicVenueItemProjection)
      onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final exhibitions = <(PublicVenueProjection, PublicVenueItemProjection)>[];
    final events = <(PublicVenueProjection, PublicVenueItemProjection)>[];
    for (final venue in venues) {
      for (final item in venue.items) {
        (item.type == 'exhibition' ? exhibitions : events).add((venue, item));
      }
    }
    if (exhibitions.isEmpty && events.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (exhibitions.isNotEmpty) ...[
          Text(l10n.institutionHubTabExhibitions,
              style: Theme.of(context).textTheme.titleSmall),
          for (final row in exhibitions)
            _ProgrammeRow(venue: row.$1, item: row.$2, onTap: onTap),
        ],
        if (events.isNotEmpty) ...[
          Text(l10n.mapMarkerTypeEvents,
              style: Theme.of(context).textTheme.titleSmall),
          for (final row in events)
            _ProgrammeRow(venue: row.$1, item: row.$2, onTap: onTap),
        ],
      ]),
    );
  }
}

class _ProgrammeRow extends StatelessWidget {
  const _ProgrammeRow(
      {required this.venue, required this.item, required this.onTap});
  final PublicVenueProjection venue;
  final PublicVenueItemProjection item;
  final Future<void> Function(PublicVenueProjection, PublicVenueItemProjection)
      onTap;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(item.type == 'exhibition'
            ? Icons.museum_outlined
            : Icons.event_outlined),
        title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(venue.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ProgrammeSourceCredit(credit: item.sourceAttribution),
          ],
        ),
        onTap: () => onTap(venue, item),
      );
}
