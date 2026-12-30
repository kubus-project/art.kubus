import 'package:art_kubus/l10n/app_localizations.dart';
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
}
