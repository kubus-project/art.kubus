import 'package:art_kubus/features/map/nearby/public_programme_flag_tracker.dart';
import 'package:art_kubus/features/map/nearby/public_programme_viewport_loader.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:flutter_test/flutter_test.dart';

const _institutionId = '0349804d-9f7c-4ed9-8089-6597d56ed972';
const _venueMarkerId = '2426988a-d8d3-46bc-a299-c5d3eeb4dab2';

String _uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

PublicVenueProjection _venue(List<Map<String, Object?>> items) {
  final venue = PublicVenueProjection.fromJson(
    <String, Object?>{
      'markerId': _venueMarkerId,
      'institutionId': _institutionId,
      'name': 'Synthetic venue',
      'lat': 47.793987,
      'lng': 13.0562463,
      'items': items,
    },
    expectedInstitutionId: _institutionId,
  );
  if (venue == null) throw StateError('fixture venue was rejected');
  return venue;
}

Map<String, Object?> _event(int n, DateTime start, {DateTime? end}) =>
    <String, Object?>{
      'id': _uuid(n),
      'type': 'event',
      'title': 'Event $n',
      'startsAt': start.toUtc().toIso8601String(),
      'endsAt': end?.toUtc().toIso8601String(),
      'scheduleStatus': 'scheduled',
    };

/// The tracker with a clock the test moves by hand. Timers run on the test's
/// fake time, so a test advances both together.
class _Harness {
  _Harness(WidgetTester tester, this.clock) : _tester = tester {
    tracker = ProgrammeFlagsTracker(
      now: () => clock,
      onChanged: (flags) =>
          changes.add(flags.map((k, v) => MapEntry(k, v.key))),
      onExpired: () => expired += 1,
    );
  }

  final WidgetTester _tester;
  DateTime clock;
  late final ProgrammeFlagsTracker tracker;
  final List<Map<String, String>> changes = <Map<String, String>>[];
  int expired = 0;

  String get key => tracker.flags[_venueMarkerId]?.key ?? '';

  Future<void> advance(Duration by) async {
    clock = clock.add(by);
    await _tester.pump(by);
  }
}

void main() {
  testWidgets('a flag drops when its event ends, with no new read',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 11, 13)),
      ]),
    ]);
    expect(h.key, 'e');
    expect(h.changes, hasLength(1));

    await h.advance(const Duration(minutes: 30));
    expect(h.key, 'e');
    expect(h.changes, hasLength(1), reason: 'nothing changed, nothing redrawn');

    await h.advance(const Duration(minutes: 31));
    expect(h.key, '', reason: 'ended at 13:00 while the map stayed open');
    expect(h.changes, hasLength(2));
    expect(h.changes.last, isEmpty);
    h.tracker.dispose();
  });

  testWidgets('a flag appears when a programme opens, at its boundary',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 23, 0));
    h.tracker.update([
      _venue([_event(1, DateTime(2026, 12, 12, 19))]),
    ]);
    expect(h.key, '');
    // Local midnight is the boundary; the timer is due at most 5 minutes out
    // and re-aims itself until it gets there.
    for (var i = 0; i < 14; i++) {
      await h.advance(const Duration(minutes: 5));
    }
    expect(h.clock.isAfter(DateTime(2026, 12, 12)), isTrue);
    expect(h.key, 'e');
    h.tracker.dispose();
  });

  testWidgets('the clock timer wakes at most every five minutes',
      (tester) async {
    var clock = DateTime(2026, 12, 11, 12);
    var recomputes = 0;
    final tracker = ProgrammeFlagsTracker(
      now: () => clock,
      // Asked once per recompute, so it counts them.
      includeEvents: () {
        recomputes += 1;
        return true;
      },
      onChanged: (_) {},
    );
    // The only boundary is days away.
    tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 9), end: DateTime(2026, 12, 14)),
      ]),
    ]);
    expect(recomputes, 1);
    for (var i = 1; i <= 3; i++) {
      clock = clock.add(const Duration(minutes: 5));
      await tester.pump(const Duration(minutes: 5));
      expect(recomputes, 1 + i, reason: 'a wake-up every five minutes');
    }
    expect(tracker.flags[_venueMarkerId]?.key, 'e');
    tracker.dispose();
  });

  testWidgets('failed reads keep the flags for one cycle, however many',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue(
          [_event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12))]),
    ]);
    expect(h.key, 'e');

    h.tracker.recordFailure();
    expect(h.key, 'e', reason: 'one dropped read does not blank the map');

    // The loader's own retries fail too, 15 s and 75 s later.
    await h.advance(const Duration(seconds: 15));
    h.tracker.recordFailure();
    expect(h.key, 'e', reason: 'a failed retry is not a reason to blank it');
    await h.advance(const Duration(seconds: 60));
    h.tracker.recordFailure();
    expect(h.key, 'e');

    // The clock started at the first failure and was not restarted: 5 minutes
    // after it (not after the last one) the flags go.
    await h.advance(const Duration(minutes: 3, seconds: 44));
    expect(h.key, 'e', reason: 'still inside the first failure\'s cycle');
    await h.advance(const Duration(seconds: 2));
    expect(h.key, '', reason: 'one cycle after the first failure');
    h.tracker.dispose();
  });

  testWidgets('a failure not followed by a read clears after one more cycle',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue(
          [_event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12))]),
    ]);
    h.tracker.recordFailure();
    await h.advance(const Duration(minutes: 4));
    expect(h.key, 'e');
    await h.advance(const Duration(minutes: 1, seconds: 1));
    expect(h.key, '', reason: 'stale flags do not outlive one more cycle');
    h.tracker.dispose();
  });

  testWidgets('a successful read after a failure ends its cycle',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    final venues = [
      _venue(
          [_event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12))]),
    ];
    h.tracker.update(venues);
    h.tracker.recordFailure();
    h.tracker.update(venues);
    await h.advance(const Duration(minutes: 4));
    h.tracker.recordFailure();
    await h.advance(const Duration(minutes: 2));
    expect(h.key, 'e', reason: 'the later failure has a cycle of its own');
    await h.advance(const Duration(minutes: 3, seconds: 1));
    expect(h.key, '', reason: 'and it ran out');
    h.tracker.update(venues);
    h.tracker.recordFailure();
    await h.advance(const Duration(minutes: 4));
    h.tracker.update(venues);
    await h.advance(const Duration(minutes: 3));
    expect(h.key, 'e', reason: 'the success cancelled the pending clear');
    h.tracker.dispose();
  });

  testWidgets('the loader\'s failed retries do not blank the flags early',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    var failing = false;
    final loader = PublicProgrammeViewportLoader(
      fetch: (_, __) async {
        if (failing) throw StateError('offline');
        return [
          _venue([
            _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12))
          ]),
        ];
      },
      onLoaded: h.tracker.update,
      onFailure: (_) => h.tracker.recordFailure(),
    );
    const area = GeoBounds(south: 45.9, west: 14.3, north: 46.2, east: 14.7);
    const elsewhere = GeoBounds(south: 47, west: 16, north: 47.3, east: 16.4);
    expect(await tester.runAsync(() => loader.load(area)), isTrue);
    expect(h.key, 'e');
    failing = true;
    loader.scheduleLoad(() async => elsewhere);
    await h.advance(const Duration(milliseconds: 400));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(h.key, 'e', reason: 'the settled read failed: flags kept');
    await h.advance(const Duration(seconds: 15));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(h.key, 'e', reason: 'the first retry failed: still kept');
    await h.advance(const Duration(seconds: 60));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(h.key, 'e', reason: 'the second retry failed: still kept');
    await h.advance(const Duration(minutes: 4));
    expect(h.key, '', reason: 'one cycle after the first failure');
    loader.dispose();
    h.tracker.dispose();
  });

  testWidgets('refresh at a later clock drops what ended while suspended',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 11, 13))
      ]),
    ]);
    expect(h.key, 'e');
    // The app was suspended: the clock moved, the timers did not run.
    h.clock = DateTime(2026, 12, 11, 18);
    h.tracker.refresh();
    expect(h.key, '', reason: 'a resume applies the clock at once');
    expect(h.changes, hasLength(2));
    h.tracker.refresh();
    expect(h.changes, hasLength(2), reason: 'nothing changed, nothing redrawn');
    h.tracker.dispose();
  });

  testWidgets('a failure with nothing held starts no timer', (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    // Disposed only after the framework's end-of-test check: a timer the one
    // failure had started would still be pending then, and fail the test.
    addTearDown(h.tracker.dispose);
    h.tracker.recordFailure();
    expect(h.key, '');
    expect(h.changes, isEmpty);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a second failure with nothing held changes nothing',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    addTearDown(h.tracker.dispose);
    h.tracker.recordFailure();
    h.tracker.recordFailure();
    await tester.pump(const Duration(minutes: 10));
    expect(h.key, '');
    expect(h.changes, isEmpty);
  });

  testWidgets('dispose stops the timers', (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 11, 13))
      ]),
    ]);
    h.tracker.recordFailure();
    h.tracker.dispose();
    await h.advance(const Duration(hours: 2));
    expect(h.changes, hasLength(1));
    h.tracker.dispose();
  });

  testWidgets('the owner is told when the failure cycle clears the flags',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue(
          [_event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12))]),
    ]);
    h.tracker.recordFailure();
    await h.advance(const Duration(minutes: 4));
    expect(h.expired, 0, reason: 'the flags are still being kept');
    await h.advance(const Duration(minutes: 1, seconds: 1));
    expect(h.key, '');
    expect(h.expired, 1, reason: 'it can read again without a camera move');
    h.tracker.dispose();
  });

  testWidgets('nobody is told when a read ends the cycle or it never ran',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    final venues = [
      _venue(
          [_event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12))]),
    ];
    h.tracker.update(venues);
    h.tracker.recordFailure();
    await h.advance(const Duration(minutes: 2));
    h.tracker.update(venues);
    await h.advance(const Duration(minutes: 10));
    expect(h.expired, 0);
    h.tracker.dispose();
  });

  testWidgets('a read is stale after one interval, and when there was none',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    expect(h.tracker.isStale, isTrue, reason: 'nothing has been read yet');
    h.tracker.update([
      _venue(
          [_event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12))]),
    ]);
    expect(h.tracker.isStale, isFalse);
    await h.advance(const Duration(minutes: 4));
    expect(h.tracker.isStale, isFalse);
    await h.advance(const Duration(minutes: 1, seconds: 1));
    expect(h.tracker.isStale, isTrue);
    h.tracker.dispose();
  });

  testWidgets('the counted ids follow the clock and redraw when they change',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 11, 13)),
        _event(2, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12)),
      ]),
    ]);
    expect(h.tracker.institutionProgrammeIds.keys, {_uuid(1), _uuid(2)});
    await h.advance(const Duration(minutes: 61));
    expect(h.tracker.institutionProgrammeIds.keys, {_uuid(2)});
    expect(h.changes, hasLength(2),
        reason: 'the first event\'s own marker is back, so the map redraws');
    h.tracker.dispose();
  });

  testWidgets(
      'suspended: no timer ticks and nothing is reported; resume '
      'recomputes', (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 11, 13)),
      ]),
    ]);
    expect(h.key, 'e');
    final reported = h.changes.length;
    h.tracker.suspend();
    expect(h.tracker.isSuspended, isTrue);

    await h.advance(const Duration(hours: 2));
    expect(h.key, 'e', reason: 'the clock timer does not run while hidden');
    expect(h.changes, hasLength(reported));
    h.tracker.refresh();
    h.tracker.update([
      _venue([_event(2, DateTime(2026, 12, 11, 10))]),
    ]);
    expect(h.changes, hasLength(reported), reason: 'a hidden map is not told');

    h.tracker.resume();
    expect(h.key, '', reason: 'the event ended meanwhile');
    expect(h.changes, hasLength(reported + 1));
    h.tracker.dispose();
  });

  testWidgets('suspended: a failure cycle keeps its start and does not tick',
      (tester) async {
    final h = _Harness(tester, DateTime(2026, 12, 11, 12));
    h.tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12)),
      ]),
    ]);
    h.tracker.recordFailure();
    await h.advance(const Duration(minutes: 2));
    h.tracker.suspend();
    await h.advance(const Duration(minutes: 10));
    expect(h.key, 'e', reason: 'the cycle does not run out while hidden');
    expect(h.expired, 0);

    // Back after the cycle should have run out: the flags go, the screen's
    // own read on return replaces the expiry callback.
    h.tracker.resume();
    expect(h.key, '');
    expect(h.expired, 0);

    // Back within the cycle: the rest of it is kept.
    h.tracker.update([
      _venue([
        _event(1, DateTime(2026, 12, 11, 10), end: DateTime(2026, 12, 12)),
      ]),
    ]);
    h.tracker.recordFailure();
    await h.advance(const Duration(minutes: 2));
    h.tracker.suspend();
    await h.advance(const Duration(minutes: 1));
    h.tracker.resume();
    expect(h.key, 'e');
    await h.advance(const Duration(minutes: 2, seconds: 1));
    expect(h.key, '');
    expect(h.expired, 1);
    h.tracker.dispose();
  });
}
