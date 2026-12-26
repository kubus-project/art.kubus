import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_cover_placement_screen.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image_lib;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';

Widget _withIslandProviders(Widget child) => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
      ],
      child: child,
    );

Uint8List _frameSource() {
  final image = image_lib.Image(width: 1920, height: 1080);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final backRidge = 470 +
          (math.sin(x / 175) * 35).round() +
          (math.sin(x / 53) * 18).round();
      final nearRidge = 675 +
          (math.sin(x / 230) * 30).round() +
          (math.sin(x / 81) * 14).round();
      final sunX = x - 1510;
      final sunY = y - 205;
      final isSun = sunX * sunX + sunY * sunY < 74 * 74;
      if (isSun) {
        image.setPixelRgb(x, y, 246, 191, 71);
      } else if (y >= nearRidge) {
        image.setPixelRgb(x, y, 44, 104, 79);
      } else if (y >= backRidge) {
        image.setPixelRgb(x, y, 91, 135, 117);
      } else {
        image.setPixelRgb(x, y, 111, 177, 219);
      }
    }
  }
  return Uint8List.fromList(image_lib.encodeJpg(image, quality: 90));
}

/// The picture is read, turned and cropped in a second isolate, which the
/// test clock does not move.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  final output = Platform.environment['KUBUS_COVER_FRAMES'];

  testWidgets(
    'writes placement frames at 390 and 1440 with themes, safe area, and Slovene',
    (tester) async {
      addTearDown(tester.view.reset);
      final directory = Directory(output!);
      directory.createSync(recursive: true);
      final source = _frameSource();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final themeProvider = ThemeProvider();
      addTearDown(themeProvider.dispose);

      Future<void> renderFrame(
        double width,
        Locale locale,
        Brightness brightness,
        bool showSafeArea,
      ) async {
        final height = width == 390 ? 1500.0 : 1100.0;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, height);
        // A new screen per frame: the safe-area switch must start off.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(_withIslandProviders(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: themeProvider.lightTheme,
          darkTheme: themeProvider.darkTheme,
          themeMode:
              brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          home: RepaintBoundary(
            key: const Key('profile_cover_frame'),
            child: ProfileCoverPlacementScreen(
              bytes: source,
              fileName: 'frame.jpg',
              portraitBuilder: (size) => AvatarWidget(
                wallet: '',
                subjectId: 'cover-frame-default',
                radius: size / 2,
                margin: 2,
                fetchMissingAvatar: false,
                enableProfileNavigation: false,
                showStatusIndicator: false,
                speakInitials: false,
              ),
              onUseCover: (_, __, ___) async => true,
            ),
          ),
        )));
        await _settle(tester);
        final portraits = find.byType(DefaultPortrait);
        expect(portraits, findsNWidgets(2));
        for (final portrait in tester.widgetList<DefaultPortrait>(portraits)) {
          expect(portrait.margin, 2);
        }

        final phoneRect = tester.getRect(
          find.byKey(const Key('profile_cover_view_phone')),
        );
        final desktopRect = tester.getRect(
          find.byKey(const Key('profile_cover_view_desktop')),
        );
        if (width == 1440) {
          expect(desktopRect.left, closeTo(144, 1));
          expect(desktopRect.width, closeTo(832, 1));
          expect(phoneRect.left, closeTo(1010, 1));
          expect(phoneRect.width, closeTo(390, 1));
        } else {
          expect(phoneRect.left, closeTo(21, 1));
          expect(phoneRect.width, closeTo(254, 1));
          expect(desktopRect.left, closeTo(21, 1));
          expect(desktopRect.width, closeTo(348, 1));
        }

        if (showSafeArea) {
          await tester.tap(
            find.byKey(const Key('profile_cover_safe_area')),
          );
          await _settle(tester);
        }
        expect(
          tester
              .widget<KubusCheckSquare>(
                find.byKey(const Key('profile_cover_safe_area_square')),
              )
              .value,
          showSafeArea,
        );
        expect(
          find.byKey(const Key('profile_cover_view_phone_safe_area')),
          showSafeArea ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(const Key('profile_cover_view_desktop_safe_area')),
          showSafeArea ? findsOneWidget : findsNothing,
        );

        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('profile_cover_frame')),
        );
        final (image, data) = (await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          return (
            image,
            await image.toByteData(format: ui.ImageByteFormat.png),
          );
        }))!;
        final suffix = locale.languageCode == 'sl'
            ? '${width.toInt()}-sl'
            : '${width.toInt()}-'
                '${brightness == Brightness.dark ? 'dark' : 'light'}-'
                '${showSafeArea ? 'safe' : 'plain'}';
        File(
          '${directory.path}${Platform.pathSeparator}$suffix.png',
        ).writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      }

      for (final width in [390.0, 1440.0]) {
        for (final brightness in Brightness.values) {
          for (final showSafeArea in [false, true]) {
            await renderFrame(
              width,
              const Locale('en'),
              brightness,
              showSafeArea,
            );
          }
        }
      }
      for (final width in [390.0, 1440.0]) {
        await renderFrame(width, const Locale('sl'), Brightness.light, false);
      }
      tester.view.reset();
    },
    // Set KUBUS_COVER_FRAMES to write the review frames.
    skip: output == null || output.isEmpty,
  );
}
