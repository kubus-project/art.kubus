import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/analytics_consent_prompt.dart';
import 'package:art_kubus/widgets/tutorial/interactive_tutorial_overlay.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_controller.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_driver.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_presenter.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_scope.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _buildApp(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'presenter traps keyboard and reading order while keeping its target usable',
      (tester) async {
    final controller = TutorialOverlayController();
    final backgroundFocus = FocusNode(debugLabel: 'background action');
    final targetKey = GlobalKey();
    var backgroundPresses = 0;
    var targetPresses = 0;
    addTearDown(controller.dispose);
    addTearDown(backgroundFocus.dispose);

    await tester.pumpWidget(_buildApp(
      Scaffold(
        body: Stack(
          children: [
            Positioned(
              left: 28,
              top: 28,
              child: KubusPressable(
                label: 'Behind action',
                focusNode: backgroundFocus,
                onPressed: () => backgroundPresses += 1,
                child: const Text('Behind action'),
              ),
            ),
            Center(
              child: KubusPressable(
                key: targetKey,
                label: 'Actual target',
                onPressed: () => targetPresses += 1,
                child: const Text('Actual target'),
              ),
            ),
            Positioned.fill(
              child: TutorialOverlayPresenter(controller: controller),
            ),
          ],
        ),
      ),
    ));

    backgroundFocus.requestFocus();
    await tester.pump();
    controller.showTutorial(
      tutorialId: 'focus-test',
      ownerRoute: '/map',
      steps: [
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Map control',
          body: 'Use the highlighted control.',
          onTargetTap: () => targetPresses += 1,
        ),
        const TutorialStepDefinition(
          title: 'Next step',
          body: 'The next step owns focus too.',
        ),
      ],
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    final mainAction = find.byType(KubusSquareButton);
    final mainActionNode =
        tester.widget<KubusSquareButton>(mainAction).focusNode;
    expect(FocusManager.instance.primaryFocus, same(mainActionNode));
    // The reader's own tree: a blocked part keeps its old words in the widget.
    expect(find.semantics.byLabel('Behind action'), findsNothing);
    expect(
      find.semantics.byPredicate((node) =>
          node.label == 'Map control' &&
          node.getSemanticsData().hasAction(SemanticsAction.tap)),
      findsOne,
    );

    final highlighted = tester.widget<KubusPressable>(
      find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey),
    );
    final targetFocusNode = highlighted.focusNode!;
    var targetWasInTraversal = false;
    for (var index = 0; index < 8; index += 1) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isNot(same(backgroundFocus)));
      if (identical(FocusManager.instance.primaryFocus, targetFocusNode)) {
        targetWasInTraversal = true;
      }
    }
    expect(targetWasInTraversal, isTrue);
    for (var index = 0; index < 4; index += 1) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isNot(same(backgroundFocus)));
    }

    targetFocusNode.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(targetPresses, 1);
    expect(backgroundPresses, 0);

    controller.driver!.next();
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(mainActionNode));

    await controller.driver!.dismiss();
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(backgroundFocus));
  });

  testWidgets('map shell keeps the island mounted but out of the tour order',
      (tester) async {
    final controller = TutorialOverlayController();
    final targetKey = GlobalKey();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_buildApp(
      Scaffold(
        body: KubusIslandScope(
          uprightInset: 0,
          openPlaces: () {},
          child: Stack(
            children: [
              const Center(child: SizedBox(key: ValueKey('map-shell-body'))),
              Positioned(
                left: 12,
                bottom: 12,
                child: KubusIsland(
                  entries: const [
                    KubusIslandEntry(
                      place: KubusPlace.map,
                      label: 'Map',
                      selected: true,
                    ),
                  ],
                  onPressed: (_) {},
                  onOpen: () {},
                  semanticLabel: 'Main navigation',
                ),
              ),
              Positioned(
                right: 24,
                top: 24,
                child: SizedBox(key: targetKey, width: 48, height: 48),
              ),
              Positioned.fill(
                child: TutorialOverlayPresenter(controller: controller),
              ),
            ],
          ),
        ),
      ),
    ));
    controller.showTutorial(
      tutorialId: 'island-focus-test',
      ownerRoute: '/map',
      steps: [
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Map',
          body: 'Explore the map.',
        ),
      ],
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(KubusIsland), findsOneWidget);
    expect(find.semantics.byLabel('Main navigation'), findsNothing);
    expect(find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey),
        findsNothing,
        reason: 'a step without a press offers no empty keyboard stop');

    final main =
        tester.widget<KubusSquareButton>(find.byType(KubusSquareButton));
    expect(FocusManager.instance.primaryFocus, same(main.focusNode));
    final island = find.byType(KubusIsland);
    for (var index = 0; index < 6; index += 1) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final reached = FocusManager.instance.primaryFocus!.context! as Element;
      expect(
        find.descendant(
          of: island,
          matching: find.byElementPredicate((element) => element == reached),
        ),
        findsNothing,
        reason: 'the keyboard does not reach the island behind the tour',
      );
    }

    await controller.driver!.dismiss();
    await tester.pump();
    expect(find.semantics.byLabel('Main navigation'), findsOne);
  });

  testWidgets('map tutorial waits for the shared analytics question',
      (tester) async {
    final controller = TutorialOverlayController();
    addTearDown(controller.dispose);
    final targetKey = GlobalKey();
    final presenter = Positioned.fill(
      child: TutorialOverlayPresenter(controller: controller),
    );

    Future<void> pump(bool questionShown) async {
      await tester.pumpWidget(
        _buildApp(
          Scaffold(
            body: AnalyticsConsentQuestionShown(
              showing: questionShown,
              child: Stack(
                children: [
                  Center(
                    child: SizedBox(key: targetKey, width: 48, height: 48),
                  ),
                  presenter,
                ],
              ),
            ),
          ),
        ),
      );
    }

    await pump(true);
    controller.showTutorial(
      tutorialId: 'map',
      ownerRoute: '/map',
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Map controls',
          body: 'Use these controls to move around the map.',
        ),
      ],
    );
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsNothing);

    await pump(false);
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);
  });

  testWidgets(
      'TutorialOverlayController skips a deferred notification after disposal',
      (tester) async {
    final controller = TutorialOverlayController();
    var notifications = 0;
    controller.addListener(() => notifications += 1);
    final errors = <String>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details.exceptionAsString());

    try {
      await tester.pumpWidget(
        _buildApp(
          Builder(
            builder: (_) {
              controller.notifyListeners();
              controller.dispose();
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(notifications, 0);
      expect(
        errors,
        isEmpty,
        reason: 'the post-frame callback ran after controller disposal: '
            '${errors.join('\n')}',
      );
    } finally {
      FlutterError.onError = previousOnError;
    }
  });

  testWidgets('the root presenter does not block taps with no tutorial visible',
      (tester) async {
    var tapCount = 0;

    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: _RootPresenter(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => tapCount += 1,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );

    await tester.tapAt(const Offset(40, 40));
    await tester.pump();

    expect(tapCount, 1);
  });

  testWidgets(
      'the root presenter blocks background taps during tutorial and restores after skip',
      (tester) async {
    final targetKey = GlobalKey();
    var tapCount = 0;
    late TutorialOverlayController controller;

    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: _RootPresenter(
            child: Builder(
              builder: (context) {
                controller = TutorialOverlayScope.maybeOf(context)!;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => tapCount += 1,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Center(
                      child: SizedBox(
                        key: targetKey,
                        width: 48,
                        height: 48,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    controller.showTutorial(
      tutorialId: 'modal-gate',
      ownerRoute: 'mobile-map',
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Title',
          body: 'Body',
        ),
      ],
    );

    await tester.pump();
    await tester.pump();

    await tester.tapAt(const Offset(20, 20));
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);
    expect(tapCount, 0);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsNothing);

    await tester.tapAt(const Offset(20, 20));
    await tester.pump();

    expect(tapCount, 1);
  });

  testWidgets(
      'TutorialOverlayPresenter does not self-unbind for shell route mismatch',
      (tester) async {
    final controller = TutorialOverlayController();
    final targetKey = GlobalKey();
    final driver = _TestTutorialDriver(
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Map controls',
          body: 'Use these controls to move around the map.',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        initialRoute: '/shell',
        routes: <String, WidgetBuilder>{
          '/shell': (context) {
            return Scaffold(
              body: TutorialOverlayScope(
                controller: controller,
                child: Stack(
                  children: [
                    Center(
                      child: SizedBox(
                        key: targetKey,
                        width: 48,
                        height: 48,
                      ),
                    ),
                    Positioned.fill(
                      child: TutorialOverlayPresenter(controller: controller),
                    ),
                  ],
                ),
              ),
            );
          },
        },
      ),
    );

    controller.bindDriver(
      tutorialId: 'map',
      ownerRoute: '/map',
      driver: driver,
    );

    await tester.pump();
    await tester.pump();

    expect(controller.driver, same(driver));
    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);

    await tester.pump();

    expect(controller.driver, same(driver));
    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);

    controller.dispose();
  });

  testWidgets('a tutorial shows through the root app presenter',
      (tester) async {
    final targetKey = GlobalKey();
    late TutorialOverlayController controller;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) {
          return _RootPresenter(child: child ?? const SizedBox.shrink());
        },
        home: Scaffold(
          body: Builder(
            builder: (context) {
              controller = TutorialOverlayScope.maybeOf(context)!;
              return Center(
                child: SizedBox(
                  key: targetKey,
                  width: 48,
                  height: 48,
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    controller.showTutorial(
      tutorialId: 'root-host',
      ownerRoute: '/map',
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Root host title',
          body: 'Root host body',
        ),
      ],
    );

    await tester.pump();
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);
    expect(find.text('Root host title'), findsOneWidget);
  });

  testWidgets('the root presenter keeps the tutorial visible across frames',
      (tester) async {
    final targetKey = GlobalKey();
    late TutorialOverlayController controller;

    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: _RootPresenter(
            child: Builder(
              builder: (context) {
                controller = TutorialOverlayScope.maybeOf(context)!;
                return Center(
                  child: SizedBox(
                    key: targetKey,
                    width: 48,
                    height: 48,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    controller.showTutorial(
      tutorialId: 'persistent',
      ownerRoute: 'desktop-explore-map',
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Persistent title',
          body: 'Persistent body',
        ),
      ],
    );

    for (var i = 0; i < 10; i += 1) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);
      expect(controller.driver, isNotNull);
    }

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsNothing);
  });

  testWidgets('root presenter stops rendering immediately after owner exit',
      (tester) async {
    final controller = TutorialOverlayController();
    final targetKey = GlobalKey();
    var persisted = false;

    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 48,
                  height: 48,
                ),
              ),
              Positioned.fill(
                child: TutorialOverlayPresenter(controller: controller),
              ),
            ],
          ),
        ),
      ),
    );

    controller.showTutorial(
      tutorialId: 'owner-exit',
      ownerRoute: 'mobile-map',
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Owner title',
          body: 'Owner body',
        ),
      ],
      onPersistSeen: () async => persisted = true,
    );

    await tester.pump();
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);

    controller.deactivateOwner('mobile-map', reason: 'test-owner-exit');
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsNothing);
    expect(controller.driver, isNull);
    expect(persisted, isFalse);

    controller.dispose();
  });

  testWidgets(
      'visible tutorial unbinds and deactivates on route invisible before target detach',
      (tester) async {
    final controller = TutorialOverlayController();
    final targetKey = GlobalKey();
    final driver = _MutableTutorialDriver(
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Route title',
          body: 'Route body',
        ),
      ],
    );

    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: Stack(
            children: [
              Center(
                child: SizedBox(
                  key: targetKey,
                  width: 48,
                  height: 48,
                ),
              ),
              Positioned.fill(
                child: TutorialOverlayPresenter(controller: controller),
              ),
            ],
          ),
        ),
      ),
    );

    controller.bindDriver(
      tutorialId: 'map',
      ownerRoute: 'mobile-map',
      driver: driver,
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsOneWidget);

    driver.deactivateForOwnerExit(reason: 'route-hidden');
    controller.unbindDriver(driver);
    await tester.pump();

    expect(driver.visible, isFalse);
    expect(driver.deactivationReason, 'route-hidden');
    expect(controller.driver, isNull);
    expect(find.byKey(TutorialOverlayPresenter.rootKey), findsNothing);

    controller.dispose();
  });

  testWidgets(
      'the root presenter renders in full-window coordinates (sidebar layout)',
      (tester) async {
    final targetKey = GlobalKey();
    var targetTapCount = 0;

    late TutorialOverlayController controller;

    await tester.pumpWidget(
      _buildApp(
        Scaffold(
          body: _RootPresenter(
            child: Builder(
              builder: (context) {
                controller = TutorialOverlayScope.maybeOf(context)!;
                return Row(
                  children: [
                    const SizedBox(
                      width: 240,
                      child: ColoredBox(color: Colors.black12),
                    ),
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          key: targetKey,
                          width: 48,
                          height: 48,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    controller.showTutorial(
      tutorialId: 'test',
      ownerRoute: Navigator.defaultRouteName,
      steps: <TutorialStepDefinition>[
        TutorialStepDefinition(
          targetKey: targetKey,
          title: 'Title',
          body: 'Body',
          onTargetTap: () => targetTapCount += 1,
          advanceOnTargetTap: false,
        ),
      ],
    );

    await tester.pumpAndSettle();

    expect(find.byKey(InteractiveTutorialOverlay.tooltipKey), findsOneWidget);
    expect(
      find.byKey(InteractiveTutorialOverlay.highlightTapRegionKey),
      findsOneWidget,
    );

    final targetCenter = tester.getCenter(find.byKey(targetKey));
    await tester.tapAt(targetCenter);

    // Target callbacks are deferred by a frame.
    await tester.pump();
    await tester.pump();

    expect(targetTapCount, 1);
  });
}

class _TestTutorialDriver extends ChangeNotifier
    implements TutorialOverlayDriver {
  _TestTutorialDriver({
    required List<TutorialStepDefinition> steps,
  }) : _steps = steps;

  final List<TutorialStepDefinition> _steps;

  @override
  bool get visible => true;

  @override
  int get currentIndex => 0;

  @override
  List<TutorialStepDefinition> get steps => _steps;

  @override
  void back() {}

  @override
  Future<void> dismiss() async {}

  @override
  void next() {}
}

class _MutableTutorialDriver extends ChangeNotifier
    implements TutorialOverlayDriver, TutorialOverlayOwnerExitDriver {
  _MutableTutorialDriver({
    required List<TutorialStepDefinition> steps,
  }) : _steps = steps;

  final List<TutorialStepDefinition> _steps;
  bool _visible = true;
  String? deactivationReason;

  @override
  bool get visible => _visible;

  @override
  int get currentIndex => 0;

  @override
  List<TutorialStepDefinition> get steps => _steps;

  @override
  void back() {}

  @override
  Future<void> dismiss() async {
    _visible = false;
    notifyListeners();
  }

  @override
  void next() {}

  @override
  void deactivateForOwnerExit({String reason = 'owner-exit'}) {
    deactivationReason = reason;
    _visible = false;
    notifyListeners();
  }
}

/// The composition of `main_app.dart`: one controller, its scope, and the
/// presenter over the whole page.
class _RootPresenter extends StatefulWidget {
  const _RootPresenter({required this.child});

  final Widget child;

  @override
  State<_RootPresenter> createState() => _RootPresenterState();
}

class _RootPresenterState extends State<_RootPresenter> {
  final TutorialOverlayController _controller = TutorialOverlayController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TutorialOverlayScope(
      controller: _controller,
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: TutorialOverlayPresenter(controller: _controller),
          ),
        ],
      ),
    );
  }
}
