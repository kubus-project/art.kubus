import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/detail/shared_settings_widgets.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_platform_provider.dart';

/// Wave 5A settings hierarchy: email preferences read as Marketing /
/// Activity / Essential groups, app notifications are their own section,
/// essential mail is always on and locked, and ON is the structural teal.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSettings(
    WidgetTester tester, {
    required Widget home,
    required Size size,
    Locale locale = const Locale('en'),
    bool walletIdentity = false,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(size);
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    final profileProvider = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'settings-hierarchy-profile',
        walletAddress: 'settings-hierarchy-wallet',
        username: 'tester',
        displayName: 'Tester',
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ));
    await profileProvider.initialize();
    // The account is signed in: a live session behind its held profile. It
    // starts after initialize(), which would otherwise load it over the network.
    AccountSessionFixture.start(
      accountId: 'settings-hierarchy-profile',
      wallet: 'settings-hierarchy-wallet',
    );
    addTearDown(AccountSessionFixture.end);
    final solana = SolanaWalletService();
    final walletProvider = WalletProvider(
      solanaWalletService: solana,
      deferInit: true,
    );
    if (walletIdentity) {
      await walletProvider.setReadOnlyWalletIdentity(
        'settings-hierarchy-wallet',
        loadData: false,
        syncBackend: false,
      );
    }
    addTearDown(walletProvider.dispose);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ConfigProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider.value(value: profileProvider),
        ChangeNotifierProvider(
          create: (_) => Web3Provider(solanaWalletService: solana),
        ),
        ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
        ChangeNotifierProvider<PlatformProvider>.value(
          value: qaPlatformProvider(),
        ),
        ChangeNotifierProvider(create: (_) => GlassCapabilitiesProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => NavigationProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => StatsProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider(
          create: (_) =>
              EmailPreferencesProvider(backendApi: BackendApiService()),
        ),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: home,
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;

  double topOf(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text).first).dy;

  void expectHierarchy(WidgetTester tester) {
    final l10n = l10nOf(tester);
    final marketing = l10n.settingsEmailGroupMarketing.toUpperCase();
    final activity = l10n.settingsEmailGroupActivity.toUpperCase();
    final essential = l10n.settingsEmailGroupEssential.toUpperCase();

    // Group labels are structural (Space Mono) and appear in order.
    for (final label in [marketing, activity, essential]) {
      final text = tester.widget<Text>(find.text(label));
      expect(text.style?.fontFamily, KubusTypography.structuralFamily);
    }
    final order = [
      marketing,
      l10n.settingsEmailPreferencesProductUpdatesTitle,
      l10n.settingsEmailPreferencesCommunityDigestTitle,
      activity,
      l10n.settingsEmailPreferencesActivityArtTitle,
      l10n.settingsEmailPreferencesActivityPromotionTitle,
      essential,
      l10n.settingsEmailPreferencesCriticalAccountSecurityTitle,
      l10n.settingsEmailPreferencesTransactionalTitle,
      l10n.settingsAppNotificationsSectionTitle,
      l10n.settingsPushNotificationsTitle,
      l10n.settingsInAppNotificationsPromotionTitle,
    ];
    for (var i = 1; i < order.length; i++) {
      expect(topOf(tester, order[i]), greaterThan(topOf(tester, order[i - 1])),
          reason: '"${order[i]}" follows "${order[i - 1]}"');
    }

    // Essential mail: on, locked, and explained.
    expect(
        find.text(AppConfig.enableWeb3
            ? l10n.settingsEmailGroupEssentialNote
            : l10n.settingsStoreEssentialNote),
        findsOneWidget);
    final essentialRows = find.byWidgetPredicate(
      (w) => w is SharedSettingsToggleRow && w.mandatory,
    );
    expect(essentialRows, findsNWidgets(AppConfig.enableWeb3 ? 3 : 2));
    for (final row in essentialRows.evaluate()) {
      final toggle = tester.widget<Switch>(
        find.descendant(
            of: find.byWidget(row.widget), matching: find.byType(Switch)),
      );
      expect(toggle.value, isTrue);
      expect(toggle.onChanged, isNull);
    }

    // Structural ON is the family teal on every settings toggle row.
    final rowSwitches = find.descendant(
      of: find.byType(SharedSettingsToggleRow),
      matching: find.byType(Switch),
    );
    final roles = KubusColorRoles.of(tester.element(rowSwitches.first));
    for (final element in rowSwitches.evaluate()) {
      expect((element.widget as Switch).activeTrackColor, roles.active);
    }
  }

  void expectBrandedSubtitle(WidgetTester tester, String subtitle) {
    final finder = find.byWidgetPredicate(
      (widget) => widget is KubusFamilyBrandText && widget.data == subtitle,
    );
    expect(finder, findsOneWidget);
    final text = tester.widget<KubusFamilyBrandText>(finder);
    final brandRuns = <TextSpan>[];
    KubusFamilyBrandText.span(text.data).visitChildren((span) {
      if (span is TextSpan && span.text?.toLowerCase() == 'kubus') {
        brandRuns.add(span);
      }
      return true;
    });
    expect(brandRuns, hasLength(1));
    expect(brandRuns.single.style?.fontWeight, FontWeight.w800);
    expect(brandRuns.single.style?.fontStyle, FontStyle.italic);
  }

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets('desktop notifications hierarchy (${locale.languageCode})',
        (tester) async {
      await pumpSettings(
        tester,
        home: const DesktopSettingsScreen(),
        size: const Size(1600, 3200),
        locale: locale,
      );
      await tester
          .tap(find.byKey(const ValueKey('desktop_settings_sidebar_item_2')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      expectHierarchy(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'phone Security tile describes its password dialog '
        '(${locale.languageCode})', (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: const Size(430, 3400),
        locale: locale,
      );
      final l10n = l10nOf(tester);
      final tile = find.text(l10n.settingsSecuritySettingsTileTitle).first;
      await tester.scrollUntilVisible(tile, 400);
      await tester.pumpAndSettle();

      expect(
          find.text(l10n.settingsChangePasswordTileSubtitle), findsOneWidget);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(
          find.text(l10n.settingsChangePasswordTileSubtitle), findsNWidgets(2));
    });
  }

  testWidgets('desktop sidebar is flat with a teal selected indicator',
      (tester) async {
    await pumpSettings(
      tester,
      home: const DesktopSettingsScreen(),
      size: const Size(1600, 1200),
    );
    final item = find.byKey(const ValueKey('desktop_settings_sidebar_item_2'));
    await tester.tap(item);
    await tester.pump(const Duration(milliseconds: 300));

    final roles = KubusColorRoles.of(tester.element(item));
    final decoration =
        tester.widget<Container>(item).decoration! as BoxDecoration;
    expect((decoration.border! as Border).left.color, roles.active);

    final unselected = tester
        .widget<Container>(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_1')))
        .decoration! as BoxDecoration;
    expect((unselected.border! as Border).left.color, Colors.transparent);

    final sidebar = find.ancestor(of: item, matching: find.byType(ListView));
    expect(
      find.ancestor(of: sidebar, matching: find.byType(BackdropFilter)),
      findsNothing,
      reason: 'settings sidebar is a flat structural surface',
    );
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'mobile settings has no retired controls (${locale.languageCode})',
        (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: const Size(430, 3400),
        locale: locale,
      );
      final l10n = l10nOf(tester);
      final removedLabels = locale.languageCode == 'sl'
          ? const [
              'Vrsta ra\u010duna',
              'Simulacija vlog',
              'Dvostopenjska avtentikacija',
              '\u010casovna omejitev seje',
              'Obvestila o prijavi',
              'Hramba podatkov',
            ]
          : const [
              'Account type',
              'Role simulation',
              'Two-factor authentication',
              'Session timeout',
              'Login notifications',
              'Data retention',
            ];
      final accountTile =
          find.byKey(const Key('settings_tile_account_management'));
      await tester.scrollUntilVisible(accountTile, 400);
      await tester.pumpAndSettle();
      await tester.tap(accountTile);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }

      for (final label in removedLabels) {
        expect(find.text(label), findsNothing, reason: '$label was removed');
      }
      expect(find.text('Premium'), findsNothing);
      expect(find.text('Enterprise'), findsNothing);
      expect(find.text(l10n.settingsAutoLockTimeTitle), findsNothing,
          reason:
              'the duplicate auto-lock control was removed from this sheet');

      Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
      await tester.pumpAndSettle();
      final securityTile =
          find.text(l10n.settingsSecuritySettingsTileTitle).first;
      await tester.scrollUntilVisible(securityTile, 400);
      await tester.pumpAndSettle();
      await tester.tap(securityTile);
      await tester.pumpAndSettle();
      for (final label in removedLabels.skip(2).take(3)) {
        expect(find.text(label), findsNothing, reason: '$label was removed');
      }
      expect(find.text(l10n.settingsAutoLockTimeTitle), findsNothing,
          reason: 'the duplicate auto-lock control was removed');

      Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
      await tester.pumpAndSettle();
      final privacyTile =
          find.text(l10n.settingsPrivacySettingsTileTitle).first;
      await tester.scrollUntilVisible(privacyTile, 400);
      await tester.pumpAndSettle();
      await tester.tap(privacyTile);
      await tester.pumpAndSettle();
      expect(find.text(removedLabels.last), findsNothing);
    });
  }

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'mobile wallet network is fixed to Devnet (${locale.languageCode})',
        (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: const Size(430, 3400),
        locale: locale,
        walletIdentity: true,
      );

      final l10n = l10nOf(tester);
      final networkTitle = find.text(l10n.settingsNetworkDevnetTitle);
      await tester.scrollUntilVisible(networkTitle, 400);
      await tester.pumpAndSettle();

      expect(
        find.text(l10n.settingsNetworkDevnetSubtitle, findRichText: true),
        findsOneWidget,
      );
      expectBrandedSubtitle(tester, l10n.settingsNetworkDevnetSubtitle);
      expect(find.text('Mainnet'), findsNothing);
      expect(find.text('Testnet'), findsNothing);
    });
  }

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'desktop wallet network is fixed to Devnet (${locale.languageCode})',
        (tester) async {
      await pumpSettings(
        tester,
        home: const DesktopSettingsScreen(),
        size: const Size(1600, 3200),
        locale: locale,
      );

      final l10n = l10nOf(tester);
      expect(find.text(l10n.settingsNetworkDevnetTitle), findsWidgets);
      expect(
        find.text(l10n.settingsNetworkDevnetSubtitle, findRichText: true),
        findsOneWidget,
      );
      expectBrandedSubtitle(tester, l10n.settingsNetworkDevnetSubtitle);
      expect(find.text('Mainnet'), findsNothing);
      expect(find.text('Testnet'), findsNothing);
    });
  }

  testWidgets('mobile auto-lock remains active and stores seconds',
      (tester) async {
    await pumpSettings(
      tester,
      home: const SettingsScreen(),
      size: const Size(430, 3400),
    );
    final l10n = l10nOf(tester);
    final autoLock = find.text(l10n.settingsAutoLockTileTitle);
    await tester.scrollUntilVisible(autoLock, 400);
    await tester.pumpAndSettle();
    await tester.tap(autoLock);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsAutoLock1Minute));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('autoLockTime'), '1 minute');
    expect(prefs.getInt('autoLockSeconds'), 60);
  });
}
