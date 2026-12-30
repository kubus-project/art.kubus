import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

/// Words of the approved boards: the square each is set in, and its width in
/// columns of squares with the stop and the empty column after it. N, P and l
/// were redrawn on 22 December 2026 (l is one wide); on 26 December the owner
/// settled the whole alphabet (N is four wide, f two).
const _phoneBoards = <(String, double, int)>[
  ('Group', 10, 22),
  ('Shows', 10, 24),
  ('Hub', 10, 14),
  ('Reach', 10, 22),
  ('Event', 10, 20),
  ('Wallet', 10, 23),
  ('Node', 10, 19),
  ('Pair', 10, 15),
  ('Works', 10, 24),
  ('Visit', 10, 17),
  ('Events', 10, 24),
  ('Follow', 10, 24),
  ('Marker', 8, 27),
  ('Artwork', 8, 31),
  ('Messages', 8, 36),
  ('Updates', 8, 29),
  ('Collection', 8, 35),
  ('Manage', 8, 28),
  ('Settings', 8, 30),
  ('Program', 8, 32),
  ('Replies', 8, 26),
];

const _desktopBoards = <(String, double, int)>[
  ('Near', 13, 18),
  ('Feed', 13, 18),
  ('You', 13, 13),
  ('Hub', 13, 14),
  ('Event', 13, 20),
  ('Node', 13, 19),
  ('Reach', 13, 22),
  ('Visit', 13, 17),
  ('Events', 10, 24),
  ('Follow', 10, 24),
  ('Works', 10, 24),
  ('Marker', 10, 27),
  ('Artwork', 10, 31),
  ('Settings', 10, 30),
  ('Updates', 10, 29),
  ('Studio', 10, 23),
  ('Messages', 8, 36),
  ('Collection', 8, 35),
];

const _block = ValueKey<String>('block');

Future<void> _pump(
  WidgetTester tester,
  Widget title, {
  Size page = const Size(390, 844),
  double? column,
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
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: column ?? page.width,
                child: Align(alignment: Alignment.topLeft, child: title),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

RenderKubusSquareTitle _render(WidgetTester tester) =>
    tester.allRenderObjects.whereType<RenderKubusSquareTitle>().toSet().single;

/// Colours and the first and last painted row of what stands under [key].
Future<({int top, int bottom, Set<int> colors})> _painted(
  WidgetTester tester,
  GlobalKey key,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    var top = image.height, bottom = -1;
    final colors = <int>{};
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final at = (y * image.width + x) * 4;
        final alpha = data.getUint8(at + 3);
        if (alpha > 128) {
          top = math.min(top, y);
          bottom = math.max(bottom, y);
        }
        if (alpha == 255) colors.add(0xFF000000 | data.getUint32(at) >> 8);
      }
    }
    image.dispose();
    return (top: top, bottom: bottom, colors: colors);
  }))!;
}

List<KubusCubeItem> _places(int count) => <KubusCubeItem>[
      for (var i = 0; i < count; i++)
        KubusCubeItem.place(
          label: 'Place $i',
          glyph: KubusGlyph.studio,
          onPressed: () {},
        ),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  group('size and slope match the approved boards', () {
    test('a narrow phone tries seven, six and then Sofia Sans', () {
      double? square(double width) =>
          KubusTitleRamp.squareFor(widthAt96: width, room: 278);
      expect(square(350), 8);
      expect(square(400), 7);
      expect(square(460), 6);
      expect(square(480), isNull);
    });

    for (final slant in KubusSlant.values) {
      for (final (word, square, columns) in _phoneBoards) {
        testWidgets('phone ${slant.name}: $word', (tester) async {
          await _pump(
            tester,
            KubusSquareTitle(title: word, slant: slant, gutter: 21),
          );
          final ramp = _render(tester).ramp!;
          expect(ramp.square, square);
          expect(ramp.width, closeTo(columns * square, 1));
          // The slope runs from the first square to the stop.
          expect(ramp.drop, closeTo((columns - 1) * square * 0.5774, 1));
        });
      }
    }
    for (final (word, square, columns) in _desktopBoards) {
      testWidgets('desktop: $word', (tester) async {
        await _pump(
          tester,
          KubusSquareTitle(title: word),
          page: const Size(1440, 900),
          column: KubusGrid.forWidth(1440).titleWidth,
        );
        final ramp = _render(tester).ramp!;
        expect(ramp.square, square);
        expect(ramp.width, closeTo(columns * square, 1));
        // The slope runs from the first square to the stop.
        expect(ramp.drop, closeTo((columns - 1) * square * 0.5774, 1));
      });
    }
    testWidgets('a long word in the reading column stays at 10 px',
        (tester) async {
      await _pump(
        tester,
        const KubusSquareTitle(title: 'Program'),
        page: const Size(1440, 900),
        column: 900,
      );
      expect(_render(tester).ramp!.square, 10);
    });
  });

  test('a rising and a falling word mirror each other', () {
    KubusTitleRamp ramp(KubusSlant slant) => KubusTitleRamp(
          word: 'Works',
          widthAt96: 239.6,
          square: 10,
          slant: slant,
        );
    final up = ramp(KubusSlant.rising), down = ramp(KubusSlant.falling);
    // "Works." on its board: translateY(132.8px).
    expect(up.drop, closeTo(132.6, 0.1));
    expect(down.topAt(0), 22);
    expect(up.topAt(up.end), closeTo(22, 1e-9));
    expect(down.bottomAt(down.end), closeTo(down.lowest, 1e-9));
    expect(up.bottomAt(0), closeTo(up.lowest, 1e-9));
    for (final x in const <double>[0, 60, 120, 230]) {
      expect(up.topAt(x), closeTo(down.topAt(down.end - x), 1e-9));
    }
    expect(
      (down.topAt(100) - down.topAt(0)) / 100,
      closeTo(math.tan(math.pi / 6), 1e-9),
    );
  });

  for (final slant in KubusSlant.values) {
    for (final word in const [
      'Works',
      'Pogovor',
      'Živjo',
      'Išči',
      'Life',
      'Prof',
      'Łódź',
      'Győr',
      'Årsta',
      'Ķekava',
      'Kędzierzyn',
      'Żary',
      'Ølgod',
      'Průhonice',
    ]) {
      testWidgets('the painted ${slant.name} $word stays where its ramp says',
          (tester) async {
        final key = GlobalKey();
        await _pump(
          tester,
          // Room above the title shows ink that leaves its box.
          RepaintBoundary(
            key: key,
            child: Padding(
              padding: const EdgeInsets.only(top: 50),
              child: KubusSquareTitle(title: word, slant: slant),
            ),
          ),
        );
        final render = _render(tester);
        final ramp = render.ramp!;
        final ink = await _painted(tester, key);
        final upper =
            render.wordTop + math.min(ramp.topAt(0), ramp.topAt(ramp.end));
        expect(ink.top - 50, greaterThanOrEqualTo(0));
        expect(ink.top - 50, greaterThanOrEqualTo(upper.floor() - 1));
        expect(
          ink.bottom - 50,
          lessThanOrEqualTo(render.wordTop + ramp.lowest),
        );
      });
    }
  }

  for (final (word, slant) in const [
    ('Near', KubusSlant.rising),
    ('Išči', KubusSlant.rising),
    ('Občina', KubusSlant.falling),
  ]) {
    testWidgets('opening a page, ${slant.name} $word starts at its ink',
        (tester) async {
      final key = GlobalKey();
      Future<double> above(bool startsAtInk) async {
        await _pump(
          tester,
          RepaintBoundary(
            key: key,
            child: Padding(
              padding: const EdgeInsets.only(top: 50),
              child: KubusSquareTitle(
                  title: word, slant: slant, startsAtInk: startsAtInk),
            ),
          ),
        );
        return (await _painted(tester, key)).top - 50;
      }

      final before = await above(false);
      final now = await above(true);
      expect(now, greaterThanOrEqualTo(-1), reason: 'nothing is cut off');
      // A small last letter is lower than a tall one.
      expect(now, lessThan(34));
      expect(now, lessThanOrEqualTo(before));
    });
  }

  testWidgets('a letter below the line gets 21 px more room', (tester) async {
    await _pump(tester, const KubusSquareTitle(title: 'Shows'));
    final plain = _render(tester);
    expect(plain.size.height, closeTo(plain.ramp!.drop + 97 + 34, 0.01));
    await _pump(tester, const KubusSquareTitle(title: 'Group'));
    final tail = _render(tester);
    expect(tail.size.height, closeTo(tail.ramp!.drop + 97 + 21 + 34, 0.01));
  });

  group('corners', () {
    for (final word in const ['Program', 'Dogodki', 'Talk', 'Pogovor']) {
      testWidgets('under the high start of falling $word', (tester) async {
        await _pump(
          tester,
          KubusSquareTitle(
            title: word,
            slant: KubusSlant.falling,
            gutter: 21,
            underHighEnd: const SizedBox(width: 90, height: 60, key: _block),
          ),
        );
        final render = _render(tester);
        final block = tester.getRect(find.byKey(_block));
        expect(block.left, 21);
        // The block's nearer edge is its right one.
        expect(
          block.top - (render.wordTop + render.ramp!.bottomAt(90)),
          closeTo(13, 0.01),
        );
      });

      testWidgets('over the low end of falling $word', (tester) async {
        await _pump(
          tester,
          KubusSquareTitle(
            title: word,
            slant: KubusSlant.falling,
            gutter: 21,
            overLowEnd: const SizedBox(width: 150, height: 120, key: _block),
          ),
        );
        final render = _render(tester);
        final block = tester.getRect(find.byKey(_block));
        expect(block.topRight, const Offset(369, 8));
        // x counts from the word, which starts on the gutter line.
        final x = block.left - 21;
        if (x < render.ramp!.width) {
          expect(
            render.wordTop + render.ramp!.topAt(x) - block.bottom,
            greaterThanOrEqualTo(13 - 0.01),
          );
        }
      });

      testWidgets('under the high end of rising $word', (tester) async {
        await _pump(
          tester,
          KubusSquareTitle(
            title: word,
            gutter: 21,
            underHighEnd: const SizedBox(height: 60, key: _block),
          ),
        );
        final render = _render(tester);
        final block = tester.getRect(find.byKey(_block));
        expect(block.left, 21 + 144);
        expect(block.right, 369);
        // The block's nearer edge is its left one.
        expect(
          block.top - (render.wordTop + render.ramp!.bottomAt(144)),
          closeTo(13, 0.01),
        );
      });
    }

    testWidgets('content starts 34 px under the lower of word and corner',
        (tester) async {
      await _pump(
        tester,
        const KubusSquareTitle(
          title: 'Hub',
          gutter: 21,
          underHighEnd: SizedBox(height: 200, key: _block),
        ),
      );
      expect(
        _render(tester).size.height,
        closeTo(tester.getRect(find.byKey(_block)).bottom + 34, 0.01),
      );
    });

    testWidgets('back and actions stand on the gutter line and can be pressed',
        (tester) async {
      var back = 0, search = 0;
      Widget page(String word) => KubusSquareTitle(
            title: word,
            gutter: 21,
            overLowEnd: IconButton(
              tooltip: 'Back',
              onPressed: () => back++,
              icon: const KubusIcon(KubusGlyph.back),
            ),
            besideHighEnd: IconButton(
              tooltip: 'Search',
              onPressed: () => search++,
              icon: const KubusIcon(KubusGlyph.search),
            ),
          );
      // The drawings of 48 px controls stand on the margin, level with the
      // word's line.
      for (final word in const [
        'Settings',
        'Collection',
        'Hub',
        'Nastavitve'
      ]) {
        await _pump(tester, page(word));
        final controls = find.byType(IconButton);
        expect(tester.getTopLeft(controls.first), const Offset(9, 0));
        expect(tester.getTopLeft(controls.last), const Offset(333, 0));
        expect(_render(tester).wordTop, 0, reason: word);
      }
      await tester.tapAt(const Offset(10, 24));
      await tester.tapAt(const Offset(380, 24));
      expect((back, search), (1, 1));

      // A wider word moves down instead of running into the control.
      await _pump(tester, page('Notifications'));
      final render = _render(tester);
      expect(render.ramp!.square, 7);
      expect(render.wordTop, greaterThan(0));
      expect(
        render.wordTop + render.ramp!.topAt(render.ramp!.end),
        greaterThanOrEqualTo(48 - 12 + 13 - 0.01),
      );
    });

    testWidgets('data beside a word is centred on its ink', (tester) async {
      await _pump(
        tester,
        const KubusSquareTitle(
          title: 'You',
          gutter: 21,
          beside: SizedBox(width: 120, height: 132, key: _block),
        ),
      );
      final render = _render(tester);
      final box = tester.getRect(find.byKey(_block));
      expect(box.right, 369);
      expect(
        box.center.dy,
        closeTo(render.wordTop + render.ramp!.inkMiddle, 0.01),
      );
    });
  });

  group('cube stair', () {
    testWidgets('above a falling word every cube keeps 21 px', (tester) async {
      await _pump(
        tester,
        KubusSquareTitle(
          title: 'Events',
          slant: KubusSlant.falling,
          gutter: 21,
          stair: _places(4),
        ),
      );
      final render = _render(tester);
      for (var i = 0; i < 4; i++) {
        final cube = tester.getRect(find.byType(KubusCube).at(i));
        expect(cube.left, closeTo(21 + i * 90.25, 0.01));
        expect(cube.top, closeTo(i * 90.25 * math.tan(math.pi / 6), 0.01));
        final word = render.wordTop + render.ramp!.topAt(cube.left - 21);
        // The fourth cube stands past the last letter, over the stop.
        expect(word - cube.bottom, greaterThan(i == 3 ? 5 : 20.99));
      }
    });

    testWidgets('under a rising word the upper corners keep 21 px',
        (tester) async {
      await _pump(
        tester,
        KubusSquareTitle(title: 'Follow', gutter: 21, stair: _places(4)),
      );
      final render = _render(tester);
      for (var i = 0; i < 4; i++) {
        final cube = tester.getRect(find.byType(KubusCube).at(i));
        // gen4.py: y = bot(x) - 1.3 for a 77.25 px cube.
        expect(
          cube.top - (render.wordTop + render.ramp!.bottomAt(cube.left - 21)),
          closeTo(-1.3, 0.05),
        );
      }
    });

    testWidgets('past a short rising word every cube keeps the same step',
        (tester) async {
      await _pump(
        tester,
        KubusSquareTitle(
          title: 'Help',
          gutter: 21,
          stair: _places(4),
          evenStair: true,
        ),
      );
      final tops = [
        for (var i = 0; i < 4; i++)
          tester.getRect(find.byType(KubusCube).at(i)).top,
      ];
      for (var i = 1; i < 4; i++) {
        expect(tops[i - 1] - tops[i],
            closeTo(90.25 * math.tan(math.pi / 6), 0.01));
      }
      expect(tops.last, greaterThanOrEqualTo(-0.01));
    });

    testWidgets('on desktop the stair climbs from 21 px under the word',
        (tester) async {
      await _pump(
        tester,
        KubusSquareTitle(title: 'Hub', stair: _places(3)),
        page: const Size(1440, 900),
        column: KubusGrid.forWidth(1440).titleWidth,
      );
      final render = _render(tester);
      final first = tester.getRect(find.byType(KubusCube).first);
      final second = tester.getRect(find.byType(KubusCube).at(1));
      expect(first.width, closeTo(94.08, 0.01));
      expect(
        first.top,
        closeTo(render.wordTop + render.ramp!.lowest + 21, 0.01),
      );
      expect(second.left - first.left, closeTo(115.08, 0.01));
      expect(first.top - second.top, closeTo(66.45, 0.02));
    });

    testWidgets('gives way to what stands under the high end', (tester) async {
      await _pump(
        tester,
        KubusSquareTitle(
          title: 'Hub',
          gutter: 21,
          underHighEnd: const SizedBox(height: 55, key: _block),
          stair: _places(4),
        ),
      );
      final block = tester.getRect(find.byKey(_block));
      for (var i = 0; i < 4; i++) {
        final cube = tester.getRect(find.byType(KubusCube).at(i));
        expect(cube.top, greaterThanOrEqualTo(block.bottom + 34 - 0.01));
      }
    });
  });

  group('narrow screens and large text', () {
    for (final width in const <double>[320, 360, 393, 412, 430]) {
      testWidgets('every word stays on a $width px screen', (tester) async {
        for (final word in const [
          'Collection',
          'Nastavitve',
          'Sporočila',
          'Dogodki',
          'Events',
        ]) {
          await _pump(
            tester,
            KubusSquareTitle(title: word, gutter: 21),
            page: Size(width, 700),
          );
          final ramp = _render(tester).ramp!;
          expect(ramp.square, greaterThanOrEqualTo(6), reason: word);
          // The ink: the span without its last empty column.
          expect(
            21 + ramp.width - ramp.square,
            lessThanOrEqualTo(width - 21 + 0.01),
            reason: word,
          );
        }
      });
    }

    testWidgets('squares keep their size when the reader enlarges text',
        (tester) async {
      await _pump(tester, const KubusSquareTitle(title: 'Settings'));
      final width = _render(tester).ramp!.width;
      await _pump(
        tester,
        const KubusSquareTitle(title: 'Settings'),
        textScale: 2,
      );
      expect(_render(tester).ramp!.width, width);
    });

    testWidgets('a title too long for squares is set in Sofia Sans',
        (tester) async {
      final semantics = tester.ensureSemantics();
      const long = 'Notifications and invitations from institutions';
      await _pump(
        tester,
        const KubusSquareTitle(
          title: long,
          gutter: 21,
          overLowEnd: SizedBox(width: 48, height: 48, key: ValueKey('back')),
          underHighEnd: SizedBox(height: 40, key: _block),
        ),
      );
      expect(_render(tester).ramp, isNull);
      final heading = tester.getRect(find.bySemanticsLabel(long));
      expect(
        heading.top,
        greaterThan(tester.getRect(find.byKey(const ValueKey('back'))).bottom),
      );
      expect(
        tester.getRect(find.byKey(_block)).top,
        greaterThan(heading.bottom),
      );
      semantics.dispose();
    });

    testWidgets('can be measured by a parent that asks first', (tester) async {
      await _pump(
        tester,
        const IntrinsicHeight(child: KubusSquareTitle(title: 'Works')),
      );
      expect(tester.takeException(), isNull);
      expect(
        _render(tester).size.height,
        closeTo(_render(tester).ramp!.lowest + 34, 0.01),
      );
    });
  });

  testWidgets('a screen reader hears one heading with the plain word',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      KubusSquareTitle(
        title: 'Nastavitve',
        gutter: 21,
        overLowEnd: IconButton(
          tooltip: 'Nazaj',
          onPressed: () {},
          icon: const KubusIcon(KubusGlyph.back),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Nastavitve')),
      isSemantics(
        label: 'Nastavitve',
        isHeader: true,
        isButton: false,
      ),
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Nastavitve'))
          .getSemanticsData()
          .headingLevel,
      1,
    );
    expect(find.bySemanticsLabel(RegExp('Nastavitve')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the stop is the app member square in both themes',
      (tester) async {
    for (final brightness in Brightness.values) {
      final key = GlobalKey();
      await _pump(
        tester,
        RepaintBoundary(key: key, child: const KubusSquareTitle(title: 'Map')),
        brightness: brightness,
      );
      final colors = brightness == Brightness.light
          ? KubusFamilyColors.light
          : KubusFamilyColors.dark;
      final ink = await _painted(tester, key);
      expect(ink.colors, contains(colors.appMember.toARGB32()));
      expect(ink.colors, contains(colors.ink.toARGB32()));
    }
  });
}
