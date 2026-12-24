import 'dart:math' as math;

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.x contrast ratio between two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const _panelKey = ValueKey('kubus_dialog_panel');

Color _panel(WidgetTester tester) => tester
    .widget<Material>(find
        .descendant(of: find.byKey(_panelKey), matching: find.byType(Material))
        .first)
    .color!;

Future<void> _open(WidgetTester tester, ThemeData theme) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showKubusDialog<void>(
            context: context,
            builder: (ctx) => KubusAlertDialog(
              title: const Text('Title'),
              content: const Text('Body'),
              actions: [
                TextButton(onPressed: () {}, child: const Text('Cancel')),
                FilledButton(onPressed: () {}, child: const Text('Confirm')),
              ],
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Color _label(WidgetTester tester, String text) => tester
    .widget<RichText>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)))
    .text
    .style!
    .color!;

void main() {
  for (final brightness in Brightness.values) {
    final family = brightness == Brightness.dark
        ? KubusFamilyColors.dark
        : KubusFamilyColors.light;
    testWidgets(
        '${brightness.name}: solid family ground, one ink action, Cancel as '
        'plain text', (tester) async {
      await _open(tester, ThemeData(brightness: brightness));
      expect(_panel(tester), family.ground);
      expect(_panel(tester).a, 1.0);
      expect(find.byType(BackdropFilter), findsNothing);
      final fill = tester
          .widget<Material>(find.descendant(
              of: find.byType(FilledButton), matching: find.byType(Material)))
          .color!;
      expect(fill, family.ink);
      expect(_label(tester, 'Confirm'), family.ground);
      expect(_label(tester, 'Cancel'), family.ink);
      expect(_contrast(fill, _label(tester, 'Confirm')),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(_panel(tester), _label(tester, 'Cancel')),
          greaterThanOrEqualTo(4.5));
    });
  }
}
