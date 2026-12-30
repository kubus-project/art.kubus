import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/map/tutorial/kubus_map_tutorial_overlay.dart';
import 'package:art_kubus/widgets/tutorial/interactive_tutorial_overlay.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets(
        'the mounted guide states marker meaning in ${locale.languageCode}',
        (tester) async {
      final l10n = lookupAppLocalizations(locale);
      final targetKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Stack(
              children: [
                Center(child: SizedBox(key: targetKey, width: 48, height: 48)),
                KubusMapTutorialOverlay(
                  visible: true,
                  steps: <TutorialStepDefinition>[
                    TutorialStepDefinition(
                      targetKey: targetKey,
                      title: l10n.mapTutorialStepMarkersTitle,
                      body: l10n.mapTutorialStepMarkersBody,
                    ),
                  ],
                  currentIndex: 0,
                  onNext: () {},
                  onBack: () {},
                  onSkip: () {},
                  skipLabel: l10n.commonSkip,
                  backLabel: l10n.commonBack,
                  nextLabel: l10n.commonNext,
                  doneLabel: l10n.commonDone,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text(l10n.mapTutorialStepMarkersBody), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('KubusMapTutorialOverlay routes next/skip callbacks',
      (tester) async {
    final targetKey = GlobalKey();
    var nextTapped = 0;
    var skipTapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              SizedBox(
                key: targetKey,
                width: 40,
                height: 40,
              ),
              KubusMapTutorialOverlay(
                visible: true,
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: targetKey,
                    title: 'Title',
                    body: 'Body',
                  ),
                ],
                currentIndex: 0,
                onNext: () => nextTapped += 1,
                onBack: () {},
                onSkip: () => skipTapped += 1,
                skipLabel: 'Skip',
                backLabel: 'Back',
                nextLabel: 'Next',
                doneLabel: 'Done',
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.tap(find.text('Skip'));
    await tester.pump();

    expect(nextTapped, 1);
    expect(skipTapped, 1);
  });

  testWidgets('KubusMapTutorialOverlay tolerates missing target render context',
      (tester) async {
    final detachedTargetKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KubusMapTutorialOverlay(
            visible: true,
            steps: <TutorialStepDefinition>[
              TutorialStepDefinition(
                targetKey: detachedTargetKey,
                title: 'Title',
                body: 'Body',
              ),
            ],
            currentIndex: 0,
            onNext: () {},
            onBack: () {},
            onSkip: () {},
            skipLabel: 'Skip',
            backLabel: 'Back',
            nextLabel: 'Next',
            doneLabel: 'Done',
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'KubusMapTutorialOverlay blocks map taps outside tutorial controls and highlight',
      (tester) async {
    final targetKey = GlobalKey();
    var backgroundTapCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => backgroundTapCount += 1,
                  child: const SizedBox.expand(),
                ),
              ),
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 40,
                  height: 40,
                ),
              ),
              KubusMapTutorialOverlay(
                visible: true,
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: targetKey,
                    title: 'Title',
                    body: 'Body',
                  ),
                ],
                currentIndex: 0,
                onNext: () {},
                onBack: () {},
                onSkip: () {},
                skipLabel: 'Skip',
                backLabel: 'Back',
                nextLabel: 'Next',
                doneLabel: 'Done',
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 300));
    await tester.pump();

    expect(backgroundTapCount, 0);
  });

  testWidgets('KubusMapTutorialOverlay highlighted target tap invokes action',
      (tester) async {
    final targetKey = GlobalKey();
    var targetTapCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 40,
                  height: 40,
                ),
              ),
              KubusMapTutorialOverlay(
                visible: true,
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: targetKey,
                    title: 'Title',
                    body: 'Body',
                    onTargetTap: () => targetTapCount += 1,
                    advanceOnTargetTap: false,
                  ),
                ],
                currentIndex: 0,
                onNext: () {},
                onBack: () {},
                onSkip: () {},
                skipLabel: 'Skip',
                backLabel: 'Back',
                nextLabel: 'Next',
                doneLabel: 'Done',
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byKey(targetKey)));
    await tester.pump();
    await tester.pump();

    expect(targetTapCount, 1);
  });

  testWidgets('descriptive map-sized target tap does not dismiss',
      (tester) async {
    final mapTargetKey = GlobalKey();
    var nextTapped = 0;
    var skipTapped = 0;
    var backgroundTapCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => backgroundTapCount += 1,
                  child: SizedBox.expand(key: mapTargetKey),
                ),
              ),
              KubusMapTutorialOverlay(
                visible: true,
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: mapTargetKey,
                    title: 'Map overview',
                    body: 'Body',
                  ),
                ],
                currentIndex: 0,
                onNext: () => nextTapped += 1,
                onBack: () {},
                onSkip: () => skipTapped += 1,
                skipLabel: 'Skip',
                backLabel: 'Back',
                nextLabel: 'Next',
                doneLabel: 'Done',
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(40, 300));
    await tester.pump();
    await tester.pump();

    expect(backgroundTapCount, 0);
    expect(nextTapped, 0);
    expect(skipTapped, 0);
    expect(find.byKey(InteractiveTutorialOverlay.tooltipKey), findsOneWidget);
  });

  testWidgets(
      'tutorial card fits 320px at 200 percent text without covering target',
      (tester) async {
    final targetKey = GlobalKey();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  key: targetKey,
                  left: 128,
                  top: 620,
                  width: 48,
                  height: 48,
                  child: const ColoredBox(color: Colors.blue),
                ),
                KubusMapTutorialOverlay(
                  visible: true,
                  steps: <TutorialStepDefinition>[
                    TutorialStepDefinition(
                      targetKey: targetKey,
                      title: 'Map overview',
                      body:
                          'Learn how the map, nearby works, filters and search fit together.',
                    ),
                  ],
                  currentIndex: 0,
                  onNext: () {},
                  onBack: () {},
                  onSkip: () {},
                  skipLabel: 'Skip',
                  backLabel: 'Back',
                  nextLabel: 'Next',
                  doneLabel: 'Done',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    final card = find.byKey(InteractiveTutorialOverlay.tooltipKey);
    expect(card, findsOneWidget);
    expect(find.byType(KubusSquareButton), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(
      tester.getRect(card).overlaps(tester.getRect(find.byKey(targetKey))),
      isFalse,
    );
    expect(
      tester.widget<Text>(find.text('Skip')).style?.decoration,
      TextDecoration.underline,
    );
    expect(tester.takeException(), isNull);
  });
}
