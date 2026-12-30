import 'package:art_kubus/core/account_route_observer.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

void main() {
  testWidgets('account takeover clears desktop subpages and leaves the shell',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('desktop-account-a');
    addTearDown(AccountIdentity.resetForTesting);

    final links = DeepLinkProvider();
    final accountRoutes = AccountRouteObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    addTearDown(links.dispose);
    addTearDown(accountRoutes.dispose);
    addTearDown(PublicEntryNavigation.instance.resetForTest);

    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [ChangeNotifierProvider.value(value: links)],
      navigatorKey: navigatorKey,
      navigatorObservers: <NavigatorObserver>[accountRoutes],
      child: const DesktopShell(),
    );
    expect(errors, isEmpty);

    final initialPlace = PublicEntryNavigation.instance.shellPlace!.name;
    final shell = tester.widget<DesktopShellScope>(
      find.byType(DesktopShellScope),
    );
    shell.pushScreen(const Scaffold(
      body: Center(child: Text('Account A desktop page')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Account A desktop page'), findsOneWidget);

    final pushedTabPage = navigatorKey.currentState!.push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/tab/account-a'),
        builder: (_) => const Scaffold(
          body: Center(child: Text('Account A pushed tab page')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Account A pushed tab page'), findsOneWidget);

    AccountIdentity.setAccountKey('desktop-account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();

    expect(find.text('Account A desktop page'), findsNothing);
    expect(find.text('Account A pushed tab page'), findsNothing);
    expect(find.byType(DesktopShellScope), findsOneWidget);
    expect(PublicEntryNavigation.instance.shellPlace!.name, initialPlace);
    await pushedTabPage;
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
