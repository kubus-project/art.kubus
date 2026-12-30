import 'dart:async';

import 'package:flutter/services.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/services/pin_hashing.dart' show PinVerifyOutcome;
import 'package:art_kubus/services/security/pin_auth_service.dart';
import 'package:art_kubus/services/security/pin_management.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Reads the plugin's platform store behind the preferences cache.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

const MethodChannel _secureStorage =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
}

class _HeldDerivationService extends SolanaWalletService {
  bool holdNextDerivation = false;
  final Completer<void> derivationStarted = Completer<void>();
  final Completer<void> releaseDerivation = Completer<void>();

  @override
  Future<DerivedKeyPairResult> derivePreferredKeyPair(
    String mnemonic, {
    List<int> accountCandidates = const [0],
    List<int> changeCandidates = const [0],
    bool includeLegacy = false,
    Duration scoreTimeout = const Duration(milliseconds: 900),
  }) async {
    if (holdNextDerivation) {
      holdNextDerivation = false;
      derivationStarted.complete();
      await releaseDerivation.future;
    }
    return super.derivePreferredKeyPair(
      mnemonic,
      accountCandidates: accountCandidates,
      changeCandidates: changeCandidates,
      includeLegacy: includeLegacy,
      scoreTimeout: scoreTimeout,
    );
  }
}

class _CachedRestoreRaceWallet extends WalletProvider {
  _CachedRestoreRaceWallet(SolanaWalletService service)
      : super(solanaWalletService: service, deferInit: true);

  int importCalls = 0;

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
    importCalls += 1;
    return preDerived?.address ?? '';
  }
}

class _WalletPinStorage implements PinStoragePort, LocalSecurityCleanupPort {
  _WalletPinStorage(this.wallet);

  final WalletProvider wallet;

  @override
  Future<bool> hasPin() => wallet.hasPinOrThrow();

  @override
  Future<void> setPin(String pin) => wallet.setPin(pin);

  @override
  Future<void> clearPin() => wallet.clearPin();

  @override
  Future<bool> matchesPin(String pin) => wallet.matchesStoredPin(pin);

  @override
  Future<bool> retryOwedLocalSecurityCleanup() =>
      wallet.retryOwedLocalSecurityCleanup();
}

class _AllowPinChangeGate implements PinGatePort {
  int calls = 0;

  @override
  Future<bool> requireSensitiveActionVerification() async {
    calls += 1;
    return true;
  }

  @override
  Future<void> reloadSettings() async {}
}

/// A disconnect that stands still before it has cleared any identity.
class _HeldDisconnect extends _Wallet {
  final Completer<void> reached = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<void> clearExternalSigner({bool notify = true}) async {
    if (!reached.isCompleted) reached.complete();
    await release.future;
  }
}

/// In-memory stand-in for the platform secure storage. [failingDeletes] is the
/// number of upcoming delete calls that throw before deletes succeed again;
/// use a large value to make deletion fail permanently.
class _FakeSecureStorage {
  final Map<String, String> values = <String, String>{};
  int failingDeletes = 0;
  bool holdCachedMnemonicWrite = false;
  bool holdPinHashWrite = false;
  bool markLocalSecurityPurgeOwedOnPinWrite = false;
  String? failingWriteKey;
  int failingWrites = 0;
  String? failingDeleteKey;
  final Completer<void> cachedMnemonicWriteStarted = Completer<void>();
  final Completer<void> releaseCachedMnemonicWrite = Completer<void>();
  final Completer<void> cachedMnemonicWriteCompleted = Completer<void>();
  final Completer<void> pinHashWriteStarted = Completer<void>();
  final Completer<void> releasePinHashWrite = Completer<void>();
  int cachedMnemonicWritesCompleted = 0;
  int cachedMnemonicWriteCount = 0;
  final List<String> readKeys = <String>[];

  /// Number of upcoming reads that throw; a large value makes reads fail.
  int failingReads = 0;
  final List<String> deleteKeys = <String>[];

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async {
      final args = (call.arguments as Map?) ?? const {};
      final key = args['key'] as String?;
      switch (call.method) {
        case 'read':
          readKeys.add(key!);
          if (failingReads > 0) {
            failingReads--;
            throw PlatformException(code: 'unavailable', message: 'locked');
          }
          return values[key];
        case 'write':
          if (failingWrites > 0 && key == failingWriteKey) {
            failingWrites--;
            throw PlatformException(code: 'unavailable', message: 'locked');
          }
          if (key == 'cached_mnemonic' && holdCachedMnemonicWrite) {
            if (!cachedMnemonicWriteStarted.isCompleted) {
              cachedMnemonicWriteStarted.complete();
            }
            await releaseCachedMnemonicWrite.future;
          }
          if (key == 'app_pin_hash' && holdPinHashWrite) {
            if (!pinHashWriteStarted.isCompleted) {
              pinHashWriteStarted.complete();
            }
            await releasePinHashWrite.future;
          }
          values[key!] = args['value'] as String;
          if (key == 'app_pin_hash' && markLocalSecurityPurgeOwedOnPinWrite) {
            markLocalSecurityPurgeOwedOnPinWrite = false;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool(WalletProvider.localSecurityPurgeOwedKey, true);
          }
          if (key == 'cached_mnemonic') {
            cachedMnemonicWriteCount++;
            if (holdCachedMnemonicWrite) cachedMnemonicWritesCompleted++;
            if (!cachedMnemonicWriteCompleted.isCompleted) {
              cachedMnemonicWriteCompleted.complete();
            }
          }
          return null;
        case 'delete':
          deleteKeys.add(key!);
          if (failingDeletes > 0 &&
              (failingDeleteKey == null || key == failingDeleteKey)) {
            failingDeletes--;
            throw PlatformException(code: 'unavailable', message: 'locked');
          }
          values.remove(key);
          return null;
      }
      return null;
    });
  }

  void uninstall() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, null);
  }
}

/// Notices when [mark] is taken away, even if it is written again later.
class _WatchedStore extends InMemorySharedPreferencesStore {
  _WatchedStore(this.mark) : super.empty();
  final String mark;
  bool gone = false;

  @override
  Future<bool> remove(String key) {
    if (key == mark) gone = true;
    return super.remove(key);
  }

  @override
  Future<bool> clear() {
    gone = true;
    return super.clear();
  }

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) {
    gone = true;
    return super.clearWithParameters(parameters);
  }
}

class _RefuseMarkerRemovalStore extends InMemorySharedPreferencesStore {
  _RefuseMarkerRemovalStore(this.marker, {this.refusals = 0}) : super.empty();

  final String marker;
  int refusals;

  @override
  Future<bool> remove(String key) {
    final normalizedKey =
        key.startsWith('flutter.') ? key.substring('flutter.'.length) : key;
    final normalizedMarker = marker.startsWith('flutter.')
        ? marker.substring('flutter.'.length)
        : marker;
    if (normalizedKey == normalizedMarker && refusals > 0) {
      refusals -= 1;
      return Future<bool>.value(false);
    }
    return super.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeSecureStorage storage;
  late _Wallet wallet;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    WalletProvider.resetMnemonicCacheIntentForTesting();
    storage = _FakeSecureStorage()..install();
    wallet = _Wallet();
  });

  tearDown(() {
    wallet.dispose();
    storage.uninstall();
  });

  Future<void> waitForPurge(SharedPreferences prefs) async {
    for (var i = 0;
        i < 32 &&
            (storage.values.containsKey('cached_mnemonic') ||
                prefs.getBool('pending_mnemonic_purge') == true);
        i++) {
      await Future<void>.value();
    }
    expect(storage.values, isEmpty);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  }

  Future<void> waitForPhrase(String phrase, SharedPreferences prefs) async {
    for (var i = 0;
        i < 32 &&
            (storage.values['cached_mnemonic'] != phrase ||
                prefs.getBool('pending_mnemonic_purge') == true);
        i++) {
      await Future<void>.value();
    }
    expect(storage.values['cached_mnemonic'], phrase);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  }

  Future<void> flushStorageMicrotasks() async {
    for (var i = 0; i < 32; i++) {
      await Future<void>.value();
    }
  }

  test('clearCachedMnemonic returns true and removes both keys on success',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.values['cached_mnemonic_ts'] = '1';

    expect(await wallet.clearCachedMnemonic(), isTrue);
    expect(storage.values, isEmpty);
  });

  test('the app PIN store treats a refused attempt count as a storage error',
      () async {
    await wallet.setPin('1234');
    storage.failingWriteKey = PinAuthService.failedAttemptsKey;
    storage.failingWrites = 1;

    final result = await wallet.verifyPinDetailed('0000');

    expect(result.outcome, PinVerifyOutcome.error);
    expect(
        storage.values.containsKey(PinAuthService.failedAttemptsKey), isFalse);
  });

  test('clearCachedMnemonic retries once after a failed delete', () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.failingDeletes = 1;

    expect(await wallet.clearCachedMnemonic(), isTrue);
    expect(storage.values.containsKey('cached_mnemonic'), isFalse);
  });

  test('clearCachedMnemonic reports false when deletion keeps failing',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.failingDeletes = 1000;

    expect(await wallet.clearCachedMnemonic(), isFalse);
    expect(
      storage.deleteKeys.where((k) => k == 'cached_mnemonic').length,
      2,
      reason: 'one attempt plus exactly one retry',
    );
    expect(storage.values['cached_mnemonic'], 'phrase');
  });

  test('a new wallet waits for counter cleanup and survives PIN setup/restart',
      () async {
    await wallet.setPin('1234');
    storage.failingDeleteKey = PinAuthService.lockoutUntilMsKey;
    storage.failingDeletes = 1;
    await SettingsService.logout(
      walletProvider: wallet,
      backendApi: BackendApiService(),
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(storage.values.containsKey(PinAuthService.pinHashKey), isTrue,
        reason: 'the hash stays until every counter is cleared');
    expect(await wallet.matchesStoredPin('1234'), isTrue);

    storage.failingDeletes = 1000;
    final importPhrase = SolanaWalletService().generateMnemonic();
    await expectLater(
      wallet.createWallet(syncBackend: false),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    await expectLater(
      wallet.importWalletFromMnemonic(importPhrase, syncBackend: false),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    await expectLater(
      wallet.createWalletForAccountLink(),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    await expectLater(
      wallet.importWalletForAccountLink(importPhrase),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    expect(wallet.currentWalletAddress, isNull);
    expect(wallet.hasSigner, isFalse);
    expect(storage.values, isEmpty,
        reason: 'the refused cleanup must stop before a phrase is written');

    storage.failingDeletes = 0;
    final address = await wallet.createWalletForAccountLink();
    expect(address, isNotEmpty);
    final phrase = await wallet.readCachedMnemonic();
    expect(phrase, isNotEmpty);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);

    await wallet.setPin('5678');
    WalletProvider.resetMnemonicCacheIntentForTesting();
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), phrase);
    expect(await restarted.matchesStoredPin('5678'), isTrue);
  });

  test('a refused cleanup marker removal blocks PIN setup until confirmed',
      () async {
    final store = _RefuseMarkerRemovalStore(
      'flutter.${WalletProvider.localSecurityPurgeOwedKey}',
      // Every try is refused until the test allows it: the provider also
      // retries by itself when it starts.
      refusals: 1000,
    );
    SharedPreferencesStorePlatform.instance = store;
    // The provider is created in setUp. Recreate it after swapping the store so
    // any captured preference handle uses the refusing platform too.
    wallet.dispose();
    wallet = _Wallet();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WalletProvider.localSecurityPurgeOwedKey, true);

    expect(await wallet.retryOwedLocalSecurityCleanup(), isFalse);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    await expectLater(
      wallet.setPin('1234'),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    expect(await wallet.hasStoredPinOrThrow(), isFalse);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);

    store.refusals = 0;
    await wallet.setPin('1234');
    await prefs.reload();
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);
    expect(await wallet.matchesStoredPin('1234'), isTrue);
  });

  test('a refused marker removal after PIN persistence reloads and rolls back',
      () async {
    final store = _RefuseMarkerRemovalStore(
      'flutter.${WalletProvider.localSecurityPurgeOwedKey}',
      refusals: 1,
    );
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    storage.markLocalSecurityPurgeOwedOnPinWrite = true;

    await expectLater(
      wallet.setPin('1234'),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(await wallet.hasStoredPinOrThrow(), isFalse);

    store.refusals = 0;
    await wallet.setPin('1234');
    await prefs.reload();
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);
    expect(await wallet.matchesStoredPin('1234'), isTrue);
  });

  test('a refused phrase purge marker blocks new wallets until restart-safe',
      () async {
    final store = _RefuseMarkerRemovalStore(
      'flutter.${WalletProvider.pendingMnemonicPurgeKey}',
      refusals: 1000,
    );
    SharedPreferencesStorePlatform.instance = store;
    wallet.dispose();
    wallet = _Wallet();
    storage.values['cached_mnemonic'] = 'previous phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    final prefs = await SharedPreferences.getInstance();

    await SettingsService.logout(
      walletProvider: wallet,
      backendApi: BackendApiService(),
      endBrowserSession: false,
    );
    await prefs.reload();
    expect(prefs.getBool(WalletProvider.pendingMnemonicPurgeKey), isTrue);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);

    final importPhrase = SolanaWalletService().generateMnemonic();
    final writesBefore = storage.cachedMnemonicWriteCount;
    await expectLater(
      wallet.createWallet(syncBackend: false),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    await expectLater(
      wallet.importWalletFromMnemonic(importPhrase, syncBackend: false),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    await expectLater(
      wallet.createWalletForAccountLink(),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    await expectLater(
      wallet.importWalletForAccountLink(importPhrase),
      throwsA(isA<LocalSecurityCleanupPendingException>()),
    );
    expect(wallet.currentWalletAddress, isNull);
    expect(wallet.hasSigner, isFalse);
    expect(storage.cachedMnemonicWriteCount, writesBefore);

    store.refusals = 0;
    final newAddress = await wallet.createWallet(syncBackend: false);
    expect(newAddress, isNotEmpty);
    final newPhrase = await wallet.readCachedMnemonic();
    expect(newPhrase, isNotEmpty);
    await prefs.reload();
    expect(prefs.getBool(WalletProvider.pendingMnemonicPurgeKey), isNull);

    WalletProvider.resetMnemonicCacheIntentForTesting();
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    await restarted.loadCachedWalletForTesting();
    expect(await restarted.readCachedMnemonic(), newPhrase);
  });

  test('Clear PIN retries counter cleanup before turning off the lock',
      () async {
    await wallet.setPin('1234');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('requirePin', true);
    await prefs.setBool('biometricAuth', true);
    await prefs.setBool('useBiometricsOnUnlock', true);
    storage.values[PinAuthService.failedAttemptsKey] = '2';
    storage.values[PinAuthService.lockoutUntilMsKey] = '1760000001000';
    storage.values[PinAuthService.lockoutWrittenMsKey] = '1760000000000';
    storage.values[PinAuthService.lockoutStageKey] = '1';
    storage.failingDeleteKey = PinAuthService.lockoutUntilMsKey;
    storage.failingDeletes = 1;

    final management = PinManagement.withPorts(
      storage: _WalletPinStorage(wallet),
      gate: _AllowPinChangeGate(),
    );
    final refused = await management.removePin();
    expect(refused.outcome, PinManagementOutcome.storageFailed);
    expect(await wallet.matchesStoredPin('1234'), isTrue);
    expect(prefs.getBool('requirePin'), isTrue);
    expect(prefs.getBool('biometricAuth'), isTrue);
    expect(storage.values,
        containsPair(PinAuthService.lockoutUntilMsKey, '1760000001000'));

    final retry = await management.removePin();
    expect(retry.isSuccess, isTrue);
    expect(await wallet.hasStoredPinOrThrow(), isFalse);
    for (final key in <String>[
      PinAuthService.failedAttemptsKey,
      PinAuthService.lockoutUntilMsKey,
      PinAuthService.lockoutWrittenMsKey,
      PinAuthService.lockoutStageKey,
    ]) {
      expect(storage.values.containsKey(key), isFalse);
    }
    await prefs.reload();
    expect(prefs.getBool('requirePin'), isFalse);
    expect(prefs.getBool('biometricAuth'), isFalse);
  });

  test('logout with a failed purge persists a pending purge flag', () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.failingDeletes = 1000;

    await wallet.disconnectWallet(preserveAuthenticatedWallet: false);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);
  });

  test('logout with a successful purge leaves no pending flag', () async {
    storage.values['cached_mnemonic'] = 'phrase';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pending_mnemonic_purge', true);

    await wallet.disconnectWallet(preserveAuthenticatedWallet: false);

    expect(storage.values.containsKey('cached_mnemonic'), isFalse);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  });

  test('disconnect clears wallet identity while a phrase write never returns',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wallet_address', 'wallet-before-disconnect');
    await prefs.setString('walletAddress', 'wallet-before-disconnect');
    await prefs.setString('wallet', 'wallet-before-disconnect');
    await prefs.setBool('has_wallet', true);
    storage.holdCachedMnemonicWrite = true;

    final write = wallet.cacheMnemonicForTesting('late phrase');
    await storage.cachedMnemonicWriteStarted.future;
    await wallet.disconnectWallet(preserveAuthenticatedWallet: false).timeout(
          const Duration(seconds: 6),
        );
    await write.timeout(const Duration(seconds: 2));

    expect(prefs.getString('wallet_address'), isNull);
    expect(prefs.getString('walletAddress'), isNull);
    expect(prefs.getString('wallet'), isNull);
    expect(prefs.getBool('has_wallet'), isNull);
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);

    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    await restarted.loadCachedWalletForTesting().timeout(
          const Duration(seconds: 3),
        );
    expect(restarted.currentWalletAddress, isNull);
    expect(await restarted.readCachedMnemonic(), isNull);

    // Let the held platform call finish only after the restart check. Its late
    // value must still be purged instead of becoming restorable.
    storage.releaseCachedMnemonicWrite.complete();
    await storage.cachedMnemonicWriteCompleted.future;
    await restarted.loadCachedWalletForTesting().timeout(
          const Duration(seconds: 3),
        );
    await waitForPurge(prefs);
    expect(restarted.currentWalletAddress, isNull);
  });

  test('an app closed halfway through a disconnect does not bring it back',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    final held = _HeldDisconnect();
    addTearDown(held.dispose);
    final leaving = held.disconnectWallet(preserveAuthenticatedWallet: false);
    await held.reached.future;

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), isNull);
    expect(storage.values.containsKey('cached_mnemonic'), isFalse);

    held.release.complete();
    await leaving;
  });

  test('a late phrase write is removed after disconnect', () async {
    storage.holdCachedMnemonicWrite = true;
    final write = wallet.cacheMnemonicForTesting('late phrase');
    await storage.cachedMnemonicWriteStarted.future;
    await write.timeout(const Duration(seconds: 2));
    await wallet.disconnectWallet(preserveAuthenticatedWallet: false).timeout(
          const Duration(seconds: 6),
        );

    storage.releaseCachedMnemonicWrite.complete();
    await storage.cachedMnemonicWriteCompleted.future;
    await wallet.loadCachedWalletForTesting().timeout(
          const Duration(seconds: 3),
        );
    final prefs = await SharedPreferences.getInstance();
    await waitForPurge(prefs);

    expect(await wallet.readCachedMnemonic(), isNull);
  });

  test('cancelled import keeps a failed disconnect purge after a late write',
      () async {
    const oldPhrase = 'older maple river';
    storage.values['cached_mnemonic'] = oldPhrase;
    storage.values['cached_mnemonic_ts'] =
        DateTime.now().millisecondsSinceEpoch.toString();
    expect(await wallet.readCachedMnemonic(), oldPhrase);

    storage.holdCachedMnemonicWrite = true;
    final lateWrite = wallet.cacheMnemonicForTesting('stale amber field');
    await storage.cachedMnemonicWriteStarted.future;
    await lateWrite.timeout(const Duration(seconds: 2));

    storage.failingDeletes = 1000;
    await wallet.disconnectWallet(preserveAuthenticatedWallet: false);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);

    try {
      await wallet.cancelMnemonicImportForTesting();
    } on Exception {
      // The cancellation restored the desired empty state; secure deletion is
      // still failing, so the existing durable marker remains authoritative.
    }
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);

    storage.failingDeletes = 0;
    storage.releaseCachedMnemonicWrite.complete();
    await storage.cachedMnemonicWriteCompleted.future;
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), isNull);
    await waitForPurge(prefs);
    await restarted.loadCachedWalletForTesting();
    expect(restarted.currentWalletAddress, isNull);
  });

  test('a timed-out rollback write restores the prior phrase after restart',
      () async {
    const priorPhrase = 'prior cedar stone';
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    storage.values['cached_mnemonic'] = priorPhrase;
    storage.values['cached_mnemonic_ts'] = timestamp;
    expect(await wallet.readCachedMnemonic(), priorPhrase);

    storage.holdCachedMnemonicWrite = true;
    final newWrite = wallet.cacheMnemonicForTesting('new silver cloud');
    await storage.cachedMnemonicWriteStarted.future;
    await newWrite.timeout(const Duration(seconds: 2));
    await expectLater(
      wallet.restoreCachedMnemonicForTesting(priorPhrase, timestamp),
      throwsA(isA<TimeoutException>()),
    );

    // The mark means "erase at the next start". A phrase being restored must
    // never carry it.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
    storage.releaseCachedMnemonicWrite.complete();
    await storage.cachedMnemonicWriteCompleted.future;
    await flushStorageMicrotasks();
    expect(storage.cachedMnemonicWritesCompleted, greaterThanOrEqualTo(2));
    await waitForPhrase(priorPhrase, prefs);

    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), priorPhrase);
  });

  test('an app closed while a phrase is being saved keeps that phrase',
      () async {
    storage.holdCachedMnemonicWrite = true;
    final write = wallet.cacheMnemonicForTesting('only copy of this phrase');
    await storage.cachedMnemonicWriteStarted.future;
    await write.timeout(const Duration(seconds: 2));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);

    // The app closes: everything it knew is gone, the platform still finishes
    // the save it was given.
    storage.values['cached_mnemonic'] = 'only copy of this phrase';
    WalletProvider.resetMnemonicCacheIntentForTesting();
    final restarted = _Wallet();
    addTearDown(restarted.dispose);

    expect(await restarted.readCachedMnemonic(), 'only copy of this phrase');
    expect(storage.values['cached_mnemonic'], 'only copy of this phrase');
    storage.releaseCachedMnemonicWrite.complete();
    await storage.cachedMnemonicWriteCompleted.future;
    await flushStorageMicrotasks();
    expect(await restarted.readCachedMnemonic(), 'only copy of this phrase');
  });

  test('a deletion still owed is done before a new phrase is saved', () async {
    storage.values['cached_mnemonic'] = 'old phrase';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pending_mnemonic_purge', true);
    storage.holdCachedMnemonicWrite = true;

    final saving = wallet.cacheMnemonicForTesting('new phrase');
    await storage.cachedMnemonicWriteStarted.future;
    expect(storage.values.containsKey('cached_mnemonic'), isFalse);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull,
        reason: 'closed from here on, the next start must keep the new phrase');

    storage.releaseCachedMnemonicWrite.complete();
    await saving;
    WalletProvider.resetMnemonicCacheIntentForTesting();
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), 'new phrase');
  });

  test('an app closed while a cancelled import restores keeps the old phrase',
      () async {
    storage.values['cached_mnemonic'] = 'earlier phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    storage.holdCachedMnemonicWrite = true;
    await expectLater(
      wallet.restoreCachedMnemonicForTesting('earlier phrase', '1'),
      throwsA(isA<TimeoutException>()),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);

    WalletProvider.resetMnemonicCacheIntentForTesting();
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), 'earlier phrase');
    storage.releaseCachedMnemonicWrite.complete();
  });

  test('a late storage call deletes nothing the app was not told to delete',
      () async {
    storage.holdCachedMnemonicWrite = true;
    final write = wallet.cacheMnemonicForTesting('kept phrase');
    await storage.cachedMnemonicWriteStarted.future;
    await write.timeout(const Duration(seconds: 2));

    // After a restart the app has not read the phrase yet.
    WalletProvider.resetMnemonicCacheIntentForTesting();
    storage.releaseCachedMnemonicWrite.complete();
    await storage.cachedMnemonicWriteCompleted.future;
    await flushStorageMicrotasks();

    expect(storage.deleteKeys, isEmpty);
    expect(storage.values['cached_mnemonic'], 'kept phrase');
  });

  test('a completed import replaces a failed purge across restart', () async {
    storage.values['cached_mnemonic'] = 'old copper bird';
    storage.values['cached_mnemonic_ts'] =
        DateTime.now().millisecondsSinceEpoch.toString();
    storage.failingDeletes = 1000;
    await wallet.disconnectWallet(preserveAuthenticatedWallet: false);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);

    storage.failingDeletes = 0;
    await wallet.cacheMnemonicForTesting('fresh quiet garden');
    expect(storage.values['cached_mnemonic'], 'fresh quiet garden');
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);

    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), 'fresh quiet garden');
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  });

  test('a failed sign-out purge keeps security until restart retries it',
      () async {
    storage.values['cached_mnemonic'] = 'old phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    await wallet.setPin('1234');
    storage.failingDeletes = 1000;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('requirePin', true);
    await prefs.setBool('biometricAuth', true);
    await prefs.setBool('useBiometricsOnUnlock', true);

    await SettingsService.logout(
      walletProvider: wallet,
      backendApi: BackendApiService(),
    );

    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(prefs.getBool('requirePin'), isNull);
    expect(prefs.getBool('biometricAuth'), isNull);
    expect(prefs.getBool('useBiometricsOnUnlock'), isNull);
    expect(await wallet.matchesStoredPin('1234'), isTrue);
    expect(storage.values['cached_mnemonic'], 'old phrase');

    WalletProvider.resetMnemonicCacheIntentForTesting();
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    storage.failingDeletes = 0;

    expect(await restarted.readCachedMnemonic(), isNull);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);
    expect(prefs.getBool('requirePin'), isNull);
    expect(prefs.getBool('biometricAuth'), isNull);
    expect(prefs.getBool('useBiometricsOnUnlock'), isNull);
    expect(await restarted.hasPinOrThrow(), isFalse);
  });

  test('an owed cleanup means no app PIN for locks or account actions',
      () async {
    storage.values['cached_mnemonic'] = 'kept phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    await wallet.setPin('1234');
    storage.failingDeletes = 1000;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('requirePin', true);

    await SettingsService.logout(
      walletProvider: wallet,
      backendApi: BackendApiService(),
    );

    final gate = SecurityGateProvider();
    final profile = ProfileProvider();
    final notifications = NotificationProvider();
    gate.bindDependencies(
      profileProvider: profile,
      walletProvider: wallet,
      notificationProvider: notifications,
    );
    addTearDown(gate.dispose);
    addTearDown(profile.dispose);
    addTearDown(notifications.dispose);
    await gate.reloadSettings();
    expect(await wallet.hasPinOrThrow(), isFalse);
    expect(await wallet.hasStoredPinOrThrow(), isTrue);
    expect(await gate.requireSensitiveActionVerification(), isTrue,
        reason: 'account actions must not request the retained phrase PIN');

    final removed = await PinManagement(wallet: wallet, gate: gate).removePin();
    expect(removed.outcome, PinManagementOutcome.localSecurityCleanupPending);
    expect(await wallet.matchesStoredPin('1234'), isTrue);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
  });

  test('app lock retries an owed phrase cleanup before setting a PIN',
      () async {
    storage.values['cached_mnemonic'] = 'old phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    await wallet.setPin('1234');
    storage.failingDeletes = 1000;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('requirePin', true);

    await SettingsService.logout(
      walletProvider: wallet,
      backendApi: BackendApiService(),
    );
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(prefs.getBool('requirePin'), isNull);

    final gate = _AllowPinChangeGate();
    final deletesBeforeBlockedAttempt =
        storage.deleteKeys.where((key) => key == 'cached_mnemonic').length;
    final blocked = await PinManagement.withPorts(
      storage: _WalletPinStorage(wallet),
      gate: gate,
    ).setOrReplacePin('5678', '5678');
    expect(
      blocked.outcome,
      PinManagementOutcome.localSecurityCleanupPending,
    );
    expect(gate.calls, 0,
        reason: 'cleanup is retried before asking for the old PIN');
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(await wallet.matchesStoredPin('1234'), isTrue);
    final deletesAfterBlockedAttempt =
        storage.deleteKeys.where((key) => key == 'cached_mnemonic').length;
    expect(deletesAfterBlockedAttempt, greaterThan(deletesBeforeBlockedAttempt),
        reason: 'Set PIN retries the already-authorized phrase deletion');

    storage.failingDeletes = 0;
    final deletesBeforeHealthyAttempt =
        storage.deleteKeys.where((key) => key == 'cached_mnemonic').length;
    final enabled = await PinManagement.withPorts(
      storage: _WalletPinStorage(wallet),
      gate: gate,
    ).setOrReplacePin('5678', '5678');
    expect(enabled.isSuccess, isTrue);
    final deletesAfterHealthyAttempt =
        storage.deleteKeys.where((key) => key == 'cached_mnemonic').length;
    expect(deletesAfterHealthyAttempt, greaterThan(deletesBeforeHealthyAttempt),
        reason: 'the next Set PIN retries and finishes cleanup itself');
    expect(gate.calls, 1);
    expect(await wallet.matchesStoredPin('5678'), isTrue);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);
    expect(prefs.getBool('requirePin'), isTrue);
  });

  test('PIN management keeps its replacement after counter cleanup fails',
      () async {
    storage.values['cached_mnemonic'] = 'old phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    await wallet.setPin('1234');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('requirePin', true);
    await prefs.setBool('biometricAuth', true);
    await prefs.setBool('useBiometricsOnUnlock', true);
    storage.markLocalSecurityPurgeOwedOnPinWrite = true;
    storage.failingDeleteKey = PinAuthService.lockoutUntilMsKey;
    storage.failingDeletes = 1;

    final result = await PinManagement.withPorts(
      storage: _WalletPinStorage(wallet),
      gate: _AllowPinChangeGate(),
    ).setOrReplacePin('5678', '5678');

    expect(result.isSuccess, isTrue);
    expect(result.cleanupFailed, isTrue);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);
    expect(prefs.getBool('requirePin'), isTrue);
    expect(prefs.getBool('biometricAuth'), isTrue);
    expect(prefs.getBool('useBiometricsOnUnlock'), isTrue);

    WalletProvider.resetMnemonicCacheIntentForTesting();
    final restarted = _Wallet();
    addTearDown(restarted.dispose);
    expect(await restarted.readCachedMnemonic(), 'old phrase',
        reason: 'the accepted replacement PIN protects the retained phrase');
    expect(await restarted.matchesStoredPin('5678'), isTrue);
  });

  test('PIN setup cannot lift cleanup after its account changes', () async {
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);
    AccountIdentity.setAccountKey('pin-setup-account-a');
    storage.holdPinHashWrite = true;
    storage.markLocalSecurityPurgeOwedOnPinWrite = true;
    final prefs = await SharedPreferences.getInstance();
    final gate = _AllowPinChangeGate();
    final setting = PinManagement.withPorts(
      storage: _WalletPinStorage(wallet),
      gate: gate,
    ).setOrReplacePin('1234', '1234');

    try {
      await storage.pinHashWriteStarted.future;
      AccountIdentity.setAccountKey('pin-setup-account-b');
      storage.releasePinHashWrite.complete();

      final result = await setting;
      expect(result.outcome, PinManagementOutcome.storageFailed);
      expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
      expect(await wallet.hasStoredPinOrThrow(), isFalse);
      expect(gate.calls, 1);
    } finally {
      if (!storage.releasePinHashWrite.isCompleted) {
        storage.releasePinHashWrite.complete();
      }
    }
  });

  for (final deletionFails in <bool>[false, true]) {
    test(
        'a cached derivation released after sign-out is discarded '
        '(deletion fails: $deletionFails)', () async {
      final service = _HeldDerivationService();
      final mnemonic = service.generateMnemonic();
      final derived = await service.derivePreferredKeyPair(mnemonic);
      storage.values['cached_mnemonic'] = mnemonic;
      storage.values['cached_mnemonic_ts'] =
          DateTime.now().millisecondsSinceEpoch.toString();
      if (deletionFails) storage.failingDeletes = 1000;
      BackendApiService().setPreferredWalletAddress(null, persist: false);

      final restoring = _CachedRestoreRaceWallet(service);
      addTearDown(restoring.dispose);
      service.holdNextDerivation = true;
      final restore = restoring.loadCachedWalletForTesting();

      try {
        await service.derivationStarted.future;
        await restoring.disconnectWallet(preserveAuthenticatedWallet: false);
        final writesBeforeRelease = storage.cachedMnemonicWriteCount;
        service.releaseDerivation.complete();
        await restore;

        final prefs = await SharedPreferences.getInstance();
        expect(restoring.currentWalletAddress, isNull);
        expect(restoring.hasActiveKeyPair, isFalse);
        expect(restoring.importCalls, 0,
            reason: 'stale startup work must not import or cache the phrase');
        expect(storage.cachedMnemonicWriteCount, writesBeforeRelease);
        expect(BackendApiService().preferredWalletAddress, isNull);
        expect(prefs.getString('wallet_address'), isNull);
        expect(prefs.getString('walletAddress'), isNull);
        expect(prefs.getString('wallet'), isNull);
        expect(prefs.getBool('has_wallet'), isNull);
        if (deletionFails) {
          expect(storage.values['cached_mnemonic'], mnemonic);
          expect(prefs.getBool(WalletProvider.pendingMnemonicPurgeKey), isTrue);
          expect(await restoring.readCachedMnemonic(), isNull);
        } else {
          expect(storage.values, isEmpty);
          expect(prefs.getBool(WalletProvider.pendingMnemonicPurgeKey), isNull);
        }
        expect(derived.address, isNotEmpty);
      } finally {
        if (!service.releaseDerivation.isCompleted) {
          service.releaseDerivation.complete();
        }
      }
    });
  }

  test('startup with a pending purge deletes the phrase and does not import',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pending_mnemonic_purge', true);

    await wallet.loadCachedWalletForTesting();

    expect(storage.values, isEmpty);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
    expect(wallet.currentWalletAddress, isNull);
  });

  test('an owed local cleanup blocks cached phrase reads and imports',
      () async {
    storage.values['cached_mnemonic'] = 'kept phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WalletProvider.localSecurityPurgeOwedKey, true);

    expect(await wallet.readCachedMnemonic(), isNull);
    await wallet.loadCachedWalletForTesting();

    expect(storage.readKeys, isNot(contains('cached_mnemonic')));
    expect(wallet.currentWalletAddress, isNull);
    expect(storage.values['cached_mnemonic'], 'kept phrase');
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
  });

  test('local cleanup marker retries phrase purge without the phrase marker',
      () async {
    storage.values['cached_mnemonic'] = 'kept phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WalletProvider.localSecurityPurgeOwedKey, true);

    expect(await wallet.readCachedMnemonic(), isNull);
    expect(storage.readKeys, isEmpty,
        reason: 'the retained phrase is not read while cleanup is owed');

    storage.failingDeletes = 1000;
    expect(await wallet.retryOwedLocalSecurityCleanup(), isFalse);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isTrue);
    expect(storage.values['cached_mnemonic'], 'kept phrase');

    storage.failingDeletes = 0;
    expect(await wallet.retryOwedLocalSecurityCleanup(), isTrue);
    expect(storage.values, isEmpty);
    expect(prefs.getBool(WalletProvider.localSecurityPurgeOwedKey), isNull);
  });

  test(
      'startup keeps the pending flag and still does not import when purge fails',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    storage.failingDeletes = 1000;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pending_mnemonic_purge', true);

    await wallet.loadCachedWalletForTesting();

    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);
    expect(wallet.currentWalletAddress, isNull);
    expect(storage.values['cached_mnemonic'], 'phrase');
  });

  test('readCachedMnemonic returns null while a purge is pending and purges',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.values['cached_mnemonic_ts'] = '1';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pending_mnemonic_purge', true);

    expect(await wallet.readCachedMnemonic(), isNull);
    expect(storage.values, isEmpty);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  });

  test(
      'readCachedMnemonic returns null and keeps the flag when the purge fails',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.failingDeletes = 1000;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pending_mnemonic_purge', true);

    expect(await wallet.readCachedMnemonic(), isNull);
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);
    expect(storage.values['cached_mnemonic'], 'phrase');
  });

  test('readCachedMnemonic returns the phrase when no purge is pending',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';

    expect(await wallet.readCachedMnemonic(), 'phrase');
  });

  test('reset keeps a failed purge flag alive through prefs.clear', () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.failingDeletes = 1000;
    await wallet.disconnectWallet(preserveAuthenticatedWallet: false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'link_wallet_made_for_v1',
      'wallet-address|account-a',
    );
    await prefs.setString('unrelated', 'x');

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );

    expect(prefs.getString('unrelated'), isNull);
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);
    expect(storage.values['cached_mnemonic'], 'phrase');
    expect(
      prefs.getString('link_wallet_made_for_v1'),
      'wallet-address|account-a',
      reason: 'reset must keep phrase evidence while secure deletion failed',
    );
  });

  test('reset keeps the flag when the phrase survives but the flag was unset',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.failingDeletes = 0;
    final prefs = await SharedPreferences.getInstance();
    // Simulate a read-back that fails: the phrase may still be present.
    storage.failingReads = 1000;

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );

    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);
  });

  test('reset keeps the mark that this browser took part in the session',
      () async {
    const mark = 'browser_session_adoption_started_v1';
    final store = _WatchedStore('flutter.$mark');
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(mark, true);
    await prefs.setBool('browser_session_adopted_v1', false);

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );

    await prefs.reload();
    // The cookie of a sign-out that never reached the server stays refused,
    // at every moment another tab can look.
    expect(store.gone, isFalse);
    expect(prefs.getBool(mark), isTrue);
    expect(prefs.getBool('browser_session_adopted_v1'), isNull);
  });

  test('reset sets no flag when the phrase is verifiably absent', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('unrelated', 'x');

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );

    expect(prefs.getString('unrelated'), isNull);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  });
}
