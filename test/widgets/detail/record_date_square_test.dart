import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/widgets/common/kubus_ink_numeral.dart';
import 'package:art_kubus/widgets/detail/record_date_square.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../../support/qa_font_loader.dart';

ProgrammeScheduleProjection _eventSchedule({
  required String locale,
  required DateTime start,
  DateTime? end,
}) =>
    ProgrammeScheduleProjection.forEvent(
      KubusEvent(
          id: 'date-event', title: 'Date event', startsAt: start, endsAt: end),
      locale: locale,
      now: DateTime(2026, 12, 26),
      use24HourFormat: true,
      formatTime: (_, {required use24HourFormat}) => '18:00',
      words: ProgrammeRangeWords(
        fromDay: (day) => locale == 'sl' ? 'Od $day' : 'From $day',
        untilDay: (day) => locale == 'sl' ? 'Do $day' : 'Until $day',
        untilTime: (time) => locale == 'sl' ? 'Do $time' : 'Until $time',
      ),
    );

ProgrammeScheduleProjection _exhibitionSchedule({
  required String locale,
  required DateTime start,
  DateTime? end,
}) =>
    ProgrammeScheduleProjection.forExhibition(
      Exhibition(
        id: 'date-exhibition',
        title: 'Date exhibition',
        startsAt: start,
        endsAt: end,
      ),
      locale: locale,
      now: DateTime(2026, 12, 26),
      use24HourFormat: true,
      formatTime: (_, {required use24HourFormat}) => '18:00',
      words: ProgrammeRangeWords(
        fromDay: (day) => locale == 'sl' ? 'Od $day' : 'From $day',
        untilDay: (day) => locale == 'sl' ? 'Do $day' : 'Until $day',
        untilTime: (time) => locale == 'sl' ? 'Do $time' : 'Until $time',
      ),
    );

/// The figure as it is drawn: moved left by its own margin, so that its ink,
/// not its box, stands on the line.
Rect _figure(WidgetTester tester, String key) => tester.getRect(find.descendant(
    of: find.byKey(ValueKey<String>(key)), matching: find.byType(Text)));

/// The ink of the figure: without the margin the letter keeps at its left.
Rect _ink(WidgetTester tester, String key) {
  final figure = _figure(tester, key);
  final numeral =
      tester.widget<KubusInkNumeral>(find.byKey(ValueKey<String>(key)));
  final drawn = tester.renderObject<RenderBox>(find.descendant(
      of: find.byKey(ValueKey<String>(key)), matching: find.byType(Text)));
  final lead = KubusInkNumeral.lead(numeral.text, numeral.style.fontSize!,
          spacing: numeral.style.letterSpacing!) *
      figure.width /
      drawn.size.width;
  return Rect.fromLTRB(
      figure.left + lead, figure.top, figure.right, figure.bottom);
}

Widget _app(Locale locale, Widget child) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    await initializeDateFormatting('en');
    await initializeDateFormatting('sl');
  });

  for (final side in [254.0, 167.5, 437.0, 348.0]) {
    testWidgets('record date square fills ${side}px without a second label',
        (tester) async {
      await tester.pumpWidget(
        _app(
          const Locale('en'),
          SizedBox.square(
            dimension: side,
            child: RecordDateSquare(
              key: const ValueKey('record-date-square'),
              projection: _eventSchedule(
                locale: 'en',
                start: DateTime(2026, 12, 31, 18),
                end: DateTime(2027, 1, 2, 20),
              ),
              exhibition: false,
            ),
          ),
        ),
      );

      expect(tester.getSize(find.byKey(const ValueKey('record-date-square'))),
          Size.square(side));
      expect(find.text('Thursday'), findsOneWidget);
      expect(find.text('December'), findsOneWidget);
      expect(find.text('January'), findsNothing);
      expect(find.text('2026'), findsNothing);
      expect(find.text('2027'), findsNothing);
      expect(find.text('18:00'), findsNothing);
    });
  }

  for (final side in [254.0, 167.5, 437.0, 348.0]) {
    for (final (start, end) in <(DateTime, DateTime)>[
      (DateTime(2027, 3, 10), DateTime(2027, 3, 30)),
      (DateTime(2027, 5, 28), DateTime(2027, 5, 31)),
      (DateTime(2027, 6, 1), DateTime(2027, 6, 2)),
    ]) {
      testWidgets(
        'exhibition days $start to $end stay whole and inside $side',
        (tester) async {
          await tester.pumpWidget(
            _app(
              const Locale('en'),
              SizedBox.square(
                dimension: side,
                child: RecordDateSquare(
                  key: const ValueKey<String>('record-date-square'),
                  projection: _exhibitionSchedule(
                    locale: 'en',
                    start: start,
                    end: end,
                  ),
                  exhibition: true,
                ),
              ),
            ),
          );

          final square =
              tester.getRect(find.byKey(const ValueKey('record-date-square')));
          final first = _ink(tester, 'programme-schedule-start-day-number');
          final last = _ink(tester, 'programme-schedule-end-day-number');
          final inset = 13 * side / 254;
          expect(first.left, greaterThanOrEqualTo(square.left + inset - .01));
          expect(first.right, lessThanOrEqualTo(square.right - inset + .01));
          expect(last.left, greaterThanOrEqualTo(square.left + inset - .01));
          expect(last.right, lessThanOrEqualTo(square.right - inset + .01));
          expect(first.center.dy, closeTo(last.center.dy, .01));
          expect(find.text('${start.day}'), findsOneWidget);
          expect(find.text('${end.day}'), findsOneWidget);
          expect(find.text(DateFormat.EEEE('en').format(start)), findsNothing);
          expect(find.text(DateFormat.EEEE('en').format(end)), findsNothing);
          expect(find.text('18:00'), findsNothing);
          expect(
              find.byKey(const ValueKey('record-date-square')), findsOneWidget);
        },
      );
    }
  }

  // The squares of phones and tablets, from 768 to 900 and from 320 to 430.
  for (final side in [129.0, 134.0, 143.0, 152.0, 160.0, 188.0]) {
    for (final locale in ['en', 'sl']) {
      for (final (start, end) in [
        (DateTime(2026, 12, 26), DateTime(2027, 1, 28)),
        (DateTime(2027, 9, 20), DateTime(2027, 11, 30)),
        (DateTime(2027, 5, 1), DateTime(2027, 5, 2)),
      ]) {
        testWidgets(
            'the months of $start to $end are never under 15 px, '
            '$side $locale', (tester) async {
          await tester.pumpWidget(_app(
            Locale(locale),
            SizedBox.square(
              dimension: side,
              child: RecordDateSquare(
                projection:
                    _exhibitionSchedule(locale: locale, start: start, end: end),
                exhibition: true,
              ),
            ),
          ));
          for (final day in [start, end]) {
            final long = DateFormat.MMMM(locale).format(day);
            final short = DateFormat.MMM(locale).format(day);
            final month = find.byWidgetPredicate((widget) =>
                widget is Text &&
                (widget.data == long || widget.data == short));
            expect(month, findsWidgets);
            for (final element in month.evaluate()) {
              final box = element.renderObject! as RenderBox;
              final drawn = MatrixUtils.transformRect(
                  box.getTransformTo(null), Offset.zero & box.size);
              final size = (element.widget as Text).style!.fontSize! *
                  drawn.width /
                  box.size.width;
              expect(size, greaterThanOrEqualTo(14.99));
            }
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('Slovene and English one day names are localized',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      final language = locale.languageCode;
      await tester.pumpWidget(
        _app(
          locale,
          SizedBox.square(
            dimension: 254,
            child: RecordDateSquare(
              projection: _eventSchedule(
                locale: language,
                start: DateTime(2026, 12, 31, 18),
                end: DateTime(2026, 12, 31, 20),
              ),
              exhibition: false,
            ),
          ),
        ),
      );

      expect(
          find.text(language == 'sl' ? 'četrtek' : 'Thursday'), findsOneWidget);
      expect(find.text(language == 'sl' ? 'december' : 'December'),
          findsOneWidget);
    }
  });

  testWidgets('the full weekday scales inside a small square at 200 percent',
      (tester) async {
    final projection = _eventSchedule(
      locale: 'en',
      start: DateTime(2026, 12, 31, 18),
      end: DateTime(2026, 12, 31, 20),
    );
    await tester.pumpWidget(
      _app(
        const Locale('en'),
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SizedBox.square(
            dimension: 167.5,
            child: RecordDateSquare(
              key: const ValueKey<String>('scaled-date-square'),
              projection: projection,
              exhibition: false,
            ),
          ),
        ),
      ),
    );

    final square = tester.getRect(find.byKey(
      const ValueKey<String>('scaled-date-square'),
    ));
    final weekday = tester.getRect(
      find.byKey(const ValueKey<String>('public-event-weekday')),
    );
    expect(find.text('Thursday'), findsOneWidget);
    expect(weekday.left, greaterThanOrEqualTo(square.left));
    expect(weekday.right, lessThanOrEqualTo(square.right));
    expect(tester.takeException(), isNull);

    final semantics = tester.ensureSemantics();
    expect(
      tester
          .getSemantics(
            find.bySemanticsLabel(projection.start!.spokenDateLabel),
          )
          .label,
      projection.start!.spokenDateLabel,
    );
    semantics.dispose();
  });

  testWidgets('an open exhibition end says From or Od and is one sentence',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      final projection = _exhibitionSchedule(
        locale: locale.languageCode,
        start: DateTime(2026, 12, 31),
      );
      await tester.pumpWidget(
        _app(
          locale,
          SizedBox.square(
            dimension: 167.5,
            child: RecordDateSquare(
              key: const ValueKey('open-ended-date'),
              projection: projection,
              exhibition: true,
            ),
          ),
        ),
      );

      final semantics = tester.ensureSemantics();
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey('open-ended-date')))
            .label,
        '${locale.languageCode == 'sl' ? 'Od' : 'From'} '
        '${projection.start!.spokenDateLabel}',
      );
      semantics.dispose();
      // R77: the word alone stands over the large day.
      expect(find.text(locale.languageCode == 'sl' ? 'Od' : 'From'),
          findsOneWidget);
    }
  });

  for (final side in [167.5, 254.0]) {
    for (final locale in ['en', 'sl']) {
      testWidgets('the rule stands midway between two days, $side $locale',
          (tester) async {
        await tester.pumpWidget(
          _app(
            Locale(locale),
            SizedBox.square(
              dimension: side,
              child: RecordDateSquare(
                projection: _exhibitionSchedule(
                  locale: locale,
                  start: DateTime(2026, 12, 21, 18),
                  end: DateTime(2027, 1, 23, 20),
                ),
                exhibition: true,
              ),
            ),
          ),
        );
        final first = _figure(tester, 'programme-schedule-start-day-number');
        final second = _figure(tester, 'programme-schedule-end-day-number');
        final rule = tester.getRect(
            find.byKey(const ValueKey<String>('programme-schedule-rule')));
        expect(rule.center.dx, closeTo((first.right + second.left) / 2, .6));
        expect(rule.left, greaterThan(first.right));
        expect(rule.right, lessThan(second.left));
      });
    }
  }
}
