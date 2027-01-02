import 'dart:async';

import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/screens/map_markers/marker_editor_screen.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/map/marker_info_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/user_profile_navigation.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:art_kubus/widgets/navigation/kubus_inner_steps.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

/// A page opened over the whole desktop app keeps the app's menu, as a phone
/// page keeps its island.
void main() {
  final navigator = GlobalKey<NavigatorState>();

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> pumpShell(WidgetTester tester,
      {Size size = const Size(1440, 900)}) async {
    SharedPreferences.setMockInitialValues({});
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      navigatorKey: navigator,
      extraProviders: [
        ChangeNotifierProvider.value(value: links),
        ChangeNotifierProvider(create: (_) => SupportCenterProvider()),
        ChangeNotifierProvider<HomeFollowingProvider>(
            create: (_) => _Follows()),
      ],
      routes: {'/connect-wallet': (_) => const DesktopConnectWalletScreen()},
      child: const DesktopShell(),
    );
    FlutterError.onError = prior;
  }

  Future<void> open(WidgetTester tester, Widget page) async {
    navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  const body = Key('over-body');
  KubusPage page({
    KubusPlace place = KubusPlace.wallet,
    bool island = true,
    bool shellMenu = false,
    bool backHeld = false,
  }) =>
      KubusPage(
        title: 'Receive',
        place: place,
        island: island,
        shellMenu: shellMenu,
        backHeld: backHeld,
        slivers: const [SliverToBoxAdapter(child: _Taps(key: body))],
      );

  final rail = find.byType(KubusUprightIslands);
  final back = find.byTooltip('Back');
  Set<KubusPlace> marked(WidgetTester tester) =>
      tester.widget<KubusUprightIslands>(rail).selected;

  for (final width in [900.0, 1440.0, 2560.0]) {
    testWidgets('the menu and one Back stand where the app has them at $width',
        (tester) async {
      await pumpShell(tester, size: Size(width, 900));
      final own = tester.getRect(rail);
      await open(tester, page());
      expect(find.byKey(body), findsOneWidget);
      expect(tester.getRect(rail), own);
      expect(marked(tester), {KubusPlace.wallet});
      expect(back, findsOneWidget);
      expect(tester.getRect(back),
          Rect.fromLTWH(KubusIslandMetrics.uprightRailLeft(width), 40, 56, 48));
      // Nothing of the page lies under the menu.
      expect(tester.getRect(find.byKey(body)).left,
          greaterThanOrEqualTo(own.right));

      await tester.tap(back);
      await settle(tester);
      expect(find.byKey(body), findsNothing);
      expect(rail, findsOneWidget);
      expect(back, findsNothing);
      await close(tester);
    });
  }

  testWidgets('a page of a place without a square of its own marks Profile too',
      (tester) async {
    await pumpShell(tester);
    await open(tester, page(place: KubusPlace.studio));
    expect(marked(tester), {KubusPlace.studio, KubusPlace.profile});
    await close(tester);
  });

  testWidgets('a focused task has the whole window and its own Back',
      (tester) async {
    await pumpShell(tester);
    await open(tester, page(island: false));
    expect(find.byKey(body), findsOneWidget);
    expect(rail, findsNothing);
    expect(back, findsOneWidget);
    await close(tester);
  });

  testWidgets('Back is held while the page is busy', (tester) async {
    await pumpShell(tester);
    await open(tester, page(backHeld: true));
    expect(back, findsOneWidget);
    await tester.tap(back);
    await settle(tester);
    expect(find.byKey(body), findsOneWidget);
    await close(tester);
  });

  testWidgets('a place chosen there closes the page and opens in the app',
      (tester) async {
    await pumpShell(tester);
    await open(tester, page());
    tester.widget<KubusUprightIslands>(rail).onPressed(KubusPlace.community);
    await settle(tester);
    expect(find.byKey(body), findsNothing);
    expect(marked(tester), {KubusPlace.community});
    await close(tester);
  });

  testWidgets('a page that asks before it is left is asked, and stays',
      (tester) async {
    await pumpShell(tester);
    var asked = 0;
    await open(
      tester,
      PopScope<Object?>(
        canPop: false,
        onPopInvokedWithResult: (left, _) => asked += left ? 0 : 1,
        child: page(),
      ),
    );
    tester.widget<KubusUprightIslands>(rail).onPressed(KubusPlace.community);
    await settle(tester);
    expect(asked, 1);
    expect(find.byKey(body), findsOneWidget);
    await close(tester);
  });

  // Back walks a page's own steps; a chosen place takes the page as a whole.
  for (final hosted in [true, false]) {
    testWidgets(
        'a place chosen with a step open leaves a page '
        '${hosted ? 'in' : 'over'} the app', (tester) async {
      await pumpShell(tester);
      final stepped = _Stepped(child: page());
      if (hosted) {
        DesktopShellScope.of(DesktopShellRegistry.instance.context!)!
            .pushScreen(stepped);
        await settle(tester);
      } else {
        await open(tester, stepped);
      }
      final state = tester.state<_SteppedState>(find.byType(_Stepped));

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(state.steps, 1);
      expect(find.byKey(body), findsOneWidget);

      state.open();
      await settle(tester);
      tester.widget<KubusUprightIslands>(rail).onPressed(KubusPlace.community);
      await settle(tester);
      expect(state.steps, 1);
      expect(find.byKey(body), findsNothing);
      expect(marked(tester), {KubusPlace.community});
      await close(tester);
    });
  }

  testWidgets('a place chosen from a page of Settings leaves Settings',
      (tester) async {
    await pumpShell(tester, size: const Size(950, 834));
    await open(tester, const SettingsScreen());
    await tester.tap(find.byKey(const ValueKey('settings_row_looks')));
    await settle(tester);
    tester.widget<KubusUprightIslands>(rail).onPressed(KubusPlace.community);
    await settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(marked(tester), {KubusPlace.community});
    await close(tester);
  });

  testWidgets('an open step stays open when the page asks and is kept',
      (tester) async {
    await pumpShell(tester);
    var steps = 0;
    await open(
      tester,
      CreatorUnsavedGuard(
        dirty: true,
        child:
            KubusInnerSteps(open: true, onBack: () => steps++, child: page()),
      ),
    );
    tester.widget<KubusUprightIslands>(rail).onPressed(KubusPlace.community);
    await settle(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await settle(tester);
    expect(steps, 0);
    expect(find.byKey(body), findsOneWidget);

    tester.widget<KubusUprightIslands>(rail).onPressed(KubusPlace.community);
    await settle(tester);
    await tester.tap(find.text('Leave'));
    await settle(tester);
    expect(find.byKey(body), findsNothing);
    expect(marked(tester), {KubusPlace.community});
    await close(tester);
  });

  testWidgets('the page keeps what was done on it when the window changes',
      (tester) async {
    await pumpShell(tester);
    await open(tester, page());
    await tester.tap(find.byKey(body));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);

    tester.view.physicalSize = const Size(800, 900);
    await settle(tester);
    expect(rail, findsNothing);
    expect(find.text('1'), findsOneWidget);

    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester);
    expect(rail, findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a page with a plain heading gets the menu and the rising title',
      (tester) async {
    await pumpShell(tester);
    await open(
      tester,
      const DesktopSubScreen(title: 'Posts', child: SizedBox.expand(key: body)),
    );
    expect(rail, findsOneWidget);
    expect(marked(tester), isEmpty);
    expect(back, findsOneWidget);
    expect(find.byType(KubusSquareTitle), findsOneWidget);
    await tester.tap(back);
    await settle(tester);
    expect(find.byKey(body), findsNothing);
    await close(tester);
  });

  // Opened over the app, or left open while an upright tablet is turned.
  final opened = <String, Widget Function()>{
    'an event': () => EventDetailScreen(
          eventId: 'event-1',
          initialEvent: KubusEvent(id: 'event-1', title: 'Opening night'),
        ),
    'an exhibition': () => ExhibitionDetailScreen(
          exhibitionId: 'exhibition-1',
          initialExhibition: Exhibition(id: 'exhibition-1', title: 'Drawings'),
        ),
    'an institution': () =>
        const InstitutionDetailScreen(institutionId: 'institution-1'),
    'an artwork': () => const ArtDetailScreen(artworkId: 'artwork-1'),
    'a collection': () =>
        const CollectionDetailScreen(collectionId: 'collection-1'),
    'Updates': () => const HomeUpdatesScreen(),
    'the posts of a person': () => const ProfilePostsScreen(userId: 'ana'),
    'a post': () => PostDetailScreen(
          post: CommunityPost(
            id: 'post-1',
            authorId: 'ana',
            authorName: 'Ana',
            content: 'A walk along the river.',
            timestamp: DateTime(2026, 12, 1),
          ),
        ),
    'a conversation': () => ConversationScreen(
        conversation: Conversation(id: 'conversation-1', title: 'Ana')),
    'Following': () => HomeFollowingListScreen(onOpenCommunity: () {}),
    'a place without a record': () => MarkerInfoDetailScreen(
          marker: ArtMarker(
            id: 'marker-1',
            name: 'River wall',
            description: 'A painted wall.',
            position: const LatLng(46.0569, 14.5058),
            type: ArtMarkerType.streetArt,
            createdAt: DateTime(2026),
            createdBy: 'ana',
          ),
        ),
    'a badge': () => const BadgeDetailPage(code: 'first_discovery'),
    'the form of a map place': () => MarkerEditorScreen(
          isNew: false,
          marker: ArtMarker(
            id: 'marker-1',
            name: 'River wall',
            description: 'A painted wall.',
            position: const LatLng(46.0569, 14.5058),
            type: ArtMarkerType.streetArt,
            createdAt: DateTime(2026),
            createdBy: 'ana',
          ),
        ),
    // As a phone opens it, and as a page of the desktop app without a shell
    // in reach does.
    'Settings': () => const SettingsScreen(),
    'the wide Settings': () => const DesktopSettingsScreen(),
  };
  for (final width in const [950.0, 1194.0]) {
    for (final MapEntry(key: name, value: page) in opened.entries) {
      testWidgets('$name keeps the menu and one Back at $width',
          (tester) async {
        // The page while it is read is the page itself, not "not found".
        final answer = Completer<Response>();
        BackendApiService().setHttpClient(MockClient((_) => answer.future));
        addTearDown(() =>
            BackendApiService().setHttpClient(createPlatformHttpClient()));
        await pumpShell(tester, size: Size(width, 834));
        await open(tester, page());
        expect(rail, findsOneWidget);
        expect(back, findsOneWidget);
        expect(tester.getTopLeft(back),
            Offset(KubusIslandMetrics.uprightRailLeft(width), 40));
        await tester.tap(back);
        await settle(tester);
        expect(rail, findsOneWidget);
        expect(back, findsNothing);
        answer.complete(Response('{}', 400));
        await settle(tester);
        await close(tester);
      });
    }
  }

  testWidgets('Settings beside the menu: Back leaves its page, then Settings',
      (tester) async {
    await pumpShell(tester, size: const Size(950, 834));
    await open(tester, const SettingsScreen());
    // Nothing of the page lies under the menu.
    expect(tester.getRect(find.byKey(const Key('settings_body'))).left,
        greaterThanOrEqualTo(tester.getRect(rail).right));
    await tester.tap(find.byKey(const ValueKey('settings_row_looks')));
    await settle(tester);
    expect(find.byKey(const ValueKey('settings_row_looks')), findsNothing);
    await tester.tap(back);
    await settle(tester);
    expect(find.byKey(const ValueKey('settings_row_looks')), findsOneWidget);
    await tester.tap(back);
    await settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    await close(tester);
  });

  testWidgets('Settings on a phone has no island', (tester) async {
    await pumpProductSurface(tester,
        size: const Size(390, 844),
        navigatorKey: navigator,
        child: const SizedBox.shrink());
    await open(tester, const SettingsScreen());
    expect(find.byKey(const Key('settings_body')), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsNothing);
    expect(back, findsOneWidget);
    await close(tester);
  });

  testWidgets('the wallet opens Settings inside the app', (tester) async {
    await pumpShell(tester);
    DesktopShellScope.of(DesktopShellRegistry.instance.context!)!.pushScreen(
        const DesktopSubScreen(title: 'Wallet', child: WalletHome()));
    await settle(tester);
    await tester.tap(find.byTooltip('More').last);
    await settle(tester);
    await tester.tap(find.text('Settings').last);
    await settle(tester);
    expect(tester.widget<SettingsScreen>(find.byType(SettingsScreen)).desktop,
        isTrue);
    expect(find.byType(DesktopShell), findsOneWidget);
    expect(rail, findsOneWidget);
    expect(back, findsOneWidget);
    await close(tester);
  });

  testWidgets('a profile opened from there keeps them too', (tester) async {
    await pumpShell(tester, size: const Size(1194, 834));
    await open(tester, page());
    unawaited(UserProfileNavigation.open(
      tester.element(find.byKey(body)),
      userId: 'ana',
    ));
    await settle(tester);
    expect(find.byKey(body), findsNothing);
    expect(rail, findsOneWidget);
    expect(back, findsOneWidget);
    await close(tester);
  });

  testWidgets('without the app under it a page keeps its own Back',
      (tester) async {
    await pumpProductSurface(tester,
        size: const Size(1440, 900),
        navigatorKey: navigator,
        child: const SizedBox.shrink());
    await open(tester, page());
    expect(rail, findsNothing);
    expect(back, findsOneWidget);
    await close(tester);
  });

  group('connecting a wallet', () {
    testWidgets('opens inside the app and closes back into it', (tester) async {
      await pumpShell(tester);
      openConnectWallet(DesktopShellRegistry.instance.context!);
      await settle(tester);
      expect(find.byType(ConnectWallet), findsOneWidget);
      expect(rail, findsOneWidget);
      expect(back, findsOneWidget);
      // Not a page over the app: the app itself is still on screen.
      expect(find.byType(DesktopShell), findsOneWidget);

      (tester.state(find.byType(ConnectWallet)) as dynamic)
          .debugCloseConnectedWalletFlow();
      await settle(tester);
      expect(find.byType(ConnectWallet), findsNothing);
      expect(find.byType(DesktopShell), findsOneWidget);
      await close(tester);
    });

    testWidgets('from a page with unsaved words leaves them where they are',
        (tester) async {
      await pumpShell(tester);
      DesktopShellScope.of(DesktopShellRegistry.instance.context!)!
          .pushScreen(CreatorUnsavedGuard(
        dirty: true,
        child: Builder(
          builder: (context) => Material(
            child: TextButton(
              onPressed: () => openConnectWallet(context),
              child: const Text('Connect'),
            ),
          ),
        ),
      ));
      await settle(tester);
      await tester.tap(find.text('Connect'));
      await settle(tester);
      expect(find.byType(ConnectWallet), findsOneWidget);
      expect(find.text('Leave'), findsNothing);
      expect(rail, findsOneWidget);
      expect(back, findsOneWidget);
      await tester.tap(back);
      await settle(tester);
      expect(find.byType(ConnectWallet), findsNothing);
      expect(find.text('Connect'), findsOneWidget);
      await close(tester);
    });

    testWidgets('over the app has one Back, which goes up a step first',
        (tester) async {
      await pumpShell(tester);
      await open(tester, const DesktopConnectWalletScreen());
      expect(rail, findsOneWidget);
      expect(back, findsOneWidget);
      expect(find.byTooltip('Close'), findsNothing);

      await tester.tap(find.text('Link existing wallet').first);
      await settle(tester);
      expect(find.byType(TextField), findsOneWidget);
      expect(back, findsOneWidget);

      await tester.tap(back);
      await settle(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ConnectWallet), findsOneWidget);

      await tester.tap(back);
      await settle(tester);
      expect(find.byType(ConnectWallet), findsNothing);
      expect(rail, findsOneWidget);
      await close(tester);
    });
  }, skip: !AppConfig.web3Enabled);
}

/// Somebody signed in who follows nobody yet.
class _Follows extends HomeFollowingProvider {
  @override
  HomeFollowingState<CommunityPost> get posts =>
      const HomeFollowingState(HomeFollowingStatus.empty);

  @override
  HomeFollowingState<FollowedInstitutionEventDto> get events =>
      const HomeFollowingState(HomeFollowingStatus.empty);
}

class _Taps extends StatefulWidget {
  const _Taps({super.key});

  @override
  State<_Taps> createState() => _TapsState();
}

class _TapsState extends State<_Taps> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => setState(() => _count++),
        child: Text('$_count'),
      );
}

/// A page with one step open that Back closes.
class _Stepped extends StatefulWidget {
  const _Stepped({required this.child});

  final Widget child;

  @override
  State<_Stepped> createState() => _SteppedState();
}

class _SteppedState extends State<_Stepped> {
  bool _open = true;
  int steps = 0;

  void open() => setState(() => _open = true);

  @override
  Widget build(BuildContext context) => KubusInnerSteps(
        open: _open,
        onBack: () => setState(() {
          _open = false;
          steps++;
        }),
        child: widget.child,
      );
}
