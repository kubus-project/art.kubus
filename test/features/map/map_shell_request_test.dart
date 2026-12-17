import 'dart:io';
import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/features/map/navigation/map_shell_request.dart';
import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/map_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

class _Receiver extends StatefulWidget {
  const _Receiver(this.onRequest);
  final ValueChanged<MapShellRequest> onRequest;

  @override
  State<_Receiver> createState() => _ReceiverState();
}

class _ReceiverState extends State<_Receiver> with MapShellReceiver<_Receiver> {
  @override
  void receiveMapRequest(MapShellRequest request) => widget.onRequest(request);

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  testWidgets('phone respects a guarded detail then reuses the map tab',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final delivered = <MapShellRequest>[];
    final requests = MapDeepLinkProvider();
    final tabs = MainTabProvider()..setIndex(3);
    addTearDown(tabs.dispose);
    addTearDown(requests.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: requests),
        ChangeNotifierProvider.value(value: tabs),
      ],
      child: MaterialApp(
        home: Consumer<MainTabProvider>(
          builder: (_, tabs, child) =>
              TickerMode(enabled: tabs.index == 0, child: child!),
          child: _Receiver(delivered.add),
        ),
      ),
    ));
    final map = tester.state(find.byType(_Receiver));
    final shell = map.context;
    MobileShellRegistry.instance.register(shell);
    addTearDown(() => MobileShellRegistry.instance.unregister(shell));
    final canLeave = ValueNotifier(false);
    addTearDown(canLeave.dispose);
    final result = Navigator.of(shell).push(MaterialPageRoute<String>(
      builder: (_) => ValueListenableBuilder<bool>(
        valueListenable: canLeave,
        builder: (_, allowed, child) => PopScope<String>(
          canPop: allowed,
          child: child!,
        ),
        child: const Text('Detail'),
      ),
    ));
    await tester.pumpAndSettle();
    void start(BuildContext context, String label) {
      MapNavigation.openWalking(context,
          intent: WalkingNavigationIntent(
            destinationId: label,
            destinationLabel: label,
            destination: const LatLng(48.2, 16.35),
          ));
    }

    start(tester.element(find.text('Detail')), 'Blocked');
    await tester.pumpAndSettle();
    expect(tabs.index, 3);
    expect(requests.takeShellRequest(), isNull);
    canLeave.value = true;
    await tester.pumpAndSettle();
    start(tester.element(find.text('Detail')), 'Museum');
    await tester.pumpAndSettle();
    expect(find.text('Detail'), findsNothing);
    expect(await result, isNull);
    expect(tabs.index, 0);
    start(shell, 'Ferryman');
    await tester.pumpAndSettle();
    expect(delivered.map((r) => r.walking?.destinationLabel),
        ['Museum', 'Ferryman']);
    expect(tester.state(find.byType(_Receiver)), same(map));
    expect(Navigator.of(shell).canPop(), isFalse);
  });

  testWidgets('a second directions action replaces the destination on one map',
      (tester) async {
    final delivered = <MapShellRequest>[];
    final routes = <String>[];
    var allow = true;
    final requests = MapDeepLinkProvider();
    addTearDown(requests.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: requests,
      child: MaterialApp(
          home: DesktopShellScope(
        pushScreen: (_) => fail('unexpected second map'),
        popScreen: () => fail('unexpected pop'),
        activateMap: () {
          if (!allow) return false;
          routes.add('/explore');
          return true;
        },
        navigateToRoute: (route) => fail('unexpected switch to $route'),
        openNotifications: () {},
        openFunctionsPanel: (_, {content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: false,
        child: _Receiver(delivered.add),
      )),
    ));
    final map = tester.state(find.byType(_Receiver));
    void start(String label) {
      MapNavigation.openWalking(map.context,
          intent: WalkingNavigationIntent(
            destinationId: label,
            destinationLabel: label,
            destination: const LatLng(48.2, 16.35),
          ));
    }

    start('Leopold Museum');
    await tester.pumpAndSettle();
    start('Second marker');
    await tester.pumpAndSettle();
    expect(delivered.map((r) => r.walking?.destinationLabel),
        ['Leopold Museum', 'Second marker']);
    expect(routes, ['/explore', '/explore']);
    expect(tester.state(find.byType(_Receiver)), same(map));
    allow = false;
    start('Blocked by page');
    await tester.pumpAndSettle();
    expect(delivered, hasLength(2));
    expect(requests.takeShellRequest(), isNull);
  });

  test('only main shells construct a map in product code', () {
    final constructors = RegExp(r'\b(?:Desktop)?MapScreen\s*\(');
    final exceptions = {
      'lib/main_app.dart',
      'lib/screens/desktop/desktop_shell.dart',
      'lib/screens/map_screen.dart',
      'lib/screens/desktop/desktop_map_screen.dart',
    };
    final offenders = <String>[];
    for (final file
        in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') ||
          exceptions.contains(path) ||
          path.startsWith('lib/screens/debug/')) {
        continue;
      }
      if (file.readAsLinesSync().any((line) =>
          !line.trimLeft().startsWith('//') && constructors.hasMatch(line))) {
        offenders.add(path);
      }
    }
    expect(offenders, isEmpty);
  });
}
