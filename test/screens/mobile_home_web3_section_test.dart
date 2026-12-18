import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/home/home_labs.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget surface(Widget child, {double scale = 1, String locale = 'en'}) =>
    MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(locale),
        home: Builder(
            builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(scale)),
                child: Scaffold(body: SingleChildScrollView(child: child)))));

void main() {
  for (final connected in [true, false]) {
    testWidgets('labs respect store and wallet gates ($connected)',
        (tester) async {
      var locked = 0, dao = 0, editions = 0;
      await tester.pumpWidget(surface(HomeLabs(
          connected: connected,
          onDao: () => dao++,
          onMarketplace: () => editions++,
          onLocked: () => locked++)));
      await tester.pumpAndSettle();
      final rows = find.byType(HomeRow);
      if (!AppConfig.enableWeb3) {
        expect(rows, findsNothing);
        return;
      }
      expect(rows, findsNWidgets(2));
      expect(tester.getTopLeft(find.text('Digital editions')).dy,
          lessThan(tester.getTopLeft(find.text('Community governance')).dy));
      await tester.tap(rows.first);
      await tester.tap(rows.last);
      expect([locked, dao, editions], connected ? [0, 1, 1] : [2, 0, 0]);
    });
  }
}
