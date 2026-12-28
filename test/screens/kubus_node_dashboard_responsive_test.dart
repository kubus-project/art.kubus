import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/settings/availability_node_operator_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpDashboard(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(const <String, Object>{});

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
              create: (_) => WalletProvider(deferInit: true)),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => AvailabilityOperatorProvider()),
          ChangeNotifierProvider(create: (_) => KubusNodeProvider()),
          // The phone's island reads these.
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => CollabProvider()),
          ChangeNotifierProvider(create: (_) => AppRefreshProvider()),
          ChangeNotifierProvider(create: (_) => RecentActivityProvider()),
          ChangeNotifierProvider(create: (_) => MainTabProvider()),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AvailabilityNodeOperatorScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('kubus Node dashboard renders at mobile width', (tester) async {
    await pumpDashboard(tester, const Size(390, 844));

    expect(_title('Operator'), findsOneWidget);
    // The sections are choices that wrap; every one is on the page.
    for (var i = 0; i < 6; i++) {
      expect(find.byKey(ValueKey<String>('node-section-$i')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('kubus Node dashboard renders at desktop width', (tester) async {
    await pumpDashboard(tester, const Size(1440, 900));

    expect(_title('Operator'), findsOneWidget);
    expect(find.byType(HomeChoices), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Finder _title(String word) => find.byWidgetPredicate(
    (widget) => widget is KubusSquareTitle && widget.title == word);
