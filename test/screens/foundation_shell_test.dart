import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/widgets/search/kubus_general_search.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/core/app_initializer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_artist_studio_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_institution_hub_screen.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/onboarding/web3/web3_onboarding.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:art_kubus/utils/home/home_quick_action_executor.dart';
import 'package:art_kubus/utils/home/home_quick_action_models.dart';
import 'package:art_kubus/utils/home/home_quick_action_suggestions.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/verification/artist_verification_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_platform_provider.dart';
import '../support/qa_font_loader.dart';
import '../support/signed_in_profile.dart';

class _Saved extends SavedItemsProvider {
  int count = 1;
  @override
  int get totalSavedCount => count;
  void clearLast() {
    count = 0;
    notifyListeners();
  }
}

class _EmptyStatsApi extends StatsApiService {
  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    return StatsSnapshot(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metrics: metrics,
      counters: const <String, int>{},
      generatedAt: DateTime.utc(2026, 12, 24),
    );
  }
}

Finder key(String name) => find.byKey(Key(name));
Future<void> advance(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  await t.pump(const Duration(milliseconds: 500));
}

Future<List<String>> showSurface(WidgetTester t, Widget child,
    {double width = 1440,
    String lang = 'en',
    SavedItemsProvider? saved,
    List<InheritedProvider<Object?>> extraProviders =
        const <InheritedProvider<Object?>>[]}) async {
  final profile = signedInProfile(accountId: 'fixture');
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(t,
      child: Builder(
          builder: (c) => MediaQuery.fromView(view: View.of(c), child: child)),
      profileProvider: profile,
      size: Size(width, 900),
      locale: Locale(lang),
      extraProviders: [
        ChangeNotifierProvider(create: (_) => EmailPreferencesProvider()),
        ChangeNotifierProvider<PlatformProvider>.value(
          value: qaPlatformProvider(),
        ),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider(
            create: (_) => SupportCenterProvider(supportEnabled: true)),
        ChangeNotifierProvider(create: (_) => PresenceProvider()),
        ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
        ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
        ChangeNotifierProvider(create: (_) => PortfolioProvider()),
        ChangeNotifierProvider(create: (_) => AnalyticsFiltersProvider()),
        if (saved != null)
          ChangeNotifierProvider<SavedItemsProvider>.value(value: saved),
        ...extraProviders,
      ]);
  FlutterError.onError = prior;
  expect(errors, isEmpty);
  return errors;
}

Future<void> finish(WidgetTester t, List<String> errors) async {
  t
      .element(find.byType(MaterialApp))
      .read<CollabProvider>()
      .stopInvitePolling();
  await t.pumpWidget(const SizedBox.shrink());
  await advance(t);
  expect(errors, isEmpty);
}

class _Result implements PostAuthCoordinator {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final destination = invocation.namedArguments[#redirectRoute] as String?;
    return Future.value(
      PostAuthResult(
        completed: true,
        routeName: destination,
        isSessionCurrent: () => true,
      ),
    );
  }
}

// The rising title of a hosted page is drawn in squares, not as text.
Finder _squares(String title) =>
    find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == title);

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({});
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
        '{"success":true,"data":[]}', 200,
        headers: {'content-type': 'application/json'})));
  });
  tearDown(AccountSessionFixture.end);
  for (final phone in [true, false]) {
    for (final result in ['complete', 'skip', 'switch']) {
      testWidgets('post-auth stack replacement phone=$phone result=$result',
          (t) async {
        installEmptySecureStorage();
        SharedPreferences.setMockInitialValues({});
        BackendApiService().setHttpClient(MockClient((_) async => http.Response(
            '{"success":true,"data":[]}', 200,
            headers: {'content-type': 'application/json'})));
        final profile = ProfileProvider();
        final prior = FlutterError.onError;
        final done = ValueNotifier(false);
        addTearDown(done.dispose);
        addTearDown(AccountSessionFixture.end);
        final errors = await pumpProductSurface(t,
            size: Size(phone ? 390 : 1440, 900),
            profileProvider: profile,
            extraProviders: [
              ChangeNotifierProvider(create: (_) => PresenceProvider()),
              ChangeNotifierProvider(
                  create: (_) => DeferredOnboardingProvider()),
              ChangeNotifierProvider(
                  create: (_) => PublicEntityTakeoverProvider()),
            ],
            child: Builder(
                builder: (c) => MediaQuery.fromView(
                    view: View.of(c),
                    child: phone
                        ? const KubusPage(
                            title: 'Edit', place: KubusPlace.home, slivers: [])
                        : const DesktopShell())),
            routes: {
              '/main': (_) => const MainApp(),
              '/sign-in': (c) => result == 'skip'
                  ? const SignInScreen(redirectRoute: '/main')
                  : ValueListenableBuilder<bool>(
                      valueListenable: done,
                      builder: (c, v, _) => v
                          ? PostAuthLoadingScreen(
                              payload: const {},
                              origin: AuthOrigin.emailPassword,
                              redirectRoute: (ModalRoute.of(c)!
                                  .settings
                                  .arguments as Map)['redirectRoute'],
                              coordinator: _Result())
                          : const Scaffold(body: TextField())),
            });
        FlutterError.onError = prior;
        final l = AppLocalizations.of(t.element(key('island_home')))!;
        t.element(key('island_home')).read<MainTabProvider>().setIndex(3);
        if (phone) {
          await t.longPress(key('island_home'));
          await advance(t);
          await t.tap(key('island_open_saved'));
        } else {
          await t.tap(key('island_saved'));
        }
        await advance(t);
        await t.tap(find.text(l.activationGateHaveAccount));
        await advance(t);
        if (result == 'skip') {
          await t.tap(find.text(l.commonSkip).first);
          await advance(t);
          await advance(t);
          profile.setCurrentUser(
              signedInProfile(accountId: 'fixture').currentUser!);
          await advance(t);
          expect(find.byType(SavedItemsScreen), findsNothing);
        } else {
          await t.enterText(find.byType(TextField), 'sample@example.invalid');
          t.view.viewInsets = const FakeViewPadding(bottom: 320);
          await advance(t);
          profile.setCurrentUser(
              signedInProfile(accountId: 'fixture').currentUser!);
          t.view.viewInsets = FakeViewPadding.zero;
          if (result == 'switch') {
            t.view.physicalSize = Size(phone ? 1440 : 390, 900);
          }
          done.value = true;
          await advance(t);
          await advance(t);
          expect(find.byType(MainApp, skipOffstage: false), findsOneWidget);
          expect(find.byType(SavedItemsScreen), findsOneWidget);
          await t.binding.handlePopRoute();
          await advance(t);
          expect(find.byType(SavedItemsScreen), findsNothing);
        }
        await finish(t, errors);
      });
    }
  }
  for (final phoneFirst in [true, false]) {
    testWidgets('open across the 900 shell split phoneFirst=$phoneFirst',
        (t) async {
      installEmptySecureStorage();
      SharedPreferences.setMockInitialValues({});
      BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          '{"success":true,"data":[]}', 200,
          headers: {'content-type': 'application/json'})));
      final tabs = MainTabProvider()..setIndex(3);
      final errors = await showSurface(
          t,
          ChangeNotifierProvider<MainTabProvider>.value(
              value: tabs, child: const MainApp()),
          width: phoneFirst ? 880 : 920);
      await t.tap(key('island_home'));
      await advance(t);
      t.view.physicalSize = Size(phoneFirst ? 920 : 880, 900);
      await advance(t);
      expect(find.byType(KubusIslandPanel), findsNothing);
      expect(find.byType(DesktopShell),
          phoneFirst ? findsOneWidget : findsNothing);
      expect(tabs.index, 3);
      expect(key('island_home'), findsOneWidget);
      await finish(t, errors);
    });
  }

  testWidgets(
      'map search wins a tap inside the handle and keeps its map background',
      (t) async {
    final controller = KubusSearchController(
        config: const KubusSearchConfig(scope: KubusSearchScope.map));
    addTearDown(controller.dispose);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final errors = await showSurface(
        t,
        KubusFamilyPull(
            map: true,
            child: Scaffold(
                body: SafeArea(
                    child: Align(
                        alignment: Alignment.topCenter,
                        child: KubusGeneralSearch(
                            controller: controller,
                            focusNode: focus,
                            hintText: 'Map',
                            semanticsLabel: 'Map'))))),
        width: 320);
    expect(
        t.widget<ColoredBox>(key('family_ground')).color, Colors.transparent);
    await t.tapAt(const Offset(160, 34));
    await advance(t);
    expect(focus.hasFocus, isTrue);
    expect(find.byType(KubusFamilyHeader), findsNothing);
    await finish(t, errors);
  });

  for (final success in [true, false]) {
    testWidgets('desktop Saved survives email IME and resize, success=$success',
        (t) async {
      final profile = ProfileProvider();
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(t,
          size: const Size(1025, 900),
          profileProvider: profile,
          extraProviders: [
            ChangeNotifierProvider(create: (_) => PresenceProvider()),
            ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
            ChangeNotifierProvider(
                create: (_) => PublicEntityTakeoverProvider()),
          ],
          child: Builder(
              builder: (c) => MediaQuery.fromView(
                  view: View.of(c), child: const DesktopShell())),
          routes: {'/sign-in': (_) => const Scaffold(body: TextField())});
      FlutterError.onError = prior;
      expect(errors, isEmpty);
      DesktopShellScope.of(t.element(key('island_home')))!
          .pushScreen(const Text('secondary'));
      await advance(t);
      final l = AppLocalizations.of(t.element(key('island_saved')))!;
      await t.tap(key('island_saved'));
      await advance(t);
      await t.tap(find.text(l.activationGateHaveAccount));
      await advance(t);
      await t.enterText(find.byType(TextField), 'sample@example.invalid');
      t.view.viewInsets = const FakeViewPadding(bottom: 320);
      t.view.physicalSize = const Size(1023, 900);
      await advance(t);
      if (success) {
        profile
            .setCurrentUser(signedInProfile(accountId: 'fixture').currentUser!);
      }
      t.view.viewInsets = FakeViewPadding.zero;
      t.view.physicalSize = const Size(1025, 900);
      Navigator.of(t.element(find.byType(TextField))).pop();
      await advance(t);
      expect(find.byType(SavedItemsScreen),
          success ? findsOneWidget : findsNothing);
      if (!success) expect(find.text('secondary'), findsOneWidget);
      await finish(t, errors);
    });

    testWidgets(
        'Saved continues after typing an email only on completion $success',
        (t) async {
      final profile = ProfileProvider();
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(t,
          profileProvider: profile,
          child: Builder(
              builder: (c) => MediaQuery.fromView(
                  view: View.of(c),
                  child: const KubusPage(
                      title: 'Edit', place: KubusPlace.home, slivers: []))),
          routes: {'/sign-in': (_) => const Scaffold(body: TextField())});
      FlutterError.onError = prior;
      final old = t.element(key('island_home'));
      final l = AppLocalizations.of(old)!;
      await t.longPress(key('island_home'));
      await advance(t);
      await t.tap(key('island_open_saved'));
      await advance(t);
      await t.tap(find.text(l.activationGateHaveAccount));
      await advance(t);
      await t.enterText(find.byType(TextField), 'sample@example.invalid');
      t.view.viewInsets = const FakeViewPadding(bottom: 320);
      await advance(t);
      expect(old.mounted, isFalse);
      if (success) {
        profile
            .setCurrentUser(signedInProfile(accountId: 'fixture').currentUser!);
      }
      t.view.viewInsets = FakeViewPadding.zero;
      Navigator.of(t.element(find.byType(TextField))).pop();
      await advance(t);
      expect(find.byType(SavedItemsScreen),
          success ? findsOneWidget : findsNothing);
      if (!success) expect(key('island_home'), findsOneWidget);
      await finish(t, errors);
    });
  }

  testWidgets(
      'Tab enters rail before content and IME keeps its last control reachable',
      (t) async {
    final errors = await showSurface(t, const DesktopShell(), width: 1024);
    final scope = DesktopShellScope.of(t.element(key('island_map')))!;
    scope.pushScreen(Align(
        alignment: Alignment.topLeft,
        child: TextButton(onPressed: () {}, child: const Text('first'))));
    await advance(t);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await advance(t);
    // A pushed page has the rail's Back where the family square is (R65).
    expect(FocusManager.instance.primaryFocus!.rect.center,
        t.getCenter(find.byTooltip('Back')));
    expect(key('family_square'), findsNothing);
    t.view.physicalSize = const Size(1024, 700);
    t.view.viewInsets = const FakeViewPadding(bottom: 360);
    await advance(t);
    await t.ensureVisible(key('island_profile'));
    await advance(t);
    expect(t.getBottomLeft(key('island_profile')).dy, lessThanOrEqualTo(340));
    expect(key('island_settings'), findsNothing);
    await finish(t, errors);
  });

  testWidgets(
      'a protected secondary desktop page keeps its draft on Back and island navigation',
      (t) async {
    final dark = ValueNotifier(false);
    addTearDown(dark.dispose);
    final errors = await showSurface(
        t,
        ValueListenableBuilder<bool>(
            valueListenable: dark,
            builder: (context, value, child) => Theme(
                data: value
                    ? context.read<ThemeProvider>().darkTheme
                    : Theme.of(context),
                child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(value ? 1.6 : 1)),
                    child: child!)),
            child: const DesktopShell()));
    DesktopShellScope.of(t.element(key('island_map')))!.pushScreen(
        const PopScope(canPop: false, child: Material(child: TextField())));
    await advance(t);
    await t.enterText(find.byType(TextField), 'draft');
    dark.value = true;
    for (final width in [1023.0, 1025.0]) {
      t.view.physicalSize = Size(width, 900);
      await advance(t);
      final input = t.element(find.byType(TextField));
      expect(Theme.of(input).brightness, Brightness.dark);
      expect(MediaQuery.textScalerOf(input).scale(10), 16);
      expect(find.text('draft'), findsOneWidget);
      expect(t.getTopLeft(key('island_map')).dx, width < 1024 ? 25 : 44);
    }
    await t.binding.handlePopRoute();
    await advance(t);
    expect(find.text('draft'), findsOneWidget);
    await t.longPress(key('island_home'));
    await advance(t);
    await t.tap(key('island_open_home'));
    await advance(t);
    expect(find.text('draft'), findsOneWidget);
    await finish(t, errors);
  });

  testWidgets('short shell gives the messenger the entire rail inset',
      (t) async {
    final errors = await showSurface(t, const DesktopShell(), width: 1024);
    DesktopShellScope.of(t.element(key('island_map')))!
        .pushScreen(const SizedBox.expand());
    t.view.physicalSize = const Size(1024, 380);
    await advance(t);
    ScaffoldMessenger.of(t.element(key('island_map')))
        .showKubusSnackBar(const SnackBar(content: Text('Place unavailable')));
    await advance(t);
    final edge = t.getRect(key('island_profile')).right + 12;
    for (final finder in [
      find.text('Place unavailable'),
      // R55.3: the tone is a square, not an icon.
      key('kubus_notice_tone')
    ]) {
      expect(t.getRect(finder).left, greaterThan(edge));
    }
    await finish(t, errors);
  });

  testWidgets(
      'Saved tracks locale and last item, Profile returns through the shell stack',
      (t) async {
    final saved = _Saved();
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    final errors = await showSurface(
        t,
        ValueListenableBuilder<Locale>(
            valueListenable: locale,
            builder: (c, l, child) =>
                Localizations.override(context: c, locale: l, child: child),
            child: const DesktopShell()),
        saved: saved);
    await t.tap(key('island_profile'));
    await advance(t);
    expect(find.byType(ProfileScreen), findsOneWidget);
    await t.tap(key('island_saved'));
    await advance(t);
    expect(find.byTooltip('Clear saved items'), findsOneWidget);
    locale.value = const Locale('sl');
    await advance(t);
    expect(_squares('Shranjeno'), findsOneWidget);
    expect(find.byTooltip('Počisti shranjene vsebine'), findsOneWidget);
    saved.clearLast();
    await advance(t);
    expect(find.byTooltip('Počisti shranjene vsebine'), findsNothing);
    await t.tap(key('island_profile'));
    await advance(t);
    expect(find.byType(ProfileScreen), findsOneWidget);
    await t.binding.handlePopRoute();
    await advance(t);
    expect(find.byType(DesktopHomeScreen), findsOneWidget);
    await finish(t, errors);
  });

  for (final studio in [true, false]) {
    testWidgets(
        'open and dismiss menu in place on ${studio ? 'Studio' : 'Institution'}',
        (t) async {
      SharedPreferences.setMockInitialValues(
          {'Artist Studio_onboarding_completed': true});
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final errors =
          await showSurface(t, DesktopShell(initialIndex: studio ? 3 : 4));
      final page = find.byType(
          studio ? DesktopArtistStudioScreen : DesktopInstitutionHubScreen);
      final original = t.element(page);
      final named = key(studio ? 'island_profile' : 'island_home');
      for (var i = 0; i < 8; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        if (t
            .getRect(named)
            .contains(FocusManager.instance.primaryFocus!.rect.center)) {
          break;
        }
      }
      for (final shortcut in [
        LogicalKeyboardKey.contextMenu,
        LogicalKeyboardKey.f10
      ]) {
        if (shortcut == LogicalKeyboardKey.f10) {
          await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        }
        await t.sendKeyEvent(shortcut);
        if (shortcut == LogicalKeyboardKey.f10) {
          await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        }
        await advance(t);
        expect(find.byType(KubusIslandPanel), findsOneWidget);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await advance(t);
        expect(t.element(page), same(original));
      }
      expect(t.getSemantics(named).hint, contains('Shift+F10'));
      final panel = find.ancestor(
          of: key('functions_empty'), matching: find.byType(AnimatedContainer));
      expect(t.widget<AnimatedContainer>(panel.first).duration, Duration.zero);
      expect(
          t
              .widget<AnimatedOpacity>(find
                  .ancestor(
                      of: key('functions_empty'),
                      matching: find.byType(AnimatedOpacity))
                  .first)
              .duration,
          Duration.zero);
      expect(
          t
              .widget<AnimatedSwitcher>(find
                  .ancestor(
                      of: key('functions_empty'),
                      matching: find.byType(AnimatedSwitcher))
                  .first)
              .duration,
          Duration.zero);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await advance(t);
      expect(find.byType(studio ? ProfileScreen : DesktopHomeScreen),
          findsOneWidget);
      await finish(t, errors);
    });
  }

  testWidgets('Invites title follows locale while open', (t) async {
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    final errors = await showSurface(
        t,
        ValueListenableBuilder<Locale>(
            valueListenable: locale,
            builder: (c, l, child) =>
                Localizations.override(context: c, locale: l, child: child),
            child: const DesktopShell()));
    await t.tap(key('island_invites'));
    await advance(t);
    final title = AppLocalizations.of(t.element(key('island_home')))!
        .profileInvitesTooltip;
    expect(_squares(title), findsOneWidget);
    locale.value = const Locale('sl');
    await advance(t);
    expect(_squares(title), findsNothing);
    expect(
        _squares(AppLocalizations.of(t.element(key('island_home')))!
            .profileInvitesTooltip),
        findsOneWidget);
    await finish(t, errors);
  });

  for (final lang in ['en', 'sl']) {
    testWidgets('sign in and backup capability $lang', (t) async {
      final errors = await showSurface(t, const SignInScreen(), lang: lang);
      final l = AppLocalizations.of(t.element(find.byType(SignInScreen)))!;
      // Lead's note of 22 December: one lead line in every build, no wallets.
      expect(find.text(l.authSignInLead), findsOneWidget);
      // R47: one heading and one lead line; the highlight bullets are gone.
      for (final copy in [
        l.authHighlightSignInMethods,
        l.authHighlightControl
      ]) {
        expect(find.text(copy), findsNothing);
      }
      expect(AppConfig.isFeatureEnabled('walletBackupOnboarding'),
          AppConfig.enableWeb3);
      await finish(t, errors);
    });
    for (final phone in [true, false]) {
      testWidgets('notification copy in Settings $lang phone=$phone',
          (t) async {
        final errors = await showSurface(
            t, phone ? const SettingsScreen() : const DesktopSettingsScreen(),
            width: phone ? 390 : 1440, lang: lang);
        final l = AppLocalizations.of(t.element(
            find.byType(phone ? SettingsScreen : DesktopSettingsScreen)))!;
        final target = phone
            ? key('settings_tile_account_management')
            : key('desktop_settings_sidebar_item_2');
        await t.ensureVisible(target);
        await t.tap(target);
        await advance(t);
        expect(find.text(l.settingsEmailPreferencesSectionTitle), findsWidgets);
        for (final copy in [
          l.settingsEmailPreferencesTransactionalNote,
          l.settingsEmailGroupEssentialNote,
          l.settingsEmailPreferencesCriticalWalletSecurityTitle,
          l.settingsEmailPreferencesActivityDaoTitle,
          l.settingsInAppNotificationsDaoTitle
        ]) {
          expect(find.text(copy),
              AppConfig.enableWeb3 ? findsWidgets : findsNothing,
              reason: copy);
        }
        await finish(t, errors);
      });
    }
    for (final width in [390.0, 1024.0, 1440.0]) {
      testWidgets('Node uses the authored wordmark at $width $lang', (t) async {
        if (AppConfig.enableWeb3) return;
        final errors = await showSurface(
            t,
            width == 390
                ? const SettingsScreen()
                : const DesktopSettingsScreen(),
            width: width,
            lang: lang);
        final l = AppLocalizations.of(t.element(find
            .byType(width == 390 ? SettingsScreen : DesktopSettingsScreen)))!;
        final data =
            key(width == 390 ? 'settings_row_data' : 'settings_category_data');
        await t.ensureVisible(data);
        await t.tap(data);
        await advance(t);
        final brand = find.byWidgetPredicate((w) =>
            w is KubusFamilyBrandText && w.data == l.availabilityNodeNavTitle);
        if (width == 390) {
          await t.scrollUntilVisible(brand, 500,
              scrollable: find.byType(Scrollable).first);
        }
        expect(brand, findsOneWidget);
        await t.ensureVisible(brand);
        await advance(t);
        expect(
            find.bySemanticsLabel(
                RegExp(RegExp.escape(l.availabilityNodeNavTitle))),
            findsOneWidget);
        if (width != 390) {
          await t.tap(brand);
          await advance(t);
          expect(brand, findsNWidgets(2));
        }
        await finish(t, errors);
      });
    }
  }

  testWidgets(
      'recent history keeps hidden visits and never dispatches them in a store build',
      (t) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      'screen_visit_counts': 'marketplace:2,wallet:1,dao_hub:4,studio:1',
      'screen_last_visit_times':
          'marketplace:$now,wallet:$now,dao_hub:$now,studio:${now - 1000}',
    });
    final history = NavigationProvider();
    await history.initialize();
    final actions = history.getQuickActionScreens().map((e) => e.key);
    final suggestions =
        resolveSuggestedQuickActionKeys(UserPersona.lover, null);
    expect(suggestions.contains('marketplace'), AppConfig.enableWeb3);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    for (final key in ['marketplace', 'wallet', 'dao_hub']) {
      expect(NavigationProvider.screenDefinitions.containsKey(key),
          AppConfig.enableWeb3);
      expect(actions.contains(key), AppConfig.enableWeb3);
      expect(history.visitCounts, contains(key));
      if (!AppConfig.enableWeb3) {
        expect(history.frequentScreens, isNot(contains(key)));
        for (final source in HomeQuickActionSurface.values) {
          expect(
              await HomeQuickActionExecutor.execute(
                  t.element(find.byType(SizedBox).first), key,
                  source: source),
              isFalse);
        }
      }
    }
    expect(actions, contains('studio'));
    for (final url in [
      'app://wallet',
      '/marketplace?item=2',
      '/governance',
      '/web3',
      '/n/example'
    ]) {
      expect(
          isActivityAvailable(RecentActivity(
              id: '1',
              category: ActivityCategory.system,
              title: '',
              description: '',
              timestamp: DateTime.now(),
              isRead: false,
              actionUrl: url)),
          AppConfig.enableWeb3);
    }
    if (!AppConfig.enableWeb3) {
      expect(history.getQuickActionScreens(maxItems: 1).single.key, 'studio');
    }
  });

  testWidgets(
      'bilingual Home, About, first Studio visit and route capability walk',
      (t) async {
    final blocked = RegExp(
        r'wallet|denarnic|web3|\bdao\b|marketplace|tržnic|digital editions|digitaln\w* izdaj|minting|\bnft\b',
        caseSensitive: false);
    void check(String page) {
      if (AppConfig.enableWeb3) return;
      final words = t
          .widgetList<RichText>(find.byType(RichText, skipOffstage: false))
          .map((w) => w.text.toPlainText())
          .where(blocked.hasMatch);
      expect(words, isEmpty, reason: page);
    }

    for (final lang in ['en', 'sl']) {
      for (final phone in [true, false]) {
        final errors = await showSurface(
            t,
            phone
                ? const KubusFamilyPull(child: HomeScreen())
                : const DesktopHomeScreen(),
            width: phone ? 390 : 1440,
            lang: lang);
        check('Home $lang $phone');
        if (phone) {
          final settings = find.byWidgetPredicate((widget) =>
              widget is HomeSquare && widget.icon == KubusGlyph.settings);
          expect(settings, findsOneWidget);
          await t.ensureVisible(settings);
          await t.tap(settings);
          await advance(t);
          expect(find.byType(KubusFamilyHeader), findsNothing);
          expect(find.byType(HomeScreen), findsNothing);
        }
        await finish(t, errors);
      }
      final errors =
          await showSurface(t, const DesktopSettingsScreen(), lang: lang);
      final l =
          AppLocalizations.of(t.element(find.byType(DesktopSettingsScreen)))!;
      final about = key('settings_category_about');
      await t.ensureVisible(about);
      await t.tap(about);
      await advance(t);
      final features = key('settings_row_features');
      await t.ensureVisible(features);
      await t.tap(features);
      await advance(t);
      expect(
          find.descendant(
              of: key('settings_heading'),
              matching: find.text(l.desktopSettingsFeaturesSectionTitle)),
          findsOneWidget);
      check('About $lang');
      expect(find.text(l.desktopSettingsFeatureWeb3IntegrationTitle),
          AppConfig.enableWeb3 ? findsOneWidget : findsNothing);
      await finish(t, errors);
      final studio = await showSurface(
        t,
        const ArtistStudio(),
        width: 390,
        lang: lang,
        extraProviders: [
          ChangeNotifierProvider<StatsProvider>(
            create: (_) => StatsProvider(api: _EmptyStatsApi()),
          ),
        ],
      );
      await advance(t);
      final studioScreen = find.byType(ArtistStudio);
      expect(studioScreen, findsOneWidget);
      expect(find.byType(Web3OnboardingScreen), findsNothing);
      final studioL10n = AppLocalizations.of(t.element(studioScreen))!;
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is KubusSquareTitle &&
              widget.title == studioL10n.artistStudioPageTitle,
        ),
        findsOneWidget,
      );
      expect(find.byType(ArtistVerificationPanel), findsOneWidget);
      expect(find.byKey(const Key('studio-tab-0')), findsOneWidget);
      check('Studio $lang');
      final context = t.element(studioScreen);
      for (final path in [
        '/wallet',
        '/web3?lang=$lang',
        '/dao',
        '/marketplace',
        '/governance',
        '/editions',
        '/mint',
        '/connect-wallet',
        '/wallet_connect',
        '/connect_wallet',
        '/import-wallet'
      ]) {
        final route =
            ArtKubus.buildRoute(RouteSettings(name: path)) as MaterialPageRoute;
        final screen = route.builder(context);
        if (!AppConfig.enableWeb3) {
          expect(screen, isA<AppInitializer>(), reason: path);
        }
        if (AppConfig.enableWeb3 && path.startsWith('/web3')) {
          expect(screen, isA<WalletHome>(),
              reason: '/web3 resolves to the wallet destination');
        }
      }
      await finish(t, studio);
    }
  });
}
