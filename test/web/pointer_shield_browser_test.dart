@TestOn('browser')
library;

import 'package:art_kubus/widgets/common/kubus_pointer_shield.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

void main() {
  // The test bundle makes no real browser elements, so this asks where the
  // element would stand: outside the order of the Tab key, its child inside.
  testWidgets('a shield is no stop of the Tab key, its child is one',
      (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(MaterialApp(
      home: KubusPointerShield(
        child: TextButton(
          focusNode: node,
          onPressed: () {},
          child: const Text('Map'),
        ),
      ),
    ));

    final unfocusable = find.byWidgetPredicate(
        (widget) => widget is ExcludeFocus && widget.excluding);
    expect(
      find.descendant(
          of: unfocusable, matching: find.byType(PointerInterceptor)),
      findsOneWidget,
    );
    expect(find.descendant(of: unfocusable, matching: find.text('Map')),
        findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(node.hasPrimaryFocus, isTrue);
  });
}
