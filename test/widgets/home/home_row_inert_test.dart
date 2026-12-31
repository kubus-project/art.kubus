import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, HomeEntry entry) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HomeRow(entry, trailingControl: Text(entry.trailing ?? '')),
        ),
      ));

  testWidgets('a row that only says something is read as words, not a button',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var presses = 0;
    await show(
      tester,
      HomeEntry('This device can sign', () => presses++,
          id: 'sign', trailing: 'Yes', inert: true),
    );
    final node = tester.getSemantics(
      find.byKey(const ValueKey<String>('entry:sign')),
    );
    expect(node.label, 'This device can sign, Yes');
    expect(node.flagsCollection.isButton, isFalse);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    expect(find.byType(KubusPressable), findsNothing);
    await tester.tap(find.text('Yes'), warnIfMissed: false);
    expect(presses, 0);

    await show(
      tester,
      HomeEntry('Backup copy', () => presses++, id: 'backup', trailing: 'None'),
    );
    final backup = tester.getSemantics(
      find.byKey(const ValueKey<String>('entry:backup')),
    );
    expect(backup.flagsCollection.isButton, isTrue);
    await tester.tap(find.text('None'));
    expect(presses, 1);
    semantics.dispose();
  });
}
