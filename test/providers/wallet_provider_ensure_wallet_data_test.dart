import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Counts the three RPC reads of a wallet sync; [gate] holds a sync open.
class _CountingWalletService extends SolanaWalletService {
  int balanceCalls = 0;
  Completer<void>? gate;
  bool failBalance = false;
  bool failTokens = false;
  bool failHistory = false;
  List<WalletTransaction> history = const <WalletTransaction>[];

  @override
  Future<double> getBalance(String publicKey) async {
    balanceCalls++;
    final pending = gate;
    if (pending != null) await pending.future;
    if (failBalance) throw StateError('rpc unavailable');
    return 1.5;
  }

  @override
  Future<List<TokenBalance>> getTokenBalances(String publicKey) async {
    if (failTokens) throw StateError('rpc unavailable');
    return const <TokenBalance>[];
  }

  @override
  Future<List<WalletTransaction>> getTransactionHistory(
    String publicKey, {
    int limit = 25,
    String? beforeSignature,
  }) async {
    if (failHistory) throw StateError('rpc unavailable');
    return history;
  }
}

const _wallet = 'Wa11etAddressForEnsureWalletDataTest11111111';
const _otherWallet = 'OtherAddressForEnsureWalletDataTest11111111';
const _realAddress = 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CountingWalletService service;
  late WalletProvider provider;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    service = _CountingWalletService();
    provider = WalletProvider(solanaWalletService: service, deferInit: true);
  });

  test('does nothing without a wallet', () async {
    await provider.ensureWalletData();
    expect(service.balanceCalls, 0);
  });

  test('joins one in-flight sync and reuses a fresh result', () async {
    provider.setCurrentWalletAddressForTesting(_wallet);
    service.gate = Completer<void>();

    final first = provider.ensureWalletData();
    final second = provider.ensureWalletData();
    final explicit = provider.refreshData();
    await pumpEventQueue();
    expect(service.balanceCalls, 1);

    service.gate!.complete();
    await Future.wait(<Future<void>>[first, second, explicit]);
    expect(service.balanceCalls, 1);
    expect(provider.wallet, isNotNull);

    await provider.ensureWalletData();
    expect(service.balanceCalls, 1, reason: 'fresh data is reused');

    await provider.ensureWalletData(maxAge: Duration.zero);
    expect(service.balanceCalls, 2, reason: 'stale data is reloaded');
  });

  test('an unsupported network does not stale the cached Devnet result',
      () async {
    provider.setCurrentWalletAddressForTesting(_wallet);
    await provider.ensureWalletData();
    expect(service.balanceCalls, 1);

    service.switchNetwork('mainnet');
    expect(service.currentNetwork, 'devnet');
    await provider.ensureWalletData();
    expect(service.balanceCalls, 1);
  });

  test('a remembered read-only wallet restores without any RPC', () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': _wallet,
    });
    final restoring = WalletProvider(
      solanaWalletService: service,
      deferInit: true,
    );
    await restoring.initialize();
    expect(restoring.currentWalletAddress, _wallet);
    expect(service.balanceCalls, 0, reason: 'startup must not sync');

    await restoring.ensureWalletData();
    expect(service.balanceCalls, 1, reason: 'a wallet screen loads it');
  });

  test('a failed sync is not treated as fresh', () async {
    provider.setCurrentWalletAddressForTesting(_wallet);
    service.failBalance = true;
    await provider.ensureWalletData();
    expect(service.balanceCalls, 1);
    expect(provider.wallet, isNull);

    expect(provider.holdingsDidNotLoad, isTrue);

    service.failBalance = false;
    await provider.ensureWalletData();
    expect(service.balanceCalls, 2);
    expect(provider.wallet, isNotNull);
    expect(provider.holdingsDidNotLoad, isFalse);
    expect(provider.lastError, isNull);
  });

  test('a failed refresh keeps the figures read earlier and says it failed',
      () async {
    provider.setCurrentWalletAddressForTesting(_wallet);
    await provider.ensureWalletData();

    service.failTokens = true;
    await provider.refreshData();
    expect(provider.tokens.single.balance, 1.5);
    expect(provider.lastError, isNotNull);
    expect(provider.holdingsDidNotLoad, isFalse);

    service.failTokens = false;
    await provider.ensureWalletData();
    expect(service.balanceCalls, 3, reason: 'asked again, not reused');
    expect(provider.lastError, isNull);
  });

  test('a step that clears its own error leaves the failed read told',
      () async {
    service.failBalance = true;
    await provider.setReadOnlyWalletIdentity(_wallet, syncBackend: false);
    expect(provider.lastError, isNull);
    expect(provider.holdingsReadFailed, isTrue);
    expect(provider.holdingsDidNotLoad, isTrue);
  });

  test('figures of one wallet never stand in for another', () async {
    provider.setCurrentWalletAddressForTesting(_wallet);
    await provider.ensureWalletData();

    service.failBalance = true;
    provider.setCurrentWalletAddressForTesting(_otherWallet);
    await provider.ensureWalletData();
    expect(provider.tokens, isEmpty);
    expect(provider.wallet, isNull);
    expect(provider.holdingsDidNotLoad, isTrue);
  });

  test('a history that cannot be read leaves the balances and earlier rows',
      () async {
    provider.setCurrentWalletAddressForTesting(_wallet);
    service.history = <WalletTransaction>[
      WalletTransaction(
        id: 'a',
        signature: 'a',
        amount: 1,
        type: TransactionType.send,
        token: 'SOL',
        status: TransactionStatus.confirmed,
        timestamp: DateTime(2026, 12, 1),
      ),
    ];
    await provider.ensureWalletData();

    service.failHistory = true;
    await provider.refreshData();
    expect(provider.tokens.single.balance, 1.5);
    expect(provider.getRecentTransactions().single.signature, 'a');
    expect(provider.lastError, isNotNull);

    await provider.ensureWalletData();
    expect(service.balanceCalls, 3, reason: 'the history is asked for again');
  });

  test('an unanswered network is a failure, never an empty wallet', () async {
    final real = SolanaWalletService();
    await http.runWithClient(() async {
      await expectLater(real.getBalance(_realAddress), throwsA(anything));
      await expectLater(real.getTokenBalances(_realAddress), throwsA(anything));
      await expectLater(
          real.getTransactionHistory(_realAddress), throwsA(anything));
      await expectLater(
          real.getSplTokenBalance(owner: _realAddress, mint: _realAddress),
          throwsA(anything));
    }, () => MockClient((_) async => http.Response('', 503)));
  });

  test('a list whose every transaction fails is a history not read', () async {
    final real = SolanaWalletService();
    await http.runWithClient(() async {
      await expectLater(
          real.getTransactionHistory(_realAddress), throwsA(anything));
    },
        () => MockClient((request) async {
              final method = (jsonDecode(request.body) as Map)['method'];
              if (method == 'getTransaction') return http.Response('', 429);
              final Object result = method == 'getSlot'
                  ? 2
                  : <Object>[
                      <String, Object>{'signature': 'a', 'slot': 1}
                    ];
              return http.Response(jsonEncode({'result': result}), 200);
            }));
  });
}
