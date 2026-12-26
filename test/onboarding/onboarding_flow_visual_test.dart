import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/introduction_page_fixtures.dart';

/// Visual and behavior checks for the existing wallet step inside the drawn
/// introduction frame. Page-specific drawings have their own focused suites.
Widget _buildTestApp({
  required Widget child,
  Size size = const Size(390, 844),
  bool disableAnimations = false,
  ProfileProvider? profileProvider,
  WalletProvider? walletProvider,
  SecurityGateProvider? securityGateProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      ChangeNotifierProvider<ProfileProvider>.value(
        value: profileProvider ?? ProfileProvider(),
      ),
      if (walletProvider == null)
        ChangeNotifierProvider<WalletProvider>(
          create: (_) => WalletProvider(deferInit: true),
        )
      else
        ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
      if (securityGateProvider != null)
        ChangeNotifierProvider<SecurityGateProvider>.value(
          value: securityGateProvider,
        ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          disableAnimations: disableAnimations,
        ),
        child: child,
      ),
    ),
  );
}

class _DialogWalletProvider extends WalletProvider {
  _DialogWalletProvider() : super(deferInit: true);

  @override
  Future<String?> readCachedMnemonic() async => null;

  @override
  Future<bool> hasPinOrThrow() async => false;

  @override
  Future<bool> canUseBiometrics() async => false;
}

Future<void> _pumpOnboardingReady(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 120));
    if (find.byType(InlineLoading).evaluate().isEmpty) return;
  }
}

ProfileProvider _signedInAccountWithoutWallet() {
  AccountSessionFixture.start(accountId: 'visual-account');
  return ProfileProvider()
    ..setCurrentUser(UserProfile(
      id: 'profile_visual',
      userId: 'visual-account',
      walletAddress: '',
      username: 'visual_user',
      displayName: 'Visual User',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026, 6, 1),
      updatedAt: DateTime(2026, 6, 1),
    ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() {
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.setHttpClient(createPlatformHttpClient());
  });

  final web3 = AppConfig.allowsDestination(AppDestination.wallet);

  group('wallet step', () {
    testWidgets('recovery phrase dialog uses the flat family form',
        (tester) async {
      const walletAddress = '4Nd1m5sP3v1bE7c9Q2w6z8YkLmNoPrStUvWxYzABcDeF';
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      for (final size in <Size>[
        const Size(390, 1200),
        const Size(1440, 1200)
      ]) {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'wallet_address': walletAddress,
          '${PreferenceKeys.walletMnemonicBackupRequiredV1Prefix}:$walletAddress':
              true,
        });
        final profileProvider = _signedInAccountWithoutWallet();
        final walletProvider = _DialogWalletProvider();
        final gate = SecurityGateProvider(promptCooldown: Duration.zero);
        gate.bindDependencies(
          profileProvider: profileProvider,
          walletProvider: walletProvider,
          notificationProvider: NotificationProvider(),
        );

        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          _buildTestApp(
            child: OnboardingFlowScreen(
              forceDesktop: size.width >= 1024,
              initialStepId: 'walletBackupIntro',
            ),
            size: size,
            profileProvider: profileProvider,
            walletProvider: walletProvider,
            securityGateProvider: gate,
          ),
        );
        // Saved preferences are read outside the fake clock.
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 150)));
          await _pumpOnboardingReady(tester);
        }

        final l10n = AppLocalizations.of(
          tester.element(find.byType(OnboardingFlowScreen)),
        )!;
        await tester.tap(find.text(l10n.introWalletBackupShow));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(KubusAlertDialog), findsOneWidget);
        expect(find.text(l10n.mnemonicRevealTitle), findsOneWidget);
        expect(find.byType(LiquidGlassCard), findsNothing);
        expect(find.byType(LiquidGlassPanel), findsNothing);
        expect(tester.takeException(), isNull);
      }
    }, skip: !web3);

    testWidgets(
        'wallet step leads with one primary decision and progressive disclosure',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(initialStepId: 'walletConnect'),
          size: const Size(390, 1200),
          profileProvider: _signedInAccountWithoutWallet(),
        ),
      );
      await _pumpOnboardingReady(tester);

      // One primary CTA; alternatives stay folded away.
      expect(find.text('Create wallet'), findsOneWidget);
      expect(find.text('I already have a wallet'), findsOneWidget);
      expect(find.text('Import wallet'), findsNothing);
      expect(find.text('Connect wallet'), findsNothing);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(OnboardingFlowScreen)),
      )!;
      final walletTitle = tester.widget<Text>(find.text(l10n.walletSetupTitle));
      final walletSubtitle =
          tester.widget<Text>(find.text(l10n.walletSetupSubtitle));
      expect(walletTitle.style?.color, KubusFamilyColors.light.ink);
      expect(walletSubtitle.style?.color, KubusFamilyColors.light.ink);

      await tester.tap(find.text('I already have a wallet'));
      // First pump starts the AnimatedSize reveal, second completes it.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Import wallet'), findsOneWidget);
      expect(
        find.byKey(const Key('onboarding_wallet_recovery_phrase')),
        findsOneWidget,
      );
      expect(find.byType(LiquidGlassCard), findsNothing);
      expect(find.byType(LiquidGlassPanel), findsNothing);
      // This native test build has no Reown project ID, so the unavailable
      // external-wallet action must stay hidden after disclosure.
      expect(find.text('Connect wallet'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('wallet step does not overflow on small mobile heights',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(initialStepId: 'walletConnect'),
          size: const Size(360, 640),
          profileProvider: _signedInAccountWithoutWallet(),
        ),
      );
      await _pumpOnboardingReady(tester);

      expect(find.text('Create wallet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('wallet page uses its painted title without a legacy rail',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(
            forceDesktop: true,
            initialStepId: 'walletConnect',
          ),
          size: const Size(1440, 900),
          profileProvider: _signedInAccountWithoutWallet(),
        ),
      );
      await _pumpOnboardingReady(tester);

      expect(findIntroductionTitle('Wallet'), findsOneWidget);
      expect(
        find.byKey(const Key('onboarding_desktop_step_rail')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }, skip: web3 ? false : 'The store build has no wallet step.');

  if (!web3) {
    for (final desktop in [false, true]) {
      testWidgets(
          'the store build has no wallet step, ${desktop ? 'desktop' : 'phone'}',
          (tester) async {
        final size = desktop ? const Size(1400, 900) : const Size(390, 1200);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() async => tester.binding.setSurfaceSize(null));

        // Even asked for by name, as an old deep link would.
        await tester.pumpWidget(
          _buildTestApp(
            child: OnboardingFlowScreen(
              forceDesktop: desktop,
              initialStepId: 'walletConnect',
            ),
            size: size,
            profileProvider: _signedInAccountWithoutWallet(),
          ),
        );
        await _pumpOnboardingReady(tester);

        expect(find.text('Create wallet'), findsNothing);
        expect(find.text('I already have a wallet'), findsNothing);
        expect(find.textContaining('allet'), findsNothing);
        if (desktop) {
          expect(
            find.byKey(const Key('onboarding_desktop_step_rail')),
            findsNothing,
          );
          expect(findIntroductionTitle('Wallet'), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
