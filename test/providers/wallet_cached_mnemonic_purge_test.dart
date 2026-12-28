import 'dart:async';

import 'package:flutter/services.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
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
  final Completer<void> cachedMnemonicWriteStarted = Completer<void>();
  final Completer<void> releaseCachedMnemonicWrite = Completer<void>();
  final Completer<void> cachedMnemonicWriteCompleted = Completer<void>();
  int cachedMnemonicWritesCompleted = 0;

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
          if (failingReads > 0) {
            failingReads--;
            throw PlatformException(code: 'unavailable', message: 'locked');
          }
          return values[key];
        case 'write':
          if (key == 'cached_mnemonic' && holdCachedMnemonicWrite) {
            if (!cachedMnemonicWriteStarted.isCompleted) {
              cachedMnemonicWriteStarted.complete();
            }
            await releaseCachedMnemonicWrite.future;
          }
          values[key!] = args['value'] as String;
          if (key == 'cached_mnemonic') {
            if (holdCachedMnemonicWrite) cachedMnemonicWritesCompleted++;
            if (!cachedMnemonicWriteCompleted.isCompleted) {
              cachedMnemonicWriteCompleted.complete();
            }
          }
          return null;
        case 'delete':
          deleteKeys.add(key!);
          if (failingDeletes > 0) {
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
    storage.uninstall();
  });

  Future<void> waitForPurge(SharedPreferences prefs) async {
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while ((storage.values.containsKey('cached_mnemonic') ||
            prefs.getBool('pending_mnemonic_purge') == true) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(storage.values, isEmpty);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  }

  Future<void> waitForPhrase(String phrase, SharedPreferences prefs) async {
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while ((storage.values['cached_mnemonic'] != phrase ||
            prefs.getBool('pending_mnemonic_purge') == true) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(storage.values['cached_mnemonic'], phrase);
    expect(prefs.getBool('pending_mnemonic_purge'), isNull);
  }

  test('clearCachedMnemonic returns true and removes both keys on success',
      () async {
    storage.values['cached_mnemonic'] = 'phrase';
    storage.values['cached_mnemonic_ts'] = '1';

    expect(await wallet.clearCachedMnemonic(), isTrue);
    expect(storage.values, isEmpty);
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
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (storage.cachedMnemonicWritesCompleted < 2 &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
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
    await Future<void>.delayed(const Duration(milliseconds: 20));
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
    await Future<void>.delayed(const Duration(milliseconds: 20));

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
    await prefs.setString('unrelated', 'x');

    await SettingsService.clearPreferencesKeepingPendingPurgeForTesting(
      walletProvider: wallet,
    );

    expect(prefs.getString('unrelated'), isNull);
    expect(prefs.getBool('pending_mnemonic_purge'), isTrue);
    expect(storage.values['cached_mnemonic'], 'phrase');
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
