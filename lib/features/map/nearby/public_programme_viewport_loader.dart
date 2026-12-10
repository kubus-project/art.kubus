import '../../../models/public_venue_projection.dart';
import '../../../utils/geo_bounds.dart';

/// Coalesces settled viewport programme reads and permits retry after failure.
///
/// Only successfully returned bounds are remembered. A failed request clears
/// its in-flight marker, so reopening the same nearby panel can try again.
class PublicProgrammeViewportLoader {
  PublicProgrammeViewportLoader({
    required Future<List<PublicVenueProjection>> Function(GeoBounds bounds)
        fetch,
    required void Function(List<PublicVenueProjection> venues) onLoaded,
    void Function()? onLoading,
    void Function(Object error)? onFailure,
  })  : _fetch = fetch,
        _onLoaded = onLoaded,
        _onLoading = onLoading,
        _onFailure = onFailure;

  final Future<List<PublicVenueProjection>> Function(GeoBounds bounds) _fetch;
  final void Function(List<PublicVenueProjection> venues) _onLoaded;
  final void Function()? _onLoading;
  final void Function(Object error)? _onFailure;

  GeoBounds? _loadedBounds;
  GeoBounds? _inFlightBounds;
  int _requestId = 0;

  Future<bool> load(GeoBounds bounds) async {
    if (bounds == _loadedBounds || bounds == _inFlightBounds) return false;
    final requestId = ++_requestId;
    _inFlightBounds = bounds;
    _loadedBounds = null;
    _onLoading?.call();
    try {
      final venues = await _fetch(bounds);
      if (requestId != _requestId) return false;
      _loadedBounds = bounds;
      _onLoaded(venues);
      return true;
    } catch (error) {
      if (requestId == _requestId) _onFailure?.call(error);
      return false;
    } finally {
      if (requestId == _requestId) _inFlightBounds = null;
    }
  }
}
