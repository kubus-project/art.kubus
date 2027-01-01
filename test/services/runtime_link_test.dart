import 'dart:io';

import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/platform_deep_link_listener_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

/// The app's root, as far as links go: it is asked before its own Navigator.
class _Root extends StatefulWidget {
  const _Root({required this.answers, required this.pushed});

  final bool answers;
  final List<String?> pushed;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation _) async =>
      widget.answers;

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: const SizedBox.expand(),
        onGenerateRoute: (settings) {
          widget.pushed.add(settings.name);
          return MaterialPageRoute<void>(builder: (_) => const SizedBox());
        },
      );
}

void main() {
  for (final answers in [false, true]) {
    testWidgets(
        answers
            ? 'a root that answers keeps Flutter from opening the link again'
            : 'Flutter itself opens a link that reaches the running app',
        (tester) async {
      final pushed = <String?>[];
      await tester.pumpWidget(_Root(answers: answers, pushed: pushed));
      pushed.clear();

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(const MethodCall(
          'pushRouteInformation',
          {'location': 'https://app.kubus.site/en/artworks/a1', 'state': null},
        )),
        (_) {},
      );
      await tester.pumpAndSettle();

      expect(pushed, answers ? isEmpty : ['/en/artworks/a1']);
    });
  }

  test('the app root answers for links on a phone, not in a browser', () {
    final root = File('lib/main.dart').readAsStringSync();
    expect(
      root,
      matches(RegExp(
        r'Future<bool> didPushRouteInformation\(\s*'
        r'RouteInformation routeInformation,\s*\) async =>\s*!kIsWeb;',
      )),
    );
  });

  group('the map address', () {
    late MapDeepLinkProvider requests;
    late MainTabProvider tabs;
    late PlatformDeepLinkListenerProvider links;
    late List<String?> opened;

    Future<void> pump(WidgetTester tester) async {
      opened = [];
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      requests = MapDeepLinkProvider();
      tabs = MainTabProvider()..setIndex(3);
      links = PlatformDeepLinkListenerProvider();
      addTearDown(requests.dispose);
      addTearDown(tabs.dispose);
      addTearDown(links.dispose);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: requests),
          ChangeNotifierProvider.value(value: tabs),
        ],
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          home: const Text('Shell'),
          onGenerateRoute: (settings) {
            opened.add(settings.name);
            return MaterialPageRoute<void>(builder: (_) => const SizedBox());
          },
        ),
      ));
      final shell = tester.element(find.text('Shell'));
      MobileShellRegistry.instance.register(shell);
      addTearDown(() => MobileShellRegistry.instance.unregister(shell));
    }

    testWidgets('with a place shows it on the map that is there',
        (tester) async {
      await pump(tester);
      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('Detail')),
      );
      await tester.pumpAndSettle();

      links.processUriForTesting(
        Uri.parse('https://app.kubus.site/map?lat=46.05&lng=14.5&z=15'),
        allowImmediateNavigation: true,
      );
      await tester.pumpAndSettle();

      expect(find.text('Detail'), findsNothing);
      expect(tabs.index, 0);
      final target = requests.takeShellRequest()!.target;
      expect(target.center, const LatLng(46.05, 14.5));
      expect(target.zoom, 15);
    });

    testWidgets('without a place opens the map', (tester) async {
      await pump(tester);

      links.processUriForTesting(
        Uri.parse('https://app.kubus.site/map'),
        allowImmediateNavigation: true,
      );
      await tester.pumpAndSettle();

      expect(tabs.index, 0);
      expect(requests.takeShellRequest(), isNull);
    });

    testWidgets('is left to the first route at a cold start', (tester) async {
      await pump(tester);

      links.processUriForTesting(
        Uri.parse('https://app.kubus.site/map?lat=46.05&lng=14.5&z=15'),
      );
      await tester.pumpAndSettle();

      expect(tabs.index, 3);
      expect(requests.takeShellRequest(), isNull);
    });

    testWidgets('another address of ours goes to the app\'s routes, once',
        (tester) async {
      await pump(tester);

      for (final link in [
        'https://app.kubus.site/collab?from=mail',
        'https://app.kubus.site/collab?from=mail',
        'https://app.kubus.site/',
        'https://app.kubus.site',
        'https://example.org/collab',
        'artkubus://collab',
      ]) {
        links.processUriForTesting(
          Uri.parse(link),
          allowImmediateNavigation: true,
        );
        await tester.pumpAndSettle();
      }

      expect(opened, ['/collab?from=mail']);
      expect(tabs.index, 3);
    });
  });
}
