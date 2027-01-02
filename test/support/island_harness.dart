import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a phone page's island reads beside the person: for a test that pumps
/// such a page with providers of its own. [person] adds a signed-out one.
List<SingleChildWidget> islandReads({bool person = false}) => [
      if (person) ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ChangeNotifierProvider(create: (_) => CollabProvider()),
      ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
      ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
      ChangeNotifierProvider(create: (_) => MainTabProvider()),
    ];

/// Pumps [child] with what the island reads, at a real window size and with the
/// app's own theme.
Future<void> pumpWithIsland(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  EdgeInsets insets = EdgeInsets.zero,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool reducedMotion = true,
  ProfileProvider? profile,
  int messages = 0,
  int activity = 0,
  MainTabProvider? tabs,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1
    ..padding = FakeViewPadding(top: insets.top, bottom: insets.bottom)
    ..viewPadding = FakeViewPadding(top: insets.top, bottom: insets.bottom);
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reducedMotion);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  final notifications = NotificationProvider()
    ..setAuthenticatedSessionForTesting(wallet: 'test-wallet')
    ..handleUnreadSummaryForTesting(<String, dynamic>{
      'notificationUnreadCount': activity,
      'messageUnreadCount': messages,
      'totalUnreadCount': activity + messages,
      'generatedAt': DateTime.utc(2026).toIso8601String(),
    });
  final theme = ThemeProvider();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ChangeNotifierProvider<ProfileProvider>.value(
          value: profile ?? ProfileProvider(),
        ),
        ChangeNotifierProvider<NotificationProvider>.value(
          value: notifications,
        ),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
        ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
        ChangeNotifierProvider<MainTabProvider>.value(
          value: tabs ?? MainTabProvider(),
        ),
      ],
      child: MaterialApp(
        theme:
            brightness == Brightness.dark ? theme.darkTheme : theme.lightTheme,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
}
