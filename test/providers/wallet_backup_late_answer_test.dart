import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A backup whose phrase takes as long to open as the test wants.
class _SlowlyOpened extends WalletProvider {
  _SlowlyOpened() : super(deferInit: true);

  final opening = Completer<void>();
  final phrase = Completer<String>();

  @override
  Future<String> decryptEncryptedWalletBackupMnemonic({
    required EncryptedWalletBackupDefinition backupDefinition,
    required String recoveryPassword,
    required String expectedWalletAddress,
  }) {
    opening.complete();
    return phrase.future;
  }
}

/// The backup of one wallet is asked about, the wallet changes, and the answers
/// come back in the wrong order.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const first = '4Nd1mBQtrMJVYVfKf2PJy9NZUZdTAsp7D4xWLs4gDB4T';
  const second = '7YWHMfk9JZe0LM0g1ZauHuiSxhI9x3m7mK1h7dQxVwXy';
  final answers = <String, Completer<http.Response>>{};

  http.Response backupOf(String wallet) => http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': <String, dynamic>{'walletAddress': wallet, 'version': 1},
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
  http.Response failed(int status) => http.Response(
        '{"success":false}',
        status,
        headers: <String, String>{'content-type': 'application/json'},
      );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    answers.clear();
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setPreferredWalletAddress(null)
      ..setHttpClient(MockClient((request) {
        final wallet = request.url.queryParameters['walletAddress'];
        if (request.url.path != '/api/wallet-backup' || wallet == null) {
          return Future.value(failed(400));
        }
        return (answers[wallet] ??= Completer<http.Response>()).future;
      }));
  });

  tearDown(() {
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(createPlatformHttpClient());
  });

  /// The question about [wallet] has reached the server.
  Future<void> asked(String wallet) async {
    for (var i = 0; i < 50 && !answers.containsKey(wallet); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(answers, contains(wallet));
  }

  /// Asks about [first], moves to [second] and asks about that one.
  Future<(WalletProvider, Future<Object?>, Future<Object?>)> askBoth() async {
    final wallet = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting(first);
    Future<Object?> ask() => wallet
        .refreshEncryptedWalletBackupStatus()
        .then<Object?>((value) => value, onError: (Object error) => error);
    final late = ask();
    await asked(first);
    wallet.setCurrentWalletAddressForTesting(second);
    final current = ask();
    await asked(second);
    return (wallet, late, current);
  }

  for (final status in const [404, 400]) {
    test('a late $status for the wallet before leaves the backup found',
        () async {
      final (wallet, late, current) = await askBoth();
      answers[second]!.complete(backupOf(second));
      await current;
      expect(wallet.hasEncryptedWalletBackup, isTrue);

      answers[first]!.complete(failed(status));
      await late;
      expect(wallet.hasEncryptedWalletBackup, isTrue);
      expect(wallet.encryptedWalletBackupError, isNull);
      expect(wallet.isEncryptedWalletBackupLoading, isFalse);
    });

    test('an early $status for the wallet before settles nothing', () async {
      final (wallet, late, current) = await askBoth();
      answers[first]!.complete(failed(status));
      await late;
      expect(wallet.authority.encryptedBackupStatusKnown, isFalse);
      expect(wallet.encryptedWalletBackupError, isNull);
      expect(wallet.isEncryptedWalletBackupLoading, isTrue);

      answers[second]!.complete(backupOf(second));
      await current;
      expect(wallet.hasEncryptedWalletBackup, isTrue);
      expect(wallet.isEncryptedWalletBackupLoading, isFalse);
    });
  }

  test('a question about another wallet outdates nothing', () async {
    final (wallet, late, current) = await askBoth();
    final other =
        wallet.refreshEncryptedWalletBackupStatus(walletAddress: first);
    await pumpEventQueue();
    answers[second]!.complete(backupOf(second));
    await current;
    expect(wallet.hasEncryptedWalletBackup, isTrue);
    expect(wallet.isEncryptedWalletBackupLoading, isFalse);

    answers[first]!.complete(failed(404));
    await late;
    expect(await other, isNull);
    expect(wallet.hasEncryptedWalletBackup, isTrue);
    expect(wallet.authority.encryptedBackupStatusKnown, isTrue);
  });

  test('of two reads for one wallet the good answer stays, whichever fails',
      () async {
    for (final firstFails in const [false, true]) {
      final asked = <Completer<http.Response>>[];
      BackendApiService().setHttpClient(MockClient((request) {
        asked.add(Completer<http.Response>());
        return asked.last.future;
      }));
      final wallet = WalletProvider(deferInit: true)
        ..setCurrentWalletAddressForTesting(first);
      final reads = <Future<Object?>>[
        for (var i = 0; i < 2; i++)
          wallet.refreshEncryptedWalletBackupStatus().then<Object?>(
              (value) => value,
              onError: (Object error) => error),
      ];
      for (var i = 0; i < 50 && asked.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(asked, hasLength(2));
      asked.first.complete(firstFails ? failed(400) : backupOf(first));
      await reads.first;
      expect(wallet.isEncryptedWalletBackupLoading, isTrue);
      asked.last.complete(firstFails ? backupOf(first) : failed(400));
      await reads.last;
      expect(wallet.hasEncryptedWalletBackup, isTrue);
      expect(wallet.isEncryptedWalletBackupLoading, isFalse);
    }
  });

  test('a read that began before the deletion does not bring the backup back',
      () async {
    final read = Completer<http.Response>();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'DELETE') {
        return http.Response('{"success":true}', 200,
            headers: <String, String>{'content-type': 'application/json'});
      }
      answers[first] = read;
      return read.future;
    }));
    final wallet = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting(first);
    final late = wallet.refreshEncryptedWalletBackupStatus();
    await asked(first);
    await wallet.deleteEncryptedWalletBackup();
    read.complete(backupOf(first));
    await late;
    expect(wallet.hasEncryptedWalletBackup, isFalse);
    expect(wallet.authority.encryptedBackupStatusKnown, isTrue);
    expect(wallet.isEncryptedWalletBackupLoading, isFalse);
  });

  test('a backup deleted while it was being verified stays deleted', () async {
    BackendApiService().setHttpClient(MockClient((request) async =>
        request.method == 'GET'
            ? backupOf(first)
            : http.Response('{"success":true}', 200, headers: <String, String>{
                'content-type': 'application/json'
              })));
    final wallet = _SlowlyOpened()..setCurrentWalletAddressForTesting(first);
    final verified = wallet.verifyEncryptedWalletBackup(recoveryPassword: 'x');
    await wallet.opening.future;
    expect(wallet.hasEncryptedWalletBackup, isTrue);
    await wallet.deleteEncryptedWalletBackup();
    wallet.phrase.complete('words');
    expect(await verified, 'words');
    expect(wallet.hasEncryptedWalletBackup, isFalse);
  });

  test('the passkey list of another wallet is not asked for', () async {
    final wallet = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting(second);
    var told = 0;
    wallet.addListener(() => told++);
    expect(
        await wallet.getWalletRecoveryPasskeys(walletAddress: first), isEmpty);
    expect(told, 0);
  });

  test('an answer for the wallet that left is not kept without a new question',
      () async {
    final wallet = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting(first);
    final late = wallet.refreshEncryptedWalletBackupStatus();
    await asked(first);
    wallet.setCurrentWalletAddressForTesting(second);
    answers[first]!.complete(failed(404));
    await late;
    expect(wallet.authority.encryptedBackupStatusKnown, isFalse);
    expect(wallet.isEncryptedWalletBackupLoading, isFalse);
  });

  test('backup writes preserve recent-sign-in refusals without signing out',
      () async {
    final service = BackendApiService()
      ..setAuthTokenForTesting('fake-session-token')
      ..setHttpClient(MockClient((request) async => http.Response(
            '{"success":false,"errorCode":"REAUTH_REQUIRED"}',
            401,
            headers: <String, String>{'content-type': 'application/json'},
          )));
    final mnemonic = SolanaWalletService().generateMnemonic();
    final walletAddress =
        (await SolanaWalletService().derivePreferredKeyPair(mnemonic)).address;
    final wallet = WalletProvider(deferInit: true)
      ..setCurrentWalletAddressForTesting(walletAddress);

    await expectLater(
      wallet.createEncryptedWalletBackup(
        recoveryPassword: 'fake recovery password',
        walletAddress: walletAddress,
        mnemonic: mnemonic,
      ),
      throwsA(predicate<Object>(isRecentSignInRequired)),
    );
    expect(service.getAuthToken(), 'fake-session-token');
    expect(wallet.encryptedWalletBackupError, isNull);
    expect(wallet.isEncryptedWalletBackupLoading, isFalse);

    await expectLater(
      wallet.deleteEncryptedWalletBackup(walletAddress: walletAddress),
      throwsA(predicate<Object>(isRecentSignInRequired)),
    );
    expect(service.getAuthToken(), 'fake-session-token');
    expect(wallet.encryptedWalletBackupError, isNull);
    expect(wallet.isEncryptedWalletBackupLoading, isFalse);
    wallet.dispose();
  });
}
