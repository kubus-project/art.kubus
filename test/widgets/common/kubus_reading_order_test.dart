import 'package:art_kubus/widgets/common/kubus_reading_order.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/semantics_tree.dart';

/// The two places the phone Feed needs it: two columns whose rows interleave,
/// and a banner that floats over the top of a list.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: child)),
      );

  Widget button(String name) => SizedBox(
        height: 48,
        child: TextButton(onPressed: () {}, child: Text(name)),
      );

  testWidgets('parts are read and focused by number, not by position',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      KubusReadingOrder(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KubusReadingOrderPart(
              order: 0,
              child: Padding(
                padding: const EdgeInsets.only(top: 60),
                child: button('left'),
              ),
            ),
            KubusReadingOrderPart(
              order: 1,
              child: Column(children: [button('one'), button('two')]),
            ),
          ],
        ),
      ),
    );
    expect(readingOrder(tester), ['left', 'one', 'two']);
    expect(await tabOrder(tester, 3), ['left', 'one', 'two']);
    semantics.dispose();
  });

  testWidgets('a banner over a list is read and focused before the list',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      KubusReadingOrder(
        child: Stack(
          children: [
            KubusReadingOrderPart(
              order: 1,
              child: ListView(children: [button('first'), button('second')]),
            ),
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: Center(
                child: KubusReadingOrderPart(order: 0, child: button('new')),
              ),
            ),
          ],
        ),
      ),
    );
    expect(readingOrder(tester), ['new', 'first', 'second']);
    expect(await tabOrder(tester, 3), ['new', 'first', 'second']);
    semantics.dispose();
  });
}
