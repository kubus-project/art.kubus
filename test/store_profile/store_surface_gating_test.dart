import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/community/profile_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_profile_test_helpers.dart';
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
  'treasury',
  'zaklad',
  'marketplace',
  'market',
  'trg',
  'tržn',
  'key',
  'ključ',
  'tržnic',
  'walletconnect',
  'recovery phrase',
  'obnovitven',
  'seed phrase',
  'semensk',
];

class _WalletlessSecurityWallet extends WalletProvider {
  _WalletlessSecurityWallet() : super(deferInit: true);

  @override
  Future<bool> hasPin() async => true;

  @override
  Future<bool> canUseBiometrics() async => true;
}

List<SingleChildWidget> _settingsProviders({bool localSecurityReady = false}) =>
    <SingleChildWidget>[
      ChangeNotifierProvider<PlatformProvider>(
        create: (_) => PlatformProvider(),
      ),
      if (localSecurityReady)
        ChangeNotifierProvider<WalletProvider>(
          create: (_) => _WalletlessSecurityWallet(),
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
  required String surface,
  required Widget child,
  required Locale locale,
  bool signedIn = true,
  bool desktop = false,
  bool localSecurityReady = false,
  Size? viewport,
  List<SingleChildWidget> extraProviders = const [],
}) async {
  final signedInProfile = signedIn
      ? qaOwner().copyWith(
          id: '00000000-0000-4000-8000-000000000001',
          userId: '00000000-0000-4000-8000-000000000002',
          walletAddress: '',
        )
      : null;
  final previousOnError = FlutterError.onError;
  late final List<String> errors;
  try {
    errors = await pumpProductSurface(
      tester,
      child: child,
      locale: locale,
      size:
          viewport ?? (desktop ? const Size(1440, 1000) : const Size(390, 844)),
      signedInProfile: signedInProfile,
      extraProviders: [
        ..._settingsProviders(localSecurityReady: localSecurityReady),
        ...extraProviders,
      ],
      settle: const Duration(milliseconds: 100),
    );
    await tester.pump(const Duration(milliseconds: 250));
  } finally {
    FlutterError.onError = previousOnError;
  }
  expect(
    errors,
    isEmpty,
    reason: '$surface (${locale.languageCode}) rendered with framework errors.',
  );
}

void _expectNoWeb3Copy(WidgetTester tester, String surface, Locale locale) {
  final rendered = _renderedCopy(tester);
  for (final term in _forbiddenVisibleStrings) {
    // "ključ" is a key; "zaključila", "vključi" and "izključi" are plain verbs.
    final found = term == 'ključ'
        ? RegExp('(?<![a-zčšž])$term').hasMatch(rendered)
        : rendered.contains(term);
    expect(
      found,
      isFalse,
      reason: '$surface (${locale.languageCode}) displayed "$term".',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: true),
    );
  });

  storeProfileWidgetTest(
      'English and Slovenian store surfaces contain no web3 copy',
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
          surface: name,
          child: child,
          locale: locale,
          signedIn: signedIn,
          desktop: desktop,
        );
        _expectNoWeb3Copy(tester, name, locale);
        if (name == 'profile') {
          final l10n = AppLocalizations.of(
            tester.element(find.byType(ProfileScreen)),
          )!;
          expect(find.text(l10n.settingsEditProfileTileTitle), findsWidgets);
          // Bounded: the badges keep a loading square moving.
          Future<void> settle() async {
            for (var i = 0; i < 6; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          expect(find.byTooltip(l10n.commonShare), findsOneWidget);
          // The account's places stand on the page itself, below the works.
          final help = find.text(
            l10n.profileMenuHelpSupportTitle,
            skipOffstage: false,
          );
          expect(help, findsOneWidget);
          await tester.ensureVisible(help);
          await settle();
          expect(find.text(l10n.profileMenuHelpSupportTitle), findsOneWidget);
          _expectNoWeb3Copy(tester, '$name account', locale);
        }
        expect(tester.takeException(), isNull,
            reason: '$name ${locale.languageCode}');
      }
    }
  });

  storeProfileWidgetTest(
      'onboarding omits wallet steps for a new and existing session',
      (tester) async {
    for (final existingSession in <bool>[false, true]) {
      await _pumpStoreSurface(
        tester,
        surface: 'onboarding account step',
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

  storeProfileWidgetTest(
      'mixed creator and backend screens retain ordinary actions',
      (tester) async {
    final l10n = AppLocalizationsEn();

    await _pumpStoreSurface(
      tester,
      surface: 'artist Studio',
      child: const ArtistStudio(),
      locale: const Locale('en'),
      extraProviders: [qaAccountVerification(artist: true)],
    );
    expect(find.text(l10n.artistStudioNewWorkLabel), findsWidgets);
    expect(find.text(l10n.commonCollection), findsNothing);
    _expectNoWeb3Copy(tester, 'artist Studio', const Locale('en'));

    await _pumpStoreSurface(
      tester,
      surface: 'institution hub',
      child: const InstitutionHub(embedded: true),
      locale: const Locale('en'),
    );
    expect(find.byType(InstitutionHub), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusSquareTitle && widget.title == l10n.hubTitle,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    _expectNoWeb3Copy(tester, 'institution hub', const Locale('en'));

    await _pumpStoreSurface(
      tester,
      surface: 'achievements',
      child: const AchievementsPage(),
      locale: const Locale('en'),
    );
    expect(find.byType(AchievementsPage), findsOneWidget);
    // R57: the page's own word, drawn in squares and spoken as its heading.
    expect(find.bySemanticsLabel(l10n.badgesTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
    _expectNoWeb3Copy(tester, 'achievements', const Locale('en'));
  });

  storeProfileWidgetTest('desktop walletless security rows remain available',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      surface: 'desktop settings security',
      child: const DesktopSettingsScreen(),
      locale: const Locale('en'),
      desktop: true,
      localSecurityReady: true,
    );
    await tester
        .tap(find.byKey(const ValueKey('desktop_settings_sidebar_item_3')));
    await tester.pump(const Duration(milliseconds: 500));

    final settingsContext = tester.element(find.byType(DesktopSettingsScreen));
    final l10n = AppLocalizations.of(settingsContext)!;
    expect(settingsContext.read<WalletProvider>().hasWalletIdentity, isFalse);
    expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
    expect(find.byKey(const ValueKey('desktop_settings_wallet_disconnect')),
        findsNothing);
    final pinTitle = find.text(l10n.settingsSetPinTileTitle);
    final biometricTitle = find.text(l10n.settingsBiometricTileTitle);
    expect(pinTitle, findsOneWidget);
    await tester.ensureVisible(pinTitle);
    await tester.pump();
    expect(pinTitle.hitTestable(), findsOneWidget);
    expect(biometricTitle, findsOneWidget);
    await tester.ensureVisible(biometricTitle);
    await tester.pump();
    expect(biometricTitle.hitTestable(), findsOneWidget);
    _expectNoWeb3Copy(tester, 'desktop settings security', const Locale('en'));
  });

  for (final (locale, width) in [
    (const Locale('en'), 900.0),
    (const Locale('sl'), 1199.0)
  ]) {
    storeProfileWidgetTest(
        'compact walletless desktop Settings scrolls Appearance in $locale',
        (tester) async {
      await _pumpStoreSurface(
        tester,
        surface: 'compact desktop settings',
        child: const DesktopSettingsScreen(),
        locale: locale,
        localSecurityReady: true,
        viewport: Size(width, 900),
      );

      final settings = tester.element(find.byType(DesktopSettingsScreen));
      final l10n = AppLocalizations.of(settings)!;
      expect(settings.read<ProfileProvider>().isSignedIn, isTrue);
      expect(settings.read<WalletProvider>().hasWalletIdentity, isFalse);
      final settingsScroll = find.byType(SingleChildScrollView);
      expect(settingsScroll, findsOneWidget);

      if (width < 1024) {
        final appearance = find.byKey(const ValueKey('settings_row_looks'));
        await tester.ensureVisible(appearance);
        await tester.pump();
        expect(appearance.hitTestable(), findsOneWidget);
        await tester.tap(appearance);
      } else {
        final appearance =
            find.byKey(const ValueKey('settings_category_looks'));
        await tester.ensureVisible(appearance);
        await tester.pump();
        expect(appearance.hitTestable(), findsOneWidget);
        await tester.tap(appearance);
        await tester.pump(const Duration(milliseconds: 350));
        final effectsRow = find.byKey(const ValueKey('settings_row_effects'));
        await tester.ensureVisible(effectsRow);
        await tester.pump();
        await tester.tap(effectsRow);
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final effectsControl =
          find.byKey(const ValueKey('settings_switch_effects'));
      expect(effectsControl, findsOneWidget);
      final reduceEffects = find.descendant(
        of: effectsControl,
        matching: find.text(l10n.settingsReduceEffectsTitle),
      );
      await tester.ensureVisible(effectsControl);
      await tester.pump();
      expect(reduceEffects, findsOneWidget);
      expect(reduceEffects.hitTestable(), findsOneWidget);

      if (width < 1024) {
        // The page scrolls with its own head, so return to the top first.
        final back = find.byKey(const ValueKey('page_back'));
        await tester.ensureVisible(back);
        await tester.pump();
        expect(back.hitTestable(), findsOneWidget);
        await tester.tap(back);
      } else {
        final you = find.byKey(const ValueKey('settings_category_you'));
        await tester.ensureVisible(you);
        await tester.pump();
        await tester.tap(you);
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final security =
          find.byKey(const ValueKey('desktop_settings_sidebar_item_3'));
      await tester.ensureVisible(security);
      await tester.pump();
      expect(security.hitTestable(), findsOneWidget);
      await tester.tap(security);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
      final pinTitle = find.text(l10n.settingsSetPinTileTitle);
      final biometricTitle = find.text(l10n.settingsBiometricTileTitle);
      expect(pinTitle, findsOneWidget);
      await tester.ensureVisible(pinTitle);
      await tester.pump();
      expect(pinTitle.hitTestable(), findsOneWidget);
      expect(biometricTitle, findsOneWidget);
      await tester.ensureVisible(biometricTitle);
      await tester.pump();
      expect(biometricTitle.hitTestable(), findsOneWidget);
      _expectNoWeb3Copy(tester, 'compact desktop settings', locale);
      expect(tester.takeException(), isNull);
    });
  }

  storeProfileWidgetTest(
      'kubus Node pairing stays without token entries or amounts',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      surface: 'kubus Node pairing',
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

  storeProfileWidgetTest('mobile walletless security rows remain available',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      surface: 'mobile settings security',
      child: const SettingsScreen(),
      locale: const Locale('en'),
      localSecurityReady: true,
    );

    final settingsContext = tester.element(find.byType(SettingsScreen));
    expect(settingsContext.read<ProfileProvider>().isSignedIn, isTrue);
    expect(settingsContext.read<WalletProvider>().hasWalletIdentity, isFalse);
    final l10n = AppLocalizations.of(settingsContext)!;
    final scrollView = find.byType(SingleChildScrollView);
    final pinTitle = find.text(l10n.settingsSetPinTileTitle);
    expect(scrollView, findsOneWidget);
    final security = find.byKey(const ValueKey('settings_row_security'));
    await tester.ensureVisible(security);
    await tester.pump();
    expect(security.hitTestable(), findsOneWidget);
    await tester.tap(security);
    await tester.pump(const Duration(milliseconds: 350));
    expect(pinTitle, findsOneWidget);
    await tester.ensureVisible(pinTitle);
    await tester.pump();
    expect(pinTitle.hitTestable(), findsOneWidget);
    final biometricTitle = find.text(l10n.settingsBiometricTileTitle);
    expect(biometricTitle, findsOneWidget);
    await tester.ensureVisible(biometricTitle);
    await tester.pump();
    expect(find.text(l10n.settingsSetPinTileTitle), findsOneWidget);
    expect(biometricTitle, findsOneWidget);
    expect(biometricTitle.hitTestable(), findsOneWidget);
    expect(find.text(l10n.settingsWalletSectionTitle), findsNothing);
    _expectNoWeb3Copy(tester, 'mobile settings security', const Locale('en'));
    expect(tester.takeException(), isNull);
  });

  storeProfileWidgetTest(
      'sign in and auth methods panel never expose wallet entry',
      (tester) async {
    await _pumpStoreSurface(
      tester,
      surface: 'sign in',
      child: const SignInScreen(),
      locale: const Locale('en'),
      signedIn: false,
    );
    expect(find.byType(AuthMethodsPanel), findsNothing);
    expect(_renderedCopy(tester), isNot(contains('wallet')));
    expect(tester.takeException(), isNull);

    await _pumpStoreSurface(
      tester,
      surface: 'auth methods panel',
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
