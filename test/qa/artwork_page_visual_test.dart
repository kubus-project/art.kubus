import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/artwork_page_fixture.dart';
import '../support/qa_font_loader.dart';

final lane =
    Platform.environment['KUBUS_ARTWORK_LANE'] ?? 'output/qa/artwork-page';
final out = '$lane/built';

Future<ui.Image> readImage(String path) async {
  final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  return image;
}

Future<void> save(ui.Image image, String name) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Future<List<ui.Image>> crops(bool desktop) async {
  final image = await readImage(
      '$lane/../../../family-council-20261214/assets/near-26.jpg');
  final result = [image];
  for (final (z, x, y) in [(1.9, .5, .02), (2.5, .94, .52), (2.1, .5, 1.0)]) {
    final recorder = ui.PictureRecorder();
    final width = image.width / z, height = width * (desktop ? 0.8 : 1.25);
    Canvas(recorder).drawImage(
        image,
        Offset((width - image.width) * x, (height - image.height) * y),
        Paint());
    result.add(
        await recorder.endRecording().toImage(width.round(), height.round()));
  }
  return result;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('artwork boards', () {}, skip: 'Set KUBUS_RUN_VISUAL_QA=1 to render.');
    return;
  }
  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    await QaFontLoader.ensureLoaded();
  });
  for (final desktop in [false, true]) {
    for (final variant in [
      '',
      '-sl',
      '-default',
      '-default-sl',
      '-dark',
      '-long'
    ]) {
      final name = (desktop ? 'desktop' : 'phone') + variant;
      testWidgets(name, (tester) async {
        final size = desktop ? const Size(1440, 900) : const Size(390, 844);
        final images = await tester.runAsync(() => crops(desktop));
        await showWork(tester, size,
            sl: variant.endsWith('-sl'),
            sparse: variant.contains('default'),
            long: variant == '-long',
            dark: variant == '-dark',
            chrome: true,
            images: images!);
        final disclosure = find.byKey(const Key('work-disclosure'));
        await tester.ensureVisible(disclosure);
        await tester.pump();
        await tester.tap(disclosure);
        await tester.pump();
        final position = Scrollable.of(tester.element(disclosure)).position;
        position.jumpTo(0);
        await tester.pump(const Duration(seconds: 3));
        final height = (position.maxScrollExtent + size.height).ceilToDouble();
        for (final first in [true, false]) {
          tester.view.physicalSize =
              Size(size.width, first ? size.height : height);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          final id = name + (first ? '-first' : '');
          final boundary = tester
              .renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
          final rects = <String, List<double>>{
            'canvas': [0, 0, size.width, first ? size.height : height]
          };
          void measure(String id, RenderBox box) {
            final rect = box.localToGlobal(Offset.zero) & box.size;
            rects[id] = [rect.left, rect.top, rect.width, rect.height];
          }

          for (final e in find
              .byWidgetPredicate((w) => w.key is ValueKey<String>)
              .evaluate()) {
            final key = (e.widget.key! as ValueKey<String>).value;
            if (!key.startsWith('work-') &&
                key != 'page_back' &&
                key != 'art-detail-comments-heading' &&
                key != 'visit-hint' &&
                !key.startsWith('island_')) {
              continue;
            }
            final box = e.renderObject;
            if (box is! RenderBox || !box.hasSize) continue;
            measure(key, box);
            var textIndex = 0;
            void measureContent(Element child) {
              final render = child.renderObject;
              if (render is! RenderBox || !render.hasSize) return;
              if (child.widget is KubusIcon) {
                measure('$key.glyph', render);
              } else if (child.widget is Text) {
                measure('$key.text${textIndex++}', render);
              } else if (child.widget is KubusIdentityAvatar) {
                measure('$key.avatar', render);
              } else {
                child.visitChildren(measureContent);
              }
            }

            e.visitChildren(measureContent);
            if (key == 'work-credit' &&
                rects.containsKey('work-credit.text0')) {
              rects['work-credit-line'] = rects['work-credit.text0']!;
            }
          }
          await tester.runAsync(() async {
            File('$out/$id.json').writeAsStringSync(jsonEncode(rects));
            final image = await boundary.toImage();
            await save(image, id);
            final drawing = File('$lane/boards/r2/$id.png');
            if (drawing.existsSync()) {
              final board = await readImage(drawing.path);
              final recorder = ui.PictureRecorder();
              Canvas(recorder)
                ..drawImage(board, Offset.zero, Paint())
                ..drawImage(image, Offset(board.width.toDouble(), 0), Paint());
              final comparison = await recorder.endRecording().toImage(
                  board.width + image.width,
                  board.height > image.height ? board.height : image.height);
              await save(comparison, '$id-pair');
              comparison.dispose();
              board.dispose();
            }
            image.dispose();
          });
        }
        for (final image in images) {
          image.dispose();
        }
      });
    }
  }
}
