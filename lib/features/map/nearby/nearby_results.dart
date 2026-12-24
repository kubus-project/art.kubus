import 'package:latlong2/latlong.dart';

import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';
import '../filters/map_filter_state.dart';
import '../shared/map_marker_filtering.dart';

/// [artworks] already reflects the map filters. Each visible programme item
/// contributes one more row, even when several share a venue, and so does each
/// marker the filters keep that no work and no programme row stands for: a
/// gallery with nothing on is on the map, so it is in the list.
/// [allArtworks] is the unfiltered list: it says what a marker's work is, also
/// when the filters have dropped that work from [artworks].
({List<PublicVenueProjection> venues, List<ArtMarker> places, int count})
    nearbyResults({
  required List<Artwork> artworks,
  required List<Artwork> allArtworks,
  required List<ArtMarker> markers,
  required List<PublicVenueProjection> programmeVenues,
  required LatLng? basePosition,
  required KubusMapFilterState filterState,
  required String searchQuery,
}) {
  final markersById = <String, ArtMarker>{
    for (final marker in markers) marker.id: marker,
  };
  final context = KubusMapFilterContext(
    state: filterState,
    query: '',
    basePosition: basePosition,
    strictNearMeWithoutBase: true,
  );
  bool passes(ArtMarker marker, KubusMapFilterContext context) =>
      mapMarkerMatchesFilters(
        marker: marker,
        context: context,
        isDiscovered: (candidate) => allArtworks.any(
          (artwork) =>
              artwork.id == candidate.artworkId && artwork.isDiscovered,
        ),
        isFavorite: (candidate) => allArtworks.any(
          (artwork) =>
              artwork.id == candidate.artworkId &&
              (artwork.isFavoriteByCurrentUser || artwork.isFavorite),
        ),
        isArCapable: (candidate) =>
            defaultMarkerIsArCapable(candidate) ||
            allArtworks.any(
              (artwork) =>
                  artwork.id == candidate.artworkId && artwork.arEnabled,
            ),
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
        : passes(marker, context);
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
  final listed = <String?>{
    for (final artwork in artworks) ...[artwork.id, artwork.arMarkerId],
  }..remove(null);
  final programmed = {for (final venue in filtered) venue.markerId};
  final searched = KubusMapFilterContext(
    state: filterState,
    query: searchQuery,
    basePosition: basePosition,
    strictNearMeWithoutBase: true,
  );
  final places = markers
      .where((marker) =>
          !programmed.contains(marker.id) &&
          !listed.contains(marker.id) &&
          !listed.contains(marker.artworkId) &&
          passes(marker, searched))
      .toList();
  if (basePosition != null) {
    places.sort((a, b) => a
        .getDistanceFrom(basePosition)
        .compareTo(b.getDistanceFrom(basePosition)));
  }
  return (
    venues: List<PublicVenueProjection>.unmodifiable(filtered),
    places: List<ArtMarker>.unmodifiable(places),
    count: filtered.fold<int>(artworks.length + places.length,
        (total, venue) => total + venue.items.length),
  );
}

/// "N nearby" on a marker's card: the records near it, never [selected] itself
/// (R63.3). The Near list and its count keep the selected one.
int nearbyOthersCount({
  required ArtMarker selected,
  required List<Artwork> artworks,
  required List<Artwork> allArtworks,
  required List<ArtMarker> markers,
  required List<PublicVenueProjection> programmeVenues,
  required LatLng? basePosition,
  required KubusMapFilterState filterState,
  required String searchQuery,
}) {
  final workId = selected.artworkId ?? '';
  final subjectId = selected.subjectId ?? '';
  return nearbyResults(
    artworks: [
      for (final artwork in artworks)
        if (artwork.id != workId && artwork.arMarkerId != selected.id) artwork,
    ],
    allArtworks: allArtworks,
    markers: [
      for (final marker in markers)
        if (marker.id != selected.id &&
            (workId.isEmpty || marker.artworkId != workId))
          marker,
    ],
    programmeVenues: [
      for (final venue in programmeVenues)
        if (venue.markerId != selected.id)
          PublicVenueProjection(
            markerId: venue.markerId,
            institutionId: venue.institutionId,
            name: venue.name,
            latitude: venue.latitude,
            longitude: venue.longitude,
            items: [
              for (final item in venue.items)
                if (item.id != subjectId) item,
            ],
          ),
    ],
    basePosition: basePosition,
    filterState: filterState,
    searchQuery: searchQuery,
  ).count;
}
