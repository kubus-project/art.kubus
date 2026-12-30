import 'dart:convert';

import 'package:art_kubus/main.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/security_setup_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_wallet_link_service.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/services/security/pin_management.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/services/stored_wallet_address.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/services/wallet_session_sync_dependencies.dart';
import 'package:art_kubus/services/wallet_session_sync_service.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/widgets/community/community_posting_wallet.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/forced_sign_out_fixture.dart';
import '../support/public_entity_outcome_fakes.dart';
import 'store_profile_test_helpers.dart';

class _WalletBearingProfileApi extends WalletProfileApi {
  _WalletBearingProfileApi(String walletAddress)
      : super(<String, dynamic>{
          'id': 'store-sign-in-account',
          'userId': 'store-sign-in-account',
          'walletAddress': walletAddress,
          'displayName': 'Store sign-in',
        });
}

class _PinReadCountingWallet extends WalletProvider {
  _PinReadCountingWallet() : super(deferInit: true);

  int hasPinCalls = 0;

  @override
  Future<bool> hasPin() {
    hasPinCalls += 1;
    return super.hasPin();
  }
}

class _ObservedRoutes extends NavigatorObserver {
  final List<String?> pushed = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route.settings.name);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const walletAddress = 'PreviousBuildWallet11111111111111111111111111';
  const queueKey = 'public_action_outbox_v1_$walletAddress';
  const cachedMnemonicKey = 'cached_mnemonic';
  const cachedMnemonicTimestampKey = 'cached_mnemonic_ts';
  const cachedMnemonic = 'fake-store-wallet-credential-preserve-me';
  const cachedMnemonicTimestamp = '1760000000000';
  const linkWalletMadeFor = '$walletAddress|previous-build-account';

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      cachedMnemonicKey: cachedMnemonic,
      cachedMnemonicTimestampKey: cachedMnemonicTimestamp,
    });
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': walletAddress,
      'walletAddress': walletAddress,
      'wallet': walletAddress,
      'has_wallet': true,
      'auth_last_sign_in_method_v1': 'wallet',
      'user_persona_$walletAddress': 'creator',
      'user_persona_onboarded_v1_$walletAddress': true,
      'wallet_mnemonic_backup_required_v1_$walletAddress': true,
      'wallet_mnemonic_backed_up_v1_$walletAddress': true,
      'notification_preference_enabled_$walletAddress': false,
      'networkSelection': 'Mainnet',
      'selected_network': 'testnet',
      'autoBackup': true,
      'useRealBlockchain': true,
      'unrelated-preference': true,
      '${PreferenceKeys.pendingAuthOnboarding}:wallet:$walletAddress': true,
      'onboarding_capability_scope_v1': 'wallet',
      OnboardingStateService.onboardingAccountLinkInProgressKey: true,
      OnboardingStateService.onboardingAccountLinkUserIdKey:
          'previous-build-account',
      OnboardingStateService.onboardingAccountLinkStartedAtKey:
          DateTime.now().millisecondsSinceEpoch,
      PreferenceKeys.linkWalletMadeForV1: linkWalletMadeFor,
      'promotion_pending_kub8_payment_v1':
          '{"requestId":"previous-build-request","signature":"previous-build-signature"}',
      queueKey: <String>['{"signature":"previous-build-signature"}'],
    });
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setPreferredWalletAddress(null, persist: false);
  });

  storeProfileTest('startup and settings ignore saved wallet networks',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final wallet = WalletProvider();
    addTearDown(wallet.dispose);
    await wallet.initialize();

    expect(wallet.currentWalletAddress, isNull);
    final settings = await SettingsService.loadSettings();
    expect(settings.autoBackup, isFalse);
    expect(prefs.getString('networkSelection'), isEmpty);
    expect(prefs.getString('selected_network'), isNull);
    expect(AppConfig.allowsDestination('wallet'), isFalse);

    final config = ConfigProvider();
    addTearDown(config.dispose);
    await config.initialize();
    expect(config.useRealBlockchain, isFalse);
    await config.setUseRealBlockchain(false);
    await config.setUseRealBlockchain(true);
    expect(config.useRealBlockchain, isFalse);

    await SettingsService.saveSettings(settings);

    expect(prefs.getString('networkSelection'), isEmpty);
    expect(prefs.getString('selected_network'), isNull);
    expect(prefs.getBool('autoBackup'), isTrue);
    expect(prefs.getBool('useRealBlockchain'), isTrue);
    expect(prefs.getStringList(queueKey), <String>[
      '{"signature":"previous-build-signature"}',
    ]);
  });

  storeProfileTest('store sign-in sync does not bind or persist a wallet',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final wallet = WalletProvider(deferInit: true);
    final profile = ProfileProvider();
    final chat = ChatProvider();
    addTearDown(wallet.dispose);
    addTearDown(profile.dispose);
    addTearDown(chat.dispose);

    await const WalletSessionSyncService().bindAuthenticatedWallet(
      providers: WalletSessionSyncProvidersPayload(
        walletProvider: wallet,
        profileProvider: profile,
        chatProvider: chat,
      ),
      walletAddress: 'SignInWallet111111111111111111111111111111',
      userId: 'previous-build-account',
      loadProfile: false,
      syncBackend: false,
    );
    await Future<void>.delayed(Duration.zero);

    expect(BackendApiService().preferredWalletForTesting, isNull);
    expect(wallet.currentWalletAddress, isNull);
    expect(prefs.getString('wallet_address'), walletAddress);
    expect(prefs.getString('walletAddress'), walletAddress);
    expect(prefs.getString('wallet'), walletAddress);
    expect(prefs.getBool('has_wallet'), isTrue);
    expect(
        prefs.getString(PreferenceKeys.linkWalletMadeForV1), linkWalletMadeFor);
    expect(prefs.getString('user_id'), isNull);
    expect(
      prefs.getBool(
        '${PreferenceKeys.pendingAuthOnboarding}:wallet:$walletAddress',
      ),
      isTrue,
    );
    expect(
      prefs.getString(OnboardingStateService.capabilityScopeKey),
      'wallet',
    );
    expect(prefs.getStringList(queueKey), <String>[
      '{"signature":"previous-build-signature"}',
    ]);
  });

  storeProfileTest(
      'store sign-out and account change do not read wallet storage', () async {
    final prefs = await SharedPreferences.getInstance();
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);

    await SettingsService.logout(
      walletProvider: wallet,
      backendApi: BackendApiService(),
    );
    await wallet.clearAccountSessionKeepWallet();
    await wallet.disconnectWallet(preserveAuthenticatedWallet: false);

    expect(prefs.getString('wallet_address'), walletAddress);
    expect(prefs.getString('walletAddress'), walletAddress);
    expect(prefs.getString('wallet'), walletAddress);
    expect(prefs.getBool('has_wallet'), isTrue);
    expect(
      prefs.getBool('wallet_mnemonic_backup_required_v1_$walletAddress'),
      isTrue,
    );
    expect(
      prefs.getBool('wallet_mnemonic_backed_up_v1_$walletAddress'),
      isTrue,
    );
    expect(prefs.getString('user_persona_$walletAddress'), 'creator');
    expect(
      prefs.getBool('user_persona_onboarded_v1_$walletAddress'),
      isTrue,
    );
    expect(
      prefs.getBool('notification_preference_enabled_$walletAddress'),
      isFalse,
    );
    final secureStorage = FlutterSecureStorage();
    expect(await secureStorage.read(key: cachedMnemonicKey), cachedMnemonic);
    expect(
      await secureStorage.read(key: cachedMnemonicTimestampKey),
      cachedMnemonicTimestamp,
    );
    expect(prefs.getStringList(queueKey), <String>[
      '{"signature":"previous-build-signature"}',
    ]);
  });

  storeProfileTest('preferred-wallet calls are ignored by the store profile',
      () async {
    final prefs = await SharedPreferences.getInstance();
    BackendApiService().setPreferredWalletAddress(walletAddress);
    await Future<void>.delayed(Duration.zero);

    expect(BackendApiService().preferredWalletForTesting, isNull);
    expect(prefs.getString('wallet_address'), walletAddress);
    expect(prefs.getStringList(queueKey), <String>[
      '{"signature":"previous-build-signature"}',
    ]);
  });

  storeProfileTest('store likes ignore a wallet address from prior storage',
      () async {
    final prefs = await SharedPreferences.getInstance();

    expect(
      CommunityService.walletScopedLikesIdentifierForTesting(prefs),
      'guest',
    );
  });

  storeProfileTest('store consumers do not resolve prior wallet preferences',
      () async {
    final prefs = await SharedPreferences.getInstance();
    expect(ChatProvider.storedWalletFromPrefs(prefs), isEmpty);
    expect(
      await StoredWalletAddress.forProfileStartup(
        walletAddress,
        prefs: prefs,
      ),
      isNull,
    );
    expect(await readCommunityPostingWallet(), isNull);
    expect(await UserService.activeWalletAddressFromPrefsForTesting(), isEmpty);

    final notifications = NotificationProvider();
    addTearDown(notifications.dispose);
    expect(await notifications.resolveWalletForTesting(null), isNull);

    final securityGate = SecurityGateProvider();
    addTearDown(securityGate.dispose);
    expect(await securityGate.resolveWalletAddressForTesting(), isNull);

    expect(
        ProfileProvider.walletAddressFromStartupPrefsForTesting(prefs), isNull);
    expect(
      ChatProvider.walletFromProfilePayload(<String, dynamic>{
        'walletAddress': walletAddress,
      }),
      isEmpty,
    );
  });

  storeProfileTest('store startup ignores persisted wallet-link journeys',
      () async {
    final prefs = await SharedPreferences.getInstance();

    expect(
      OnboardingStateService.hasAnyPendingAuthOnboardingSync(prefs),
      isFalse,
    );
    expect(
      OnboardingStateService.hasActiveAccountLinkGuardSync(prefs),
      isFalse,
    );
    expect(OnboardingStateService.capabilityScopeSync(prefs), isNull);
    expect(
      OnboardingStateService.buildAuthOnboardingScopeKey(
        walletAddress: walletAddress,
        userId: 'current-account',
      ),
      'user:current-account',
    );

    await OnboardingStateService.markAuthOnboardingPending(
      prefs: prefs,
      scopeKey: 'wallet:$walletAddress',
    );
    await OnboardingStateService.markAccountLinkStarted(
      prefs: prefs,
      userId: 'current-account',
    );
    await OnboardingStateService.clearAccountLinkGuard(prefs: prefs);
    await OnboardingStateService.clearPendingAuthOnboarding(prefs: prefs);
    await OnboardingStateService.reset(prefs: prefs);
    expect(
      prefs.getBool(
        '${PreferenceKeys.pendingAuthOnboarding}:wallet:$walletAddress',
      ),
      isTrue,
    );
    expect(
      prefs.getString(OnboardingStateService.onboardingAccountLinkUserIdKey),
      'previous-build-account',
    );
    expect(
      prefs.getString(OnboardingStateService.capabilityScopeKey),
      'wallet',
    );
  });

  storeProfileTest('store does not restore or delete a pending KUB8 payment',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = PromotionProvider();
    addTearDown(provider.dispose);

    expect(await provider.restorePendingKub8Payment(), isNull);
    expect(provider.pendingKub8RequestId, isNull);
    expect(provider.pendingKub8Signature, isNull);
    expect(
      prefs.getString('promotion_pending_kub8_payment_v1'),
      '{"requestId":"previous-build-request","signature":"previous-build-signature"}',
    );
  });

  storeProfileTest('store account-wallet link service refuses direct calls',
      () async {
    final service = AccountWalletLinkService();

    await expectLater(
      service.linkWalletToCurrentAccount(
        walletAddress: walletAddress,
        expectedUserId: '',
        originalAuthToken: '',
      ),
      throwsA(
        isA<AccountWalletLinkStateException>().having(
          (error) => error.message,
          'message',
          'Wallet linking is unavailable in this build.',
        ),
      ),
    );
  });

  storeProfileTest('store profile preferences ignore prior wallet-keyed state',
      () async {
    final profile = ProfileProvider();
    addTearDown(profile.dispose);

    final preferences = await profile.cachedPreferencesForTesting();
    expect(preferences.persona, isNull);
    expect(preferences.notificationPreferences.enabled, isTrue);
  });

  storeProfileTest('store auth ignores persisted wallet session claims',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final payload = base64Url
        .encode(utf8.encode(
          '{"walletAddress":"$walletAddress","authProvider":"wallet"}',
        ))
        .replaceAll('=', '');
    final token = 'header.$payload.signature';
    final api = BackendApiService();
    api.setAuthTokenForTesting(token);

    expect(api.getCurrentAuthWalletAddress(), isNull);
    expect(api.authWalletAddress, isEmpty);
    expect(api.currentSignInMethod, AuthSignInMethod.unknown);
    expect(
      api.inferSignInMethodFromClaims(<String, dynamic>{
        'authProvider': 'wallet',
      }),
      AuthSignInMethod.unknown,
    );
    expect(await api.getLastSignInMethod(), AuthSignInMethod.unknown);
    await api.setLastSignInMethod(AuthSignInMethod.wallet);
    expect(prefs.getString('auth_last_sign_in_method_v1'), 'wallet');
    api.setAuthTokenForTesting(null);
  });

  for (final phrase in [true, false]) {
    storeProfileTest(
        'signing out ${phrase ? 'keeps lock security with a retained phrase' : 'clears lock security without a phrase'}',
        () async {
      if (!phrase) FlutterSecureStorage.setMockInitialValues({});
      final wallet = WalletProvider(deferInit: true);
      addTearDown(wallet.dispose);
      await wallet.setPin('1111');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('requirePin', true);
      await prefs.setBool('biometricAuth', true);
      await prefs.setBool('useBiometricsOnUnlock', true);
      await prefs.setInt('lock_timeout_seconds', 300);

      await SettingsService.logout(
        walletProvider: wallet,
        backendApi: BackendApiService(),
      );

      expect(await wallet.hasPinOrThrow(), isFalse);
      expect(prefs.getBool('requirePin'), isNull);
      expect(prefs.getBool('biometricAuth'), isNull);
      expect(prefs.getBool('useBiometricsOnUnlock'), isNull);
      expect(prefs.getInt('lock_timeout_seconds'), isNull);
      expect(
        prefs.getBool(WalletProvider.localSecurityPurgeOwedKey),
        phrase ? true : null,
      );
      const secure = FlutterSecureStorage();
      expect(await secure.read(key: cachedMnemonicKey),
          phrase ? cachedMnemonic : isNull);

      final gate = SecurityGateProvider();
      addTearDown(gate.dispose);
      final management = PinManagement(wallet: wallet, gate: gate);
      if (phrase) {
        final blocked = await management.setOrReplacePin('2222', '2222');
        expect(
          blocked.outcome,
          PinManagementOutcome.localSecurityCleanupPending,
        );
        expect(await wallet.matchesStoredPin('1111'), isTrue);
        expect(await secure.read(key: cachedMnemonicKey), cachedMnemonic);
      } else {
        final replaced = await management.setOrReplacePin('2222', '2222');
        expect(replaced.isSuccess, isTrue);
        expect(await wallet.matchesStoredPin('2222'), isTrue);
      }
    });
  }

  storeProfileTest('store reset preserves wallet-owned preferences and outbox',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );
    final secureStorage = FlutterSecureStorage();
    expect(await secureStorage.read(key: cachedMnemonicKey), cachedMnemonic);
    expect(
      await secureStorage.read(key: cachedMnemonicTimestampKey),
      cachedMnemonicTimestamp,
    );

    expect(prefs.getString('wallet_address'), walletAddress);
    expect(prefs.getString('walletAddress'), walletAddress);
    expect(prefs.getString('wallet'), walletAddress);
    expect(prefs.getBool('has_wallet'), isTrue);
    expect(
      prefs.getString(PreferenceKeys.linkWalletMadeForV1),
      linkWalletMadeFor,
    );
    final settings = await SettingsService.loadSettings();
    expect(settings.autoBackup, isFalse);
    expect(prefs.getString('networkSelection'), isEmpty);
    expect(prefs.getString('selected_network'), isNull);
    expect(prefs.getBool('autoBackup'), isTrue);
    expect(prefs.getBool('useRealBlockchain'), isTrue);
    expect(
      prefs.getBool('wallet_mnemonic_backup_required_v1_$walletAddress'),
      isTrue,
    );
    expect(
      prefs.getBool('wallet_mnemonic_backed_up_v1_$walletAddress'),
      isTrue,
    );
    expect(prefs.getString('user_persona_$walletAddress'), 'creator');
    expect(
      prefs.getBool('user_persona_onboarded_v1_$walletAddress'),
      isTrue,
    );
    expect(
      prefs.getBool('notification_preference_enabled_$walletAddress'),
      isFalse,
    );
    expect(
      prefs.getString('promotion_pending_kub8_payment_v1'),
      '{"requestId":"previous-build-request","signature":"previous-build-signature"}',
    );
    expect(prefs.getStringList(queueKey), <String>[
      '{"signature":"previous-build-signature"}',
    ]);
    expect(await wallet.clearCachedMnemonic(), isFalse);
    expect(await secureStorage.read(key: cachedMnemonicKey), cachedMnemonic);
    expect(
      await secureStorage.read(key: cachedMnemonicTimestampKey),
      cachedMnemonicTimestamp,
    );
    expect(prefs.getBool('unrelated-preference'), isNull);
  });

  storeProfileTest('store reset preserves owed local PIN cleanup', () async {
    final prefs = await SharedPreferences.getInstance();
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);
    await wallet.markLocalSecurityPurgeOwed();
    await prefs.setBool('requirePin', true);

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );

    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(prefs.getBool('requirePin'), isNull);
    expect(await wallet.hasPinOrThrow(), isFalse);
  });

  storeProfileWidgetTest(
      'mobile sign-in with a wallet response skips retained PIN setup',
      (tester) async {
    const accountId = 'store-sign-in-account';
    const walletAddress = 'PreviousBuildWallet11111111111111111111111111';
    const email = 'store-sign-in@example.invalid';
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      cachedMnemonicKey: cachedMnemonic,
      cachedMnemonicTimestampKey: cachedMnemonicTimestamp,
    });
    final oldPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(AccountSessionFixture.end);

    final wallet = _PinReadCountingWallet();
    final profile = ProfileProvider(
      apiService: _WalletBearingProfileApi(walletAddress),
    );
    final securityGate = SecurityGateProvider();
    final routes = _ObservedRoutes();
    final navigator = GlobalKey<NavigatorState>();
    addTearDown(wallet.dispose);
    addTearDown(profile.dispose);
    addTearDown(securityGate.dispose);

    final prefs = (await tester.runAsync(() async {
      await wallet.setPin('1111');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('requirePin', true);
      await prefs.setBool('biometricAuth', true);
      await prefs.setBool('useBiometricsOnUnlock', true);
      await SettingsService.logout(
        walletProvider: wallet,
        backendApi: BackendApiService(),
        endBrowserSession: false,
      );
      return prefs;
    }))!;
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(await tester.runAsync(() => wallet.hasPinOrThrow()), isFalse);
    wallet.hasPinCalls = 0;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ChangeNotifierProvider<SecurityGateProvider>.value(
            value: securityGate,
          ),
          ChangeNotifierProvider(
            create: (_) => SavedItemsProvider(
              repository: NoopSavedItemsRepository(),
            ),
          ),
          ChangeNotifierProvider(create: (_) => CacheProvider()),
          ChangeNotifierProvider(create: (_) => ChatProvider()),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: <NavigatorObserver>[routes],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(),
          onGenerateRoute: ArtKubus.buildRouteForTesting,
        ),
      ),
    );
    navigator.currentState!.pushNamed<void>('/sign-in');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    AccountSessionFixture.start(accountId: accountId, email: email);
    final dynamic signInState = tester.state(find.byType(SignInScreen));
    await signInState.debugTriggerAuthSuccess(<String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'user': <String, dynamic>{
          'id': accountId,
          'email': email,
          'walletAddress': walletAddress,
        },
      },
    });
    for (var frame = 0;
        frame < 80 && !routes.pushed.contains('/main');
        frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(routes.pushed, contains('/main'));
    // The loading page may still be fading out under the app, but nothing
    // waits on it any more.
    expect(
      find
          .byType(PostAuthLoadingScreen)
          .evaluate()
          .any((page) => ModalRoute.of(page)?.isCurrent == true),
      isFalse,
    );
    expect(find.byType(SecuritySetupScreen), findsNothing);
    expect(wallet.hasPinCalls, 0,
        reason: 'store sign-in must not inspect or use the retained PIN');
    expect(
      await tester.runAsync(() => wallet.matchesStoredPin('1111')),
      isTrue,
    );
    const secure = FlutterSecureStorage();
    expect(
      await tester.runAsync(() => secure.read(key: cachedMnemonicKey)),
      cachedMnemonic,
    );
    expect(
      await tester.runAsync(() => secure.read(key: cachedMnemonicTimestampKey)),
      cachedMnemonicTimestamp,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = oldPlatform;
  });

  storeProfileTest('store reset forgets the iOS keychain device id', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final service = DeviceIdentityService.instance;
    final before = (await service.current())!.id;
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );

    expect(
      await FlutterSecureStorage().read(key: DeviceIdentityService.storageKey),
      isNull,
      reason: 'the store early return currently leaves this keychain id behind',
    );
    expect((await service.current())!.id, isNot(before));
  });
}
