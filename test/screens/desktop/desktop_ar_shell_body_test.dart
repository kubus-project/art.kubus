import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/art/ar_loading_overlay.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/desktop_rail_harness.dart';

const _loadingScrollKey = ArLoadingLayout.scrollKey;
const _drawingStatusGap = 24.0;
const _statusLineGap = 2.0;

const _arBodySizes = <Size>[
  Size(360, 640),
  Size(390, 844),
  Size(844, 390),
  Size(1440, 900),
  Size(1024, 700),
];

void _expectPaintedInsideBody(
  WidgetTester tester,
  Finder text,
  Rect bodyRect,
) {
  expect(text, findsOneWidget);
  final rect = tester.getRect(text);
  expect(rect.left, greaterThanOrEqualTo(bodyRect.left));
  expect(rect.top, greaterThanOrEqualTo(bodyRect.top));
  expect(rect.right, lessThanOrEqualTo(bodyRect.right));
  expect(rect.bottom, lessThanOrEqualTo(bodyRect.bottom));
  expect(tester.renderObject<RenderParagraph>(text).debugNeedsPaint, isFalse);
}

void main() {
  for (final size in _arBodySizes) {
    for (final language in ['en', 'sl']) {
      for (final textScale in const [1.0, 1.3]) {
        testWidgets(
          'AR loading copy fits $size $language text $textScale',
          (tester) async {
            final errors = <String>[];
            final previousOnError = FlutterError.onError;
            FlutterError.onError = (details) {
              errors.add(details.exceptionAsString());
            };
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);
            final themeProvider = ThemeProvider();
            try {
              await tester.pumpWidget(
                ChangeNotifierProvider<ThemeProvider>.value(
                  value: themeProvider,
                  child: MaterialApp(
                    theme: themeProvider.lightTheme,
                    locale: Locale(language),
                    localizationsDelegates:
                        AppLocalizations.localizationsDelegates,
                    supportedLocales: AppLocalizations.supportedLocales,
                    home: MediaQuery(
                      data: MediaQueryData(
                        size: size,
                        textScaler: TextScaler.linear(textScale),
                      ),
                      child: SizedBox.fromSize(
                        size: size,
                        child: const ArLoadingOverlay(isARReady: false),
                      ),
                    ),
                  ),
                ),
              );

              final loading = find.byType(AppLoading);
              expect(loading, findsOneWidget);
              final overlay = find.byType(ArLoadingOverlay);
              final l10n = AppLocalizations.of(tester.element(overlay))!;
              final bodyRect = tester.getRect(overlay);
              final titleFinder = find.text(l10n.arInitializingTitle);
              final statusFinder = find.text(l10n.arSettingUpStatus);
              _expectPaintedInsideBody(tester, titleFinder, bodyRect);
              _expectPaintedInsideBody(tester, statusFinder, bodyRect);
              expect(find.byKey(_loadingScrollKey), findsNothing);

              final loadingRect = tester.getRect(loading);
              final titleRect = tester.getRect(titleFinder);
              final statusRect = tester.getRect(statusFinder);
              expect(loadingRect.left, bodyRect.left);
              expect(loadingRect.top, bodyRect.top);
              expect(loadingRect.right, bodyRect.right);
              expect(loadingRect.bottom + _drawingStatusGap, titleRect.top);
              expect(titleRect.bottom + _statusLineGap, statusRect.top);
              expect(statusRect.bottom, bodyRect.bottom);
              expect(
                loadingRect.height,
                closeTo(
                  bodyRect.height -
                      titleRect.height -
                      _statusLineGap -
                      statusRect.height -
                      _drawingStatusGap,
                  0.01,
                ),
              );

              if (textScale == 1.0 && size == const Size(390, 844)) {
                expect(loadingRect, const Rect.fromLTRB(0, 0, 390, 780));
              }
              if (textScale == 1.0 && size == const Size(1440, 900)) {
                expect(loadingRect, const Rect.fromLTRB(0, 0, 1440, 836));
              }
              expect(
                errors,
                isEmpty,
                reason: 'AR loading layout overflowed at $size '
                    '($language, $textScale):\n${errors.join('\n')}',
              );
              await tester.pumpWidget(const SizedBox.shrink());
            } finally {
              FlutterError.onError = previousOnError;
            }
          },
        );
      }
    }
  }

  testWidgets(
    'AR status copy scrolls when it alone exceeds the 844x390 body at 200%',
    (tester) async {
      final errors = <String>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        errors.add(details.exceptionAsString());
      };
      const size = Size(844, 390);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final lines = List<ArLoadingStatusLine>.generate(
        16,
        (index) => ArLoadingStatusLine(
          text: index == 15 ? 'Final AR status line' : 'AR status line $index',
          style: const TextStyle(fontSize: 18),
        ),
      );
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(2.0),
              ),
              child: SizedBox.fromSize(
                size: size,
                child: ArLoadingLayout(
                  drawing: const AppLoading(),
                  statusLines: lines,
                ),
              ),
            ),
          ),
        );

        expect(find.byKey(_loadingScrollKey), findsOneWidget);
        expect(find.byType(AppLoading), findsNothing);
        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(_loadingScrollKey),
            matching: find.byType(Scrollable),
          ),
        );
        expect(scrollable.position.maxScrollExtent, greaterThan(0));
        final lastLine = find.text('Final AR status line');
        expect(tester.getRect(lastLine).bottom, greaterThan(size.height));

        await tester.drag(find.byKey(_loadingScrollKey), const Offset(0, -900));
        await tester.pumpAndSettle();
        _expectPaintedInsideBody(tester, lastLine, Offset.zero & size);
        expect(errors, isEmpty, reason: errors.join('\n'));
      } finally {
        FlutterError.onError = previousOnError;
      }
    },
  );

  for (final size in const [Size(1440, 900), Size(1024, 700)]) {
    for (final language in ['en', 'sl']) {
      for (final textScale in const [1.0, 1.3]) {
        testWidgets(
          'unsupported AR body fits real desktop shell $size $language text $textScale',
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
                textScale: textScale,
                initialIndex: 0,
                signedIn: false,
                run: () async {
                  railScope(tester).openPlace!(KubusPlace.ar);
                  await tester.pump();
                  final loading = find.byType(AppLoading);
                  expect(loading, findsOneWidget);
                  final overlay = find.byType(ArLoadingOverlay);
                  final l10n = AppLocalizations.of(tester.element(overlay))!;
                  final title = find.text(l10n.arInitializingTitle);
                  final status = find.text(l10n.arSettingUpStatus);
                  final arBody = tester.getRect(overlay);
                  _expectPaintedInsideBody(tester, title, arBody);
                  _expectPaintedInsideBody(tester, status, arBody);
                  expect(find.byKey(_loadingScrollKey), findsNothing);
                  final loadingRect = tester.getRect(loading);
                  expect(
                    loadingRect.left,
                    arBody.left,
                  );
                  expect(loadingRect.top, arBody.top);
                  expect(loadingRect.right, arBody.right);
                  expect(
                    loadingRect.bottom + _drawingStatusGap,
                    tester.getTopLeft(title).dy,
                  );
                  expect(
                    tester.getBottomLeft(title).dy + _statusLineGap,
                    tester.getTopLeft(status).dy,
                  );
                  expect(tester.getBottomLeft(status).dy, arBody.bottom);
                  await tester.pumpAndSettle();

                  final arScreen = find.byType(ARScreen);
                  expect(arScreen, findsOneWidget);
                  final screenL10n =
                      AppLocalizations.of(tester.element(arScreen))!;
                  expect(find.text(screenL10n.arUnsupportedHeading),
                      findsOneWidget);
                },
              );
              expect(
                errors,
                isEmpty,
                reason:
                    'unsupported-camera AR must fit inside the real desktop '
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
  }

  testWidgets('leaving Map removes its tutorial coordinator', (tester) async {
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
          final overlay = TutorialOverlayScope.maybeOf(mapContext)!;
          expect(overlay.driver, isNotNull);

          railScope(tester).openPlace!(KubusPlace.ar);
          await tester.pumpAndSettle();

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
