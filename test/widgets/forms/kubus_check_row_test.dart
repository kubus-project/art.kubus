import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the whole check row toggles and speaks one checked state',
      (tester) async {
    var checked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: KubusCheckRow(
              label: 'Receive new posts',
              title: const Text('Receive new posts'),
              subtitle: const Text('From this group'),
              value: checked,
              onChanged: (value) => setState(() => checked = value),
            ),
          ),
        ),
      ),
    );

    final control = find.byType(KubusPressable);
    final before = tester.getSemantics(control);
    expect(before.label, 'Receive new posts');
    expect(before, isSemantics(hasCheckedState: true, isChecked: false));
    expect(tester.getSize(find.byType(KubusCheckRow)).height,
        greaterThanOrEqualTo(44));

    await tester.tap(find.text('From this group'));
    await tester.pump();
    final after = tester.getSemantics(control);
    expect(checked, isTrue);
    expect(after, isSemantics(hasCheckedState: true, isChecked: true));
    expect(after.label, 'Receive new posts');
  });
}
