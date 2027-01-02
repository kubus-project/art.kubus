import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_count_format.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/utils/day_first_material.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('dates and counts are localized in ${locale.languageCode}',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Text('ready')),
        ),
      );

      final l10n = AppLocalizations.of(tester.element(find.text('ready')))!;
      final start = DateTime.utc(2026, 12, 20, 10);
      final sameDay = DateTime.utc(2026, 12, 20, 22);
      final end = DateTime.utc(2026, 12, 22, 10);
      final date = KubusDateFormat.dMMMy(l10n.localeName);
      // An installed app follows the phone; this one asks for no 24 hours.
      final clock = locale.languageCode == 'en' ? 'h:mm a' : 'HH:mm';

      expect(
        KubusDateFormat.dateTime(tester.element(find.text('ready')), start),
        '${date.format(start.toLocal())} ${DateFormat(clock, 'en').format(start.toLocal())}',
      );

      expect(
        KubusDateFormat.range(start, sameDay, locale: l10n.localeName),
        date.format(start),
      );
      expect(
        KubusDateFormat.range(start, end, locale: l10n.localeName),
        '${date.format(start)} \u2192 ${date.format(end)}',
      );
      expect(
        KubusDateFormat.range(null, end, locale: l10n.localeName),
        date.format(end),
      );
      expect(
        KubusDateFormat.relative(
          l10n,
          start,
          now: DateTime.utc(2026, 12, 22, 12),
        ),
        l10n.commonTimeAgoDays(2),
      );
      expect(
        KubusDateFormat.relative(
          l10n,
          DateTime.utc(2026, 12, 22, 11, 30),
          now: DateTime.utc(2026, 12, 22, 12),
        ),
        l10n.commonTimeAgoMinutes(30),
      );
      expect(
        KubusDateFormat.relative(
          l10n,
          DateTime.utc(2026, 12, 22, 11, 59, 59),
          now: DateTime.utc(2026, 12, 22, 12),
        ),
        l10n.commonTimeAgoJustNow,
      );
      expect(
        formatCompactCount(1280, locale: l10n.localeName),
        NumberFormat.compact(locale: l10n.localeName).format(1280),
      );
    });
  }

  test('years ago are counted in Slovene', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    final now = DateTime.utc(2026, 12, 22);
    String ago(int years) => KubusDateFormat.relative(
          sl,
          now.subtract(Duration(days: years * 365 + 10)),
          now: now,
        );
    expect(ago(1), 'pred 1 letom');
    expect(ago(2), 'pred 2 letoma');
    expect(ago(3), 'pred 3 leti');
    expect(ago(5), 'pred 5 leti');
  });

  testWidgets('an hour follows the clock the device or the browser asks for',
      (tester) async {
    final at = DateTime.utc(2026, 12, 20, 19, 5);
    for (final (wanted, shown) in const [(true, '19:05'), (false, '7:05 PM')]) {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(alwaysUse24HourFormat: wanted),
          child: Builder(
              builder: (context) =>
                  Text(KubusDateFormat.wallClock(context, at))),
        ),
      ));
      expect(find.text(shown), findsOneWidget);
    }
  });
  test('a Slovene day number has its dot, once', () {
    final at = DateTime(2027, 1, 2);
    expect(KubusDateFormat.dayNumber(at, 'en'), '2');
    expect(KubusDateFormat.dayNumber(at, 'sl'), '2.');
    expect(KubusDateFormat.dayNumber(DateTime(2027, 1, 30), 'sl'), '30.');
  });

  test('English dates stand day, month, year', () {
    final at = DateTime(2027, 1, 2);
    for (final locale in ['en', 'en_US', null]) {
      expect(KubusDateFormat.dMMMy(locale).format(at), '2 Jan 2027');
      expect(KubusDateFormat.dMMMMy(locale).format(at), '2 January 2027');
      expect(KubusDateFormat.dMMM(locale).format(at), '2 Jan');
      expect(KubusDateFormat.dMMMM(locale).format(at), '2 January');
      expect(KubusDateFormat.eDMMM(locale).format(at), 'Sat 2 Jan');
      expect(
          KubusDateFormat.eeeeDMMMM(locale).format(at), 'Saturday, 2 January');
      expect(KubusDateFormat.dM(locale).format(at), '2/1');
    }
    // Slovene keeps its own.
    expect(KubusDateFormat.dMMMy('sl').format(at),
        DateFormat.yMMMd('sl').format(at));
    expect(KubusDateFormat.dayMonth(at, locale: 'en'), '2 January');
    expect(KubusDateFormat.long(at, locale: 'en'), '2 January 2027');
  });

  test('one day is written once, two with the mark that was asked for', () {
    String? range(DateTime? start, DateTime? end) =>
        KubusDateFormat.range(start, end, locale: 'en', separator: ' \u2013 ');
    final first = DateTime(2027, 1, 2, 10);
    expect(range(first, DateTime(2027, 1, 2, 18)), '2 Jan 2027');
    expect(range(first, DateTime(2027, 2, 1)), '2 Jan 2027 \u2013 1 Feb 2027');
    expect(range(null, first), '2 Jan 2027');
    expect(range(null, null), isNull);
  });

  testWidgets('the calendars and lists of the platform follow the same order',
      (tester) async {
    late MaterialLocalizations dates;
    Widget app(Locale locale) => MaterialApp(
          locale: locale,
          localizationsDelegates: kubusLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(builder: (context) {
            dates = MaterialLocalizations.of(context);
            return const SizedBox();
          }),
        );
    final at = DateTime(2027, 1, 2);
    await tester.pumpWidget(app(const Locale('en')));
    expect(dates.formatShortDate(at), '2 Jan 2027');
    expect(dates.formatMediumDate(at), 'Sat 2 Jan');
    expect(dates.formatFullDate(at), 'Saturday, 2 January 2027');
    expect(dates.formatCompactDate(at), '02/01/2027');
    expect(dates.parseCompactDate('02/01/2027'), at);
    expect(dates.dateHelpText, 'dd/mm/yyyy');
    expect(dates.firstDayOfWeekIndex, 1);
    // The clock still follows the phone.
    expect(
        dates.formatTimeOfDay(const TimeOfDay(hour: 19, minute: 5)), '7:05 PM');
    expect(dates.okButtonLabel, 'OK');

    await tester.pumpWidget(app(const Locale('sl')));
    await tester.pump();
    expect(dates.formatShortDate(at), DateFormat.yMMMd('sl').format(at));
  });
}
