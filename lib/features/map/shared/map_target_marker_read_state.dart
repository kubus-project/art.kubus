import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';

/// Keeps target-only marker reads separate from the records Nearby may list.
/// A later target request supersedes every earlier target response, while a
/// successful read of the shown view can confirm records for Nearby.
class MapTargetMarkerReadState {
  int _latestTargetRead = 0;
  final Map<String, String?> _targetOnlyMarkers = <String, String?>{};
  final Set<String> _targetOnlyArtworkIds = <String>{};
  final Set<String> _confirmedViewMarkerIds = <String>{};
  final Set<String> _confirmedViewArtworkIds = <String>{};

  int beginTargetRead() => ++_latestTargetRead;

  void supersedeOutstandingTargetRead() => _latestTargetRead++;

  bool isLatestTargetRead(int request) => request == _latestTargetRead;

  /// Target results remain on the map, but are withheld from Nearby unless the
  /// same marker was already part of the list for the shown view.
  bool recordTargetMarkers(
    Iterable<ArtMarker> markers, {
    Iterable<ArtMarker> alreadyNearby = const <ArtMarker>[],
    Set<String> alreadyNearbyArtworkIds = const <String>{},
  }) {
    final nearbyIds = <String>{
      ..._confirmedViewMarkerIds,
      for (final marker in alreadyNearby) marker.id,
    };
    var changed = false;
    for (final marker in markers) {
      if (marker.id.isEmpty || nearbyIds.contains(marker.id)) continue;
      final artworkId = marker.artworkId?.trim();
      final relatedArtworkId =
          artworkId == null || artworkId.isEmpty ? null : artworkId;
      if (!_targetOnlyMarkers.containsKey(marker.id)) {
        _targetOnlyMarkers[marker.id] = relatedArtworkId;
        if (relatedArtworkId != null &&
            !alreadyNearbyArtworkIds.contains(relatedArtworkId) &&
            !_confirmedViewArtworkIds.contains(relatedArtworkId)) {
          _targetOnlyArtworkIds.add(relatedArtworkId);
        }
        changed = true;
      }
    }
    return changed;
  }

  /// Blocks artwork hydration started by a superseded target from entering
  /// Nearby. The corresponding markers are still dropped by the screen.
  bool recordSupersededTargetArtworks(
    Iterable<ArtMarker> markers, {
    Set<String> alreadyNearbyArtworkIds = const <String>{},
  }) {
    var changed = false;
    for (final marker in markers) {
      final artworkId = marker.artworkId?.trim();
      if (artworkId != null &&
          artworkId.isNotEmpty &&
          !alreadyNearbyArtworkIds.contains(artworkId) &&
          !_confirmedViewArtworkIds.contains(artworkId) &&
          !_confirmedViewMarkerIds.contains(marker.id)) {
        changed = _targetOnlyArtworkIds.add(artworkId) || changed;
      }
    }
    return changed;
  }

  /// Promotes records returned by a successful read that still answers the
  /// shown viewport or near-me scope.
  bool confirmViewRead(Iterable<ArtMarker> markers) {
    _confirmedViewMarkerIds.clear();
    _confirmedViewArtworkIds.clear();
    var changed = false;
    for (final marker in markers) {
      if (marker.id.isNotEmpty) _confirmedViewMarkerIds.add(marker.id);
      final wasTargetOnly = _targetOnlyMarkers.containsKey(marker.id);
      final targetArtworkId = _targetOnlyMarkers.remove(marker.id);
      if (wasTargetOnly) changed = true;
      if (targetArtworkId != null) {
        changed = _targetOnlyArtworkIds.remove(targetArtworkId) || changed;
      }
      final artworkId = marker.artworkId?.trim();
      if (artworkId != null && artworkId.isNotEmpty) {
        _confirmedViewArtworkIds.add(artworkId);
        changed = _targetOnlyArtworkIds.remove(artworkId) || changed;
      }
    }
    return changed;
  }

  List<ArtMarker> markersForNearby(Iterable<ArtMarker> markers) =>
      List<ArtMarker>.unmodifiable(
        markers.where((marker) => !_targetOnlyMarkers.containsKey(marker.id)),
      );

  List<Artwork> artworksForNearby(Iterable<Artwork> artworks) =>
      List<Artwork>.unmodifiable(artworks.where((artwork) {
        final markerId = artwork.arMarkerId?.trim();
        if (_targetOnlyArtworkIds.contains(artwork.id)) return false;
        if (markerId == null || !_targetOnlyMarkers.containsKey(markerId)) {
          return true;
        }
        return _targetOnlyMarkers[markerId] == artwork.id;
      }));

  List<PublicVenueProjection> venuesForNearby(
    Iterable<PublicVenueProjection> venues,
  ) =>
      List<PublicVenueProjection>.unmodifiable(
        venues.where(
          (venue) => !_targetOnlyMarkers.containsKey(venue.markerId),
        ),
      );
}
