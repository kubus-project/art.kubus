import 'package:art_kubus/core/page_address.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/url_coherence_observer.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Saved extends StatefulWidget {
  const _Saved();

  @override
  State<_Saved> createState() => _SavedState();
}

class _SavedState extends State<_Saved> with KubusPageAddress<_Saved> {
  @override
  String get pageAddress => '/saved';

  @override
  Widget build(BuildContext context) => const Text('saved');
}

class _Parts extends StatefulWidget {
  const _Parts({super.key});

  @override
  State<_Parts> createState() => _PartsState();
}

class _PartsState extends State<_Parts> with KubusPageAddress<_Parts> {
  String? _part;

  @override
  String get pageAddress =>
      _part == null ? '/support' : '/support?section=$_part';

  void open(String part) {
    setState(() => _part = part);
    pageAddressChanged();
  }

  @override
  Widget build(BuildContext context) => const Text('parts');
}

void main() {
  tearDown(() => PublicEntryNavigation.instance.resetForTest());

  testWidgets('a page opened without a name shows its address until it closes',
      (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    String browser = '/main';
    final observer = UrlCoherenceObserver(
      enabled: true,
      report: (url) => browser = url,
      currentBrowserUrl: () => browser,
    );
    addTearDown(observer.dispose);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      navigatorObservers: [observer],
      initialRoute: '/main',
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings, builder: (_) => const Text('main')),
    ));
    await tester.pumpAndSettle();

    navigator.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => const _Saved()));
    await tester.pumpAndSettle();
    expect(browser, '/saved');
    expect(
        PublicEntryNavigation.instance.restorePageAddress(Uri.parse('/saved')),
        isTrue);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(browser, '/main');
  });

  testWidgets('the part of a page that is open belongs to its address',
      (tester) async {
    final page = GlobalKey<_PartsState>();
    await tester.pumpWidget(MaterialApp(home: _Parts(key: page)));
    await tester.pumpAndSettle();
    expect(PublicEntryNavigation.instance.visiblePageAddress, '/support');

    page.currentState!.open('bug');
    expect(PublicEntryNavigation.instance.visiblePageAddress,
        '/support?section=bug');
    expect(
        PublicEntryNavigation.instance
            .restorePageAddress(Uri.parse('/support?section=bug')),
        isTrue);
  });

  testWidgets('a page covered in the shell gives its address up',
      (tester) async {
    Widget shell({required bool covered}) => MaterialApp(
          home: DesktopShellPage(
            identity: 'saved',
            canPop: true,
            pagesAbove: covered ? 1 : 0,
            child: DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: true,
              pagesAbove: covered ? 1 : 0,
              child: const _Saved(),
            ),
          ),
        );
    await tester.pumpWidget(shell(covered: false));
    await tester.pumpAndSettle();
    expect(PublicEntryNavigation.instance.visiblePageAddress, '/saved');

    await tester.pumpWidget(shell(covered: true));
    await tester.pumpAndSettle();
    expect(PublicEntryNavigation.instance.visiblePageAddress, isNull);
  });
}
