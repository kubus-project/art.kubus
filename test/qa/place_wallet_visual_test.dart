import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:art_kubus/widgets/auth/contextual_activation_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

class _DeniedLocation extends Fake implements WalkingLocationApi {
  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) async =>
      const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.permissionDenied,
      );

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      const Stream<WalkingLocationFix>.empty();
}

Future<void> _saveFrame(
  WidgetTester tester, {
  required GlobalKey boundaryKey,
  required Directory folder,
  required String name,
}) async {
  await tester.runAsync(() async {
    final boundary = boundaryKey.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('${folder.path}${Platform.pathSeparator}$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  final frameRoot = Platform.environment['KUBUS_PLACE_FRAMES'];

  testWidgets(
    'place wallet sheet and store map frames',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      // The surface keeps the error reporter; a failing expect needs it back.
      final reporter = FlutterError.onError;
      // The phone map listens to a compass the test machine does not have.
      tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('hemanthraj/flutter_compass'),
        MockStreamHandler.inline(onListen: (_, __) {}),
      );
      await tester.runAsync(QaFontLoader.ensureLoaded);
      final folder = Directory(frameRoot!)..createSync(recursive: true);

      for (final size in const <Size>[Size(390, 844), Size(1440, 900)]) {
        for (final language in const <String>['en', 'sl']) {
          for (final brightness in Brightness.values) {
            final key = GlobalKey();
            final locale = Locale(language);
            final errors = await pumpProductSurface(
              tester,
              size: size,
              locale: locale,
              brightness: brightness,
              builder: (_, child) => RepaintBoundary(
                key: key,
                child: child ?? const SizedBox.shrink(),
              ),
              child: Scaffold(
                body: Center(
                  child: Builder(
                    builder: (context) => TextButton(
                      onPressed: () async {
                        final l10n = AppLocalizations.of(context)!;
                        await showContextualActivationSheet(
                          context,
                          actionType: PendingActionType.addMarker,
                          targetType: PendingActionTargetType.marker,
                          fallbackActionLabel: l10n.mapAddMapMarkerTooltip,
                          body: l10n.mapAddPlaceGateWalletNote,
                        );
                      },
                      child: const Text('add a place'),
                    ),
                  ),
                ),
              ),
            );
            FlutterError.onError = reporter;
            expect(errors, isEmpty);
            await tester.tap(find.text('add a place'));
            await tester.pumpAndSettle();
            await _saveFrame(
              tester,
              boundaryKey: key,
              folder: folder,
              name: 'sheet-${size.width.toInt()}-$language-${brightness.name}',
            );
            await tester.pumpWidget(const SizedBox.shrink());
          }
        }
      }

      for (final language in const <String>['en', 'sl']) {
        for (final brightness in Brightness.values) {
          final key = GlobalKey();
          final locale = Locale(language);
          final errors = await pumpProductSurface(
            tester,
            size: const Size(320, 844),
            locale: locale,
            brightness: brightness,
            textScale: 2,
            // The sheet is its own route: the scale has to sit above the
            // navigator to reach it.
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: RepaintBoundary(
                key: key,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
            child: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () async {
                      final l10n = AppLocalizations.of(context)!;
                      await showContextualActivationSheet(
                        context,
                        actionType: PendingActionType.addMarker,
                        targetType: PendingActionTargetType.marker,
                        fallbackActionLabel: l10n.mapAddMapMarkerTooltip,
                        body: l10n.mapAddPlaceGateWalletNote,
                      );
                    },
                    child: const Text('add a place'),
                  ),
                ),
              ),
            ),
          );
          FlutterError.onError = reporter;
          expect(errors, isEmpty);
          await tester.tap(find.text('add a place'));
          await tester.pumpAndSettle();
          await _saveFrame(
            tester,
            boundaryKey: key,
            folder: folder,
            name: 'sheet-320-$language-${brightness.name}-text2',
          );
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }

      if (AppConfig.web3Enabled) return;
      SharedPreferences.setMockInitialValues(<String, Object>{});
      for (final size in const <Size>[Size(390, 844), Size(1440, 900)]) {
        final key = GlobalKey();
        final phone = size.width < 700;
        final errors = await pumpProductSurface(
          tester,
          size: size,
          builder: (_, child) => RepaintBoundary(
            key: key,
            child: child ?? const SizedBox.shrink(),
          ),
          extraProviders: [
            ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
            ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
            ChangeNotifierProvider(create: (_) => WalkingNavigationProvider()),
            ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
            Provider<TileProviders>(
              create: (context) => TileProviders(context.read<ThemeProvider>()),
              dispose: (_, value) => value.dispose(),
            ),
          ],
          child: phone
              ? MapScreen(
                  initialZoom: 13,
                  walkingLocationApi: _DeniedLocation(),
                )
              : DesktopMapScreen(
                  initialZoom: 13,
                  walkingLocationApi: _DeniedLocation(),
                ),
        );
        FlutterError.onError = reporter;
        expect(errors, isEmpty);
        await _saveFrame(
          tester,
          boundaryKey: key,
          folder: folder,
          name: 'store-map-${size.width.toInt()}',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 6));
      }
    },
    // Set KUBUS_PLACE_FRAMES to write the place and store map frames.
    skip: frameRoot == null || frameRoot.trim().isEmpty,
  );
}
