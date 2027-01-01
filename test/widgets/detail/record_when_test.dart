import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/widgets/detail/record_when.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('sl');
  });

  RecordWhen when(DateTime now, {String locale = 'en', bool hours = true}) {
    final l10n = lookupAppLocalizations(Locale(locale));
    return RecordWhen(
      ProgrammeScheduleProjection.forExhibition(
        Exhibition.fromJson({
          'id': 'show',
          'title': 'Gold after dark',
          'startsAt': hours ? '2027-02-12T19:00:00' : '2027-02-12',
          'endsAt': hours ? '2027-05-03T18:00:00' : '2027-05-03',
        }),
        locale: locale,
        now: now,
        use24HourFormat: true,
        formatTime: (value, {required use24HourFormat}) =>
            '${value.hour}:${value.minute.toString().padLeft(2, '0')}',
        words: ProgrammeRangeWords.of(l10n),
      ),
      l10n,
      exhibition: true,
    );
  }

  List<String> labels(RecordWhen when) =>
      [for (final fact in when.facts) fact.label];

  test('an exhibition over several days says what its hour means', () {
    final before = when(DateTime(2027, 1, 2));
    expect(before.timeLine, 'Opens at 19:00');
    expect(labels(before), ['Starts']);

    final running = when(DateTime(2027, 3, 1));
    expect(running.timeLine, 'On view');
    expect(labels(running), ['Ends']);

    final over = when(DateTime(2027, 6, 1));
    expect(over.timeLine, isNull);
    expect(over.facts, isEmpty);

    expect(
        when(DateTime(2027, 1, 2), locale: 'sl').timeLine, 'Odprtje ob 19:00');
    expect(when(DateTime(2027, 3, 1), locale: 'sl').timeLine, 'Na ogled');
  });

  test('without hours the square has said it all', () {
    final before = when(DateTime(2027, 1, 2), hours: false);
    expect(before.timeLine, isNull);
    expect(before.facts, isEmpty);
    expect(when(DateTime(2027, 3, 1), hours: false).timeLine, 'On view');
  });

  test('an evening past midnight names its last day once', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final evening = RecordWhen(
      ProgrammeScheduleProjection.forEvent(
        KubusEvent.fromJson({
          'id': 'night',
          'title': 'Late drawing',
          'startsAt': '2027-01-01T21:30:00',
          'endsAt': '2027-01-02T00:30:00',
        }),
        locale: 'en',
        now: DateTime(2026, 12, 30),
        use24HourFormat: true,
        formatTime: (value, {required use24HourFormat}) =>
            '${value.hour}:${value.minute.toString().padLeft(2, '0')}',
        words: ProgrammeRangeWords.of(l10n),
      ),
      l10n,
      exhibition: false,
    );
    expect(evening.projection.isOneEvening, isTrue);
    String value(int i) => (evening.facts[i].value as Text).data!;
    expect(value(0), '21:30');
    expect(value(1), '2 Jan 2027, 0:30');
    expect(evening.desktopNotes.where((note) => note.contains('Jan')), isEmpty);
    expect(evening.timeLine, '21:30\u20130:30');
    expect(evening.phoneNotes, contains('ends 2 Jan 2027'));
  });

  test('record schedules keep the event and exhibition venue days', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    String formatTime(DateTime value, {required bool use24HourFormat}) =>
        '${value.hour}:${value.minute.toString().padLeft(2, '0')}';
    final event = KubusEvent.fromJson(const {
      'id': 'venue-event',
      'title': 'Late opening',
      'startsAt': '2027-05-01T22:30:00.000Z',
      'timeZone': 'Europe/Ljubljana',
    });
    final eventWhen = RecordWhen(
      ProgrammeScheduleProjection.forEvent(
        event,
        locale: 'en',
        now: DateTime.utc(2027, 1, 1),
        use24HourFormat: true,
        formatTime: formatTime,
        words: ProgrammeRangeWords.of(l10n),
      ),
      l10n,
      exhibition: false,
    );
    expect(eventWhen.projection.start?.displayValue,
        DateTime.utc(2027, 5, 2, 0, 30));
    expect(eventWhen.projection.start?.dateLabel, '2 May');

    final exhibition = Exhibition.fromJson(const {
      'id': 'zoned-show',
      'title': 'Rooms by day',
      'startsAt': '2027-05-01',
      'startPrecision': 'date',
      'endsAt': '2027-06-01T02:00:00.000Z',
      'endTimeZone': 'America/New_York',
    });
    final exhibitionWhen = RecordWhen(
      ProgrammeScheduleProjection.forExhibition(
        exhibition,
        locale: 'en',
        now: DateTime.utc(2027, 2, 1),
        use24HourFormat: true,
        formatTime: formatTime,
        words: ProgrammeRangeWords.of(l10n),
      ),
      l10n,
      exhibition: true,
    );
    expect(exhibitionWhen.projection.start?.dateLabel, '1 May');
    expect(exhibitionWhen.projection.end?.displayValue,
        DateTime.utc(2027, 5, 31, 22));
    expect(exhibitionWhen.projection.end?.dateLabel, '31 May');
  });
}
