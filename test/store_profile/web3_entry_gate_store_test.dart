import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/web3/web3_entry_gate.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/platform_deep_link_listener_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_governance_hub_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_marketplace_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_wallet_screen.dart';
import 'package:art_kubus/screens/season0/season0_screen.dart';
import 'package:art_kubus/screens/settings/availability_node_operator_screen.dart';
import 'package:art_kubus/screens/web3/artist/collection_creator.dart';
import 'package:art_kubus/screens/web3/dao/dao_analytics.dart';
import 'package:art_kubus/screens/web3/dao/governance_hub.dart';
import 'package:art_kubus/screens/web3/marketplace/marketplace.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/screens/web3/wallet/nft_gallery.dart';
import 'package:art_kubus/screens/web3/wallet/qr_scanner_screen.dart';
import 'package:art_kubus/screens/web3/wallet/receive_token_screen.dart';
import 'package:art_kubus/screens/web3/wallet/send_token_screen.dart';
import 'package:art_kubus/screens/web3/wallet/token_swap.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_backup_protection_screen.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _WalletDispatchProbe extends WalletProvider {
  _WalletDispatchProbe() : super(deferInit: true);

  int dispatchCount = 0;

  @override
  Future<bool> dispatchExternalWalletReturn(Uri uri) async {
    dispatchCount++;
    return true;
  }
}

class _StoreHomeSentinel extends StatelessWidget {
  const _StoreHomeSentinel();

  @override
  Widget build(BuildContext context) => const Text('store-home');
}

class _GatedScreenSentinel extends StatelessWidget {
  const _GatedScreenSentinel();

  @override
  Widget build(BuildContext context) => const Text('gated-screen');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    if (AppConfig.web3Enabled) {
      fail(
        'Store-profile tests require --dart-define=KUBUS_WEB3_ENABLED=false.',
      );
    }
  });

  const gatedNamedRoutes = <String>[
    '/connect-wallet',
    '/wallet_connect',
    '/connect_wallet',
    '/import-wallet',
    '/web3',
  ];
  const labsRoutes = <String>['/governance', '/marketplace'];

  test('named and Labs routes fail closed to the main destination', () {
    for (final route in <String>[...gatedNamedRoutes, ...labsRoutes]) {
      expect(
        Web3EntryGate.failClosedDestination(route),
        Web3EntryGate.storeFallbackDestination,
        reason: '$route must fail closed in the store profile',
      );
    }

    for (final route in Web3EntryGate.gatedRoutes) {
      expect(Web3EntryGate.failClosedDestination(route), '/main',
          reason: '$route is a gated web3 entry');
    }
    expect(Web3EntryGate.canOpenRoute('/wallet/availability-node'), isTrue,
        reason: 'this legacy alias opens the non-web3 kubus Node screen');
    expect(Web3EntryGate.canOpenRoute('/settings/availability-node'), isTrue);
    expect(
      Web3EntryGate.canOpenRoute('/settings/availability-node/advanced'),
      isFalse,
    );
    expect(Web3EntryGate.canOpenRoute('/wallet/?tab=home'), isFalse);
    expect(Web3EntryGate.canOpenRoute('/wallet/home/nested'), isFalse);
    expect(Web3EntryGate.canOpenRoute('wallet/connect'), isFalse);
    expect(Web3EntryGate.canOpenRoute('/marketplace/item/1'), isFalse);
    expect(Web3EntryGate.canOpenRoute('/n/123?tab=nft'), isFalse);
    expect(
      Web3EntryGate.canOpenRoute('artkubus://walletconnect?uri=wc%3Aexample'),
      isFalse,
    );
  });

  testWidgets('a gated named route builds only the existing home fallback',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final routeScreens = <String, Widget Function()>{
      '/connect-wallet': () => const ConnectWallet(),
      '/wallet_connect': () => const ConnectWallet(),
      '/connect_wallet': () => const ConnectWallet(),
      '/import-wallet': () => const ConnectWallet(initialStep: 1),
      '/wallet': () => const WalletHome(),
      '/wallet/home': () => const WalletHome(),
      '/wallet/connect': () => const ConnectWallet(),
      '/wallet/import': () => const ConnectWallet(initialStep: 1),
      '/wallet/mnemonic': () => const MnemonicRevealScreen(),
      '/wallet/nft-gallery': () => const NFTGallery(),
      '/wallet/receive': () => const ReceiveTokenScreen(),
      '/wallet/send': () => const SendTokenScreen(),
      '/wallet/backup': () => const WalletBackupProtectionScreen(),
      '/token-swap': () => const TokenSwap(),
      '/swap': () => const TokenSwap(),
      '/governance': () => const GovernanceHub(),
      '/dao': () => const GovernanceHub(),
      '/marketplace': () => const Marketplace(),
      '/collection/create': () => const CollectionCreator(),
      '/season0': () => const Season0Screen(),
      '/settings/availability-node/advanced': () =>
          const AvailabilityNodeOperatorScreen(),
    };
    final gatedScreenTypes = <Type>[
      ConnectWallet,
      DesktopConnectWalletScreen,
      MnemonicRevealScreen,
      NFTGallery,
      QRScannerScreen,
      ReceiveTokenScreen,
      SendTokenScreen,
      TokenSwap,
      WalletBackupProtectionScreen,
      WalletHome,
      DAOAnalytics,
      GovernanceHub,
      GovernanceWorkspace,
      DesktopGovernanceHubScreen,
      Marketplace,
      DesktopMarketplaceScreen,
      DesktopWalletScreen,
      AvailabilityNodeOperatorScreen,
      CollectionCreator,
      Season0Screen,
    ];
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        onGenerateRoute: (settings) {
          final route = settings.name ?? '/';
          final fallback = Web3EntryGate.failClosedDestination(route);
          final destination = fallback ?? route;
          return MaterialPageRoute<void>(
            settings: RouteSettings(name: destination),
            builder: (_) => destination == '/main'
                ? const _StoreHomeSentinel()
                : routeScreens[destination]?.call() ??
                    const _GatedScreenSentinel(),
          );
        },
        home: const _StoreHomeSentinel(),
      ),
    );
    await tester.pumpAndSettle();
    for (final route in <String>[
      ...gatedNamedRoutes,
      ...labsRoutes,
      ...Web3EntryGate.gatedRoutes,
    ]) {
      navigatorKey.currentState!.pushNamed<void>(route);
      await tester.pumpAndSettle();
      for (final type in gatedScreenTypes) {
        expect(find.byType(type), findsNothing,
            reason: '$route built ${type.toString()}');
      }
      expect(find.byType(_GatedScreenSentinel), findsNothing,
          reason: '$route did not fail closed to the home destination');
      expect(tester.takeException(), isNull, reason: route);
    }
    expect(find.byType(_StoreHomeSentinel), findsWidgets);
  });

  test('navigation definitions omit web3 and retain backend destinations', () {
    final keys = NavigationProvider.screenDefinitions.keys.toSet();
    expect(keys, isNot(contains('wallet')));
    expect(keys, isNot(contains('dao_hub')));
    expect(keys, isNot(contains('marketplace')));
    expect(keys, contains('institution_hub'));
    expect(keys, contains('events'));
    expect(keys, contains('achievements'));
    expect(keys, contains('kubus_node'));
  });

  test('gated notification types have no destination and do not throw', () {
    final handler = NotificationHandler();
    final destinations = <String>[];
    handler.onNavigate = (route, _) => destinations.add(route);
    addTearDown(() => handler.onNavigate = null);

    for (final type in Web3EntryGate.gatedNotificationTypes) {
      expect(
        () => handler.handleNotificationPayloadForTesting(
          jsonEncode(<String, Object>{'type': type, 'amount': 99}),
        ),
        returnsNormally,
      );
    }

    expect(destinations, isEmpty);
  });

  test('backend event notifications still open their event', () {
    final handler = NotificationHandler();
    final destinations = <String>[];
    handler.onNavigate = (route, _) => destinations.add(route);
    addTearDown(() => handler.onNavigate = null);

    handler.handleNotificationPayloadForTesting(
      jsonEncode(<String, Object>{'type': 'ar_event', 'eventId': 'event-17'}),
    );

    expect(destinations, <String>['/en/events/event-17']);
  });

  test('community, message, achievement and collection notifications remain',
      () {
    final handler = NotificationHandler();
    final destinations = <String>[];
    handler.onNavigate = (route, _) => destinations.add(route);
    addTearDown(() => handler.onNavigate = null);

    for (final (type, expectedRoute) in const <(String, String)>[
      ('community_post', '/community'),
      ('direct_message', '/messages'),
      ('achievement', '/profile'),
      ('collection', '/profile'),
    ]) {
      handler.handleNotificationPayloadForTesting(
        jsonEncode(<String, Object>{
          'type': type,
          'conversationId': 'conversation-1',
          'achievementId': 'achievement-1',
          'postId': 'post-1',
          'collectionType': 'saved',
        }),
      );
      expect(destinations.last, expectedRoute, reason: type);
    }
  });

  test('wallet return deep link is consumed without dispatch', () {
    final listener = PlatformDeepLinkListenerProvider();
    final wallet = _WalletDispatchProbe();
    listener.setWalletProviderForTesting(wallet);

    listener.processUriForTesting(
      Uri.parse('artkubus://walletconnect?uri=wc%3Aexample'),
    );

    expect(wallet.dispatchCount, 0);
    listener.dispose();
    wallet.dispose();
  });

  test('main and Labs route owners use the central gate', () {
    final main = File('lib/main.dart').readAsStringSync();
    final labs = File('lib/utils/kubus_labs_feature.dart').readAsStringSync();
    final notification =
        File('lib/services/notification_handler.dart').readAsStringSync();
    final deepLinks = File(
      'lib/providers/platform_deep_link_listener_provider.dart',
    ).readAsStringSync();

    expect(main, contains('Web3EntryGate.failClosedDestination(name)'));
    expect(main, contains('if (AppConfig.web3Enabled) ...{'));
    expect(labs, contains('feature?.isAvailable == true ? feature : null'));
    expect(notification, contains('if (!Web3EntryGate.canOpenRoute(route))'));
    expect(deepLinks, contains('if (Web3EntryGate.enabled)'));
  });

  test('route dispatch owners outside gated screens consult the central gate',
      () {
    final lib = Directory('lib');
    final gateCall = RegExp(
      r'Web3EntryGate\.(canOpenRoute|failClosedDestination|canShowScreenKey|canHandleNotificationType|enabled)',
    );
    final routeOwners = <String>[];

    bool isWhollyWeb3Screen(String path) =>
        path.contains('/screens/web3/wallet/') ||
        path.contains('/screens/web3/dao/') ||
        path.contains('/screens/web3/marketplace/') ||
        path.endsWith('/screens/web3/artist/collection_creator.dart') ||
        path.endsWith(
          '/screens/desktop/web3/desktop_connect_wallet_screen.dart',
        ) ||
        path.endsWith('/screens/desktop/web3/desktop_wallet_screen.dart') ||
        path.endsWith(
          '/screens/desktop/web3/desktop_governance_hub_screen.dart',
        ) ||
        path.endsWith(
          '/screens/desktop/web3/desktop_marketplace_screen.dart',
        );

    for (final entity in lib.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll('\\', '/');
      if (isWhollyWeb3Screen(path) ||
          path.endsWith('/features/web3/web3_entry_gate.dart') ||
          path.contains('/packages/kubus_web3_runtime_')) {
        continue;
      }
      final source = entity.readAsStringSync();
      final code = source
          .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
          .replaceAll(RegExp(r'//[^\n]*'), '');
      final namesGatedRoute = Web3EntryGate.gatedRoutes.any(
        (route) => code.contains("'$route'") || code.contains('"$route"'),
      );
      if (!namesGatedRoute) continue;
      routeOwners.add(path);
      expect(
        code,
        matches(gateCall),
        reason: '$path dispatches a gated route without the shared entry gate',
      );
    }

    expect(
      routeOwners
          .any((path) => path.endsWith('/services/notification_handler.dart')),
      isTrue,
    );
    expect(
      routeOwners
          .any((path) => path.endsWith('/utils/activity_navigation.dart')),
      isTrue,
    );
  });
}
