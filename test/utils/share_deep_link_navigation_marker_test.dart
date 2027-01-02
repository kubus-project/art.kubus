import 'dart:async';

import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/utils/share_deep_link_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('marker deep link selects map tab and enqueues marker intent',
      (tester) async {
    final tabs = MainTabProvider();
    final mapIntents = MapDeepLinkProvider();
    const target = ShareDeepLinkTarget(type: ShareEntityType.marker, id: 'm1');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: tabs),
          ChangeNotifierProvider.value(value: mapIntents),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              return Center(
                child: TextButton(
                  onPressed: () {
                    // ignore: discarded_futures
                    ShareDeepLinkNavigation.open(context, target);
                  },
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();

    expect(tabs.index, 0);
    expect(mapIntents.pending?.markerId, 'm1');
  });

  // Opened from Home, a post or a person belongs to Home: Back returns there.
  // Only a link from outside the app gets a tab chosen for it.
  for (final (type, outside) in const [
    (ShareEntityType.post, 2),
    (ShareEntityType.profile, 2),
    (ShareEntityType.event, 3),
    (ShareEntityType.exhibition, 3),
    (ShareEntityType.collection, 3),
  ]) {
    for (final fromOutside in const [false, true]) {
      testWidgets(
          '${type.name} ${fromOutside ? 'from outside chooses its tab' : 'opened in the app keeps the tab'}',
          (tester) async {
        final tabs = MainTabProvider()..setIndex(1);
        await tester.pumpWidget(ChangeNotifierProvider.value(
          value: tabs,
          child: const MaterialApp(home: SizedBox.shrink()),
        ));
        final context = tester.element(find.byType(SizedBox).last);
        // The page itself is not built: no frame follows.
        unawaited(ShareDeepLinkNavigation.open(
          context,
          ShareDeepLinkTarget(type: type, id: 'x1'),
          fromOutside: fromOutside,
        ));
        expect(tabs.index, fromOutside ? outside : 1);
      });
    }
  }

  // The wide window keeps the same rule: only a link from outside changes the
  // place under the page.
  for (final (type, outside) in const [
    (ShareEntityType.post, '/community'),
    (ShareEntityType.event, '/home'),
    (ShareEntityType.exhibition, '/home'),
    (ShareEntityType.collection, '/home'),
  ]) {
    for (final fromOutside in const [false, true]) {
      testWidgets(
          'in the wide shell ${type.name} ${fromOutside ? 'from outside chooses its place' : 'opened in the app keeps the place'}',
          (tester) async {
        final calls = <String>[];
        await tester.pumpWidget(MaterialApp(
          home: DesktopShellScope(
            pushScreen: (screen) => calls.add('page'),
            popScreen: () {},
            navigateToRoute: calls.add,
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: false,
            child: const SizedBox(key: Key('from')),
          ),
        ));
        await ShareDeepLinkNavigation.open(
          tester.element(find.byKey(const Key('from'))),
          ShareDeepLinkTarget(type: type, id: 'x1'),
          fromOutside: fromOutside,
        );
        expect(calls, [if (fromOutside) outside, 'page']);
      });
    }
  }

  testWidgets('marker deep link uses desktop shell explore route',
      (tester) async {
    final requests = MapDeepLinkProvider();
    addTearDown(requests.dispose);
    String? navigatedRoute;
    Widget? pushedScreen;
    const target = ShareDeepLinkTarget(type: ShareEntityType.marker, id: 'm1');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
          value: requests,
          child: MaterialApp(
            home: DesktopShellScope(
              pushScreen: (screen) => pushedScreen = screen,
              popScreen: () {},
              navigateToRoute: (route) => navigatedRoute = route,
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: Builder(
                builder: (context) {
                  return Center(
                    child: TextButton(
                      onPressed: () {
                        // ignore: discarded_futures
                        ShareDeepLinkNavigation.open(context, target);
                      },
                      child: const Text('open desktop'),
                    ),
                  );
                },
              ),
            ),
          )),
    );

    await tester.tap(find.text('open desktop'));
    await tester.pump();

    expect(navigatedRoute, '/explore');
    expect(pushedScreen, isNull);
    final request = requests.takeShellRequest()!;
    expect(request.target.exactMarkerId, 'm1');
    expect(request.autoFollow, isFalse);
  });

  testWidgets('claim-ready exhibition deep link forwards attendance marker',
      (tester) async {
    String? navigatedRoute;
    Widget? pushedScreen;
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.exhibition,
      id: 'expo-1',
      attendanceMarkerId: 'marker-1',
      claimReady: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DesktopShellScope(
          pushScreen: (screen) => pushedScreen = screen,
          popScreen: () {},
          navigateToRoute: (route) => navigatedRoute = route,
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          child: Builder(
            builder: (context) {
              return Center(
                child: TextButton(
                  onPressed: () {
                    // ignore: discarded_futures
                    ShareDeepLinkNavigation.open(context, target,
                        fromOutside: true);
                  },
                  child: const Text('open claim ready'),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('open claim ready'));
    await tester.pump();

    expect(navigatedRoute, '/home');
    expect(pushedScreen, isA<DesktopSubScreen>());
    final subScreen = pushedScreen! as DesktopSubScreen;
    expect(subScreen.child, isA<ExhibitionDetailScreen>());
    final detailScreen = subScreen.child as ExhibitionDetailScreen;
    expect(detailScreen.exhibitionId, 'expo-1');
    expect(detailScreen.attendanceMarkerId, 'marker-1');
    expect(detailScreen.autoClaimPoap, isTrue);
  });
}
