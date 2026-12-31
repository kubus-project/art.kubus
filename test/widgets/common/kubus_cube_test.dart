import 'dart:math' as math;

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_title_ramp.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size page = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = page;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(21),
            child: child,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

KubusCubePainter _faces(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<KubusCubePainter>()
    .first;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  KubusCubeItem place(String label, {VoidCallback? onPressed}) =>
      KubusCubeItem.place(
        label: label,
        glyph: KubusGlyph.institution,
        onPressed: onPressed ?? () {},
      );

  testWidgets('is one column wide with the boards\' block height',
      (tester) async {
    // gen4.py: CUBE_BLOCK = 2 * COL / 1.7321 + 8 + 18.
    for (final (column, block) in const [(77.25, 115.2), (94.08, 134.6)]) {
      await _pump(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: KubusCube(item: place('Studio'), width: column),
        ),
      );
      final size = tester.getSize(find.byType(KubusCube));
      expect(size.width, column);
      expect(size.height, closeTo(block, 0.1));
    }
  });

  testWidgets('the icon keeps clear of the edges of its face at every width',
      (tester) async {
    for (final (width, icon) in const [
      (94.08, 24.0),
      (77.25, 24.0),
      (44.0, 17.6)
    ]) {
      await _pump(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: KubusCube(item: place('Hub'), width: width),
        ),
      );
      final size = tester
          .renderObject<RenderBox>(find.byWidgetPredicate(
              (w) => w is CustomPaint && w.painter is KubusGlyphPainter))
          .size;
      expect(size.width, closeTo(icon, .01));
      // A face is half as wide as its cube.
      expect(width / 2 - size.width, greaterThan(4), reason: '$width');
    }
  });

  testWidgets('the icon stands on the dark face that looks along the slope',
      (tester) async {
    const colors = KubusFamilyColors.light;
    for (final slant in KubusSlant.values) {
      await _pump(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: KubusCube(item: place('Hub'), width: 77.25, slant: slant),
        ),
      );
      final rising = slant == KubusSlant.rising;
      final faces = _faces(tester);
      expect(faces.top, colors.offset);
      expect(rising ? faces.right : faces.left, colors.ink);
      expect(rising ? faces.left : faces.right, colors.secondary);

      final icon = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is KubusGlyphPainter,
      );
      final painter =
          tester.widget<CustomPaint>(icon).painter! as KubusGlyphPainter;
      expect(painter.color, colors.ground);
      // Measured on the painted face: the middle of a quarter of the cube.
      final box = tester.renderObject<RenderBox>(icon);
      final cube = tester.getTopLeft(find.byType(KubusCube));
      final middle = box.localToGlobal(box.size.center(Offset.zero)) - cube;
      expect(middle.dx, closeTo(77.25 * (rising ? 0.75 : 0.25), 0.1));
      expect(middle.dy, closeTo(KubusCube.edgeFor(77.25) * 1.25, 0.1));
      // And its top edge follows the slope.
      final along = box.localToGlobal(const Offset(24, 0)) -
          box.localToGlobal(Offset.zero);
      expect(
        along.dy / along.dx,
        closeTo((rising ? -1 : 1) * math.tan(math.pi / 6), 1e-6),
      );
    }
  });

  testWidgets('a person has a photo face, an action only dashed edges',
      (tester) async {
    const photo = ColoredBox(key: ValueKey('photo'), color: Colors.teal);
    await _pump(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: KubusCube(
          width: 77.25,
          slant: KubusSlant.rising,
          item: KubusCubeItem.person(
            label: 'Sample',
            photo: photo,
            onPressed: () {},
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(const ValueKey('photo'))),
        Size(77.25 / 2, KubusCube.edgeFor(77.25)));
    expect(_faces(tester).left, KubusFamilyColors.light.photo);
    expect(_faces(tester).right, KubusFamilyColors.light.photoAlt);

    await _pump(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: KubusCube(
          width: 77.25,
          item: KubusCubeItem.action(
            label: 'Find more',
            glyph: KubusGlyph.add,
            onPressed: () {},
          ),
        ),
      ),
      brightness: Brightness.dark,
    );
    final open = _faces(tester);
    expect((open.top, open.left, open.right), (null, null, null));
    expect(open.openEdge, KubusFamilyColors.dark.secondary);
  });

  for (final slant in KubusSlant.values) {
    testWidgets('a ${slant.name} stair steps along the slope', (tester) async {
      final items = [
        for (final l in ['A', 'B', 'C', 'D']) place(l)
      ];
      await _pump(tester, KubusCubeStair(items: items, slant: slant));
      final boxes = [
        for (var i = 0; i < 4; i++) tester.getRect(find.byType(KubusCube).at(i))
      ];
      for (var i = 1; i < 4; i++) {
        final step = boxes[i].topLeft - boxes[i - 1].topLeft;
        expect(step.dx, closeTo(90.25, 0.01));
        expect(
          step.dy / step.dx,
          closeTo(
            (slant == KubusSlant.rising ? -1 : 1) * math.tan(math.pi / 6),
            1e-6,
          ),
        );
      }
      expect(
        tester.getRect(find.byType(KubusCubeStair)).bottom,
        closeTo(boxes.map((b) => b.bottom).reduce(math.max), 0.01),
      );
    });
  }

  testWidgets('five cubes still fit a 320 px screen', (tester) async {
    await _pump(
      tester,
      KubusCubeStair(
        slant: KubusSlant.rising,
        items: [
          for (final l in ['A', 'B', 'C', 'D', 'E']) place(l)
        ],
      ),
      page: const Size(320, 640),
    );
    expect(tester.getRect(find.byType(KubusCube).last).right,
        lessThanOrEqualTo(299.01));
  });

  // R58 point 8: a label that cannot follow the reader's size under its cube
  // leaves the stair, which keeps its place.
  testWidgets('labels grow with the reader\'s text and never cut a word',
      (tester) async {
    const labels = ['Studio', 'Institucija', 'Vozlišče', 'Shranjeno'];
    var taps = 0;
    final rects = <double, List<Rect>>{};
    for (final scale in const <double>[1, 2]) {
      await _pump(
        tester,
        KubusCubeStair(
          slant: KubusSlant.falling,
          items: [for (final l in labels) place(l, onPressed: () => taps++)],
        ),
        page: const Size(320, 900),
        textScale: scale,
      );
      rects[scale] = [
        for (var i = 0; i < 4; i++)
          tester.getTopLeft(find.byType(KubusCube).at(i)) &
              Size(tester.getSize(find.byType(KubusCube).at(i)).width, 0),
      ];
      for (final label in labels) {
        final inCube = find.ancestor(
          of: find.text(label),
          matching: find.byType(KubusCube),
        );
        if (scale == 1) {
          expect(inCube, findsOneWidget);
          continue;
        }
        expect(inCube, findsNothing);
        final row = find.byKey(ValueKey<String>('cube-link:$label'));
        expect(tester.getSize(row).height, greaterThanOrEqualTo(44));
        expect(
          tester.getRect(row).top,
          greaterThan(tester.getRect(find.byType(KubusCube).last).bottom),
        );
        expect(tester.getSize(find.text(label)).height,
            greaterThanOrEqualTo(36 - 0.01));
        await tester.tap(row);
      }
    }
    expect(rects[2], rects[1]);
    expect(taps, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('works by tap, keyboard and screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    var pressed = 0;
    await _pump(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: KubusCube(
          width: 77.25,
          item: KubusCubeItem.place(
            label: 'Events',
            semanticLabel: 'Events, new',
            glyph: KubusGlyph.event,
            isNew: true,
            onPressed: () => pressed++,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(KubusCube));
    expect(pressed, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(KubusCube),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.foregroundPainter != null,
        ),
      ),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(pressed, 3);

    final node = tester.getSemantics(find.bySemanticsLabel('Events, new'));
    expect(
      node,
      isSemantics(
        label: 'Events, new',
        isButton: true,
        isEnabled: true,
        hasEnabledState: true,
        hasTapAction: true,
      ),
    );
    expect(find.bySemanticsLabel(RegExp('Events')), findsOneWidget);
    semantics.dispose();
  });
}
