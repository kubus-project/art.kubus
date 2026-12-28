import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

/// Frames of the guest account and Edit. Set KUBUS_RUN_VISUAL_QA=1 and
/// KUBUS_FRAMES to the folder.
void main() {
  final out = Platform.environment['KUBUS_FRAMES'] ?? 'build/qa/venue-4';
  final run = Platform.environment['KUBUS_RUN_VISUAL_QA'] == '1';

  testWidgets('guest account and edit', (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    Directory(out).createSync(recursive: true);
    const key = ValueKey('frame');

    final profile = UserProfile(
      id: 'profile-1',
      userId: 'profile-1',
      walletAddress: 'FrameEditWallet1111111111111111111111',
      username: 'studio08',
      displayName: 'Studio 08',
      bio: 'Murals and light in Ljubljana.',
      avatar: '',
      isArtist: true,
      createdAt: DateTime.utc(2026, 3, 31),
      updatedAt: DateTime.utc(2026, 3, 31),
    );

    Future<void> shoot(
      String name, {
      required bool guest,
      required Size size,
      required Brightness brightness,
      String locale = 'en',
      double scale = 1,
      bool invalid = false,
    }) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.pumpWidget(const SizedBox.shrink());
      final handler = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: size,
        brightness: brightness,
        locale: Locale(locale),
        textScale: scale,
        signedInProfile: guest ? null : profile,
        child: RepaintBoundary(
          key: key,
          child: guest
              ? const GuestAccountScreen()
              : size.width < 1024
                  ? const mobile.ProfileEditScreen()
                  : const desktop.ProfileEditScreen(),
        ),
      );
      FlutterError.onError = handler;
      if (invalid) {
        await tester.enterText(
            find.byKey(const Key('profile_edit_field_username')), 'x');
        // The field scrolls its caret into view; let that finish first.
        await tester.pump(const Duration(seconds: 1));
        final save = find.byKey(const Key('profile_edit_save'));
        await Scrollable.ensureVisible(tester.element(save), alignment: 0.5);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(save);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        // The scroll to the refused field has to finish.
        await tester.pump(const Duration(seconds: 1));
      }
      final boundary =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
      if (errors.isNotEmpty) debugPrint('$name: $errors');
    }

    for (final guest in [true, false]) {
      final what = guest ? 'guest' : 'edit';
      for (final brightness in Brightness.values) {
        for (final size in const [
          Size(390, 844),
          Size(900, 1200),
          Size(1440, 900),
          Size(2400, 1350),
        ]) {
          await shoot('$what-${size.width.toInt()}-${brightness.name}',
              guest: guest, size: size, brightness: brightness);
        }
      }
      await shoot('$what-390-sl',
          guest: guest,
          size: const Size(390, 844),
          brightness: Brightness.light,
          locale: 'sl');
      await shoot('$what-320-text2-sl',
          guest: guest,
          size: const Size(320, 700),
          brightness: Brightness.light,
          locale: 'sl',
          scale: 2);
    }
    for (final brightness in Brightness.values) {
      await shoot('edit-390-full-${brightness.name}',
          guest: false, size: const Size(390, 2600), brightness: brightness);
      await shoot('edit-1440-full-${brightness.name}',
          guest: false, size: const Size(1440, 2300), brightness: brightness);
    }
    await shoot('edit-390-sl-full',
        guest: false,
        size: const Size(390, 2700),
        brightness: Brightness.light,
        locale: 'sl');
    await shoot('edit-320-text2-sl-full',
        guest: false,
        size: const Size(320, 4600),
        brightness: Brightness.light,
        locale: 'sl',
        scale: 2);
    await shoot('edit-390-invalid',
        guest: false,
        size: const Size(390, 844),
        brightness: Brightness.light,
        invalid: true);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.reset();
  }, skip: !run);
}
