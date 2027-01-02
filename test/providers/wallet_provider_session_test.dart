import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const MethodChannel _secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

class _KnownWalletlessProvider extends WalletProvider {
  _KnownWalletlessProvider(SolanaWalletService service)
      : super(solanaWalletService: service, deferInit: true);

  @override
  Future<String?> readAccountWallet() async => '';
}

String _buildWalletToken(String walletAddress) {
  return _buildAuthToken(<String, Object?>{'walletAddress': walletAddress});
}

String _buildAuthToken(Map<String, Object?> claims) {
  final header = base64Url
      .encode(utf8.encode(jsonEncode(<String, String>{'alg': 'none'})));
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode(claims),
    ),
  );
  return '$header.$payload.signature';
}

EncryptedWalletBackupDefinition _backupDefinition(String walletAddress) {
  return EncryptedWalletBackupDefinition(
    walletAddress: walletAddress,
    version: 1,
    kdfName: 'pbkdf2',
    kdfParams: const <String, dynamic>{'iterations': 1},
    salt: 'salt',
    wrappedDekNonce: 'wrappedDekNonce',
    wrappedDekCiphertext: 'wrappedDekCiphertext',
    mnemonicNonce: 'mnemonicNonce',
    mnemonicCiphertext: 'mnemonicCiphertext',
    passkeys: const <WalletBackupPasskeyDefinition>[
      WalletBackupPasskeyDefinition(
        credentialId: 'credential',
        transports: <String>['internal'],
        nickname: 'This device',
      ),
    ],
  );
}

Future<
    ({
      String walletAddress,
      String mnemonic,
      DerivedKeyPairResult derived,
      SolanaWalletService solanaWalletService,
      WalletProvider walletProvider,
      Web3Provider web3Provider,
    })> _createBoundWalletProviders({
  bool withSigner = true,
  bool persistWalletIdentity = true,
  WalletProvider Function(SolanaWalletService service)? walletProviderFactory,
}) async {
  final solanaWalletService = SolanaWalletService();
  final mnemonic = solanaWalletService.generateMnemonic();
  final derived = await solanaWalletService.derivePreferredKeyPair(mnemonic);

  if (withSigner) {
    solanaWalletService.setActiveKeyPair(derived.hdKeyPair);
  }

  if (persistWalletIdentity) {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wallet_address', derived.address);
    await prefs.setString('walletAddress', derived.address);
    await prefs.setString('wallet', derived.address);
    await prefs.setBool('has_wallet', true);
  }

  final walletProvider = walletProviderFactory?.call(solanaWalletService) ??
      WalletProvider(
        solanaWalletService: solanaWalletService,
        deferInit: true,
      );
  walletProvider.setCurrentWalletAddressForTesting(derived.address);

  final web3Provider = Web3Provider(solanaWalletService: solanaWalletService)
    ..bindWalletProvider(walletProvider);

  return (
    walletAddress: derived.address,
    mnemonic: mnemonic,
    derived: derived,
    solanaWalletService: solanaWalletService,
    walletProvider: walletProvider,
    web3Provider: web3Provider,
  );
}

class _PendingEncryptedBackupProvider extends WalletProvider {
  _PendingEncryptedBackupProvider({
    required SolanaWalletService solanaWalletService,
    required this.mnemonicAnswer,
    required this.verificationStarted,
  }) : super(solanaWalletService: solanaWalletService, deferInit: true);

  final Completer<String?> mnemonicAnswer;
  final Completer<void> verificationStarted;

  @override
  Future<String?> verifyEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    bool emitSecurityEvent = true,
  }) {
    verificationStarted.complete();
    return mnemonicAnswer.future;
  }
}

class _ManagedReconnectTestProvider extends WalletProvider {
  _ManagedReconnectTestProvider() : super(deferInit: true);

  final List<Completer<bool>> eligibilityAnswers = <Completer<bool>>[];
  final Completer<void> firstMnemonicRead = Completer<void>();
  final Completer<String?> heldMnemonic = Completer<String?>();
  int mnemonicReads = 0;

  @override
  Future<bool> isManagedReconnectEligible() {
    final answer = Completer<bool>();
    eligibilityAnswers.add(answer);
    return answer.future;
  }

  @override
  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) async {}

  @override
  Future<String?> readCachedMnemonic() {
    mnemonicReads++;
    if (mnemonicReads == 1) {
      firstMnemonicRead.complete();
      return heldMnemonic.future;
    }
    return Future<String?>.value(null);
  }
}

class _HeldMnemonicWriteStorage {
  final Map<String, String> values = <String, String>{};
  final Completer<void> writeStarted = Completer<void>();
  final Completer<void> releaseWrite = Completer<void>();
  final Completer<void> heldWriteCompleted = Completer<void>();
  final Completer<void> cachedMnemonicReadStarted = Completer<void>();
  bool _heldCachedMnemonicWrite = false;

  _HeldMnemonicWriteStorage({this.holdMnemonicWrite = true});

  final bool holdMnemonicWrite;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, (call) async {
      final args = (call.arguments as Map?) ?? const <Object?, Object?>{};
      final key = args['key'] as String?;
      switch (call.method) {
        case 'read':
          if (key == 'cached_mnemonic' &&
              !cachedMnemonicReadStarted.isCompleted) {
            cachedMnemonicReadStarted.complete();
          }
          return values[key];
        case 'write':
          var held = false;
          if (holdMnemonicWrite &&
              key == 'cached_mnemonic' &&
              !_heldCachedMnemonicWrite) {
            _heldCachedMnemonicWrite = true;
            held = true;
            if (!writeStarted.isCompleted) writeStarted.complete();
            await releaseWrite.future;
          }
          values[key!] = args['value'] as String;
          if (held) heldWriteCompleted.complete();
          return null;
        case 'delete':
          values.remove(key);
          return null;
      }
      return null;
    });
  }

  void uninstall() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, null);
  }
}

Future<void> _expectStaleMnemonicWriteIsCleared({
  required Future<void> Function(BackendApiService api) endSession,
}) async {
  final api = BackendApiService();
  api.refreshAuthSessionForTesting('account-a');
  final walletService = SolanaWalletService();
  final mnemonic = walletService.generateMnemonic();
  final derived = await walletService.derivePreferredKeyPair(mnemonic);

  final storage = _HeldMnemonicWriteStorage()..install();
  addTearDown(storage.uninstall);
  final provider = WalletProvider(
    solanaWalletService: walletService,
    deferInit: true,
  )..setCurrentWalletAddressForTesting('next-account-wallet');
  addTearDown(provider.dispose);
  await provider.setMnemonicBackupRequired(
    required: true,
    walletAddress: derived.address,
  );

  final import = provider.importWalletFromMnemonic(
    mnemonic,
    preDerived: derived,
    markBackedUp: true,
    syncBackend: false,
    expectedAuthEpoch: api.authSessionEpoch,
  );
  await storage.writeStarted.future;
  final ending = endSession(api);
  storage.releaseWrite.complete();

  await expectLater(import, throwsA(isA<StateError>()));
  await ending;

  expect(storage.values, isEmpty);
  expect(
    await provider.isMnemonicBackupRequired(walletAddress: derived.address),
    isTrue,
  );

  final startupProvider = WalletProvider(
    solanaWalletService: SolanaWalletService(),
    deferInit: true,
  );
  addTearDown(startupProvider.dispose);
  await startupProvider.loadCachedWalletForTesting();
  expect(startupProvider.hasSigner, isFalse);
  expect(await startupProvider.readCachedMnemonic(), isNull);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setPreferredWalletAddress(null);
    WalletProvider.resetMnemonicCacheIntentForTesting();
  });

  test('canonical authority state starts with no wallet', () {
    final walletProvider = WalletProvider(deferInit: true);

    expect(walletProvider.authority.state, WalletAuthorityState.noWallet);
    expect(walletProvider.authority.hasWalletIdentity, isFalse);
    expect(walletProvider.authority.canTransact, isFalse);
  });

  test('restoring a known walletless account retires the prior wallet',
      () async {
    final api = BackendApiService();
    final providers = await _createBoundWalletProviders(
      walletProviderFactory: (service) => _KnownWalletlessProvider(service),
    );
    addTearDown(providers.walletProvider.dispose);
    final storage = _HeldMnemonicWriteStorage(holdMnemonicWrite: false)
      ..values['cached_mnemonic'] = providers.mnemonic
      ..install();
    addTearDown(storage.uninstall);
    api.setAuthTokenForTesting(_buildAuthToken(<String, Object?>{
      'id': 'account-a',
      'email': 'a@example.test',
      'walletAddress': providers.walletAddress,
    }));
    api.setPreferredWalletAddress(providers.walletAddress, persist: false);

    api.setAuthTokenForTesting(_buildAuthToken(<String, Object?>{
      'id': 'account-b',
      'email': 'b@example.test',
    }));
    final restored =
        await providers.walletProvider.restoreAccountShellFromBackend(
      loadWalletData: false,
    );

    expect(restored, isTrue);
    expect(providers.walletProvider.currentWalletAddress, isNull);
    expect(providers.walletProvider.hasSigner, isFalse);
    expect(providers.walletProvider.authority.canTransact, isFalse);
    expect(api.preferredWalletAddress, isNull);
    expect(
      await providers.walletProvider.readCachedMnemonic(),
      providers.mnemonic,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('wallet_address'), isNull);
    expect(prefs.getString('walletAddress'), isNull);
    expect(prefs.getString('wallet'), isNull);
    expect(prefs.getBool('has_wallet'), isNull);
  });

  test('a server-ended account keeps wallet material but blocks signing',
      () async {
    final api = BackendApiService();
    final providers = await _createBoundWalletProviders();
    addTearDown(providers.walletProvider.dispose);
    api.setAuthTokenForTesting(_buildAuthToken(<String, Object?>{
      'id': 'account-a',
      'email': 'a@example.test',
      'walletAddress': providers.walletAddress,
    }));

    await providers.walletProvider.clearAccountSessionKeepWallet();

    expect(
      providers.walletProvider.currentWalletAddress,
      providers.walletAddress,
    );
    expect(providers.walletProvider.hasSigner, isTrue);
    expect(providers.walletProvider.authority.canTransact, isFalse);
  });

  test('another account taking over stops the wallet left on the device',
      () async {
    final api = BackendApiService();
    addTearDown(AccountIdentity.resetForTesting);
    api.setAuthTokenForTesting(
      _buildAuthToken(<String, Object?>{'id': 'account-a'}),
    );
    final providers = await _createBoundWalletProviders();
    final wallet = providers.walletProvider;
    addTearDown(wallet.dispose);
    expect(wallet.canTransact, isTrue);

    api.setAuthTokenForTesting(null);
    api.setAuthTokenForTesting(
      _buildAuthToken(<String, Object?>{'id': 'account-a'}),
    );
    expect(wallet.canTransact, isTrue, reason: 'the same account came back');

    api.setAuthTokenForTesting(
      _buildAuthToken(<String, Object?>{'id': 'account-b'}),
    );
    expect(wallet.canTransact, isFalse);
    expect(wallet.currentWalletAddress, providers.walletAddress);
  });

  test('a session signed by the loaded wallet keeps it working', () async {
    final api = BackendApiService();
    addTearDown(AccountIdentity.resetForTesting);
    api.setAuthTokenForTesting(
      _buildAuthToken(<String, Object?>{'id': 'account-a'}),
    );
    final providers = await _createBoundWalletProviders();
    addTearDown(providers.walletProvider.dispose);

    api.setAuthTokenForTesting(_buildAuthToken(<String, Object?>{
      'id': 'account-b',
      'walletAddress': providers.walletAddress,
    }));
    expect(providers.walletProvider.canTransact, isTrue);
  });

  test('an unresolved account wallet keeps identity but cannot sign', () async {
    final api = BackendApiService();
    final providers = await _createBoundWalletProviders();
    addTearDown(providers.walletProvider.dispose);
    api.setAuthTokenForTesting(_buildAuthToken(<String, Object?>{
      'id': 'account-a',
      'email': 'a@example.test',
      'walletAddress': providers.walletAddress,
    }));

    api.setAuthTokenForTesting(
      _buildAuthToken(<String, Object?>{'id': 'account-b'}),
    );
    await providers.walletProvider.applyAuthenticatedWalletResolution(
      walletKnown: false,
      accountKey: 'account-b',
    );

    expect(
      providers.walletProvider.currentWalletAddress,
      providers.walletAddress,
    );
    expect(providers.walletProvider.hasSigner, isTrue);
    expect(providers.walletProvider.authority.canTransact, isFalse);
  });

  test('a pending wallet created for this account survives walletless restore',
      () async {
    final api = BackendApiService();
    final providers = await _createBoundWalletProviders();
    addTearDown(providers.walletProvider.dispose);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      PreferenceKeys.linkWalletMadeForV1,
      '${providers.walletAddress}|account-b',
    );
    api.setAuthTokenForTesting(_buildAuthToken(<String, Object?>{
      'id': 'account-b',
      'email': 'b@example.test',
    }));

    await providers.walletProvider.applyAuthenticatedWalletResolution(
      walletKnown: true,
      walletAddress: null,
      accountKey: 'account-b',
    );

    expect(
      providers.walletProvider.currentWalletAddress,
      providers.walletAddress,
    );
    expect(providers.walletProvider.canTransact, isTrue);
    expect(prefs.getString(PreferenceKeys.linkWalletMadeForV1),
        '${providers.walletAddress}|account-b');
  });

  test('an active account wallet link is not interrupted by walletless restore',
      () async {
    final api = BackendApiService();
    final providers = await _createBoundWalletProviders();
    addTearDown(providers.walletProvider.dispose);
    api.setAuthTokenForTesting(_buildAuthToken(<String, Object?>{
      'id': 'account-b',
      'email': 'b@example.test',
    }));
    final link = providers.walletProvider.beginAccountWalletLink();

    await providers.walletProvider.applyAuthenticatedWalletResolution(
      walletKnown: true,
      walletAddress: null,
      accountKey: 'account-b',
    );

    expect(providers.walletProvider.isAccountWalletLinkAttemptCurrent(link),
        isTrue);
    expect(
      providers.walletProvider.currentWalletAddress,
      providers.walletAddress,
    );
    expect(providers.walletProvider.canTransact, isTrue);
  });

  test('password recovery cannot import after its auth session ends', () async {
    final api = BackendApiService();
    final walletService = SolanaWalletService();
    final mnemonic = walletService.generateMnemonic();
    final targetWallet =
        (await walletService.derivePreferredKeyPair(mnemonic)).address;
    const nextWallet = 'next-account-wallet';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wallet_address', nextWallet);
    await prefs.setString('walletAddress', nextWallet);
    await prefs.setString('wallet', nextWallet);
    await prefs.setBool('has_wallet', true);

    api.refreshAuthSessionForTesting('session-account-a');
    final expectedAuthEpoch = api.authSessionEpoch;
    final mnemonicAnswer = Completer<String?>();
    final verificationStarted = Completer<void>();
    final provider = _PendingEncryptedBackupProvider(
      solanaWalletService: walletService,
      mnemonicAnswer: mnemonicAnswer,
      verificationStarted: verificationStarted,
    )..setCurrentWalletAddressForTesting(nextWallet);
    addTearDown(provider.dispose);

    final restore = provider.restoreSignerFromEncryptedWalletBackup(
      recoveryPassword: 'fake recovery password',
      walletAddress: targetWallet,
      expectedAuthEpoch: expectedAuthEpoch,
    );
    await verificationStarted.future;
    api.refreshAuthSessionForTesting('session-account-b');
    mnemonicAnswer.complete(mnemonic);

    await expectLater(restore, throwsA(isA<StateError>()));
    expect(provider.currentWalletAddress, nextWallet);
    expect(provider.hasSigner, isFalse);
    expect(prefs.getString('wallet_address'), nextWallet);
    expect(prefs.getString('walletAddress'), nextWallet);
    expect(prefs.getString('wallet'), nextWallet);
  });

  test('stale mnemonic cache write is cleared after an account switch',
      () async {
    await _expectStaleMnemonicWriteIsCleared(
      endSession: (api) async {
        api.refreshAuthSessionForTesting('account-b');
      },
    );
  });

  test('stale mnemonic cache write is cleared after sign out', () async {
    await _expectStaleMnemonicWriteIsCleared(
      endSession: (api) => api.clearAuth(),
    );
  });

  test('a session with no wallet leaves the wallet authority at no wallet', () {
    BackendApiService().setAuthTokenForTesting(
      _buildAuthToken(<String, Object?>{'email': 'artist@example.com'}),
    );
    final walletProvider = WalletProvider(deferInit: true);

    // Whether the account is signed in is the profile provider's answer; the
    // wallet authority describes the wallet only.
    expect(walletProvider.authority.state, WalletAuthorityState.noWallet);
    expect(walletProvider.authority.hasWalletIdentity, isFalse);
    expect(walletProvider.authority.canTransact, isFalse);
  });

  test('canonical authority state exposes read-only wallet identity', () async {
    final walletProvider = WalletProvider(deferInit: true);

    await walletProvider.setReadOnlyWalletIdentity(
      'readonly-wallet-123',
      loadData: false,
      syncBackend: false,
    );

    expect(walletProvider.authority.state, WalletAuthorityState.walletReadOnly);
    expect(walletProvider.authority.hasWalletIdentity, isTrue);
    expect(walletProvider.authority.hasLocalSigner, isFalse);
    expect(walletProvider.authority.hasExternalSigner, isFalse);
    expect(walletProvider.authority.canTransact, isFalse);
  });

  test('canonical authority state exposes local signer readiness', () async {
    final providers = await _createBoundWalletProviders();

    expect(
      providers.walletProvider.authority.state,
      WalletAuthorityState.localSignerReady,
    );
    expect(
      providers.walletProvider.authority.signerSource,
      WalletSignerSource.local,
    );
    expect(providers.walletProvider.authority.canTransact, isTrue);
  });

  test('canonical authority state exposes external wallet readiness', () async {
    final signer = ExternalWalletSignerService.instance;
    signer.setBrowserWalletSessionForTesting(
      address: 'external-wallet-123',
      walletName: 'Phantom',
    );
    addTearDown(signer.resetBrowserWalletService);
    final walletProvider = WalletProvider(deferInit: true);

    await walletProvider.bindExternalSigner(
      address: 'external-wallet-123',
      walletName: 'Phantom',
      allowReplacingWalletIdentity: true,
    );

    expect(
      walletProvider.authority.state,
      WalletAuthorityState.externalWalletReady,
    );
    expect(walletProvider.authority.signerSource, WalletSignerSource.external);
    expect(walletProvider.authority.externalWalletName, 'Phantom');
    expect(walletProvider.authority.canTransact, isTrue);

    await walletProvider.clearExternalSigner();
    expect(walletProvider.authority.canTransact, isFalse);
  });

  test('external signer binding is refused without a live wallet session',
      () async {
    final walletProvider = WalletProvider(deferInit: true);

    await expectLater(
      walletProvider.bindExternalSigner(
        address: 'external-wallet-123',
        walletName: 'Phantom',
        allowReplacingWalletIdentity: true,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'External wallet signer is not connected.',
        ),
      ),
    );
    expect(walletProvider.externalSignerAddress, isNull);
    expect(walletProvider.externalWalletConnected, isFalse);
    expect(walletProvider.authority.canTransact, isFalse);
  });

  test('external signer binding rejects address mismatches', () async {
    final signer = ExternalWalletSignerService.instance;
    signer.setBrowserWalletSessionForTesting(
      address: 'other-wallet',
      walletName: 'Phantom',
    );
    addTearDown(signer.resetBrowserWalletService);
    final walletProvider = WalletProvider(deferInit: true);
    await walletProvider.setReadOnlyWalletIdentity(
      'account-wallet',
      loadData: false,
      syncBackend: false,
    );

    await expectLater(
      walletProvider.bindExternalSigner(
        address: 'other-wallet',
        walletName: 'Phantom',
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'External wallet must match the account wallet.',
        ),
      ),
    );
  });

  test('canonical authority state exposes encrypted backup restore path',
      () async {
    final walletProvider = WalletProvider(deferInit: true);
    await walletProvider.setReadOnlyWalletIdentity(
      'backup-wallet',
      loadData: false,
      syncBackend: false,
    );
    walletProvider.setEncryptedWalletBackupDefinitionForTesting(
      _backupDefinition('backup-wallet'),
    );

    expect(
      walletProvider.authority.state,
      WalletAuthorityState.encryptedBackupAvailableSignerMissing,
    );
    expect(walletProvider.authority.canRestoreFromEncryptedBackup, isTrue);
    expect(walletProvider.authority.hasPasskeyProtection, isTrue);
    expect(walletProvider.authority.canTransact, isFalse);
  });

  test('canonical authority state exposes recovery needed', () async {
    final walletProvider = WalletProvider(deferInit: true);
    await walletProvider.setReadOnlyWalletIdentity(
      'missing-backup-wallet',
      loadData: false,
      syncBackend: false,
    );
    walletProvider.setEncryptedWalletBackupStatusKnownForTesting(true);

    expect(walletProvider.authority.state, WalletAuthorityState.recoveryNeeded);
    expect(walletProvider.authority.recoveryNeeded, isTrue);
    expect(walletProvider.authority.canRestoreFromEncryptedBackup, isFalse);
  });

  test('backend account restoration with wallet claim never restores signer',
      () async {
    BackendApiService()
        .setAuthTokenForTesting(_buildWalletToken('claimed-wallet'));
    final walletProvider = WalletProvider(deferInit: true);

    final restored = await walletProvider.restoreAccountShellFromBackend(
      loadWalletData: false,
    );

    expect(restored, isTrue);
    expect(walletProvider.currentWalletAddress, 'claimed-wallet');
    expect(walletProvider.authority.state, WalletAuthorityState.walletReadOnly);
    expect(walletProvider.authority.hasLocalSigner, isFalse);
    expect(walletProvider.authority.hasExternalSigner, isFalse);
    expect(walletProvider.authority.canTransact, isFalse);
  });

  test('disconnect preserves authenticated wallet identity as read-only',
      () async {
    final providers = await _createBoundWalletProviders();
    final walletProvider = providers.walletProvider;
    BackendApiService()
        .setAuthTokenForTesting(_buildWalletToken(providers.walletAddress));

    expect(walletProvider.hasWalletIdentity, isTrue);
    expect(walletProvider.canTransact, isTrue);

    await walletProvider.disconnectWallet();

    expect(walletProvider.hasWalletIdentity, isTrue);
    expect(walletProvider.currentWalletAddress, providers.walletAddress);
    expect(walletProvider.canTransact, isFalse);
    expect(walletProvider.isReadOnlySession, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('walletAddress'), providers.walletAddress);
  });

  test('disconnect clears a local-only wallet session by default', () async {
    final providers = await _createBoundWalletProviders();
    final walletProvider = providers.walletProvider;

    await walletProvider.disconnectWallet();

    expect(walletProvider.hasWalletIdentity, isFalse);
    expect(walletProvider.currentWalletAddress, isNull);
    expect(walletProvider.canTransact, isFalse);
    expect(walletProvider.isReadOnlySession, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('walletAddress'), isNull);
    expect(prefs.getString('wallet_address'), isNull);
    expect(prefs.getString('wallet'), isNull);
  });

  test(
      'disconnect with preserveAuthenticatedWallet false clears the wallet session',
      () async {
    final providers = await _createBoundWalletProviders();
    final walletProvider = providers.walletProvider;

    await walletProvider.disconnectWallet(preserveAuthenticatedWallet: false);

    expect(walletProvider.hasWalletIdentity, isFalse);
    expect(walletProvider.currentWalletAddress, isNull);
    expect(walletProvider.canTransact, isFalse);
    expect(walletProvider.isReadOnlySession, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('walletAddress'), isNull);
    expect(prefs.getString('wallet_address'), isNull);
    expect(prefs.getString('wallet'), isNull);
  });

  test('logout disconnect clears restored account shell authority', () async {
    BackendApiService()
        .setAuthTokenForTesting(_buildWalletToken('claimed-wallet'));
    final walletProvider = WalletProvider(deferInit: true);

    await walletProvider.restoreAccountShellFromBackend(
      loadWalletData: false,
    );
    expect(walletProvider.currentWalletAddress, 'claimed-wallet');

    BackendApiService().setAuthTokenForTesting(null);
    await walletProvider.disconnectWallet(preserveAuthenticatedWallet: false);

    expect(walletProvider.currentWalletAddress, isNull);
    expect(walletProvider.authority.state, WalletAuthorityState.noWallet);
  });

  test('web3 facade mirrors wallet read-only state and network updates',
      () async {
    final providers = await _createBoundWalletProviders(withSigner: false);
    final walletProvider = providers.walletProvider;
    final web3Provider = providers.web3Provider;

    expect(web3Provider.hasWalletIdentity, isTrue);
    expect(web3Provider.walletAddress, providers.walletAddress);
    expect(web3Provider.isReadOnlySession, isTrue);
    expect(web3Provider.isConnected, isFalse);

    providers.solanaWalletService.setActiveKeyPair(providers.derived.hdKeyPair);
    walletProvider.setCurrentWalletAddressForTesting(providers.walletAddress);

    expect(web3Provider.isConnected, isTrue);
    expect(web3Provider.canTransact, isTrue);

    providers.solanaWalletService.switchNetwork('mainnet');
    expect(walletProvider.currentSolanaNetwork.toLowerCase(), 'devnet');
    expect(web3Provider.currentNetwork.toLowerCase(), 'devnet');
  });

  test('web3 signing actions require canonical transaction capability',
      () async {
    final walletProvider = WalletProvider(deferInit: true);
    await walletProvider.setReadOnlyWalletIdentity(
      'readonly-wallet-123',
      loadData: false,
      syncBackend: false,
    );
    final web3Provider = Web3Provider()..bindWalletProvider(walletProvider);

    expect(walletProvider.authority.canTransact, isFalse);
    expect(web3Provider.canTransact, isFalse);
    await expectLater(
      walletProvider.swapTokens(
        fromToken: 'native',
        toToken: 'kub8',
        fromAmount: 0.1,
        toAmount: 1,
      ),
      throwsA(predicate<Object>((error) =>
          error.toString().contains('Connect wallet before swapping'))),
    );
  });

  test('read-only wallet sessions can still require mnemonic backup', () async {
    final storage = _HeldMnemonicWriteStorage(holdMnemonicWrite: false)
      ..install();
    addTearDown(storage.uninstall);
    final providers = await _createBoundWalletProviders(withSigner: false);
    final walletProvider = providers.walletProvider;

    expect(walletProvider.isReadOnlySession, isTrue);

    await walletProvider.setMnemonicBackupRequired(
      required: true,
      walletAddress: providers.walletAddress,
    );

    final required = await walletProvider.isMnemonicBackupRequired(
      walletAddress: providers.walletAddress,
    );
    expect(required, isTrue);

    // Words that are not on this device cannot be called written down.
    await expectLater(
      walletProvider.markMnemonicBackedUp(
        walletAddress: providers.walletAddress,
      ),
      throwsA(isA<WalletRecoveryPhraseStorageException>()),
    );
    expect(
      await walletProvider.isMnemonicBackupRequired(
        walletAddress: providers.walletAddress,
      ),
      isTrue,
    );

    await walletProvider.cacheMnemonicForTesting(providers.mnemonic);
    await walletProvider.markMnemonicBackedUp(
      walletAddress: providers.walletAddress,
    );

    final requiredAfterBackup = await walletProvider.isMnemonicBackupRequired(
      walletAddress: providers.walletAddress,
    );
    expect(requiredAfterBackup, isFalse);
  });

  test('switching to a different wallet address clears the stale signer',
      () async {
    final providers = await _createBoundWalletProviders();
    final walletProvider = providers.walletProvider;

    expect(walletProvider.canTransact, isTrue);

    await walletProvider.setReadOnlyWalletIdentity(
      'readonly-wallet-123',
      loadData: true,
      syncBackend: true,
    );

    expect(walletProvider.currentWalletAddress, 'readonly-wallet-123');
    expect(walletProvider.hasSigner, isFalse);
    expect(walletProvider.canTransact, isFalse);
    expect(walletProvider.isReadOnlySession, isTrue);
  });

  _registerReview9Tests();
  _registerR24ReconnectTests();
}

void _registerR24ReconnectTests() {
  test('managed reconnect shares only the same owner wallet and refresh',
      () async {
    AccountIdentity.setAccountKey('account-a');
    addTearDown(() => AccountIdentity.resetForTesting(startupDone: true));
    final scope = AccountCacheScope.capture();
    final provider = _ManagedReconnectTestProvider()
      ..setCurrentWalletAddressForTesting('wallet-a');
    addTearDown(provider.dispose);

    final first = provider.recoverManagedWalletSession(
      walletAddress: 'wallet-a',
      refreshBackendSession: false,
      accountScope: scope,
    );
    await Future<void>.delayed(Duration.zero);
    expect(provider.eligibilityAnswers, hasLength(1));

    final same = provider.recoverManagedWalletSession(
      walletAddress: 'wallet-a',
      refreshBackendSession: false,
      accountScope: scope,
    );
    final otherWallet = provider.recoverManagedWalletSession(
      walletAddress: 'wallet-b',
      refreshBackendSession: false,
      accountScope: scope,
    );
    final otherRefresh = provider.recoverManagedWalletSession(
      walletAddress: 'wallet-a',
      refreshBackendSession: true,
      accountScope: scope,
    );
    await Future<void>.delayed(Duration.zero);

    expect(provider.eligibilityAnswers, hasLength(3));
    for (final answer in provider.eligibilityAnswers) {
      answer.complete(false);
    }
    expect(await first, ManagedWalletReconnectOutcome.manualConnectRequired);
    expect(await same, ManagedWalletReconnectOutcome.manualConnectRequired);
    expect(
      await otherWallet,
      ManagedWalletReconnectOutcome.manualConnectRequired,
    );
    expect(
      await otherRefresh,
      ManagedWalletReconnectOutcome.manualConnectRequired,
    );
  });

  test('a late reconnect cannot publish into the next account', () async {
    AccountIdentity.setAccountKey('account-a');
    addTearDown(() => AccountIdentity.resetForTesting(startupDone: true));
    final provider = _ManagedReconnectTestProvider()
      ..setCurrentWalletAddressForTesting('wallet-a');
    addTearDown(provider.dispose);

    final oldAttempt = provider.recoverManagedWalletSession(
      walletAddress: 'wallet-a',
      refreshBackendSession: false,
      accountScope: AccountCacheScope.capture(),
    );
    await Future<void>.delayed(Duration.zero);
    expect(provider.eligibilityAnswers, hasLength(1));
    provider.eligibilityAnswers.first.complete(true);
    await provider.firstMnemonicRead.future;

    AccountIdentity.setAccountKey('account-b');
    final newAttempt = provider.recoverManagedWalletSession(
      walletAddress: 'wallet-a',
      refreshBackendSession: false,
      accountScope: AccountCacheScope.capture(),
    );
    await Future<void>.delayed(Duration.zero);
    expect(provider.eligibilityAnswers, hasLength(2));
    provider.eligibilityAnswers[1].complete(true);
    expect(
      await newAttempt,
      ManagedWalletReconnectOutcome.manualConnectRequired,
    );

    var notifications = 0;
    provider.addListener(() => notifications++);
    provider.heldMnemonic.completeError(StateError('old attempt failed'));
    expect(await oldAttempt, ManagedWalletReconnectOutcome.failed);
    expect(provider.lastError, isNull);
    expect(provider.sessionPhase, WalletSessionPhase.ready);
    expect(notifications, 0);
  });
}

void _registerReview9Tests() {
  test('cancelled phrase import restores signer, address, balance and cache',
      () async {
    final walletService = SolanaWalletService();
    final originalMnemonic = walletService.generateMnemonic();
    final original =
        await walletService.derivePreferredKeyPair(originalMnemonic);
    final importedMnemonic = walletService.generateMnemonic();
    final imported =
        await walletService.derivePreferredKeyPair(importedMnemonic);
    walletService.setActiveKeyPair(original.hdKeyPair);
    BackendApiService().setPreferredWalletAddress(
      original.address,
      persist: false,
    );

    final storage = _HeldMnemonicWriteStorage()..install();
    addTearDown(storage.uninstall);
    final provider = WalletProvider(
      solanaWalletService: walletService,
      deferInit: true,
    )
      ..setCurrentWalletAddressForTesting(original.address)
      ..setWalletForTesting(
        Wallet(
          id: 'original-wallet',
          address: original.address,
          name: 'Original wallet',
          network: 'devnet',
          totalValue: 23.5,
        ),
      );
    addTearDown(provider.dispose);

    var accountHeld = true;
    final import = provider.importWalletFromMnemonic(
      importedMnemonic,
      preDerived: imported,
      markBackedUp: false,
      syncBackend: false,
      sessionStillValid: () => accountHeld,
    );
    await storage.writeStarted.future;
    accountHeld = false;
    storage.releaseWrite.complete();

    await expectLater(import, throwsA(isA<StateError>()));
    expect(provider.currentWalletAddress, original.address);
    expect(BackendApiService().preferredWalletForTesting, original.address);
    expect(walletService.activePublicKey, original.address);
    expect(provider.hasSigner, isTrue);
    expect(provider.totalBalance, 23.5);
    expect(storage.values, isEmpty);
  });

  test('cancelled phrase import restores a previously empty API preference',
      () async {
    final walletService = SolanaWalletService();
    final importedMnemonic = walletService.generateMnemonic();
    final imported =
        await walletService.derivePreferredKeyPair(importedMnemonic);
    final storage = _HeldMnemonicWriteStorage()..install();
    addTearDown(storage.uninstall);
    final provider = WalletProvider(
      solanaWalletService: walletService,
      deferInit: true,
    );
    addTearDown(provider.dispose);

    BackendApiService().setPreferredWalletAddress(null, persist: false);
    var accountHeld = true;
    final import = provider.importWalletFromMnemonic(
      importedMnemonic,
      preDerived: imported,
      markBackedUp: false,
      syncBackend: false,
      sessionStillValid: () => accountHeld,
    );
    await storage.writeStarted.future;
    accountHeld = false;
    storage.releaseWrite.complete();

    await expectLater(import, throwsA(isA<StateError>()));

    expect(provider.currentWalletAddress, isNull);
    expect(BackendApiService().preferredWalletForTesting, isNull);
  });

  test('cancelled import leaves a newer wallet untouched', () async {
    final walletService = SolanaWalletService();
    final importedMnemonic = walletService.generateMnemonic();
    final imported =
        await walletService.derivePreferredKeyPair(importedMnemonic);
    final newerMnemonic = walletService.generateMnemonic();
    final newer = await walletService.derivePreferredKeyPair(newerMnemonic);

    final storage = _HeldMnemonicWriteStorage()..install();
    addTearDown(storage.uninstall);
    final provider = WalletProvider(
      solanaWalletService: walletService,
      deferInit: true,
    );
    addTearDown(provider.dispose);

    var accountHeld = true;
    final import = provider.importWalletFromMnemonic(
      importedMnemonic,
      preDerived: imported,
      markBackedUp: false,
      syncBackend: false,
      sessionStillValid: () => accountHeld,
    );
    await storage.writeStarted.future;
    walletService.setActiveKeyPair(newer.hdKeyPair);
    provider.setCurrentWalletAddressForTesting(newer.address);
    accountHeld = false;
    storage.releaseWrite.complete();

    await expectLater(import, throwsA(isA<StateError>()));
    expect(provider.currentWalletAddress, newer.address);
    expect(walletService.activePublicKey, newer.address);
    expect(provider.hasSigner, isTrue);
  });

  test('cancelled import preserves mixed wallet keys from an account switch',
      () async {
    final walletService = SolanaWalletService();
    final originalMnemonic = walletService.generateMnemonic();
    final original =
        await walletService.derivePreferredKeyPair(originalMnemonic);
    final importedMnemonic = walletService.generateMnemonic();
    final imported =
        await walletService.derivePreferredKeyPair(importedMnemonic);
    final newerMnemonic = walletService.generateMnemonic();
    final newer = await walletService.derivePreferredKeyPair(newerMnemonic);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wallet_address', original.address);
    await prefs.setString('walletAddress', original.address);
    await prefs.setString('wallet', original.address);
    await prefs.setBool('has_wallet', false);

    final storage = _HeldMnemonicWriteStorage(holdMnemonicWrite: false)
      ..install();
    addTearDown(storage.uninstall);
    final provider = WalletProvider(
      solanaWalletService: walletService,
      deferInit: true,
    )..setCurrentWalletAddressForTesting(original.address);
    addTearDown(provider.dispose);

    var accountHeld = true;
    final newerAccountWrites = <Future<bool>>[];
    bool sessionStillValid() {
      if (accountHeld &&
          prefs.getString('wallet_address') == imported.address) {
        accountHeld = false;
        newerAccountWrites.add(
          prefs.setString('walletAddress', newer.address),
        );
        newerAccountWrites.add(prefs.setBool('has_wallet', true));
      }
      return accountHeld;
    }

    final import = provider.importWalletFromMnemonic(
      importedMnemonic,
      preDerived: imported,
      markBackedUp: false,
      syncBackend: false,
      sessionStillValid: sessionStillValid,
    );
    await expectLater(import, throwsA(isA<StateError>()));
    await Future.wait(newerAccountWrites);

    expect(prefs.getString('wallet_address'), original.address);
    expect(prefs.getString('walletAddress'), newer.address);
    expect(prefs.getString('wallet'), original.address);
    expect(prefs.getBool('has_wallet'), isTrue);
  });

  test(
      'an older held write cannot restore a cancelled import over the earlier phrase',
      () async {
    await _expectCancelledImportAfterLateWrite(hasEarlierPhrase: true);
  });

  test(
      'an older held write keeps an import out while a removal is owed, and restores nothing',
      () async {
    await _expectCancelledImportAfterLateWrite(hasEarlierPhrase: false);
  });

  test('startup reads the cache after a queued write', () async {
    final walletService = SolanaWalletService();
    final oldMnemonic = walletService.generateMnemonic();
    final oldWallet = await walletService.derivePreferredKeyPair(oldMnemonic);
    final newMnemonic = walletService.generateMnemonic();
    final newWallet = await walletService.derivePreferredKeyPair(newMnemonic);

    final storage = _HeldMnemonicWriteStorage()..install();
    addTearDown(storage.uninstall);
    storage.values['cached_mnemonic'] = oldMnemonic;
    storage.values['cached_mnemonic_ts'] =
        DateTime.now().millisecondsSinceEpoch.toString();
    final provider = WalletProvider(
      solanaWalletService: walletService,
      deferInit: true,
    );
    addTearDown(provider.dispose);

    final queueEntered = Completer<void>();
    final releaseQueue = Completer<void>();
    final blocker =
        WalletProvider.runMnemonicStorageMutationForTesting(() async {
      queueEntered.complete();
      await releaseQueue.future;
    });
    await queueEntered.future;
    final write = provider.cacheMnemonicForTesting(newMnemonic);
    final startup = provider.loadCachedWalletForTesting();
    await Future<void>.delayed(Duration.zero);
    final readStartedBeforeWrite =
        storage.cachedMnemonicReadStarted.isCompleted;

    releaseQueue.complete();
    await storage.writeStarted.future;
    storage.releaseWrite.complete();
    await Future.wait<void>(<Future<void>>[blocker, write, startup]);

    expect(readStartedBeforeWrite, isFalse);
    expect(provider.currentWalletAddress, newWallet.address);
    expect(provider.currentWalletAddress, isNot(oldWallet.address));
  });

  test('startup cached-wallet load completes with an empty storage queue',
      () async {
    final walletService = SolanaWalletService();
    final mnemonic = walletService.generateMnemonic();
    final expectedWallet = await walletService.derivePreferredKeyPair(mnemonic);
    final storage = _HeldMnemonicWriteStorage(holdMnemonicWrite: false)
      ..install();
    addTearDown(storage.uninstall);
    storage.values['cached_mnemonic'] = mnemonic;
    storage.values['cached_mnemonic_ts'] =
        DateTime.now().millisecondsSinceEpoch.toString();
    final provider = WalletProvider(
      solanaWalletService: walletService,
      deferInit: true,
    );
    addTearDown(provider.dispose);

    await provider.loadCachedWalletForTesting().timeout(
          const Duration(seconds: 2),
        );

    expect(provider.currentWalletAddress, expectedWallet.address);
    expect(storage.cachedMnemonicReadStarted.isCompleted, isTrue);
  });

  test(
      'a new phrase import waits for the owed removal, then clears its mark '
      'and restores on restart', () async {
    final walletService = SolanaWalletService();
    final oldMnemonic = walletService.generateMnemonic();
    final oldWallet = await walletService.derivePreferredKeyPair(oldMnemonic);
    final newMnemonic = walletService.generateMnemonic();
    final newWallet = await walletService.derivePreferredKeyPair(newMnemonic);
    final storage = _HeldMnemonicWriteStorage()..install();
    addTearDown(storage.uninstall);
    final prefs = await SharedPreferences.getInstance();

    final provider = WalletProvider(
      solanaWalletService: walletService,
      deferInit: true,
    )..setCurrentWalletAddressForTesting(oldWallet.address);
    addTearDown(provider.dispose);
    final staleWrite = provider.cacheMnemonicForTesting(oldMnemonic);
    await storage.writeStarted.future;
    await staleWrite.timeout(const Duration(seconds: 2));
    await provider.disconnectWallet(preserveAuthenticatedWallet: false).timeout(
          const Duration(seconds: 5),
        );
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);

    Future<String> importNew() => provider.importWalletFromMnemonic(
          newMnemonic,
          preDerived: newWallet,
          markBackedUp: false,
          syncBackend: false,
        );
    // The older write is still open: it could bring the old phrase back.
    await expectLater(
      importNew(),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    expect(storage.values['cached_mnemonic'], isNull);
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);

    storage.releaseWrite.complete();
    await storage.heldWriteCompleted.future;
    final lateWriteDeadline = DateTime.now().add(const Duration(seconds: 2));
    while (WalletProvider.lateMnemonicWritesForTesting > 0 &&
        DateTime.now().isBefore(lateWriteDeadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(WalletProvider.lateMnemonicWritesForTesting, 0);

    final importedAddress = await importNew();

    expect(importedAddress, newWallet.address);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
    expect(await provider.readCachedMnemonic(), newMnemonic);

    final restarted = WalletProvider(
      solanaWalletService: SolanaWalletService(),
      deferInit: true,
    );
    addTearDown(restarted.dispose);
    await restarted.loadCachedWalletForTesting();

    expect(restarted.currentWalletAddress, newWallet.address);
    expect(await restarted.readCachedMnemonic(), newMnemonic);
  });
}

Future<void> _expectCancelledImportAfterLateWrite({
  required bool hasEarlierPhrase,
}) async {
  final walletService = SolanaWalletService();
  final earlierMnemonic =
      hasEarlierPhrase ? walletService.generateMnemonic() : null;
  final importedMnemonic = walletService.generateMnemonic();
  final imported = await walletService.derivePreferredKeyPair(importedMnemonic);
  final storage = _HeldMnemonicWriteStorage()..install();
  addTearDown(storage.uninstall);
  addTearDown(() {
    if (!storage.releaseWrite.isCompleted) storage.releaseWrite.complete();
  });
  if (earlierMnemonic != null) {
    storage.values['cached_mnemonic'] = earlierMnemonic;
    storage.values['cached_mnemonic_ts'] =
        DateTime.now().millisecondsSinceEpoch.toString();
  }
  final prefs = await SharedPreferences.getInstance();

  final provider = WalletProvider(
    solanaWalletService: walletService,
    deferInit: true,
  );
  addTearDown(provider.dispose);
  final olderWrite = provider.cacheMnemonicForTesting('older late phrase');
  await storage.writeStarted.future;
  await olderWrite.timeout(const Duration(seconds: 2));
  // What the app means to hold before the import: the earlier phrase, or none.
  // The older write above is still open and must win over neither.
  if (earlierMnemonic != null) {
    await provider.cacheMnemonicForTesting(earlierMnemonic);
  } else {
    await provider.clearCachedMnemonic();
  }

  var accountHeld = true;
  var importedCacheCheckSeen = false;
  bool sessionStillValid() {
    final importedCacheCommitted =
        storage.values['cached_mnemonic'] == importedMnemonic &&
            prefs.getBool('pending_mnemonic_purge') != true;
    if (accountHeld && importedCacheCommitted) {
      if (importedCacheCheckSeen) {
        accountHeld = false;
      } else {
        importedCacheCheckSeen = true;
      }
    }
    return accountHeld;
  }

  final import = provider.importWalletFromMnemonic(
    importedMnemonic,
    preDerived: imported,
    markBackedUp: false,
    syncBackend: false,
    sessionStillValid: sessionStillValid,
  );
  if (hasEarlierPhrase) {
    await expectLater(import, throwsA(isA<StateError>()));
    expect(accountHeld, isFalse);
  } else {
    // The removal is not finished while the older write is open.
    await expectLater(
      import,
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    expect(provider.currentWalletAddress, isNull);
  }
  expect(storage.values['cached_mnemonic'], earlierMnemonic);
  // Marked for erasing only when no phrase is meant to stay.
  expect(
    prefs.getBool('pending_mnemonic_purge'),
    hasEarlierPhrase ? isNull : isTrue,
  );

  storage.releaseWrite.complete();
  await storage.heldWriteCompleted.future;
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (WalletProvider.lateMnemonicWritesForTesting > 0 &&
      DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  expect(WalletProvider.lateMnemonicWritesForTesting, 0);

  final restarted = WalletProvider(
    solanaWalletService: SolanaWalletService(),
    deferInit: true,
  );
  addTearDown(restarted.dispose);
  await restarted.loadCachedWalletForTesting();
  final restored = await restarted.readCachedMnemonic();
  expect(restored, earlierMnemonic);
  expect(restored, isNot(importedMnemonic));
}
