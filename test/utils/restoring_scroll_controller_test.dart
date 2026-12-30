import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/restoring_scroll_controller.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/island_harness.dart';

/// The wanted offset survives lists that arrive after the first frame.
void main() {
  final bucket = PageStorageBucket();

  Widget page(RestoringScrollController controller, double height) =>
      MaterialApp(
        home: PageStorage(
          bucket: bucket,
          child: SingleChildScrollView(
            controller: controller,
            child: SizedBox(height: height, width: double.infinity),
          ),
        ),
      );

  Future<RestoringScrollController> leaveAt(
      WidgetTester tester, double offset) async {
    final first = RestoringScrollController('page');
    await tester.pumpWidget(page(first, 6000));
    first.jumpTo(offset);
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    final next = RestoringScrollController('page');
    addTearDown(next.dispose);
    return next;
  }

  testWidgets('applies a deep offset once late content is tall enough',
      (tester) async {
    final controller = await leaveAt(tester, 3000);
    await tester.pumpWidget(page(controller, 900));
    expect(controller.offset, lessThan(3000));
    await tester.pumpWidget(page(controller, 1600));
    await tester.pumpWidget(page(controller, 6000));
    await tester.pump();
    expect(controller.offset, 3000);
    // Applied once: later growth moves nothing.
    controller.jumpTo(100);
    await tester.pumpWidget(page(controller, 7000));
    await tester.pump();
    expect(controller.offset, 100);
  });

  testWidgets('is dropped as soon as the person scrolls', (tester) async {
    final controller = await leaveAt(tester, 3000);
    await tester.pumpWidget(page(controller, 1600));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 200));
    await tester.pumpAndSettle();
    final chosen = controller.offset;
    await tester.pumpWidget(page(controller, 6000));
    await tester.pump();
    expect(controller.offset, chosen);
  });

  testWidgets('is kept when the page leaves before the content arrives',
      (tester) async {
    final controller = await leaveAt(tester, 3000);
    await tester.pumpWidget(page(controller, 900));
    await tester.pumpWidget(const SizedBox.shrink());
    final later = RestoringScrollController('page');
    addTearDown(later.dispose);
    await tester.pumpWidget(page(later, 6000));
    await tester.pump();
    expect(later.offset, 3000);
  });

  // One key above a page would give its offset, a double, to everything in it.
  testWidgets('what stands inside the page never shares its slot',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final visit = PageVisitBucket();
    Widget page(Key key, {bool long = true}) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PageStorage(
            bucket: visit,
            child: KeyedSubtree(
              key: key,
              child: MultiProvider(
                providers: islandReads(person: true),
                child: KubusPage(
                  title: 'Node',
                  place: KubusPlace.profile,
                  island: false,
                  slivers: [
                    SliverList.list(children: [
                      const SizedBox(height: 300),
                      const ExpansionTile(
                        title: Text('How calculated'),
                        children: [Text('One answer')],
                      ),
                      SizedBox(
                        height: 200,
                        child: PageView(children: const [
                          Text('Photo 1'),
                          Text('Photo 2'),
                          Text('Photo 3'),
                        ]),
                      ),
                      const SizedBox(height: 3000),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        );
    ScrollableState scroll() => tester.state<ScrollableState>(find
        .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable))
        .first);

    await tester.pumpWidget(page(const ValueKey('first')));
    await tester.pumpAndSettle();
    scroll().position.jumpTo(220);
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(const ValueKey('second')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(scroll().position.pixels, 220);
    expect(find.text('Photo 1'), findsOneWidget);

    // What the row and the pager remember is not the page's place either.
    await tester.tap(find.text('How calculated'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(-380, 0));
    await tester.pumpAndSettle();
    expect(find.text('Photo 2'), findsOneWidget);
    await tester.pumpWidget(page(const ValueKey('third')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(scroll().position.pixels, 220);
  });

  // While a record is read the page carries the name of its kind.
  testWidgets('a page finds its place although its title came later',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final visit = PageVisitBucket();
    Widget page(Key key, String title, {required double height}) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PageStorage(
            bucket: visit,
            child: KeyedSubtree(
              key: key,
              child: MultiProvider(
                providers: islandReads(person: true),
                child: KubusPage(
                  title: title,
                  rememberedAs: 'exhibition:e1',
                  place: KubusPlace.map,
                  island: false,
                  slivers: [
                    SliverToBoxAdapter(child: SizedBox(height: height)),
                  ],
                ),
              ),
            ),
          ),
        );
    ScrollableState scroll() => tester.state<ScrollableState>(find
        .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable))
        .first);

    const first = ValueKey('first');
    await tester.pumpWidget(page(first, 'Exhibition', height: 100));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(first, 'Light', height: 4000));
    await tester.pumpAndSettle();
    scroll().position.jumpTo(900);
    await tester.pumpAndSettle();

    // Back builds the page again, this time with the record at hand.
    await tester
        .pumpWidget(page(const ValueKey('second'), 'Light', height: 4000));
    await tester.pumpAndSettle();
    expect(scroll().position.pixels, 900);
  });

  testWidgets('a pager in a row of a list kept by a key starts at its first',
      (tester) async {
    final list = ListView.builder(
      key: const PageStorageKey<String>('posts'),
      itemCount: 12,
      itemBuilder: (_, index) => OwnPlace(
        child: SizedBox(
          height: 500,
          child: PageView(
            children: [for (var n = 1; n < 4; n++) Text('$index photo $n')],
          ),
        ),
      ),
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: list)));
    await tester.drag(find.byType(ListView), const Offset(0, -1800));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1800));
    await tester.pumpAndSettle();
    expect(find.textContaining('photo 1'), findsWidgets);
    expect(find.textContaining('photo 3'), findsNothing);
  });
}
