import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rasterises the rectangles and polygons of the design's path data.
bool _inside(String path, double px, double py) {
  var x = 0.0, y = 0.0, winding = 0;
  var start = Offset.zero;
  void to(double nx, double ny) {
    if (nx == x && x > px && (y < py) != (ny < py)) winding += ny > y ? 1 : -1;
    x = nx;
    y = ny;
  }

  for (final match in RegExp('([MhvHVz])([^MhvHVz]*)').allMatches(path)) {
    final n = match[2]!
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map(double.parse)
        .toList();
    switch (match[1]) {
      case 'M':
        x = n[0];
        y = n[1];
        start = Offset(x, y);
      case 'h':
        to(x + n[0], y);
      case 'H':
        to(n[0], y);
      case 'v':
        to(x, y + n[0]);
      case 'V':
        to(x, n[0]);
      case 'z':
        to(x, start.dy);
        to(start.dx, start.dy);
    }
  }
  return winding != 0;
}

void main() {
  final paths = (jsonDecode(
    File('tool/family/kubus_glyph_paths.json').readAsStringSync(),
  ) as Map<String, dynamic>)
      .cast<String, String>();

  test('the app carries the whole approved set and nothing else', () {
    expect(paths, hasLength(109));
    expect(paths, contains('invite'));
    expect(KubusGlyph.values.map((glyph) => glyph.name), paths.keys);
  });

  test('arrows rotate the approved back drawing clockwise', () {
    for (final (turns, direction) in const [
      AxisDirection.left,
      AxisDirection.up,
      AxisDirection.right,
      AxisDirection.down,
    ].indexed) {
      final arrow = KubusIcon.arrow(direction);
      expect(arrow.glyph, KubusGlyph.back);
      expect(arrow.quarterTurns, turns);
    }
  });

  test('every drawing matches the design square by square', () {
    for (final glyph in KubusGlyph.values) {
      expect(glyph.cells, 12, reason: glyph.name);
      for (var row = 0; row < 24; row++) {
        for (var column = 0; column < 24; column++) {
          expect(
            glyph.isSquare(
              column * glyph.cells ~/ 24,
              row * glyph.cells ~/ 24,
            ),
            _inside(paths[glyph.name]!, column + 0.5, row + 0.5),
            reason: '${glyph.name} at $column,$row',
          );
        }
      }
    }
  });

  for (final (size, ratio) in <(double, double)>[
    (16, 1),
    (20, 1),
    (24, 1),
    (24, 2.625),
    (40, 1.5),
  ]) {
    testWidgets('paints no half pixels at $size px on a $ratio screen',
        (tester) async {
      tester.view.devicePixelRatio = ratio;
      tester.view.physicalSize = const Size(400, 400);
      addTearDown(tester.view.reset);
      const color = Color(0xFF11181B);
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: KubusIcon(KubusGlyph.community, size: size, color: color),
            ),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final alphas = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: ratio);
        final data = await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
        image.dispose();
        return <int>{
          for (var i = 3; i < data!.lengthInBytes; i += 4) data.getUint8(i),
        };
      });
      expect(alphas, <int>{0, 255});
    });
  }

  for (final (size, ratio) in <(double, double)>[
    (16, 1),
    (20, 1),
    (24, 1),
    (24, 2.625),
  ]) {
    test('every drawing stands in the middle at $size px on a $ratio screen',
        () async {
      final side = (size * ratio).ceil();
      for (final glyph in KubusGlyph.values) {
        final recorder = ui.PictureRecorder();
        KubusGlyphPainter(
          glyph: glyph,
          color: const Color(0xFF11181B),
          pixelRatio: ratio,
        ).paint(Canvas(recorder)..scale(ratio), Size.square(size));
        final picture = recorder.endRecording();
        final image = await picture.toImage(side, side);
        final data =
            await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
        image.dispose();
        picture.dispose();
        var left = side, top = side, right = 0, bottom = 0;
        for (var y = 0; y < side; y++) {
          for (var x = 0; x < side; x++) {
            if (data!.getUint8((y * side + x) * 4 + 3) == 0) continue;
            if (x < left) left = x;
            if (x + 1 > right) right = x + 1;
            if (y < top) top = y;
            if (y + 1 > bottom) bottom = y + 1;
          }
        }
        final middle = size * ratio / 2;
        expect((left + right) / 2, closeTo(middle, 0.5), reason: glyph.name);
        expect((top + bottom) / 2, closeTo(middle, 0.5), reason: glyph.name);
      }
    });
  }

  testWidgets('a text field leaves its leading icon at its own size',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Material(
        child: TextField(
          decoration: InputDecoration(
            prefixIcon: KubusIcon(KubusGlyph.mention, size: 20),
            prefixIconConstraints: BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ),
      ),
    ));
    final drawing = find.descendant(
        of: find.byType(KubusIcon), matching: find.byType(CustomPaint));
    expect(tester.getSize(drawing), const Size.square(20));
    expect(tester.getCenter(drawing), tester.getCenter(find.byType(KubusIcon)));
  });

  testWidgets('a chevron turned three quarters points to the right',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 400);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: key,
            child: const KubusIcon(
              KubusGlyph.chevron,
              quarterTurns: 3,
              color: Color(0xFF11181B),
            ),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final rows = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      return <String>[
        for (var y = 1; y < 24; y += 2)
          <String>[
            for (var x = 1; x < 24; x += 2)
              data!.getUint8((y * 24 + x) * 4 + 3) == 255 ? '#' : '.',
          ].join(),
      ];
    });
    expect(rows, <String>[
      '............',
      '...#........',
      '...##.......',
      '....##......',
      '.....##.....',
      '......##....',
      '......##....',
      '.....##.....',
      '....##......',
      '...##.......',
      '...#........',
      '............',
    ]);
  });

  for (final brightness in Brightness.values) {
    testWidgets('is ink on its own, ${brightness.name}', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const Scaffold(body: KubusIcon(KubusGlyph.bell)),
        ),
      );
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(KubusIcon),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(
        (paint.painter! as KubusGlyphPainter).color,
        (brightness == Brightness.dark
                ? KubusFamilyColors.dark
                : KubusFamilyColors.light)
            .ink,
      );
    });
  }

  testWidgets('follows the icon theme and is silent without a label',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: IconTheme(
          data: IconThemeData(color: Color(0xFFED1C24), size: 32),
          child: Row(
            children: <Widget>[
              KubusIcon(KubusGlyph.bell),
              KubusIcon(KubusGlyph.ar, semanticLabel: 'AR ready'),
            ],
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(KubusIcon).first), const Size(32, 32));
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(KubusIcon).first,
        matching: find.byType(CustomPaint),
      ),
    );
    expect(
      (paint.painter! as KubusGlyphPainter).color,
      const Color(0xFFED1C24),
    );
    expect(find.bySemanticsLabel('AR ready'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('.+')), findsOneWidget);
    semantics.dispose();
  });
}
