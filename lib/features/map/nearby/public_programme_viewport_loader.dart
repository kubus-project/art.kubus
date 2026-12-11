import 'dart:async';
import 'dart:math' as math;

import '../../../models/public_venue_projection.dart';
import '../../../utils/geo_bounds.dart';
import '../../../utils/map_viewport_utils.dart';

/// What a viewport read can tell the code that performs it, and be told by it.
///
/// It is bound to one request: [isSuperseded] turns true when a newer request
/// (or a dispose) has replaced it, whatever area either one covers, so a
/// paged fetch can stop between pages.
class ProgrammeReadControl {
  ProgrammeReadControl(this._isSuperseded);

  final bool Function() _isSuperseded;
  bool _truncated = false;

  /// Whether this read has been replaced by a newer one (or the loader is
  /// gone). A paged fetch asks before each further page.
  bool get isSuperseded => _isSuperseded();

  /// Whether the fetch stopped before it had every venue of its area.
  bool get truncated => _truncated;

  /// The fetch calls this when it had to stop short (a page ceiling).
  void markTruncated() => _truncated = true;
}

/// Coalesces settled viewport programme reads and permits retry after failure.
///
/// Camera idles arrive in bursts (a fling, a zoom animation, a recentre that
/// ends in several idles). [scheduleLoad] waits for [debounce] after the last
/// one before it even measures the viewport, so a burst is one request.
///
/// The read covers the viewport plus a margin ([viewportPadding], the same idea
/// as the marker load's padded bounds), so a small pan reveals institutions
/// whose flags are already there. A viewport that lies inside the area of the
/// last complete read costs no request at all. A read that stopped short
/// ([ProgrammeReadControl.markTruncated]) is never taken as covering anything.
///
/// A request that a newer one has superseded is dropped before it is sent, and
/// a paged fetch can stop between pages ([ProgrammeReadControl.isSuperseded]).
/// A request already on the wire cannot be cancelled; its result is ignored.
class PublicProgrammeViewportLoader {
  PublicProgrammeViewportLoader({
    required Future<List<PublicVenueProjection>> Function(
      GeoBounds bounds,
      ProgrammeReadControl read,
    ) fetch,
    required void Function(List<PublicVenueProjection> venues) onLoaded,
    void Function()? onLoading,
    void Function(Object error)? onFailure,
  })  : _fetch = fetch,
        _onLoaded = onLoaded,
        _onLoading = onLoading,
        _onFailure = onFailure;

  final Future<List<PublicVenueProjection>> Function(
    GeoBounds bounds,
    ProgrammeReadControl read,
  ) _fetch;
  final void Function(List<PublicVenueProjection> venues) _onLoaded;
  final void Function()? _onLoading;
  final void Function(Object error)? _onFailure;

  /// How long a settled camera is waited for before the programme is read.
  static const Duration defaultDebounce = Duration(milliseconds: 400);

  /// How much of the viewport's width and height is added on each side.
  static const double viewportPadding = 0.35;

  Timer? _debounceTimer;
  int _scheduleSerial = 0;
  bool _disposed = false;

  GeoBounds? _loadedBounds;
  GeoBounds? _inFlightBounds;
  int _requestId = 0;

  /// [viewport] with its margin: [viewportPadding] on each side, held to what
  /// the venue read accepts ([kPublicVenueMaxLatitudeSpan] and
  /// [kPublicVenueMaxLongitudeSpan]). A viewport that already fills the limit
  /// is read as it is. A dateline crossing is left alone, as the marker load
  /// leaves it.
  static GeoBounds paddedViewport(GeoBounds viewport) {
    if (viewport.crossesDateline) return viewport;
    final latSpan = viewport.north - viewport.south;
    final lngSpan = viewport.east - viewport.west;
    if (!latSpan.isFinite || !lngSpan.isFinite) return viewport;
    final latPad = math.max(
      0.0,
      math.min(
        latSpan * viewportPadding,
        (kPublicVenueMaxLatitudeSpan - latSpan) / 2,
      ),
    );
    final lngPad = math.max(
      0.0,
      math.min(
        lngSpan * viewportPadding,
        (kPublicVenueMaxLongitudeSpan - lngSpan) / 2,
      ),
    );
    return GeoBounds(
      south: (viewport.south - latPad).clamp(-90.0, 90.0).toDouble(),
      north: (viewport.north + latPad).clamp(-90.0, 90.0).toDouble(),
      west: (viewport.west - lngPad).clamp(-180.0, 180.0).toDouble(),
      east: (viewport.east + lngPad).clamp(-180.0, 180.0).toDouble(),
    );
  }

  /// Reads the viewport [debounce] after the last call. [resolveViewport]
  /// measures the viewport when the wait is over, so a burst of idles costs one
  /// measurement and at most one request. A later call replaces an earlier one
  /// that has not started yet.
  void scheduleLoad(
    Future<GeoBounds?> Function() resolveViewport, {
    Duration debounce = defaultDebounce,
  }) {
    if (_disposed) return;
    _debounceTimer?.cancel();
    final serial = ++_scheduleSerial;
    _debounceTimer = Timer(debounce, () async {
      _debounceTimer = null;
      final viewport = await resolveViewport();
      if (_disposed || serial != _scheduleSerial || viewport == null) return;
      await load(viewport);
    });
  }

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _requestId += 1;
  }

  /// Reads the programme of [viewport] now, unless the last complete read (or
  /// the one on its way) already covers it. True when a read finished and was
  /// taken.
  Future<bool> load(GeoBounds viewport) async {
    if (_disposed) return false;
    // An immediate load makes a waiting scheduled one redundant.
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _scheduleSerial += 1;
    final loaded = _loadedBounds;
    if (loaded != null && MapViewportUtils.containsBounds(loaded, viewport)) {
      return false;
    }
    final inFlight = _inFlightBounds;
    if (inFlight != null &&
        MapViewportUtils.containsBounds(inFlight, viewport)) {
      return false;
    }
    final bounds = paddedViewport(viewport);
    final requestId = ++_requestId;
    final read = ProgrammeReadControl(
      () => _disposed || requestId != _requestId,
    );
    _inFlightBounds = bounds;
    _loadedBounds = null;
    _onLoading?.call();
    try {
      final venues = await _fetch(bounds, read);
      if (requestId != _requestId) return false;
      // A read that stopped short is shown but not remembered as covering.
      if (!read.truncated) _loadedBounds = bounds;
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
