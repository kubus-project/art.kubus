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
/// flags are cleared (and [onExpired] is told, so the map can read again). A
/// flag the map can no longer vouch for is worse than a missing one.
///
/// While the map is hidden the tracker is [suspend]ed: no timer runs and
/// nothing is reported, so a hidden map redraws no marker. [resume] recomputes
/// from the venues held and re-arms what was cancelled.
class ProgrammeFlagsTracker {
  ProgrammeFlagsTracker({
    required void Function(Map<String, ProgrammeFlags> flags) onChanged,
    void Function()? onExpired,
    DateTime Function()? now,
    bool Function()? includeEvents,
    bool Function()? includeExhibitions,
    this.maxInterval = const Duration(minutes: 5),
  })  : _onChanged = onChanged,
        _onExpired = onExpired,
        _now = now ?? DateTime.now,
        _includeEvents = includeEvents ?? (() => true),
        _includeExhibitions = includeExhibitions ?? (() => true);

  /// The longest the flags are left without being recomputed.
  final Duration maxInterval;

  final void Function(Map<String, ProgrammeFlags> flags) _onChanged;
  final void Function()? _onExpired;
  final DateTime Function() _now;
  final bool Function() _includeEvents;
  final bool Function() _includeExhibitions;

  Map<String, ProgrammeFlags> _flags = const <String, ProgrammeFlags>{};
  Map<String, String> _institutionProgrammeIds = const <String, String>{};
  DateTime? _lastReadAt;
  List<PublicVenueProjection> _venues = const <PublicVenueProjection>[];
  Timer? _clockTimer;
  Timer? _failureTimer;
  DateTime? _failureStartedAt;
  bool _disposed = false;
  bool _suspended = false;

  /// The flags as of the last recompute.
  Map<String, ProgrammeFlags> get flags => _flags;

  /// The ids of the programme items counted in [flags], each with the id of
  /// the institution marker carrying its flag: their own markers, if any, are
  /// left off the map.
  Map<String, String> get institutionProgrammeIds => _institutionProgrammeIds;

  /// Whether the last successful read is older than [maxInterval] (or there has
  /// been none): what the flags say may have moved on without the map knowing.
  bool get isStale {
    final readAt = _lastReadAt;
    return readAt == null || _now().difference(readAt) > maxInterval;
  }

  /// A read succeeded: [venues] are what the settled viewport holds.
  void update(List<PublicVenueProjection> venues) {
    if (_disposed || _suspended) return;
    _failureTimer?.cancel();
    _failureTimer = null;
    _failureStartedAt = null;
    _venues = venues;
    _lastReadAt = _now();
    _recompute();
  }

  /// A read failed. See the class comment for what happens to the flags.
  void recordFailure() {
    if (_disposed || _suspended) return;
    // With no venues held there is nothing to keep or to clear.
    if (_venues.isEmpty) return;
    // The first failure starts the clock; later ones leave it running.
    if (_failureTimer != null) return;
    _failureStartedAt = _now();
    _armFailureTimer(maxInterval);
  }

  void _armFailureTimer(Duration after) {
    _failureTimer = Timer(after, () {
      _failureTimer = null;
      _clear();
      if (!_disposed) _onExpired?.call();
    });
  }

  /// Recomputes from the venues already held, at the current time.
  void refresh() {
    if (_disposed || _suspended) return;
    _recompute();
  }

  /// Whether the tracker is suspended (see the class comment).
  bool get isSuspended => _suspended;

  /// The map is hidden: stops both timers and reports nothing until [resume].
  /// The start of a failure cycle is kept, so hiding the map does not extend
  /// the time flags may be kept after a failed read. Safe to call repeatedly.
  void suspend() {
    if (_disposed || _suspended) return;
    _suspended = true;
    _clockTimer?.cancel();
    _clockTimer = null;
    _failureTimer?.cancel();
    _failureTimer = null;
  }

  /// The map is visible again: recomputes from the venues held (what the clock
  /// did meanwhile is applied) and re-arms the timers. A failure cycle that ran
  /// out while hidden clears the flags now; the screen reads again on resume,
  /// so [onExpired] is not called for it.
  void resume() {
    if (_disposed || !_suspended) return;
    _suspended = false;
    final startedAt = _failureStartedAt;
    if (startedAt != null) {
      final left = maxInterval - _now().difference(startedAt);
      if (left <= Duration.zero) {
        _clear();
        return;
      }
      _armFailureTimer(left);
    }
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
    _failureStartedAt = null;
    _venues = const <PublicVenueProjection>[];
    _lastReadAt = null;
    _recompute();
  }

  void _recompute() {
    final now = _now();
    final includeEvents = _includeEvents();
    final includeExhibitions = _includeExhibitions();
    final next = programmeFlagsByVenueMarker(
      _venues,
      now: now,
      includeEvents: includeEvents,
      includeExhibitions: includeExhibitions,
    );
    final ids = programmeCountedItemIds(
      _venues,
      now: now,
      includeEvents: includeEvents,
      includeExhibitions: includeExhibitions,
    );
    _scheduleClock(now);
    // A count that changes means an item started or ended, and that item's own
    // marker, if the feed has one, comes back or goes: so the ids count too.
    final redraw = !programmeFlagMapsEqual(_flags, next) ||
        !_sameIds(_institutionProgrammeIds, ids);
    _flags = next;
    _institutionProgrammeIds = ids;
    if (redraw) _onChanged(next);
  }

  static bool _sameIds(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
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
