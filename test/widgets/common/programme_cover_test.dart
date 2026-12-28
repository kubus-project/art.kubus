import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/programme_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a phone photograph keeps its proportions and credit gap',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 390,
          child: ProgrammeCoverOpening(
            grid: KubusGrid.forWidth(390),
            knownAspectRatio: 16 / 9,
            photographBuilder: (_) => const AspectRatio(
              key: Key('cover-photo'),
              aspectRatio: 16 / 9,
              child: ColoredBox(color: Colors.black),
            ),
            drawing: const SizedBox.expand(),
            credit: const Text('Photo source', key: Key('cover-credit')),
          ),
        ),
      ),
    ));

    expect(tester.getSize(find.byKey(const Key('cover-photo'))).width, 390);
    expect(tester.getSize(find.byKey(const Key('cover-photo'))).height,
        closeTo(219.375, .01));
    expect(
      tester.getTopLeft(find.byKey(const Key('cover-credit'))).dy -
          tester.getBottomLeft(find.byKey(const Key('cover-photo'))).dy,
      13,
    );
  });

  testWidgets('a tall phone photograph is capped at 520 pixels',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 390,
          child: ProgrammeCoverOpening(
            grid: KubusGrid.forWidth(390),
            knownAspectRatio: 1 / 3,
            photographBuilder: (_) => const Center(
              child: SizedBox(
                key: Key('cover-photo'),
                width: 520 / 3,
                height: 520,
                child: ColoredBox(color: Colors.black),
              ),
            ),
            drawing: const SizedBox.expand(),
          ),
        ),
      ),
    ));

    expect(tester.getSize(find.byKey(const Key('cover-photo'))).height, 520);
    expect(tester.getSize(find.byKey(const Key('cover-photo'))).width,
        closeTo(173.33, .1));
  });

  testWidgets('the drawing clears the desktop rail and stays compact on phone',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 1440,
          child: ProgrammeCoverOpening(
            grid: KubusGrid.forWidth(1440),
            drawing: const ColoredBox(
              key: Key('cover-drawing'),
              color: Colors.black,
            ),
          ),
        ),
      ),
    ));

    expect(tester.getTopLeft(find.byKey(const Key('cover-drawing'))).dx,
        closeTo(155.08, .1));
    expect(tester.getTopLeft(find.byKey(const Key('cover-drawing'))).dy, 34);
    expect(tester.getSize(find.byKey(const Key('cover-drawing'))).width,
        closeTo(324.25, .1));
  });

  testWidgets('a pending photo keeps the 4:3 opening frame', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 390,
          child: ProgrammeCoverOpening(
            grid: KubusGrid.forWidth(390),
            photographBuilder: (_) => const SizedBox.expand(),
            drawing: const SizedBox.expand(),
          ),
        ),
      ),
    ));

    expect(tester.getSize(find.byType(ProgrammePhotoFrame)).height,
        closeTo(390 * 3 / 4, .01));
  });

  testWidgets('a failed photo with Retry keeps its opening frame',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 390,
          child: ProgrammeCoverOpening(
            grid: KubusGrid.forWidth(390),
            photographBuilder: (_) => Center(
              child: TextButton(
                key: const Key('cover-retry'),
                onPressed: () {},
                child: const Text('Retry'),
              ),
            ),
            drawing: const SizedBox.expand(),
          ),
        ),
      ),
    ));

    expect(find.byKey(const Key('cover-retry')), findsOneWidget);
    expect(tester.getSize(find.byType(ProgrammePhotoFrame)).height,
        closeTo(390 * 3 / 4, .01));
  });

  testWidgets('a 200 pixel photo scales up to the phone column',
      (tester) async {
    ValueChanged<Size>? reportImageSize;
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 390,
          child: ProgrammeCoverOpening(
            grid: KubusGrid.forWidth(390),
            photographBuilder: (report) {
              reportImageSize = report;
              return const SizedBox.expand(key: Key('small-photo'));
            },
            drawing: const SizedBox.expand(),
          ),
        ),
      ),
    ));

    reportImageSize!(const Size(200, 100));
    await tester.pump();
    expect(tester.getSize(find.byKey(const Key('small-photo'))),
        const Size(390, 195));
  });

  for (final (width, words, rail) in const <(double, EdgeInsets, bool)>[
    (390, EdgeInsets.symmetric(horizontal: 21), false),
    (1440, EdgeInsets.zero, true),
  ]) {
    testWidgets('$width: what takes the picture\'s place knows its edges',
        (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      EdgeInsets? photoWords;
      double? photoRail;
      EdgeInsets? drawnWords;
      double? drawnBeside;
      Widget cover({required bool photo}) => MaterialApp(
            home: SingleChildScrollView(
              child: ProgrammeCoverOpening(
                grid: KubusGrid.forWidth(width),
                knownAspectRatio: 1,
                pictureFrame: (picture,
                    {required words, required rail, required beside}) {
                  if (photo) {
                    photoWords = words;
                    photoRail = rail;
                    expect(beside, 0);
                  } else {
                    drawnWords = words;
                    expect(rail, 0);
                    drawnBeside = beside;
                  }
                  return KeyedSubtree(key: const Key('frame'), child: picture);
                },
                photographBuilder:
                    photo ? (_) => const ColoredBox(color: Colors.black) : null,
                drawing: const SizedBox.expand(key: Key('drawn')),
                drawingCaption:
                    photo ? null : const Text('none', key: Key('caption')),
                note: const SizedBox.shrink(key: Key('note')),
              ),
            ),
          );
      await tester.pumpWidget(cover(photo: true));
      expect(photoRail! > 0, rail);
      expect(photoWords!.left, rail ? greaterThanOrEqualTo(photoRail!) : 21);
      expect(photoWords!.right, greaterThan(0));
      // Lines under a drawing already stand in its column.
      await tester.pumpWidget(cover(photo: false));
      expect(drawnWords, words);
      final drawn = tester.getRect(find.byKey(const Key('drawn')));
      expect(drawnBeside, closeTo(width - drawn.right, .01));
      if (rail) {
        expect(tester.getTopLeft(find.byKey(const Key('caption'))).dx,
            closeTo(drawn.left, .01));
      }
      // An empty note leaves no room.
      expect(tester.getBottomLeft(find.byKey(const Key('note'))).dy,
          tester.getBottomLeft(find.byKey(const Key('caption'))).dy);
    });
  }

  for (final width in [900.0, 1440.0]) {
    testWidgets('a drawing in its own column knows only that column: $width',
        (tester) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final grid = KubusGrid.forWidth(width);
      final column =
          ProgrammeCoverGeometry.pictureColumnWidth(grid, drawn: true);
      double? room;
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: column,
              child: ProgrammeCoverOpening(
                grid: grid,
                pictureFrame: (picture,
                    {required words, required rail, required beside}) {
                  room = beside;
                  return picture;
                },
                drawing: const SizedBox.expand(key: Key('drawn')),
              ),
            ),
          ),
        ),
      );
      final drawn = tester.getRect(find.byKey(const Key('drawn')));
      expect(room, closeTo(column - drawn.right, .01));
    });
  }
}
