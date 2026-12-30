import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

/// R45 (search-home increment 1): a pushed page has one Back, on the rail, and
/// a page without its own head gets the family's rising title.
void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<DeepLinkProvider> pumpShell(WidgetTester tester, Size size) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      extraProviders: [
        ChangeNotifierProvider.value(value: links),
        ChangeNotifierProvider(create: (_) => SupportCenterProvider()),
      ],
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
    return links;
  }

  Future<void> push(WidgetTester tester, Widget page) async {
    tester
        .widget<DesktopShellScope>(find.byType(DesktopShellScope))
        .pushScreen(page);
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  for (final width in [900.0, 1440.0]) {
    testWidgets('arranging Home has one Back, on the rail, at $width',
        (tester) async {
      await pumpShell(tester, Size(width, 3000));
      final back = find.byTooltip('Back');
      final arranging = find.byType(ReorderableDragStartListener);
      Future<void> arrange() async {
        final open = find.byKey(const ValueKey<String>('home-arrange'));
        await tester.scrollUntilVisible(open, 600,
            scrollable: find
                .descendant(
                    of: find.byType(HomeFlow),
                    matching: find.byType(Scrollable))
                .first,
            maxScrolls: 100);
        await settle(tester);
        await tester.tap(open);
        await settle(tester);
        expect(arranging, findsWidgets);
        expect(back, findsOneWidget);
        expect(
            tester.getRect(back),
            Rect.fromLTWH(
                KubusIslandMetrics.uprightRailLeft(width), 40, 56, 48));
      }

      expect(back, findsNothing);
      await arrange();
      await tester.tap(back);
      await settle(tester);
      expect(arranging, findsNothing);
      expect(back, findsNothing);

      await arrange();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(back, findsNothing);

      await arrange();
      await tester.ensureVisible(find.text('Done'));
      await settle(tester);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(back, findsNothing);

      // Hidden behind another place, Home gives the rail its square back.
      await arrange();
      Future<void> go(KubusPlace place) async {
        tester
            .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
            .onPressed(place);
        await settle(tester);
      }

      await go(KubusPlace.community);
      expect(back, findsNothing);
      await go(KubusPlace.home);
      expect(arranging, findsWidgets);
      expect(back, findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('direct addresses open in the 1440px shell with one Back',
      (tester) async {
    const addresses = <String>[
      '/saved',
      '/achievements',
      '/badges',
      '/collab',
      '/support',
      '/messages',
    ];
    for (final address in addresses) {
      await pumpShell(tester, const Size(1440, 900));
      final destination = ShellRoutes.coldShellDestination(Uri.parse(address));
      expect(destination, isNotNull, reason: address);
      final shellContext = DesktopShellRegistry.instance.context;
      expect(shellContext, isNotNull, reason: address);
      expect(
        await ActivityNavigation.openDestination(shellContext!, destination!),
        isTrue,
        reason: address,
      );
      await settle(tester);

      expect(find.byType(KubusUprightIslands), findsOneWidget, reason: address);
      expect(find.byTooltip('Back'), findsOneWidget, reason: address);
      // One page, one head.
      expect(
        find.byWidgetPredicate(
            (w) => w is KubusSquareTitle && w.headingLevel == 1),
        findsOneWidget,
        reason: address,
      );
      await close(tester);
    }
  });

  for (final width in [900.0, 1440.0]) {
    testWidgets('Home search has one Back, on the rail, at $width',
        (tester) async {
      await pumpShell(tester, Size(width, 900));
      final back = find.byTooltip('Back');
      Future<void> open() async {
        if (width >= KubusGrid.desktopFrom) {
          await tester.tap(find.byKey(const Key('desktop-home-search-field')));
        } else {
          tester.widget<HomeHeader>(find.byType(HomeHeader)).search();
        }
        await settle(tester);
        expect(find.byType(HomeSearch), findsOneWidget);
        expect(back, findsOneWidget);
        expect(
            tester.getRect(back),
            Rect.fromLTWH(
                KubusIslandMetrics.uprightRailLeft(width), 40, 56, 48));
      }

      expect(back, findsNothing);
      await open();
      await tester.tap(back);
      await settle(tester);
      expect(find.byType(HomeSearch), findsNothing);
      expect(back, findsNothing);

      await open();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.byType(HomeSearch), findsNothing);
      expect(back, findsNothing);

      // Hidden behind another place, Home gives the rail its square back.
      await open();
      Future<void> go(KubusPlace place) async {
        tester
            .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
            .onPressed(place);
        await settle(tester);
      }

      await go(KubusPlace.community);
      expect(back, findsNothing);
      await go(KubusPlace.home);
      expect(back, findsOneWidget);
      await close(tester);
    });
  }

  for (final width in [900.0, 1440.0]) {
    testWidgets('a titled page has one Back on the rail at $width',
        (tester) async {
      await pumpShell(tester, Size(width, 900));
      expect(find.byTooltip('Back'), findsNothing);

      await push(
        tester,
        const DesktopSubScreen(
          title: 'Invites',
          child: SizedBox.expand(key: Key('body')),
        ),
      );
      final back = find.byTooltip('Back');
      expect(back, findsOneWidget);
      final left = KubusIslandMetrics.uprightRailLeft(width);
      expect(tester.getRect(back), Rect.fromLTWH(left, 40, 56, 48));
      final title = find.byType(KubusSquareTitle);
      expect(title, findsOneWidget);
      final body = tester.getRect(find.byKey(const Key('body')));
      expect(body.height, greaterThan(0));
      expect(body.bottom, 900);
      if (width >= 1024) {
        expect(body.left, moreOrLessEquals(500.33, epsilon: 1));
        expect(
            tester.getRect(title).left, moreOrLessEquals(155.08, epsilon: 1));
      } else {
        expect(body.top, greaterThanOrEqualTo(tester.getRect(title).bottom));
      }

      await tester.tap(back);
      await settle(tester);
      expect(find.byKey(const Key('body')), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
      await close(tester);
    });
  }

  for (final (page, place) in const [
    (SavedItemsScreen(embedded: true), KubusPlace.saved),
    (InvitesInboxScreen(embedded: true), KubusPlace.invites),
    (HomeUpdatesScreen(), KubusPlace.notifications),
  ]) {
    testWidgets('only ${place.name} is lit on its page', (tester) async {
      await pumpShell(tester, const Size(1440, 900));
      await push(tester, page);
      expect(
          tester
              .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
              .selected,
          {place});
      await close(tester);
    });
  }

  for (final (whose, id, place) in [
    ("one's own", qaOwner().id, KubusPlace.profile),
    ("another person's", 'other', KubusPlace.community),
  ]) {
    testWidgets('$whose public page lights ${place.name}, as on the phone',
        (tester) async {
      await pumpShell(tester, const Size(1440, 900));
      AccountSessionFixture.start(
          accountId: qaOwner().id, wallet: qaOwner().walletAddress);
      addTearDown(AccountSessionFixture.end);
      tester
          .element(find.byType(DesktopShellScope))
          .read<ProfileProvider>()
          .setCurrentUser(qaOwner());
      await push(tester, UserProfileScreen(userId: id));
      expect(
          tester
              .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
              .selected,
          {place});
      await close(tester);
    });
  }

  testWidgets('a post pushed bare has one Back, on the rail', (tester) async {
    await pumpShell(tester, const Size(1440, 900));
    await push(
      tester,
      PostDetailScreen(
        post: CommunityPost(
          id: 'post',
          authorName: 'Maja Novak',
          authorUsername: 'maja',
          content: 'From the atelier.',
          timestamp: DateTime.utc(2026, 10, 1),
        ),
      ),
    );
    final back = find.byTooltip('Back');
    expect(back, findsOneWidget);
    expect(tester.getRect(back), const Rect.fromLTWH(40, 40, 56, 48));
    await close(tester);
  });
}
