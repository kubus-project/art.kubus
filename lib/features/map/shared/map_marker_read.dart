import '../filters/map_filter_state.dart';
import '../../../utils/geo_bounds.dart';
import '../../../utils/map_viewport_utils.dart';

/// What the map may truthfully say about its latest marker read.
enum MapMarkerRead {
  /// A read is running, or none has finished yet.
  reading,

  /// The latest read did not bring the places.
  failed,

  /// The view is too wide to list places: the map draws counted groups.
  overview,

  /// "Near me" is chosen and the location could not be had: nothing is near.
  noLocation,

  /// A read finished; an empty result really means nothing is there.
  done,
}

/// Whether a marker read asked for under [asked] still answers what [now] asks:
/// the records of the view, or those around the person within a radius. An
/// answer to anything else brings records, but changes none of the marks.
bool isMapReadStillAsked(KubusMapFilterState asked, KubusMapFilterState now) =>
    asked.scope == now.scope &&
    (now.scope == KubusMapScope.currentViewport ||
        asked.nearMeRadiusKm == now.nearMeRadiusKm);

/// One marker read and the area and density it was asked to cover.
class MapMarkerReadTicket {
  const MapMarkerReadTicket({
    required this.generation,
    required this.filters,
    this.viewportBounds,
    this.zoomBucket,
  });

  final int generation;
  final KubusMapFilterState filters;
  final GeoBounds? viewportBounds;
  final int? zoomBucket;
}

/// Holds the visible read in the waiting state until the newest request for
/// the current scope, radius and viewport area receives its own answer. Both
/// map layouts use the same matching rule.
class MapMarkerReadGate {
  int _generation = 0;
  MapMarkerReadTicket? _waitingFor;

  bool get isWaiting => _waitingFor != null;

  MapMarkerReadTicket waitFor(KubusMapFilterState filters) => _issue(filters);

  MapMarkerReadTicket begin(
    KubusMapFilterState filters, {
    GeoBounds? viewportBounds,
    int? zoomBucket,
  }) =>
      _issue(
        filters,
        viewportBounds: viewportBounds,
        zoomBucket: zoomBucket,
      );

  MapMarkerReadTicket _issue(
    KubusMapFilterState filters, {
    GeoBounds? viewportBounds,
    int? zoomBucket,
  }) {
    final request = MapMarkerReadTicket(
      generation: ++_generation,
      filters: filters,
      viewportBounds: viewportBounds,
      zoomBucket: zoomBucket,
    );
    _waitingFor = request;
    return request;
  }

  /// Whether nothing was asked for after [request] and it is still unanswered.
  bool isNewest(MapMarkerReadTicket request) =>
      _waitingFor?.generation == request.generation;

  /// Whether this is still the newest read and it covers the current view.
  /// A small pan remains valid while the visible bounds stay inside the area
  /// that was requested at the same marker-density bucket.
  bool isNewestFor(
    MapMarkerReadTicket request,
    KubusMapFilterState current, {
    GeoBounds? currentViewportBounds,
    int? currentZoomBucket,
  }) {
    final waitingFor = _waitingFor;
    if (waitingFor?.generation != request.generation ||
        !isMapReadStillAsked(request.filters, current)) {
      return false;
    }
    if (request.filters.scope != KubusMapScope.currentViewport) return true;

    final requestedBounds = request.viewportBounds;
    final requestedZoomBucket = request.zoomBucket;
    // A map that cannot say what it shows cannot contradict its newest answer.
    if (requestedBounds == null || currentViewportBounds == null) return true;
    return (requestedZoomBucket == null ||
            currentZoomBucket == null ||
            currentZoomBucket == requestedZoomBucket) &&
        MapViewportUtils.containsBounds(requestedBounds, currentViewportBounds);
  }

  /// Clears only when [request] is the newest read for the current view.
  bool complete(
    MapMarkerReadTicket request,
    KubusMapFilterState current, {
    GeoBounds? currentViewportBounds,
    int? currentZoomBucket,
  }) {
    if (!isNewestFor(
      request,
      current,
      currentViewportBounds: currentViewportBounds,
      currentZoomBucket: currentZoomBucket,
    )) {
      return false;
    }
    _waitingFor = null;
    return true;
  }
}

MapMarkerRead resolveMapMarkerRead({
  required bool loading,
  bool pending = false,
  required bool readingNear,
  required KubusMapScope scope,
  required bool failed,
  required bool hasRead,
  bool overview = false,
  bool noLocation = false,
}) {
  if (noLocation) return MapMarkerRead.noLocation;
  if (pending) return MapMarkerRead.reading;
  final loadingAnswersScope = readingNear == (scope == KubusMapScope.nearMe);
  if (loading && loadingAnswersScope) return MapMarkerRead.reading;
  if (failed) return MapMarkerRead.failed;
  if (!hasRead) return MapMarkerRead.reading;
  return overview ? MapMarkerRead.overview : MapMarkerRead.done;
}
