import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

void main() {
  const visited = <String>[
    'map',
    'community',
    'marketplace',
    'achievements',
    'dao_hub',
    'studio',
    'institution_hub',
  ];

  for (final scenario in const <(String, Locale, double)>[
    ('en 1x', Locale('en'), 1.0),
    ('sl 2x text', Locale('sl'), 2.0),
  ]) {
    testWidgets('desktop Home recorded quick actions lay out (${scenario.$1})',
        (tester) async {
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: qaShellHost(const DesktopHomeScreen()),
        // Tall enough that the lazily built quick-actions section is laid
        // out at 2x text too.
        size: const Size(1440, 4000),
        locale: scenario.$2,
        textScale: scenario.$3,
        signedInProfile: qaOwner(),
        extraProviders: [qaNavigationWithVisits(visited)],
      );
      final shortcuts =
          tester.widget<HomeFlow>(find.byType(HomeFlow)).shortcuts;
      // Hand error reporting back before expecting: a failing expect while
      // the harness hook collects errors would hang the test.
      FlutterError.onError = prior;
      expect(errors, isEmpty, reason: errors.join(' | '));
      expect(shortcuts.length, AppConfig.enableWeb3 ? visited.length : 5);
      expect(shortcuts.map((e) => e.id), everyElement(isIn(visited)));
    });
  }
}
