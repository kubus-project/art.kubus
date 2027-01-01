import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/widgets/tutorial/interactive_tutorial_overlay.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';

import '../../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets(
      'a card about the whole map stands clear of the search, at 1.3x too',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final l10n = AppLocalizationsSl();
    for (var index = 0; index < 2; index += 1) {
      final searchKey = GlobalKey();
      final mapKey = GlobalKey();
      final steps = <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: mapKey,
          title: l10n.mapTutorialStepMapTitle,
          body: l10n.mapTutorialStepMapBody,
        ),
        TutorialStepDefinition(
          targetKey: mapKey,
          title: l10n.mapTutorialStepMarkersTitle,
          body: l10n.mapTutorialStepMarkersBody,
        ),
      ];
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('sl'),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: Stack(
                children: <Widget>[
                  Positioned.fill(child: SizedBox(key: mapKey)),
                  Positioned(
                    left: 21,
                    right: 21,
                    top: 72,
                    child: SizedBox(key: searchKey, height: 48),
                  ),
                  InteractiveTutorialOverlay(
                    steps: steps,
                    currentIndex: index,
                    onNext: () {},
                    onBack: () {},
                    onSkip: () {},
                    skipLabel: 'Preskoči',
                    backLabel: 'Nazaj',
                    nextLabel: 'Naprej',
                    doneLabel: 'Končano',
                  ),
                ],
              ),
            ),
          ),
        ),
      ));
      // The target has a size only after its own first frame.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final search = tester.getRect(find.byKey(searchKey));
      final card = tester.getRect(
        find.byKey(InteractiveTutorialOverlay.tooltipKey),
      );
      expect(card.top, greaterThanOrEqualTo(search.bottom + 13));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'whole-map tour goes above the middle on a low phone and clears the wide path',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(bottom: 80);
    addTearDown(tester.view.reset);
    final l10n = AppLocalizationsSl();
    Future<Rect> cardAt(Size size) async {
      tester.view.physicalSize = size;
      final mapKey = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('sl'),
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(child: SizedBox(key: mapKey)),
              InteractiveTutorialOverlay(
                steps: [
                  TutorialStepDefinition(
                    targetKey: mapKey,
                    title: l10n.mapTutorialStepMapTitle,
                    body: l10n.mapTutorialStepMapBody,
                  ),
                ],
                currentIndex: 0,
                onNext: () {},
                onBack: () {},
                onSkip: () {},
                skipLabel: 'Preskoči',
                backLabel: 'Nazaj',
                nextLabel: 'Naprej',
                doneLabel: 'Končano',
              ),
            ],
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return tester.getRect(
        find.byKey(InteractiveTutorialOverlay.tooltipKey),
      );
    }

    final phoneCard = await cardAt(const Size(360, 640));
    expect(phoneCard.top, lessThan(24));
    expect(phoneCard.bottom, lessThan(320));

    final wideCard = await cardAt(const Size(1100, 900));
    expect(wideCard.right, lessThanOrEqualTo(1100 - 377 + 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'InteractiveTutorialOverlay blocks background gestures while visible',
      (tester) async {
    int tapCount = 0;
    int panCount = 0;
    int scaleCount = 0;
    int signalCount = 0;
    final targetKey = GlobalKey();

    final steps = <TutorialStepDefinition>[
      TutorialStepDefinition(
        targetKey: targetKey,
        title: 'Step title',
        body: 'Step body',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerSignal: (_) => signalCount += 1,
                  onPointerMove: (_) => panCount += 1,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => tapCount += 1,
                    onScaleUpdate: (_) => scaleCount += 1,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 40,
                  height: 40,
                ),
              ),
              InteractiveTutorialOverlay(
                steps: steps,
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

    await tester.dragFrom(const Offset(120, 120), const Offset(80, 0));
    await tester.pump();

    final gesture1 = await tester.startGesture(
      const Offset(120, 120),
      pointer: 1,
    );
    final gesture2 = await tester.startGesture(
      const Offset(200, 120),
      pointer: 2,
    );
    await tester.pump();
    await gesture1.moveTo(const Offset(100, 120));
    await gesture2.moveTo(const Offset(220, 120));
    await tester.pump();
    await gesture1.up();
    await gesture2.up();

    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(120, 120),
        scrollDelta: Offset(0, 24),
      ),
    );
    await tester.pump();

    await tester.tapAt(const Offset(5, 5));
    await tester.pump();

    expect(find.byKey(InteractiveTutorialOverlay.modalPointerGateKey),
        findsOneWidget);
    expect(tapCount, 0);
    expect(panCount, 0);
    expect(scaleCount, 0);
    expect(signalCount, 0);
  });

  testWidgets(
      'InteractiveTutorialOverlay exposes Skip, Back, Next, and Done controls',
      (tester) async {
    int nextCount = 0;
    int backCount = 0;
    int skipCount = 0;
    final targetKey = GlobalKey();

    final steps = <TutorialStepDefinition>[
      TutorialStepDefinition(
        targetKey: targetKey,
        title: 'Step 1',
        body: 'Step body 1',
      ),
      const TutorialStepDefinition(
        title: 'Step 2',
        body: 'Step body 2',
      ),
    ];

    Future<void> pumpOverlay({required int currentIndex}) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Center(
                  child: SizedBox(
                    key: targetKey,
                    width: 48,
                    height: 48,
                  ),
                ),
                InteractiveTutorialOverlay(
                  steps: steps,
                  currentIndex: currentIndex,
                  onNext: () => nextCount += 1,
                  onBack: () => backCount += 1,
                  onSkip: () => skipCount += 1,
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
    }

    await pumpOverlay(currentIndex: 0);
    await tester.pumpAndSettle();

    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Back'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.tap(find.text('Skip'));
    await tester.pump();

    expect(nextCount, 1);
    expect(skipCount, 1);
    expect(backCount, 0);

    await pumpOverlay(currentIndex: 1);
    await tester.pumpAndSettle();

    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pump();

    expect(nextCount, 2);
    expect(skipCount, 1);
    expect(backCount, 1);
  });

  testWidgets(
      'InteractiveTutorialOverlay defers target actions without auto-advancing',
      (tester) async {
    int targetTapCount = 0;
    int nextCount = 0;
    final firstTargetKey = GlobalKey();

    final steps = <TutorialStepDefinition>[
      TutorialStepDefinition(
        targetKey: firstTargetKey,
        title: 'Step 1',
        body: 'Body 1',
        onTargetTap: () => targetTapCount += 1,
      ),
      const TutorialStepDefinition(
        title: 'Step 2',
        body: 'Body 2',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: firstTargetKey,
                  width: 48,
                  height: 48,
                ),
              ),
              InteractiveTutorialOverlay(
                steps: steps,
                currentIndex: 0,
                onNext: () => nextCount += 1,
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

    final targetCenter = tester.getCenter(find.byKey(firstTargetKey));
    await tester.tapAt(targetCenter);

    // Deferred until the next frame.
    expect(targetTapCount, 0);
    expect(nextCount, 0);

    await tester.pump();
    await tester.pump();
    expect(targetTapCount, 1);
    expect(nextCount, 0);
  });

  for (final (size, scale) in const [
    (Size(844, 390), 1.0),
    (Size(667, 375), 1.0),
    (Size(640, 320), 1.0),
    (Size(667, 375), 2.0),
  ]) {
    testWidgets(
        'a phone held sideways keeps the way on in the card '
        '(${size.width.toInt()}x${size.height.toInt()}, ${scale}x)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final l10n = AppLocalizationsSl();
      final mapKey = GlobalKey();
      var went = 0;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('sl'),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Stack(children: [
                Positioned.fill(child: SizedBox(key: mapKey)),
                InteractiveTutorialOverlay(
                  steps: [
                    TutorialStepDefinition(
                      targetKey: mapKey,
                      title: l10n.mapTutorialStepMapTitle,
                      body: l10n.mapTutorialStepMapBody,
                    ),
                  ],
                  currentIndex: 0,
                  onNext: () => went++,
                  onBack: () {},
                  onSkip: () {},
                  skipLabel: 'Preskoči',
                  backLabel: 'Nazaj',
                  nextLabel: 'Naprej',
                  doneLabel: 'Končano',
                ),
              ]),
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);

      final next = find.text('Končano');
      // With large text all of the card scrolls.
      if (scale > 1) {
        await tester.ensureVisible(next);
        await tester.pump();
      } else {
        expect(find.text('Preskoči').hitTestable(), findsOneWidget);
      }
      expect(next.hitTestable(), findsOneWidget);
      expect(
          tester
              .getRect(find.byKey(InteractiveTutorialOverlay.tooltipKey))
              .contains(tester.getCenter(next)),
          isTrue);
      await tester.tap(next);
      expect(went, 1);
    });
  }

  testWidgets('descriptive highlight tap does not advance', (tester) async {
    int nextCount = 0;
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 48,
                  height: 48,
                ),
              ),
              InteractiveTutorialOverlay(
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: targetKey,
                    title: 'Step 1',
                    body: 'Body 1',
                  ),
                  const TutorialStepDefinition(
                    title: 'Step 2',
                    body: 'Body 2',
                  ),
                ],
                currentIndex: 0,
                onNext: () => nextCount += 1,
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

    expect(nextCount, 0);
    expect(
      find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey),
      findsNothing,
    );
  });

  testWidgets('explicit target advance calls onNext once', (tester) async {
    int nextCount = 0;
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 48,
                  height: 48,
                ),
              ),
              InteractiveTutorialOverlay(
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: targetKey,
                    title: 'Step 1',
                    body: 'Body 1',
                    advanceOnTargetTap: true,
                  ),
                  const TutorialStepDefinition(
                    title: 'Step 2',
                    body: 'Body 2',
                  ),
                ],
                currentIndex: 0,
                onNext: () => nextCount += 1,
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

    expect(nextCount, 1);
  });

  testWidgets('last-step target tap does not dismiss by default',
      (tester) async {
    int nextCount = 0;
    int skipCount = 0;
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 48,
                  height: 48,
                ),
              ),
              InteractiveTutorialOverlay(
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: targetKey,
                    title: 'Only step',
                    body: 'Body',
                    advanceOnTargetTap: true,
                  ),
                ],
                currentIndex: 0,
                onNext: () => nextCount += 1,
                onBack: () {},
                onSkip: () => skipCount += 1,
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

    expect(nextCount, 0);
    expect(skipCount, 0);
    expect(find.byKey(InteractiveTutorialOverlay.tooltipKey), findsOneWidget);
  });

  testWidgets('shows fallback tooltip when target geometry is unavailable',
      (tester) async {
    final detachedTargetKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InteractiveTutorialOverlay(
            steps: <TutorialStepDefinition>[
              TutorialStepDefinition(
                targetKey: detachedTargetKey,
                title: 'Step',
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

    await tester.pump();

    expect(
        find.byKey(InteractiveTutorialOverlay.overlayRootKey), findsOneWidget);
    expect(find.byKey(InteractiveTutorialOverlay.tooltipKey), findsOneWidget);
    expect(find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps rendering when target disappears after valid geometry',
      (tester) async {
    final targetKey = GlobalKey();
    late StateSetter setHarnessState;
    var showTarget = true;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setHarnessState = setState;
              return Stack(
                children: [
                  if (showTarget)
                    Center(
                      child: SizedBox(
                        key: targetKey,
                        width: 48,
                        height: 48,
                      ),
                    ),
                  InteractiveTutorialOverlay(
                    steps: <TutorialStepDefinition>[
                      TutorialStepDefinition(
                        targetKey: targetKey,
                        title: 'Step',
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
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byKey(InteractiveTutorialOverlay.tooltipKey), findsOneWidget);

    setHarnessState(() => showTarget = false);
    await tester.pump();
    await tester.pump();

    expect(
        find.byKey(InteractiveTutorialOverlay.overlayRootKey), findsOneWidget);
    expect(find.byKey(InteractiveTutorialOverlay.tooltipKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses cached target rect when current target geometry is invalid',
      (tester) async {
    final targetKey = GlobalKey();
    late StateSetter setHarnessState;
    var showTarget = true;
    var targetTapCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setHarnessState = setState;
              return Stack(
                children: [
                  if (showTarget)
                    Center(
                      child: SizedBox(
                        key: targetKey,
                        width: 48,
                        height: 48,
                      ),
                    ),
                  InteractiveTutorialOverlay(
                    steps: <TutorialStepDefinition>[
                      TutorialStepDefinition(
                        targetKey: targetKey,
                        title: 'Step',
                        body: 'Body',
                        onTargetTap: () => targetTapCount += 1,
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
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    final oldCenter = tester.getCenter(find.byKey(targetKey));

    setHarnessState(() => showTarget = false);
    await tester.pump();
    await tester.pump();

    expect(find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey),
        findsOneWidget);
    await tester.tapAt(oldCenter);
    await tester.pump();
    await tester.pump();

    expect(targetTapCount, 1);
  });

  testWidgets('cached geometry is not painted after owner deactivation',
      (tester) async {
    final targetKey = GlobalKey();
    late StateSetter setHarnessState;
    var showTarget = true;
    var sessionKey = 'session-active';
    var targetTapCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setHarnessState = setState;
              return Stack(
                children: [
                  if (showTarget)
                    Center(
                      child: SizedBox(
                        key: targetKey,
                        width: 48,
                        height: 48,
                      ),
                    ),
                  InteractiveTutorialOverlay(
                    sessionKey: sessionKey,
                    steps: <TutorialStepDefinition>[
                      TutorialStepDefinition(
                        targetKey: targetKey,
                        title: 'Step',
                        body: 'Body',
                        onTargetTap: () => targetTapCount += 1,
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
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    final oldCenter = tester.getCenter(find.byKey(targetKey));

    setHarnessState(() {
      showTarget = false;
      sessionKey = 'session-deactivated';
    });
    await tester.pump();
    await tester.pump();

    expect(find.byKey(InteractiveTutorialOverlay.tooltipKey), findsOneWidget);
    expect(
      find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey),
      findsNothing,
    );

    await tester.tapAt(oldCenter);
    await tester.pump();
    await tester.pump();

    expect(targetTapCount, 0);
  });

  testWidgets(
      'InteractiveTutorialOverlay does not invoke target from outside highlight',
      (tester) async {
    int targetTapCount = 0;
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 48,
                  height: 48,
                ),
              ),
              InteractiveTutorialOverlay(
                steps: <TutorialStepDefinition>[
                  TutorialStepDefinition(
                    targetKey: targetKey,
                    title: 'Step',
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
    await tester.tapAt(const Offset(20, 300));
    await tester.pump();

    expect(targetTapCount, 0);
  });

  testWidgets('the ring follows a target that is still arriving',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    final targetKey = GlobalKey();
    final arrived = ValueNotifier<bool>(false);
    addTearDown(arrived.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(children: [
          ValueListenableBuilder<bool>(
            valueListenable: arrived,
            builder: (_, here, child) => AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              left: here ? 300 : 700,
              top: 200,
              child: child!,
            ),
            child: SizedBox(key: targetKey, width: 80, height: 40),
          ),
          InteractiveTutorialOverlay(
            steps: [
              TutorialStepDefinition(
                  targetKey: targetKey,
                  title: 'Step',
                  body: 'Body',
                  onTargetTap: () {}),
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
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    final ring = find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey);
    expect(tester.getCenter(ring), tester.getCenter(find.byKey(targetKey)));
    arrived.value = true;
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(targetKey)), const Offset(300, 200));
    expect(tester.getCenter(ring), tester.getCenter(find.byKey(targetKey)));
  });

  testWidgets('a card about the whole page stands above the row at its foot',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final targetKey = GlobalKey();
    Future<double> gapAt(Size size) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Stack(children: [
            SizedBox.expand(key: targetKey),
            InteractiveTutorialOverlay(
              steps: [
                TutorialStepDefinition(
                    targetKey: targetKey, title: 'Step', body: 'Body'),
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
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      return size.height -
          tester
              .getRect(find.byKey(InteractiveTutorialOverlay.tooltipKey))
              .bottom;
    }

    final phone = await gapAt(const Size(390, 844));
    expect(await gapAt(const Size(834, 1194)), closeTo(phone + 76, .5));
    expect(await gapAt(const Size(1440, 900)), lessThanOrEqualTo(phone));
  });
}
