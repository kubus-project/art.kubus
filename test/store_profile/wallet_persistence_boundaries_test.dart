import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_wallet_link_service.dart';
import 'package:art_kubus/services/settings_service.dart';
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
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_profile_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const walletAddress = 'PreviousBuildWallet11111111111111111111111111';
  const queueKey = 'public_action_outbox_v1_$walletAddress';
  const cachedMnemonicKey = 'cached_mnemonic';
  const cachedMnemonicTimestampKey = 'cached_mnemonic_ts';
  const cachedMnemonic = 'fake-store-wallet-credential-preserve-me';
  const cachedMnemonicTimestamp = '1760000000000';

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
}
