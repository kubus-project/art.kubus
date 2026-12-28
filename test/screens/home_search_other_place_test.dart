import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:flutter/foundation.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_platform_provider.dart';
import '../support/signed_in_profile.dart';

Finder _place(String name) => find.byKey(Key('island_$name'));

Future<void> _advance(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  await t.pump(const Duration(milliseconds: 500));
}

/// The real shell at [width], on Home, with the search open and answered.
Future<void> _withSearch(WidgetTester t, double width,
    Future<void> Function(AppLocalizations l) run) async {
  installEmptySecureStorage();
  SharedPreferences.setMockInitialValues({});
  BackendApiService().setHttpClient(MockClient((request) async {
    final full = request.url.path.endsWith('/search');
    return http.Response(
        jsonEncode(full
            ? {
                'success': true,
                'results': {
                  'institutions': [
                    {'name': 'Cukrarna', 'id': 'place-1'}
                  ]
                }
              }
            : {'success': true, 'data': []}),
        200,
        headers: {'content-type': 'application/json'});
  }));
  addTearDown(
      () => BackendApiService().setHttpClient(createPlatformHttpClient()));
  final tabs = MainTabProvider()..setIndex(3);
  final prior = FlutterError.onError;
  await pumpProductSurface(t,
      child: Builder(
          builder: (c) => MediaQuery.fromView(
              view: View.of(c),
              child: ChangeNotifierProvider<MainTabProvider>.value(
                  value: tabs,
                  child:
                      width < 900 ? const MainApp() : const DesktopShell()))),
      profileProvider: signedInProfile(accountId: 'fixture'),
      size: Size(width, 900),
      extraProviders: [
        ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
        ChangeNotifierProvider(create: (_) => DeepLinkProvider()),
        ChangeNotifierProvider(create: (_) => EmailPreferencesProvider()),
        ChangeNotifierProvider<PlatformProvider>.value(
            value: qaPlatformProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider(
            create: (_) => SupportCenterProvider(supportEnabled: true)),
        ChangeNotifierProvider(create: (_) => PresenceProvider()),
        ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
        ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
        ChangeNotifierProvider(create: (_) => PortfolioProvider()),
        ChangeNotifierProvider(create: (_) => AnalyticsFiltersProvider()),
      ]);
  FlutterError.onError = prior;
  try {
    await _advance(t);
    if (width < KubusGrid.desktopFrom) {
      t.widget<HomeHeader>(find.byType(HomeHeader)).search();
    } else {
      await t.tap(find.byKey(const Key('desktop-home-search-field')));
    }
    await _advance(t);
    await t.enterText(find.byType(TextField).last, 'Cuk');
    await _advance(t);
    expect(find.text('Cukrarna'), findsOneWidget);
    await run(AppLocalizations.of(t.element(find.byType(HomeSearch).first))!);
  } finally {
    t
        .element(find.byType(MaterialApp))
        .read<CollabProvider>()
        .stopInvitePolling();
    await t.pumpWidget(const SizedBox.shrink());
    await _advance(t);
  }
}

void _expectSearchKept(WidgetTester t) {
  expect(find.byType(HomeSearch), findsOneWidget);
  expect(find.text('Cukrarna'), findsOneWidget);
  expect(
      t
          .widget<TextField>(find.descendant(
              of: find.byType(HomeSearch), matching: find.byType(TextField)))
          .controller!
          .text,
      'Cuk');
}

void main() {
  // The system's Back and the browser's Back arrive the same way: a route pop.
  testWidgets('phone: Back on another tab is that tab\'s Back', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await _withSearch(t, 390, (l) async {
        await t.tap(_place('community'));
        await _advance(t);
        await t.binding.handlePopRoute();
        await _advance(t);
        // The place the shell opened on comes before the way out of the app,
        // and its search is not closed by a Back pressed elsewhere.
        expect(find.text(l.appExitConfirmBackHint), findsNothing);
        _expectSearchKept(t);
        await t.binding.handlePopRoute();
        await _advance(t);
        expect(find.byType(HomeSearch), findsNothing);
      });
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('desktop: Back on another place leaves the search be', (t) async {
    await _withSearch(t, 1440, (l) async {
      await t.tap(_place('community'));
      await _advance(t);
      // Back returns to the place the visitor came from, as it was left.
      await t.binding.handlePopRoute();
      await _advance(t);
      _expectSearchKept(t);
      await t.binding.handlePopRoute();
      await _advance(t);
      expect(find.byType(HomeSearch), findsNothing);
    });
  });

  testWidgets('desktop: the rail\'s Back closes the page, not the search',
      (t) async {
    await _withSearch(t, 1440, (l) async {
      await t.tap(_place('community'));
      await _advance(t);
      DesktopShellScope.of(t.element(find.byType(KubusUprightIslands)))!
          .pushScreen(const DesktopSubScreen(
              title: 'Pushed', child: Text('a pushed page')));
      await _advance(t);
      expect(find.text('a pushed page'), findsOneWidget);
      await t.tap(find.byType(KubusBackSquare));
      await _advance(t);
      expect(find.text('a pushed page'), findsNothing);
      await t.binding.handlePopRoute();
      await _advance(t);
      await t.tap(_place('home'));
      await _advance(t);
      _expectSearchKept(t);
    });
  });
}
