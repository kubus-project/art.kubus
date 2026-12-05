import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/community/profile_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio_create_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';

const _forbiddenVisibleStrings = <String>[
  'wallet',
  'denarn',
  'solana',
  'devnet',
  'mainnet',
  'testnet',
  'nft',
  'token',
  'žeton',
  'kub8',
  'mint',
  'dao',
  'governance',
  'upravljanj',
  'treasury',
  'zaklad',
  'marketplace',
  'tržnic',
  'walletconnect',
  'recovery phrase',
  'obnovitven',
  'seed phrase',
  'semensk',
];

List<SingleChildWidget> _settingsProviders() => <SingleChildWidget>[
      ChangeNotifierProvider<PlatformProvider>(
        create: (_) => PlatformProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>(
        create: (_) => SecurityGateProvider(),
      ),
      ChangeNotifierProvider<EmailPreferencesProvider>(
        create: (_) => EmailPreferencesProvider(),
      ),
      ChangeNotifierProvider<SupportCenterProvider>(
        create: (_) => SupportCenterProvider(supportEnabled: true),
      ),
      ChangeNotifierProvider<KubusNodeProvider>(
        create: (_) => KubusNodeProvider(),
      ),
    ];

String _renderedCopy(WidgetTester tester) {
  final values = <String>[];
  for (final widget in tester.widgetList<Text>(find.byType(Text))) {
    final value = widget.data ?? widget.textSpan?.toPlainText();
    if (value != null && value.isNotEmpty) values.add(value);
  }
  for (final widget in tester.widgetList<RichText>(find.byType(RichText))) {
    values.add(widget.text.toPlainText());
  }
  for (final widget in tester.widgetList<Tooltip>(find.byType(Tooltip))) {
    final message = widget.message;
    if (message != null && message.isNotEmpty) values.add(message);
  }
  for (final widget in tester.widgetList<Semantics>(find.byType(Semantics))) {
    final label = widget.properties.label;
    if (label != null && label.isNotEmpty) values.add(label);
  }
  return values.join('\n').toLowerCase();
}

Future<void> _pumpStoreSurface(
  WidgetTester tester, {
  required Widget child,
  required Locale locale,
  bool signedIn = true,
  bool desktop = false,
}) async {
  await pumpProductSurface(
    tester,
    child: child,
    locale: locale,
    size: desktop ? const Size(1440, 1000) : const Size(390, 844),
    signedInProfile: signedIn ? qaOwner().copyWith(walletAddress: '') : null,
    extraProviders: _settingsProviders(),
    settle: const Duration(milliseconds: 100),
  );
  await tester.pump(const Duration(milliseconds: 250));
}

void _expectNoWeb3Copy(WidgetTester tester, String surface, Locale locale) {
  final rendered = _renderedCopy(tester);
  for (final term in _forbiddenVisibleStrings) {
    expect(
      rendered,
      isNot(contains(term)),
      reason: '$surface (${locale.languageCode}) displayed "$term".',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    if (AppConfig.web3Enabled) {
      fail(
        'Store-profile tests require --dart-define=KUBUS_WEB3_ENABLED=false.',
      );
    }
  });

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('English and Slovenian store surfaces contain no web3 copy',
      (tester) async {
    final surfaces = <(String, Widget, bool, bool)>[
      ('app shell and home', const HomeScreen(), true, false),
      ('profile', const ProfileScreen(), true, false),
      ('mobile settings', const SettingsScreen(), true, false),
      (
        'desktop settings',
        const DesktopSettingsScreen(),
        true,
        true,
      ),
      ('sign in', const SignInScreen(), false, false),
      (
        'onboarding account step',
        const OnboardingFlowScreen(initialStepId: 'account'),
        false,
        false,
      ),
      ('artist studio', const ArtistStudio(), true, false),
      ('institution hub', const InstitutionHub(), true, false),
      ('achievements', const AchievementsPage(), true, false),
      ('kubus Node pairing', const KubusNodeScreen(), true, false),
    ];

    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final (name, child, signedIn, desktop) in surfaces) {
        await _pumpStoreSurface(
          tester,
          child: child,
          locale: locale,
          signedIn: signedIn,
          desktop: desktop,
        );
        _expectNoWeb3Copy(tester, name, locale);
        expect(tester.takeException(), isNull,
            reason: '$name ${locale.languageCode}');
      }
    }
  });

  testWidgets('onboarding omits wallet steps for a new and existing session',
      (tester) async {
    for (final existingSession in <bool>[false, true]) {
      await _pumpStoreSurface(
        tester,
        child: const OnboardingFlowScreen(
          initialStepId: 'walletConnect',
          requiresWalletSetup: true,
        ),
        locale: const Locale('en'),
        signedIn: existingSession,
      );
      final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
      final stepIds = (state.debugStepIds as List<String>).toSet();
      expect(stepIds, contains('account'));
      expect(stepIds, isNot(contains('walletConnect')));
      expect(stepIds, isNot(contains('walletBackup')));
      expect(state.debugCurrentStepId, 'account');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('mixed creator and backend screens retain ordinary actions',
      (tester) async {
    final l10n = AppLocalizationsEn();

    await _pumpStoreSurface(
      tester,
      child: const ArtistStudioCreateScreen(),
      locale: const Locale('en'),
    );
    expect(
        find.text(l10n.artistStudioCreateOptionArtworkTitle), findsOneWidget);
    expect(
        find.text(l10n.artistStudioCreateOptionCollectionTitle), findsNothing);
    _expectNoWeb3Copy(tester, 'artist create', const Locale('en'));

    await _pumpStoreSurface(
      tester,
      child: const InstitutionHub(embedded: true),
      locale: const Locale('en'),
    );
    expect(find.byType(InstitutionHub), findsOneWidget);
    expect(find.text(l10n.navigationScreenInstitutionHub), findsOneWidget);
    expect(tester.takeException(), isNull);
    _expectNoWeb3Copy(tester, 'institution hub', const Locale('en'));

    await _pumpStoreSurface(
      tester,
      child: const AchievementsPage(),
      locale: const Locale('en'),
    );
    expect(find.byType(AchievementsPage), findsOneWidget);
    expect(find.text(l10n.userProfileAchievementsTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
    _expectNoWeb3Copy(tester, 'achievements', const Locale('en'));
  });

  testWidgets('desktop walletless security rows remain available',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      child: const DesktopSettingsScreen(),
      locale: const Locale('en'),
      desktop: true,
    );
    await tester
        .tap(find.byKey(const ValueKey('desktop_settings_sidebar_item_3')));
    await tester.pump(const Duration(milliseconds: 500));

    final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopSettingsScreen)))!;
    expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
    expect(find.byKey(const ValueKey('desktop_settings_wallet_disconnect')),
        findsNothing);
    expect(find.text(l10n.settingsSetPinTileTitle), findsOneWidget);
    expect(find.text(l10n.settingsBiometricTileTitle), findsOneWidget);
    _expectNoWeb3Copy(tester, 'desktop settings security', const Locale('en'));
  });

  testWidgets('kubus Node pairing stays without token entries or amounts',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      child: const KubusNodeScreen(),
      locale: const Locale('en'),
    );

    expect(find.byKey(const ValueKey<String>('node_home_connect_action')),
        findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('node_advanced_operator_setup')),
      findsNothing,
    );
    _expectNoWeb3Copy(tester, 'kubus Node pairing', const Locale('en'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile walletless security rows remain available',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      child: const SettingsScreen(),
      locale: const Locale('en'),
    );

    final l10n =
        AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    expect(find.text(l10n.settingsSetPinTileTitle), findsOneWidget);
    expect(find.text(l10n.settingsBiometricTileTitle), findsOneWidget);
    expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
    _expectNoWeb3Copy(tester, 'mobile settings security', const Locale('en'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign in and auth methods panel never expose wallet entry',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      child: const SignInScreen(),
      locale: const Locale('en'),
      signedIn: false,
    );
    expect(find.byType(AuthMethodsPanel), findsNothing);
    expect(_renderedCopy(tester), isNot(contains('wallet')));
    expect(tester.takeException(), isNull);

    await _pumpStoreSurface(
      tester,
      child: const AuthMethodsPanel(embedded: true),
      locale: const Locale('en'),
      signedIn: false,
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(AuthMethodsPanel)),
    )!;
    expect(find.text(l10n.authContinueWithEmail), findsOneWidget);
    expect(find.byType(GoogleSignInButton), findsOneWidget);
    expect(find.text(l10n.authUseWalletInstead), findsNothing);
    expect(_renderedCopy(tester), isNot(contains('wallet')));
    expect(tester.takeException(), isNull);
  });
}
