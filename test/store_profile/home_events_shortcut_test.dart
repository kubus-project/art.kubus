import 'dart:io' show SocketException;
import 'dart:ui' show Tristate;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/utils/home/home_quick_action_executor.dart';
import 'package:art_kubus/utils/home/home_quick_action_models.dart';
import 'package:art_kubus/utils/home/home_quick_action_registry.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/community/community_post_video_slide.dart';
import 'package:art_kubus/widgets/community/community_video_autoplay.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_whole_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/fake_video_player_platform.dart';
import 'store_profile_test_helpers.dart';

class _TestHomeStories extends HomeStories {
  _TestHomeStories({
    required super.signedIn,
    required super.wallet,
    required List<KubusEvent> events,
    Object? eventsFailure,
    List<CommunityPost> posts = const <CommunityPost>[],
  })  : _events = eventsFailure == null
            ? Future<HomeEventsPage>.value((rows: events, hasMore: false))
            : Future<HomeEventsPage>.error(eventsFailure),
        _posts = Future<List<CommunityPost>>.value(posts);

  final Future<HomeEventsPage> _events;
  final Future<List<CommunityPost>> _posts;

  @override
  Future<HomeEventsPage> get events => _events;

  @override
  Future<List<CommunityPost>> get posts => _posts;

  @override
  void retryEvents() {}

  @override
  void retryPeople() {}

  @override
  void retryPosts() {}
}

class _HomeRails extends PromotionProvider {
  _HomeRails(this.items, {this.failure});

  final List<HomeRailItem> items;
  final Object? failure;
  int loads = 0;

  @override
  List<HomeRail> get homeRails => <HomeRail>[
        HomeRail(
          entityType: PromotionEntityType.institution,
          rail: 'institutions',
          label: 'Institutions',
          items: items,
        ),
      ];

  @override
  bool get featuredLoading => false;

  /// The read is over here, with or without a result, as [error] says.
  @override
  bool homeRailsAnsweredFor(String locale) => true;

  @override
  String? get homeError => failure?.toString();

  @override
  Future<void> loadHomeRails({String locale = 'en', bool force = false}) async {
    if (force) loads++;
  }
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

HomeStoriesBuilder _storiesWith(List<KubusEvent> events,
        {Object? eventsFailure}) =>
    ({required bool signedIn, required String wallet}) => _TestHomeStories(
          signedIn: signedIn,
          wallet: wallet,
          events: events,
          eventsFailure: eventsFailure,
        );

/// Home asks the device where it is. Without an answer from the plugin that
/// read never ends in a test's own time; here the location service is off.
void _locationServiceIsOff() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('flutter.baseflow.com/geolocator');
  messenger.setMockMethodCallHandler(
    channel,
    (call) async => call.method == 'isLocationServiceEnabled' ? false : null,
  );
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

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

  // Headings are measured: the family's own faces decide what fits.
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(_locationServiceIsOff);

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

  for (final (width, name) in const <(double, String)>[
    (320, '320'),
    (390, '390'),
  ]) {
    for (final scale in const <double>[1, 1.3, 2]) {
      storeProfileWidgetTest(
          'real Home institution heading keeps its action clear at $name x$scale',
          (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final rails = _HomeRails(<HomeRailItem>[
          for (var index = 0; index < 4; index++)
            HomeRailItem(
              id: 'institution-$index',
              entityType: PromotionEntityType.institution,
              title: 'Institution $index',
              stats: const <String, dynamic>{},
              promotion: const PromotionMetadata(),
              raw: const <String, dynamic>{},
            ),
        ]);
        addTearDown(rails.dispose);
        final priorOnError = FlutterError.onError;
        final errors = await pumpProductSurface(
          tester,
          child: HomeScreen(homeStoriesBuilder: _storiesWith(<KubusEvent>[])),
          size: Size(width, 844),
          textScale: scale,
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<PromotionProvider>.value(value: rails),
          ],
        );
        FlutterError.onError = priorOnError;
        expect(errors, isEmpty);

        await tester.scrollUntilVisible(
          find.text('Institution 0'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(HomeScreen)),
        )!;
        final gallery = find.byWidgetPredicate(
          (widget) =>
              widget is HomeGallery &&
              widget.title == l10n.homeRailInstitutionsTitle,
        );
        expect(gallery, findsOneWidget);
        final heading = find.descendant(
          of: gallery,
          matching: find.byType(HomeHeading),
        );
        final word = find.descendant(
          of: heading,
          matching: find.byType(KubusFamilyBrandText),
        );
        final action = find.descendant(
          of: heading,
          matching: find.text(l10n.mapFilterAll),
        );
        expect(word, findsOneWidget);
        await tester.ensureVisible(heading);
        await tester.pump();
        expect(action.hitTestable(), findsOneWidget);

        final context = tester.element(word);
        final style = tester.widget<KubusFamilyBrandText>(word).style!;
        final wordRect = tester.getRect(word);
        final actionRect = tester.getRect(action);
        final headingRect = tester.getRect(heading);
        final availableForWord = actionRect.top >= wordRect.bottom
            ? headingRect.width
            : actionRect.left - headingRect.left - KubusSpace.s13;
        expect(style.fontSize, greaterThanOrEqualTo(15));
        expect(
          kubusWidestWord(context, l10n.homeRailInstitutionsTitle, style),
          lessThanOrEqualTo(availableForWord + 1),
        );

        await tester.tap(action);
        await tester.pump();
        expect(find.text('Institution 3'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  final homeFailureCases = <({
    String name,
    Object? railFailure,
    Object? eventsFailure,
    List<HomeRailItem> items,
    bool totalFailure,
  })>[
    (
      name: 'successful reads',
      railFailure: null,
      eventsFailure: null,
      items: <HomeRailItem>[
        HomeRailItem(
          id: 'home-institution',
          entityType: PromotionEntityType.institution,
          title: 'Institution',
          stats: const <String, dynamic>{},
          promotion: const PromotionMetadata(),
          raw: const <String, dynamic>{},
        ),
      ],
      totalFailure: false,
    ),
    (
      name: 'partial reads',
      railFailure: StateError('rails unavailable'),
      eventsFailure: null,
      items: const <HomeRailItem>[],
      totalFailure: false,
    ),
    (
      name: 'fully failed reads',
      railFailure: StateError('rails unavailable'),
      eventsFailure: StateError('events unavailable'),
      items: const <HomeRailItem>[],
      totalFailure: true,
    ),
    (
      name: 'offline reads',
      railFailure: SocketException('Failed host lookup'),
      eventsFailure: SocketException('Failed host lookup'),
      items: const <HomeRailItem>[],
      totalFailure: true,
    ),
  ];
  for (final scenario in homeFailureCases) {
    storeProfileWidgetTest(
        'real Home says a failed read once, with its Retry: ${scenario.name}',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final rails = _HomeRails(scenario.items, failure: scenario.railFailure);
      addTearDown(rails.dispose);
      final priorOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: HomeScreen(
          homeStoriesBuilder: _storiesWith(
            const <KubusEvent>[],
            eventsFailure: scenario.eventsFailure,
          ),
        ),
        size: const Size(390, 844),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<PromotionProvider>.value(value: rails),
        ],
      );
      FlutterError.onError = priorOnError;
      expect(errors, isEmpty);

      await tester.pump();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(HomeScreen)),
      )!;
      if (scenario.totalFailure) {
        expect(find.text(l10n.commonRetry), findsOneWidget);
        expect(find.text(l10n.commonOffline),
            scenario.name == 'offline reads' ? findsOneWidget : findsNothing);
      } else if (scenario.name == 'successful reads') {
        expect(find.text(l10n.commonRetry), findsNothing);
        expect(rails.loads, 0);
        expect(tester.takeException(), isNull);
        return;
      }

      // Home builds as it is read: a Retry further down appears on the way.
      final action = find.text(l10n.commonRetry);
      if (!scenario.totalFailure) {
        await tester.scrollUntilVisible(
          action,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        // One failed part, one Retry, and none without words at the foot.
        expect(action, findsOneWidget);
      }
      await tester.ensureVisible(action);
      await tester.pump();
      final before = rails.loads;
      await tester.tap(action);
      await tester.pump();
      expect(rails.loads, before + 1);
      expect(tester.takeException(), isNull);
    });
  }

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

  testWidgets('the real Home feed aligns mixed portrait media at wide widths',
      (tester) async {
    const video = 'https://example.test/home-portrait.mp4';
    const image = 'https://example.test/home-still.jpg';
    const captionText = 'Mixed carousel caption edge';
    final previousPlatform = VideoPlayerPlatform.instance;
    final platform = FakeVideoPlayerPlatform(size: const Size(1080, 1920));
    VideoPlayerPlatform.instance = platform;
    CommunityVideoAutoplay.enabledOverride = false;
    CommunityPostVideoSlide.knownAspects[video] = 9 / 16;
    addTearDown(() {
      VideoPlayerPlatform.instance = previousPlatform;
      CommunityVideoAutoplay.enabledOverride = null;
      CommunityPostVideoSlide.knownAspects.clear();
    });
    SharedPreferences.setMockInitialValues(<String, Object>{});

    for (final width in const <double>[1366, 1440, 2000, 2560]) {
      // Each width opens Home anew, at its top.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final post = CommunityPost(
        id: 'home-mixed-$width',
        authorId: 'home-maker',
        authorName: 'Home maker',
        content: captionText,
        mediaUrls: const <String>[image, video],
        timestamp: DateTime.utc(2026, 12, 1),
      );
      final priorOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: HomeScreen(
          homeStoriesBuilder: ({required signedIn, required wallet}) =>
              _TestHomeStories(
            signedIn: signedIn,
            wallet: wallet,
            events: const <KubusEvent>[],
            posts: <CommunityPost>[post],
          ),
        ),
        size: Size(width, 900),
      );
      FlutterError.onError = priorOnError;
      expect(errors, isEmpty);

      final media = find.byKey(ValueKey<String>('home-media-${post.id}'));
      await tester.scrollUntilVisible(
        media,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      final carousel =
          find.descendant(of: media, matching: find.byType(PageView));
      await tester.ensureVisible(carousel);
      await tester.pump();
      await tester.drag(carousel, const Offset(-900, 0));
      await tester.pumpAndSettle();

      // The clip has its own frame once it plays.
      await tester.tap(find.byTooltip(
          lookupAppLocalizations(const Locale('en')).communityMediaVideoPlay));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final frame = find.byKey(const ValueKey<String>('community-video-frame'));
      final caption = find.text(captionText, findRichText: true);
      expect(frame, findsOneWidget);
      expect(caption, findsOneWidget);
      final left = tester.getRect(frame).left;
      final captionLeft = tester.getTopLeft(caption).dx;
      // Films meet the text's edge at every wide width, as pictures do.
      expect(left, closeTo(captionLeft, 1), reason: 'width $width');
      expect(tester.takeException(), isNull);
    }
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
