import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
      ],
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
