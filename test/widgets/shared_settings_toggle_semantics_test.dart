import 'package:art_kubus/widgets/common/settings_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A settings choice is one node for a screen reader: title, help and state.
void main() {
  testWidgets('a settings switch is announced with its title and subtitle',
      (tester) async {
    final handle = tester.ensureSemantics();
    var value = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SettingsCheck(
            title: 'Analytics',
            help: 'Help improve the app',
            value: value,
            onChanged: (next) => setState(() => value = next),
          ),
        ),
      ),
    ));

    final node = tester.getSemantics(find.byType(SettingsCheck));
    final data = node.getSemanticsData();
    expect(data.label, contains('Analytics'));
    expect(data.label, contains('Help improve the app'));
    expect(node, isSemantics(isToggled: true, hasToggledState: true));

    await tester.tap(find.byType(SettingsCheck));
    await tester.pumpAndSettle();
    expect(value, isFalse);
    expect(tester.getSemantics(find.byType(SettingsCheck)),
        isSemantics(isToggled: false, hasToggledState: true));
    handle.dispose();
  });

  testWidgets('an analytics page shows its sentence once below the heading',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Analytics'),
            SettingsCheck(
              title: 'Analytics',
              help: 'Help improve the app',
              showTitle: false,
              value: true,
              onChanged: null,
            ),
          ],
        ),
      ),
    ));

    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Help improve the app'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(SettingsCheck)).label,
      'Analytics, Help improve the app',
    );
    handle.dispose();
  });
}
