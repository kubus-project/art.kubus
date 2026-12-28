import 'dart:ui' as ui;

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/detail/close_by_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../support/artwork_page_fixture.dart';
import '../../support/qa_font_loader.dart';

/// R77: the artwork page as drawn (records-1, artwork-*).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  Finder part(String id) => find.byKey(Key('work-$id'), skipOffstage: false);
  Finder words(String text) => find.text(text, skipOffstage: false);
  Rect rect(WidgetTester tester, String id) => tester.getRect(part(id));

  Future<List<ui.Image>> photographs(
      WidgetTester tester, int width, int height) async {
    final image = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder);
      return recorder.endRecording().toImage(width, height);
    });
    return [image!];
  }

  List<ArtMarker> near() => [
        ArtMarker(
            id: 'near-1',
            artworkId: 'near-work-1',
            name: 'Small dragon',
            description: '',
            position: const LatLng(46.0521, 14.5088),
            type: ArtMarkerType.artwork,
            category: 'Mosaic',
            createdAt: DateTime(2026),
            createdBy: 'someone'),
      ];

  Future<void> open(WidgetTester tester, Size size,
      {int width = 960,
      int height = 640,
      List<ArtMarker>? nearby,
      bool noPosition = false,
      bool arDraft = false,
      bool sl = false,
      bool dark = false,
      double scale = 1}) async {
    await showWork(tester, size,
        images: await photographs(tester, width, height),
        extras: 0,
        nearby: nearby,
        noPosition: noPosition,
        arDraft: arDraft,
        sl: sl,
        dark: dark,
        scale: scale);
    await tester.pumpAndSettle();
  }

  for (final (width, left) in [(1440.0, 0.0), (2400.0, 480.0)]) {
    testWidgets('a wide work at $width stands on the drawn edges',
        (tester) async {
      await open(tester, Size(width, 1000), nearby: near());
      final picture = rect(tester, 'picture');
      expect(picture.left, closeTo(left, 1));
      expect(picture.width, closeTo(899, 1));
      expect(picture.height, closeTo(899 * 2 / 3, 1), reason: 'never cropped');
      // The square hangs under the picture at 144, 254 wide.
      final square = rect(tester, 'map');
      expect(square.left, closeTo(left + 144, 1));
      expect(square.width, closeTo(254, 1));
      expect(square.top, closeTo(picture.bottom, 1));
      expect(rect(tester, 'name').left, closeTo(left + 920, 1));
      final directions = rect(tester, 'directions');
      final scan = rect(tester, 'scan');
      expect(directions.left, closeTo(left + 920, 1));
      expect(scan.right, closeTo(left + 1400, 1));
      expect(directions.top, closeTo(scan.top, .1));
      final close = tester.getRect(find.byType(CloseByRow));
      expect(close.left, closeTo(left + 419, 1));
      expect(close.right, closeTo(left + 1400, 1));
      expect(close.top, greaterThan(picture.bottom));
      expect(tester.takeException(), isNull);
    });
  }

  for (final (shape, width, height, left, drawn) in [
    ('square', 800, 800, 144.0, 755.0),
    ('tall', 600, 900, 419.0, 480.0),
  ]) {
    testWidgets('a $shape work keeps its drawn width', (tester) async {
      await open(tester, const Size(1440, 1000), width: width, height: height);
      final picture = rect(tester, 'picture');
      expect(picture.left, closeTo(left, 1));
      expect(picture.width, closeTo(drawn, 1));
      expect(picture.height, closeTo(drawn * height / width, 1));
      final square = rect(tester, 'map');
      expect(square.left, closeTo(144, 1));
      if (shape == 'tall') {
        // Beside a tall work, on the common lower edge (its link is under it).
        expect(square.top, closeTo(picture.bottom - 254, 1));
      } else {
        expect(square.top, closeTo(picture.bottom, 1));
      }
    });
  }

  testWidgets('a tablet keeps the columns of the opening', (tester) async {
    await open(tester, const Size(900, 1000), nearby: near());
    final picture = rect(tester, 'picture');
    expect(picture.left, closeTo(0, 1));
    expect(rect(tester, 'name').left, greaterThan(picture.right));
    expect(rect(tester, 'map').top, closeTo(picture.bottom, 1));
    expect(find.byType(CloseByRow), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone reads picture, place, name, facts, close by, talk',
      (tester) async {
    await open(tester, const Size(390, 844), nearby: near());
    final picture = rect(tester, 'picture');
    expect(picture.left, 0);
    expect(picture.width, 390);
    expect(picture.height, lessThanOrEqualTo(520));
    final square = rect(tester, 'map');
    expect(square.left, closeTo(21, 1));
    expect(square.size, const Size(167.5, 167.5));
    expect(square.top, closeTo(picture.bottom, 1));
    expect(rect(tester, 'place').left, greaterThan(square.right));
    expect(part('open-map'), findsOneWidget);
    expect(rect(tester, 'name').top, greaterThan(square.bottom));
    // Beside its square the phone has already said where.
    expect(words('Where'), findsNothing);
    expect(words('Photo'), findsOneWidget);
    final close = tester.getRect(find.byType(CloseByRow, skipOffstage: false));
    expect(close.top, greaterThan(rect(tester, 'facts').bottom));
    expect(
        close.bottom,
        lessThan(tester
            .getRect(find.byKey(const Key('art-detail-comments-heading'),
                skipOffstage: false))
            .top));
  });

  testWidgets('a wide window says where and whose photograph', (tester) async {
    await open(tester, const Size(1440, 1000));
    expect(words('Where'), findsOneWidget);
    expect(words('Photo'), findsOneWidget);
    // No contributor is named by the record, so the fact is left out.
    expect(words('Added by'), findsNothing);
  });

  for (final size in [const Size(390, 844), const Size(1440, 1000)]) {
    testWidgets('without a position there is no square and no route $size',
        (tester) async {
      await open(tester, size, nearby: near(), noPosition: true);
      for (final id in ['map', 'open-map', 'directions']) {
        expect(part(id), findsNothing, reason: id);
      }
      expect(find.byType(CloseByRow, skipOffstage: false), findsNothing);
      // The written place is still a fact, on the phone too.
      expect(words('Where'), findsOneWidget);
      // AR alone takes the pair's place.
      expect(part('scan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AR is offered only when the work has it $size',
        (tester) async {
      await open(tester, size, arDraft: true);
      final directions = rect(tester, 'directions');
      expect(words('View in AR'), findsNothing);
      expect(directions.width, closeTo(size.width < 600 ? 348 : 480, 1),
          reason: 'directions takes the whole width');
    });
  }

  for (final dark in [false, true]) {
    testWidgets('320 with doubled text holds together, dark $dark',
        (tester) async {
      for (final sl in [false, true]) {
        await open(tester, const Size(320, 700),
            nearby: near(), scale: 2, sl: sl, dark: dark);
        expect(tester.takeException(), isNull, reason: 'sl $sl');
        expect(rect(tester, 'map').right, lessThanOrEqualTo(320));
      }
    });
  }
}
