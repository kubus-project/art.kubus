import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import '../support/settings_fixture.dart';
import '../support/settings_navigation.dart';
import '../support/qa_font_loader.dart';

final lane = Platform.environment['KUBUS_SETTINGS_LANE'] ??
    'G:/WorkingDATA/art.kubus/output/release-0.8.9/redesign-review-20261218/lanes/settings-page';

List<Map<String, Object>> _measure(WidgetTester t) {
  final result = <Map<String, Object>>[];
  for (final element in find
      .byWidgetPredicate(
          (w) =>
              w is Text ||
              w is KubusIcon ||
              w is KubusSquareTitle ||
              w is SettingsCheck ||
              w is TextButton ||
              w is KubusIsland ||
              w.key is ValueKey<String>,
          skipOffstage: false)
      .evaluate()) {
    final w = element.widget;
    final box = element.findRenderObject();
    if (box is! RenderBox || !box.hasSize) continue;
    final offset = box.localToGlobal(Offset.zero);
    final size = box.size;
    final key =
        w.key is ValueKey<String> ? (w.key as ValueKey<String>).value : '';
    final role = switch (w) {
      Text() => 'text',
      KubusIcon() => 'icon',
      KubusSquareTitle() => 'title',
      SettingsCheck() => 'step',
      TextButton() => 'button',
      KubusIsland() => 'rail',
      _ => key.startsWith('settings_category_')
          ? 'category'
          : key.startsWith('settings_row_') ||
                  key.startsWith('desktop_settings_sidebar_') ||
                  key.startsWith('settings_tile_')
              ? 'row'
              : key.startsWith('island_')
                  ? 'cell'
                  : key
    };
    if (role.isEmpty) continue;
    final text = switch (w) {
      Text() => w.data ?? w.textSpan?.toPlainText() ?? '',
      KubusIcon() => w.glyph.name,
      KubusSquareTitle() => w.title,
      SettingsCheck() => w.title,
      _ => key
    };
    result.add({
      'role': role,
      'text': text,
      'box': [offset.dx, offset.dy, size.width, size.height]
    });
  }
  return result;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('Settings boards', () {},
        skip: 'Set KUBUS_RUN_VISUAL_QA=1 to render.');
    return;
  }
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory('$lane/built').createSync(recursive: true);
  });
  tearDownAll(() {
    final result = Process.runSync(
        'node', ['test/qa/settings_compare.cjs', '$lane/built']);
    expect(result.exitCode, 0, reason: result.stderr.toString());
    debugPrint(result.stdout.toString());
  });
  for (final desktop in [false, true]) {
    for (final lang in ['en', 'sl']) {
      for (final dark in [false, true]) {
        for (final mode in ['root', 'guest', 'privacy', 'confirm']) {
          final name =
              '${desktop ? 'desktop' : 'phone'}-$mode-${dark ? 'dark' : 'light'}-$lang';
          testWidgets(name, (t) async {
            await settingsFixture(
                t, desktop ? const Size(1440, 900) : const Size(390, 844),
                guest: mode == 'guest', language: lang, dark: dark);
            if (mode == 'privacy') {
              await openSetting(
                  t,
                  desktop
                      ? 'desktop_settings_sidebar_item_4'
                      : 'settings_tile_privacy_settings');
            }
            if (mode == 'confirm') {
              await openSetting(
                  t, desktop ? 'settings_category_exit' : 'settings_row_exit');
              await openSetting(t, 'settings_row_delete');
              if (desktop) await openSetting(t, 'settings_continue');
            }
            await t.pump(const Duration(seconds: 1));
            await t.pump();
            expect(t.takeException(), isNull);
            final boundary =
                t.renderObject<RenderRepaintBoundary>(find.byKey(frameKey));
            final measurements = _measure(t);
            await t.runAsync(() async {
              final dir = '$lane/built';
              final shot = await boundary.toImage();
              Future<void> save(ui.Image image, String path) async {
                final bytes =
                    await image.toByteData(format: ui.ImageByteFormat.png);
                File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
              }

              await save(shot, '$dir/$name.png');
              File('$dir/$name.json')
                  .writeAsStringSync(jsonEncode(measurements));
              final codec = await ui.instantiateImageCodec(
                  File('$lane/round2/boards/$name.png').readAsBytesSync());
              final board = (await codec.getNextFrame()).image;
              expect(shot.width, board.width);
              expect(shot.height, board.height);
              final recorder = ui.PictureRecorder();
              final canvas = Canvas(recorder);
              canvas.drawImage(board, Offset.zero, Paint());
              canvas.drawImage(
                  shot, Offset(board.width.toDouble(), 0), Paint());
              final picture = recorder.endRecording();
              final pair = await picture.toImage(shot.width * 2, shot.height);
              await save(pair, '$dir/$name-pair.png');
              pair.dispose();
              picture.dispose();
              board.dispose();
              codec.dispose();
              shot.dispose();
            });
            await t.pumpWidget(const SizedBox.shrink());
            await t.pump(const Duration(seconds: 4));
          });
        }
      }
    }
  }
}
