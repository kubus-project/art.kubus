import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

void main() {
  for (final (name, page) in const <(String, Widget)>[
    ('event', EventDetailScreen(eventId: 'event-1')),
    ('exhibition', ExhibitionDetailScreen(exhibitionId: 'exhibition-1')),
  ]) {
    testWidgets('16 the rail marks Map over an $name page, as the island does',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final links = DeepLinkProvider();
      addTearDown(links.dispose);
      final prior = FlutterError.onError;
      await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        extraProviders: [ChangeNotifierProvider.value(value: links)],
        child: const DesktopShell(),
      );
      var scope =
          tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
      // What a shared link does: Home beneath, the record on top.
      scope.pushScreen(DesktopSubScreen(title: name, child: page));
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      FlutterError.onError = prior;
      expect(
        tester
            .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
            .selected,
        {KubusPlace.map},
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
