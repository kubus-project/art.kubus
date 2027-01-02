import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/swap_quote.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/token_amounts.dart';
import 'package:art_kubus/utils/wallet_transfer.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/account_session_fixture.dart';

const _address = '11111111111111111111111111111111';

TokenAccountHolding _account(String id, int units, {bool frozen = false}) =>
    TokenAccountHolding(
      address: id,
      rawAmount: '$units',
      balance: units.toDouble(),
      decimals: 0,
      state: frozen ? 'frozen' : 'initialized',
    );

Token _token(int decimals, double balance,
        {List<TokenAccountHolding> accounts = const [], bool sol = false}) =>
    Token(
      id: 'fake',
      name: 'fake',
      symbol: sol ? 'SOL' : 'ABC',
      type: sol ? TokenType.native : TokenType.erc20,
      balance: balance,
      value: 0,
      contractAddress: sol ? 'native' : 'Mint',
      network: 'devnet',
      decimals: decimals,
      ownedTokenAccounts: accounts,
    );

class _Service extends SolanaWalletService {
  final submitted = <BigInt>[];
  final first = Completer<void>();
  int reads = 0;
  bool block = false;
  bool loseFee = false;
  bool loseSend = false;
  int height = 50;
  Object? status;
  bool offline = false;
  String network = 'devnet';
  @override
  String get currentNetwork => network;
  int observedSlot = 101;
  void Function()? whileReading;

  Future<http.Response> answer(http.Request request) async {
    if (offline) throw http.ClientException('offline');
    final method = jsonDecode(request.body)['method'];
    final result = method == 'getEpochInfo'
        ? {'blockHeight': height, 'absoluteSlot': 100}
        : {
            'context': {'slot': observedSlot},
            'value': [status]
          };
    return http.Response(jsonEncode({'id': 1, 'result': result}), 200);
  }

  @override
  String generateMnemonic() => 'fake-creation-words';

  @override
  Future<SolanaKeyPair> generateKeyPairFromMnemonic(String mnemonic) async =>
      SolanaKeyPair(
        publicKey: _address,
      );

  @override
  Future<double> getBalance(String publicKey) async => (++reads).toDouble();

  @override
  Future<List<TokenBalance>> getTokenBalances(String publicKey) async => [];

  @override
  Future<List<WalletTransaction>> getTransactionHistory(String publicKey,
      {int limit = 25}) async {
    final id = '$reads';
    if (block && reads == 1) await first.future;
    return [
      WalletTransaction(
        id: id,
        signature: id,
        amount: 0.00001,
        type: TransactionType.send,
        token: 'SOL',
        status: TransactionStatus.confirmed,
        timestamp: DateTime.now(),
      ),
    ];
  }

  @override
  Future<List<TokenAccountHolding>> getOwnedTokenAccountsForMint(
      {required String ownerAddress, required String mint}) async {
    whileReading?.call();
    return [_account('source', loseFee ? 100000 : 50)];
  }

  @override
  Future<SwapQuote> fetchSwapQuote({
    required String inputMint,
    required String outputMint,
    required int inputAmountRaw,
    required int inputDecimals,
    required int outputDecimals,
    int slippageBps = 50,
    int platformFeeBps = 0,
  }) async =>
      SwapQuote(
        inputMint: inputMint,
        outputMint: outputMint,
        inputDecimals: inputDecimals,
        outputDecimals: outputDecimals,
        inputAmountRaw: inputAmountRaw,
        outputAmountRaw: 1,
        minOutputAmountRaw: 1,
        priceImpactPct: 0,
        slippageBps: slippageBps,
        routePlan: const [],
        rawRoute: const {},
        platformFeeBps: platformFeeBps,
      );

  @override
  Future<UnsignedSolanaTransactionRecord> buildJupiterSwapTransactionBase64({
    required String userPublicKey,
    required String inputMint,
    required String outputMint,
    required int inputAmountRaw,
    int slippageBps = 50,
    bool wrapAndUnwrapSol = true,
    SwapQuote? quote,
    int platformFeeBps = 0,
    String? platformFeeOwnerAddress,
    FeeSplitterProgramInstructionRecord? feeSplitterProgram,
  }) async {
    whileReading?.call();
    return const UnsignedSolanaTransactionRecord(transactionBase64: 'swap');
  }

  @override
  Future<SubmittedSolanaTransactionRecord> transferSplTokenRaw({
    required String mint,
    required String toAddress,
    required BigInt rawAmount,
    required int decimals,
    String? sourceTokenAccount,
  }) async {
    submitted.add(rawAmount);
    if (loseSend) {
      throw const SolanaSubmissionUnknown(
          signature: 'fake-payment', lastValidBlockHeight: 50);
    }
    if (loseFee && submitted.length > 1) throw const SolanaSubmissionUnknown();
    if (rawAmount == BigInt.zero) throw StateError('zero transfer');
    return const SubmittedSolanaTransactionRecord(signature: 'fake');
  }
}

class _Wallet extends WalletProvider {
  _Wallet(_Service service, this.tokens)
      : super(deferInit: true, solanaWalletService: service) {
    setCurrentWalletAddressForTesting(_address);
  }

  @override
  final List<Token> tokens;
  @override
  bool get canTransact => true;
  @override
  bool get hasLocalSigner => true;
  @override
  Future<void> refreshAfterSubmission() async {}

  int logins = 0;
  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    logins++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // A new provider used to sign again immediately after a lost response.
  test('unknown send survives reopening, offline checks and pending expiry',
      () async {
    final service = _Service()..loseSend = true;
    final token = _token(0, 50);
    final unknown = throwsA(isA<SolanaSubmissionUnknown>()
        .having((e) => e.signature, 'signature', 'fake-payment'));
    Future<void> send({String sender = _address, String to = 'payee'}) async {
      final wallet = _Wallet(service, [token])
        ..setCurrentWalletAddressForTesting(sender);
      await wallet.sendTransaction(token: 'Mint', amount: 1, toAddress: to);
    }

    await http.runWithClient(() async {
      await expectLater(send(), unknown);
      service.loseSend = false;
      service.offline = true;
      await expectLater(send(), unknown);
      await send(sender: 'another-wallet');
      await send(to: 'another-payee');
      service.offline = false;
      await expectLater(send(), unknown); // Last valid height is inclusive.
      service.height++;
      service.status = {'confirmationStatus': 'processed', 'err': null};
      await expectLater(send(), unknown);
      expect(service.submitted, hasLength(3));
      service.status = null;
      service.observedSlot = 99;
      await expectLater(send(), unknown); // An older node cannot prove absence.
      service.observedSlot = 101;
      await send();
      expect(service.submitted, hasLength(4));
    }, () => MockClient(service.answer));
  });

  // A lost response used to permit repeats even before finality.
  for (final failed in [false, true]) {
    test('only final status releases a known signature, failed=$failed',
        () async {
      final service = _Service()..loseSend = true;
      final wallet = _Wallet(service, [_token(0, 50)]);
      Future<void> send() async {
        await wallet.sendTransaction(
            token: 'Mint', amount: 1, toAddress: 'payee');
      }

      await http.runWithClient(() async {
        await expectLater(send(), throwsA(isA<SolanaSubmissionUnknown>()));
        service.loseSend = false;
        service.network = 'another-network';
        await send();
        service.network = 'devnet';
        service.status = {'confirmationStatus': 'confirmed', 'err': null};
        await expectLater(send(), throwsA(isA<SolanaSubmissionUnknown>()));
        service.status = {
          'confirmationStatus': 'finalized',
          'err': failed ? 'fake refusal' : null,
        };
        if (!failed) {
          // The first one arrived: sending again pays nothing until it is
          // asked for once more.
          SolanaPaymentArrived? told;
          for (var i = 0; i < 2; i++) {
            // Not told yet, or told on a page that was left: still nothing.
            await expectLater(
                send(),
                throwsA(isA<SolanaPaymentArrived>()
                    .having((e) => told = e, 'kept', isNotNull)));
          }
          await told!.acknowledge();
          expect(service.submitted, hasLength(2));
        }
        await send();
        expect(service.submitted, hasLength(3));
      }, () => MockClient(service.answer));
    });
  }

  // Closing during send used to lose even the public signature.
  test('signed payment is recoverable before the node answers', () async {
    final service = _Service();
    final prefs = await SharedPreferences.getInstance();
    final wire = base64Encode([1, ...List.filled(63, 0), 1]);
    String? savedAtPost;
    await http.runWithClient(() async {
      await expectLater(
          service.guardPayment(
            sender: _address,
            recipient: 'payee',
            mint: 'native',
            units: BigInt.one,
            stillCurrent: () => true,
            submit: () async {
              final id = await service.submitSignedTransactionBase64(wire,
                  lastValidBlockHeight: 90);
              return SubmittedSolanaTransactionRecord(signature: id);
            },
          ),
          throwsA(isA<SolanaSubmissionUnknown>()));
    },
        () => MockClient((_) async {
              savedAtPost = prefs.getString(prefs.getKeys().single);
              throw http.ClientException('lost');
            }));
    expect(
        jsonDecode(savedAtPost!), {'signature': '${'1' * 63}2', 'height': 90});
    expect(prefs.getString(prefs.getKeys().single), savedAtPost);
  });

  // Unknown exceptions dropped the signed bytes' public transaction id.
  test('lost signed reply carries the first signature and validity height',
      () async {
    final service = _Service();
    final wire = base64Encode([1, ...List.filled(63, 0), 1]);
    await http.runWithClient(() async {
      await expectLater(
          service.submitSignedTransactionBase64(wire, lastValidBlockHeight: 90),
          throwsA(isA<SolanaSubmissionUnknown>()
              .having((e) => e.signature, 'signature', '${'1' * 63}2')
              .having((e) => e.lastValidBlockHeight, 'height', 90)));
    }, () => MockClient((_) async => throw http.ClientException('lost')));
  });

  // A background chain load could issue a wallet login after leaving creation.
  test('creation refresh cannot authenticate its signer', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = _Service()..block = true;
    final wallet = _Wallet(service, []);
    await wallet.createWallet();
    service.first.complete();
    await wallet.refreshData();
    expect(wallet.logins, 0);
  });

  // Creation used to await history before returning the recovery offer.
  test('blocked history cannot withhold the creation prompt', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = _Service()..block = true;
    final wallet =
        WalletProvider(deferInit: true, solanaWalletService: service);
    try {
      final result = await wallet
          .createWallet(syncBackend: false)
          .timeout(const Duration(seconds: 5));
      expect(result['mnemonic']?.isNotEmpty, isTrue);
    } finally {
      service.first.complete();
      await pumpEventQueue();
    }
  });

  // Signed swap and send requests both lost the distinction at the RPC boundary.
  test('lost submission response differs from a preflight refusal', () async {
    final service = _Service();
    for (final lost in [true, false]) {
      await http.runWithClient(() async {
        await expectLater(
            service.submitSignedTransactionBase64('fake'),
            throwsA(lost
                ? isA<SolanaSubmissionUnknown>()
                : isA<SolanaWalletSendException>().having(
                    (e) => e is SolanaSubmissionUnknown, 'unknown', isFalse)));
      },
          () => MockClient((_) async {
                if (lost) throw http.ClientException('fake disconnect');
                return http.Response('{"id":1,"error":{"code":-32002}}', 200);
              }));
    }
  });

  // Only SOL was checked before a clamping BigInt.toInt conversion.
  test('18-decimal SPL overflow is refused before planning and signing',
      () async {
    final token = _token(18, 11);
    final service = _Service();
    final wallet = _Wallet(service, [token]);
    expect(token.enteredUnits('10'), isNull);
    expect(() => TokenAmounts.checkedInt(BigInt.one << 63),
        throwsA(isA<TokenAmountException>()));
    await expectLater(
        wallet.sendTransaction(token: 'Mint', amount: 10, toAddress: _address),
        throwsA(isA<TokenAmountException>()));
    await expectLater(
        wallet.sendSplTokenPaymentRaw(
            mintAddress: 'Mint',
            toAddress: _address,
            rawAmount: BigInt.one << 63,
            decimals: 18),
        throwsA(isA<TokenAmountException>()));
    final swap = _Wallet(service, [token, _token(9, 1, sol: true)]);
    await expectLater(
        swap.previewSwapQuote(fromToken: 'Mint', toToken: 'native', amount: 10),
        throwsA(isA<TokenAmountException>()));
    expect(service.submitted, isEmpty);
  });

  // Aggregate balance counted frozen accounts and allowed split principals.
  test('MAX fits one initialized account and validation uses the same plan',
      () {
    final token = _token(0, 200, accounts: [
      _account('a', 50),
      _account('b', 50),
      _account('c', 100, frozen: true),
    ]);
    expect(token.balanceUnits, BigInt.from(100));
    expect(token.maxSendText(networkFee: 0), '50');
    expect(token.canFund(BigInt.from(51)), isFalse);
    expect(token.canFund(BigInt.from(50)), isTrue);
  });

  // MAX reserved only project fees, even when three signatures were needed.
  test('SOL MAX reserves network fees for each nonzero transfer', () {
    final sol = _token(9, 1, sol: true);
    final units = sol.enteredUnits(sol.maxSendText(networkFee: 5000))!;
    expect(sol.transferLegs(units), hasLength(3));
    expect(sol.canFund(units, networkFee: 5000), isTrue);
    expect(sol.canFund(units + BigInt.one, networkFee: 5000), isFalse);
    expect(_token(9, 0.000005001, sol: true).maxSendText(networkFee: 5000),
        '0.000000001');
  });

  // Submission tested unrounded doubles and attempted two zero-unit legs.
  test('one base unit submits once with no false fee warning', () async {
    final service = _Service();
    final wallet = _Wallet(service, [_token(0, 50)]);
    final result = await wallet.sendTransaction(
        token: 'Mint', amount: 1, toAddress: _address);
    expect(service.submitted, [BigInt.one]);
    expect(result!.feeFailed, isFalse);
  });

  for (final (what, change) in <(String, void Function(_Service))>[
    ('account', (_) => AccountSessionFixture.start(accountId: 'next')),
    ('network', (service) => service.network = 'another-network'),
  ]) {
    test('a payment stops when the $what changes before it is signed',
        () async {
      addTearDown(AccountSessionFixture.end);
      final service = _Service();
      service.whileReading = () => change(service);
      final wallet = _Wallet(service, [_token(0, 50)]);

      await expectLater(
          wallet.sendTransaction(token: 'Mint', amount: 1, toAddress: _address),
          throwsA(isA<MissingWalletToken>()));
      expect(service.submitted, isEmpty);
    });

    test('a swap stops when the $what changes before it is signed', () async {
      addTearDown(AccountSessionFixture.end);
      final service = _Service();
      var built = false;
      service.whileReading = () {
        built = true;
        change(service);
      };
      final wallet =
          _Wallet(service, [_token(0, 50), _token(0, 50, sol: true)]);

      await expectLater(
          wallet.swapTokens(
              fromToken: 'Mint', toToken: 'native', fromAmount: 1, toAmount: 1),
          throwsA(isA<MissingWalletToken>()));
      expect(built, isTrue);
    });
  }

  // A lost fee response was reported as definite failure after a known send.
  test('uncertain fee does not obscure or repeat the principal', () async {
    final service = _Service()..loseFee = true;
    final wallet = _Wallet(service, [_token(0, 100000)]);
    final result = await wallet.sendTransaction(
        token: 'Mint', amount: 10000, toAddress: _address);
    expect(result!.primarySignature, 'fake');
    expect(result.feeUnknown, isTrue);
    expect(service.submitted.where((raw) => raw == BigInt.from(10000)),
        hasLength(1));
  });

  // Both loads passed the wallet/network check even when the oldest ended last.
  test('late history cannot restore the balance before submission', () async {
    final service = _Service()..block = true;
    final wallet = WalletProvider(deferInit: true, solanaWalletService: service)
      ..setCurrentWalletAddressForTesting(_address);
    final old = wallet.refreshData();
    await pumpEventQueue();
    final fresh = wallet.refreshAfterSubmission();
    await pumpEventQueue();
    service.first.complete();
    await Future.wait([old, fresh]);
    expect(wallet.tokens.first.balance, 2);
    expect(wallet.getRecentTransactions().first.signature, '2');
  });

  // Subtracting UI doubles lost this change, then a SOL-sized cutoff hid it.
  test('history reads the last base unit of an 18-decimal mint', () async {
    final service = SolanaWalletService()
      ..onChainMetadataLookupForTesting = (_) async => null;
    Map<String, Object> holding(String raw) => {
          'owner': _address,
          'mint': 'FakeMint',
          'uiTokenAmount': {'amount': raw, 'decimals': 18, 'uiAmount': 1.0},
        };
    final history = await http.runWithClient(
        () => service.getTransactionHistory(_address),
        () => MockClient((request) async {
              final Object? result =
                  switch (jsonDecode(request.body)['method']) {
                'getSlot' => 2,
                'getSignaturesForAddress' => [
                    {'signature': 'fake', 'slot': 1}
                  ],
                'getTransaction' => {
                    'meta': {
                      'preTokenBalances': [holding('1000000000000000001')],
                      'postTokenBalances': [holding('1000000000000000000')],
                    },
                  },
                _ => null
              };
              return http.Response(jsonEncode({'result': result}), 200);
            }));
    expect(history.single.formattedAmount, '-0.000000000000000001');
  });

  // The shared history label previously rounded this transfer to zero.
  test('activity keeps sub-four-place amounts and tiny fees', () async {
    final tx = (await _Service().getTransactionHistory(_address)).single;
    expect(tx.formattedAmount, contains('0.00001'));
    expect(TokenAmounts.formatActivity(1e-18, 18), '0.000000000000000001');
  });
}
