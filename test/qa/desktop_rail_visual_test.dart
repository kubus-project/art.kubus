import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/desktop_rail_harness.dart';
import '../support/qa_font_loader.dart';

final _root =
    Platform.environment['KUBUS_RAIL_OUTPUT'] ?? 'output/qa/desktop-rail';
const _sizes = [Size(1440, 900), Size(2400, 1300)];
const _themes = [Brightness.light, Brightness.dark];
const _views = ['map', 'home', 'event', 'community', 'longest'];

String _prefix(String language, Size size, Brightness theme) =>
    '$language-${size.width.toInt()}x${size.height.toInt()}-${theme.name}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('desktop rail visual matrix', () {},
        skip: 'Set KUBUS_RUN_VISUAL_QA=1 to render.');
    return;
  }
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(_root).createSync(recursive: true);
  });
  setUp(() {
    // Map subscribes while the image encoder runs in real time.
    const compass = MethodChannel('hemanthraj/flutter_compass');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(compass, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(compass, null));
  });
  for (final language in ['en', 'sl']) {
    for (final size in _sizes) {
      for (final theme in _themes) {
        final prefix = _prefix(language, size, theme);
        testWidgets('guest desktop rail $prefix', (tester) async {
          await withRail(tester,
              size: size,
              locale: Locale(language),
              brightness: theme,
              signedIn: false, run: () async {
            final entries =
                tester.widget<KubusIsland>(railPlates.first).entries;
            double length(KubusIslandEntry entry) =>
                KubusIsland.measureUprightName(
                    tester.element(railPlates.first), [entry]);
            final longest =
                entries.reduce((a, b) => length(a) >= length(b) ? a : b).place;
            for (final view in _views) {
              final shell = railScope(tester);
              final place = switch (view) {
                'map' => KubusPlace.map,
                'home' || 'event' => KubusPlace.home,
                'community' => KubusPlace.community,
                _ => longest,
              };
              if (view == 'event') {
                shell.pushScreen(const DesktopSubScreen(
                  title: 'Winter walk',
                  child: EventDetailScreen(
                    eventId: 'walk',
                    initialEvent: KubusEvent(
                        id: 'walk',
                        title: 'Winter walk',
                        description: 'A guided walk past the riverside murals.',
                        locationName: 'Ljubljana riverside',
                        city: 'Ljubljana',
                        country: 'SI'),
                  ),
                ));
              } else {
                shell.openPlace!(place);
              }
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 500));
              if (view == 'event') {
                expect(find.byType(EventDetailScreen), findsOneWidget);
              }
              final main = tester.widget<KubusIsland>(railPlates.first);
              final selected =
                  main.entries.singleWhere((entry) => entry.selected);
              expect(selected.place, place);
              final label = find.descendant(
                  of: railPlates.first, matching: find.byType(Text));
              final width = tester.getSize(label).width;
              debugPrint(
                  '$prefix-$view ${selected.label} width=$width slot=${main.uprightNameHeight} '
                  'main=${tester.getRect(railPlates.first)} yours=${tester.getRect(railPlates.last)}');
              final boundary = tester
                  .renderObject<RenderRepaintBoundary>(find.byKey(railCapture));
              await tester.runAsync(() async {
                await _save(await boundary.toImage(), '$prefix-$view');
              });
            }
            // Leave Map while its tutorial controller is still mounted.
            railScope(tester).openPlace!(KubusPlace.home);
            await tester.pump();
            // Community can start a one-second guest session lookup during
            // the last capture. Let its timeout finish before fixture teardown.
            await tester.pump(const Duration(seconds: 1));
          });
        });
      }
    }
    test('rail comparisons $language', () => _sheet(language));
  }
  for (final (language, height, theme) in [
    for (final height in [280.0, 336.0, 560.0, 700.0])
      ('sl', height, Brightness.light),
    ('en', 250.0, Brightness.light),
    ('sl', 250.0, Brightness.light),
    ('en', 250.0, Brightness.dark),
    ('en', 200.0, Brightness.light),
  ]) {
    final size = Size(1024, height);
    final name = '${_prefix(language, size, theme)}-home';
    testWidgets('short desktop rail $height $name', (tester) async {
      await withRail(tester,
          size: size,
          locale: Locale(language),
          brightness: theme, run: () async {
        railScope(tester).openPlace!(KubusPlace.home);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final boundary =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(railCapture));
        final position =
            Scrollable.of(tester.element(railPlates.first)).position;
        expect(position.pixels, 0);
        await tester
            .runAsync(() async => _save(await boundary.toImage(), name));
        if (height == 200) {
          expect(position.maxScrollExtent, 80);
          position.jumpTo(position.maxScrollExtent);
          await tester.pumpAndSettle();
          expect(position.pixels, 80);
          await tester.runAsync(
              () async => _save(await boundary.toImage(), '$name-scrolled'));
        }
      });
    });
  }
  testWidgets('short desktop rail 250.0 en-1024x250-light-home-panel',
      (tester) async {
    await withRail(tester,
        size: const Size(1024, 250),
        initialIndex: 0,
        locale: const Locale('en'),
        brightness: Brightness.light, run: () async {
      await tester.tap(find.byKey(const Key('island_home')),
          kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsOneWidget);
      // The dialog is on the root navigator, outside the shell capture.
      final root = tester.binding.rootElement!.renderObject!;
      final layer = root.debugLayer! as OffsetLayer;
      await tester.runAsync(() async {
        await _save(await layer.toImage(root.paintBounds),
            'en-1024x250-light-home-panel');
      });
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}

Future<void> _save(ui.Image image, String name) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File('$_root/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}

// Keep the left strip at native scale and align each row at the window top.
Future<void> _sheet(String language) async {
  const width = 125;
  const header = 55;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
  var top = 0;
  for (final size in _sizes) {
    var left = 0;
    for (final theme in _themes) {
      final prefix = _prefix(language, size, theme);
      for (final view in _views) {
        final caption = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: '${size.width.toInt()}  ${theme.name}\n$view',
            style: const TextStyle(
                fontFamily: 'Sofia Sans',
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.black),
          ),
        )..layout();
        caption.paint(canvas, Offset(left + 8.0, top + 8.0));
        caption.dispose();
        final codec = await ui.instantiateImageCodec(
            File('$_root/$prefix-$view.png').readAsBytesSync());
        final image = (await codec.getNextFrame()).image;
        final strip = Rect.fromLTWH(0, 0, width.toDouble(), size.height);
        canvas.drawImageRect(
            image,
            strip,
            strip.translate(left.toDouble(), (top + header).toDouble()),
            Paint());
        image.dispose();
        codec.dispose();
        left += width;
      }
    }
    top += header + size.height.toInt();
  }
  final picture = recorder.endRecording();
  await _save(
      await picture.toImage(width * _views.length * _themes.length, top),
      'contact-$language');
  picture.dispose();
}
