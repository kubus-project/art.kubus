import 'package:art_kubus/features/map/tutorial/map_tutorial_coordinator.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/desktop_rail_harness.dart';

void main() {
  for (final size in const [Size(1440, 900), Size(1024, 700)]) {
    for (final language in ['en', 'sl']) {
      testWidgets(
        'unsupported AR body fits real desktop shell $size $language',
        (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          final errors = <String>[];
          final previousOnError = FlutterError.onError;
          FlutterError.onError = (details) {
            final location = RegExp(r'lib/[\w/]+\.dart:\d+:\d+')
                .firstMatch(details.toString())
                ?.group(0);
            errors.add(location == null
                ? details.exceptionAsString()
                : '${details.exceptionAsString()} @$location');
          };
          try {
            await withRail(
              tester,
              size: size,
              locale: Locale(language),
              brightness: Brightness.light,
              initialIndex: 0,
              signedIn: false,
              run: () async {
                railScope(tester).openPlace!(KubusPlace.ar);
                await tester.pump();
                final loading = find.byType(AppLoading);
                expect(loading, findsOneWidget);
                expect(
                  tester.getSize(loading).height,
                  lessThan(size.height),
                  reason: 'AR loading artwork must use its bounded shell '
                      'height at $size ($language)',
                );
                await tester.pumpAndSettle();

                final arScreen = find.byType(ARScreen);
                expect(arScreen, findsOneWidget);
                final l10n = AppLocalizations.of(tester.element(arScreen))!;
                expect(find.text(l10n.arNotSupportedTitle), findsOneWidget);
              },
            );
            expect(
              errors,
              isEmpty,
              reason: 'unsupported-camera AR must fit inside the real desktop '
                  'shell at $size ($language):\n${errors.join('\n')}',
            );
          } finally {
            FlutterError.onError = previousOnError;
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );
    }
  }

  testWidgets('leaving Map discards its pending tutorial start',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final errors = <String>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.toString());
    };
    try {
      await withRail(
        tester,
        size: const Size(1440, 900),
        locale: const Locale('en'),
        brightness: Brightness.light,
        initialIndex: 1,
        signedIn: false,
        run: () async {
          expect(find.byType(DesktopMapScreen), findsOneWidget);
          final mapContext = tester.element(find.byType(DesktopMapScreen));
          final overlay = TutorialOverlayScope.of(mapContext);
          expect(overlay.driver, isNotNull);

          // Start the Map place's own tutorial while leaving it immediately.
          final pendingStart =
              (overlay.driver! as MapTutorialCoordinator).maybeStart();
          railScope(tester).openPlace!(KubusPlace.ar);
          await tester.pumpAndSettle();
          await pendingStart;

          expect(find.byType(DesktopMapScreen), findsNothing);
          expect(find.byType(ARScreen), findsOneWidget);
          expect(overlay.driver, isNull);
        },
      );
      expect(errors, isEmpty, reason: errors.join('\n'));
    } finally {
      FlutterError.onError = previousOnError;
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
