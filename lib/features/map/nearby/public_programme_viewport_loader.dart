import 'dart:async';

import '../../../models/public_venue_projection.dart';
import '../../../utils/geo_bounds.dart';

/// Coalesces settled viewport programme reads and permits retry after failure.
///
/// Only successfully returned bounds are remembered. A failed request clears
/// its in-flight marker, so reopening the same nearby panel can try again.
///
/// Camera idles arrive in bursts (a fling, a zoom animation, a recentre that
/// ends in several idles). [scheduleLoad] waits for [debounce] after the last
/// one before it even measures the viewport, so a burst is one request. A
/// request that a newer one has superseded is dropped before it is sent:
/// [isSuperseded] lets a paged fetch stop between pages, and a scheduled load
/// that was replaced never starts. (A request already on the wire cannot be
/// cancelled; its result is ignored.)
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

  /// How long a settled camera is waited for before the programme is read.
  static const Duration defaultDebounce = Duration(milliseconds: 400);

  Timer? _debounceTimer;
  int _scheduleSerial = 0;
  bool _disposed = false;

  GeoBounds? _loadedBounds;
  GeoBounds? _inFlightBounds;
  int _requestId = 0;

  /// Reads the viewport [debounce] after the last call. [resolveBounds]
  /// measures the viewport when the wait is over, so a burst of idles costs one
  /// measurement and at most one request. A later call replaces an earlier one
  /// that has not started yet.
  void scheduleLoad(
    Future<GeoBounds?> Function() resolveBounds, {
    Duration debounce = defaultDebounce,
  }) {
    if (_disposed) return;
    _debounceTimer?.cancel();
    final serial = ++_scheduleSerial;
    _debounceTimer = Timer(debounce, () async {
      _debounceTimer = null;
      final bounds = await resolveBounds();
      if (_disposed || serial != _scheduleSerial || bounds == null) return;
      await load(bounds);
    });
  }

  /// Whether the request for [bounds] has been replaced by a newer one (or has
  /// finished). A paged fetch asks this before each further page.
  bool isSuperseded(GeoBounds bounds) => _disposed || _inFlightBounds != bounds;

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _requestId += 1;
  }

  Future<bool> load(GeoBounds bounds) async {
    if (_disposed) return false;
    // An immediate load makes a waiting scheduled one redundant.
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _scheduleSerial += 1;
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
