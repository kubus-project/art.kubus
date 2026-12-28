// Pictures of the Found page. Writes frames only when KUBUS_VISUAL_OUT names a
// folder.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/screens/art/found_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/badge_fixtures.dart';
import '../support/desktop_rail_harness.dart';
import '../support/found_fixtures.dart';
import '../support/qa_font_loader.dart';

const _goodEye = ('good_eye', 'Good eye', 5, 'common');
const _long = 'The garden on the wall beneath the last lamp in the old city';

Artwork _work({String title = 'The blue door', String? image}) => Artwork(
      id: 'work-found',
      title: title,
      artist: 'Ana Sample',
      description: '',
      imageUrl: image,
      position: const LatLng(0, 0),
      rewards: 0,
      createdAt: DateTime(2026, 1, 1),
    );

Future<void> _drawn(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.isEmpty) {
    test('found pictures', () {},
        skip: 'Set KUBUS_VISUAL_OUT to a folder to render.');
    return;
  }
  installEmptySecureStorage();
  setUpAll(QaFontLoader.ensureLoaded);
  // The map under the shell listens to a compass no test machine has.
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
          const MethodChannel('hemanthraj/flutter_compass'),
          (_) async => null));

  final phones = <(String, Size, Brightness, double, String, bool, String?)>[
    (
      '390-light-en',
      const Size(390, 844),
      Brightness.light,
      1,
      'en',
      false,
      null
    ),
    (
      '390-light-en-badge',
      const Size(390, 844),
      Brightness.light,
      1,
      'en',
      true,
      null
    ),
    (
      '390-dark-en-badge',
      const Size(390, 844),
      Brightness.dark,
      1,
      'en',
      true,
      null
    ),
    (
      '390-light-sl-badge',
      const Size(390, 844),
      Brightness.light,
      1,
      'sl',
      true,
      null
    ),
    (
      '390-dark-sl',
      const Size(390, 844),
      Brightness.dark,
      1,
      'sl',
      false,
      null
    ),
    (
      '390-light-en-long',
      const Size(390, 844),
      Brightness.light,
      1,
      'en',
      true,
      _long
    ),
    ('320-x2-sl', const Size(320, 640), Brightness.light, 2, 'sl', true, null),
    (
      '320-x2-sl-full',
      const Size(320, 1700),
      Brightness.light,
      2,
      'sl',
      true,
      _long
    ),
  ];
  for (final (name, size, brightness, scale, locale, badge, title) in phones) {
    testWidgets(name, (tester) async {
      await pumpVisit(
        tester,
        size: size,
        brightness: brightness,
        textScale: scale,
        locale: Locale(locale),
        title: title ?? 'The blue door',
        answer: foundAnswer(
          count: badge ? 5 : 4,
          badges: badge ? const [_goodEye] : const [],
        ),
      );
      await pressVisit(tester);
      await settleFound(tester);
      await _drawn(tester);
      await writeFrame(tester, name);
      if (name == '390-light-en-long' || name.startsWith('320')) {
        await tester.drag(
          find.descendant(
              of: find.byKey(foundPage),
              matching: find.byType(CustomScrollView)),
          const Offset(0, -1500),
        );
        await settleFound(tester);
        await writeFrame(tester, '$name-end');
      }
    });
  }

  for (final (name, size, brightness, locale) in [
    ('1440-light-en', const Size(1440, 900), Brightness.light, 'en'),
    ('1440-dark-sl', const Size(1440, 900), Brightness.dark, 'sl'),
    ('2400-light-en', const Size(2400, 1100), Brightness.light, 'en'),
  ]) {
    testWidgets(name, (tester) async {
      await withRail(
        tester,
        size: size,
        locale: Locale(locale),
        brightness: brightness,
        run: () async {
          railScope(tester).pushSubScreen(
            title: 'Found',
            child: FoundScreen(
              openedFromMap: true,
              find: FoundFind.from(
                AttendanceConfirmDto.fromApi(
                    foundAnswer(count: 5, badges: const [_goodEye])),
                artwork: _work(),
                at: DateTime(2026, 12, 23),
              ),
            ),
          );
          await settleFound(tester);
          await _drawn(tester);
          await writeFrame(tester, name);
        },
      );
    });
  }

  testWidgets('390-light-en-photo', (tester) async {
    const url = 'https://example.test/found-photo.jpg';
    await pumpVisit(tester);
    final image = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFF2D6A9F), BlendMode.src);
      canvas.drawRect(const Rect.fromLTWH(60, 40, 180, 260),
          Paint()..color = const Color(0xFFE8B44C));
      canvas.drawCircle(
          const Offset(150, 170), 60, Paint()..color = Colors.white);
      return recorder.endRecording().toImage(300, 400);
    });
    imageCache.putIfAbsent(
      const NetworkImage(url),
      () =>
          OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))),
    );
    Navigator.of(tester.element(visitButton)).push(MaterialPageRoute<void>(
      builder: (_) => FoundScreen(
        openedFromMap: true,
        find: FoundFind.from(
          AttendanceConfirmDto.fromApi(foundAnswer()),
          artwork: _work(image: url),
          at: DateTime(2026, 12, 23),
        ),
      ),
    ));
    await settleFound(tester);
    await _drawn(tester);
    await writeFrame(tester, '390-light-en-photo');
  });
}
