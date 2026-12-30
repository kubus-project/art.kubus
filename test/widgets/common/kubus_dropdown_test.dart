import 'dart:io';

import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const items = [
    DropdownMenuItem(value: 'a', child: Text('First')),
    DropdownMenuItem(value: 'b', child: Text('Second')),
    DropdownMenuItem<String>(value: null, child: Text('None')),
  ];

  Future<void> show(WidgetTester tester, Widget child) =>
      tester.pumpWidget(MaterialApp(
        theme: ThemeProvider().lightTheme,
        home: Scaffold(
          body: Center(child: SizedBox(width: 240, child: child)),
        ),
      ));

  testWidgets('the open list is the family menu: ink frame and no shadow',
      (tester) async {
    await show(tester,
        KubusDropdown<String>(items: items, value: 'b', onChanged: (_) {}));
    expect(tester.getSize(find.byType(KubusDropdown<String>)),
        const Size(240, 48));
    // Keyboard focus must not cover the words.
    expect(
        tester
            .widget<InkWell>(find.descendant(
                of: find.byType(KubusDropdown<String>),
                matching: find.byType(InkWell)))
            .focusColor!
            .a,
        lessThan(0.3));
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();

    final sheets = tester
        .widgetList<Material>(find.ancestor(
            of: find.text('First'), matching: find.byType(Material)))
        .toList();
    expect(sheets.map((sheet) => sheet.elevation), everyElement(0));
    final frame = sheets
        .map((sheet) => sheet.shape)
        .whereType<RoundedRectangleBorder>()
        .single;
    expect(frame.side.width, 2);
    expect(frame.side.color, KubusFamilyColors.light.ink);
    expect(frame.borderRadius, BorderRadius.zero);
    // As wide as the control it belongs to.
    expect(
        tester
            .getSize(find.ancestor(
                of: find.text('First'),
                matching: find.byWidgetPredicate(
                    (w) => w is PopupMenuItem<int> && w.value == 0)))
            .width,
        240);
  });

  testWidgets('a choice is handed on, none too; leaving the list is no choice',
      (tester) async {
    final chosen = <String?>[];
    await show(tester,
        KubusDropdown<String>(items: items, value: 'a', onChanged: chosen.add));

    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(chosen, isEmpty);

    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second').last);
    await tester.pumpAndSettle();
    expect(chosen, ['b']);

    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('None').last);
    await tester.pumpAndSettle();
    expect(chosen, ['b', null]);
  });

  testWidgets('the keyboard opens it, and switched off it stays closed',
      (tester) async {
    await show(tester,
        KubusDropdown<String>(items: items, value: 'a', onChanged: (_) {}));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);

    await show(
        tester,
        const KubusDropdown<String>(
            key: Key('off'), items: items, value: 'a', onChanged: null));
    await tester.pumpAndSettle();
    await tester.tap(find.text('First').first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<int>), findsNothing);
  });

  testWidgets(
      'as a form field it shows its hint and runs the form\u2019s check',
      (tester) async {
    final form = GlobalKey<FormState>();
    String? picked;
    await show(
        tester,
        Form(
          key: form,
          child: KubusDropdownField<String>(
            items: items.take(2).toList(),
            hint: const Text('Choose'),
            decoration: const InputDecoration(),
            validator: (value) => value == null ? 'Needed' : null,
            onChanged: (value) => picked = value,
          ),
        ));
    expect(find.text('Choose'), findsOneWidget);
    expect(form.currentState!.validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Needed'), findsOneWidget);

    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(picked, 'b');
    expect(find.text('Second'), findsOneWidget);
    expect(form.currentState!.validate(), isTrue);
  });

  testWidgets('a field follows a choice that changed behind it',
      (tester) async {
    Widget field(String value, List<DropdownMenuItem<String>> of) =>
        KubusDropdownField<String>(
          key: const Key('acting-for'),
          items: of,
          initialValue: value,
          decoration: const InputDecoration(),
          onChanged: (_) {},
        );
    await show(tester, field('b', items.take(2).toList()));
    expect(find.text('Second'), findsOneWidget);
    // The second is taken away: the page now acts for the first.
    await show(tester, field('a', items.take(1).toList()));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsOneWidget);
  });

  test('no page opens Material\u2019s own drop-down', () {
    final own =
        RegExp(r'\b(DropdownButton|DropdownButtonFormField|DropdownMenu)'
            r'(<[^>]*>)?\(');
    final found = [
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) =>
              file.path.endsWith('.dart') &&
              !file.path.endsWith('api_keys.dart')))
        if (own.hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(found, isEmpty);
  });
}
