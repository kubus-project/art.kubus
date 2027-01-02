import 'package:art_kubus/widgets/detail/record_columns.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_rail_ground.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/island_harness.dart';
import '../../support/qa_font_loader.dart';

/// A phone has a clock at its top. The web has none, so no picture of a
/// browser ever shows what happens under it.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  const bars = EdgeInsets.only(top: 59, bottom: 34);
  final back = find.byKey(const Key('page_back'));
  final ground = find.byKey(const Key('status_ground'));
  final rows = SliverList.builder(
    itemCount: 40,
    itemBuilder: (_, index) => const SizedBox(height: 48, child: Placeholder()),
  );

  Widget record({required bool photograph, ScrollController? controller}) =>
      RecordColumns(
        child: KubusPage(
          title: 'A record',
          place: KubusPlace.map,
          onBack: () {},
          controller: controller,
          coverFullWidth: true,
          coverHasPhoto: photograph,
          cover: Stack(children: [
            Column(children: [
              if (photograph)
                const KubusRailPicture(
                  child: SizedBox(
                    key: Key('photograph'),
                    height: 300,
                    width: double.infinity,
                    child: ColoredBox(color: Colors.teal),
                  ),
                ),
              const SizedBox(height: 200, width: double.infinity),
            ]),
          ]),
          slivers: [rows],
        ),
      );

  testWidgets('a photograph runs under the clock, and Back stands clear of it',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpWithIsland(
      tester,
      record(photograph: true, controller: controller),
      insets: bars,
    );
    expect(tester.getTopLeft(find.byKey(const Key('photograph'))), Offset.zero);
    expect(tester.getTopLeft(back), const Offset(21, 67));
    // Nothing of the photograph is covered.
    expect(
        ground, paints..path(excludes: const [Offset(5, 1), Offset(380, 58)]));

    // Half of the clock's room is left to the photograph.
    controller.jumpTo(270);
    await tester.pump();
    expect(
        ground,
        paints
          ..path(
            includes: const [Offset(5, 40), Offset(380, 58)],
            excludes: const [Offset(5, 10), Offset(380, 28)],
          ));

    // Gone: no word is read through the clock.
    controller.jumpTo(700);
    await tester.pump();
    expect(
        ground, paints..path(includes: const [Offset(5, 1), Offset(380, 58)]));
  });

  testWidgets('a page of words keeps them out from under the clock',
      (tester) async {
    await pumpWithIsland(
      tester,
      KubusPage(
        title: 'Words',
        place: KubusPlace.home,
        island: false,
        slivers: [rows],
      ),
      insets: bars,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pump();
    expect(
        ground, paints..path(includes: const [Offset(5, 1), Offset(380, 58)]));
  });

  for (final width in const [834.0, 1100.0, 1440.0, 2000.0]) {
    testWidgets('a wide window with a clock keeps the same rule at $width',
        (tester) async {
      const bar = EdgeInsets.only(top: 32, bottom: 20);
      await pumpWithIsland(
        tester,
        record(photograph: true),
        size: Size(width, 900),
        insets: bar,
      );
      expect(tester.getTopLeft(find.byKey(const Key('photograph'))).dy, 0);
      expect(tester.getTopLeft(back).dy, greaterThanOrEqualTo(40));
      expect(ground, paints..path(excludes: const [Offset(300, 1)]));

      await pumpWithIsland(
        tester,
        KubusPage(
          title: 'Words',
          place: KubusPlace.home,
          island: false,
          slivers: [rows],
        ),
        size: Size(width, 900),
        insets: bar,
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      expect(
          ground,
          paints
            ..path(
                includes: [const Offset(300, 1), Offset(width / 2 + 90, 31)]));
    });
  }

  testWidgets('where nothing covers the window there is no ground to paint',
      (tester) async {
    await pumpWithIsland(tester, record(photograph: true));
    expect(ground, findsNothing);
    expect(tester.getTopLeft(back), const Offset(21, 34));
  });

  for (final artwork in const [true, false]) {
    for (final photograph in const [true, false]) {
      testWidgets(
          'the menu of ${artwork ? 'an artwork' : 'a record'} '
          '${photograph ? 'with' : 'without'} a photograph stands in one line '
          'with Back, and nothing under it', (tester) async {
        const menu = Key('menu');
        await pumpWithIsland(
          tester,
          RecordColumns(
            child: KubusPage(
              title: 'A record',
              place: KubusPlace.map,
              onBack: () {},
              coverFullWidth: true,
              coverHasPhoto: photograph,
              cover: RecordOpening(
                artwork: artwork,
                artworkFallback: const ColoredBox(color: Colors.teal),
                picture: photograph
                    ? RecordOpeningPicture(
                        url: 'https://example.test/a.jpg',
                        semanticLabel: 'A record',
                        builder: (_, __, ___) =>
                            const ColoredBox(color: Colors.teal),
                      )
                    : null,
                square: const ColoredBox(color: Colors.amber),
                kindLine: const Text('Kind'),
                name: 'A record',
                headTools: const [
                  SizedBox.square(key: menu, dimension: 48),
                ],
              ),
              slivers: [rows],
            ),
          ),
          insets: bars,
        );
        expect(tester.takeException(), isNull);
        expect(tester.getTopLeft(back).dy, 67);
        expect(tester.getTopLeft(find.byKey(menu)).dy, closeTo(67, .01));
        if (!photograph) {
          final large = find.byWidgetPredicate((widget) =>
              widget is ColoredBox &&
              widget.color == (artwork ? Colors.teal : Colors.amber));
          expect(tester.getTopLeft(large.first).dy, 67 + 48 + 21);
        }
      });
    }
  }
}
