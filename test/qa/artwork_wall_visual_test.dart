import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/qa_font_loader.dart';

/// Frames of the shared wall. Set KUBUS_RUN_VISUAL_QA=1 and KUBUS_FRAMES.
void main() {
  final out = Platform.environment['KUBUS_FRAMES'] ?? 'build/qa/venue-2';

  testWidgets('artwork wall frames', (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    Directory(out).createSync(recursive: true);
    const key = ValueKey('frame');
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final items = <ArtworkWallItem>[
      for (var i = 0; i < 5; i++)
        ArtworkWallItem(
            id: 'work-$i',
            title: i == 2
                ? 'A much longer title of a work about rivers'
                : 'River notes',
            credit: 'Maja Novak',
            onOpen: () {}),
      const ArtworkWallItem(id: 'p', state: ArtworkWallState.pending),
      ArtworkWallItem(id: 'f', state: ArtworkWallState.failed, onRetry: () {}),
    ];
    for (final (name, size, column, brightness, locale, scale, choose) in [
      (
        '390-light',
        const Size(390, 1700),
        348.0,
        Brightness.light,
        'en',
        1.0,
        false
      ),
      (
        '390-dark-sl',
        const Size(390, 1700),
        348.0,
        Brightness.dark,
        'sl',
        1.0,
        false
      ),
      (
        '900-light',
        const Size(900, 900),
        622.0,
        Brightness.light,
        'en',
        1.0,
        false
      ),
      (
        '1440-light',
        const Size(1440, 900),
        899.67,
        Brightness.light,
        'en',
        1.0,
        false
      ),
      (
        '1440-dark-choose',
        const Size(1440, 900),
        899.67,
        Brightness.dark,
        'en',
        1.0,
        true
      ),
      (
        '320-text2-sl',
        const Size(320, 4200),
        278.0,
        Brightness.light,
        'sl',
        2.0,
        false
      ),
    ]) {
      tester.view.physicalSize = size;
      final theme = ThemeProvider();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: brightness == Brightness.light
              ? theme.lightTheme
              : theme.darkTheme,
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: Builder(
            builder: (context) => Scaffold(
              backgroundColor: KubusFamilyColors.of(context).ground,
              body: SingleChildScrollView(
                padding: EdgeInsets.zero,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 21),
                    child: SizedBox(
                        width: column,
                        child: ArtworkWall(
                            items: items,
                            selected: choose ? const {'work-1'} : null)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump(const Duration(milliseconds: 200));
      }
      final boundary =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/wall-$name.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1');
}
