import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

KubusEvent _event(String startsAt) => KubusEvent.fromJson({
      'id': 'e',
      'title': 'Night walk',
      'status': 'published',
      'startsAt': startsAt,
    });

void main() {
  setUpAll(tz_data.initializeTimeZones);
  setUp(() => EventScheduleTime.deviceZoneForTesting =
      tz.getLocation('Europe/Ljubljana'));
  tearDown(() => EventScheduleTime.deviceZoneForTesting = null);

  test('Home reads an instant without a zone on the device clock', () {
    for (final (stored, shown) in [
      ('2027-05-01T16:00:00.000Z', DateTime.utc(2027, 5, 1, 18)),
      ('2027-01-15T17:00:00.000Z', DateTime.utc(2027, 1, 15, 18)),
      ('2027-05-01T22:30:00.000Z', DateTime.utc(2027, 5, 2, 0, 30)),
    ]) {
      final event = _event(stored);
      expect(homeScheduleDate(event, event.startSchedule!), shown);
    }
  });

  test('an event without an end is taken to last three hours', () {
    final event = _event('2027-05-01T16:00:00.000Z');
    bool over(DateTime now) =>
        ProgrammeScheduleProjection.eventHasEnded(event, now: now);
    expect(over(DateTime.utc(2027, 5, 1, 18, 59)), isFalse);
    expect(over(DateTime.utc(2027, 5, 1, 19)), isTrue);
  });

  test('the Slovene "not set" agrees with no gender', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('sl'));
    expect(l10n.artworkCreatorNotSet, 'Ni določeno');
  });
}
