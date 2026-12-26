import '../support/settings_navigation.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/email_preferences.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/auth/forgot_password_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_platform_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import '../support/quiet_promotions.dart';

/// Wave 5A settings hierarchy: email preferences read as Marketing /
/// Activity / Essential groups, app notifications are their own section,
/// essential mail is always on and locked, and ON is the structural teal.
/// The platform's fingerprint check never answers in a widget test.
class _Wallet extends WalletProvider {
  _Wallet({super.solanaWalletService, super.deferInit});
  @override
  Future<bool> canUseBiometrics() async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  Future<void> pumpSettings(
    WidgetTester tester, {
    required Widget home,
    required Size size,
    Locale locale = const Locale('en'),
    bool walletIdentity = false,
    bool signedIn = true,
    bool emailSignIn = false,
    Future<http.Response> Function(http.Request)?
        emailPreferencesRequestHandler,
  }) async {
    SharedPreferences.setMockInitialValues(
      emailSignIn
          ? <String, Object>{
              PreferenceKeys.secureAccountStatusCacheV1:
                  '{"accountId":"settings-hierarchy-profile","hasEmail":true,"hasPassword":true,"email":"settings@example.test","emailVerified":true,"emailAuthEnabled":true}',
            }
          : <String, Object>{},
    );
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(
      MockClient(
        (request) async {
          if ((request.url.path.contains('preferences') ||
                  request.method == 'PATCH') &&
              emailPreferencesRequestHandler != null) {
            return emailPreferencesRequestHandler(request);
          }
          if (emailSignIn &&
              request.url.path.endsWith('/api/auth/account-security-status')) {
            return http.Response(
              '{"data":{"hasEmail":true,"hasPassword":true,"email":"settings@example.test","emailVerified":true,"emailAuthEnabled":true}}',
              200,
              headers: const {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{}',
            404,
            headers: const {'content-type': 'application/json'},
          );
        },
      ),
    );
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(size);
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);

    final profileProvider = ProfileProvider();
    await profileProvider.initialize();
    if (signedIn) {
      // Start the session before attaching the matching profile. This mirrors
      // the app's account identity order and keeps the held profile in-session.
      AccountSessionFixture.start(
        accountId: 'settings-hierarchy-profile',
        wallet: 'settings-hierarchy-wallet',
        email: emailSignIn ? 'settings@example.test' : null,
      );
      addTearDown(AccountSessionFixture.end);
      profileProvider.setCurrentUser(
        UserProfile(
          id: 'settings-hierarchy-profile',
          walletAddress: 'settings-hierarchy-wallet',
          username: 'tester',
          displayName: 'Tester',
          bio: '',
          avatar: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      );
      if (emailSignIn) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          PreferenceKeys.secureAccountStatusCacheV1,
          '{"accountId":"settings-hierarchy-profile","hasEmail":true,"hasPassword":true,"email":"settings@example.test","emailVerified":true,"emailAuthEnabled":true}',
        );
      }
    }
    final emailPreferencesProvider =
        EmailPreferencesProvider(backendApi: BackendApiService());
    emailPreferencesProvider.bindSession(
      hasSession: signedIn,
      accountKey: BackendApiService().authAccountKey,
    );
    addTearDown(emailPreferencesProvider.dispose);
    final solana = SolanaWalletService();
    final walletProvider = _Wallet(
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

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ConfigProvider()),
          ChangeNotifierProvider<PromotionProvider>(
              create: (_) => SwitchedPromotions(open: true)),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider.value(value: profileProvider),
          ChangeNotifierProvider(
            create: (_) => Web3Provider(solanaWalletService: solana),
          ),
          ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
          ChangeNotifierProvider.value(value: qaPlatformProvider()),
          ChangeNotifierProvider(create: (_) => GlassCapabilitiesProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => NavigationProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          ChangeNotifierProvider(create: (_) => StatsProvider()),
          ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
          ChangeNotifierProvider<EmailPreferencesProvider>.value(
            value: emailPreferencesProvider,
          ),
        ],
        child: MaterialApp(
          locale: locale,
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

  Future<void> pumpFrames(WidgetTester tester, {int count = 6}) async {
    for (var i = 0; i < count; i += 1) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  double topOf(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text).first).dy;

  void expectHierarchy(WidgetTester tester) {
    final l10n = l10nOf(tester);
    final marketing = l10n.settingsEmailGroupMarketing;
    final activity = l10n.settingsEmailGroupActivity;
    final essential = l10n.settingsEmailGroupEssential;

    // Group labels are Sofia Sans and appear in order.
    for (final label in [marketing, activity, essential]) {
      final text = tester.widget<Text>(find.text(label));
      expect(text.style?.fontFamily, 'Sofia Sans');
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
      expect(
        topOf(tester, order[i]),
        greaterThan(topOf(tester, order[i - 1])),
        reason: '"${order[i]}" follows "${order[i - 1]}"',
      );
    }

    // Essential mail: on, locked, and explained.
    expect(
      find.text(
        AppConfig.enableWeb3
            ? l10n.settingsEmailGroupEssentialNote
            : l10n.settingsStoreEssentialNote,
      ),
      findsOneWidget,
    );
    final essentialRows = tester
        .widgetList<SettingsCheck>(find.byType(SettingsCheck))
        .where((e) => e.value == true && e.onChanged == null);
    expect(essentialRows, hasLength(AppConfig.enableWeb3 ? 3 : 2));
    for (final title in [
      l10n.settingsEmailPreferencesCriticalAccountSecurityTitle,
      if (AppConfig.enableWeb3)
        l10n.settingsEmailPreferencesCriticalWalletSecurityTitle,
      l10n.settingsEmailPreferencesTransactionalTitle
    ]) {
      final toggle = tester.widget<SettingsCheck>(settingsCheck(title));
      expect(toggle.value, isTrue);
      expect(toggle.onChanged, isNull);
    }
    for (final check in tester
        .widgetList<SettingsCheck>(find.byType(SettingsCheck))
        .where((e) => e.value == true)) {
      final node = find.byWidget(check);
      expect(
          tester
              .widget<ColoredBox>(find
                  .descendant(of: node, matching: find.byType(ColoredBox))
                  .first)
              .color,
          KubusFamilyColors.of(tester.element(node)).active);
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
    testWidgets('desktop notifications hierarchy (${locale.languageCode})', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        home: const DesktopSettingsScreen(),
        size: const Size(1600, 3200),
        locale: locale,
      );
      await tester.tap(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      expectHierarchy(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'phone reset row names the email reset flow '
        '(${locale.languageCode})', (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: const Size(430, 3400),
        locale: locale,
        emailSignIn: true,
      );
      await openSetting(tester, 'settings_row_security');
      final l10n = l10nOf(tester);
      for (var i = 0;
          i < 80 &&
              find.text(l10n.settingsPasswordResetTileTitle).evaluate().isEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        Provider.of<ProfileProvider>(
          tester.element(find.byType(SettingsScreen)),
          listen: false,
        ).isSignedIn,
        isTrue,
      );
      expect(
        (await BackendApiService().getCachedSecureAccountStatus())['hasEmail'],
        isTrue,
      );
      expect(
        (await BackendApiService()
            .getCachedSecureAccountStatus())['hasPassword'],
        isTrue,
      );
      final tile = find.byKey(const Key('settings_password_reset'));
      await tester.ensureVisible(tile);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.settingsPasswordResetTileSubtitle), findsOneWidget);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(
        find.byType(ForgotPasswordScreen, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('settings@example.test'), findsOneWidget);
    });

    testWidgets(
        'phone reset row is hidden without email sign-in '
        '(${locale.languageCode})', (tester) async {
      await pumpSettings(
        tester,
        home: const SettingsScreen(),
        size: const Size(430, 3400),
        locale: locale,
        signedIn: true,
      );
      final l10n = l10nOf(tester);
      expect(find.text(l10n.settingsPasswordResetTileTitle), findsNothing);
    });

    testWidgets(
        'desktop reset row starts the email reset flow '
        '(${locale.languageCode})', (tester) async {
      await pumpSettings(
        tester,
        home: const DesktopSettingsScreen(),
        size: const Size(1600, 1200),
        locale: locale,
        emailSignIn: true,
      );
      final l10n = l10nOf(tester);
      for (var i = 0;
          i < 80 &&
              find.text(l10n.settingsPasswordResetTileTitle).evaluate().isEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        Provider.of<ProfileProvider>(
          tester.element(find.byType(DesktopSettingsScreen)),
          listen: false,
        ).isSignedIn,
        isTrue,
      );
      expect(
        (await BackendApiService().getCachedSecureAccountStatus())['hasEmail'],
        isTrue,
      );
      await tester.tap(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_3')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final tile = find.byKey(
        const Key('desktop_settings_password_reset'),
      );
      expect(tile, findsOneWidget);
      expect(find.text(l10n.settingsPasswordResetTileSubtitle), findsOneWidget);
      await tester.tap(tile);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(find.text('settings@example.test'), findsOneWidget);
    });
  }

  testWidgets('desktop sidebar is flat with an ink selected indicator', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      home: const DesktopSettingsScreen(),
      size: const Size(1600, 1200),
    );
    final item = find.byKey(const ValueKey('desktop_settings_sidebar_item_2'));
    await tester.tap(item);
    await tester.pump(const Duration(milliseconds: 300));

    final colors = KubusFamilyColors.of(tester.element(item));
    ColoredBox bar(Finder entry) => tester.widget<ColoredBox>(
        find.ancestor(of: entry, matching: find.byType(ColoredBox)).first);
    expect(bar(item).color, colors.ink);
    expect(bar(find.byKey(const Key('settings_row_profile'))).color,
        Colors.transparent);
    final sidebar =
        find.ancestor(of: item, matching: find.byType(SingleChildScrollView));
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
        await openSetting(tester, 'settings_row_security');
        expect(find.text(l10n.settingsAutoLockTileTitle), findsOneWidget);
        expect(
          find.text(l10n.settingsSecuritySettingsTileTitle),
          findsNothing,
          reason: 'the phone no longer has a separate Security destination',
        );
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
        await openSetting(tester, 'page_back');
        final accountTile = find.byKey(
          const Key('settings_tile_account_management'),
        );
        await tester.scrollUntilVisible(accountTile, 400);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(accountTile);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }

        for (final label in removedLabels) {
          expect(find.text(label), findsNothing, reason: '$label was removed');
        }
        expect(find.text('Premium'), findsNothing);
        expect(find.text('Enterprise'), findsNothing);
        expect(
          find.text(l10n.settingsAutoLockTimeTitle),
          findsNothing,
          reason: 'the duplicate auto-lock control was removed from this sheet',
        );

        Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
        await tester.pumpAndSettle();
        final privacyTile = find.text(l10n.settingsPagePrivacy).first;
        await tester.ensureVisible(privacyTile);
        await tester.pumpAndSettle();
        await tester.tap(privacyTile);
        await tester.pumpAndSettle();
        expect(find.text(removedLabels.last), findsNothing);
        expect(
          find.text(l10n.settingsPasswordResetTileTitle),
          findsNothing,
          reason: 'the account has no email sign-in credential',
        );
      },
    );
  }

  for (final locale in const [Locale('en'), Locale('sl')]) {
    for (final signedIn in [false, true]) {
      testWidgets(
          'removed Settings controls stay absent on phone and desktop '
          '(${locale.languageCode}, ${signedIn ? 'signed in' : 'guest'})', (
        tester,
      ) async {
        final removedLabels = locale.languageCode == 'sl'
            ? const [
                'Spremeni geslo',
                'Deaktiviraj ra\u010dun',
                'Oceni aplikacijo',
                'Po\u010disti predpomnilnik',
                'Vidnost profila',
                'Samo prijatelji',
                'Na\u010din zasebnosti',
                'Poro\u010danje o zru\u0161itvah',
                'Prika\u017ei prijatelje',
                'Zbiranje podatkov',
                'Personalizirani oglasi',
                'Sledenje lokaciji',
              ]
            : const [
                'Change password',
                'Deactivate account',
                'Rate app',
                'Clear cache',
                'Profile visibility',
                'Friends only',
                'Privacy mode',
                'Crash reporting',
                'Show friends',
                'Data collection',
                'Personalized ads',
                'Location tracking',
              ];

        await pumpSettings(
          tester,
          home: const SettingsScreen(),
          size: const Size(430, 3400),
          locale: locale,
          signedIn: signedIn,
        );
        for (final label in removedLabels) {
          expect(
            find.text(label),
            findsNothing,
            reason: '$label is absent for the phone signedIn=$signedIn',
          );
        }

        if (signedIn) {
          final account = find.byKey(
            const Key('settings_tile_account_management'),
          );
          await tester.scrollUntilVisible(account, 450);
          await tester.tap(account);
          await tester.pump(const Duration(milliseconds: 300));
          for (final label in removedLabels) {
            expect(
              find.text(label),
              findsNothing,
              reason: '$label is absent in phone account management',
            );
          }
          await tester.tap(
            find.byKey(const Key('page_back')),
          );
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
          final privacy = find.byKey(
            const Key('settings_tile_privacy_settings'),
          );
          await tester.ensureVisible(privacy);
          await tester.pump(const Duration(milliseconds: 200));
          await tester.tap(privacy);
          await tester.pump(const Duration(milliseconds: 300));
          for (final label in removedLabels) {
            expect(
              find.text(label),
              findsNothing,
              reason: '$label is absent in phone privacy settings',
            );
          }
          Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
        }

        await pumpSettings(
          tester,
          home: const DesktopSettingsScreen(),
          size: const Size(1600, 3200),
          locale: locale,
          signedIn: signedIn,
        );
        for (final index in [
          if (signedIn) ...[
            'desktop_settings_sidebar_item_3',
            'desktop_settings_sidebar_item_4'
          ],
          'settings_category_about',
          if (signedIn) 'settings_category_exit'
        ]) {
          await tester.tap(
            find.byKey(ValueKey(index)),
          );
          await tester.pump(const Duration(milliseconds: 300));
          for (final label in removedLabels) {
            expect(
              find.text(label),
              findsNothing,
              reason:
                  '$label is absent on desktop section $index signedIn=$signedIn',
            );
          }
        }
        expect(tester.takeException(), isNull);
      });
    }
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
        await openWalletSettings(tester);
        if (!AppConfig.allowsDestination('wallet')) {
          expect(find.text(l10n.settingsNetworkDevnetTitle), findsNothing);
          expect(
              find.text(l10n.settingsNetworkDevnetSubtitle, findRichText: true),
              findsNothing);
          expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
          expect(find.text('Mainnet'), findsNothing);
          expect(find.text('Testnet'), findsNothing);
          return;
        }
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
      },
    );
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
        await openWalletSettings(tester);
        if (!AppConfig.allowsDestination('wallet')) {
          expect(find.text(l10n.settingsNetworkDevnetTitle), findsNothing);
          expect(
              find.text(l10n.settingsNetworkDevnetSubtitle, findRichText: true),
              findsNothing);
          expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
          expect(find.text('Mainnet'), findsNothing);
          expect(find.text('Testnet'), findsNothing);
          return;
        }
        expect(find.text(l10n.settingsNetworkDevnetTitle), findsWidgets);
        expect(
          find.text(l10n.settingsNetworkDevnetSubtitle, findRichText: true),
          findsOneWidget,
        );
        expectBrandedSubtitle(tester, l10n.settingsNetworkDevnetSubtitle);
        expect(find.text('Mainnet'), findsNothing);
        expect(find.text('Testnet'), findsNothing);
      },
    );
  }

  testWidgets('mobile auto-lock remains active and stores seconds', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      home: const SettingsScreen(),
      size: const Size(430, 3400),
    );
    final l10n = l10nOf(tester);
    await openSetting(tester, 'settings_row_security');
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

  testWidgets('desktop Security destination has one auto-lock control',
      (tester) async {
    await pumpSettings(
      tester,
      home: const DesktopSettingsScreen(),
      size: const Size(1600, 1200),
    );
    final l10n = l10nOf(tester);
    await tester.tap(
      find.byKey(const ValueKey('desktop_settings_sidebar_item_3')),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l10n.settingsAutoLockTileTitle), findsOneWidget,
        reason: 'the retained Security destination owns one auto-lock row');
  });

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} email preference reports success and rolls back failure',
      (tester) async {
        final firstWriteStarted = Completer<void>();
        final firstWriteAnswer = Completer<void>();
        String? firstWriteBody;
        var patchCount = 0;
        await pumpSettings(
          tester,
          home: mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          size: mobile ? const Size(430, 3400) : const Size(1600, 3200),
          emailSignIn: true,
          emailPreferencesRequestHandler: (request) async {
            if (request.method == 'GET') {
              return http.Response(
                '{"emailPreferences":{"marketingProductUpdates":false}}',
                200,
                headers: const {'content-type': 'application/json'},
              );
            }
            patchCount += 1;
            if (patchCount == 1) {
              firstWriteBody = request.body;
              firstWriteStarted.complete();
              await firstWriteAnswer.future;
              return http.Response(
                '{"emailPreferences":$firstWriteBody}',
                200,
                headers: const {'content-type': 'application/json'},
              );
            }
            return http.Response(
              '{"error":"fixture rejected preference write"}',
              500,
              headers: const {'content-type': 'application/json'},
            );
          },
        );
        final l10n = l10nOf(tester);
        if (mobile) {
          final accountTile =
              find.byKey(const Key('settings_tile_account_management'));
          await tester.scrollUntilVisible(accountTile, 400);
          await tester.tap(accountTile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
          );
        }
        await tester.pump(const Duration(milliseconds: 300));

        final settingsScreen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final emailPreferences = Provider.of<EmailPreferencesProvider>(
          tester.element(settingsScreen),
          listen: false,
        );
        expect(emailPreferences.canManage, isTrue);
        final productTitle =
            find.text(l10n.settingsEmailPreferencesProductUpdatesTitle);
        final row = find.ancestor(
          of: productTitle,
          matching: find.byType(SettingsCheck),
        );
        await tester.ensureVisible(row);
        await tester.pump();
        final emailSwitch = row;
        expect(tester.widget<SettingsCheck>(emailSwitch).value, isFalse);

        tester.widget<SettingsCheck>(emailSwitch).onChanged!(true);
        expect(emailPreferences.isUpdating, isTrue);
        for (var i = 0; i < 10 && !firstWriteStarted.isCompleted; i++) {
          await tester.pump(const Duration(milliseconds: 80));
        }
        expect(firstWriteStarted.isCompleted, isTrue,
            reason:
                'the current-account PATCH reaches the test server; updating=${emailPreferences.isUpdating}, error=${emailPreferences.lastErrorMessage}, patches=$patchCount');
        expect(find.text(l10n.settingsPreferenceUpdatedToast), findsNothing,
            reason: 'success is shown after the server answer');
        firstWriteAnswer.complete();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(l10n.settingsPreferenceUpdatedToast), findsOneWidget);
        expect(tester.widget<SettingsCheck>(emailSwitch).value, isTrue);

        ScaffoldMessenger.of(tester.element(settingsScreen))
            .hideCurrentSnackBar();
        await tester.pump(const Duration(milliseconds: 300));
        tester.widget<SettingsCheck>(emailSwitch).onChanged!(false);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(l10n.settingsPreferenceUpdateFailedToast),
            findsOneWidget);
        expect(tester.widget<SettingsCheck>(emailSwitch).value, isTrue,
            reason: 'the prior current-account preference is restored');
        expect(patchCount, 2);
      },
    );
  }

  testWidgets('guest Settings can control device alerts on the phone',
      (tester) async {
    await pumpSettings(
      tester,
      home: const SettingsScreen(),
      size: const Size(430, 3400),
      signedIn: false,
    );

    await openSetting(tester, 'settings_row_data');
    expect(
      find.byKey(const Key('settings_device_notifications')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('settings_tile_account_management')),
        findsNothing);
  });

  testWidgets('desktop guest sees the device alert switch only',
      (tester) async {
    await pumpSettings(
      tester,
      home: const DesktopSettingsScreen(),
      size: const Size(1600, 1200),
      signedIn: false,
    );
    await tester.tap(
      find.byKey(const ValueKey('settings_category_data')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final l10n = l10nOf(tester);

    expect(settingsCheck(l10n.settingsPushNotificationsTitle), findsOneWidget);
    expect(find.text(l10n.settingsInAppNotificationsMasterTitle), findsNothing);
    expect(
      find.text(l10n.settingsEmailPreferencesProductUpdatesTitle),
      findsNothing,
    );
    expect(
      find.text(l10n.settingsInAppNotificationsArtTitle),
      findsNothing,
    );
  });

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} retries failed email settings before enabling switches',
      (tester) async {
        var reads = 0;
        var writes = 0;
        await pumpSettings(
          tester,
          home: mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          size: mobile ? const Size(430, 900) : const Size(1600, 1200),
          emailPreferencesRequestHandler: (request) async {
            if (request.method == 'GET') {
              reads += 1;
              if (reads <= 2) return http.Response('unavailable', 503);
              return http.Response(
                '{"emailPreferences":{"marketingProductUpdates":true,"activityArt":false}}',
                200,
                headers: const {'content-type': 'application/json'},
              );
            }
            writes += 1;
            return http.Response(
              '{"emailPreferences":{"marketingProductUpdates":false,"activityArt":false}}',
              200,
              headers: const {'content-type': 'application/json'},
            );
          },
        );

        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final l10n = AppLocalizations.of(tester.element(screen))!;
        final emailProvider = Provider.of<EmailPreferencesProvider>(
          tester.element(screen),
          listen: false,
        );
        expect(emailProvider.initialized, isFalse);

        if (mobile) {
          expect(
            find.text(l10n.settingsAccountSummary(l10n.commonOff)),
            findsNothing,
          );
          final accountTile =
              find.byKey(const Key('settings_tile_account_management'));
          await tester.ensureVisible(accountTile);
          await tester.tap(accountTile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
          );
        }
        await pumpFrames(tester, count: 8);

        expect(reads, 2, reason: 'entering the page retries once');
        expect(
            find.text(l10n.settingsEmailPreferencesLoadFailed), findsOneWidget);
        final productRow = find.ancestor(
          of: find.text(l10n.settingsEmailPreferencesProductUpdatesTitle),
          matching: find.byType(SettingsCheck),
        );
        final productSwitch = productRow;
        expect(tester.widget<SettingsCheck>(productSwitch).onChanged, isNull);
        expect(writes, 0);

        await tester.ensureVisible(
            find.byKey(const Key('settings_email_preferences_retry')));
        await tester.pump();
        await tester.tap(
          find.byKey(const Key('settings_email_preferences_retry')),
        );
        await pumpFrames(tester, count: 8);
        expect(reads, 3);
        expect(emailProvider.canEdit, isTrue);
        expect(tester.widget<SettingsCheck>(productSwitch).value, isTrue);
        expect(
            tester.widget<SettingsCheck>(productSwitch).onChanged, isNotNull);

        tester.widget<SettingsCheck>(productSwitch).onChanged!(false);
        await pumpFrames(tester, count: 8);
        expect(writes, 1);
        expect(emailProvider.preferences.marketingProductUpdates, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mobile in <bool>[true, false]) {
    for (final failWrite in <bool>[false, true]) {
      testWidgets(
        '${mobile ? 'phone' : 'desktop'} keeps the email write result across a same-account refresh (${failWrite ? 'failure' : 'success'})',
        (tester) async {
          final writeStarted = Completer<void>();
          final writeResponse = Completer<http.Response>();
          final serverPreferences = EmailPreferences.defaults().copyWith(
            marketingProductUpdates: true,
          );
          http.Response payload(EmailPreferences preferences) => http.Response(
                jsonEncode(<String, dynamic>{
                  'emailPreferences': preferences.toJson(),
                }),
                200,
                headers: const {'content-type': 'application/json'},
              );

          await pumpSettings(
            tester,
            home:
                mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
            size: mobile ? const Size(430, 900) : const Size(1600, 1200),
            emailPreferencesRequestHandler: (request) async {
              if (request.method == 'GET') return payload(serverPreferences);
              if (request.method != 'PATCH') {
                return http.Response('not found', 404);
              }
              writeStarted.complete();
              return writeResponse.future;
            },
          );
          final screen = find.byType(
            mobile ? SettingsScreen : DesktopSettingsScreen,
          );
          final l10n = AppLocalizations.of(tester.element(screen))!;
          final emailProvider = Provider.of<EmailPreferencesProvider>(
            tester.element(screen),
            listen: false,
          );
          expect(emailProvider.initialized, isTrue);

          if (mobile) {
            final accountTile =
                find.byKey(const Key('settings_tile_account_management'));
            await tester.ensureVisible(accountTile);
            await tester.tap(accountTile);
          } else {
            await tester.tap(
              find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
            );
          }
          await pumpFrames(tester, count: 6);

          final productRow = find.ancestor(
            of: find.text(l10n.settingsEmailPreferencesProductUpdatesTitle),
            matching: find.byType(SettingsCheck),
          );
          final productSwitch = productRow;
          tester.widget<SettingsCheck>(productSwitch).onChanged!(false);
          await writeStarted.future;
          await tester.pump();

          final previousEpoch = BackendApiService().authSessionEpoch;
          BackendApiService().refreshAuthSessionForTesting(
            AccountSessionFixture.jwt(
              accountId: 'settings-hierarchy-profile',
              wallet: 'settings-hierarchy-wallet',
              email: 'refreshed@example.test',
            ),
          );
          expect(
              BackendApiService().authSessionEpoch, greaterThan(previousEpoch));
          writeResponse.complete(
            failWrite
                ? http.Response('unavailable', 503)
                : payload(serverPreferences.copyWith(
                    marketingProductUpdates: false,
                  )),
          );
          await pumpFrames(tester, count: 8);

          expect(
            find.text(
              failWrite
                  ? l10n.settingsPreferenceUpdateFailedToast
                  : l10n.settingsPreferenceUpdatedToast,
            ),
            findsOneWidget,
          );
          expect(
            emailProvider.preferences.marketingProductUpdates,
            failWrite,
          );
          expect(tester.widget<SettingsCheck>(productSwitch).value, failWrite);
          if (mobile) {
            expect(
              find.byKey(const Key('settings_detail_notifications')),
              findsOneWidget,
            );
          } else {
            expect(find.text(l10n.commonNotifications), findsWidgets);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final mobile in <bool>[true, false]) {
    testWidgets(
      '${mobile ? 'phone' : 'desktop'} ignores an email result after sign-out',
      (tester) async {
        final writeStarted = Completer<void>();
        final writeResponse = Completer<http.Response>();
        final serverPreferences = EmailPreferences.defaults().copyWith(
          marketingProductUpdates: true,
        );
        http.Response payload() => http.Response(
              jsonEncode(<String, dynamic>{
                'emailPreferences': serverPreferences.toJson(),
              }),
              200,
              headers: const {'content-type': 'application/json'},
            );
        await pumpSettings(
          tester,
          home: mobile ? const SettingsScreen() : const DesktopSettingsScreen(),
          size: mobile ? const Size(430, 900) : const Size(1600, 1200),
          emailPreferencesRequestHandler: (request) async {
            if (request.method == 'GET') return payload();
            if (request.method != 'PATCH') {
              return http.Response('not found', 404);
            }
            writeStarted.complete();
            return writeResponse.future;
          },
        );
        final screen = find.byType(
          mobile ? SettingsScreen : DesktopSettingsScreen,
        );
        final l10n = AppLocalizations.of(tester.element(screen))!;
        if (mobile) {
          final accountTile =
              find.byKey(const Key('settings_tile_account_management'));
          await tester.ensureVisible(accountTile);
          await tester.tap(accountTile);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
          );
        }
        await pumpFrames(tester, count: 6);
        final productRow = find.ancestor(
          of: find.text(l10n.settingsEmailPreferencesProductUpdatesTitle),
          matching: find.byType(SettingsCheck),
        );
        final productSwitch = productRow;
        tester.widget<SettingsCheck>(productSwitch).onChanged!(false);
        await writeStarted.future;
        await tester.pump();

        AccountSessionFixture.end();
        await tester.pump();
        writeResponse.complete(payload());
        await pumpFrames(tester, count: 8);

        expect(find.text(l10n.settingsPreferenceUpdatedToast), findsNothing);
        expect(
            find.text(l10n.settingsPreferenceUpdateFailedToast), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final desktop in [false, true]) {
    testWidgets(
        'Every editable email switch retries its own failed PATCH desktop=$desktop',
        (t) async {
      var writes = 0;
      http.Response success(String fields) =>
          http.Response('{"emailPreferences":$fields}', 200,
              headers: const {'content-type': 'application/json'});
      await pumpSettings(t,
          home:
              desktop ? const DesktopSettingsScreen() : const SettingsScreen(),
          size: desktop ? const Size(1440, 900) : const Size(390, 844),
          emailSignIn: true, emailPreferencesRequestHandler: (r) async {
        if (r.method == 'GET') {
          return success(jsonEncode(EmailPreferences.defaults().toJson()));
        }
        if (r.method != 'PATCH') throw StateError(r.method);
        return (++writes).isOdd
            ? http.Response('unavailable', 503)
            : success(r.body);
      });
      await openSetting(
          t,
          desktop
              ? 'desktop_settings_sidebar_item_2'
              : 'settings_tile_account_management');
      final l = l10nOf(t);
      final checks = t
          .widgetList<SettingsCheck>(find.byType(SettingsCheck))
          .where((w) => w.onChanged != null)
          .map((w) => w.key)
          .whereType<ValueKey<String>>()
          .where((k) => k.value.startsWith('settings_switch_mail_'))
          .toList();
      expect(checks.length, greaterThanOrEqualTo(8));
      for (final key in checks) {
        SettingsCheck read() => t.widget<SettingsCheck>(find.byKey(key));
        final value = read().value!;
        read().onChanged!(!value);
        await pumpFrames(t, count: 6);
        expect(read().value, value, reason: key.value);
        expect(
            find.text(l.settingsPreferenceUpdateFailedToast), findsOneWidget);
        final retry = find.text(l.commonRetry);
        await t.ensureVisible(retry);
        await t.pump();
        await t.tap(retry);
        await pumpFrames(t, count: 6);
        expect(read().value, !value, reason: key.value);
        expect(find.text(l.settingsPreferenceUpdateFailedToast), findsNothing);
        await t.pump(const Duration(seconds: 6));
        await t.pump(const Duration(seconds: 1));
      }
      expect(writes, checks.length * 2);
    });
  }
}
