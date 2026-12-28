import 'dart:ui' show Tristate;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/utils/home/home_quick_action_executor.dart';
import 'package:art_kubus/utils/home/home_quick_action_models.dart';
import 'package:art_kubus/utils/home/home_quick_action_registry.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import 'store_profile_test_helpers.dart';

class _TestHomeStories extends HomeStories {
  _TestHomeStories({
    required super.signedIn,
    required super.wallet,
    required List<KubusEvent> events,
  }) : _events = Future<HomeEventsPage>.value((rows: events, hasMore: false));

  final Future<HomeEventsPage> _events;

  @override
  Future<HomeEventsPage> get events => _events;

  @override
  void retryEvents() {}

  @override
  void retryPeople() {}

  @override
  void retryPosts() {}
}

KubusEvent _event() => KubusEvent(
      id: 'event-1',
      title: 'Opening night',
      startsAt: DateTime.now().add(const Duration(days: 2)),
      timeZone: 'Europe/Ljubljana',
      status: 'published',
      scheduleStatus: 'scheduled',
      host: const UserSummaryDto(id: 'venue-1', displayName: 'Gallery'),
    );

UserProfile _signedInProfile() => UserProfile(
      id: 'test-account',
      userId: 'test-account',
      walletAddress: '',
      username: 'test_visitor',
      displayName: 'Test Visitor',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    );

HomeStoriesBuilder _storiesWith(List<KubusEvent> events) =>
    ({required bool signedIn, required String wallet}) =>
        _TestHomeStories(signedIn: signedIn, wallet: wallet, events: events);

SingleChildWidget _visitedEvents() =>
    ChangeNotifierProvider<NavigationProvider>(
      create: (_) => NavigationProvider()..trackScreenVisit('events'),
    );

HomeDesktopActions _desktopActions() => HomeDesktopActions(
      panels: (_, __) => const SizedBox.shrink(),
      onMetric: (_) {},
      onActivity: () {},
      onNotifications: () {},
      onRefresh: () {},
      onRail: (_) async {},
      onSearch: (_) {},
    );

final Finder _programmeHeading = find.descendant(
  of: find.byType(HomeProgrammeChapter),
  matching: find.byWidgetPredicate((widget) =>
      widget is Focus &&
      widget.focusNode?.debugLabel == 'Home programme heading'),
);

/// The harness keeps Flutter's error handler until the test ends. A failing
/// check would then be swallowed and the next test would never start.
Future<void> _pumpSurface(
  WidgetTester tester, {
  required Widget child,
  Size size = const Size(390, 844),
  UserProfile? signedInProfile,
  List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
}) async {
  final onError = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: size,
    signedInProfile: signedInProfile,
    extraProviders: extraProviders,
  );
  FlutterError.onError = onError;
  expect(errors, isEmpty);
}

/// The list builds its sections only when they come near.
Future<void> _bringIntoView(WidgetTester tester, Finder shortcut) async {
  final position =
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;
  position.jumpTo(position.minScrollExtent);
  await tester.pump();
  for (var step = 0; step < 40; step++) {
    if (shortcut.evaluate().isNotEmpty) {
      final centre = tester.getCenter(shortcut).dy;
      final middle = position.viewportDimension / 2;
      if ((centre - middle).abs() < 80 ||
          position.pixels >= position.maxScrollExtent) {
        return;
      }
      position.jumpTo((position.pixels + centre - middle)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble());
      await tester.pump();
      return;
    }
    position.jumpTo((position.pixels + 300)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble());
    await tester.pump();
  }
  fail('The shortcut is not on the page.');
}

Future<void> _pumpUntilProgrammeFocused(
  WidgetTester tester,
  Finder heading,
) async {
  for (var frame = 0; frame < 180; frame++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (heading.evaluate().isEmpty) continue;
    final rect = tester.getRect(heading);
    final viewport = Rect.fromLTWH(
      0,
      0,
      tester.view.physicalSize.width,
      tester.view.physicalSize.height,
    );
    if (rect.overlaps(viewport) &&
        tester.getSemantics(heading).flagsCollection.isFocused ==
            Tristate.isTrue) {
      return;
    }
  }
  fail('The programme heading did not become visible and focused.');
}

/// Home on a phone with the programme far below the shortcut.
Future<ScrollPosition> _pumpFarProgramme(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'home.guest.sections': <String>[
      'quick',
      'near',
      'follow',
      'you',
      'status',
      'programme',
      'support',
    ],
  });
  await _pumpSurface(
    tester,
    child: HomeScreen(homeStoriesBuilder: _storiesWith(<KubusEvent>[_event()])),
    extraProviders: [_visitedEvents()],
  );
  await _bringIntoView(
      tester, find.byKey(const ValueKey<String>('entry:events')));
  return tester.state<ScrollableState>(find.byType(Scrollable).first).position;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  storeProfileTest('events targets the Home programme on both surfaces', () {
    final events = HomeQuickActionRegistry.of('events');
    final institution = HomeQuickActionRegistry.of('institution_hub');

    expect(events.mobileTarget.type, HomeQuickActionTargetType.homeSection);
    expect(events.desktopTarget.type, HomeQuickActionTargetType.homeSection);
    expect(
      events.mobileTarget.initialSection,
      HomeSectionFocusTarget.programme,
    );
    expect(
      events.desktopTarget.initialSection,
      HomeSectionFocusTarget.programme,
    );
    expect(institution.mobileTarget.type, HomeQuickActionTargetType.pushScreen);
    expect(institution.desktopTarget.desktopShellRoute, '/institution');
  });

  for (final wide in <bool>[false, true]) {
    for (final programmeAfterShortcut in <bool>[false, true]) {
      final size = wide ? const Size(1440, 960) : const Size(390, 844);
      final sectionOrder = programmeAfterShortcut
          ? <String>[
              'quick',
              'near',
              'follow',
              'panels',
              'you',
              'status',
              'programme',
              'support',
            ]
          : <String>[
              'programme',
              'near',
              'follow',
              'panels',
              'you',
              'status',
              'quick',
              'support',
            ];

      storeProfileWidgetTest(
        'guest Events reveals the programme ${wide ? 'wide' : 'phone'} '
        '${programmeAfterShortcut ? 'below' : 'above'} the shortcut',
        (tester) async {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'home.guest.sections': sectionOrder,
          });
          final home = HomeScreen(
            desktop: wide ? _desktopActions() : null,
            homeStoriesBuilder: _storiesWith(<KubusEvent>[_event()]),
          );
          await _pumpSurface(
            tester,
            child: home,
            size: size,
            extraProviders: [_visitedEvents()],
          );

          final shortcut = find.byKey(const ValueKey<String>('entry:events'));
          final scrollable = tester.state<ScrollableState>(
            find.byType(Scrollable).first,
          );
          await _bringIntoView(tester, shortcut);
          expect(shortcut, findsOneWidget);
          var journeys = 0;
          void countJourneys() {
            if (scrollable.position.isScrollingNotifier.value) journeys++;
          }

          scrollable.position.isScrollingNotifier.addListener(countJourneys);
          await tester.tap(shortcut);

          final l10n = AppLocalizations.of(
            tester.element(find.byType(HomeScreen)),
          )!;
          final heading = _programmeHeading;
          await _pumpUntilProgrammeFocused(tester, heading);

          expect(find.byType(HomeScreen), findsOneWidget);
          expect(find.byType(InstitutionHub), findsNothing);
          expect(journeys, 1, reason: 'one movement, never a series');
          final programme = find.byType(HomeProgrammeChapter);
          expect(programme, findsOneWidget);
          final rect = tester.getRect(programme);
          expect(rect.bottom, greaterThan(0));
          expect(rect.top, lessThan(size.height));
          expect(tester.getSemantics(heading).label, l10n.homeRailEventsTitle);
          expect(tester.getSemantics(heading).flagsCollection.isHeader, isTrue);
        },
      );
    }
  }

  storeProfileWidgetTest('Events chosen away from Home opens Home',
      (tester) async {
    final tabs = MainTabProvider();
    addTearDown(tabs.dispose);
    late BuildContext elsewhere;
    await _pumpSurface(
      tester,
      child: ChangeNotifierProvider<MainTabProvider>.value(
        value: tabs,
        child: Builder(builder: (context) {
          elsewhere = context;
          return const SizedBox.shrink();
        }),
      ),
    );
    tabs.setIndex(2);

    await HomeQuickActionExecutor.execute(
      elsewhere,
      'events',
      source: HomeQuickActionSurface.legacyProvider,
    );
    await tester.pump();

    expect(tabs.currentIndex, 3);
    expect(find.byType(InstitutionHub), findsNothing);
  });

  storeProfileWidgetTest('signed-in Events reveals the Home programme',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pumpSurface(
      tester,
      child:
          HomeScreen(homeStoriesBuilder: _storiesWith(<KubusEvent>[_event()])),
      signedInProfile: _signedInProfile(),
      extraProviders: [_visitedEvents()],
    );

    final shortcut = find.byKey(const ValueKey<String>('entry:events'));
    await _bringIntoView(tester, shortcut);
    await tester.tap(shortcut);
    final heading = _programmeHeading;
    await _pumpUntilProgrammeFocused(tester, heading);
  });

  storeProfileWidgetTest('reduced motion jumps to the programme heading',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'home.guest.sections': <String>[
        'quick',
        'near',
        'follow',
        'you',
        'status',
        'programme',
        'support',
      ],
    });
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await _pumpSurface(
      tester,
      child:
          HomeScreen(homeStoriesBuilder: _storiesWith(<KubusEvent>[_event()])),
      extraProviders: [_visitedEvents()],
    );

    final shortcut = find.byKey(const ValueKey<String>('entry:events'));
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    await _bringIntoView(tester, shortcut);
    await tester.tap(shortcut);

    for (var frame = 0; frame < 180; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(scrollable.position.isScrollingNotifier.value, isFalse);
      final heading = _programmeHeading;
      if (heading.evaluate().isNotEmpty &&
          tester.getSemantics(heading).flagsCollection.isFocused ==
              Tristate.isTrue) {
        return;
      }
    }
    fail('Reduced motion did not jump to the focused programme heading.');
  });

  storeProfileWidgetTest('empty Home programme removes its Events shortcut',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'home.guest.sections': <String>['quick', 'programme'],
    });
    await _pumpSurface(
      tester,
      child: HomeScreen(homeStoriesBuilder: _storiesWith(<KubusEvent>[])),
      extraProviders: [
        ChangeNotifierProvider<NavigationProvider>(
          create: (_) => NavigationProvider()
            ..trackScreenVisit('events')
            ..trackScreenVisit('community'),
        ),
      ],
    );

    expect(
        find.byKey(const ValueKey<String>('entry:community')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('entry:events')), findsNothing);
  });

  storeProfileWidgetTest('a missing programme section hides Events',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pumpSurface(
      tester,
      child: HomeFlow(
        header: const SizedBox.shrink(),
        sections: const <HomeSection>[
          (id: 'quick', label: 'Shortcuts', child: SizedBox.shrink()),
        ],
        shortcuts: const <HomeSection>[
          (id: 'events', label: 'Events', child: Text('Events shortcut')),
        ],
        owner: 'guest',
        slot: 'quick',
        shortcutsTitle: 'Shortcuts',
      ),
    );

    expect(find.text('Events shortcut'), findsNothing);
  });

  storeProfileWidgetTest('two quick taps make one movement', (tester) async {
    final position = await _pumpFarProgramme(tester);
    var journeys = 0;
    void count() {
      if (position.isScrollingNotifier.value) journeys++;
    }

    position.isScrollingNotifier.addListener(count);
    final shortcut = find.byKey(const ValueKey<String>('entry:events'));
    await tester.tap(shortcut);
    await tester.pump();
    await tester.tap(shortcut, warnIfMissed: false);
    await _pumpUntilProgrammeFocused(tester, _programmeHeading);
    await tester.pump(const Duration(seconds: 1));

    expect(journeys, 1);
  });

  storeProfileWidgetTest('a finger on the page keeps it, focus included',
      (tester) async {
    final position = await _pumpFarProgramme(tester);
    await tester.tap(find.byKey(const ValueKey<String>('entry:events')));
    for (var frame = 0;
        frame < 60 && !position.isScrollingNotifier.value;
        frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(position.isScrollingNotifier.value, isTrue);
    await tester.pump(const Duration(milliseconds: 100));

    final finger = await tester.startGesture(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 16));
    final held = position.pixels;
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(position.pixels, held);
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        isNot('Home programme heading'));
    await finger.up();
    await tester.pump(const Duration(seconds: 1));
  });

  storeProfileWidgetTest('scrolling by hand during the search ends it',
      (tester) async {
    final position = await _pumpFarProgramme(tester);
    await tester.tap(find.byKey(const ValueKey<String>('entry:events')));
    await tester.pump();
    expect(position.isScrollingNotifier.value, isFalse,
        reason: 'the page is still looking for the chapter');

    final finger = await tester.startGesture(const Offset(195, 500));
    await finger.moveBy(const Offset(0, -40));
    await finger.moveBy(const Offset(0, -40));
    final held = position.pixels;
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(position.pixels, held);
    expect(FocusManager.instance.primaryFocus?.debugLabel,
        isNot('Home programme heading'));
    await finger.up();
    await tester.pump(const Duration(seconds: 1));
  });

  storeProfileWidgetTest('a chapter that moves during the journey is found',
      (tester) async {
    final controller = HomeSectionFocusController();
    final heading = FocusNode(debugLabel: 'Home programme heading');
    addTearDown(heading.dispose);
    final shortened = ValueNotifier<bool>(false);
    addTearDown(shortened.dispose);
    const programme = ValueKey<String>('programme-body');
    await _pumpSurface(
      tester,
      child: ValueListenableBuilder<bool>(
        valueListenable: shortened,
        builder: (_, short, __) => HomeFlow(
          header: const SizedBox.shrink(),
          sections: <HomeSection>[
            (
              id: 'quick',
              label: 'Shortcuts',
              child: const SizedBox(height: 200)
            ),
            for (final id in <String>['a', 'b', 'c'])
              (id: id, label: id, child: SizedBox(height: short ? 300 : 900)),
            (
              id: 'programme',
              label: 'Programme',
              child: Focus(
                focusNode: heading,
                child: const SizedBox(key: programme, height: 900),
              ),
            ),
          ],
          shortcuts: const <HomeSection>[],
          owner: 'guest',
          slot: 'quick',
          shortcutsTitle: 'Shortcuts',
          sectionFocusController: controller,
          programmeHeadingFocusNode: heading,
        ),
      ),
    );
    final position =
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;

    bool? arrived;
    controller
        .focus(HomeSectionFocusTarget.programme)
        .then((value) => arrived = value);
    for (var frame = 0;
        frame < 60 && !position.isScrollingNotifier.value;
        frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    shortened.value = true;
    for (var frame = 0; frame < 300 && arrived == null; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump();

    expect(arrived, isTrue);
    expect(heading.hasFocus, isTrue);
    final rect = tester.getRect(find.byKey(programme));
    expect(rect.top, inInclusiveRange(0, 844));
  });

  storeProfileWidgetTest('a chapter that grows on the way is still passed',
      (tester) async {
    final grown = ValueNotifier<double>(300);
    addTearDown(grown.dispose);
    final controller = HomeSectionFocusController();
    final heading = FocusNode(debugLabel: 'Home programme heading');
    addTearDown(heading.dispose);
    const programme = ValueKey<String>('programme-body');
    await _pumpSurface(
      tester,
      child: HomeFlow(
        header: const SizedBox.shrink(),
        sections: <HomeSection>[
          (id: 'quick', label: 'Shortcuts', child: const SizedBox(height: 200)),
          (
            id: 'near',
            label: 'Near',
            child: ValueListenableBuilder<double>(
              valueListenable: grown,
              builder: (_, height, __) => SizedBox(height: height),
            ),
          ),
          for (final id in <String>['a', 'b', 'c'])
            (id: id, label: id, child: const SizedBox(height: 900)),
          (
            id: 'programme',
            label: 'Programme',
            child: Focus(
              focusNode: heading,
              child: const SizedBox(key: programme, height: 900),
            ),
          ),
          (id: 'd', label: 'd', child: const SizedBox(height: 900)),
        ],
        shortcuts: const <HomeSection>[],
        owner: 'guest',
        slot: 'quick',
        shortcutsTitle: 'Shortcuts',
        sectionFocusController: controller,
        programmeHeadingFocusNode: heading,
      ),
    );
    final position =
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;

    bool? arrived;
    controller
        .focus(HomeSectionFocusTarget.programme)
        .then((value) => arrived = value);
    for (var frame = 0;
        frame < 60 && !position.isScrollingNotifier.value;
        frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    grown.value = 700;
    for (var frame = 0; frame < 200 && arrived == null; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump();

    expect(arrived, isTrue);
    expect(heading.hasFocus, isTrue);
    expect(tester.getRect(find.byKey(programme)).top, inInclusiveRange(0, 100));
  });

  testWidgets('the ordinary web version makes the same journey',
      (tester) async {
    if (!AppConfig.web3Enabled) {
      markTestSkipped('This check runs with the default web3-enabled build.');
      return;
    }
    expect(NavigationProvider.screenDefinitions.containsKey('events'), isTrue);
    await _pumpFarProgramme(tester);
    await tester.tap(find.byKey(const ValueKey<String>('entry:events')));
    await _pumpUntilProgrammeFocused(tester, _programmeHeading);

    expect(find.byType(InstitutionHub), findsNothing);
  });
}
