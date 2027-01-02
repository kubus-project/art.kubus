import '../../models/art_marker.dart';

class MapPendingSelectionRestore {
  ArtMarker? _marker;

  void remember(ArtMarker? marker) => _marker = marker;

  ArtMarker? selectionChanged(String? markerId) {
    if (_marker?.id == markerId) return null;
    return clear();
  }

  ArtMarker? delete(String markerId) {
    if (_marker?.id != markerId) return null;
    return clear();
  }

  ArtMarker? clear() {
    final marker = _marker;
    _marker = null;
    return marker;
  }

  ({ArtMarker marker, bool loaded})? resolve(
    Iterable<ArtMarker> loadedMarkers,
  ) {
    final pending = clear();
    if (pending == null) return null;
    for (final marker in loadedMarkers) {
      if (marker.id == pending.id) return (marker: marker, loaded: true);
    }
    return (marker: pending, loaded: false);
  }
}
