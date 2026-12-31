import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/email_verification_success_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/held_session_credential_store.dart';

class _HeldProfileProvider extends ProfileProvider {
  _HeldProfileProvider(this.started, this.release);

  final Completer<void> started;
  final Completer<void> release;
  void Function()? onRead;

  @override
  Future<void> loadAuthenticatedProfile() async {
    onRead?.call();
    if (!started.isCompleted) started.complete();
    await release.future;
  }
}

/// The next account has no wallet of its own, or its server cannot say.
class _LeftWalletProvider extends WalletProvider {
  _LeftWalletProvider(SolanaWalletService service, this.accountWallet)
      : super(solanaWalletService: service, deferInit: true);

  final String? accountWallet;
  final List<String> steps = <String>[];

  @override
  Future<void> initialize() async => steps.add('device');

  @override
  Future<String?> readAccountWallet() async {
    steps.add('account');
    return accountWallet;
  }
}

Widget _buildApp({
  required GlobalKey<NavigatorState> navigatorKey,
  required ProfileProvider profileProvider,
  required WalletProvider walletProvider,
  Widget home = const EmailVerificationSuccessScreen(
    autoContinue: true,
    sessionEstablished: true,
    autoContinueDelay: Duration.zero,
  ),
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
      ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
      ChangeNotifierProvider<DeferredOnboardingProvider>(
        create: (_) => DeferredOnboardingProvider(),
      ),
    ],
    child: MaterialApp(
      navigatorKey: navigatorKey,
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(
          body: Center(child: Text('route:${settings.name}')),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'verification continuation cannot clear onboarding or route after account '
    'switch',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      AccountSessionFixture.start(accountId: 'account-a');
      addTearDown(AccountSessionFixture.end);

      late Completer<void> profileStarted;
      late Completer<void> releaseProfile;
      await tester.runAsync(() async {
        profileStarted = Completer<void>();
        releaseProfile = Completer<void>();
      });
      addTearDown(() {
        if (!releaseProfile.isCompleted) releaseProfile.complete();
      });
      final profileProvider =
          _HeldProfileProvider(profileStarted, releaseProfile);
      final walletProvider = WalletProvider(deferInit: true);
      addTearDown(profileProvider.dispose);
      addTearDown(walletProvider.dispose);
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        _buildApp(
          navigatorKey: navigatorKey,
          profileProvider: profileProvider,
          walletProvider: walletProvider,
        ),
      );
      // The zero delay is a timer: it fires once the clock moves.
      for (var i = 0; i < 20 && !profileStarted.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
      }
      expect(profileStarted.isCompleted, isTrue);

      AccountSessionFixture.start(accountId: 'account-b');
      profileProvider.setCurrentUser(
        UserProfile(
          id: 'profile-b',
          userId: 'account-b',
          walletAddress: '',
          username: 'account-b',
          displayName: 'Account B',
          bio: '',
          avatar: '',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );
      final prefs = await SharedPreferences.getInstance();
      final scopeB = OnboardingStateService.buildAuthOnboardingScopeKey(
        userId: 'account-b',
      );
      await OnboardingStateService.markAuthOnboardingPending(
        prefs: prefs,
        scopeKey: scopeB,
      );
      await OnboardingStateService.saveCapabilityScope(
        ProtectedActionRequirements.accountOnly.storageValue,
        prefs: prefs,
      );

      navigatorKey.currentState!.pushNamed('/account-b');
      await tester.pump();
      await tester.pump();
      expect(find.text('route:/account-b'), findsOneWidget);

      await tester.runAsync(() async {
        releaseProfile.complete();
      });
      await tester.pump();
      await tester.pump();

      expect(find.text('route:/account-b'), findsOneWidget);
      expect(find.text('route:/main'), findsNothing);
      expect(
        OnboardingStateService.hasPendingAuthOnboardingSync(
          prefs,
          scopeKey: scopeB,
        ),
        isTrue,
      );
      expect(
        prefs.getString(OnboardingStateService.capabilityScopeKey),
        ProtectedActionRequirements.accountOnly.storageValue,
      );
      expect(BackendApiService().authAccountKey, 'account-b');
    },
  );

  for (final (name, before, after, route) in const [
    (
      'a page whose session has ended leads to sign-in',
      'account-a',
      '',
      'route:/sign-in'
    ),
    (
      'a page opened before the stored session was read goes on with it',
      '',
      'account-a',
      'route:/main'
    ),
  ]) {
    testWidgets(name, (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      BackendApiService().resetCredentialStoreForTesting();
      void become(String account) => account.isEmpty
          ? BackendApiService().setAuthTokenForTesting(null)
          : AccountSessionFixture.start(accountId: account);
      become(before);
      addTearDown(AccountSessionFixture.end);
      late Completer<void> open;
      await tester.runAsync(() async => open = Completer<void>()..complete());
      final profileProvider = _HeldProfileProvider(open, open);
      final walletProvider = WalletProvider(deferInit: true);
      addTearDown(profileProvider.dispose);
      addTearDown(walletProvider.dispose);
      await tester.pumpWidget(_buildApp(
        navigatorKey: GlobalKey<NavigatorState>(),
        profileProvider: profileProvider,
        walletProvider: walletProvider,
        home: const EmailVerificationSuccessScreen(),
      ));
      await tester.pump();
      become(after);

      await tester.tap(find.byType(KubusButton));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(route), findsOneWidget);
    });
  }

  for (final (name, accountWallet) in const [
    ('an account without a wallet', ''),
    ('an account whose wallet is not known', null),
  ]) {
    testWidgets('"Continue as" leaves the earlier wallet out of use: $name',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final api = BackendApiService()..resetCredentialStoreForTesting();
      AccountSessionFixture.start(accountId: 'account-a');
      addTearDown(AccountSessionFixture.end);
      late _LeftWalletProvider walletProvider;
      late Completer<void> open;
      await tester.runAsync(() async {
        open = Completer<void>()..complete();
        final service = SolanaWalletService();
        final derived =
            await service.derivePreferredKeyPair(service.generateMnemonic());
        service.setActiveKeyPair(derived.hdKeyPair);
        walletProvider = _LeftWalletProvider(service, accountWallet)
          ..setCurrentWalletAddressForTesting(derived.address);
      });
      final earlier = walletProvider.currentWalletAddress;
      expect(walletProvider.canTransact, isTrue);
      final usableAtProfileRead = <bool>[];
      final profileProvider = _HeldProfileProvider(open, open)
        ..onRead = () {
          walletProvider.steps.add('profile');
          usableAtProfileRead.add(walletProvider.canTransact);
        };
      addTearDown(profileProvider.dispose);
      addTearDown(walletProvider.dispose);
      await tester.pumpWidget(_buildApp(
        navigatorKey: GlobalKey<NavigatorState>(),
        profileProvider: profileProvider,
        walletProvider: walletProvider,
        home: EmailVerificationSuccessScreen(
          email: 'b@example.test',
          otherAccount: true,
          verificationResponse: <String, dynamic>{
            'data': <String, dynamic>{
              'token': AccountSessionFixture.jwt(
                  accountId: 'account-b', email: 'b@example.test'),
              'user': <String, dynamic>{
                'id': 'account-b',
                'email': 'b@example.test',
              },
            },
          },
        ),
      ));
      await tester.pump();

      await tester.tap(find.text('Continue as b@example.test'));
      for (var i = 0;
          i < 40 && find.text('route:/main').evaluate().isEmpty;
          i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('route:/main'), findsOneWidget);
      expect(api.authAccountKey, 'account-b');
      expect(walletProvider.canTransact, isFalse);
      expect(walletProvider.steps, ['profile', 'device', 'account']);
      expect(usableAtProfileRead, [false]);
      expect(walletProvider.currentWalletAddress,
          accountWallet == null ? earlier : isNull);
    });
  }

  testWidgets('a session that names nobody is not swapped for the next one',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final api = BackendApiService()..resetCredentialStoreForTesting();
    api.setAuthTokenForTesting('opaque-a');
    addTearDown(AccountSessionFixture.end);
    late Completer<void> started;
    await tester.runAsync(() async => started = Completer<void>());
    final profileProvider = _HeldProfileProvider(started, started);
    final walletProvider = WalletProvider(deferInit: true);
    addTearDown(profileProvider.dispose);
    addTearDown(walletProvider.dispose);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_buildApp(
      navigatorKey: navigatorKey,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
      home: const EmailVerificationSuccessScreen(),
    ));
    await tester.pump();
    api.setAuthTokenForTesting('opaque-b');

    await tester.tap(find.byType(KubusButton));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(started.isCompleted, isFalse,
        reason: 'the profile of the next session is never read here');
    expect(api.getAuthToken(), 'opaque-b');
  });

  testWidgets('the page waits for a sign-in that is still being stored',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final api = BackendApiService();
    AccountSessionFixture.start(accountId: 'account-a');
    addTearDown(AccountSessionFixture.end);
    addTearDown(api.resetCredentialStoreForTesting);
    final profileProvider = ProfileProvider();
    final walletProvider = WalletProvider(deferInit: true);
    addTearDown(profileProvider.dispose);
    addTearDown(walletProvider.dispose);
    await tester.pumpWidget(_buildApp(
      navigatorKey: GlobalKey<NavigatorState>(),
      profileProvider: profileProvider,
      walletProvider: walletProvider,
      home: const EmailVerificationSuccessScreen(),
    ));
    await tester.pump();

    late HeldSessionCredentialStore store;
    late Future<void> stored;
    await tester.runAsync(() async {
      store = HeldSessionCredentialStore(
          AccountSessionFixture.jwt(accountId: 'account-b'));
      api.resetCredentialStoreForTesting(store: store);
      stored = api
          .setAuthToken(store.heldAccess)
          .then<void>((_) {}, onError: (Object _) {});
      await store.entered.future;
    });
    expect(api.hasPendingAccountSwitch, isTrue);

    await tester.tap(find.byType(KubusButton));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text('route:/main'), findsNothing);

    await tester.runAsync(() async {
      store.release.complete();
      await stored;
    });
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('route:/main'), findsOneWidget);
  });
}
