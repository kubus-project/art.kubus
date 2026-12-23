import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/user_profile_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/qa_font_loader.dart';

/// Frames of the profile states without a profile: loading, failed and not
/// found, pushed (Back) and in the community overlay (Close). Set
/// KUBUS_RUN_VISUAL_QA=1 and KUBUS_FRAMES to the folder.
void main() {
  final out = Platform.environment['KUBUS_FRAMES'] ?? 'build/qa/venue-1';
  final run = Platform.environment['KUBUS_RUN_VISUAL_QA'] == '1';

  testWidgets('profile unready states', (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    Directory(out).createSync(recursive: true);
    const key = ValueKey('frame');

    Future<void> shoot(
      String name, {
      required Size size,
      required Brightness brightness,
      required String state,
      String host = 'page',
      String locale = 'en',
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final theme = ThemeProvider();
      final load = Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
      const id = 'FrameProfileWallet1111111111111111111111';
      Widget page = size.width < 700
          ? mobile.UserProfileScreen(
              userId: id, initialCriticalPackageFuture: load.future)
          : desktop.UserProfileScreen(
              userId: id, initialCriticalPackageFuture: load.future);
      if (host == 'overlay') {
        page = DesktopProfilePresentationScope(
          presentation: DesktopProfilePresentation.communityOverlay,
          child: page,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider<ThemeProvider>.value(
            value: theme,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: brightness == Brightness.dark
                  ? theme.darkTheme
                  : theme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: ColoredBox(
                  color: KubusColorRoles.of(context).ground,
                  child: child,
                ),
              ),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => page),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (state == 'failed') load.completeError(StateError('synthetic'));
      if (state == 'missing') load.complete(const PublicEntityNotFound());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final boundary =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    for (final state in ['loading', 'failed', 'missing']) {
      for (final brightness in Brightness.values) {
        for (final size in const [
          Size(390, 844),
          Size(900, 900),
          Size(1440, 900),
        ]) {
          await shoot('$state-${size.width.toInt()}-${brightness.name}',
              size: size, brightness: brightness, state: state);
        }
      }
      await shoot('$state-overlay-1440',
          size: const Size(1440, 900),
          brightness: Brightness.light,
          state: state,
          host: 'overlay');
      await shoot('$state-320-text2-sl',
          size: const Size(320, 700),
          brightness: Brightness.light,
          state: state,
          locale: 'sl',
          scale: 2);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.reset();
  }, skip: !run);
}
