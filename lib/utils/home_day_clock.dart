import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals, visibleForTesting;
import 'package:flutter/widgets.dart';
import 'package:timezone/timezone.dart' as tz;

/// Rebuilds date-grouped Home surfaces at the next relevant midnight and on
/// resume. Event zones are included so programmes change on their own calendar.
class HomeDayClock extends ChangeNotifier with WidgetsBindingObserver {
  HomeDayClock({
    DateTime Function()? now,
    Iterable<tz.Location> eventZones = const <tz.Location>[],
  })  : _now = now ?? DateTime.now,
        _eventZones = eventZones.toSet() {
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  final DateTime Function() _now;
  Set<tz.Location> _eventZones;
  Timer? _timer;
  DateTime? _scheduledBoundary;

  @visibleForTesting
  DateTime? get scheduledBoundaryForTesting => _scheduledBoundary;

  void updateEventZones(Iterable<tz.Location> zones) {
    final next = zones.toSet();
    if (setEquals(next, _eventZones)) return;
    _eventZones = next;
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    notifyListeners();
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final now = _now();
    var next = DateTime(now.year, now.month, now.day + 1);
    for (final zone in _eventZones) {
      final local = tz.TZDateTime.from(now, zone);
      final eventMidnight = tz.TZDateTime(
        zone,
        local.year,
        local.month,
        local.day + 1,
      );
      if (eventMidnight.toUtc().isBefore(next.toUtc())) {
        next = eventMidnight;
      }
    }
    _scheduledBoundary = next;
    final delay = next.toUtc().difference(now.toUtc());
    _timer = Timer(delay.isNegative ? Duration.zero : delay, () {
      notifyListeners();
      _schedule();
    });
  }

  @visibleForTesting
  void didResumeForTesting() =>
      didChangeAppLifecycleState(AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }
}
