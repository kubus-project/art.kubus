import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/community/user_profile_screen.dart'
    as profile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_profile;
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/general_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import 'package:art_kubus/widgets/profile/profile_edit_view.dart';

/// Frames of the states changed by the review of 23 December. Set
/// KUBUS_RUN_VISUAL_QA=1 and KUBUS_FRAMES to the folder.
void main() {
  final out = Platform.environment['KUBUS_FRAMES'] ?? 'build/qa/venue-5';
  final run = Platform.environment['KUBUS_RUN_VISUAL_QA'] == '1';

  testWidgets('review frames', (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    Directory(out).createSync(recursive: true);
    const key = ValueKey('frame');

    final me = UserProfile(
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

    Future<void> capture(String name) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(key, skipOffstage: false));
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    for (final (tag, size, locale, scale, brightness) in [
      ('320-text2-sl', const Size(320, 700), 'sl', 2.0, Brightness.light),
      ('320-text2-en', const Size(320, 700), 'en', 2.0, Brightness.light),
      ('390-en-light', const Size(390, 844), 'en', 1.0, Brightness.light),
      ('390-sl-dark', const Size(390, 844), 'sl', 1.0, Brightness.dark),
      ('1440-en-light', const Size(1440, 900), 'en', 1.0, Brightness.light),
    ]) {
      final wide = size.width >= 1024;
      tester.platformDispatcher.textScaleFactorTestValue = scale;

      Future<void> surface(Widget child, {Size? tall}) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        await tester.pumpWidget(const SizedBox.shrink());
        final handler = FlutterError.onError;
        final errors = await pumpProductSurface(
          tester,
          size: tall ?? size,
          brightness: brightness,
          locale: Locale(locale),
          textScale: scale,
          signedInProfile: me,
          child: child,
        );
        FlutterError.onError = handler;
        if (errors.isNotEmpty) debugPrint('$tag: $errors');
      }

      for (final state in ['loading', 'failed', 'gone']) {
        final load =
            Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
        const id = 'FrameProfileWallet1111111111111111111111';
        await surface(RepaintBoundary(
            key: key,
            child: KubusProductBackground(
              child: wide
                  ? desktop_profile.UserProfileScreen(
                      userId: id, initialCriticalPackageFuture: load.future)
                  : profile.UserProfileScreen(
                      userId: id, initialCriticalPackageFuture: load.future),
            )));
        if (state == 'failed') load.completeError(StateError('synthetic'));
        if (state == 'gone') load.complete(const PublicEntityNotFound());
        await settle();
        await capture('$state-$tag');
      }

      final edit = wide
          ? const desktop.ProfileEditScreen() as Widget
          : const mobile.ProfileEditScreen();
      // The whole form: hints, the lines under the fields, the privacy rows.
      final height = scale > 1 ? 4600.0 : (wide ? 2300.0 : 2700.0);
      await surface(
          RepaintBoundary(key: key, child: KubusProductBackground(child: edit)),
          tall: Size(size.width, height));
      await capture('edit-full-$tag');

      await surface(RepaintBoundary(
          key: key, child: KubusProductBackground(child: edit)));
      final dynamic editor = tester.state(find.byType(ProfileEditView));
      editor.debugControllerForTesting.debugSetMediaSyncState(
        isUploadingCover: true,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await capture('edit-uploading-$tag');

      // Both disabled squares.
      await surface(RepaintBoundary(
        key: key,
        child: const KubusProductBackground(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Padding(
              padding: EdgeInsets.all(21),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KubusSquareButton(label: 'Uploading…', onPressed: null),
                  SizedBox(height: 13),
                  KubusSquareButton(
                      label: 'Uploading…', onPressed: null, outlined: true),
                ],
              ),
            ),
          ),
        ),
      ));
      await capture('disabled-$tag');

      // The question before typed text is lost, over the page.
      await surface(Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => edit)),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await settle();
      await tester.enterText(
          find.byKey(const Key('profile_edit_field_bio')), 'Unsaved text');
      await tester.pump(const Duration(seconds: 1));
      await tester.binding.handlePopRoute();
      await settle();
      final view = tester.binding.renderViews.first;
      await tester.runAsync(() async {
        // ignore: invalid_use_of_protected_member
        final layer = view.layer! as OffsetLayer;
        final image = await layer.toImage(Offset.zero & size);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/edit-question-$tag.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    tester.view.reset();
  }, skip: !run);
}
