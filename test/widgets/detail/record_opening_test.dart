import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_glyph.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/detail/first_view_column.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:art_kubus/widgets/map/map_record_drawing.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_image_http_fixture.dart';

void main() {
  test('record picture columns follow the profile opening at 1440', () {
    final geometry = RecordOpeningGeometry.desktop(
      width: 1440,
      aspectRatio: 16 / 9,
      artwork: false,
    );

    expect(geometry.pictureLeft, 0);
    expect(geometry.pictureWidth, closeTo(899, .01));
    expect(geometry.pictureRight, closeTo(899, .01));
    expect(geometry.squareLeft, closeTo(144, .01));
    expect(geometry.squareSize, closeTo(254, .01));
    expect(geometry.contentLeft, closeTo(419, .01));
    expect(geometry.personLeft, closeTo(920, .01));
  });

  test('artwork uses all three approved desktop picture widths', () {
    final wide = RecordOpeningGeometry.desktop(
      width: 1440,
      aspectRatio: 3 / 2,
      artwork: true,
    );
    final middle = RecordOpeningGeometry.desktop(
      width: 1440,
      aspectRatio: 1,
      artwork: true,
    );
    final tall = RecordOpeningGeometry.desktop(
      width: 1440,
      aspectRatio: 2 / 3,
      artwork: true,
    );

    expect(wide.pictureWidth, closeTo(899, .01));
    expect(middle.pictureWidth, closeTo(755, .01));
    expect(tall.pictureLeft, closeTo(419, .01));
    expect(tall.pictureWidth, closeTo(480, .01));
    expect(tall.pictureHeight, lessThanOrEqualTo(720));
    expect(wide.squareTop, closeTo(wide.pictureBottom, .01));
    expect(tall.squareTop + tall.squareSize, closeTo(tall.pictureBottom, .01));
  });

  test(
      'on a narrow window every picture ends at its column, clear of the square',
      () {
    for (final width in [761.0, 900.0, 1024.0, 1200.0, 1440.0]) {
      for (final ratio in [2 / 3, 1.0, 3 / 2]) {
        final g = RecordOpeningGeometry.desktop(
            width: width, aspectRatio: ratio, artwork: true);
        expect(g.personLeft, closeTo(g.pictureRight + 21, .01));
        expect(g.pictureRight, closeTo((width - 40) * 899 / 1400, .01));
        // Only an upright picture stands beside its square, and only where the
        // columns leave it larger than it is on a phone.
        if (ratio < .9 && width < 1024) {
          expect(g.pictureLeft, 0);
          expect(g.squareTop, closeTo(g.pictureBottom, .01));
        } else if (ratio < .9) {
          expect(g.pictureLeft, greaterThan(g.squareLeft + g.squareSize));
        } else {
          expect(g.squareTop, closeTo(g.pictureBottom, .01));
        }
      }
    }
  });

  testWidgets('artwork picture and hanging square use the three width bands',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(() async {
      fixture.registerImage(
        'wide.png',
        await fixture.imageBytes(width: 960, height: 640),
      );
      fixture.registerImage(
        'square.png',
        await fixture.imageBytes(width: 800, height: 800),
      );
      fixture.registerImage(
        'tall.png',
        await fixture.imageBytes(width: 600, height: 900),
      );
    });
    final oldImageClientProvider = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    addTearDown(
        () => debugNetworkImageHttpClientProvider = oldImageClientProvider);

    for (final (name, width, left) in <(String, double, double)>[
      ('wide.png', 899, 0),
      // R77.2: a near-square work stands from 144 to 899.
      ('square.png', 755, 144),
      ('tall.png', 480, 419),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: RecordOpening(
            picture: RecordOpeningPicture(
              url: 'https://example.test/$name',
              semanticLabel: 'Artwork photograph',
            ),
            square: const ColoredBox(color: Colors.white),
            squarePosition: RecordSquarePosition.hangingUnderPicture,
            artwork: true,
            artworkFallback: const MapRecordDrawing(
              type: ArtMarkerType.artwork,
              recordId: 'record-frame-artwork',
            ),
            kindLine: const Text('Artwork'),
            name: 'A framed work',
          ),
        ),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      final picture = tester.getRect(
        find.byKey(const ValueKey<String>('record-opening-picture')),
      );
      final square = tester.getRect(
        find.byKey(const ValueKey<String>('record-opening-square')),
      );
      expect(picture.left, closeTo(left, 1));
      expect(picture.width, closeTo(width, 1));
      expect(
        name == 'tall.png' ? square.bottom : square.top,
        closeTo(picture.bottom, 1),
      );
    }
    // Before the framework checks that painting variables are unset.
    debugNetworkImageHttpClientProvider = oldImageClientProvider;
  });

  test('phone keeps the 167.5 square at 390 and scales at 320', () {
    final phone = RecordOpeningGeometry.phone(
      width: 390,
      aspectRatio: 16 / 9,
      artwork: false,
    );
    final narrow = RecordOpeningGeometry.phone(
      width: 320,
      aspectRatio: 16 / 9,
      artwork: false,
    );

    expect(phone.pictureWidth, 390);
    expect(phone.squareLeft, 21);
    expect(phone.squareSize, closeTo(167.5, .01));
    expect(narrow.pictureWidth, 320);
    expect(narrow.squareLeft, 21);
    expect(narrow.squareSize, closeTo(132.5, .01));
  });

  testWidgets('a record opening without a photograph keeps its square content',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: RecordOpening(
          square: const Text('Date square'),
          squarePosition: RecordSquarePosition.overPicture,
          kindLine: const Text('Event'),
          name: 'A record with no photograph',
          actions: const <Widget>[],
        ),
      ),
    );

    expect(find.text('Date square'), findsOneWidget);
    expect(find.byKey(const ValueKey('record-opening-picture')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the date square paints the ground over a photograph in both themes',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(() async {
      fixture.registerImage(
        'record.png',
        await fixture.imageBytes(width: 960, height: 540),
      );
    });
    final oldImageClientProvider = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    addTearDown(
        () => debugNetworkImageHttpClientProvider = oldImageClientProvider);

    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      late Color expectedGround;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) {
              expectedGround = KubusFamilyColors.of(context).ground;
              return RecordOpening(
                picture: const RecordOpeningPicture(
                  url: 'https://example.test/record.png',
                  semanticLabel: 'Event photograph',
                ),
                square: const ColoredBox(color: Colors.pink),
                kindLine: const Text('Event'),
                name: 'A pictured event',
              );
            },
          ),
        ),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      final square = find.byKey(
        const ValueKey<String>('record-opening-square'),
      );
      final surface = tester.widget<ColoredBox>(
        find.descendant(of: square, matching: find.byType(ColoredBox)).first,
      );
      expect(surface.color, expectedGround);
      expect(surface.color, isNot(Colors.transparent));
      expect(tester.takeException(), isNull);
    }
    // Before the framework checks that painting variables are unset.
    debugNetworkImageHttpClientProvider = oldImageClientProvider;
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets(
        'a failed picture keeps the record credit, not its own, at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final record in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Material(
              child: SingleChildScrollView(
                child: RecordOpening(
                  key: ValueKey<bool>(record),
                  picture: RecordOpeningPicture(
                    url: 'https://example.test/missing-$record.png',
                    semanticLabel: 'Event photograph',
                  ),
                  square: const SizedBox.expand(),
                  kindLine: const Text('Event'),
                  name: 'An event',
                  pictureCaption: const Text('Official source'),
                  captionCreditsRecord: record,
                ),
              ),
            ),
          ),
        );
        for (var frame = 0; frame < 8; frame++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byKey(const ValueKey<String>('record-opening-picture')),
            findsNothing);
        expect(find.text('Official source'),
            record ? findsOneWidget : findsNothing);
        if (record && width < 760) {
          // Above the name, where it stands with the photograph too.
          expect(tester.getRect(find.text('Official source')).bottom,
              lessThanOrEqualTo(tester.getRect(find.text('Event')).top));
        }
      }
    });
  }

  testWidgets('in a low phone window the large square leaves room for the name',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => FirstHeightAtWidth.inBrowserForTesting = null);
    Widget opening(double? words) => MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: RecordOpening(
                square: const SizedBox.expand(),
                kindLine: const Text('Event'),
                name: 'A walk',
                phoneTextBesideSquare:
                    words == null ? null : SizedBox(height: words),
                actions: const [SizedBox(key: ValueKey('actions'), height: 55)],
              ),
            ),
          ),
        );
    final page = opening(76);
    double side() => tester
        .getSize(find.byKey(const ValueKey<String>('record-opening-square')))
        .width;
    double actionsEnd() =>
        tester.getRect(find.byKey(const ValueKey<String>('actions'))).bottom;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(page);
    expect(side(), 348);
    expect(actionsEnd(), lessThanOrEqualTo(844 - 90));
    // The browser's bar comes and goes: the page does not jump.
    FirstHeightAtWidth.inBrowserForTesting = true;
    tester.view.physicalSize = const Size(390, 700);
    await tester.pump();
    expect(side(), 348);
    // An installed app has no such bar: a lower window is a lower window.
    FirstHeightAtWidth.inBrowserForTesting = false;
    tester.view.physicalSize = const Size(390, 730);
    await tester.pump();
    final lower = side();
    expect(lower, lessThan(348));

    // A little lower the square gives way to the actions, not a pixel more.
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.physicalSize = const Size(390, 730);
    await tester.pumpWidget(page);
    expect(side(), inExclusiveRange(200, 348));
    expect(side(), lower);
    expect(actionsEnd(), closeTo(730 - 90, 0.5));

    // Words that turn out to be nothing take no gap of their own either.
    tester.view.physicalSize = const Size(390, 640);
    final sides = <double>[];
    for (final words in <double?>[null, 0]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(opening(words));
      expect(actionsEnd(), closeTo(640 - 90, 0.5));
      sides.add(side());
    }
    expect(sides.first, inExclusiveRange(200, 348));
    expect(sides.last, sides.first);

    // But never under 200; the name is then still in sight.
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.physicalSize = const Size(390, 580);
    await tester.pumpWidget(page);
    expect(side(), 200);
    expect(tester.getBottomLeft(find.text('A walk')).dy, lessThan(580 - 90));
  });

  testWidgets(
      'a phone page without a photograph names itself right under its square',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: SingleChildScrollView(
            child: RecordOpening(
              square: SizedBox.expand(),
              kindLine: Text('Museum'),
              name: 'National Gallery',
              description: Text('Founded in 1918.'),
              facts: [Text('10 to 18')],
              phoneFacts: [Text('Free')],
              phoneBareFacts: [Text('10 to 18'), Text('Open on map')],
              phoneTextBesideSquare: Text('Beside the square'),
            ),
          ),
        ),
      ),
    );
    final square = tester
        .getRect(find.byKey(const ValueKey<String>('record-opening-square')));
    expect(find.text('Beside the square'), findsNothing);
    expect(find.text('Free'), findsNothing);
    expect(tester.getRect(find.text('Museum')).top - square.bottom,
        lessThanOrEqualTo(34));
    expect(tester.getRect(find.text('10 to 18')).top,
        greaterThan(tester.getRect(find.text('Founded in 1918.')).bottom));
    expect(find.text('Open on map'), findsOneWidget);
  });

  testWidgets('a page may have other words under the square than beside it',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: SingleChildScrollView(
            child: RecordOpening(
              square: const SizedBox.expand(),
              kindLine: const Text('Exhibition'),
              name: 'Quiet currents',
              lineUnderNameForPhoto: (photo) =>
                  Text(photo ? 'The place' : 'The place and the map'),
              phoneTextBesideSquare: const Text('On view, the map'),
              phoneBareText: const Text('On view'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('On view, the map'), findsNothing);
    expect(find.text('On view'), findsOneWidget);
    expect(find.text('The place and the map'), findsOneWidget);
    expect(find.text('The place'), findsNothing);
  });

  testWidgets('the phone shows facts of its own without a description',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: SingleChildScrollView(
            child: RecordOpening(
              square: SizedBox.expand(),
              kindLine: Text('Event'),
              name: 'An undated event',
              phoneFacts: [Text('12 EUR'), Text('40 places')],
            ),
          ),
        ),
      ),
    );
    expect(find.text('12 EUR'), findsOneWidget);
    expect(find.text('40 places'), findsOneWidget);
  });

  testWidgets('every head tool has one size, on the picture and beside it',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<Finder> centre(double width, double last) async {
      tester.view.physicalSize = Size(width, 1200);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Material(
            child: SingleChildScrollView(
              child: RecordOpening(
                square: const SizedBox.expand(),
                kindLine: const Text('Collection'),
                name: 'Doors of the old town',
                pictureFallback: const ColoredBox(color: Colors.teal),
                headTools: [
                  const SizedBox.square(key: ValueKey('share'), dimension: 48),
                  SizedBox.square(key: const ValueKey('more'), dimension: last),
                ],
              ),
            ),
          ),
        ),
      );
      return find.byKey(const ValueKey('more'));
    }

    for (final width in [390.0, 1440.0]) {
      final full = tester.getCenter(await centre(width, 48));
      final share = tester.getCenter(find.byKey(const ValueKey('share')));
      expect(tester.getCenter(await centre(width, 40)), full);
      expect(tester.getCenter(find.byKey(const ValueKey('share'))), share);
    }
    // Over the photograph every plate is 48 px and two stand 21 apart.
    await centre(390, 40);
    final plates = [
      for (final key in ['share', 'more'])
        tester.getRect(find.ancestor(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(KubusOffsetBlock))),
    ];
    expect([for (final plate in plates) plate.size],
        everyElement(const Size(48, 48)));
    expect(plates.last.left - plates.first.right, 21);
    expect(plates.last.top, plates.first.top);
  });

  testWidgets('opening actions keep their own callbacks when tapped once',
      (tester) async {
    var firstCalls = 0;
    var secondCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: RecordOpeningActionPair(
              firstLabel: 'Save',
              secondLabel: 'Invite',
              first: KubusButton(
                key: const ValueKey<String>('first-action'),
                onPressed: () => firstCalls++,
                label: 'Save',
                glyph: KubusGlyph.save,
                isFullWidth: true,
                form: true,
              ),
              second: KubusButton(
                key: const ValueKey<String>('second-action'),
                onPressed: () => secondCalls++,
                label: 'Invite',
                glyph: KubusGlyph.mail,
                variant: KubusButtonVariant.secondary,
                isFullWidth: true,
                form: true,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey<String>('first-action')));
    await tester.pump();
    expect(firstCalls, 1);
    expect(secondCalls, 0);
    await tester.tap(find.byKey(const ValueKey<String>('second-action')));
    await tester.pump();
    expect(firstCalls, 1);
    expect(secondCalls, 1);
  });

  testWidgets('picture request headers reach the shared cached image',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RecordOpening(
          picture: const RecordOpeningPicture(
            url: 'https://example.test/record.png',
            headers: <String, String>{'X-Record-Image': 'approved'},
            semanticLabel: 'Record photograph',
          ),
          square: const SizedBox.shrink(),
          kindLine: const Text('Event'),
          name: 'A record',
        ),
      ),
    );

    final image = tester.widget<KubusCachedImage>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('record-opening-picture')),
        matching: find.byType(KubusCachedImage),
      ),
    );
    expect(image.headers, const <String, String>{'X-Record-Image': 'approved'});
  });

  testWidgets('320 px at 200 percent text has no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          // A page scrolls; only the width is fixed.
          child: SingleChildScrollView(
            child: RecordOpening(
              square: const Text('Date square'),
              squarePosition: RecordSquarePosition.overPicture,
              kindLine: const Text('Exhibition'),
              name: 'A very long exhibition title that wraps across two lines',
              lineUnderName: const Text('A long place name in Ljubljana'),
              actions: const <Widget>[],
              facts: const <Widget>[Text('The last fact')],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
