import 'package:art_kubus/core/browser_entry_router.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The browser's Back replaces every page without asking any PopScope, so the
/// delegate asks the creators itself.
BrowserEntryRoute _at(String path) =>
    BrowserEntryRoute.fromUri(Uri.parse(path));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(BrowserEntryRouterDelegate, List<String>, List<String>)> pump(
      WidgetTester tester,
      {bool busy = false}) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final restored = <String>[];
    final left = <String>[];
    final creator = Scaffold(
      body: StatefulBuilder(builder: (context, setState) {
        final controller = _typed;
        return CreatorUnsavedGuard(
          dirty: controller.text.isNotEmpty,
          busy: busy,
          onLeft: () => left.add(controller.text),
          child: TextField(
              controller: controller, onChanged: (_) => setState(() {})),
        );
      }),
    );
    final delegate = BrowserEntryRouterDelegate(
      confirmLeave: CreatorUnsavedGuard.confirmLeave,
      navigatorKey: GlobalKey<NavigatorState>(),
      initialConfiguration: _at('/en/profiles/p1'),
      onGenerateInitialRoutes: (name) => <Route<dynamic>>[
        MaterialPageRoute<void>(
            settings: RouteSettings(name: name), builder: (_) => creator),
      ],
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings, builder: (_) => const Scaffold()),
      observers: const <NavigatorObserver>[],
      restoreRoute: (configuration, _) =>
          restored.add(configuration.visibleUri.toString()),
    );
    final provider = PlatformRouteInformationProvider(
        initialRouteInformation:
            delegate.currentConfiguration.toRouteInformation());
    addTearDown(provider.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: ThemeProvider().lightTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routeInformationProvider: provider,
      routeInformationParser: const BrowserEntryRouteInformationParser(),
      routerDelegate: delegate,
    ));
    await tester.pumpAndSettle();
    return (delegate, restored, left);
  }

  setUp(_typed.clear);

  testWidgets('Back asks over typed input; keep editing keeps it and the page',
      (tester) async {
    final (delegate, restored, left) = await pump(tester);
    await tester.enterText(find.byType(TextField), 'Night walk');
    await tester.pump();
    await delegate.setNewRoutePath(_at('/map'));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    expect(restored, isEmpty);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(restored, isEmpty);
    expect(left, isEmpty);
    expect(find.text('Night walk'), findsOneWidget);
    expect(delegate.currentConfiguration.visibleUri.path, '/en/profiles/p1');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Leave goes where the browser went and drops the draft',
      (tester) async {
    final (delegate, restored, left) = await pump(tester);
    await tester.enterText(find.byType(TextField), 'Night walk');
    await tester.pump();
    await delegate.setNewRoutePath(_at('/map'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(restored, ['/map']);
    expect(left, ['Night walk']);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a running save is not left', (tester) async {
    final (delegate, restored, _) = await pump(tester, busy: true);
    await delegate.setNewRoutePath(_at('/map'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(restored, isEmpty);
    expect(delegate.currentConfiguration.visibleUri.path, '/en/profiles/p1');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('an empty creator is left without a question', (tester) async {
    final (delegate, restored, _) = await pump(tester);
    await delegate.setNewRoutePath(_at('/map'));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsNothing);
    expect(restored, ['/map']);
    await tester.pump(const Duration(seconds: 1));
  });
}

final _typed = TextEditingController();
