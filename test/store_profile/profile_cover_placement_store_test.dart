import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/profile_cover_placement_screen.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image_lib;
import 'package:provider/provider.dart';

import 'store_profile_test_helpers.dart';

Uint8List _coverBytes() {
  final image = image_lib.Image(width: 192, height: 108)
    ..clear(image_lib.ColorRgb8(30, 80, 120));
  return Uint8List.fromList(image_lib.encodePng(image));
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  storeProfileWidgetTest(
    'desktop cover preview omits the wallet square in the store profile',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => ProfileProvider()),
            ChangeNotifierProvider(create: (_) => NotificationProvider()),
            ChangeNotifierProvider(create: (_) => CollabProvider()),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ProfileCoverPlacementScreen(
              bytes: _coverBytes(),
              fileName: 'cover.png',
              portraitBuilder: (_) => const SizedBox.expand(),
              onUseCover: (_, __, ___) async => true,
            ),
          ),
        ),
      );
      await _settle(tester);

      expect(
        find.byKey(const Key('profile_cover_view_desktop')),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.wallet,
        ),
        findsNothing,
      );
    },
  );
}
