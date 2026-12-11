import 'dart:async';
import 'dart:math' as math;

import '../../../config/config.dart';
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
/// A read that stopped short is remembered for [truncatedMemory] only, for the
/// area it asked about: a pan inside it costs nothing for that minute, instead
/// of up to five requests on every settle. It still never counts as a complete
/// read.
///
/// A viewport the venue read refuses (wider than its limits, even without the
/// margin) is never sent and never remembered as read: the flags are cleared,
/// as at world scale, and a later viewport inside it is read like any other.
///
/// A request that a newer one has superseded is dropped before it is sent, and
/// a paged fetch can stop between pages ([ProgrammeReadControl.isSuperseded]).
/// A request already on the wire cannot be cancelled; its result is ignored.
///
/// A failed read is retried without waiting for the camera to move: after
/// [retryDelays] in turn (15 s, then 60 s), through the same debounced path
/// and with the viewport as it is then, and then it waits for the next idle. A
/// new idle or load starts the count again; a read that succeeds ends it.
///
/// While the map is hidden (another tab or route on top, or the app in the
/// background) the loader is [suspend]ed: it schedules nothing, sends nothing
/// and retries nothing, a read on the wire is dropped, and what was read is
/// forgotten. [resume] lifts that; the screen then schedules one read of the
/// viewport it finds.
class PublicProgrammeViewportLoader {
  PublicProgrammeViewportLoader({
    required Future<List<PublicVenueProjection>> Function(
      GeoBounds bounds,
      ProgrammeReadControl read,
    ) fetch,
    required void Function(List<PublicVenueProjection> venues) onLoaded,
    void Function()? onLoading,
    void Function(Object error)? onFailure,
    this.retryDelays = defaultRetryDelays,
    this.truncatedMemory = defaultTruncatedMemory,
  })  : _fetch = fetch,
        _onLoaded = onLoaded,
        _onLoading = onLoading,
        _onFailure = onFailure;

  /// The waits before each retry of a failed read; none after the last.
  final List<Duration> retryDelays;

  /// How long a truncated read is remembered for the area it asked about.
  final Duration truncatedMemory;

  final Future<List<PublicVenueProjection>> Function(
    GeoBounds bounds,
    ProgrammeReadControl read,
  ) _fetch;
  final void Function(List<PublicVenueProjection> venues) _onLoaded;
  final void Function()? _onLoading;
  final void Function(Object error)? _onFailure;

  /// How long a settled camera is waited for before the programme is read.
  static const Duration defaultDebounce = Duration(milliseconds: 400);

  /// The waits before the first and the second retry of a failed read.
  static const List<Duration> defaultRetryDelays = <Duration>[
    Duration(seconds: 15),
    Duration(seconds: 60),
  ];

  /// How long a read that stopped short is remembered.
  static const Duration defaultTruncatedMemory = Duration(seconds: 60);

  /// How much of the viewport's width and height is added on each side.
  static const double viewportPadding = 0.35;

  /// Smaller than the route's limit by this much, so floating point rounding
  /// can never take a padded side over it (the route rejects any excess).
  static const double _limitSlack = 1e-6;

  Timer? _debounceTimer;
  Timer? _truncatedTimer;
  int _scheduleSerial = 0;
  int _retryAttempt = 0;
  bool _disposed = false;
  bool _suspended = false;

  /// A scheduled idle (or retry) is waiting or being measured, and has not yet
  /// reached [_load]. A failing read must not push such an idle back.
  bool _scheduledPending = false;

  GeoBounds? _loadedBounds;
  GeoBounds? _truncatedBounds;
  GeoBounds? _inFlightBounds;
  int _requestId = 0;

  /// Whether the venue read answers [bounds] at all: the one test the service
  /// guard also uses, so a box it would refuse is never taken as read here.
  static bool isReadable(GeoBounds bounds) =>
      isPublicVenueBoundsReadable(bounds);

  /// [viewport] with its margin: [viewportPadding] on each side, held to what
  /// the venue read accepts ([kPublicVenueMaxLatitudeSpan] and
  /// [kPublicVenueMaxLongitudeSpan]), with a hair to spare for rounding. A
  /// viewport that already fills the limit is read as it is. A dateline crossing
  /// is left alone, as the marker load leaves it.
  static GeoBounds paddedViewport(GeoBounds viewport) {
    if (viewport.crossesDateline) return viewport;
    final latSpan = viewport.north - viewport.south;
    final lngSpan = viewport.east - viewport.west;
    if (!latSpan.isFinite || !lngSpan.isFinite) return viewport;
    final latPad = math.max(
      0.0,
      math.min(
        latSpan * viewportPadding,
        (kPublicVenueMaxLatitudeSpan - latSpan) / 2 - _limitSlack,
      ),
    );
    final lngPad = math.max(
      0.0,
      math.min(
        lngSpan * viewportPadding,
        (kPublicVenueMaxLongitudeSpan - lngSpan) / 2 - _limitSlack,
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
    if (_disposed || _suspended) return;
    _retryAttempt = 0;
    _schedule(resolveViewport, debounce);
  }

  void _schedule(
    Future<GeoBounds?> Function() resolveViewport,
    Duration debounce,
  ) {
    if (_disposed || _suspended) return;
    _debounceTimer?.cancel();
    final serial = ++_scheduleSerial;
    _scheduledPending = true;
    _debounceTimer = Timer(debounce, () async {
      _debounceTimer = null;
      final viewport = await resolveViewport();
      if (_disposed || _suspended || serial != _scheduleSerial) return;
      // This idle is done with, whether or not it has a viewport to read.
      _scheduledPending = false;
      if (viewport == null) return;
      await _load(viewport, resolveViewport);
    });
  }

  /// Whether the loader is suspended (see the class comment).
  bool get isSuspended => _suspended;

  /// The map is hidden: stops everything. A waiting idle, a pending retry and
  /// the wait of a viewport being measured are cancelled; a read on the wire is
  /// treated as superseded and its result ignored; what was read is forgotten,
  /// so [resume] followed by a schedule reads again. Safe to call repeatedly.
  void suspend() {
    if (_disposed || _suspended) return;
    _suspended = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _scheduleSerial += 1;
    _scheduledPending = false;
    _retryAttempt = 0;
    _requestId += 1;
    _inFlightBounds = null;
    _loadedBounds = null;
    _forgetTruncated();
  }

  /// The map is visible again. True when the loader had been suspended, so the
  /// caller knows to schedule the one read of the current viewport.
  bool resume() {
    if (_disposed || !_suspended) return false;
    _suspended = false;
    return true;
  }

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _forgetTruncated();
    _requestId += 1;
  }

  /// Forgets what has been read, so the next idle or load reads again (a read
  /// on its way is left to finish). The flags the map holds are not touched.
  void invalidate() {
    _loadedBounds = null;
    _forgetTruncated();
  }

  void _forgetTruncated() {
    _truncatedTimer?.cancel();
    _truncatedTimer = null;
    _truncatedBounds = null;
  }

  /// Reads the programme of [viewport] now, unless the last complete read (or
  /// the one on its way) already covers it. True when a read finished and was
  /// taken.
  Future<bool> load(GeoBounds viewport) {
    if (_disposed || _suspended) return Future<bool>.value(false);
    _retryAttempt = 0;
    return _load(viewport, () async => viewport);
  }

  Future<bool> _load(
    GeoBounds viewport,
    Future<GeoBounds?> Function() resolveViewport,
  ) async {
    if (_disposed || _suspended) return false;
    // An immediate load makes a waiting scheduled one redundant.
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _scheduleSerial += 1;
    _scheduledPending = false;
    final loaded = _loadedBounds;
    if (loaded != null && MapViewportUtils.containsBounds(loaded, viewport)) {
      return false;
    }
    final truncated = _truncatedBounds;
    if (truncated != null &&
        MapViewportUtils.containsBounds(truncated, viewport)) {
      return false;
    }
    final inFlight = _inFlightBounds;
    if (inFlight != null &&
        MapViewportUtils.containsBounds(inFlight, viewport)) {
      return false;
    }
    final bounds = paddedViewport(viewport);
    if (!isReadable(bounds)) {
      // Nothing is asked and nothing is remembered as read, so a view inside
      // this one still gets its read. A read on its way is dropped.
      _requestId += 1;
      _inFlightBounds = null;
      _loadedBounds = null;
      _forgetTruncated();
      _notifyLoaded(const <PublicVenueProjection>[]);
      return false;
    }
    final requestId = ++_requestId;
    final read = ProgrammeReadControl(
      () => _disposed || requestId != _requestId,
    );
    _inFlightBounds = bounds;
    _loadedBounds = null;
    _forgetTruncated();
    _notifyReceiver('onLoading', () => _onLoading?.call());
    final List<PublicVenueProjection> venues;
    try {
      venues = await _fetch(bounds, read);
    } catch (error) {
      if (requestId == _requestId) {
        _notifyReceiver('onFailure', () => _onFailure?.call(error));
        _scheduleRetry(resolveViewport);
      }
      return false;
    } finally {
      if (requestId == _requestId) _inFlightBounds = null;
    }
    if (requestId != _requestId) return false;
    _retryAttempt = 0;
    if (read.truncated) {
      // Shown, but not covering: remembered for a short while only.
      _truncatedBounds = bounds;
      _truncatedTimer = Timer(truncatedMemory, _forgetTruncated);
    } else {
      _loadedBounds = bounds;
    }
    _notifyLoaded(venues);
    return true;
  }

  void _notifyLoaded(List<PublicVenueProjection> venues) =>
      _notifyReceiver('onLoaded', () => _onLoaded(venues));

  /// A throw in a receiver is the receiver's fault, not a failed read: it is
  /// logged and nothing else (no failure report, no skipped retry, no area
  /// left marked as in flight).
  void _notifyReceiver(String name, void Function() call) {
    try {
      call();
    } catch (error) {
      AppConfig.debugPrint(
        'PublicProgrammeViewportLoader: $name threw: $error',
      );
    }
  }

  /// A failed read tries again after the next of [retryDelays], with the
  /// viewport as it is by then; any idle or load in between replaces it. None
  /// is set when an idle is already waiting: that one reads the newer view
  /// sooner than a retry would.
  void _scheduleRetry(Future<GeoBounds?> Function() resolveViewport) {
    if (_disposed || _suspended || _scheduledPending) return;
    if (_retryAttempt >= retryDelays.length) return;
    _schedule(resolveViewport, retryDelays[_retryAttempt]);
    _retryAttempt += 1;
  }
}
