import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/node_fixtures.dart';
import 'store_profile_test_helpers.dart';

void main() {
  storeProfileWidgetTest('the Node page shows no reward or settlement wording',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<KubusNodeProvider>(
            create: (_) =>
                FakeNode(snapshot: fullSnapshot, settings: fullSettings),
          ),
          ChangeNotifierProvider(create: (_) => AvailabilityOperatorProvider()),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: KubusNodeScreen(embedded: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The page is there, so an absent word means something.
    expect(find.textContaining('Studio tower'), findsWidgets);
    for (final word in const ['KUB8', 'Settlement', 'reward', 'Contribution']) {
      expect(find.textContaining(word), findsNothing, reason: word);
    }
    expect(tester.takeException(), isNull);
  });
}
