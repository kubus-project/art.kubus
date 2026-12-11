import 'dart:async';

import '../../../models/public_venue_projection.dart';
import 'public_programme_flags.dart';

/// Keeps the programme flags of the map true while it stays open.
///
/// The flags come from the venues of the settled viewport ([update]), but what
/// they say changes with the clock: an exhibition opens, an event ends. The
/// tracker therefore recomputes them from the venues it already holds at the
/// next instant one starts or ends, and at least every [maxInterval], without
/// any request.
///
/// It also decides what failed reads do to the flags. A failure keeps them (a
/// dropped connection must not blank the map), but only for one [maxInterval]
/// counted from the first failure: further failures, retries included, do not
/// restart or shorten it, and when it runs out without a successful read the
/// flags are cleared. A flag the map can no longer vouch for is worse than a
/// missing one.
class ProgrammeFlagsTracker {
  ProgrammeFlagsTracker({
    required void Function(Map<String, ProgrammeFlags> flags) onChanged,
    DateTime Function()? now,
    bool Function()? includeEvents,
    bool Function()? includeExhibitions,
    this.maxInterval = const Duration(minutes: 5),
  })  : _onChanged = onChanged,
        _now = now ?? DateTime.now,
        _includeEvents = includeEvents ?? (() => true),
        _includeExhibitions = includeExhibitions ?? (() => true);

  /// The longest the flags are left without being recomputed.
  final Duration maxInterval;

  final void Function(Map<String, ProgrammeFlags> flags) _onChanged;
  final DateTime Function() _now;
  final bool Function() _includeEvents;
  final bool Function() _includeExhibitions;

  Map<String, ProgrammeFlags> _flags = const <String, ProgrammeFlags>{};
  List<PublicVenueProjection> _venues = const <PublicVenueProjection>[];
  Timer? _clockTimer;
  Timer? _failureTimer;
  bool _disposed = false;

  /// The flags as of the last recompute.
  Map<String, ProgrammeFlags> get flags => _flags;

  /// A read succeeded: [venues] are what the settled viewport holds.
  void update(List<PublicVenueProjection> venues) {
    if (_disposed) return;
    _failureTimer?.cancel();
    _failureTimer = null;
    _venues = venues;
    _recompute();
  }

  /// A read failed. See the class comment for what happens to the flags.
  void recordFailure() {
    if (_disposed) return;
    // With no venues held there is nothing to keep or to clear.
    if (_venues.isEmpty) return;
    // The first failure starts the clock; later ones leave it running.
    if (_failureTimer != null) return;
    _failureTimer = Timer(maxInterval, () {
      _failureTimer = null;
      _clear();
    });
  }

  /// Recomputes from the venues already held, at the current time.
  void refresh() {
    if (_disposed) return;
    _recompute();
  }

  void dispose() {
    _disposed = true;
    _clockTimer?.cancel();
    _failureTimer?.cancel();
    _clockTimer = null;
    _failureTimer = null;
  }

  void _clear() {
    _failureTimer?.cancel();
    _failureTimer = null;
    _venues = const <PublicVenueProjection>[];
    _recompute();
  }

  void _recompute() {
    final now = _now();
    final next = programmeFlagsByVenueMarker(
      _venues,
      now: now,
      includeEvents: _includeEvents(),
      includeExhibitions: _includeExhibitions(),
    );
    _scheduleClock(now);
    if (programmeFlagMapsEqual(_flags, next)) return;
    _flags = next;
    _onChanged(next);
  }

  void _scheduleClock(DateTime now) {
    _clockTimer?.cancel();
    _clockTimer = null;
    if (_venues.isEmpty) return;
    var delay = maxInterval;
    final boundary = nextProgrammeBoundary(_venues, now: now);
    if (boundary != null) {
      final until = boundary.difference(now);
      if (until < delay) delay = until;
    }
    // Never spin: a boundary that is already due is picked up a second later.
    if (delay < const Duration(seconds: 1)) {
      delay = const Duration(seconds: 1);
    }
    _clockTimer = Timer(delay, () {
      _clockTimer = null;
      if (!_disposed) _recompute();
    });
  }
}
