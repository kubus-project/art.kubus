import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/app_initializer.dart';
import 'package:art_kubus/core/deep_link_bootstrap_screen.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/widgets/notifications/kubus_notifications_sheet.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingNavigatorObserver extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount += 1;
    super.didPush(route, previousRoute);
  }
}

void main() {
  test('notification routes preserve IDs and query-only public entries', () {
    final mint = RecentActivity(
        id: 'mint',
        title: '',
        description: '',
        timestamp: DateTime.now(),
        isRead: false,
        category: ActivityCategory.nft,
        actionUrl: 'app://artwork/Aa');
    expect(isActivityAvailable(mint), AppConfig.enableWeb3);
    expect(
        KubusNotificationsSheet.isNotificationItem(mint), AppConfig.enableWeb3);
    final links = {
      'app://community/posts/Aa': AppDestination.post,
      'app:///users/Aa': AppDestination.profile,
      '/artwork/Aa': AppDestination.artwork,
      '/markers/Aa?open=claims': AppDestination.marker,
      '/?type=nft&id=Aa': AppDestination.collectible,
    };
    for (final link in links.entries) {
      final item = RecentActivity(
          id: 'notice',
          title: '',
          description: '',
          timestamp: DateTime.now(),
          isRead: false,
          category: ActivityCategory.system,
          metadata: {'action_url': link.key});
      expect(AppDestination.resolve(item), link.value);
      final uri = AppDestination.address(item)!;
      expect(uri.pathSegments.lastOrNull ?? uri.queryParameters['id'], 'Aa');
      expect(isActivityAvailable(item),
          AppConfig.enableWeb3 || link.value != AppDestination.collectible);
    }
  });
  for (final desktop in [false, true]) {
    for (final lang in ['en', 'sl']) {
      testWidgets(
          'generated links agree with sheet and dispatch $lang desktop=$desktop',
          (t) async {
        String? opened;
        const start = Scaffold(body: Text('start'));
        await t.pumpWidget(MaterialApp(
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: desktop
                ? DesktopShellScope(
                    pushScreen: (_) {},
                    popScreen: () {},
                    navigateToRoute: (v) => opened = v,
                    openNotifications: () {},
                    openFunctionsPanel: (_, {Widget? content}) {},
                    setFunctionsPanelContent: (_) {},
                    closeFunctionsPanel: () {},
                    canPop: false,
                    child: start)
                : start));
        final c = t.element(find.text('start'));
        final nav = Navigator.of(c);
        for (final (url, route) in [
          ('app://rewards', '/wallet'),
          ('app://trade/123', '/marketplace'),
          ('app:///wallet', '/wallet'),
          ('/marketplace', '/marketplace'),
          ('app://wallet/availability-node', '/kubus-node')
        ]) {
          opened = null;
          final a = RecentActivity(
              id: url,
              title: 'test',
              description: '',
              timestamp: DateTime.now(),
              isRead: false,
              category: url.contains('rewards')
                  ? ActivityCategory.reward
                  : ActivityCategory.system,
              actionUrl: url);
          final permitted = AppConfig.enableWeb3 || route == '/kubus-node';
          final result = ActivityNavigation.open(c, a);
          await t.idle();
          final pushed = nav.canPop();
          if (pushed) nav.pop();
          await t.pumpAndSettle();
          expect(await result, permitted, reason: url);
          expect(isActivityAvailable(a), permitted, reason: url);
          expect(KubusNotificationsSheet.isNotificationItem(a), permitted,
              reason: url);
          expect(opened, desktop && permitted ? route : null, reason: url);
          expect(pushed, !desktop && permitted, reason: url);
        }
      });
    }
  }

  testWidgets(
      'collectible aliases never seed a store route, Node keeps its own route',
      (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = t.element(find.byType(Scaffold));
    Widget build(String path) =>
        (ArtKubus.buildRoute(RouteSettings(name: path)) as MaterialPageRoute)
            .builder(context);
    expect(build('/wallet/availability-node'), isA<KubusNodeScreen>());
    final links = DeepLinkProvider();
    for (final path in [
      '/n/a',
      '/nfts/example',
      '/collectible/example',
      '/en/collectibles/example',
      '/sl/zbirateljski-predmeti/example',
      '/?type=nft&id=example'
    ]) {
      expect(
          build(path),
          AppConfig.enableWeb3
              ? isA<DeepLinkBootstrapScreen>()
              : isA<AppInitializer>(),
          reason: path);
      final target = const ShareDeepLinkParser().parse(Uri.parse(path));
      expect(target, isNotNull, reason: path);
      links.setPending(target);
      expect(links.consumePending(), AppConfig.enableWeb3 ? isNotNull : isNull,
          reason: path);
    }
    links.dispose();
  });
  testWidgets(
    'ActivityNavigation.open uses DesktopShellScope when available (no fullscreen push)',
    (tester) async {
      final observer = _RecordingNavigatorObserver();

      final pushedScreens = <Widget>[];
      void pushScreen(Widget screen) => pushedScreens.add(screen);

      late BuildContext buttonContext;

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          navigatorObservers: [observer],
          home: DesktopShellScope(
            pushScreen: pushScreen,
            popScreen: () {},
            navigateToRoute: (_) {},
            openNotifications: () {},
            openFunctionsPanel: (_, {Widget? content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: true,
            child: Builder(
              builder: (context) {
                buttonContext = context;
                return Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        final activity = RecentActivity(
                          id: 'a1',
                          title: 'New comment',
                          description: 'Someone commented',
                          timestamp: DateTime.now(),
                          category: ActivityCategory.comment,
                          isRead: false,
                          metadata: const <String, dynamic>{
                            'postId': 'post_123',
                          },
                        );

                        await ActivityNavigation.open(context, activity);
                      },
                      child: const Text('Open'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );

      // MaterialApp pushes an initial route; record baseline pushes so we can
      // assert we do not add a fullscreen push when DesktopShellScope is present.
      final baselinePushes = observer.pushCount;

      expect(pushedScreens, isEmpty);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // DesktopShellScope should have been used instead of a Navigator push.
      expect(pushedScreens.length, 1);
      expect(observer.pushCount, baselinePushes);

      // Also sanity check we were operating from a context that can see the scope.
      expect(DesktopShellScope.of(buttonContext), isNotNull);
    },
  );
}
