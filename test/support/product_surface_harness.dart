import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attestation_provider.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/desktop_dashboard_state_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'account_session_fixture.dart';

/// A read made as the reader first loads the stored session, which the test
/// clock alone does not finish.
Future<void> letSessionReadsAnswer(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Renders any real PRODUCT surface inside the app's provider set for the
/// visual-QA matrices.
///
/// Providers are constructed with their production default constructors;
/// there is no network in `flutter test`, so remote loads settle into the
/// screens' own offline/empty/error states. An optional signed-in profile is
/// installed through the ordinary `ProfileProvider.setCurrentUser` API. No
/// authentication check is disabled. Render errors are collected and returned
/// so the capture report can record them instead of hiding them.
Future<List<String>> pumpProductSurface(
  WidgetTester tester, {
  required Widget child,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
  UserProfile? signedInProfile,
  ProfileProvider? profileProvider,
  List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
  List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
  Map<String, WidgetBuilder> routes = const {},
  GlobalKey<NavigatorState>? navigatorKey,
  TransitionBuilder? builder,
  bool useLiveMediaQuery = false,
  Duration settle = const Duration(seconds: 2),
  bool deferInitialPumps = false,
}) async {
  final errors = <String>[];
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    final summary = details.exceptionAsString().split('\n').first;
    // Keep the creator location so layout errors point at the source line.
    final location = RegExp(r'lib/[\w/]+\.dart:\d+:\d+')
        .firstMatch(details.toString())
        ?.group(0);
    errors.add(location == null ? summary : '$summary @ $location');
  };
  addTearDown(() => FlutterError.onError = previousOnError);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // Windows, sheets and menus hang on the navigator, above the page's own
  // MediaQuery: they take the size of the letters from the device.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final themeProvider = ThemeProvider();
  final surfaceLocale = LocaleProvider();
  addTearDown(surfaceLocale.dispose);
  // The language changes at once. Remembering it may never answer in a file
  // without a stand-in for the stored preferences.
  unawaited(surfaceLocale.setLanguageCode(locale.languageCode));
  final surfaceProfile = profileProvider ?? ProfileProvider();
  if (signedInProfile != null) {
    AccountSessionFixture.start(
      accountId: signedInProfile.userId ?? signedInProfile.id,
      wallet: signedInProfile.walletAddress,
    );
    addTearDown(AccountSessionFixture.end);
    surfaceProfile.setCurrentUser(signedInProfile);
  }

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: surfaceProfile),
        ChangeNotifierProvider<GlassCapabilitiesProvider>(
          create: (_) => GlassCapabilitiesProvider(),
        ),
        ChangeNotifierProvider<AppModeProvider>(
            create: (_) => AppModeProvider()),
        ChangeNotifierProvider<LocaleProvider>.value(value: surfaceLocale),
        ChangeNotifierProvider<MainTabProvider>(
            create: (_) => MainTabProvider()),
        ChangeNotifierProvider<NavigationProvider>(
            create: (_) => NavigationProvider()),
        ChangeNotifierProvider<PendingActionProvider>(
            create: (_) => PendingActionProvider()),
        if (AppConfig.web3Enabled)
          ChangeNotifierProvider<DAOProvider>(create: (_) => DAOProvider()),
        // Signed out by default, as in the app before an account is read; tests
        // that need a standing override it through extraProviders.
        ChangeNotifierProvider<AccountVerificationProvider>(
            create: (_) => AccountVerificationProvider()),
        ChangeNotifierProvider<StatsProvider>(create: (_) => StatsProvider()),
        ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider()),
        ChangeNotifierProvider<WalletProvider>(create: (_) => WalletProvider()),
        if (AppConfig.web3Enabled)
          ChangeNotifierProvider<Web3Provider>(create: (_) => Web3Provider()),
        ChangeNotifierProvider<TaskProvider>(create: (_) => TaskProvider()),
        ChangeNotifierProvider<ArtworkProvider>(
            create: (_) => ArtworkProvider()),
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => SavedItemsProvider()),
        ChangeNotifierProvider<CollectionsProvider>(
            create: (_) => CollectionsProvider()),
        ChangeNotifierProvider<CommunityInteractionsProvider>(
            create: (_) => CommunityInteractionsProvider()),
        ChangeNotifierProvider<CommunityHubProvider>(
            create: (_) => CommunityHubProvider()),
        ChangeNotifierProvider<CommunitySubjectProvider>(
            create: (_) => CommunitySubjectProvider()),
        ChangeNotifierProxyProvider<ProfileProvider, CommunityCommentsProvider>(
          create: (_) => CommunityCommentsProvider(),
          update: (_, profile, comments) =>
              (comments ?? CommunityCommentsProvider())
                ..bindProfileProvider(profile),
        ),
        ChangeNotifierProvider<RecentActivityProvider>(
            create: (_) => RecentActivityProvider()),
        ChangeNotifierProvider<AppRefreshProvider>(
            create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider<AttestationProvider>(
            create: (_) => AttestationProvider()),
        ChangeNotifierProvider<CollectiblesProvider>(
            create: (_) => CollectiblesProvider()),
        ChangeNotifierProvider<ConfigProvider>(create: (_) => ConfigProvider()),
        ChangeNotifierProvider<InstitutionProvider>(
            create: (_) => InstitutionProvider()),
        ChangeNotifierProvider<EventsProvider>(create: (_) => EventsProvider()),
        ChangeNotifierProvider<HomeFollowingProvider>(
          create: (_) => HomeFollowingProvider(),
        ),
        ChangeNotifierProvider<ExhibitionsProvider>(
            create: (_) => ExhibitionsProvider()),
        ChangeNotifierProvider<NotificationProvider>(
            create: (_) => NotificationProvider()),
        ChangeNotifierProvider<PromotionProvider>(
            create: (_) => PromotionProvider()),
        ChangeNotifierProvider<CacheProvider>(create: (_) => CacheProvider()),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<DesktopDashboardStateProvider>(
            create: (_) => DesktopDashboardStateProvider()),
        ...extraProviders,
      ],
      child: Consumer<LocaleProvider>(
        builder: (context, localeProvider, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorObservers: navigatorObservers,
          routes: routes,
          navigatorKey: navigatorKey,
          builder: builder,
          locale: localeProvider.locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: themeProvider.lightTheme,
          darkTheme: themeProvider.darkTheme,
          themeMode:
              brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          home: useLiveMediaQuery
              ? child
              : MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(textScale),
                    disableAnimations: tester.platformDispatcher
                        .accessibilityFeatures.disableAnimations,
                  ),
                  child: child,
                ),
        ),
      ),
    ),
  );

  if (!deferInitialPumps) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(settle);
  }
  return errors;
}
