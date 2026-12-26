import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork_comment.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../support/artwork_page_fixture.dart';
import '../support/qa_font_loader.dart';

/// Full-length pictures of the artwork page beside the approved drawings.
/// KUBUS_ARTWORK_FRAMES names the folder to write, KUBUS_ARTWORK_PHOTOS the
/// folder of the drawings' photographs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Platform.environment['KUBUS_ARTWORK_FRAMES'];
  final photos = Platform.environment['KUBUS_ARTWORK_PHOTOS'];
  if (root == null || root.isEmpty || photos == null) {
    test('artwork frames are opt-in', () {},
        skip: 'Set KUBUS_ARTWORK_FRAMES and KUBUS_ARTWORK_PHOTOS.');
    return;
  }
  setUpAll(() async {
    Directory(root).createSync(recursive: true);
    await QaFontLoader.ensureLoaded();
  });

  Future<ui.Image> read(String path, {double? ratio}) async {
    final codec =
        await ui.instantiateImageCodec(await File(path).readAsBytes());
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    if (ratio == null) return image;
    final width = image.width < image.height * ratio
        ? image.width.toDouble()
        : image.height * ratio;
    final height = width / ratio;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImage(
        image,
        Offset((width - image.width) / 2, (height - image.height) / 2),
        Paint());
    return recorder.endRecording().toImage(width.round(), height.round());
  }

  List<ArtMarker> near() => [
        for (final (i, title, category, north) in [
          (1, 'Small dragon', 'Mosaic', .00108),
          (2, 'Gold watch', 'Sculpture', .00306),
          (3, 'Underpass', 'Mural', .0054),
        ])
          ArtMarker(
              id: 'near-$i',
              artworkId: 'near-work-$i',
              name: title,
              description: '',
              position: LatLng(46.051 + north, 14.5088),
              type: ArtMarkerType.artwork,
              category: category,
              createdAt: DateTime(2026),
              createdBy: 'someone'),
      ];

  const cases = <String, ({String photo, double? ratio})>{
    'wide': (photo: 'city-3', ratio: 1.5),
    'square': (photo: 'city-3', ratio: 1.0),
    'tall': (photo: 'city-5', ratio: 2 / 3),
    'bare': (photo: '', ratio: null),
    'failed': (photo: 'city-3', ratio: null),
    'no-position': (photo: 'city-3', ratio: 1.5),
    'ar-draft': (photo: 'city-3', ratio: 1.5),
    'long-sl': (photo: 'city-3', ratio: 1.5),
    'talk': (photo: 'city-3', ratio: 1.5),
    'owner': (photo: 'city-3', ratio: 1.5),
  };

  for (final entry in cases.entries) {
    final id = entry.key;
    final widths = id == 'wide' ? [390.0, 900.0, 1440.0] : [390.0, 1440.0];
    for (final width in widths) {
      for (final dark in [
        false,
        if (id == 'wide' || id == 'bare') true,
      ]) {
        final name = '$id-${width.round()}${dark ? '-dark' : ''}';
        testWidgets(name, (tester) async {
          final size = Size(width, width < 600 ? 844 : 900);
          final sparse = id == 'bare';
          final images = sparse || id == 'failed'
              ? null
              : await tester.runAsync(() async => [
                    await read('$photos/${entry.value.photo}.jpg',
                        ratio: entry.value.ratio),
                    for (var i = 1; i <= 3; i++)
                      await read('$photos/city-$i.jpg'),
                  ]);
          await showWork(tester, size,
              sparse: false,
              category: id == 'long-sl' ? 'Stenska poslikava' : 'Mural',
              year: sparse ? null : '2017',
              sl: id == 'long-sl',
              long: id == 'long-sl',
              dark: dark,
              chrome: true,
              images: images,
              fail: id == 'failed',
              extras: sparse
                  ? 0
                  : id == 'owner'
                      ? 3
                      : 0,
              thread: id == 'talk'
                  ? [
                      for (var i = 0; i < 4; i++)
                        ArtworkComment(
                            id: 'frame-$i',
                            artworkId: 'work',
                            userId: 'person-$i',
                            userName: ['Ana', 'Luka', 'Maja', 'Nik'][i],
                            content: 'Stood here this morning. The colours '
                                'change with the light.',
                            createdAt: DateTime(2026, 12, 20 - i, 9))
                    ]
                  : null,
              noPhoto: sparse,
              noPosition: id == 'no-position',
              arDraft: id == 'ar-draft',
              viewerOwns: id == 'owner' || id == 'ar-draft',
              nearby: id == 'no-position' ? null : near());
          // The drawings of the map square and of a bare work are assets.
          for (var i = 0; i < 4; i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 100)));
            await tester.pump(const Duration(milliseconds: 100));
          }
          final position = tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position;
          var height = size.height;
          for (var i = 0; i < 4; i++) {
            height = (height + position.maxScrollExtent).ceilToDouble();
            tester.view.physicalSize = Size(width, height);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            if (position.maxScrollExtent < 1) break;
          }
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 200)));
          await tester.pump();
          final boundary = tester
              .renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$root/$name.png')
                .writeAsBytesSync(data!.buffer.asUint8List());
            image.dispose();
          });
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
