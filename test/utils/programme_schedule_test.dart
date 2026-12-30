import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/utils/map_coordinate_rules.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

ProgrammeScheduleProjection _eventSchedule(
  KubusEvent event, {
  String locale = 'en',
  DateTime? now,
  bool use24HourFormat = true,
  Duration Function(int millisecondsSinceEpoch)? deviceOffsetAt,
}) =>
    ProgrammeScheduleProjection.forEvent(
      event,
      locale: locale,
      now: now ?? DateTime.utc(2026, 6, 1),
      use24HourFormat: use24HourFormat,
      deviceOffsetAt: deviceOffsetAt ?? ((_) => Duration.zero),
      formatTime: (value, {required use24HourFormat}) =>
          DateFormat(use24HourFormat ? 'HH:mm' : 'h:mm a', locale)
              .format(value),
      words: ProgrammeRangeWords.of(lookupAppLocalizations(Locale(locale))),
    );

ProgrammeScheduleProjection _exhibitionSchedule(
  Exhibition exhibition, {
  String locale = 'en',
  DateTime? now,
  bool use24HourFormat = true,
  Duration Function(int millisecondsSinceEpoch)? deviceOffsetAt,
}) =>
    ProgrammeScheduleProjection.forExhibition(
      exhibition,
      locale: locale,
      now: now ?? DateTime.utc(2026, 6, 1),
      use24HourFormat: use24HourFormat,
      deviceOffsetAt: deviceOffsetAt ?? ((_) => Duration.zero),
      formatTime: (value, {required use24HourFormat}) =>
          DateFormat(use24HourFormat ? 'HH:mm' : 'h:mm a', locale)
              .format(value),
      words: ProgrammeRangeWords.of(lookupAppLocalizations(Locale(locale))),
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('sl');
  });

  group('ProgrammeScheduleProjection', () {
    test('hides a Ljubljana zone when its winter offset matches the device',
        () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'ljubljana-berlin-winter',
          title: 'Winter event',
          startsAtRaw: '2027-01-15T12:00',
          timeZone: 'Europe/Ljubljana',
        ),
        deviceOffsetAt: (_) => const Duration(hours: 1),
      );

      expect(projection.start!.zoneName, isNull);
      expect(projection.spokenRange, isNot(contains('Europe/Ljubljana')));
    });

    test('keeps a Ljubljana zone for a UTC device in winter', () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'ljubljana-utc-winter',
          title: 'Winter event',
          startsAtRaw: '2027-01-15T12:00',
          timeZone: 'Europe/Ljubljana',
        ),
        deviceOffsetAt: (_) => Duration.zero,
      );

      expect(projection.start!.zoneName, 'Europe/Ljubljana');
      expect(projection.spokenRange, contains('Europe/Ljubljana'));
    });

    test('compares both endpoints against the device offset across DST', () {
      final transitionMillis =
          DateTime.utc(2026, 3, 29, 1).millisecondsSinceEpoch;
      final projection = _eventSchedule(
        KubusEvent(
          id: 'ljubljana-dst-endpoints',
          title: 'Clock change event',
          startsAt: DateTime.utc(2026, 3, 29, 0, 30),
          endsAt: DateTime.utc(2026, 3, 29, 1, 30),
          startsAtRaw: '2026-03-29T00:30:00Z',
          endsAtRaw: '2026-03-29T01:30:00Z',
          timeZone: 'Europe/Ljubljana',
        ),
        // Ljubljana advances from UTC+1 to UTC+2 at 01:00 UTC on this date.
        deviceOffsetAt: (instantMillis) => instantMillis < transitionMillis
            ? const Duration(hours: 1)
            : const Duration(hours: 2),
      );

      expect(projection.start!.zoneName, isNull);
      expect(projection.end!.zoneName, isNull);
      expect(projection.spokenRange, isNot(contains('Europe/Ljubljana')));
    });

    test('an exhibition names only the endpoint in a different zone offset',
        () {
      final projection = _exhibitionSchedule(
        const Exhibition(
          id: 'two-zone-offsets',
          title: 'Two-zone exhibition',
          startsAtRaw: '2027-01-15T12:00',
          timeZone: 'Europe/Ljubljana',
          endsAtRaw: '2027-01-15T13:00',
          endTimeZone: 'Europe/London',
        ),
        deviceOffsetAt: (_) => const Duration(hours: 1),
      );

      expect(projection.start!.zoneName, isNull);
      expect(projection.end!.zoneName, 'Europe/London');
      expect(projection.spokenRange, contains('Europe/London'));
      expect(projection.spokenRange, isNot(contains('Europe/Ljubljana')));
    });

    test('projects the model wall clock for every schedule shape', () {
      final previous = EventScheduleTime.deviceZoneForTesting;
      EventScheduleTime.deviceZoneForTesting = EventScheduleTime.location(
        'Europe/Ljubljana',
      );
      try {
        final cases = <(String, KubusEvent, DateTime, DateTime)>[
          (
            'instant without a schedule zone',
            KubusEvent(
              id: 'instant-local',
              title: 'Instant',
              startsAt: DateTime.parse('2027-05-01T22:30:00Z'),
              startsAtRaw: '2027-05-01T22:30:00Z',
              endsAt: DateTime.parse('2027-05-01T23:30:00Z'),
              endsAtRaw: '2027-05-01T23:30:00Z',
            ),
            DateTime.utc(2027, 5, 2, 0, 30),
            DateTime.utc(2027, 5, 2, 1, 30),
          ),
          (
            'instant in its named schedule zone',
            KubusEvent(
              id: 'instant-zoned',
              title: 'Instant',
              startsAt: DateTime.parse('2027-05-01T16:00:00Z'),
              startsAtRaw: '2027-05-01T16:00:00Z',
              endsAt: DateTime.parse('2027-05-01T17:00:00Z'),
              endsAtRaw: '2027-05-01T17:00:00Z',
              timeZone: 'Asia/Tokyo',
            ),
            DateTime.utc(2027, 5, 2, 1),
            DateTime.utc(2027, 5, 2, 2),
          ),
          (
            'date only without a zone',
            const KubusEvent(
              id: 'date-floating',
              title: 'Date',
              startsAtRaw: '2027-05-01',
              startsAtHasTime: false,
              endsAtRaw: '2027-05-02',
              endsAtHasTime: false,
            ),
            DateTime.utc(2027, 5, 1),
            DateTime.utc(2027, 5, 2),
          ),
          (
            'date only with a zone',
            const KubusEvent(
              id: 'date-zoned',
              title: 'Date',
              startsAtRaw: '2027-05-01',
              startsAtHasTime: false,
              timeZone: 'Asia/Tokyo',
              endsAtRaw: '2027-05-02',
              endsAtHasTime: false,
            ),
            DateTime.utc(2027, 5, 1),
            DateTime.utc(2027, 5, 2),
          ),
          (
            'wall time without a zone',
            const KubusEvent(
              id: 'wall-floating',
              title: 'Wall time',
              startsAtRaw: '2027-05-01T18:00:00',
              endsAtRaw: '2027-05-01T19:00:00',
            ),
            DateTime.utc(2027, 5, 1, 18),
            DateTime.utc(2027, 5, 1, 19),
          ),
          (
            'wall time with a zone',
            const KubusEvent(
              id: 'wall-zoned',
              title: 'Wall time',
              startsAtRaw: '2027-05-01T18:00:00',
              timeZone: 'Asia/Tokyo',
              endsAtRaw: '2027-05-01T19:00:00',
            ),
            DateTime.utc(2027, 5, 1, 18),
            DateTime.utc(2027, 5, 1, 19),
          ),
        ];
        for (final (name, event, expectedStart, expectedEnd) in cases) {
          expect(
            _eventSchedule(event).start!.displayValue,
            expectedStart,
            reason: name,
          );
          expect(
            _eventSchedule(event).end!.displayValue,
            expectedEnd,
            reason: '$name end',
          );
        }

        final exhibition = Exhibition(
          id: 'wall-show',
          title: 'Exhibition',
          startsAtRaw: '2027-05-01T18:00:00',
          endsAtRaw: '2027-05-02T18:00:00',
          timeZone: 'Asia/Tokyo',
        );
        expect(
          _exhibitionSchedule(exhibition).start!.displayValue,
          exhibition.startWall,
        );
        expect(
          _exhibitionSchedule(exhibition).end!.displayValue,
          exhibition.endWall,
        );
      } finally {
        EventScheduleTime.deviceZoneForTesting = previous;
      }
    });
    test(
      'shows both years across a civil year boundary and speaks the range',
      () {
        final projection = _eventSchedule(
          const KubusEvent(
            id: 'cross-year',
            title: 'Cross year',
            startsAtRaw: '2026-12-31T23:00',
            endsAtRaw: '2027-01-02T01:00',
            timeZone: 'Europe/Ljubljana',
          ),
          now: DateTime.utc(2026, 6, 1),
        );

        expect(projection.shape, ProgrammeScheduleShape.twoEndpoints);
        expect(projection.start!.yearShown, isTrue);
        expect(projection.end!.yearShown, isTrue);
        expect(projection.start!.dateLabel, contains('2026'));
        expect(projection.end!.dateLabel, contains('2027'));
        expect(projection.spokenRange, contains(projection.start!.dateLabel));
        expect(projection.spokenRange, contains(projection.end!.dateLabel));
        expect(projection.spokenRange, contains(projection.start!.timeLabel!));
        expect(projection.spokenRange, contains(projection.end!.timeLabel!));
        expect(projection.spokenRange, contains('Europe/Ljubljana'));
        expect(projection.spokenRange!.split('Europe/Ljubljana'), hasLength(2));
        expect(projection.spokenRange, isNot(contains('\n')));
      },
    );

    test('groups same-day event times while retaining a midnight boundary', () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'midnight',
          title: 'Midnight event',
          startsAtRaw: '2026-06-07T23:30',
          endsAtRaw: '2026-06-08T00:30',
          timeZone: 'Europe/Ljubljana',
        ),
      );

      expect(projection.sameCivilDay, isFalse);
      expect(projection.shape, ProgrammeScheduleShape.twoEndpoints);
      expect(projection.preferTimesBesideDay, isFalse);
      expect(projection.start!.dateLabel, isNot(projection.end!.dateLabel));
      expect(projection.spokenRange, contains('23:30'));
      expect(projection.spokenRange, contains('00:30'));
    });

    test('a timed end on an otherwise date-only day uses Until time copy', () {
      final projection = _exhibitionSchedule(
        const Exhibition(
          id: 'date-until-time',
          title: 'Date and end time',
          startsOn: '2026-06-07',
          startPrecision: 'date',
          endsAtRaw: '2026-06-07T18:00',
          endPrecision: 'time',
        ),
      );

      expect(projection.shape, ProgrammeScheduleShape.singleDay);
      expect(projection.start!.hasTime, isFalse);
      expect(projection.end!.timeLabel, '18:00');
      expect(projection.endTimeUsesUntil, isTrue);
      expect(projection.spokenRange, contains('Until 18:00'));
    });

    test('a lone timed end is spoken with its zone', () {
      const exhibition = Exhibition(
        id: 'zoned-until-time',
        title: 'Zoned end time',
        startsOn: '2026-06-07',
        startPrecision: 'date',
        endsAtRaw: '2026-06-07T18:00',
        endPrecision: 'time',
        timeZone: 'Europe/Ljubljana',
      );

      expect(
        _exhibitionSchedule(exhibition).spokenRange,
        endsWith('Until 18:00 Europe/Ljubljana'),
      );
      expect(
        _exhibitionSchedule(exhibition, locale: 'sl').spokenRange,
        endsWith('Do 18:00 Europe/Ljubljana'),
      );
    });

    test('date-only end remains inclusive through its last civil day', () {
      const exhibition = Exhibition(
        id: 'inclusive-end',
        title: 'Inclusive exhibition',
        endsOn: '2026-06-07',
        endPrecision: 'date',
        timeZone: 'Europe/Ljubljana',
      );

      final lastDay = _exhibitionSchedule(
        exhibition,
        now: DateTime.utc(2026, 6, 7, 21, 59),
      );
      final nextDay = _exhibitionSchedule(
        exhibition,
        now: DateTime.utc(2026, 6, 8),
      );

      expect(lastDay.end!.hasTime, isFalse);
      expect(lastDay.isEnded, isFalse);
      expect(nextDay.isEnded, isTrue);
    });

    test(
      'the last day is counted where the exhibition is, not on the device',
      () {
        // 00:30 on 8 June in Ljubljana is still 7 June in New York.
        final now = DateTime.parse('2026-06-07T22:30:00Z');
        ProgrammeScheduleProjection closingIn(String zone) =>
            _exhibitionSchedule(
              Exhibition(
                id: 'zone-$zone',
                title: 'Closing day',
                endsOn: '2026-06-07',
                endPrecision: 'date',
                timeZone: zone,
              ),
              now: now,
            );

        expect(closingIn('Europe/Ljubljana').isEnded, isTrue);
        expect(closingIn('America/New_York').isEnded, isFalse);
      },
    );

    test('an end without a zone has passed only once it has everywhere', () {
      bool timedEnded(String now) => _eventSchedule(
            const KubusEvent(
              id: 'floating-end',
              title: 'Floating end',
              endsAtRaw: '2026-06-07T18:00',
            ),
            now: DateTime.parse(now),
          ).isEnded;
      bool dayEnded(String now) => _exhibitionSchedule(
            const Exhibition(
              id: 'floating-last-day',
              title: 'Floating last day',
              endsOn: '2026-06-07',
              endPrecision: 'date',
            ),
            now: DateTime.parse(now),
          ).isEnded;

      expect(timedEnded('2026-06-08T05:59:00Z'), isFalse);
      expect(timedEnded('2026-06-08T06:01:00Z'), isTrue);
      expect(dayEnded('2026-06-08T11:59:00Z'), isFalse);
      expect(dayEnded('2026-06-08T12:01:00Z'), isTrue);
    });

    test(
      'a moment and a clock time without a place are not compared by device',
      () {
        ProgrammeScheduleProjection of(
          String start,
          String end,
          DateTime now,
        ) =>
            _eventSchedule(
              KubusEvent(
                id: 'mixed',
                title: 'Mixed',
                startsAt: DateTime.tryParse(start),
                startsAtRaw: start,
                endsAt: DateTime.tryParse(end),
                endsAtRaw: end,
                endsAtHasTime: end.contains('T'),
              ),
              now: now,
            );

        // 22:00 is after the start in every zone at least an hour behind UTC.
        final possible = of(
          '2026-06-07T23:00:00Z',
          '2026-06-07T22:00',
          DateTime.utc(2026, 6, 8, 9, 59),
        );
        expect(possible.hasContradictoryEndpoints, isFalse);
        expect(possible.sameTimeZone, isFalse);
        expect(possible.sameCivilDay, isFalse);
        // The displayed days match on every device west of UTC, and still nothing
        // is said about a common day; nor for a moment on the same printed date.
        for (final (start, end) in const <(String, String)>[
          ('2026-06-07T12:00:00Z', '2026-06-07T18:00'),
          ('2026-06-07T12:00:00Z', '2026-06-07'),
          ('2026-06-07T09:00', '2026-06-07T12:00:00Z'),
        ]) {
          final mixed = of(start, end, DateTime.utc(2026, 6));
          expect(mixed.sameCivilDay, isFalse, reason: '$start $end');
          expect(
            mixed.shape,
            ProgrammeScheduleShape.twoEndpoints,
            reason: '$start $end',
          );
        }
        expect(possible.shape, ProgrammeScheduleShape.twoEndpoints);
        expect(possible.isEnded, isFalse);
        expect(
          of(
            '2026-06-07T23:00:00Z',
            '2026-06-07T22:00',
            DateTime.utc(2026, 6, 8, 10, 1),
          ).isEnded,
          isTrue,
        );

        // Over before the start wherever it is.
        final now = DateTime.utc(2026, 7);
        for (final (start, end) in const <(String, String)>[
          ('2026-06-07T23:00:00Z', '2026-06-07T10:59'),
          ('2026-06-08T13:00:00Z', '2026-06-07'),
          ('2026-06-07T22:00', '2026-06-07T07:59:00Z'),
        ]) {
          final impossible = of(start, end, now);
          expect(impossible.hasContradictoryEndpoints, isTrue, reason: start);
          expect(impossible.isEnded, isFalse, reason: start);
        }
      },
    );

    test('a moment beside a dated place shares that place\'s day', () {
      final projection = _exhibitionSchedule(
        Exhibition(
          id: 'placed-end',
          title: 'Placed end',
          startsAt: DateTime.utc(2026, 6, 7, 14, 30),
          startsAtRaw: '2026-06-07T14:30:00Z',
          endsAtRaw: '2026-06-08T18:00',
          endTimeZone: 'Pacific/Kiritimati',
        ),
      );

      // 14:30 UTC is already 8 June at the place where it ends.
      expect(projection.sameCivilDay, isTrue);
      expect(projection.sameTimeZone, isFalse);
      expect(projection.shape, ProgrammeScheduleShape.twoEndpoints);
      expect(projection.hasContradictoryEndpoints, isFalse);
    });

    test(
      'a clock time the zone skips or repeats is shown but claims nothing',
      () {
        for (final (day, time) in [
          ('2026-03-29', '02:30'),
          ('2026-10-25', '02:30'),
        ]) {
          final projection = _eventSchedule(
            KubusEvent(
              id: 'clock-change-$day',
              title: 'Clock change',
              endsAtRaw: '${day}T$time',
              timeZone: 'Europe/Ljubljana',
            ),
            now: DateTime.utc(2027),
          );

          expect(projection.end!.timeLabel, time);
          expect(projection.hasReliableEnd, isFalse);
          expect(projection.isEnded, isFalse);
        }
      },
    );

    test('uses Europe Ljubljana civil display values through the DST jump', () {
      final projection = _eventSchedule(
        KubusEvent(
          id: 'dst-jump',
          title: 'DST jump',
          startsAt: DateTime.parse('2026-03-29T00:30:00Z'),
          endsAt: DateTime.parse('2026-03-29T01:30:00Z'),
          timeZone: 'Europe/Ljubljana',
        ),
        now: DateTime.utc(2026, 1, 1),
      );

      expect(projection.sameCivilDay, isTrue);
      expect(projection.preferTimesBesideDay, isTrue);
      expect(projection.start!.timeLabel, '01:30');
      expect(projection.end!.timeLabel, '03:30');
      expect(projection.start!.dateLabel, projection.end!.dateLabel);
    });

    test('floating date-only endpoint keeps its civil date', () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'floating-date',
          title: 'Floating date',
          startsAtRaw: '2026-06-07',
          startsAtHasTime: false,
        ),
      );

      expect(projection.start!.displayValue.year, 2026);
      expect(projection.start!.displayValue.month, 6);
      expect(projection.start!.displayValue.day, 7);
      expect(projection.start!.hasTime, isFalse);
      expect(projection.start!.timeLabel, isNull);
      expect(projection.shape, ProgrammeScheduleShape.singleDay);
    });

    test('rejects an invalid civil endpoint without inventing a date', () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'invalid-civil-date',
          title: 'Invalid civil date',
          startsAtRaw: '2026-02-31',
          startsAtHasTime: false,
        ),
      );

      expect(projection.start, isNull);
      expect(projection.end, isNull);
      expect(projection.shape, ProgrammeScheduleShape.none);
      expect(projection.spokenRange, isNull);
    });

    test('shows a year only outside the endpoint current year', () {
      final projection = _exhibitionSchedule(
        const Exhibition(
          id: 'current-year',
          title: 'Current year',
          startsOn: '2026-06-07',
          startPrecision: 'date',
        ),
        now: DateTime.utc(2026, 6, 1),
      );

      expect(projection.start!.yearShown, isFalse);
      expect(projection.start!.dateLabel, isNot(contains('2026')));
    });

    test('one-sided exhibition schedules identify from and until', () {
      final startOnly = _exhibitionSchedule(
        const Exhibition(
          id: 'from-only',
          title: 'From only',
          startsOn: '2026-07-07',
          startPrecision: 'date',
        ),
      );
      final endOnly = _exhibitionSchedule(
        const Exhibition(
          id: 'until-only',
          title: 'Until only',
          endsOn: '2026-07-08',
          endPrecision: 'date',
        ),
      );

      expect(startOnly.shape, ProgrammeScheduleShape.from);
      expect(startOnly.start!.dateLabel, isNotEmpty);
      expect(startOnly.spokenRange, startsWith('From · '));
      expect(startOnly.end, isNull);
      expect(endOnly.shape, ProgrammeScheduleShape.until);
      expect(endOnly.end!.dateLabel, isNotEmpty);
      expect(endOnly.spokenRange, startsWith('Until · '));
      expect(endOnly.start, isNull);
    });

    test('spoken ranges are exact in English and Slovene', () {
      final englishFrom = _exhibitionSchedule(
        const Exhibition(
          id: 'spoken-from-en',
          title: 'Spoken from',
          startsOn: '2026-07-07',
          startPrecision: 'date',
        ),
      );
      final sloveneFrom = _exhibitionSchedule(
        const Exhibition(
          id: 'spoken-from-sl',
          title: 'Spoken from',
          startsOn: '2026-07-07',
          startPrecision: 'date',
        ),
        locale: 'sl',
      );
      final englishUntil = _exhibitionSchedule(
        const Exhibition(
          id: 'spoken-until-en',
          title: 'Spoken until',
          endsOn: '2026-07-08',
          endPrecision: 'date',
        ),
      );
      final sloveneUntil = _exhibitionSchedule(
        const Exhibition(
          id: 'spoken-until-sl',
          title: 'Spoken until',
          endsOn: '2026-07-08',
          endPrecision: 'date',
        ),
        locale: 'sl',
      );
      const timedEvent = KubusEvent(
        id: 'spoken-timed',
        title: 'Spoken timed range',
        startsAtRaw: '2026-06-07T09:05',
        endsAtRaw: '2026-06-07T10:35',
      );
      final englishTimed = _eventSchedule(timedEvent);
      final sloveneTimed = _eventSchedule(timedEvent, locale: 'sl');

      expect(
        englishFrom.spokenRange,
        'From · ${KubusDateFormat.dMMMy('en').format(DateTime(2026, 7, 7))}',
      );
      expect(
        sloveneFrom.spokenRange,
        'Od · ${KubusDateFormat.dMMMy('sl').format(DateTime(2026, 7, 7))}',
      );
      expect(
        englishUntil.spokenRange,
        'Until · ${KubusDateFormat.dMMMy('en').format(DateTime(2026, 7, 8))}',
      );
      expect(
        sloveneUntil.spokenRange,
        'Do · ${KubusDateFormat.dMMMy('sl').format(DateTime(2026, 7, 8))}',
      );
      expect(
        englishTimed.spokenRange,
        '${KubusDateFormat.dMMMy('en').format(DateTime(2026, 6, 7))}, '
        '09:05–10:35',
      );
      expect(
        sloveneTimed.spokenRange,
        '${KubusDateFormat.dMMMy('sl').format(DateTime(2026, 6, 7))}, '
        '09:05–10:35',
      );
    });

    test(
      'different endpoint zones stay in separate cells and are spoken once',
      () {
        final projection = _exhibitionSchedule(
          const Exhibition(
            id: 'different-zones',
            title: 'Different zones',
            startsAtRaw: '2026-06-07T09:00',
            endsAtRaw: '2026-06-07T10:00',
            timeZone: 'Europe/Ljubljana',
            endTimeZone: 'Europe/London',
          ),
        );

        expect(projection.sameCivilDay, isTrue);
        expect(projection.sameTimeZone, isFalse);
        expect(projection.shape, ProgrammeScheduleShape.twoEndpoints);
        expect(projection.spokenRange, contains('Europe/Ljubljana'));
        expect(projection.spokenRange, contains('Europe/London'));
      },
    );

    test('supports localized 12-hour and 24-hour time preferences', () {
      const event = KubusEvent(
        id: 'clock-mode',
        title: 'Clock mode',
        startsAtRaw: '2026-06-07T13:05',
        timeZone: 'Europe/Ljubljana',
      );

      final twelveHour = _eventSchedule(event, use24HourFormat: false);
      final twentyFourHour = _eventSchedule(event, use24HourFormat: true);

      expect(twelveHour.start!.timeLabel, '1:05 PM');
      expect(twentyFourHour.start!.timeLabel, '13:05');
    });

    test('formats English and Slovene dates from the requested locale', () {
      const event = KubusEvent(
        id: 'locales',
        title: 'Locales',
        startsAtRaw: '2026-06-07',
        startsAtHasTime: false,
      );

      final english = _eventSchedule(event, locale: 'en');
      final slovene = _eventSchedule(event, locale: 'sl');

      expect(english.start!.monthLabel.toLowerCase(), contains('june'));
      expect(slovene.start!.monthLabel.toLowerCase(), contains('junij'));
      expect(slovene.start!.numericDayLabel, startsWith('7'));
      expect(slovene.start!.numericDayLabel, contains('.'));
      expect(english.start!.dateLabel, isNot(slovene.start!.dateLabel));
    });

    test('days in two places are compared as stretches of time', () {
      ProgrammeScheduleProjection between(
        String start,
        String startZone,
        String end,
        String endZone,
      ) =>
          _exhibitionSchedule(
            Exhibition(
              id: '$start-$end',
              title: 'Two places',
              startsAtRaw: start,
              endsAtRaw: end,
              timeZone: startZone,
              endTimeZone: endZone,
            ),
            now: DateTime.utc(2026, 6, 20),
          );
      const east = 'Pacific/Kiritimati';
      const west = 'Pacific/Pago_Pago';

      // 8 June begins in the east while 7 June still has a day to run in the
      // west, so this end is real and has passed.
      for (final (start, end) in [
        ('2026-06-08', '2026-06-07'),
        ('2026-06-08T09:00', '2026-06-07'),
        ('2026-06-08', '2026-06-07T09:00'),
      ]) {
        final overlapping = between(start, east, end, west);
        expect(overlapping.hasContradictoryEndpoints, isFalse, reason: start);
        expect(overlapping.isEnded, isTrue, reason: start);
      }
      for (final (start, startZone, end, endZone) in [
        ('2026-06-10', east, '2026-06-07', west),
        ('2026-06-07', west, '2026-06-07', east),
        ('2026-06-08', west, '2026-06-07', west),
      ]) {
        final wrong = between(start, startZone, end, endZone);
        expect(wrong.hasContradictoryEndpoints, isTrue, reason: '$start $end');
        expect(wrong.isEnded, isFalse, reason: '$start $end');
      }
    });

    test('keeps contradictory endpoints but makes no ended claim', () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'contradictory',
          title: 'Contradictory schedule',
          startsAtRaw: '2026-06-08',
          endsAtRaw: '2026-06-07',
          startsAtHasTime: false,
          endsAtHasTime: false,
        ),
        now: DateTime.utc(2026, 6, 20),
      );

      expect(projection.start, isNotNull);
      expect(projection.end, isNotNull);
      expect(projection.hasContradictoryEndpoints, isTrue);
      expect(projection.hasReliableEnd, isFalse);
      expect(projection.isEnded, isFalse);
      expect(projection.spokenRange, contains(projection.start!.dateLabel));
      expect(projection.spokenRange, contains(projection.end!.dateLabel));
    });

    test('compares fractional seconds for zone-less timed endpoints', () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'fractional-seconds',
          title: 'Fractional seconds',
          startsAtRaw: '2026-06-07T10:00:00.900',
          endsAtRaw: '2026-06-07T10:00:00.100',
        ),
      );

      expect(projection.hasContradictoryEndpoints, isTrue);
      expect(projection.hasReliableEnd, isFalse);
      expect(projection.isEnded, isFalse);

      final microsecondPrecision = _eventSchedule(
        const KubusEvent(
          id: 'microsecond-precision',
          title: 'Microsecond precision',
          startsAtRaw: '2026-06-07T10:00:00.900001',
          endsAtRaw: '2026-06-07T10:00:00.900000',
        ),
      );

      expect(microsecondPrecision.hasContradictoryEndpoints, isTrue);
    });

    test('cancellation is surfaced independently before date display', () {
      final projection = _eventSchedule(
        const KubusEvent(
          id: 'cancelled',
          title: 'Cancelled event',
          startsAtRaw: '2026-06-07',
          startsAtHasTime: false,
          scheduleStatus: 'cancelled',
        ),
      );

      expect(projection.isCancelled, isTrue);
      expect(projection.statusPrecedesSchedule, isTrue);
    });

    test('zero is usable while invalid coordinate values are rejected', () {
      expect(isUsableMapCoordinate(0, 0), isTrue);
      expect(isUsableMapCoordinate(90, 180), isTrue);
      expect(isUsableMapCoordinate(-90, -180), isTrue);
      expect(isUsableMapCoordinate(null, 10), isFalse);
      expect(isUsableMapCoordinate(10, null), isFalse);
      expect(isUsableMapCoordinate(double.nan, 10), isFalse);
      expect(isUsableMapCoordinate(10, double.infinity), isFalse);
      expect(isUsableMapCoordinate(90.0001, 10), isFalse);
      expect(isUsableMapCoordinate(10, -180.0001), isFalse);
    });
  });
}
