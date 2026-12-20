import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/user_profile.dart';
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
import 'package:art_kubus/screens/settings_dev_controls.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import '../support/account_session_fixture.dart';

// testWidgets only takes a boolean skip, so include its reason in the test name.
void _testWidgetsWithSkipReason(
  String description,
  WidgetTesterCallback callback, {
  String? skipReason,
}) {
  testWidgets(
    skipReason == null ? description : '$description (skipped: $skipReason)',
    callback,
    skip: skipReason != null,
  );
}

/// Developer tools are limited to debug builds, on phone and desktop.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('developer controls visibility follows the full debug policy table', () {
    const cases = <({bool debugMode, bool? override, bool visible})>[
      (debugMode: false, override: false, visible: false),
      (debugMode: false, override: true, visible: false),
      (debugMode: false, override: null, visible: false),
      (debugMode: true, override: false, visible: false),
      (debugMode: true, override: true, visible: true),
      (debugMode: true, override: null, visible: true),
    ];

    for (final testCase in cases) {
      expect(
        SettingsDevControls.visibleFor(
          debugMode: testCase.debugMode,
          override: testCase.override,
        ),
        testCase.visible,
        reason:
            'debugMode=${testCase.debugMode}, override=${testCase.override}',
      );
    }
  });

  test('visible applies the current debug mode to the override', () {
    SettingsDevControls.debugOverride = true;
    addTearDown(() => SettingsDevControls.debugOverride = null);

    expect(SettingsDevControls.visible, kDebugMode);
  });

  test('Infrastructure group visibility follows its complete truth table', () {
    const values = [false, true];
    var testedRows = 0;

    for (final hasAccountContext in values) {
      for (final devControls in values) {
        for (final wallet in values) {
          for (final availabilityNodes in values) {
            expect(
              SettingsScreen.showsInfrastructureGroup(
                hasAccountContext: hasAccountContext,
                devControls: devControls,
                wallet: wallet,
                availabilityNodes: availabilityNodes,
              ),
              hasAccountContext && (devControls || wallet || availabilityNodes),
              reason: 'account=$hasAccountContext, dev=$devControls, '
                  'wallet=$wallet, availability=$availabilityNodes',
            );
            testedRows++;
          }
        }
      }
    }

    expect(testedRows, 16);
  });

  Future<void> pumpSettings(
    WidgetTester tester, {
    required Widget home,
    required Size size,
    required bool devControls,
    SharedPreferencesStorePlatform? preferencesStore,
  }) async {
    SettingsDevControls.debugOverride = devControls;
    addTearDown(() => SettingsDevControls.debugOverride = null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    if (preferencesStore != null) {
      SharedPreferencesStorePlatform.instance = preferencesStore;
    }
    BackendApiService().setAuthTokenForTesting(null);
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(size);
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    final profileProvider = ProfileProvider()
      ..setCurrentUser(
        UserProfile(
          id: 'dev-controls-profile',
          walletAddress: 'dev-controls-wallet',
          username: 'tester',
          displayName: 'Tester',
          bio: '',
          avatar: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      );
    await profileProvider.initialize();
    AccountSessionFixture.start(
      accountId: 'dev-controls-profile',
      wallet: 'dev-controls-wallet',
    );
    addTearDown(AccountSessionFixture.end);
    final solana = SolanaWalletService();
    final walletProvider = WalletProvider(
      solanaWalletService: solana,
      deferInit: true,
    );
    addTearDown(walletProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ConfigProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider.value(value: profileProvider),
          ChangeNotifierProvider(
            create: (_) => Web3Provider(solanaWalletService: solana),
          ),
          ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
          ChangeNotifierProvider.value(value: PlatformProvider()),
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
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: home,
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> openDesktopItem(WidgetTester tester, int index) async {
    await tester.tap(
      find.byKey(ValueKey('desktop_settings_sidebar_item_$index')),
    );
    await settle(tester);
  }

  const phoneSize = Size(430, 6000);
  const desktopSize = Size(1600, 1600);

  testWidgets(
    'phone layout hides developer tools when hidden by the override',
    (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: phoneSize,
        devControls: false,
      );
      final l10n = l10nOf(tester);
      expect(
        find.text(l10n.settingsPlatformFeaturesSectionTitle),
        findsNothing,
      );
      expect(find.text(l10n.settingsSkipOnboardingTileTitle), findsNothing);
      // Neighbouring rows and sections are intact.
      expect(find.text('Crash reporting'), findsNothing);
      expect(find.text(l10n.settingsDataExportTileTitle), findsOneWidget);
      expect(find.text(l10n.moderationScreenTitle), findsOneWidget);
      expect(find.text(l10n.settingsAboutSectionTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  _testWidgetsWithSkipReason(
    'phone layout keeps availability nodes with wallet disabled and '
    'developer controls hidden by the override',
    (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: phoneSize,
        devControls: false,
      );
      final l10n = l10nOf(tester);

      expect(AppConfig.allowsDestination('wallet'), isFalse);
      expect(AppConfig.isFeatureEnabled('availabilityNodes'), isTrue);
      expect(
        find.text(l10n.settingsGroupInfrastructure.toUpperCase()),
        findsOneWidget,
      );
      expect(find.text(l10n.availabilityNodeNavTitle), findsOneWidget);
      expect(
        find.text(l10n.settingsPlatformFeaturesSectionTitle),
        findsNothing,
      );
      expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
      expect(tester.takeException(), isNull);
    },
    skipReason: AppConfig.allowsDestination('wallet') ||
            !AppConfig.isFeatureEnabled('availabilityNodes')
        ? 'Requires KUBUS_WEB3_ENABLED=false and '
            'AppConfig.enableAvailabilityNodes=true.'
        : null,
  );

  _testWidgetsWithSkipReason(
    'phone layout keeps wallet infrastructure with developer controls '
    'hidden by the override',
    (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: phoneSize,
        devControls: false,
      );
      final l10n = l10nOf(tester);

      expect(AppConfig.allowsDestination('wallet'), isTrue);
      expect(
        find.text(l10n.settingsGroupInfrastructure.toUpperCase()),
        findsOneWidget,
      );
      expect(find.text(l10n.settingsWalletSectionTitle), findsOneWidget);
      expect(find.text(l10n.settingsWalletConnectionTileTitle), findsOneWidget);
      expect(
        find.text(l10n.settingsPlatformFeaturesSectionTitle),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
    skipReason: !AppConfig.allowsDestination('wallet')
        ? 'Requires KUBUS_WEB3_ENABLED=true.'
        : null,
  );

  _testWidgetsWithSkipReason(
    'phone layout omits infrastructure when both destinations are disabled '
    'and developer controls are hidden by the override',
    (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: phoneSize,
        devControls: false,
      );
      final l10n = l10nOf(tester);

      expect(AppConfig.allowsDestination('wallet'), isFalse);
      expect(AppConfig.isFeatureEnabled('availabilityNodes'), isFalse);
      expect(
        find.text(l10n.settingsGroupInfrastructure.toUpperCase()),
        findsNothing,
      );
      expect(find.text(l10n.settingsDataAnalyticsSectionTitle), findsOneWidget);
      expect(find.text(l10n.settingsAboutSectionTitle), findsOneWidget);

      final privacyLastRowBottom =
          tester.getBottomLeft(find.text(l10n.moderationScreenTitle)).dy;
      final aboutHeadingTop =
          tester.getTopLeft(find.text(l10n.settingsAboutSectionTitle)).dy;
      expect(
        aboutHeadingTop - privacyLastRowBottom,
        lessThan(140),
        reason: 'only the usual section gap remains',
      );
      expect(tester.takeException(), isNull);
    },
    skipReason: AppConfig.allowsDestination('wallet') ||
            AppConfig.isFeatureEnabled('availabilityNodes')
        ? 'Requires KUBUS_WEB3_ENABLED=false and '
            'AppConfig.enableAvailabilityNodes=false.'
        : null,
  );

  testWidgets('phone debug build keeps the remaining developer tools', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      home: const SettingsScreen(),
      size: phoneSize,
      devControls: true,
    );
    final l10n = l10nOf(tester);
    expect(
      find.text(l10n.settingsPlatformFeaturesSectionTitle),
      findsOneWidget,
    );
    expect(find.text(l10n.settingsSkipOnboardingTileTitle), findsOneWidget);
    expect(find.text('Reset permission prompts'), findsNothing);
    expect(find.text('Crash reporting'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop layout hides developer tools by override and keeps every '
    'other section on its own page',
    (tester) async {
      await pumpSettings(
        tester,
        home: const DesktopSettingsScreen(),
        size: desktopSize,
        devControls: false,
      );
      final l10n = l10nOf(tester);

      // No navigation item for Platform features (index 6), the rest stay.
      expect(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_6')),
        findsNothing,
      );
      for (final index in [1, 2, 3, 4, 5, 7, 8, 9]) {
        expect(
          find.byKey(ValueKey('desktop_settings_sidebar_item_$index')),
          findsOneWidget,
          reason: 'item $index stays in the list',
        );
      }
      expect(
        find.text(l10n.settingsPlatformFeaturesSectionTitle),
        findsNothing,
      );

      // Items after the removed one still open their own page.
      await openDesktopItem(tester, 7);
      expect(find.text(l10n.settingsSupportDialogTitle), findsWidgets);
      expect(find.text(l10n.desktopSettingsPlatformSubtitle), findsNothing);
      await openDesktopItem(tester, 8);
      expect(find.text(l10n.settingsAboutSectionTitle), findsWidgets);
      expect(find.text(l10n.desktopSettingsPlatformSubtitle), findsNothing);

      // Privacy page: Skip onboarding is gone, its neighbour stays.
      await openDesktopItem(tester, 4);
      expect(find.text('Crash reporting'), findsNothing);
      expect(find.text(l10n.settingsSkipOnboardingTileTitle), findsNothing);

      // The removed permission reset row does not leave a gap or empty group.
      await openDesktopItem(tester, 9);
      expect(find.text('Clear cache'), findsNothing);
      expect(find.text(l10n.settingsDataExportTileTitle), findsOneWidget);
      expect(find.text('Reset permission prompts'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('desktop debug build keeps the remaining developer tools', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      home: const DesktopSettingsScreen(),
      size: desktopSize,
      devControls: true,
    );
    final l10n = l10nOf(tester);

    await openDesktopItem(tester, 6);
    expect(find.text(l10n.desktopSettingsPlatformSubtitle), findsOneWidget);
    await openDesktopItem(tester, 4);
    expect(find.text(l10n.settingsSkipOnboardingTileTitle), findsOneWidget);
    await openDesktopItem(tester, 9);
    expect(find.text('Reset permission prompts'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
