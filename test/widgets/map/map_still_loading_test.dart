import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/map/map_still_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, Size size, Locale locale,
      {double scale = 1, VoidCallback? onTap}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Stack(children: [
          Positioned.fill(
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque, onTap: onTap)),
          const Positioned.fill(child: MapStillLoading()),
        ]),
      ),
    ));
  }

  testWidgets('says nothing for three seconds, then that the map is coming',
      (tester) async {
    var taps = 0;
    await pump(tester, const Size(390, 844), const Locale('en'),
        onTap: () => taps++);
    await tester.pump(const Duration(milliseconds: 2900));
    expect(find.text('The map is still loading.'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('The map is still loading.'), findsOneWidget);
    // It never takes a press from the map.
    await tester.tap(find.text('The map is still loading.'),
        warnIfMissed: false);
    expect(taps, 1);
  });

  for (final (locale, words) in const [
    (Locale('en'), 'The map is still loading.'),
    (Locale('sl'), 'Zemljevid se še nalaga.'),
  ]) {
    for (final (size, scale) in const [
      (Size(360, 669), 1.0),
      (Size(390, 844), 1.0),
      (Size(390, 844), 2.0),
      (Size(834, 1112), 1.0),
      (Size(1440, 900), 1.0),
    ]) {
      testWidgets(
          'stands clear of the tools ($locale, ${size.width}, ${scale}x)',
          (tester) async {
        await pump(tester, size, locale, scale: scale);
        await tester.pump(const Duration(seconds: 4));
        expect(find.text(words), findsOneWidget);
        final plate = tester.getRect(find.byType(KubusOffsetBlock));
        if (size.width < 761) {
          // The offset block is painted outside the plate.
          expect(plate.right + KubusOffsetBlock.phoneDepth,
              lessThan(size.width - 21 - 48));
          expect(plate.left, greaterThanOrEqualTo(21));
          // Above the card that asks about analytics. The test letters are
          // twice as wide as the real ones, so large text is not measured here.
          if (scale == 1) expect(plate.bottom, lessThan(size.height / 2));
        } else {
          expect(plate.center.dx, closeTo(size.width / 2, 1));
          expect(plate.center.dy, closeTo(size.height / 2, 1));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
