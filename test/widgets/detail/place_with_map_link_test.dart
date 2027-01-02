import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/detail/place_square.dart';
import 'package:art_kubus/widgets/detail/place_with_map_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  Future<(Rect, Rect)> pump(WidgetTester tester, double width, String words,
      {double textScale = 1, bool small = false}) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('sl'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: Builder(
                builder: (context) => PlaceWithMapLink(
                  words: words,
                  small: small,
                  place: Text(words,
                      style: small
                          ? KubusFamilyType.of(context).small
                          : KubusFamilyType.of(context).body),
                  link: (beside) => TextButton(
                    onPressed: () {},
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(44, 48),
                      textStyle: placeLinkStyle(context),
                    ),
                    child: Text(AppLocalizations.of(context)!.commonOpenOnMap,
                        key: ValueKey<bool>(beside)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return (
      tester.getRect(find.text(words)),
      tester.getRect(find.byWidgetPredicate((w) => w.key is ValueKey<bool>)),
    );
  }

  const long = 'Cesta na Brdo 49, 1000 Ljubljana, Slovenia';

  testWidgets('a place and its link share a line where both fit whole',
      (tester) async {
    final (place, link) = await pump(tester, 560, long);
    expect(find.byKey(const ValueKey<bool>(true)), findsOneWidget);
    expect(link.left, closeTo(place.right + 21, 1));
    expect(link.top, lessThan(place.bottom));
  });

  testWidgets('a place that would break keeps its line, the link goes under it',
      (tester) async {
    final (single, _) = await pump(tester, 560, long);
    // Wide enough for the place, not for the two.
    final (place, link) = await pump(tester, single.width + 60, long);
    expect(find.byKey(const ValueKey<bool>(false)), findsOneWidget);
    expect(place.height, closeTo(single.height, 0.5));
    expect(link.left, closeTo(place.left, 0.5));
    expect(link.top, greaterThanOrEqualTo(place.bottom));
  });

  testWidgets('in the small type the two stand 13 apart', (tester) async {
    final (place, link) = await pump(tester, 560, long, small: true);
    expect(link.left, closeTo(place.right + 13, 1));
  });

  testWidgets('a place of two letters keeps its room for a finger',
      (tester) async {
    // The words and the link alone would fit.
    final (place, link) = await pump(tester, 560, 'MG', small: true);
    final words = place.width + 13 + link.width;
    await pump(tester, words + 2, 'MG', small: true);
    expect(find.byKey(const ValueKey<bool>(false)), findsOneWidget);
    await pump(tester, 48 + 13 + link.width + 2, 'MG', small: true);
    expect(find.byKey(const ValueKey<bool>(true)), findsOneWidget);
  });

  testWidgets('larger letters are counted', (tester) async {
    await pump(tester, 560, long, textScale: 1.5);
    expect(find.byKey(const ValueKey<bool>(false)), findsOneWidget);
  });
}
