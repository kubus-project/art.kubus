import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:flutter_test/flutter_test.dart';

KubusEvent _floatingEvent(String startsAt) => KubusEvent.fromJson({
      'id': 'floating-event',
      'title': 'Floating event',
      'startsAt': startsAt,
      'timeZone': 'Unknown/Zone',
      'status': 'published',
      'scheduleStatus': 'scheduled',
    });

void main() {
  test('an unresolved floating start ends at three wall-clock hours', () {
    final event = _floatingEvent('2026-06-10T10:00');
    final beforeCutoff = homeEventGroups(event, DateTime(2026, 6, 10, 12, 59));
    final atCutoff = homeEventGroups(event, DateTime(2026, 6, 10, 13));

    // It runs by the clock it states.
    expect(beforeCutoff, {HomeGroup.week, HomeGroup.now});
    expect(atCutoff, {HomeGroup.week, HomeGroup.past});
  });

  test('a date-only event keeps the whole stated day', () {
    final event = _floatingEvent('2026-06-10');
    final groups = homeEventGroups(event, DateTime(2026, 6, 10, 13));

    expect(groups, contains(HomeGroup.week));
    expect(groups, isNot(contains(HomeGroup.past)));
    expect(groups, contains(HomeGroup.now));
  });
}
