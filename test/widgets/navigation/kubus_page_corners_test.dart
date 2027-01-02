import 'package:art_kubus/widgets/navigation/kubus_page_corners.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Corner controls placed by hand belong to the page's first screen.
void main() {
  final corner = find.byKey(const Key('corner'));

  Future<ScrollController> show(
    WidgetTester tester,
    VoidCallback onTap, {
    double statusBar = 0,
  }) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: Padding(
          padding: EdgeInsets.only(top: statusBar),
          child: KubusPageCorners(
            page: SingleChildScrollView(
              controller: scroll,
              child: Column(children: [
                // A row and a box of their own do not move the corners.
                SizedBox(
                  height: 200,
                  child: ListView(
                    key: const Key('inner_row'),
                    scrollDirection: Axis.horizontal,
                    children: const [SizedBox(width: 4000)],
                  ),
                ),
                SizedBox(
                  height: 200,
                  child: ListView(
                    key: const Key('inner_box'),
                    children: const [SizedBox(height: 4000)],
                  ),
                ),
                const SizedBox(height: 3000),
              ]),
            ),
            still: const [
              Positioned(
                  left: 0,
                  top: 20,
                  child: SizedBox.square(key: Key('still'), dimension: 10)),
            ],
            corners: [
              Positioned(
                right: 21,
                top: 22,
                child: IconButton(
                  key: const Key('corner'),
                  onPressed: onTap,
                  icon: const Icon(Icons.language),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
    return scroll;
  }

  testWidgets('they leave with the page and come back with it', (tester) async {
    var taps = 0;
    final scroll = await show(tester, () => taps++);
    final home = tester.getTopLeft(corner);
    await tester.tap(corner);
    expect(taps, 1);

    scroll.jumpTo(30);
    await tester.pump();
    expect(tester.getTopLeft(corner), home - const Offset(0, 30));
    await tester.tapAt(tester.getCenter(corner));
    expect(taps, 2);

    scroll.jumpTo(400);
    await tester.pump();
    expect(tester.getRect(corner).bottom, lessThan(0));
    expect(tester.getTopLeft(find.byKey(const Key('still'))).dy, 20);

    scroll.jumpTo(0);
    await tester.pump();
    expect(tester.getTopLeft(corner), home);
  });

  testWidgets('a scroll view inside the page does not move them',
      (tester) async {
    await show(tester, () {});
    final home = tester.getTopLeft(corner);
    await tester.drag(find.byKey(const Key('inner_row')), const Offset(-90, 0));
    await tester.drag(find.byKey(const Key('inner_box')), const Offset(0, -90));
    await tester.pump();
    expect(tester.getTopLeft(corner), home);
  });

  testWidgets('below a status bar they are cut where the page is cut',
      (tester) async {
    final scroll = await show(tester, () {}, statusBar: 24);
    scroll.jumpTo(40);
    await tester.pump();
    final cut = find.ancestor(of: corner, matching: find.byType(ClipRect));
    expect(tester.getRect(corner).top, lessThan(24));
    expect(tester.getRect(cut.first).top, 24);
  });
}
