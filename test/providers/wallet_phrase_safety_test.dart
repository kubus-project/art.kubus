import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../support/account_session_fixture.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// Published test phrases: no wallet of a person belongs to them.
const _phraseA = 'abandon abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon abandon about';
const _phraseB = 'legal winner thank year wave sausage worth useful legal '
    'winner thank yellow';

/// The device's secure storage. A held write is released by its test after the
/// provider timeout so the mock never leaves an unresolved platform call.
class _Storage {
  final Map<String, String> values = {};
  bool Function(String phrase)? failWrite;
  bool Function(String phrase)? holdWrite;
  bool dropWrite = false;
  bool unreadable = false;
  bool failNextMnemonicRead = false;
  bool holdRead = false;
  bool holdReadAfterWrite = false;
  bool phraseWasWritten = false;
  Completer<void>? readStarted;
  Completer<void>? releaseRead;
  Completer<void>? writeStarted;
  Completer<void>? releaseWrite;
  Completer<void>? writeFinished;
  bool discardHeldWrite = false;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      final args = (call.arguments as Map?) ?? const {};
      final key = args['key'] as String?;
      switch (call.method) {
        case 'read':
          if (unreadable) throw PlatformException(code: 'locked');
          if (key == 'cached_mnemonic' && failNextMnemonicRead) {
            failNextMnemonicRead = false;
            throw PlatformException(code: 'locked');
          }
          if (holdRead &&
              key == 'cached_mnemonic' &&
              (!holdReadAfterWrite || phraseWasWritten)) {
            if (readStarted != null && !readStarted!.isCompleted) {
              readStarted!.complete();
            }
            await releaseRead?.future;
          }
          return values[key];
        case 'write':
          final value = args['value'] as String;
          if (key == 'cached_mnemonic') {
            if (failWrite?.call(value) ?? false) {
              throw PlatformException(code: 'locked');
            }
            if (holdWrite?.call(value) ?? false) {
              if (writeStarted != null && !writeStarted!.isCompleted) {
                writeStarted!.complete();
              }
              await releaseWrite?.future;
              if (discardHeldWrite) {
                if (writeFinished != null && !writeFinished!.isCompleted) {
                  writeFinished!.complete();
                }
                return null;
              }
              if (writeFinished != null && !writeFinished!.isCompleted) {
                writeFinished!.complete();
              }
            }
            if (dropWrite) return null;
          }
          values[key!] = value;
          if (key == 'cached_mnemonic') phraseWasWritten = true;
          break;
        case 'delete':
          values.remove(key);
          break;
      }
      return null;
    });
  }

  void phrase(String phrase, {required int daysOld}) {
    values['cached_mnemonic'] = phrase;
    values['cached_mnemonic_ts'] = DateTime.now()
        .subtract(Duration(days: daysOld))
        .millisecondsSinceEpoch
        .toString();
  }
}

class _Wallet extends WalletProvider {
  _Wallet({super.solanaWalletService, this.restorePhrase})
      : super(deferInit: true);

  final String? restorePhrase;
  bool useRealPostImportBackupRefresh = false;
  bool failPostImportBackupRefresh = false;
  int importCalls = 0;
  int createForAccountLinkCalls = 0;

  @override
  Future<String> createWalletForAccountLink() {
    createForAccountLinkCalls++;
    return super.createWalletForAccountLink();
  }

  @override
  Future<String> importWalletFromMnemonic(
    String mnemonic, {
    DerivedKeyPairResult? preDerived,
    bool markBackedUp = true,
    bool syncBackend = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    importCalls++;
    return super.importWalletFromMnemonic(
      mnemonic,
      preDerived: preDerived,
      markBackedUp: markBackedUp,
      syncBackend: syncBackend,
      expectedAuthEpoch: expectedAuthEpoch,
      accountScope: accountScope,
      sessionStillValid: sessionStillValid,
    );
  }

  @override
  Future<String?> verifyEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    bool emitSecurityEvent = true,
  }) async =>
      restorePhrase;

  @override
  Future<EncryptedWalletBackupDefinition?> refreshEncryptedWalletBackupStatus({
    String? walletAddress,
    bool notify = true,
  }) async {
    if (restorePhrase != null && !useRealPostImportBackupRefresh) {
      if (failPostImportBackupRefresh) {
        throw http.ClientException('post-import status refresh failed');
      }
      return null;
    }
    return super.refreshEncryptedWalletBackupStatus(
      walletAddress: walletAddress,
      notify: notify,
    );
  }

  @override
  Future<void> emitWalletBackupEventBestEffort({
    required String walletAddress,
    required String eventType,
  }) async {}
}

class _FalseOncePreferenceStore extends InMemorySharedPreferencesStore {
  _FalseOncePreferenceStore({
    required Map<String, Object> initialValues,
    required this.failKey,
    this.failValue,
  }) : super.withData(initialValues);

  final String failKey;
  final Object? failValue;
  bool _refused = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!_refused &&
        key == failKey &&
        (failValue == null || value == failValue)) {
      _refused = true;
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

class _OfflineSolanaWalletService extends SolanaWalletService {
  @override
  Future<double> getBalance(String publicKey) async => 0;

  @override
  Future<List<TokenBalance>> getTokenBalances(String publicKey) async =>
      const <TokenBalance>[];

  @override
  Future<List<WalletTransaction>> getTransactionHistory(
    String publicKey, {
    int limit = 25,
    String? beforeSignature,
  }) async =>
      const <WalletTransaction>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late final api = BackendApiService();
  late _Storage storage;
  late String walletA;
  late String walletB;

  setUpAll(() async {
    final solana = SolanaWalletService();
    walletA = (await solana.derivePreferredKeyPair(_phraseA)).address;
    walletB = (await solana.derivePreferredKeyPair(_phraseB)).address;
  });

  /// What the server says about the signed-in account's wallet; null when it
  /// cannot be reached.
  void serveProfile(String accountId, Map<String, Object?>? profile) {
    api.setHttpClient(MockClient((request) async {
      if (profile == null) throw http.ClientException('offline');
      if (request.url.path.endsWith('/api/profiles/me')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'userId': accountId, ...profile},
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    }));
  }

  String requiredKey(String wallet) =>
      '${PreferenceKeys.walletMnemonicBackupRequiredV1Prefix}:$wallet';
  String savedKey(String wallet) =>
      '${PreferenceKeys.walletMnemonicBackedUpV1Prefix}:$wallet';

  Future<_Wallet> start() async {
    final provider = _Wallet();
    addTearDown(provider.dispose);
    await provider.loadCachedWalletForTesting();
    return provider;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WalletProvider.resetMnemonicCacheIntentForTesting();
    storage = _Storage()..install();
    api.setAuthTokenForTesting(null);
    serveProfile('', null);
  });

  test('reads the address from the stored phrase without a recorded wallet',
      () async {
    storage.phrase(_phraseA, daysOld: 1);
    final provider = _Wallet();
    addTearDown(provider.dispose);

    final stored = await provider.readStoredRecoveryPhrase();

    expect(stored?.phrase, _phraseA);
    expect(stored?.walletAddress, walletA);
    expect(stored?.ofAnotherAccount, isFalse);
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  group('a phrase stored more than seven days ago', () {
    test('stays while its wallet is marked as not saved', () async {
      storage.phrase(_phraseA, daysOld: 8);
      SharedPreferences.setMockInitialValues({
        requiredKey(walletA): true,
        savedKey(walletA): true,
      });

      final provider = await start();

      expect(storage.values['cached_mnemonic'], _phraseA);
      expect(provider.currentWalletAddress, walletA);
      expect(provider.hasSigner, isTrue);
    });

    test('stays while nothing says that its wallet is saved', () async {
      storage.phrase(_phraseA, daysOld: 400);

      final provider = await start();

      expect(storage.values['cached_mnemonic'], _phraseA);
      expect(provider.hasSigner, isTrue);
    });

    test('expires as before once its wallet is saved', () async {
      storage.phrase(_phraseA, daysOld: 8);
      SharedPreferences.setMockInitialValues({savedKey(walletA): true});

      final provider = await start();

      expect(storage.values['cached_mnemonic'], isNull);
      expect(provider.hasSigner, isFalse);
    });

    test('does not expire because another wallet is saved', () async {
      storage.phrase(_phraseA, daysOld: 8);
      SharedPreferences.setMockInitialValues({savedKey(walletB): true});

      await start();

      expect(storage.values['cached_mnemonic'], _phraseA);
    });
  });

  group('beside another wallet that was used here last', () {
    Future<void> expectWaits(_Wallet provider) async {
      expect(provider.currentWalletAddress, walletB);
      expect(provider.hasSigner, isFalse);
      expect(api.preferredWalletAddress, walletB);
      expect(storage.values['cached_mnemonic'], _phraseA);
    }

    test('an unsaved phrase waits', () async {
      storage.phrase(_phraseA, daysOld: 8);
      SharedPreferences.setMockInitialValues({'wallet_address': walletB});

      await expectWaits(await start());
    });

    test('a saved phrase waits too, until its age ends it', () async {
      SharedPreferences.setMockInitialValues(
          {'wallet_address': walletB, savedKey(walletA): true});
      storage.phrase(_phraseA, daysOld: 6);
      await expectWaits(await start());

      WalletProvider.resetMnemonicCacheIntentForTesting();
      storage.phrase(_phraseA, daysOld: 8);
      final later = await start();
      expect(later.currentWalletAddress, walletB);
      expect(storage.values['cached_mnemonic'], isNull);
    });

    test('an account id stored as the wallet keeps no phrase waiting',
        () async {
      storage.phrase(_phraseA, daysOld: 1);
      SharedPreferences.setMockInitialValues(
          {'wallet_address': '3f2504e0-4f89-41d3-9a0c-0305e82c3301'});

      final provider = await start();
      expect(provider.currentWalletAddress, walletA);
      expect(provider.hasSigner, isTrue);
    });
  });

  group('a wallet made for the link step', () {
    void signIn(String accountId, {String? wallet}) =>
        AccountSessionFixture.start(accountId: accountId, wallet: wallet);

    test('is refused when its phrase cannot be stored', () async {
      signIn('A');
      storage.failWrite = (_) => true;
      final provider = _Wallet();
      addTearDown(provider.dispose);

      await expectLater(provider.createWalletForAccountLink(),
          throwsA(isA<WalletRecoveryPhraseStorageException>()));

      expect(provider.currentWalletAddress, isNull);
      expect(provider.hasSigner, isFalse);
    });

    test('an unreadable snapshot is the same storage failure', () async {
      signIn('A');
      storage.unreadable = true;
      final provider = _Wallet();
      addTearDown(provider.dispose);

      await expectLater(
        provider.createWalletForAccountLink(),
        throwsA(isA<WalletRecoveryPhraseStorageException>()),
      );

      expect(provider.recoveryPhraseStorageFailed, isTrue);
      expect(provider.currentWalletAddress, isNull);
      expect(provider.hasSigner, isFalse);
    });

    test('a readable phrase waiting for backup stays an unsaved failure',
        () async {
      signIn('A');
      storage.phrase(_phraseA, daysOld: 1);
      final provider = _Wallet();
      addTearDown(provider.dispose);

      await expectLater(
        provider.createWalletForAccountLink(),
        throwsA(isA<UnsavedRecoveryPhraseException>()),
      );

      expect(provider.recoveryPhraseStorageFailed, isFalse);
      expect(provider.currentWalletAddress, isNull);
      expect(provider.hasSigner, isFalse);
    });

    for (final storageFailure in <String>[
      'write refused',
      'write returned without storing',
      'readback timed out',
    ]) {
      test('ordinary Create stays usable and reports $storageFailure',
          () async {
        final provider = _Wallet(
          solanaWalletService: _OfflineSolanaWalletService(),
        );
        addTearDown(provider.dispose);
        if (storageFailure == 'write refused') {
          storage.failWrite = (_) => true;
        } else if (storageFailure == 'write returned without storing') {
          storage.dropWrite = true;
        } else {
          storage.holdRead = true;
          storage.readStarted = Completer<void>();
          storage.releaseRead = Completer<void>();
        }

        final createdFuture = provider.createWallet(syncBackend: false);
        final created = await createdFuture.timeout(const Duration(seconds: 4));
        if (storageFailure == 'readback timed out') {
          expect(storage.readStarted!.isCompleted, isTrue);
        }
        if (storage.releaseRead?.isCompleted == false) {
          storage.holdRead = false;
          storage.releaseRead!.complete();
        }

        final address = created['address']!;
        expect(address, isNotEmpty);
        expect(provider.hasSigner, isTrue);
        expect(provider.recoveryPhraseStorageFailed, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(requiredKey(address)), isTrue);
        expect(prefs.getBool(savedKey(address)), isNot(true));

        storage
          ..failWrite = null
          ..dropWrite = false
          ..holdRead = false;
        expect(
          await provider.retryRecoveryPhraseStorage(
            created['mnemonic']!,
            walletAddress: address,
          ),
          isTrue,
        );

        WalletProvider.resetMnemonicCacheIntentForTesting();
        final restarted = await start();
        expect(restarted.hasSigner, isTrue);
        expect(restarted.currentWalletAddress, address);
      });
    }

    test('encrypted restore succeeds when only its status refresh fails',
        () async {
      storage.failWrite = (_) => true;
      final provider = _Wallet(
        solanaWalletService: _OfflineSolanaWalletService(),
        restorePhrase: _phraseA,
      )
        ..setCurrentWalletAddressForTesting(walletA)
        ..failPostImportBackupRefresh = true;
      addTearDown(provider.dispose);

      expect(
        await provider.restoreSignerFromEncryptedWalletBackup(
          recoveryPassword: 'fake-password',
          walletAddress: walletA,
        ),
        isTrue,
      );
      expect(provider.importCalls, 1);
      expect(provider.currentWalletAddress, walletA);
      expect(provider.hasSigner, isTrue);
      expect(provider.recoveryPhraseStorageFailed, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(requiredKey(walletA)), isTrue);
      expect(prefs.getBool(savedKey(walletA)), isNot(true));
    });

    test('a late restore error cannot replace a newer saved backup answer',
        () async {
      final provider = _Wallet(
        solanaWalletService: _OfflineSolanaWalletService(),
        restorePhrase: _phraseA,
      )
        ..setCurrentWalletAddressForTesting(walletA)
        ..useRealPostImportBackupRefresh = true;
      addTearDown(provider.dispose);
      final oldStarted = Completer<void>();
      final newStarted = Completer<void>();
      final oldResponse = Completer<http.Response>();
      final newResponse = Completer<http.Response>();
      var refreshCount = 0;
      api.setHttpClient(MockClient((request) {
        if (request.url.path != '/api/wallet-backup') {
          return Future<http.Response>.value(http.Response('{}', 404));
        }
        refreshCount++;
        if (refreshCount == 1) {
          oldStarted.complete();
          return oldResponse.future;
        }
        newStarted.complete();
        return newResponse.future;
      }));

      final restore = provider.restoreSignerFromEncryptedWalletBackup(
        recoveryPassword: 'fake-password',
        walletAddress: walletA,
      );
      await oldStarted.future.timeout(const Duration(seconds: 4));
      final newerRefresh =
          provider.refreshEncryptedWalletBackupStatus(walletAddress: walletA);
      await newStarted.future.timeout(const Duration(seconds: 4));
      newResponse.complete(http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'walletAddress': walletA,
            'version': 1,
            'kdfName': 'argon2id',
            'kdfParams': <String, Object>{},
            'salt': 'salt',
            'wrappedDekNonce': 'nonce',
            'wrappedDekCiphertext': 'ciphertext',
            'mnemonicNonce': 'mnemonic-nonce',
            'mnemonicCiphertext': 'mnemonic-ciphertext',
          },
        }),
        200,
      ));
      expect(await newerRefresh, isNotNull);

      oldResponse.complete(http.Response('failed', 500));
      expect(await restore, isTrue);
      expect(provider.encryptedWalletBackupError, isNull);
      expect(
        (await provider.getCachedMnemonicDeletionRisk()).mayBeLost,
        isFalse,
      );
    });

    test('a sole post-restore backup status failure remains visible', () async {
      final provider = _Wallet(
        solanaWalletService: _OfflineSolanaWalletService(),
        restorePhrase: _phraseA,
      )
        ..setCurrentWalletAddressForTesting(walletA)
        ..useRealPostImportBackupRefresh = true;
      addTearDown(provider.dispose);
      api.setHttpClient(MockClient((request) async =>
          request.url.path == '/api/wallet-backup'
              ? http.Response('failed', 500)
              : http.Response('{}', 404)));

      expect(
        await provider.restoreSignerFromEncryptedWalletBackup(
          recoveryPassword: 'fake-password',
          walletAddress: walletA,
        ),
        isTrue,
      );
      expect(provider.encryptedWalletBackupError, isNotNull);
      expect(provider.hasSigner, isTrue);
    });

    test('ordinary import of the phrase already held here stays required',
        () async {
      storage.phrase(_phraseA, daysOld: 1);
      SharedPreferences.setMockInitialValues({requiredKey(walletA): true});
      final provider = _Wallet(
        solanaWalletService: _OfflineSolanaWalletService(),
      )..setCurrentWalletAddressForTesting(walletA);
      addTearDown(provider.dispose);

      expect(
        await provider.importWalletFromMnemonic(
          _phraseA,
          markBackedUp: true,
          syncBackend: false,
        ),
        walletA,
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(requiredKey(walletA)), isTrue);
      expect(prefs.getBool(savedKey(walletA)), isNot(true));
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
    });

    for (final storageFailure in <String>[
      'write refused',
      'write returned without storing',
      'readback timed out',
    ]) {
      test('ordinary import keeps its signer and reports $storageFailure',
          () async {
        final provider = _Wallet(
          solanaWalletService: _OfflineSolanaWalletService(),
        );
        addTearDown(provider.dispose);
        if (storageFailure == 'write refused') {
          storage.failWrite = (_) => true;
        } else if (storageFailure == 'write returned without storing') {
          storage.dropWrite = true;
        } else {
          storage.holdRead = true;
          storage.holdReadAfterWrite = true;
          storage.readStarted = Completer<void>();
          storage.releaseRead = Completer<void>();
        }

        final importedFuture = provider.importWalletFromMnemonic(
          _phraseA,
          markBackedUp: true,
          syncBackend: false,
        );
        expect(
            await importedFuture.timeout(const Duration(seconds: 4)), walletA);
        if (storageFailure == 'readback timed out') {
          expect(storage.readStarted!.isCompleted, isTrue);
        }
        if (storage.releaseRead?.isCompleted == false) {
          storage.holdRead = false;
          storage.releaseRead!.complete();
        }

        expect(provider.hasSigner, isTrue);
        expect(provider.recoveryPhraseStorageFailed, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(requiredKey(walletA)), isTrue);
        expect(prefs.getBool(savedKey(walletA)), isNot(true));

        WalletProvider.resetMnemonicCacheIntentForTesting();
        final restarted = await start();
        expect(restarted.hasSigner,
            storageFailure == 'readback timed out' ? isTrue : isFalse);
      });
    }

    for (final storageFailure in <String>[
      'write refused',
      'write returned without storing',
      'readback timed out',
    ]) {
      test('encrypted restore keeps its signer and reports $storageFailure',
          () async {
        final provider = _Wallet(
          solanaWalletService: _OfflineSolanaWalletService(),
          restorePhrase: _phraseA,
        )..setCurrentWalletAddressForTesting(walletA);
        addTearDown(provider.dispose);
        if (storageFailure == 'write refused') {
          storage.failWrite = (_) => true;
        } else if (storageFailure == 'write returned without storing') {
          storage.dropWrite = true;
        } else {
          storage.holdRead = true;
          storage.holdReadAfterWrite = true;
          storage.readStarted = Completer<void>();
          storage.releaseRead = Completer<void>();
        }

        final restoreFuture = provider.restoreSignerFromEncryptedWalletBackup(
          recoveryPassword: 'fake-password',
          walletAddress: walletA,
        );
        expect(await restoreFuture.timeout(const Duration(seconds: 4)), isTrue);
        if (storageFailure == 'readback timed out') {
          expect(storage.readStarted!.isCompleted, isTrue);
        }
        if (storage.releaseRead?.isCompleted == false) {
          storage.holdRead = false;
          storage.releaseRead!.complete();
        }

        expect(provider.hasSigner, isTrue);
        expect(provider.recoveryPhraseStorageFailed, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(requiredKey(walletA)), isTrue);
        expect(prefs.getBool(savedKey(walletA)), isNot(true));

        WalletProvider.resetMnemonicCacheIntentForTesting();
        final restarted = await start();
        expect(restarted.hasSigner,
            storageFailure == 'readback timed out' ? isTrue : isFalse);
      });
    }

    test('is refused when the store never answers', () async {
      signIn('A');
      storage.holdWrite = (_) => true;
      storage
        ..writeStarted = Completer<void>()
        ..releaseWrite = Completer<void>()
        ..writeFinished = Completer<void>();
      final provider = _Wallet();
      addTearDown(provider.dispose);

      final create = provider.createWalletForAccountLink();
      await storage.writeStarted!.future.timeout(const Duration(seconds: 4));
      await expectLater(
        create.timeout(const Duration(seconds: 8)),
        throwsA(isA<WalletRecoveryPhraseStorageException>()),
      );
      storage
        ..holdWrite = null
        ..discardHeldWrite = true;
      storage.releaseWrite!.complete();
      await storage.writeFinished!.future.timeout(const Duration(seconds: 4));

      expect(provider.currentWalletAddress, isNull);
      expect(storage.values.containsKey('cached_mnemonic'), isFalse);
    });

    test('a refused store leaves the earlier phrase as it was', () async {
      signIn('A');
      storage.phrase(_phraseA, daysOld: 1);
      SharedPreferences.setMockInitialValues({
        savedKey(walletA): true,
        PreferenceKeys.linkWalletMadeForV1: '$walletA|A',
      });
      storage.failWrite = (phrase) => phrase != _phraseA;
      final provider = _Wallet()..setCurrentWalletAddressForTesting(walletA);
      addTearDown(provider.dispose);

      await expectLater(provider.createWalletForAccountLink(),
          throwsA(isA<WalletRecoveryPhraseStorageException>()));

      expect(provider.currentWalletAddress, walletA);
      expect(await provider.readCachedMnemonic(), _phraseA);
      // The next start must not delete it either.
      WalletProvider.resetMnemonicCacheIntentForTesting();
      final next = await start();
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(PreferenceKeys.linkWalletMadeForV1),
        '$walletA|A',
      );
      expect(storage.values['cached_mnemonic'], _phraseA);
      expect(next.currentWalletAddress, walletA);
    });

    test('a refused resume record leaves the phrase through restart', () async {
      signIn('A');
      storage.phrase(_phraseA, daysOld: 1);
      final linkKey = 'flutter.${PreferenceKeys.linkWalletMadeForV1}';
      final store = _FalseOncePreferenceStore(
        initialValues: <String, Object>{'flutter.${savedKey(walletA)}': true},
        failKey: linkKey,
      );
      SharedPreferencesStorePlatform.instance = store;
      final provider = _Wallet()..setCurrentWalletAddressForTesting(walletA);
      addTearDown(provider.dispose);

      await expectLater(
        provider.createWalletForAccountLink(),
        throwsA(isA<WalletRecoveryPhraseStorageException>()),
      );
      expect(await provider.readCachedMnemonic(), _phraseA);

      final persisted = await store.getAll();
      SharedPreferences.setMockInitialValues(<String, Object>{
        for (final MapEntry(key: key, value: value) in persisted.entries)
          if (key.startsWith('flutter.')) key.substring(8): value,
      });
      WalletProvider.resetMnemonicCacheIntentForTesting();
      final restarted = _Wallet();
      addTearDown(restarted.dispose);
      expect(await restarted.readCachedMnemonic(), _phraseA);
      expect(
          (await restarted.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(
          prefs.getBool(WalletProvider.pendingMnemonicPurgeKey), isNot(true));
    });

    test(
        'a handover during resume read cancels before creating for the new owner',
        () async {
      signIn('A');
      storage
        ..holdRead = true
        ..readStarted = Completer<void>()
        ..releaseRead = Completer<void>();
      final provider = _Wallet();
      addTearDown(provider.dispose);
      final attempt = AuthAttempt();

      final oldOwner = provider.createOrResumeAccountWallet(
        'A',
        attempt: attempt,
      );
      await storage.readStarted!.future;
      signIn('B');
      storage.releaseRead!.complete();

      await expectLater(
        oldOwner,
        throwsA(isA<ConfirmationExpiredException>()),
      );
      expect(provider.createForAccountLinkCalls, 0);
      expect(provider.currentWalletAddress, isNull);
      expect(provider.hasSigner, isFalse);
      expect(storage.values['cached_mnemonic'], isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PreferenceKeys.linkWalletMadeForV1), isNull);
      expect(prefs.getBool(requiredKey(walletA)), isNot(true));

      storage.holdRead = false;
      final nextOwnerWallet = await provider.createOrResumeAccountWallet('B');
      expect(provider.createForAccountLinkCalls, 1);
      expect(provider.currentWalletAddress, nextOwnerWallet);
      expect(provider.hasSigner, isTrue);
      expect(storage.values['cached_mnemonic'], isNotNull);
      expect(
        prefs.getString(PreferenceKeys.linkWalletMadeForV1),
        '$nextOwnerWallet|B',
      );
      expect(prefs.getBool(requiredKey(nextOwnerWallet)), isTrue);
    });

    test('comes back after a restart, and only for its account', () async {
      signIn('A');
      final first = _Wallet();
      addTearDown(first.dispose);
      final made = await first.createOrResumeAccountWallet('A');
      final phrase = storage.values['cached_mnemonic'];

      WalletProvider.resetMnemonicCacheIntentForTesting();
      final restarted = _Wallet();
      addTearDown(restarted.dispose);
      expect(await restarted.createOrResumeAccountWallet('A'), made);
      expect(restarted.currentWalletAddress, made);
      expect(restarted.hasSigner, isTrue);

      signIn('B');
      WalletProvider.resetMnemonicCacheIntentForTesting();
      final other = _Wallet();
      addTearDown(other.dispose);
      await expectLater(other.createOrResumeAccountWallet('B'),
          throwsA(isA<UnsavedRecoveryPhraseException>()));
      expect(other.currentWalletAddress, isNull);
      expect(storage.values['cached_mnemonic'], phrase);
    });

    test('walletless handover keeps the interrupted phrase resume record',
        () async {
      signIn('A');
      final provider = _Wallet();
      late final String made;
      try {
        made = await provider.createOrResumeAccountWallet('A');
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(requiredKey(made));
        await prefs.remove(savedKey(made));

        signIn('B');
        await provider.applyAuthenticatedWalletResolution(
          walletKnown: true,
          accountKey: 'B',
        );
        expect(provider.currentWalletAddress, isNull);
        expect(storage.values['cached_mnemonic'], isNotNull);

        storage.unreadable = true;
        expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost,
          isTrue,
        );
        expect(
          prefs.getString(PreferenceKeys.linkWalletMadeForV1),
          '$made|A',
        );
        storage.unreadable = false;
      } finally {
        provider.dispose();
      }

      signIn('A');
      WalletProvider.resetMnemonicCacheIntentForTesting();
      final resumed = _Wallet();
      addTearDown(resumed.dispose);
      expect(await resumed.createOrResumeAccountWallet('A'), made);
      expect(resumed.currentWalletAddress, made);
      expect(storage.values['cached_mnemonic'], isNotNull);
    });

    test('a saved previous phrase lets the next account create a wallet',
        () async {
      signIn('A');
      final provider = _Wallet();
      addTearDown(provider.dispose);
      final previous = await provider.createOrResumeAccountWallet('A');
      final previousPhrase = storage.values['cached_mnemonic'];
      expect(previousPhrase, isNotNull);
      signIn('B');
      await provider.applyAuthenticatedWalletResolution(
        walletKnown: true,
        accountKey: 'B',
      );

      await expectLater(
        provider.createOrResumeAccountWallet('B'),
        throwsA(isA<UnsavedRecoveryPhraseException>()),
      );
      expect(storage.values['cached_mnemonic'], previousPhrase);
      expect(
          await provider.markMnemonicBackedUp(walletAddress: previous), isTrue);

      final next = await provider.createOrResumeAccountWallet('B');
      expect(next, isNot(previous));
      expect(provider.currentWalletAddress, next);
      expect(storage.values['cached_mnemonic'], isNot(previousPhrase));
    });

    test('a fresh provider can create over a saved phrase without an address',
        () async {
      signIn('A');
      final previousProvider = _Wallet();
      addTearDown(previousProvider.dispose);
      final previous = await previousProvider.createOrResumeAccountWallet('A');
      signIn('B');
      await previousProvider.applyAuthenticatedWalletResolution(
        walletKnown: true,
        accountKey: 'B',
      );
      expect(
        await previousProvider.markMnemonicBackedUp(walletAddress: previous),
        isTrue,
      );
      WalletProvider.resetMnemonicCacheIntentForTesting();
      final nextProvider = _Wallet();
      addTearDown(nextProvider.dispose);
      expect(nextProvider.currentWalletAddress, isNull);
      final next = await nextProvider.createOrResumeAccountWallet('B');
      expect(next, isNot(previous));
      expect(nextProvider.currentWalletAddress, next);
    });

    test('a saved previous phrase lets the next account import another wallet',
        () async {
      signIn('A');
      final provider = _Wallet(
        solanaWalletService: _OfflineSolanaWalletService(),
      );
      addTearDown(provider.dispose);
      final previous = await provider.createOrResumeAccountWallet('A');
      final previousPhrase = storage.values['cached_mnemonic'];
      expect(previousPhrase, isNotNull);
      signIn('B');
      await provider.applyAuthenticatedWalletResolution(
        walletKnown: true,
        accountKey: 'B',
      );

      await expectLater(
        provider.importWalletForAccountLink(_phraseB),
        throwsA(isA<UnsavedRecoveryPhraseException>()),
      );
      expect(storage.values['cached_mnemonic'], previousPhrase);
      expect(
          await provider.markMnemonicBackedUp(walletAddress: previous), isTrue);

      expect(await provider.importWalletForAccountLink(_phraseB), walletB);
      expect(provider.currentWalletAddress, walletB);
      expect(storage.values['cached_mnemonic'], _phraseB);
    });

    test('resuming without either backup mark restores the required mark',
        () async {
      signIn('A');
      storage.phrase(_phraseA, daysOld: 1);
      SharedPreferences.setMockInitialValues(
          {PreferenceKeys.linkWalletMadeForV1: '$walletA|A'});
      final provider = _Wallet();
      addTearDown(provider.dispose);

      expect(await provider.createOrResumeAccountWallet('A'), walletA);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(PreferenceKeys.linkWalletMadeForV1),
        '$walletA|A',
      );
      expect(prefs.getBool(requiredKey(walletA)), isTrue);
      expect(prefs.getBool(savedKey(walletA)), isNot(true));
    });

    test('one provider can create, purge on disconnect, and create for B',
        () async {
      signIn('A');
      final provider = _Wallet();
      addTearDown(provider.dispose);
      final firstAddress = await provider.createOrResumeAccountWallet('A');
      expect(provider.currentWalletAddress, firstAddress);
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);

      await provider.disconnectWallet(preserveAuthenticatedWallet: false);
      expect(provider.currentWalletAddress, isNull);
      expect(provider.authority.mnemonicBackupRequired, isFalse);
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);

      signIn('B');
      final secondAddress = await provider.createOrResumeAccountWallet('B');
      expect(secondAddress, isNot(firstAddress));
      expect(provider.currentWalletAddress, secondAddress);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(requiredKey(secondAddress)), isTrue);
    });

    test('disconnect reloads the required mark for the read-only wallet',
        () async {
      signIn('A', wallet: walletA);
      final provider = _Wallet()..setCurrentWalletAddressForTesting(walletA);
      addTearDown(provider.dispose);
      await provider.setMnemonicBackupRequired(
        required: true,
        walletAddress: walletA,
      );
      expect(provider.authority.mnemonicBackupRequired, isTrue);

      signIn('B', wallet: walletB);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(requiredKey(walletB), true);
      await provider.disconnectWallet();

      expect(provider.currentWalletAddress, walletB);
      expect(provider.hasSigner, isFalse);
      expect(provider.authority.mnemonicBackupRequired, isTrue);
    });

    test('leaves the account its own profile after a restart', () async {
      signIn('A');
      final first = _Wallet();
      addTearDown(first.dispose);
      await first.createOrResumeAccountWallet('A');
      serveProfile('A', {'id': 'profile_a', 'username': 'ana'});

      WalletProvider.resetMnemonicCacheIntentForTesting();
      final restarted = await start();
      expect(restarted.hasSigner, isTrue);
      final profile = ProfileProvider();
      addTearDown(profile.dispose);
      await profile.initialize();

      expect(profile.isSignedIn, isTrue);
      expect(profile.currentUser?.username, 'ana');
      expect(profile.currentUser?.walletAddress, isEmpty);
    });

    test('is not made a second time after its phrase was saved', () async {
      signIn('A');
      final first = _Wallet();
      addTearDown(first.dispose);
      final made = await first.createOrResumeAccountWallet('A');
      await first.markMnemonicBackedUp(walletAddress: made);
      final originalPhrase = storage.values['cached_mnemonic'];
      final prefs = await SharedPreferences.getInstance();
      final originalRecord =
          prefs.getString(PreferenceKeys.linkWalletMadeForV1);
      storage.failNextMnemonicRead = true;

      await expectLater(
        first.createOrResumeAccountWallet('A'),
        throwsA(isA<WalletRecoveryPhraseStorageException>()),
      );
      expect(first.createForAccountLinkCalls, 1);
      expect(storage.values['cached_mnemonic'], originalPhrase);
      expect(
        prefs.getString(PreferenceKeys.linkWalletMadeForV1),
        originalRecord,
      );
      expect(first.currentWalletAddress, made);

      WalletProvider.resetMnemonicCacheIntentForTesting();
      expect(await first.createOrResumeAccountWallet('A'), made);
      expect(first.createForAccountLinkCalls, 1);
      expect(storage.values['cached_mnemonic'], originalPhrase);
      expect(
        prefs.getString(PreferenceKeys.linkWalletMadeForV1),
        originalRecord,
      );
    });

    test('importing never overwrites an unsaved phrase of another wallet',
        () async {
      signIn('A');
      storage.phrase(_phraseA, daysOld: 1);
      final provider = _Wallet();
      addTearDown(provider.dispose);

      await expectLater(provider.importWalletForAccountLink(_phraseB),
          throwsA(isA<UnsavedRecoveryPhraseException>()));
      expect(storage.values['cached_mnemonic'], _phraseA);

      // Re-entering this device's own phrase does not prove a separate copy.
      expect(await provider.importWalletForAccountLink(_phraseA), walletA);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(requiredKey(walletA)), isTrue);
      expect(prefs.getBool(savedKey(walletA)), isNot(true));
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
      await expectLater(
        provider.createWalletForAccountLink(),
        throwsA(isA<UnsavedRecoveryPhraseException>()),
      );

      WalletProvider.resetMnemonicCacheIntentForTesting();
      storage.phrase(_phraseA, daysOld: 8);
      final restarted = await start();
      expect(storage.values['cached_mnemonic'], _phraseA);
      expect(restarted.hasSigner, isTrue);

      await restarted.markMnemonicBackedUp(walletAddress: walletA);
      WalletProvider.resetMnemonicCacheIntentForTesting();
      storage.phrase(_phraseA, daysOld: 8);
      await start();
      expect(storage.values['cached_mnemonic'], isNull);
    });

    test('a typed phrase from an empty store is marked saved', () async {
      signIn('A');
      final provider = _Wallet();
      addTearDown(provider.dispose);

      expect(await provider.importWalletForAccountLink(_phraseB), walletB);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(savedKey(walletB)), isTrue);
      expect(prefs.getBool(requiredKey(walletB)), isFalse);
    });
  });

  group('the phrase of another wallet', () {
    test('is not given out as the phrase of the wallet asked for', () async {
      storage.phrase(_phraseA, daysOld: 1);
      final provider = _Wallet()..setCurrentWalletAddressForTesting(walletB);
      addTearDown(provider.dispose);

      await expectLater(
        provider.readCachedMnemonicForWallet(walletB),
        throwsA(isA<WalletRecoveryPhraseWalletMismatchException>()
            .having((e) => e.walletAddress, 'walletAddress', walletA)),
      );
      expect(await provider.readCachedMnemonicForWallet(walletA), _phraseA);
    });

    test('never marks the current wallet as saved', () async {
      storage.phrase(_phraseA, daysOld: 1);
      final provider = _Wallet()..setCurrentWalletAddressForTesting(walletB);
      addTearDown(provider.dispose);

      await expectLater(provider.markMnemonicBackedUp(),
          throwsA(isA<WalletRecoveryPhraseWalletMismatchException>()));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(savedKey(walletB)), isNull);
      expect(prefs.getBool(savedKey(walletA)), isNull);
    });

    test('encrypted backup refuses another wallet phrase before upload',
        () async {
      storage.phrase(_phraseA, daysOld: 1);
      final provider = _Wallet()..setCurrentWalletAddressForTesting(walletB);
      addTearDown(provider.dispose);
      var uploads = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.method == 'PUT') uploads++;
        return http.Response('{}', 200);
      }));

      await expectLater(
        provider.createEncryptedWalletBackup(
          recoveryPassword: 'a-long-recovery-password',
          walletAddress: walletB,
        ),
        throwsA(isA<WalletRecoveryPhraseWalletMismatchException>()
            .having((error) => error.walletAddress, 'walletAddress', walletA)),
      );
      expect(uploads, 0);
    });

    test('nothing is marked as saved while no phrase can be read', () async {
      final provider = _Wallet()..setCurrentWalletAddressForTesting(walletA);
      addTearDown(provider.dispose);

      await expectLater(provider.markMnemonicBackedUp(),
          throwsA(isA<WalletRecoveryPhraseStorageException>()));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(savedKey(walletA)), isNull);
    });

    test(
      'passkey enrollment itself refuses a phrase for another wallet before registration options',
      () async {
        storage.phrase(_phraseA, daysOld: 1);
        final provider = _Wallet()..setCurrentWalletAddressForTesting(walletB);
        addTearDown(provider.dispose);
        var registrationOptions = 0;
        api.setHttpClient(MockClient((request) async {
          if (request.url.path.contains('passkey')) registrationOptions++;
          return http.Response('{}', 200);
        }));

        await expectLater(
          provider.enrollEncryptedWalletBackupPasskey(
            nickname: 'test passkey',
            walletAddress: walletB,
          ),
          throwsA(isA<WalletRecoveryPhraseWalletMismatchException>().having(
              (error) => error.walletAddress, 'walletAddress', walletA)),
        );
        expect(registrationOptions, 0);
      },
      skip: !kIsWeb || !AppConfig.isFeatureEnabled('walletBackupPasskeyWeb'),
    );
  });

  group('the stored phrase says whose it is', () {
    Future<StoredRecoveryPhrase?> read() {
      final provider = _Wallet();
      addTearDown(provider.dispose);
      return provider.readStoredRecoveryPhrase();
    }

    setUp(() => storage.phrase(_phraseA, daysOld: 1));

    test('offline it is still shown, with its wallet', () async {
      AccountSessionFixture.start(accountId: 'A');

      final stored = await read();

      expect(stored?.phrase, _phraseA);
      expect(stored?.walletAddress, walletA);
      expect(stored?.ofAnotherAccount, isFalse);
    });

    test('it belongs to the account whose session names the wallet', () async {
      AccountSessionFixture.start(accountId: 'A', wallet: walletA);
      expect((await read())?.ofAnotherAccount, isFalse);
    });

    test('another wallet in the session makes it another account\'s', () async {
      AccountSessionFixture.start(accountId: 'B', wallet: walletB);
      expect((await read())?.ofAnotherAccount, isTrue);
    });

    test('a session older than the link asks the server', () async {
      AccountSessionFixture.start(accountId: 'B');
      serveProfile('B', {'walletAddress': walletB});
      expect((await read())?.ofAnotherAccount, isTrue);

      serveProfile('B', {'walletAddress': walletA});
      expect((await read())?.ofAnotherAccount, isFalse);
    });

    test('a wallet the link step made for somebody else is theirs, offline too',
        () async {
      SharedPreferences.setMockInitialValues(
          {PreferenceKeys.linkWalletMadeForV1: '$walletA|A'});
      AccountSessionFixture.start(accountId: 'B');
      expect((await read())?.ofAnotherAccount, isTrue);

      AccountSessionFixture.start(accountId: 'A');
      expect((await read())?.ofAnotherAccount, isFalse);
    });
  });

  group('before a step deletes the phrase', () {
    late _Wallet provider;

    setUp(() {
      storage.phrase(_phraseA, daysOld: 1);
      provider = _Wallet()..setCurrentWalletAddressForTesting(walletA);
      addTearDown(provider.dispose);
    });

    test('an unsaved one is named', () async {
      final risk = await provider.getCachedMnemonicDeletionRisk();
      expect(risk.mayBeLost, isTrue);
      expect(risk.walletAddress, walletA);
    });

    test('a saved one asks nothing', () async {
      await provider.markMnemonicBackedUp();
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);
    });

    test('phrase backup confirmation needs a readable phrase and saved mark',
        () async {
      expect(await provider.isMnemonicBackupConfirmed(), isFalse);
      await provider.markMnemonicBackedUp();
      expect(await provider.isMnemonicBackupConfirmed(), isTrue);

      storage.unreadable = true;
      expect(await provider.isMnemonicBackupConfirmed(), isFalse);
    });

    for (final (name, failRequired) in <(String, bool)>[
      ('required mark', true),
      ('saved mark', false),
    ]) {
      test('a refused $name write restores live and cold marks', () async {
        final requiredPreference = 'flutter.${requiredKey(walletA)}';
        final savedPreference = 'flutter.${savedKey(walletA)}';
        final store = _FalseOncePreferenceStore(
          initialValues: <String, Object>{
            requiredPreference: true,
            savedPreference: false,
          },
          failKey: failRequired ? requiredPreference : savedPreference,
          failValue: failRequired ? false : true,
        );
        SharedPreferencesStorePlatform.instance = store;

        expect(await provider.markMnemonicBackedUp(), isFalse);
        final live = await SharedPreferences.getInstance();
        expect(live.getBool(requiredKey(walletA)), isTrue);
        expect(live.getBool(savedKey(walletA)), isFalse);
        expect(await provider.isMnemonicBackupConfirmed(), isFalse);

        final persisted = await store.getAll();
        SharedPreferences.setMockInitialValues(<String, Object>{
          for (final MapEntry(key: key, value: value) in persisted.entries)
            if (key.startsWith('flutter.')) key.substring(8): value,
        });
        final cold = _Wallet()..setCurrentWalletAddressForTesting(walletA);
        addTearDown(cold.dispose);
        expect(await cold.isMnemonicBackupConfirmed(), isFalse);
        final coldPrefs = await SharedPreferences.getInstance();
        expect(coldPrefs.getBool(requiredKey(walletA)), isTrue);
        expect(coldPrefs.getBool(savedKey(walletA)), isFalse);
      });
    }

    test('the same phrase in its place loses nothing', () async {
      expect(
        (await provider.getCachedMnemonicDeletionRisk(replacedBy: walletA))
            .mayBeLost,
        isFalse,
      );
      expect(
        (await provider.getCachedMnemonicDeletionRisk(replacedBy: walletB))
            .mayBeLost,
        isTrue,
      );
    });

    test('a store that cannot be read counts as not saved', () async {
      storage.unreadable = true;
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
    });

    test('a device without any phrase asks nothing', () async {
      storage.values.clear();
      WalletProvider.resetMnemonicCacheIntentForTesting();
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);
    });

    test('an unreadable store on a walletless device asks nothing', () async {
      final fresh = _Wallet();
      addTearDown(fresh.dispose);
      storage.unreadable = true;

      expect((await fresh.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);
    });

    test('an unreadable store with a link creation record asks', () async {
      final fresh = _Wallet();
      addTearDown(fresh.dispose);
      SharedPreferences.setMockInitialValues(
          {PreferenceKeys.linkWalletMadeForV1: '$walletA|A'});
      storage.unreadable = true;

      expect((await fresh.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
    });

    test('an unreadable store with a required mark asks', () async {
      final fresh = _Wallet();
      addTearDown(fresh.dispose);
      SharedPreferences.setMockInitialValues({requiredKey(walletA): true});
      storage.unreadable = true;

      expect((await fresh.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
    });

    test('an unreadable store with persisted wallet identity asks', () async {
      final fresh = _Wallet();
      addTearDown(fresh.dispose);
      SharedPreferences.setMockInitialValues({'wallet_address': walletA});
      storage.unreadable = true;

      expect((await fresh.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
    });

    test('a first backup refresh stays unresolved while it is pending',
        () async {
      provider.setEncryptedWalletBackupDefinitionForTesting(
        EncryptedWalletBackupDefinition(
          walletAddress: walletA,
          version: 1,
          kdfName: 'argon2id',
          kdfParams: const <String, dynamic>{},
          salt: 'salt',
          wrappedDekNonce: 'nonce',
          wrappedDekCiphertext: 'ciphertext',
          mnemonicNonce: 'mnemonic-nonce',
          mnemonicCiphertext: 'mnemonic-ciphertext',
        ),
      );
      var started = false;
      final response = Completer<http.Response>();
      api.setHttpClient(MockClient((_) {
        started = true;
        return response.future;
      }));
      final retry =
          provider.refreshEncryptedWalletBackupStatus(walletAddress: walletA);
      await Future<void>.delayed(Duration.zero);
      expect(started, isTrue);
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
      expect(
        await provider.getEncryptedWalletBackup(walletAddress: walletA),
        isNotNull,
      );

      response.complete(http.Response('{}', 404));
      await retry;
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);
    });

    test('a first matching answer clears risk only after it settles', () async {
      provider.setEncryptedWalletBackupDefinitionForTesting(
        EncryptedWalletBackupDefinition(
          walletAddress: walletA,
          version: 1,
          kdfName: 'argon2id',
          kdfParams: const <String, dynamic>{},
          salt: 'salt',
          wrappedDekNonce: 'nonce',
          wrappedDekCiphertext: 'ciphertext',
          mnemonicNonce: 'mnemonic-nonce',
          mnemonicCiphertext: 'mnemonic-ciphertext',
        ),
      );
      var started = false;
      final response = Completer<http.Response>();
      api.setHttpClient(MockClient((_) {
        started = true;
        return response.future;
      }));

      final retry =
          provider.refreshEncryptedWalletBackupStatus(walletAddress: walletA);
      await Future<void>.delayed(Duration.zero);
      expect(started, isTrue);
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isTrue);

      response.complete(http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'walletAddress': walletA,
            'version': 1,
            'kdfName': 'argon2id',
            'kdfParams': <String, Object>{},
            'salt': 'salt',
            'wrappedDekNonce': 'nonce',
            'wrappedDekCiphertext': 'ciphertext',
            'mnemonicNonce': 'mnemonic-nonce',
            'mnemonicCiphertext': 'mnemonic-ciphertext',
          },
        }),
        200,
      ));
      await retry;

      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);
    });

    test('a manually saved phrase stays saved during a pending refresh',
        () async {
      provider.setEncryptedWalletBackupDefinitionForTesting(
        EncryptedWalletBackupDefinition(
          walletAddress: walletA,
          version: 1,
          kdfName: 'argon2id',
          kdfParams: const <String, dynamic>{},
          salt: 'salt',
          wrappedDekNonce: 'nonce',
          wrappedDekCiphertext: 'ciphertext',
          mnemonicNonce: 'mnemonic-nonce',
          mnemonicCiphertext: 'mnemonic-ciphertext',
        ),
      );
      await provider.markMnemonicBackedUp();
      var started = false;
      final response = Completer<http.Response>();
      api.setHttpClient(MockClient((_) {
        started = true;
        return response.future;
      }));
      final refresh =
          provider.refreshEncryptedWalletBackupStatus(walletAddress: walletA);
      await Future<void>.delayed(Duration.zero);
      expect(started, isTrue);
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);
      response.complete(http.Response('{}', 404));
      await refresh;
      expect(
          (await provider.getCachedMnemonicDeletionRisk()).mayBeLost, isFalse);
    });
  });
}
