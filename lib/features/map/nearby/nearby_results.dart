import 'package:latlong2/latlong.dart';

import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';
import '../filters/map_filter_state.dart';
import '../shared/map_marker_filtering.dart';

/// [artworks] already reflects the map filters. Each visible programme item
/// contributes one more row, even when several share a venue.
({List<PublicVenueProjection> venues, int count}) nearbyResults({
  required List<Artwork> artworks,
  required List<ArtMarker> markers,
  required List<PublicVenueProjection> programmeVenues,
  required LatLng? basePosition,
  required KubusMapFilterState filterState,
  required String searchQuery,
}) {
  if (programmeVenues.isEmpty) {
    return (venues: const <PublicVenueProjection>[], count: artworks.length);
  }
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
                          basePosition,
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
  return (
    venues: List<PublicVenueProjection>.unmodifiable(filtered),
    count: filtered.fold<int>(
        artworks.length, (total, venue) => total + venue.items.length),
  );
}
