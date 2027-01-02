import 'dart:math' as math;

import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/home/desktop_home_opening.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/config/config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/forced_sign_out_fixture.dart';
import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';
import 'identity_test_wallets.dart';
import '../../support/qa_font_loader.dart';

class _Rails extends PromotionProvider {
  @override
  List<HomeRail> homeRails = [];
  @override
  bool featuredLoading = true;
  @override
  String? homeError;
  int loads = 0;
  @override
  Future<void> loadHomeRails({String locale = 'en', bool force = false}) async {
    if (force) {
      loads++;
    }
  }

  void update() => notifyListeners();
}

/// Home shows the account (artist badge, wallet chip, "Your stats", the
/// artist-shaped layout) only while a session is live. After a forced sign-out
/// the stored wallet's profile is still held, and none of it may show.
///
/// Leaks L5-L11 of the identity map: badges, wallet chip, stats block and role
/// layout, on mobile and desktop.
/// A Following provider whose panels are shown (both empty, not guest).
class _ShownFollowing extends HomeFollowingProvider {
  @override
  HomeFollowingState<CommunityPost> get posts =>
      const HomeFollowingState(HomeFollowingStatus.empty);

  @override
  HomeFollowingState<FollowedInstitutionEventDto> get events =>
      const HomeFollowingState(HomeFollowingStatus.empty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsEn();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('guest search copy says no account and no count in both locales', () {
    expect(AppLocalizationsEn().homeGuestNotCounted,
        'Without an account there is nothing to count here yet.');
    expect(AppLocalizationsSl().homeGuestNotCounted,
        'Brez računa tu še ni česa šteti.');
  });

  // The chip prints a shortened copy of the address, so the copy button is the
  // stable marker for "the wallet address is shown as identity".
  final copyChip = find.byType(HomeWallet);

  Future<ProfileProvider?> pumpHome(
    WidgetTester tester, {
    required bool desktop,
    required bool signedIn,
    bool institution = false,
    bool walletless = false,
    RecordingStatsProvider? stats,
    HomeFollowingProvider? followingProvider,
    double desktopWidth = 1440,
    ValueChanged<String>? onRoute,
  }) async {
    // pumpProductSurface collects render errors through FlutterError.onError; a
    // failing expect while it is installed hangs the test, so it is handed
    // back before the caller expects anything.
    final prior = FlutterError.onError;
    addTearDown(() => FlutterError.onError = prior);
    final size = desktop ? Size(desktopWidth, 4000) : const Size(390, 2400);
    final child = desktop
        ? qaShellHost(const DesktopHomeScreen(), onRoute: onRoute)
        : const HomeScreen();
    if (signedIn) {
      final owner = qaOwner(isArtist: !institution, isInstitution: institution);
      // The fixture's account id is its wallet; without one it needs its own.
      const accountId = '11111111-1111-4111-8111-111111111111';
      final profile = walletless
          ? owner.copyWith(id: accountId, userId: accountId, walletAddress: '')
          : owner;
      await pumpProductSurface(
        tester,
        child: child,
        size: size,
        signedInProfile: profile,
        extraProviders: [
          ...heldWalletProviders(profile.walletAddress),
          if (stats != null)
            ChangeNotifierProvider<StatsProvider>.value(value: stats),
          if (followingProvider != null)
            ChangeNotifierProvider<HomeFollowingProvider>.value(
                value: followingProvider),
        ],
      );
      FlutterError.onError = prior;
      return null;
    }
    final held = await loadForcedSignOutProfile(tester);
    await pumpProductSurface(
      tester,
      child: child,
      size: size,
      profileProvider: held,
      extraProviders: [
        ...heldWalletProviders(forcedSignOutWallet),
        if (stats != null)
          ChangeNotifierProvider<StatsProvider>.value(value: stats),
        if (followingProvider != null)
          ChangeNotifierProvider<HomeFollowingProvider>.value(
              value: followingProvider),
      ],
    );
    FlutterError.onError = prior;
    return held;
  }

  testWidgets(
      'ranked rails keep loading, retry, no results and promotion disclosure separate',
      (tester) async {
    // Whole or parted, a word is judged in its real letters.
    await tester.runAsync(QaFontLoader.ensureLoaded);
    final p = _Rails();
    final prior = FlutterError.onError;
    final errors = await pumpProductSurface(tester,
        child: const HomeScreen(),
        size: const Size(390, 5000),
        extraProviders: [
          ChangeNotifierProvider<PromotionProvider>.value(value: p)
        ]);
    FlutterError.onError = prior;
    expect(errors, isEmpty);
    HomeMessage status() => tester.widget<HomeMessage>(find.descendant(
        of: find.byKey(const ValueKey('status')),
        matching: find.byType(HomeMessage)));
    expect(status().text, l10n.commonLoading);
    p.featuredLoading = false;
    p.homeError = 'test unavailable';
    p.update();
    await tester.pump();
    // R61.7: the common failure line.
    expect(status().text, l10n.commonDidNotLoad);
    status().retry!();
    expect(p.loads, 1);
    p.homeError = null;
    p.update();
    await tester.pump();
    expect(find.byKey(const ValueKey('status')), findsNothing);
    p.homeRails = [
      for (final kind in PromotionEntityType.values)
        HomeRail(entityType: kind, label: kind.name, items: [
          HomeRailItem(
              id: kind.name,
              entityType: kind,
              title: 'Example ${kind.name}',
              promotion: PromotionMetadata(
                  isPromoted: kind == PromotionEntityType.institution),
              raw: const {})
        ])
    ];
    p.update();
    await tester.pump();
    expect(find.byKey(const ValueKey('status')), findsNothing);
    expect(find.textContaining(l10n.markerBadgePromoted), findsOneWidget);
    for (final kind in PromotionEntityType.values) {
      expect(find.text('Example ${kind.name}'), findsOneWidget);
    }
    expect(
        tester
            .widgetList<ProgrammeCoverFallback>(
                find.byType(ProgrammeCoverFallback))
            .map((cover) => cover.kind),
        unorderedEquals(ProgrammeCoverKind.values));
    expect(tester.takeException(), isNull);
  });
  testWidgets('a work without a recorded artist says so in Home\'s list',
      (tester) async {
    final rails = _Rails()
      ..featuredLoading = false
      ..homeRails = [
        HomeRail(entityType: PromotionEntityType.artwork, label: '', items: [
          HomeRailItem.fromJson(const {
            'id': 'column',
            'entityType': 'artwork',
            'title': 'Example column',
            'artistName': 'Unknown',
          })
        ])
      ];
    for (final (locale, words) in [
      (const Locale('en'), 'Unknown artist'),
      (const Locale('sl'), AppLocalizationsSl().commonUnknownArtist),
    ]) {
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(tester,
          child: const HomeScreen(),
          locale: locale,
          size: const Size(390, 5000),
          extraProviders: [
            ChangeNotifierProvider<PromotionProvider>.value(value: rails)
          ]);
      FlutterError.onError = prior;
      expect(errors, isEmpty);
      expect(find.text('Example column'), findsOneWidget);
      expect(find.text(words), findsOneWidget);
    }
  });

  for (final width in const [960.0, 1024.0, 1100.0, 1440.0, 1920.0, 2560.0]) {
    testWidgets('desktop Home at $width gives every ranked list its room',
        (tester) async {
      final rails = _Rails()
        ..featuredLoading = false
        ..homeRails = [
          for (final kind in PromotionEntityType.values)
            HomeRail(entityType: kind, label: '', items: [
              for (var i = 0; i < 4; i++)
                HomeRailItem(
                    id: '${kind.name}-$i',
                    entityType: kind,
                    title: 'Example ${kind.name} $i',
                    promotion: const PromotionMetadata(),
                    raw: const {})
            ])
        ];
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(tester,
          // As the shell hosts it: in the centred frame of the page.
          child:
              qaShellHost(const DesktopShellFrame(child: DesktopHomeScreen())),
          locale: const Locale('sl'),
          size: Size(width, 6000),
          extraProviders: [
            ChangeNotifierProvider<PromotionProvider>.value(value: rails)
          ]);
      FlutterError.onError = prior;
      // A tablet's page waits a moment for what was chosen to open it.
      await tester.pump(const Duration(milliseconds: 2100));
      expect(errors, isEmpty);
      final flow = tester.getRect(find.byType(HomeFlow));
      expect(flow.left, KubusGrid.outside(width));
      expect(flow.width, math.min(width, KubusGrid.widest));
      final page = KubusGrid.forWidth(flow.width);
      expect(
          find.descendant(
              of: find.byType(HomeReading), matching: find.byType(HomeReading)),
          findsNothing,
          reason: 'the page margin is set once');
      final lists = find.byType(HomeGallery);
      expect(lists, findsNWidgets(PromotionEntityType.values.length));
      for (final list in lists.evaluate()) {
        final box = tester.getRect(find.byWidget(list.widget));
        final left = tester.getRect(find.byType(HomeFlow)).left;
        final title = (list.widget as HomeGallery).title;
        expect(box.width, greaterThanOrEqualTo(320), reason: title);
        expect(box.left - left, greaterThanOrEqualTo(page.readingX - .5),
            reason: '$title keeps the margin');
        expect(
            box.right - left, lessThanOrEqualTo(page.width - page.gutter + .5),
            reason: '$title keeps the margin');
      }
    });
  }
  for (final width in [320.0, 390.0, 820.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
          'reduced motion Home opens search and reaches arrange at $width / $scale',
          (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final prior = FlutterError.onError;
        final errors = await pumpProductSurface(tester,
            child: const HomeScreen(),
            locale: const Locale('sl'),
            size: Size(width, 760),
            textScale: scale);
        FlutterError.onError = prior;
        expect(errors, isEmpty);
        final l = AppLocalizations.of(tester.element(find.byType(HomeFlow)))!;
        await tester.tap(find.byWidgetPredicate(
            (w) => w is HomeSquare && w.icon == KubusGlyph.search));
        await tester.pump();
        expect(find.byType(HomeSearch), findsOneWidget);
        await tester.tap(find.byWidgetPredicate(
            (w) => w is HomeSquare && w.icon == KubusGlyph.back));
        await tester.pump();
        final arrange = find.text(l.homeBoardArrange);
        await tester.scrollUntilVisible(arrange, 360,
            scrollable: find
                .descendant(
                    of: find.byType(HomeFlow),
                    matching: find.byType(Scrollable))
                .first);
        await tester.pumpAndSettle();
        expect(arrange.hitTestable(), findsOneWidget);
        await tester.tap(arrange);
        await tester.pumpAndSettle();
        final back = find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.back);
        expect(tester.getTopLeft(back.last).dx, KubusSpace.s21,
            reason: 'the arrow stands on the edge of the page');
        expect(
            tester
                .getTopLeft(find
                    .byWidgetPredicate(
                        (w) => w is KubusIcon && w.glyph == KubusGlyph.drag)
                    .first)
                .dx,
            KubusSpace.s21);
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final (width, opening) in const [(960.0, false), (1440.0, true)]) {
    testWidgets('desktop Home at $width keeps each way in exactly once',
        (tester) async {
      await pumpHome(tester,
          desktop: true, signedIn: true, desktopWidth: width);
      expect(find.byType(DesktopHomeOpening),
          opening ? findsOneWidget : findsNothing);
      expect(
          tester
              .widget<HomeProgrammeChapter>(find.byType(HomeProgrammeChapter))
              .stair,
          opening ? isEmpty : isNotEmpty,
          reason: 'Studio and Node stand in the opening or in the programme');
    });
  }
  for (final desktop in const [false, true]) {
    final name = desktop ? 'desktop home' : 'mobile home';
    final leak = desktop ? 'L7/L8/L10/L11b' : 'L5/L6/L9/L11a';
    group('$name ($leak)', () {
      testWidgets('with a live session shows the artist account',
          (tester) async {
        final stats = RecordingStatsProvider();
        final following = _ShownFollowing();
        addTearDown(following.dispose);
        await pumpHome(tester,
            desktop: desktop,
            signedIn: true,
            stats: stats,
            followingProvider: following);
        if (desktop) {
          expect(
              find.byKey(const Key('desktop-home-greeting-fact')), findsNothing,
              reason: 'the Studio cube names the role (V1 point 18)');
          expect(
              tester
                  .widget<HomeProgrammeChapter>(
                      find.byType(HomeProgrammeChapter))
                  .stair,
              isEmpty,
              reason: 'the opening already carries Studio and Node');
        } else {
          expect(
              find.byWidgetPredicate((w) => w is HomeHeader && w.role != null),
              findsWidgets,
              reason: 'artist badge');
        }
        expect(copyChip, AppConfig.enableWeb3 ? findsWidgets : findsNothing,
            reason: 'wallet chip');
        if (AppConfig.enableWeb3) {
          final held = qaOwner().walletAddress;
          expect(tester.widget<HomeWallet>(copyChip.first).address,
              '${held.substring(0, 4)}...${held.substring(held.length - 4)}');
        }
        expect(find.text(l10n.homeNoStatsAvailableDescription), findsNothing);
        expect(find.byType(HomeFollowingSection), findsOneWidget,
            reason: 'phone and desktop Home share the provider-backed section');
        expect(
            find.descendant(
                of: find.byType(HomeFollow),
                matching: find.byType(HomeFollowingSection)),
            findsOneWidget,
            reason: 'the section is the body of the Follow chapter');
        expect(stats.requestedEntityIds, contains(qaOwner().walletAddress),
            reason: 'the signed-in wallet is queried for its stats');
        final sections = tester
            .widget<HomeFlow>(find.byType(HomeFlow))
            .sections
            .map((s) => s.id)
            .toList();
        expect(sections, isNot(contains('following')),
            reason:
                'the posts and events panels are part of the Follow chapter');
        expect(sections, containsAllInOrder(['follow', 'you', 'quick']),
            reason: 'Follow, account metrics and working actions keep order');
      });

      testWidgets('Following disabled removes its Home section',
          (tester) async {
        final following = HomeFollowingProvider(followingEnabled: false);
        addTearDown(following.dispose);
        await pumpHome(tester,
            desktop: desktop, signedIn: true, followingProvider: following);
        expect(find.byType(HomeFollowingSection), findsNothing);
        final sections = tester
            .widget<HomeFlow>(find.byType(HomeFlow))
            .sections
            .map((section) => section.id);
        expect(sections, isNot(contains('following')));
        expect(sections, containsAllInOrder(['you', 'quick']));
      });

      testWidgets('a live institution keeps its working stats ahead of actions',
          (tester) async {
        final stats = RecordingStatsProvider();
        await pumpHome(tester,
            desktop: desktop, signedIn: true, institution: true, stats: stats);
        expect(stats.requestedEntityIds, contains(qaOwner().walletAddress));
        final sections = tester
            .widget<HomeFlow>(find.byType(HomeFlow))
            .sections
            .map((s) => s.id)
            .toList();
        expect(sections, isNot(contains('following')),
            reason:
                'the posts and events panels are part of the Follow chapter');
        expect(sections, containsAllInOrder(['follow', 'you', 'quick']),
            reason: 'Follow, account metrics and working actions keep order');
      });

      testWidgets('after a forced sign-out shows no artist badge',
          (tester) async {
        final held = await pumpHome(tester, desktop: desktop, signedIn: false);
        expect(held!.isSignedIn, isFalse);
        expect(find.byType(HomeFollowingSection), findsNothing,
            reason: 'guests have no private Following shell');
        expect(find.byWidgetPredicate((w) => w is HomeHeader && w.role != null),
            findsNothing);
      });

      testWidgets('after a forced sign-out shows no wallet address chip',
          (tester) async {
        await pumpHome(tester, desktop: desktop, signedIn: false);
        expect(copyChip, findsNothing);
      });

      testWidgets(
          'after a forced sign-out asks for no stats of the held wallet',
          (tester) async {
        final stats = RecordingStatsProvider();
        await pumpHome(tester, desktop: desktop, signedIn: false, stats: stats);
        expect(stats.requestedEntityIds, isNot(contains(forcedSignOutWallet)));
        // A guest has no account-specific statistics to display.
        expect(find.text(l10n.homeNothingCounted), findsNothing);
      });

      testWidgets('a guest\'s You claims no count and has no tabs',
          (tester) async {
        await pumpHome(tester, desktop: desktop, signedIn: false);
        expect(
            find.text('Without an account there is nothing to count here yet.'),
            findsOneWidget);
        expect(find.byType(HomeTabs), findsNothing);
        expect(find.byType(HomeFeed, skipOffstage: false), findsOneWidget);
        expect(find.text(l10n.homeNothingCounted), findsNothing);
        // Follow above has the one Sign in button of the page.
        expect(find.text(l10n.commonSignIn), findsOneWidget);
      });

      testWidgets('a signed-in walletless account gets account-specific copy',
          (tester) async {
        await pumpHome(
          tester,
          desktop: desktop,
          signedIn: true,
          walletless: true,
        );
        expect(find.text(l10n.homeGuestNotCounted), findsNothing);
        expect(find.text(l10n.homeNumbersNotCounted), findsOneWidget);
      });

      for (final institution in [false, true]) {
        testWidgets(
            'without a wallet the ${institution ? 'hub' : 'Studio'} cube still opens it',
            (tester) async {
          final prior = FlutterError.onError;
          final routes = <String>[];
          await pumpHome(tester,
              desktop: desktop,
              signedIn: true,
              walletless: true,
              institution: institution,
              onRoute: routes.add);
          final label =
              institution ? l10n.commonInstitution : l10n.homeBoardStudio;
          final cube = find.byWidgetPredicate(
              (widget) => widget is KubusCube && widget.item.label == label);
          expect(cube, findsOneWidget);
          FlutterError.onError = (_) {};
          tester.widget<KubusCube>(cube).item.onPressed!();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          FlutterError.onError = prior;
          if (desktop) {
            // The shell opens its own page for it.
            expect(routes, [institution ? '/institution' : '/artist-studio']);
            return;
          }
          expect(find.byType(institution ? InstitutionHub : ArtistStudio),
              findsOneWidget);
        });
      }

      testWidgets('with Search open, Home under it is out of reach',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpHome(tester, desktop: desktop, signedIn: false);
        List<FocusNode> reachable() => [
              for (final node in FocusManager.instance.rootScope.descendants)
                if (node.canRequestFocus &&
                    !node.skipTraversal &&
                    node.context?.findAncestorWidgetOfExactType<HomeFlow>() !=
                        null)
                  node,
            ];
        SemanticsFinder spoken() => find.semantics
            .byLabel(RegExp(RegExp.escape(l10n.homeBoardArrange)));
        expect(reachable(), isNotEmpty);
        expect(spoken(), findsOne);
        if (desktop) {
          await tester.tap(find.byKey(const Key('desktop-home-search-field')));
        } else {
          tester.widget<HomeHeader>(find.byType(HomeHeader)).search();
        }
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(HomeSearch), findsOneWidget);
        expect(reachable(), isEmpty);
        expect(spoken(), findsNothing);
        semantics.dispose();
      });

      testWidgets('after a forced sign-out keeps the guest layout order',
          (tester) async {
        await pumpHome(tester, desktop: desktop, signedIn: false);
        final sections =
            tester.widget<HomeFlow>(find.byType(HomeFlow)).sections;
        expect(sections.map((e) => e.id).take(4),
            containsAllInOrder(['near', 'programme', 'follow']));
      });
    });
  }

  testWidgets('desktop greeting clears the previous name during account switch',
      (tester) async {
    const firstId = '11111111-1111-4111-8111-111111111111';
    const secondId = '22222222-2222-4222-8222-222222222222';
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    AccountSessionFixture.start(accountId: firstId);
    addTearDown(AccountSessionFixture.end);
    profile.setCurrentUser(qaOwner().copyWith(
      id: firstId,
      userId: firstId,
      walletAddress: '',
      displayName: 'First Account Name',
    ));

    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: qaShellHost(const DesktopHomeScreen()),
      profileProvider: profile,
      size: const Size(1440, 1800),
    );
    FlutterError.onError = previousOnError;

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(find.textContaining('First Account Name'), findsOneWidget);

    AccountSessionFixture.start(accountId: secondId);
    expect(profile.currentUser, isNull,
        reason: 'the old profile is cleared synchronously with the session');
    // The app announces a switch of accounts (BackendApiService does).
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    expect(find.textContaining('First Account Name'), findsNothing);

    profile.setCurrentUser(qaOwner().copyWith(
      id: secondId,
      userId: secondId,
      walletAddress: '',
      displayName: 'Second Account Name',
    ));
    await tester.pump();
    expect(find.textContaining('Second Account Name'), findsOneWidget);
    expect(find.textContaining('First Account Name'), findsNothing);
  });
}
