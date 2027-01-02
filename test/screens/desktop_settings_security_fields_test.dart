import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/email_preferences.dart';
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
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import '../support/settings_navigation.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_font_loader.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:art_kubus/widgets/settings_confirmation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/qa_platform_provider.dart';

class _Wallet extends WalletProvider {
  _Wallet({this.walletLinked = true}) : super(deferInit: true);

  final bool walletLinked;

  @override
  String? get currentWalletAddress => walletLinked ? 'wallet123' : null;

  @override
  bool get hasWalletIdentity => walletLinked;

  @override
  Future<bool> hasPin() async => true;

  @override
  Future<bool> hasPinOrThrow() async => true;

  @override
  Future<bool> canUseBiometrics() async => true;
}

/// Local verification is refused, so a gated change must leave storage alone.
class _RefusingGate extends SecurityGateProvider {
  @override
  Future<bool> requireSensitiveActionVerification() async => false;
}

class _AllowingGate extends SecurityGateProvider {
  @override
  Future<bool> requireSensitiveActionVerification() async => true;
}

class _HeldGate extends SecurityGateProvider {
  final verification = Completer<bool>();
  int verificationCalls = 0;
  int reloadCalls = 0;

  @override
  Future<bool> requireSensitiveActionVerification() {
    verificationCalls++;
    return verification.future;
  }

  @override
  Future<void> reloadSettings() async {
    reloadCalls++;
  }
}

Widget _app(
  SecurityGateProvider gate, {
  Locale locale = const Locale('en'),
  bool reduceMotion = false,
  bool walletLinked = true,
}) {
  AccountSessionFixture.start(
      accountId: 'settings-security-profile',
      wallet: walletLinked ? 'wallet123' : null);
  addTearDown(AccountSessionFixture.end);
  final wallet = _Wallet(walletLinked: walletLinked);
  final web3Provider = Web3Provider()..bindWalletProvider(wallet);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ConfigProvider>(create: (_) => ConfigProvider()),
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      ChangeNotifierProvider<GlassCapabilitiesProvider>(
        create: (_) => GlassCapabilitiesProvider(),
      ),
      ChangeNotifierProvider<NotificationProvider>(
        create: (_) => NotificationProvider(),
      ),
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ChangeNotifierProvider<Web3Provider>.value(value: web3Provider),
      ChangeNotifierProvider<PlatformProvider>.value(
        value: qaPlatformProvider(),
      ),
      ChangeNotifierProvider<ProfileProvider>(
        create: (_) => ProfileProvider()
          ..setCurrentUser(
            UserProfile(
              id: 'settings-security-profile',
              userId: 'settings-security-profile',
              walletAddress: walletLinked ? 'wallet123' : '',
              username: 'tester',
              displayName: 'Tester',
              bio: '',
              avatar: '',
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          ),
      ),
      ChangeNotifierProvider<NavigationProvider>(
        create: (_) => NavigationProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
      ChangeNotifierProvider<EmailPreferencesProvider>(
        create: (_) => _FakeEmailPreferencesProvider(),
      ),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: const DesktopSettingsScreen(),
    ),
  );
}

class _FakeEmailPreferencesProvider extends EmailPreferencesProvider {
  _FakeEmailPreferencesProvider() : super();

  @override
  bool get initialized => true;

  @override
  bool get isLoading => false;

  @override
  EmailPreferences get preferences => EmailPreferences.defaults();
}

Future<void> _openSecurity(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey('desktop_settings_sidebar_item_3')),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Finder _switchFor(String title) => settingsCheck(title);
void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsEn();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'requirePin': true,
      'biometricAuth': true,
      'autoLockTime': '5 minutes',
      'autoLockSeconds': 300,
    });
    BackendApiService().setHttpClient(
      MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{'success': false}),
          404,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
  });

  Future<void> pumpSettings(
    WidgetTester tester,
    SecurityGateProvider gate, {
    Locale locale = const Locale('en'),
  }) async {
    tester.view.devicePixelRatio = 1.0;
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(gate, locale: locale));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await _openSecurity(tester);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  for (final (locale, strings, width, walletLinked) in [
    (const Locale('en'), AppLocalizationsEn(), 900.0, true),
    (const Locale('sl'), AppLocalizationsSl(), 1199.0, false),
  ]) {
    testWidgets('compact Settings opens Security and Log out in $locale', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _app(
          _RefusingGate(),
          locale: locale,
          reduceMotion: true,
          walletLinked: walletLinked,
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      final menu = find.byKey(const Key('settings_search'));
      expect(menu, findsOneWidget);
      expect(find.byTooltip(strings.commonBack), findsOneWidget);
      final profile =
          Provider.of<ProfileProvider>(tester.element(menu), listen: false);
      final profileId = profile.heldProfile?.id;
      expect(profileId, 'settings-security-profile');
      expect(MediaQuery.disableAnimationsOf(tester.element(menu)), isTrue);
      final security = find.byKey(const Key('desktop_settings_sidebar_item_3'));
      bool focused() {
        var found = false;
        FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
          found = e.widget.key == const Key('settings_search');
          return !found;
        });
        return found;
      }

      for (var i = 0; i < 18 && !focused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focused(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      for (final title in [
        strings.settingsWalletSectionTitle,
        strings.settingsPageLooks,
        strings.commonNotifications,
        strings.settingsPageSecurity,
        strings.settingsPagePrivacy,
        strings.userProfileAchievementsTitle,
        strings.settingsPlatformFeaturesSectionTitle,
        strings.settingsAboutSupportTileTitle,
        strings.settingsPageAbout,
        strings.settingsPageExit
      ]) {
        await tester.enterText(find.byType(TextField), title);
        await tester.pump();
        expect(
            find.descendant(
                of: find.byType(ListView), matching: find.text(title)),
            findsOneWidget);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(security, findsOneWidget);
      await openSetting(tester, 'desktop_settings_sidebar_item_3');
      final removedSecurityLabels = locale.languageCode == 'sl'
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
      for (final label in removedSecurityLabels) {
        expect(find.text(label), findsNothing, reason: '$label was removed');
      }
      expect(find.text('Premium'), findsNothing);
      expect(find.text('Enterprise'), findsNothing);
      expect(find.text(strings.settingsAutoLockTileTitle), findsOneWidget);
      expect(
          find
                  .byKey(const Key('settings_detail_security'))
                  .evaluate()
                  .isNotEmpty ||
              find.text(strings.settingsPageSecurity).evaluate().length == 2,
          isTrue);
      if (width < 1024) await openSetting(tester, 'page_back');
      await openSetting(tester,
          width < 1024 ? 'settings_row_exit' : 'settings_category_exit');
      if (width < 1024) {
        await openSetting(tester, 'settings_row_logout');
      } else {
        await tester.tap(find.text(strings.commonContinue));
        await tester.pumpAndSettle();
      }
      expect(
          find.descendant(
              of: find.byType(SettingsConfirmation),
              matching: find.text(walletLinked
                  ? strings.settingsLogoutDialogBody
                  : strings.settingsLogoutDialogBodyAccountOnly)),
          findsOneWidget);
      await tester.tap(find.text(strings.commonCancel));
      await tester.pumpAndSettle();
      expect(find.text(removedSecurityLabels[2]), findsNothing);
      expect(profile.heldProfile?.id, profileId);
      expect(find.text(strings.settingsDeleteAccountTileTitle), findsOneWidget);
      if (width < 1024) await openSetting(tester, 'page_back');
      await openSetting(tester,
          width < 1024 ? 'settings_row_data' : 'settings_category_data');
      expect(find.text(strings.settingsDataExportTileTitle), findsOneWidget);
      expect(ModalRoute.of(tester.element(menu))?.isCurrent, isTrue);
      expect(profile.heldProfile?.id, profileId);
    });
  }

  testWidgets(
    'unrelated toggle does not write back a PIN change made elsewhere',
    (tester) async {
      await pumpSettings(tester, _AllowingGate());
      expect(
        find.byKey(const ValueKey('desktop_settings_section_menu')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_3')),
        findsOneWidget,
      );

      // The Security Hub turns the PIN requirement off while Settings is alive.
      await tester.runAsync(() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('requirePin', false);
      });

      await tester.tap(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await openSetting(tester, 'settings_category_data');
      await tester.tap(_switchFor(l10n.settingsAnalyticsTileTitle));
      await tester.pump(const Duration(milliseconds: 300));

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool('requirePin'),
        isFalse,
        reason: 'the stale screen must not restore its own requirePin',
      );
      expect(prefs.getBool('biometricAuth'), isTrue);
    },
  );

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets('login notice control is absent in $locale', (tester) async {
      await pumpSettings(tester, _RefusingGate(), locale: locale);

      await tester.tap(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_2')),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.text(
          locale.languageCode == 'sl'
              ? 'Obvestila o prijavi'
              : 'Login notifications',
        ),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('desktop_settings_sidebar_item_4')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text(
          locale.languageCode == 'sl' ? 'Hramba podatkov' : 'Data retention',
        ),
        findsNothing,
      );
    });
  }

  testWidgets('the existing auto-lock dropdown still writes seconds', (
    tester,
  ) async {
    await pumpSettings(tester, _RefusingGate());

    await tester.tap(find.text(l10n.settingsAutoLockTileTitle));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(l10n.settingsAutoLock1Minute).last);
    await tester.pump(const Duration(milliseconds: 400));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('autoLockSeconds'), 60);
    expect(prefs.getString('autoLockTime'), '1 minute');
  });

  testWidgets('every auto-lock choice is written and read back', (
    tester,
  ) async {
    await pumpSettings(tester, _AllowingGate());

    for (final entry in SettingsService.autoLockSecondsByLabel.entries) {
      await tester.tap(find.text(l10n.settingsAutoLockTileTitle));
      await tester.pumpAndSettle();
      final choice = find.text(autoLockLabels(l10n)[entry.key]!).last;
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();

      final stored = await SettingsService.loadSettings();
      expect(stored.autoLockTime, entry.key);
      expect(stored.autoLockSeconds, entry.value, reason: entry.key);
    }
  });

  testWidgets('the settings row names no unknown auto-lock label', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('autoLockTime', 'Future label');
    await pumpSettings(tester, _RefusingGate());

    expect(find.text(l10n.settingsAutoLockTileTitle), findsOneWidget);
    expect(find.text('Future label'), findsNothing);
  });

  testWidgets('auto-lock to Never is refused and leaves storage unchanged', (
    tester,
  ) async {
    await pumpSettings(tester, _RefusingGate());

    await tester.tap(find.text(l10n.settingsAutoLockTileTitle));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.text(l10n.settingsAutoLockNever).last);
    await tester.tap(find.text(l10n.settingsAutoLockNever).last);
    await tester.pump(const Duration(milliseconds: 400));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('autoLockSeconds'), 300);
    expect(prefs.getString('autoLockTime'), '5 minutes');
  });

  testWidgets('auto-lock saves once while verification is held',
      (tester) async {
    final gate = _HeldGate();
    addTearDown(gate.dispose);
    await pumpSettings(tester, gate);

    await tester.tap(find.text(l10n.settingsAutoLockTileTitle));
    await tester.pump(const Duration(milliseconds: 400));
    final never = find.text(l10n.settingsAutoLockNever).last;
    await tester.ensureVisible(never);
    await tester.tap(never);
    for (var attempt = 0;
        attempt < 8 && gate.verificationCalls == 0;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(gate.verificationCalls, 1);

    await tester.tap(find.text(l10n.settingsAutoLockNever).last);
    await tester.pump();
    expect(gate.verificationCalls, 1);

    gate.verification.complete(true);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(gate.reloadCalls, 1);
    expect(prefs.getInt('autoLockSeconds'), 0);
    expect(prefs.getString('autoLockTime'), 'Never');
  });

  testWidgets('biometric off is refused and leaves storage unchanged', (
    tester,
  ) async {
    await pumpSettings(tester, _RefusingGate());

    await tester.tap(_switchFor(l10n.settingsBiometricTileTitle));
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('biometricAuth'), isTrue);
  });

  testWidgets('biometric off is written once local verification passes', (
    tester,
  ) async {
    await pumpSettings(tester, _AllowingGate());

    await tester.tap(_switchFor(l10n.settingsBiometricTileTitle));
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('biometricAuth'), isFalse);
  });
}
