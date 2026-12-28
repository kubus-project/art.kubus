import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

KubusEvent _floatingEvent(String startsAt) => KubusEvent.fromJson({
      'id': 'floating-event',
      'title': 'Floating event',
      'startsAt': startsAt,
      'timeZone': 'Unknown/Zone',
      'status': 'published',
      'scheduleStatus': 'scheduled',
    });

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('an unresolved floating start ends at three wall-clock hours', () {
    final event = _floatingEvent('2026-06-10T10:00');
    final beforeCutoff = homeEventGroups(event, DateTime(2026, 6, 10, 12, 59));
    final atCutoff = homeEventGroups(event, DateTime(2026, 6, 10, 13));

    // It runs by the clock it states.
    expect(beforeCutoff, {HomeGroup.week, HomeGroup.now});
    expect(atCutoff, {HomeGroup.week, HomeGroup.past});
  });

  test('what is over today stands after everything still to come this week',
      () {
    KubusEvent event(String id, String startsAt, [String? endsAt]) =>
        KubusEvent.fromJson({
          'id': id,
          'title': id,
          'startsAt': startsAt,
          if (endsAt != null) 'endsAt': endsAt,
          'timeZone': 'Europe/Ljubljana',
          'status': 'published',
          'scheduleStatus': 'scheduled',
        });
    final week = homeEventsFor([
      event('show', '2026-06-10T09:00:00Z', '2026-06-10T09:30:00Z'),
      event('tour', '2026-06-10T08:00:00Z'),
      event('today', '2026-06-10'),
      event('evening', '2026-06-10T18:00:00Z'),
      event('friday', '2026-06-12T09:00:00Z'),
      event('exhibition', '2026-05-01', '2026-06-13'),
    ], HomeGroup.week, DateTime.utc(2026, 6, 10, 16));

    expect(week.map((e) => e.id),
        ['today', 'evening', 'friday', 'exhibition', 'tour', 'show']);
  });

  test('a date-only event keeps the whole stated day', () {
    final event = _floatingEvent('2026-06-10');
    final groups = homeEventGroups(event, DateTime(2026, 6, 10, 13));

    expect(groups, contains(HomeGroup.week));
    expect(groups, isNot(contains(HomeGroup.past)));
    expect(groups, contains(HomeGroup.now));
  });
}
