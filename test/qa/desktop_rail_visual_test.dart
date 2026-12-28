import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_side_tooltip_mount.dart';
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
const _views = ['map', 'home', 'event', 'community'];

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
            for (final view in _views) {
              final shell = railScope(tester);
              final place = switch (view) {
                'home' || 'event' => KubusPlace.home,
                _ => KubusPlace.values.byName(view),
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
              expect(
                  find.descendant(of: railPlates, matching: find.byType(Text)),
                  findsNothing);
              debugPrint('$prefix-$view ${selected.label} '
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
  for (final (place, interaction) in [
    (KubusPlace.community, 'hover'),
    (KubusPlace.ar, 'focus'),
  ]) {
    final name = 'en-1440x900-light-home-$interaction-${place.name}';
    testWidgets('rail tooltip $name', (tester) async {
      await withRail(tester,
          size: const Size(1440, 900),
          initialIndex: 0,
          locale: const Locale('en'),
          brightness: Brightness.light,
          signedIn: false, run: () async {
        final entries = tester.widget<KubusIsland>(railPlates.first).entries;
        expect(entries.singleWhere((entry) => entry.selected).place,
            KubusPlace.home);
        final entry = entries.singleWhere((e) => e.place == place);
        final target = find.byKey(entry.key);
        if (interaction == 'hover') {
          final mouse =
              await tester.createGesture(kind: PointerDeviceKind.mouse);
          await mouse.addPointer(location: Offset.zero);
          addTearDown(mouse.removePointer);
          await mouse.moveTo(tester.getCenter(target));
        } else {
          // Family, Map, AR.
          for (var i = 0; i < 3; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
          }
          expect(
              FocusManager.instance.primaryFocus!.rect, tester.getRect(target));
        }
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        final tip = find.descendant(
          of: find.byType(KubusIslandSideTooltipHost),
          matching: find.text(entry.label),
        );
        expect(tip, findsOneWidget);
        debugPrint(
            '$name cell=${tester.getRect(target)} tooltip=${tester.getRect(tip)}');
        await _saveOverlay(tester, name);
      });
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
  for (final (language, height, theme) in [
    ('en', 280.0, Brightness.light),
    ('en', 560.0, Brightness.light),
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
      await _saveOverlay(tester, 'en-1024x250-light-home-panel');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  test('rail contact sheet', _contactSheet);
}

// The panel and tooltips paint in the root overlay, outside the shell capture.
Future<void> _saveOverlay(WidgetTester tester, String name) async {
  final root = tester.binding.rootElement!.renderObject!;
  final layer = root.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    await _save(await layer.toImage(root.paintBounds), name);
  });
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
        await _strip(canvas, '$prefix-$view',
            '${size.width.toInt()}  ${theme.name}\n$view', left, top, width);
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

Future<void> _strip(Canvas canvas, String name, String caption, int left,
    int top, int width) async {
  final text = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: caption,
      style: const TextStyle(
          fontFamily: 'Sofia Sans',
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: Colors.black),
    ),
  )..layout();
  text.paint(canvas, Offset(left + 8.0, top + 8.0));
  text.dispose();
  final codec = await ui
      .instantiateImageCodec(File('$_root/$name.png').readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  final strip = Rect.fromLTWH(0, 0, width.toDouble(), image.height.toDouble());
  canvas.drawImageRect(
      image, strip, strip.translate(left.toDouble(), top + 55.0), Paint());
  image.dispose();
  codec.dispose();
}

Future<void> _contactSheet() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
  var left = 0;
  for (final language in ['en', 'sl']) {
    for (final theme in _themes) {
      for (final view in ['home', 'map']) {
        await _strip(canvas, '$language-1440x900-${theme.name}-$view',
            '${language.toUpperCase()}  ${theme.name}\n$view', left, 0, 125);
        left += 125;
      }
    }
  }
  for (final interaction in ['hover-community', 'focus-ar']) {
    await _strip(
        canvas,
        'en-1440x900-light-home-$interaction',
        'EN  light  home\n${interaction == 'focus-ar' ? 'Focus on AR' : 'Hover over Community'}',
        left,
        0,
        240);
    left += 240;
  }
  for (final height in [560, 280]) {
    await _strip(canvas, 'en-1024x$height-light-home',
        'EN  light  home\n1024 × $height', left, height == 560 ? 0 : 615, 144);
  }
  final picture = recorder.endRecording();
  await _save(await picture.toImage(left + 144, 955), 'contact');
  picture.dispose();
}
