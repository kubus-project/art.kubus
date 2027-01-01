import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_distance_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('distance formats are localized in ${locale.languageCode}',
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
      final oneAndFive = locale.languageCode == 'sl' ? '1,5' : '1.5';
      final oneAndThree = locale.languageCode == 'sl' ? '1,3' : '1.3';
      expect(formatDistanceMeters(l10n, 0.4), l10n.mapDistanceHere);
      expect(
        formatDistanceMeters(l10n, 0.4, samePlace: true),
        l10n.detailSamePlace,
      );
      expect(formatDistanceMeters(l10n, 280), l10n.commonDistanceM(280));
      expect(formatDistanceMeters(l10n, 999.4), l10n.commonDistanceM(999));
      expect(
        formatDistanceMeters(l10n, 999.6),
        l10n.commonDistanceKm(locale.languageCode == 'sl' ? '1,0' : '1.0'),
      );
      expect(
        formatDistanceMeters(l10n, 1450),
        l10n.commonDistanceKm(oneAndFive),
      );
      expect(
        formatDistanceMeters(l10n, 1450, away: true),
        '${l10n.commonDistanceKm(oneAndFive)}${l10n.mapDistanceAwaySuffix}',
      );
      expect(
        formatDistanceMeters(l10n, 1250),
        l10n.commonDistanceKm(oneAndThree),
        reason: 'half tenths round up in the active locale',
      );
      expect(
        formatDistanceMeters(l10n, 1.5),
        l10n.commonDistanceM(2),
        reason: 'half metres round up',
      );
    });
  }
}
