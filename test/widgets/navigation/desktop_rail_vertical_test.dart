import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/desktop_rail_harness.dart';
import '../../support/qa_font_loader.dart';

Finder _cell(KubusPlace place) => find.byKey(Key('island_${place.name}'));

// The painter leaves some grid rows and columns empty. Bound only filled
// squares, including its device pixel rounding and all ancestor transforms.
Rect _ink(WidgetTester tester, KubusPlace place) {
  final paint = tester.renderObject<RenderCustomPaint>(find.descendant(
    of: _cell(place),
    matching: find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is KubusGlyphPainter,
    ),
  ));
  final painter = paint.painter! as KubusGlyphPainter;
  final glyph = painter.glyph;
  expect(glyph, place.glyph);
  Rect? bounds;
  for (var y = 0; y < glyph.cells; y++) {
    for (var x = 0; x < glyph.cells; x++) {
      if (!glyph.isSquare(x, y)) continue;
      final square = Rect.fromLTRB(
        painter.edge(x, paint.size.width),
        painter.edge(y, paint.size.height),
        painter.edge(x + 1, paint.size.width),
        painter.edge(y + 1, paint.size.height),
      );
      bounds = bounds?.expandToInclude(square) ?? square;
    }
  }
  return MatrixUtils.transformRect(paint.getTransformTo(null), bounds!);
}

bool _same(Rect a, Rect b) =>
    (a.left - b.left).abs() <= 0.01 &&
    (a.top - b.top).abs() <= 0.01 &&
    (a.right - b.right).abs() <= 0.01 &&
    (a.bottom - b.bottom).abs() <= 0.01;

Future<void> _switchPlaces(WidgetTester tester, Size size) async {
  final short = size.height == 280;
  final enabled = resolveKubusPlaces(signedIn: true);
  final places = [
    ...KubusPlace.main,
    if (!short) ...KubusPlace.beside.where(enabled.contains),
  ];
  final icons = {for (final p in places) p: _ink(tester, p)};
  final main = tester.getRect(railPlates.first);
  final failures = <String>{};
  void inspect(KubusPlace place) {
    expect(tester.takeException(), isNull, reason: place.name);
    final plate = tester.getRect(railPlates.first);
    final control = tester.getRect(find.descendant(
      of: find.byType(KubusUprightIslands),
      matching: find.byWidgetPredicate(
        (w) =>
            w.key == const Key('family_square') ||
            w.key == const Key('page_back'),
      ),
    ));
    if (control.top < 0 || control.bottom > plate.top) {
      failures.add('$place family or Back $control overlaps $plate');
    }
    if (!_same(main, plate)) failures.add('$place plate $plate vs $main');
    final last = tester.getRect(railPlates.last);
    if (last.bottom + 8 > size.height) {
      failures.add('$place block below window: $last');
    }
    for (final entry in icons.entries) {
      final current = _ink(tester, entry.key);
      if (!_same(entry.value, current)) {
        failures.add('$place ${entry.key.name} ink $current vs ${entry.value}');
      }
    }
    final island = tester.widget<KubusIsland>(railPlates.first);
    final selected = island.entries.singleWhere((e) => e.selected);
    if (KubusPlace.main.contains(place)) expect(selected.place, place);
    final text =
        find.descendant(of: railPlates.first, matching: find.byType(Text));
    if (short) {
      expect(railPlates, findsOneWidget);
      expect(text, findsNothing);
      return;
    }
    expect(railPlates, findsNWidgets(2));
    expect(tester.widget<Text>(text).data, selected.label);
    final paragraph = tester.renderObject<RenderParagraph>(text);
    final name = MatrixUtils.transformRect(
        paragraph.getTransformTo(null), Offset.zero & paragraph.size);
    final slot = Rect.fromLTRB(
        plate.left + 4,
        tester.getBottomLeft(_cell(KubusPlace.profile)).dy,
        plate.right - 4,
        plate.bottom - 4);
    if (name.left < slot.left ||
        name.right > slot.right ||
        name.top < slot.top + 13 ||
        name.bottom > slot.bottom - 13 ||
        (name.center - slot.center).distance > 0.01 ||
        paragraph.didExceedMaxLines) {
      failures.add('$place name $name outside centred slot $slot');
    }
  }

  inspect(KubusPlace.map);
  for (final place in [...places.skip(1), KubusPlace.map, KubusPlace.home]) {
    railScope(tester).openPlace!(place);
    // Keep the AR selection but don't start a camera in a widget test.
    if (place == KubusPlace.ar) {
      railScope(tester).pushScreen(const SizedBox.expand());
    }
    await tester.pump();
    inspect(place);
    await tester.pump(const Duration(milliseconds: 500));
    inspect(place);
  }
  expect(failures, isEmpty);
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  for (final size in const [
    Size(1440, 900),
    Size(1920, 1080),
    Size(2400, 1300),
    Size(1024, 280),
    Size(900, 280)
  ]) {
    for (final language in ['en', 'sl']) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        testWidgets(
            'fixed rail ink and name slot $size $language ${brightness.name}',
            (tester) async {
          await withRail(tester,
              size: size,
              locale: Locale(language),
              brightness: brightness,
              reducedMotion: brightness == Brightness.light,
              run: () => _switchPlaces(tester, size));
        });
      }
    }
  }
}
