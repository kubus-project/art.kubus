import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/core/app_initializer.dart';
import 'package:art_kubus/features/web3/web3_entry_gate.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/platform_deep_link_listener_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/auth/forgot_password_screen.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:art_kubus/services/notification_direct_target.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_profile_test_helpers.dart';

class _WalletDispatchProbe extends WalletProvider {
  _WalletDispatchProbe() : super(deferInit: true);

  int dispatchCount = 0;

  @override
  Future<bool> dispatchExternalWalletReturn(Uri uri) async {
    dispatchCount++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const gatedNamedRoutes = <String>[
    '/connect-wallet',
    '/wallet_connect',
    '/connect_wallet',
    '/import-wallet',
    '/web3',
  ];
  const labsRoutes = <String>['/governance', '/marketplace'];

  storeProfileTest('named and Labs routes fail closed to the main destination',
      () {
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

  storeProfileWidgetTest(
      'the app route builder opens the store shell for web3 addresses',
      (tester) async {
    final builtScreens = <String, Widget>{};
    final addresses = <String>{
      ...gatedNamedRoutes,
      ...labsRoutes,
      ...Web3EntryGate.gatedRoutes,
      '/n/123?tab=nft',
      'artkubus://walletconnect?uri=wc%3Aexample',
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            for (final address in addresses) {
              final route = ArtKubus.buildRouteForTesting(
                RouteSettings(name: address),
              );
              expect(route, isA<MaterialPageRoute<dynamic>>(), reason: address);
              final page = route as MaterialPageRoute<dynamic>;
              expect(
                page.settings.name,
                anyOf('/', Web3EntryGate.storeFallbackDestination),
                reason: '$address must resolve to the store shell route',
              );
              builtScreens[address] = page.builder(context);
            }
            builtScreens['/ar'] = (ArtKubus.buildRouteForTesting(
              const RouteSettings(name: '/ar'),
            ) as MaterialPageRoute<dynamic>)
                .builder(context);
            builtScreens['/forgot-password'] = (ArtKubus.buildRouteForTesting(
              const RouteSettings(name: '/forgot-password'),
            ) as MaterialPageRoute<dynamic>)
                .builder(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    for (final address in addresses) {
      expect(
        builtScreens[address],
        isA<AppInitializer>(),
        reason: '$address must build the app shell initializer in the store',
      );
    }
    expect(builtScreens['/ar'], isA<ARScreen>());
    expect(builtScreens['/forgot-password'], isA<ForgotPasswordScreen>());
  });

  storeProfileTest(
      'navigation definitions and old quick-action state omit web3', () async {
    final keys = NavigationProvider.screenDefinitions.keys.toSet();
    expect(keys, isNot(contains('wallet')));
    expect(keys, isNot(contains('dao_hub')));
    expect(keys, isNot(contains('marketplace')));
    expect(keys, contains('institution_hub'));
    expect(keys, contains('events'));
    expect(keys, contains('achievements'));
    expect(keys, contains('kubus_node'));

    final oldVisitTime = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'screen_visit_counts':
          'wallet:4,marketplace:3,dao_hub:2,community:5,profile:2',
      'screen_last_visit_times':
          'wallet:$oldVisitTime,marketplace:$oldVisitTime,dao_hub:$oldVisitTime,community:$oldVisitTime,profile:$oldVisitTime',
    });
    addTearDown(
        () => SharedPreferences.setMockInitialValues(<String, Object>{}));
    final navigation = NavigationProvider();
    addTearDown(navigation.dispose);
    navigation.trackScreenVisit('community');
    await navigation.initialize();

    expect(navigation.visitCounts['community'], 6);
    expect(navigation.visitCounts['profile'], 2);
    expect(
      navigation.visitCounts.keys,
      isNot(contains(anyOf('wallet', 'marketplace', 'dao_hub'))),
    );
    final quickActionKeys =
        navigation.getQuickActionScreens().map((screen) => screen.key).toSet();
    expect(quickActionKeys, contains('community'));
    expect(
      quickActionKeys,
      isNot(contains(anyOf('wallet', 'marketplace', 'dao_hub'))),
    );
    expect(
      navigation.getFrequentScreensData().map((screen) => screen.key),
      isNot(contains(anyOf('wallet', 'marketplace', 'dao_hub'))),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('screen_visit_counts'), 'community:6,profile:2');
    expect(prefs.getString('screen_last_visit_times'), contains('profile:'));
    navigation.trackScreenVisit('wallet');
    expect(navigation.visitCounts, isNot(contains('wallet')));
  });

  storeProfileTest(
      'web3 notification targets are blocked and taps open Updates', () {
    final handler = NotificationHandler();
    final destinations = <String>[];
    handler.onNavigate =
        (destination) => destinations.add(destination.uri.path);
    addTearDown(() => handler.onNavigate = null);

    for (final type in Web3EntryGate.gatedNotificationTypes) {
      expect(
        directNotificationDestination(<String, Object>{
          notificationDirectTargetKey: true,
          'type': type,
          'actionUrl': '/wallet',
        }),
        isNull,
        reason: '$type must not dispatch into the wallet in the store profile',
      );
      expect(
        () => handler.handleNotificationPayloadForTesting(
          jsonEncode(<String, Object>{'type': type, 'amount': 99}),
        ),
        returnsNormally,
      );
    }

    expect(
      destinations,
      List<String>.filled(
        Web3EntryGate.gatedNotificationTypes.length,
        '/notifications',
      ),
    );
  });

  storeProfileTest(
      'backend event notification taps use the current Updates route', () {
    final handler = NotificationHandler();
    final destinations = <String>[];
    handler.onNavigate =
        (destination) => destinations.add(destination.uri.path);
    addTearDown(() => handler.onNavigate = null);

    handler.handleNotificationPayloadForTesting(
      jsonEncode(<String, Object>{'type': 'ar_event', 'eventId': 'event-17'}),
    );

    expect(destinations, <String>['/notifications']);
  });

  storeProfileTest(
      'community, message, achievement and collection taps use Updates', () {
    final handler = NotificationHandler();
    final destinations = <String>[];
    handler.onNavigate =
        (destination) => destinations.add(destination.uri.path);
    addTearDown(() => handler.onNavigate = null);

    for (final type in const <String>[
      'community_post',
      'direct_message',
      'achievement',
      'collection',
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
      expect(destinations.last, '/notifications', reason: type);
    }
  });

  storeProfileTest('wallet return deep link is consumed without dispatch', () {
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

  storeProfileTest('main and Labs route owners use the central gate', () {
    final main = File('lib/main.dart').readAsStringSync();
    final labs = File('lib/utils/kubus_labs_feature.dart').readAsStringSync();
    final notification =
        File('lib/services/notification_handler.dart').readAsStringSync();
    final deepLinks = File(
      'lib/providers/platform_deep_link_listener_provider.dart',
    ).readAsStringSync();

    expect(main, contains('Web3EntryGate.failClosedDestination(name)'));
    expect(main, contains('if (!AppConfig.allowsDestination(destination))'));
    expect(labs, contains('feature?.isAvailable == true ? feature : null'));
    expect(
      notification,
      contains('directNotificationDestination(data)'),
      reason: 'notification taps resolve their destination before dispatch',
    );
    final activityNavigation =
        File('lib/utils/activity_navigation.dart').readAsStringSync();
    expect(
      activityNavigation,
      contains('if (!AppConfig.allowsDestination(destination)) return false;'),
    );
    expect(deepLinks, contains('if (Web3EntryGate.enabled)'));
  });

  storeProfileTest(
      'route dispatch owners outside gated screens consult the central gate',
      () {
    final lib = Directory('lib');
    final gateCall = RegExp(
      r'Web3EntryGate\.(canOpenRoute|failClosedDestination|canShowScreenKey|canHandleNotificationType|enabled)|AppConfig\.allowsDestination',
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
      if (path == 'lib/config/api_keys.dart' ||
          path.endsWith('/lib/config/api_keys.dart')) {
        continue;
      }
      if (isWhollyWeb3Screen(path) ||
          path.endsWith('/features/web3/web3_entry_gate.dart') ||
          path.endsWith('/config/app_destination.dart') ||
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
          .any((path) => path.endsWith('/utils/activity_navigation.dart')),
      isTrue,
    );
  });
}
