import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_count_format.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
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
      final date = DateFormat.yMMMd(l10n.localeName);
      final dateAndTime = DateFormat.yMMMd(l10n.localeName).add_jm();

      expect(
        KubusDateFormat.dateTime(start, locale: l10n.localeName),
        dateAndTime.format(start.toLocal()),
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
}
