import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/qa_font_loader.dart';
import '../support/reach_harness.dart';

/// Draws Reach in its states. With `KUBUS_VISUAL_OUT` set to a folder it also
/// writes the pictures.
void main() {
  installEmptySecureStorage();
  final folder = Platform.environment['KUBUS_VISUAL_OUT'];

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  const views = <(String, Size, Brightness, String, double)>[
    ('390-light', Size(390, 1300), Brightness.light, 'en', 1),
    ('390-dark-sl', Size(390, 1300), Brightness.dark, 'sl', 1),
    ('900-light', Size(900, 1100), Brightness.light, 'en', 1),
    ('1440-light', Size(1440, 1000), Brightness.light, 'en', 1),
    ('1440-dark-sl', Size(1440, 1000), Brightness.dark, 'sl', 1),
    ('320-sl-2x', Size(320, 2600), Brightness.light, 'sl', 2),
  ];

  for (final state in ['full', 'failed', 'zero', 'guest']) {
    for (final (view, size, brightness, locale, scale) in views) {
      testWidgets('$state $view', (tester) async {
        final key = GlobalKey();
        final verification = await reachMember();
        addTearDown(verification.dispose);
        final errors = await mountReach(
          tester,
          size: size,
          brightness: brightness,
          locale: Locale(locale),
          profile: state == 'guest' ? null : reachProfile(),
          verification: verification,
          statsApi: ReachStats(
            failSnapshot: state == 'failed',
            zero: state == 'zero',
            rich: state == 'full',
          ),
          textScale: scale,
          boundary: key,
        );
        expect(errors, isEmpty);
        expect(tester.takeException(), isNull);
        if (folder != null) {
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final bytes =
                await image.toByteData(format: ui.ImageByteFormat.png);
            File('$folder/$state-$view.png')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }
      });
    }
  }
}
