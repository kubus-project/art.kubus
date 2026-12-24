import 'dart:math' as math;

import 'package:art_kubus/utils/kubus_color_roles.dart';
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

void main() {
  for (final entry in {
    'light': (ThemeData.light(), KubusColorRoles.light),
    'dark': (ThemeData.dark(), KubusColorRoles.dark),
  }.entries) {
    testWidgets(
        '${entry.key}: text, links and actions clear 4.5:1 on the dialog '
        'whatever is behind it', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final theme = entry.value.$1
          .copyWith(extensions: <ThemeExtension<dynamic>>[entry.value.$2]);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showKubusDialog<void>(
                context: context,
                builder: (ctx) => const KubusAlertDialog(
                  title: Text('Scan'),
                  content: Text('Body'),
                  actions: [Text('Confirm')],
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final panel = _panel(tester);
      expect(panel.a, 1.0);
      final link =
          Theme.of(tester.element(find.text('Body'))).colorScheme.primary;
      final action =
          Theme.of(tester.element(find.text('Confirm'))).colorScheme.primary;
      final body =
          DefaultTextStyle.of(tester.element(find.text('Body'))).style.color!;
      for (final colour in [link, action, body]) {
        expect(_contrast(panel, colour), greaterThanOrEqualTo(4.5),
            reason: '$colour on $panel');
      }
    });
  }
}
