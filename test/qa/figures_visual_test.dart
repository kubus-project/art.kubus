import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/analytics/figures_support.dart';
import '../support/qa_font_loader.dart';

Future<void> _write(WidgetTester tester, Directory out, String name) async {
  final layer =
      tester.binding.rootElement!.renderObject!.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer
        .toImage(tester.binding.rootElement!.renderObject!.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('${out.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  final root = Platform.environment['KUBUS_FIGURES_FRAMES'];
  if (root == null || root.isEmpty) {
    test('figures frames are opt-in', () {},
        skip: 'Set KUBUS_FIGURES_FRAMES to write the frames.');
    return;
  }
  final out = Directory(root);

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    out.createSync(recursive: true);
  });

  for (final size in const <Size>[Size(390, 844), Size(1440, 900)]) {
    final w = size.width.toInt();
    for (final (name, on, filled, offline) in const [
      ('data', true, true, false),
      ('off', false, true, false),
      ('failed', true, true, true),
      ('empty', true, false, false),
    ]) {
      for (final brightness in Brightness.values) {
        if (brightness == Brightness.dark && name != 'data') continue;
        testWidgets('$name $w ${brightness.name}', (tester) async {
          final api = FiguresApi(filled: filled)..offline = offline;
          await pumpFigures(
            tester,
            api: api,
            on: on,
            size: size,
            brightness: brightness,
          );
          await settleFigures(tester);
          await _write(tester, out, '$name-$w-${brightness.name}');
          if (name == 'data' && brightness == Brightness.light) {
            // The rest of the page, further down.
            await tester.drag(find.byType(CustomScrollView).first,
                Offset(0, -size.height * 0.85));
            await tester.pump(const Duration(seconds: 1));
            await _write(tester, out, 'data-$w-light-below');
            await tester.drag(
                find.byType(CustomScrollView).first, const Offset(0, 4000));
            await tester.pump(const Duration(seconds: 1));
            final l10n = figuresWords(tester);
            await tester.ensureVisible(find.text(l10n.analyticsAllFigures));
            await tester.pump(const Duration(milliseconds: 300));
            await tester.tap(find.text(l10n.analyticsAllFigures));
            await tester.pumpAndSettle(const Duration(milliseconds: 100));
            await _write(tester, out, 'sheet-$w-light');
          }
        });
      }
    }
  }

  testWidgets('a year in Slovene at 390, and under a page head',
      (tester) async {
    final api = FiguresApi(filled: true);
    await pumpFigures(tester,
        api: api, size: const Size(390, 844), locale: const Locale('sl'));
    await _write(tester, out, 'sl-390-light');
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('analytics-period-1y')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey<String>('analytics-period-1y')));
    await settleFigures(tester);
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -200));
    await tester.pump(const Duration(seconds: 1));
    await _write(tester, out, 'sl-390-light-year');
  });
}
