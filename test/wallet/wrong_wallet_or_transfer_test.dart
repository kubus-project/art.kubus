import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/qr_scan_result.dart';
import 'package:art_kubus/models/swap_quote.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/screens/web3/wallet/receive_token_screen.dart';
import 'package:art_kubus/screens/web3/wallet/qr_scanner_screen.dart';
import 'package:art_kubus/screens/web3/wallet/send_token_screen.dart';
import 'package:art_kubus/screens/web3/wallet/token_swap.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/wallet_transfer.dart';
import 'package:art_kubus/utils/token_amounts.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/wallet_transaction_card.dart';
import 'package:art_kubus/widgets/wallet/kubus_token_choice_row.dart';
import 'package:art_kubus/widgets/wallet/wallet_transaction_history_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:kubus_web3_runtime/qr_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';

const _address = '11111111111111111111111111111111';
const _recipient = 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2';
const _old = 'fake-old-wallet';
const _words = 'fake-word-1 fake-word-2';

Token _holding(String mint, double balance, {String symbol = 'ABC'}) => Token(
      id: mint,
      name: mint,
      symbol: symbol,
      type: mint == 'native' ? TokenType.native : TokenType.erc20,
      balance: balance,
      value: 0,
      changePercentage: 0,
      contractAddress: mint,
      decimals: 9,
      network: 'devnet',
    );

WalletTransaction _tx(TransactionStatus status) => WalletTransaction(
      id: status.name,
      signature: 'fake-submission',
      token: 'ABC',
      amount: 1,
      type: TransactionType.send,
      status: status,
      timestamp: DateTime.now(),
    );

class _Profile extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

class _Gate extends SecurityGateProvider {
  int checks = 0;
  bool allow = true;

  @override
  Future<bool> requireSensitiveActionVerification() async {
    checks++;
    return allow;
  }
}

class _NoScanner extends ChangeNotifier implements PlatformProvider {
  @override
  bool get supportsQRScanning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true) {
    setCurrentWalletAddressForTesting(_address);
  }

  final creation = Completer<Map<String, String>>();
  bool? creationSync;
  bool storageFailure = false;
  final submission = Completer<WalletTransactionSubmissionResult>();
  final sent = <(String, double, String)>[];
  bool connected = true;
  bool balanceFailed = false;
  bool tokenListFailed = false;
  bool historyFailed = false;
  bool historyWasRead = true;
  bool clearHistoryFailureOnRefresh = false;
  List<WalletTransaction> retainedIncoming = <WalletTransaction>[];
  int dataRefreshes = 0;

  @override
  bool get balanceReadFailed => balanceFailed;

  @override
  bool get tokenListReadFailed => tokenListFailed;

  @override
  bool get transactionHistoryReadFailed =>
      historyFailed || (!historyWasRead && (balanceFailed || tokenListFailed));

  @override
  bool get transactionHistoryWasRead => historyWasRead;

  @override
  bool get recoveryPhraseStorageFailed => storageFailure;

  @override
  Future<bool> retryRecoveryPhraseStorage(
    String mnemonic, {
    required String walletAddress,
  }) async {
    if (!connected || walletAddress != _address || mnemonic != _words) {
      return false;
    }
    storageFailure = false;
    return true;
  }

  @override
  Wallet? wallet;

  @override
  bool get isLoading => wallet != null;

  @override
  String currentSolanaNetwork = 'devnet';
  void changeNetwork(String value) {
    currentSolanaNetwork = value;
    notifyListeners();
  }

  @override
  List<Token> tokens = [_holding('MintA', 1), _holding('MintB', 5)];

  List<WalletTransaction> payments = <WalletTransaction>[];

  void removeLast() {
    tokens.removeLast();
    notifyListeners();
  }

  @override
  WalletAuthoritySnapshot get authority => WalletAuthoritySnapshot(
        state: connected
            ? WalletAuthorityState.localSignerReady
            : WalletAuthorityState.noWallet,
        signerSource:
            connected ? WalletSignerSource.local : WalletSignerSource.none,
        walletAddress: connected ? _address : null,
        hasLocalSigner: connected,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: true,
        encryptedBackupStatusKnown: true,
        hasPasskeyProtection: true,
        mnemonicBackupRequired: false,
        recoveryNeeded: false,
      );

  @override
  List<WalletTransaction> getRecentTransactions({int limit = 10}) =>
      [_tx(TransactionStatus.failed), _tx(TransactionStatus.pending)];

  @override
  Future<void> ensureWalletData(
      {Duration maxAge = const Duration(minutes: 2)}) async {}

  @override
  Future<void> refreshData() async {
    dataRefreshes++;
    if (clearHistoryFailureOnRefresh) {
      historyFailed = false;
      historyWasRead = true;
      notifyListeners();
    }
  }

  @override
  List<WalletTransaction> getTransactionsByType(TransactionType type) =>
      type == TransactionType.receive
          ? retainedIncoming
          : <WalletTransaction>[
              ...super.getTransactionsByType(type),
              ...payments.where((payment) => payment.type == type),
            ];

  Completer<int>? feeAnswer;
  @override
  Future<int> solTransferNetworkFee() =>
      feeAnswer?.future ?? Future.value(7000);

  @override
  Future<SwapQuote?> previewSwapQuote({
    required String fromToken,
    required String toToken,
    required double amount,
    double slippagePercent = 0.5,
  }) async =>
      SwapQuote(
        inputMint: fromToken,
        outputMint: toToken,
        inputDecimals: 9,
        outputDecimals: 9,
        inputAmountRaw: 1,
        outputAmountRaw: 2,
        minOutputAmountRaw: 1,
        priceImpactPct: 0,
        slippageBps: 50,
        marketInfos: const [],
        routePlan: const [],
        rawRoute: const {},
      );

  @override
  Future<WalletTransactionSubmissionResult?> swapTokens({
    required String fromToken,
    required String toToken,
    required double fromAmount,
    required double toAmount,
    double? slippage,
    SwapQuote? quote,
  }) {
    sent.add((fromToken, fromAmount, toToken));
    return submission.future;
  }

  int refreshes = 0;
  @override
  Future<void> refreshAfterSubmission() async {
    refreshes++;
  }

  @override
  Future<String?> readCachedMnemonic() async => connected ? _words : null;

  @override
  Future<StoredRecoveryPhrase?> readStoredRecoveryPhrase() async => connected
      ? const StoredRecoveryPhrase(phrase: _words, walletAddress: _address)
      : null;

  @override
  Future<Map<String, String>> createWallet({bool syncBackend = true}) {
    creationSync = syncBackend;
    connected = true;
    notifyListeners();
    return creation.future;
  }

  @override
  Future<WalletTransactionSubmissionResult?> sendTransaction({
    required String token,
    required double amount,
    required String toAddress,
    double? gasPrice,
    Map<String, dynamic>? metadata,
  }) {
    sent.add((token, amount, toAddress));
    return submission.future;
  }
}

class _OwnershipWalletService extends SolanaWalletService {
  _OwnershipWalletService(this.walletA, this.walletB);

  final String walletA;
  final String walletB;
  final Map<String, List<WalletTransaction>> history =
      <String, List<WalletTransaction>>{};
  Completer<void>? historyStarted;
  Completer<void>? releaseHistory;

  @override
  Future<double> getBalance(String publicKey) async => 1;

  @override
  Future<List<TokenBalance>> getTokenBalances(String publicKey) async =>
      const <TokenBalance>[];

  @override
  Future<List<WalletTransaction>> getTransactionHistory(
    String publicKey, {
    int limit = 25,
    String? beforeSignature,
  }) async {
    if (publicKey == walletB && releaseHistory != null) {
      final started = historyStarted;
      if (started != null && !started.isCompleted) started.complete();
      await releaseHistory!.future;
    }
    return history[publicKey] ?? const <WalletTransaction>[];
  }
}

Future<AppLocalizations> _open(
    WidgetTester tester, Widget page, WalletProvider wallet,
    {_Gate? gate, PlatformProvider? platform}) async {
  final prior = FlutterError.onError;
  final nav = GlobalKey<NavigatorState>();
  final errors = await pumpProductSurface(
    tester,
    size: const Size(800, 2000),
    child: const Scaffold(),
    navigatorKey: nav,
    profileProvider: _Profile(),
    extraProviders: [
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ChangeNotifierProvider<SecurityGateProvider>.value(
          value: gate ?? _Gate()),
      ChangeNotifierProvider<PlatformProvider>.value(
          value: platform ?? PlatformProvider()),
    ],
  );
  FlutterError.onError = prior;
  expect(errors, isEmpty);
  unawaited(
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page)));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump();
  return AppLocalizations.of(tester.element(find.byWidget(page)))!;
}

/// Account A's list was read, then account B signed in with its own wallet.
/// B's own list is held back until the service releases it.
Future<(_OwnershipWalletService, WalletProvider)> _walletOfBWithListOfA(
    String senderA, String senderB) async {
  final service = _OwnershipWalletService(_address, _recipient)
    ..history[_address] = <WalletTransaction>[
      WalletTransaction(
        id: 'account-a-incoming',
        signature: 'account-a-incoming-signature',
        type: TransactionType.receive,
        status: TransactionStatus.confirmed,
        token: 'SOL',
        amount: 1,
        fromAddress: senderA,
        timestamp: DateTime.utc(2026, 12, 28),
      ),
    ]
    ..history[_recipient] = <WalletTransaction>[
      WalletTransaction(
        id: 'account-b-incoming',
        signature: 'account-b-incoming-signature',
        type: TransactionType.receive,
        status: TransactionStatus.confirmed,
        token: 'SOL',
        amount: 2,
        fromAddress: senderB,
        timestamp: DateTime.utc(2026, 12, 29),
      ),
    ];
  final wallet = WalletProvider(solanaWalletService: service, deferInit: true);
  wallet.setCurrentWalletAddressForTesting(_address);
  await wallet.ensureWalletData();
  expect(wallet.getTransactionsByType(TransactionType.receive), hasLength(1));

  BackendApiService().setHttpClient(
    MockClient((_) async => http.Response('{}', 404)),
  );
  AccountSessionFixture.start(accountId: 'account-b', wallet: _recipient);
  addTearDown(AccountSessionFixture.end);
  addTearDown(wallet.dispose);
  addTearDown(() => BackendApiService().setAuthTokenForTesting(null));
  await wallet.applyAuthenticatedWalletResolution(
    walletKnown: true,
    walletAddress: _recipient,
    accountKey: 'account-b',
    loadWalletData: false,
  );
  expect(wallet.currentWalletAddress, _recipient);
  expect(wallet.wallet?.address, _address);
  expect(wallet.holdingsAreCurrent, isFalse);

  service
    ..historyStarted = Completer<void>()
    ..releaseHistory = Completer<void>();
  return (service, wallet);
}

void main() {
  String? clipboard;

  setUp(() {
    clipboard = null;
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = call.arguments['text'] as String;
      }
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      return null;
    });
    const protected = MethodChannel('art.kubus/clipboard');
    messenger.setMockMethodCallHandler(protected, (call) async {
      if (call.method == 'copySensitive') clipboard = call.arguments as String;
      return null;
    });
    addTearDown(() => messenger
      ..setMockMethodCallHandler(SystemChannels.platform, null)
      ..setMockMethodCallHandler(protected, null));
  });

  // Home formerly preferred the loaded object while the next read was pending.
  testWidgets('previous wallet cannot be spoken, copied or counted',
      (tester) async {
    final wallet = _Wallet()
      ..wallet = Wallet(
          id: 'old',
          address: _old,
          name: 'old',
          network: 'devnet',
          totalValue: 0,
          lastUpdated: DateTime.now())
      ..tokens = [_holding('native', 42, symbol: 'SOL')];
    final l = await _open(tester, const WalletHome(), wallet);
    expect(find.bySemanticsLabel(l.walletAddressSemantic(_address)),
        findsOneWidget);
    expect(find.text('111111...1111'), findsOneWidget);
    expect(find.text('42'), findsNothing);
    expect(find.text(l.walletTransactionStatusFailed), findsNothing);
    await tester.tap(find.byTooltip(l.walletCopyAddressTooltip));
    await tester.pump();
    expect(clipboard, _address);
  });

  // Lately dropped status and the fully protected backup entry was inert.
  testWidgets(
      'Lately speaks failure and pending, configured backup stays active',
      (tester) async {
    final l = await _open(tester, const WalletHome(), _Wallet());
    expect(find.text(l.walletTransactionStatusFailed), findsOneWidget);
    expect(find.text(l.walletTransactionStatusPending), findsOneWidget);
    final row = tester
        .widgetList<HomeRow>(find.byType(HomeRow))
        .singleWhere((r) => r.entry.id == 'wallet_home_safety_backup');
    expect(row.entry.inert, isFalse);
  });

  // No-mint payments and unavailable mints both used to retain the old choice.
  test('SOL payment, mint payment and plain address have distinct intent', () {
    String? mint(String raw) => QRScanResult.tryParse(raw)!.paymentMint;
    expect(mint(_address), isNull);
    expect(mint('solana:$_address'), 'native');
    expect(mint('solana:$_address?spl-token=MintB'), 'MintB');
    expect(_Wallet().transactionToken(mint('solana:$_address?spl-token=mintb')),
        isNull);
  });

  test('scanner and Send preserve exact positive QR amount text', () async {
    final inputs = <String>['0.000000001', '1.00004'];
    for (final amountText in inputs) {
      final parsed = QRScanResult.tryParse(
        'solana:$_recipient?amt=$amountText',
      )!;
      expect(parsed.amountText, amountText);
      expect(parsed.displayAmountText, amountText);

      final invalid = QRScanResult.tryParse(
        'solana:$_recipient?amount=1e3',
      )!;
      expect(invalid.displayAmountText, isNull);
    }

    for (final amountText in <String>['0', '0.0', '-1', '1e3', 'NaN']) {
      final parsed = QRScanResult.tryParse(
        'solana:$_recipient?amount=$amountText',
      )!;
      expect(parsed.displayAmountText, isNull, reason: amountText);
    }

    const numericFallback = QRScanResult(
      address: _recipient,
      amount: 0.00000001,
      rawValue: 'test numeric fallback',
    );
    expect(
      numericFallback.displayAmountText,
      TokenAmounts.formatActivity(numericFallback.amount!),
    );
  });

  testWidgets('QR success panel and Send show the same exact amt value',
      (tester) async {
    final l = await _open(
      tester,
      const SendTokenScreen(),
      _Wallet(),
      platform: PlatformProvider(),
    );

    for (final amountText in <String>['0.000000001', '1.00004']) {
      await tester.tap(find.text(l.sendTokenScanQrTooltip));
      // The scanner keeps looking: it never settles.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final scannerState =
          tester.state(find.byType(QRScannerScreen)) as dynamic;
      scannerState.handleRawValueForTesting(
        'solana:$_recipient?amt=$amountText',
      );
      await tester.pump();
      expect(find.text(amountText), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1200));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final amountField = tester
          .widgetList<TextField>(find.byType(TextField))
          .singleWhere((field) => field.controller?.text == amountText);
      expect(amountField.controller!.text, amountText);
    }
  });

  // Only SOL and KUB8 validated. Symbols selected both rows, then the first mint.
  testWidgets('same symbol uses second SPL balance, MAX and exact submission',
      (tester) async {
    final wallet = _Wallet();
    final l = await _open(tester, const SendTokenScreen(), wallet);
    final rows = find.byType(KubusTokenChoiceRow);
    expect(
        tester.widget<KubusTokenChoiceRow>(rows.last).label, contains('MintB'));
    await tester.tap(rows.last);
    await tester.pump();
    await tester.tap(find.text(l.sendTokenMaxButton));
    await tester.pump();
    final fields = find.byType(TextField);
    expect(
        double.parse(tester.widget<TextField>(fields.first).controller!.text),
        greaterThan(1));
    await tester.enterText(fields.first, '2.000000010');
    await tester.enterText(fields.last, _recipient);
    await tester.pump();
    expect(find.textContaining('2.00000001 ABC'), findsWidgets);
    final submit = find.byKey(const Key('send_action_submit'));
    await tester.tap(submit);
    await tester.pump();
    expect(wallet.sent, [('MintB', 2.00000001, _recipient)]);
    // During submission the selector stayed live and receipts read it again.
    await tester.tap(rows.first, warnIfMissed: false);
    await tester.pump();
    expect(tester.widget<KubusTokenChoiceRow>(rows.last).selected, isTrue);
    expect(tester.widget<TextField>(fields.first).enabled, isFalse);
    wallet.submission.complete(WalletTransactionSubmissionResult(
      primaryTransaction: _tx(TransactionStatus.submitted),
      metadata: const {
        'partialErrors': ['fake fee failure']
      },
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      find.textContaining(l.sendTokenSendSuccessToast(
        '2.00000001',
        'ABC (MintB)',
        '${_recipient.substring(0, 6)}...'
            '${_recipient.substring(_recipient.length - 6)}',
      )),
      findsOneWidget,
    );
    expect(find.textContaining(l.walletFeeIncomplete), findsWidgets);
    expect(find.textContaining('fake fee failure'), findsNothing);
    expect(wallet.sent, hasLength(1));
  });

  // The selector used to silently choose another holding after refresh.
  testWidgets('removed mint blocks send even if its symbol remains',
      (tester) async {
    final wallet = _Wallet();
    final l = await _open(tester, const SendTokenScreen(), wallet);
    await tester.tap(find.byType(KubusTokenChoiceRow).last);
    await tester.enterText(find.byType(TextField).first, '0.1');
    await tester.enterText(find.byType(TextField).last, _address);
    wallet.removeLast();
    await tester.pump();
    expect(find.text(l.walletTokenMissing), findsWidgets);
    expect(
        tester
            .widget<KubusButton>(find.byKey(const Key('send_action_submit')))
            .onPressed,
        isNull);
    expect(wallet.sent, isEmpty);
  });

  // Fixed precision displayed zero. Swap reused a quote solely by fee bps.
  test('one raw unit survives display and quotes bind both mints and amount',
      () {
    final sol = _holding('native', 1, symbol: 'SOL');
    // Multiplying by 1e9 and flooring used to turn 15 lamports into 14.
    expect(sol.enteredUnits('0.000000015'), BigInt.from(15));
    final from = _holding('MintA', 1, symbol: 'SOL');
    final to = _holding('MintB', 2);
    const quote = SwapQuote(
        inputMint: 'MintA',
        outputMint: 'MintB',
        inputDecimals: 9,
        outputDecimals: 9,
        inputAmountRaw: 1,
        outputAmountRaw: 2,
        minOutputAmountRaw: 1,
        priceImpactPct: 0,
        slippageBps: 50,
        marketInfos: [],
        routePlan: [],
        rawRoute: {});
    expect(from.enteredUnits('0.0000000001'), isNull);
    expect(from.displayUnits(BigInt.one), '0.000000001');
    expect(quote.matchesTrade(from, to, 1, 50), isTrue);
    expect(quote.matchesTrade(to, from, 1, 50), isFalse);
    expect(quote.matchesTrade(from, to, 2, 50), isFalse);
    expect(quote.matchesTrade(from, to, 1, 100), isFalse);
    expect(quote.outputText, '0.000000002');
    expect(
        WalletTransactionSubmissionResult(
            primaryTransaction: _tx(TransactionStatus.submitted),
            metadata: const {'feeSettlementStatus': 'failed'}).feeFailed,
        isTrue);
  });

  // The old action used the entire balance without pricing the signatures.
  testWidgets('SOL MAX keeps the quoted network fee for all three legs',
      (tester) async {
    final sol = _holding('native', 1, symbol: 'SOL');
    final wallet = _Wallet()..tokens = [sol];
    final l = await _open(tester, const SendTokenScreen(), wallet);
    await tester.tap(find.text(l.sendTokenMaxButton));
    await tester.pump();
    final amount = tester.widget<TextField>(find.byType(TextField).first);
    final units = sol.enteredUnits(amount.controller!.text)!;
    expect(units + sol.feeUnits(units) + BigInt.from(21000),
        lessThanOrEqualTo(sol.balanceUnits));
  });

  // Details fixed network fees at six places and the card used exponents.
  testWidgets('activity card and details preserve a lamport', (tester) async {
    final tx = _tx(TransactionStatus.confirmed).copyWith(
      amount: 1e-9,
      feeAmount: 1e-9,
      feeTokenMint: 'native',
      direction: WalletTransactionDirection.outgoing,
    );
    await _open(
        tester,
        Scaffold(
            body: SingleChildScrollView(
                child: WalletTransactionCard(
                    transaction: tx, initiallyExpanded: true))),
        _Wallet());
    expect(find.text('-0.000000001 ABC'), findsOneWidget);
    expect(find.text('0.000000001 SOL'), findsOneWidget);
  });

  // Swap previously re-enabled its old quote on a lost submission reply.
  testWidgets('unknown swap discards both amounts and the quote',
      (tester) async {
    final wallet = _Wallet();
    final l = await _open(tester, const TokenSwap(), wallet);
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, '0.000000001');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    final submit = find.byKey(const Key('wallet_swap_submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    expect(wallet.sent, [('MintB', 1e-9, 'MintA')]);
    wallet.submission.completeError(const SolanaSubmissionUnknown());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining(l.walletSubmissionUnknown), findsWidgets);
    expect(wallet.refreshes, 1);
    expect(tester.widget<TextField>(fields.first).controller!.text, isEmpty);
    expect(tester.widget<TextField>(fields.last).controller!.text, isEmpty);
    expect(tester.widget<KubusButton>(submit).onPressed, isNull);
  }, skip: !AppConfig.isFeatureEnabled('tokenSwap'));

  // A dropped RPC response previously left a ready-to-repeat payment.
  for (final amount in ['0.1', '0.2']) {
    testWidgets('a payment that had arrived is said, then $amount is sent',
        (tester) async {
      final wallet = _Wallet();
      final l = await _open(tester, const SendTokenScreen(), wallet);
      final fields = find.byType(TextField);
      await tester.enterText(fields.first, '0.1');
      await tester.enterText(fields.last, _recipient);
      await tester.pump();
      await tester.tap(find.byKey(const Key('send_action_submit')));
      await tester.pump();
      var acknowledged = 0;
      wallet.submission
          .completeError(SolanaPaymentArrived(() async => acknowledged++));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
          find.textContaining(l.walletEarlierPaymentArrived), findsOneWidget);
      expect(find.textContaining(l.walletSubmissionUnknown), findsNothing);
      expect(tester.widget<TextField>(fields.first).controller!.text, isEmpty);
      expect(acknowledged, 0);
      // Sending the same again with the sentence on the page is on purpose. A
      // different payment says nothing about the first one: its record stays.
      await tester.enterText(fields.first, amount);
      await tester.enterText(fields.last, _recipient);
      await tester.pump();
      await tester.tap(find.byKey(const Key('send_action_submit')));
      await tester.pump();
      expect(acknowledged, amount == '0.1' ? 1 : 0);
    });
  }

  for (final unknown in [true, false]) {
    testWidgets('only an uncertain send clears and refreshes, unknown=$unknown',
        (tester) async {
      final wallet = _Wallet();
      final l = await _open(tester, const SendTokenScreen(), wallet);
      final fields = find.byType(TextField);
      await tester.enterText(fields.first, '0.1');
      await tester.enterText(fields.last, _recipient);
      await tester.pump();
      await tester.tap(find.byKey(const Key('send_action_submit')));
      await tester.pump();
      wallet.submission.completeError(unknown
          ? const SolanaSubmissionUnknown()
          : const SolanaWalletSendException('refused'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
          find.textContaining(
              unknown ? l.walletSubmissionUnknown : l.sendTokenSendFailedToast),
          findsWidgets);
      expect(wallet.sent, hasLength(1));
      expect(wallet.refreshes, unknown ? 1 : 0);
      expect(tester.widget<TextField>(fields.first).controller!.text,
          unknown ? '' : '0.1');
      expect(tester.widget<TextField>(fields.last).controller!.text,
          unknown ? '' : _recipient);
      if (unknown) {
        // The global persistent toast used to follow the next signer.
        wallet.setCurrentWalletAddressForTesting(_recipient);
        await tester.pump();
        expect(find.textContaining(l.walletSubmissionUnknown), findsNothing);
      }
    });
  }

  // Receive resolved the first symbol again when constructing a request.
  testWidgets('an earlier recipient changes the address and nothing else',
      (tester) async {
    final wallet = _Wallet()
      ..payments = [
        _tx(TransactionStatus.finalized).copyWith(
          toAddress: _recipient,
          direction: WalletTransactionDirection.outgoing,
          token: 'SOL',
          tokenMint: 'native',
          metadata: const <String, dynamic>{},
        ),
      ];
    final l = await _open(tester, const SendTokenScreen(), wallet);
    expect(find.text(l.sendTokenScanQrTooltip), findsOneWidget);

    final row = find.byWidgetPredicate(
        (w) => w is KubusOptionRow && w.label.startsWith('A8FtJ7'));
    await tester.ensureVisible(row.first);
    await tester.tap(row.first);
    await tester.pumpAndSettle();
    expect(find.text(_recipient), findsOneWidget);
    // Nothing was typed yet, so nothing is wrong yet.
    expect(find.text(l.sendTokenAmountRequiredError), findsNothing);
    expect(
      tester
          .widgetList<KubusTokenChoiceRow>(find.byType(KubusTokenChoiceRow))
          .where((choice) => choice.selected)
          .single
          .label,
      contains('ABC'),
    );
  });

  testWidgets('scanning is offered only where the app can scan',
      (tester) async {
    final l = await _open(tester, const SendTokenScreen(), _Wallet(),
        platform: _NoScanner());
    expect(find.text(l.sendTokenSidebarRecipientsTitle), findsWidgets);
    expect(find.text(l.sendTokenScanQrTooltip), findsNothing);
  });

  testWidgets('receive QR and copied request keep the second mint',
      (tester) async {
    final wallet = _Wallet();
    final l = await _open(tester, const ReceiveTokenScreen(), wallet);
    await tester.tap(find.byType(KubusTokenChoiceRow).last);
    await tester.pump();
    expect(find.textContaining('MintB'), findsWidgets);
    await tester.tap(find.text(l.postDetailCopyLink));
    await tester.pump();
    expect(Uri.parse(clipboard!).queryParameters['spl-token'], 'MintB');
    expect(find.byKey(ValueKey(clipboard!)), findsOneWidget);
    wallet.removeLast();
    await tester.pump();
    expect(find.byKey(ValueKey(clipboard!)), findsNothing);
    expect(find.text(l.walletTokenMissing), findsWidgets);
  });

  testWidgets('a failed balance names itself and keeps the address QR usable',
      (tester) async {
    final wallet = _Wallet()..balanceFailed = true;
    final l = await _open(tester, const ReceiveTokenScreen(), wallet);

    expect(find.text(l.receiveTokenBalanceDidNotLoad), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text(_address), findsOneWidget);
    expect(find.text(l.commonDidNotLoad), findsNothing);
    await tester.tap(find.text(l.receiveTokenCopyAddressButton));
    await tester.pump();
    expect(clipboard, _address);
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text(l.commonRetry));
    await tester.pump();
    expect(wallet.dataRefreshes, 1);
  });

  testWidgets('receive keeps retained incoming rows and their copy action',
      (tester) async {
    const sender = 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2';
    final wallet = _Wallet()
      ..historyFailed = true
      ..clearHistoryFailureOnRefresh = true
      ..retainedIncoming = <WalletTransaction>[
        WalletTransaction(
          id: 'retained-incoming',
          signature: 'retained-incoming-signature',
          type: TransactionType.receive,
          status: TransactionStatus.confirmed,
          token: 'SOL',
          amount: 1,
          fromAddress: sender,
          timestamp: DateTime.utc(2026, 12, 28),
        ),
      ];
    final l = await _open(tester, const ReceiveTokenScreen(), wallet);

    expect(find.text(l.receiveTokenActivityDidNotLoad), findsOneWidget);
    expect(find.text(l.receiveTokenSidebarNoActivityDescription), findsNothing);
    final senderRow = find.textContaining(sender.substring(0, 4));
    expect(senderRow, findsOneWidget);
    await tester.ensureVisible(senderRow);
    await tester.pump();
    await tester.tap(senderRow);
    await tester.pump();
    expect(clipboard, sender);

    await tester.pump(const Duration(seconds: 3));
    await tester.ensureVisible(find.text(l.commonRetry));
    await tester.pump();
    await tester.tap(find.text(l.commonRetry));
    await tester.pump();
    expect(wallet.dataRefreshes, 1);
    expect(find.text(l.receiveTokenActivityDidNotLoad), findsNothing);
    expect(find.text(l.receiveTokenSidebarNoActivityDescription), findsNothing);
    expect(find.textContaining(sender.substring(0, 4)), findsOneWidget);
  });

  testWidgets(
      'receive hides A senders until B holdings finish loading, then copies B',
      (tester) async {
    const senderA = 'SenderFromAccountA111111111111111111111';
    const senderB = 'SenderFromAccountB222222222222222222222';
    final (service, wallet) = await _walletOfBWithListOfA(senderA, senderB);
    final pending = wallet.ensureWalletData();
    await service.historyStarted!.future;
    final l10n = await _open(tester, const ReceiveTokenScreen(), wallet);

    expect(find.text(_recipient), findsOneWidget);
    expect(find.textContaining(senderA.substring(0, 6)), findsNothing);
    expect(clipboard, isNull);

    service.releaseHistory!.complete();
    await pending;
    await tester.pump();
    final senderRow = find.textContaining(senderB.substring(0, 6));
    expect(senderRow, findsOneWidget);
    await tester.ensureVisible(senderRow);
    await tester.pump();
    await tester.tap(senderRow);
    await tester.pump();
    expect(clipboard, senderB);
    expect(find.text(l10n.receiveTokenActivityDidNotLoad), findsNothing);
  });

  testWidgets('the history of a new wallet opens at once and waits for its own',
      (tester) async {
    const senderA = 'SenderFromAccountA111111111111111111111';
    const senderB = 'SenderFromAccountB222222222222222222222';
    final (service, wallet) = await _walletOfBWithListOfA(senderA, senderB);
    final l10n = await _open(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => unawaited(showWalletTransactionHistory(context)),
          child: const Text('history'),
        ),
      ),
      wallet,
    );

    await tester.tap(find.text('history'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
        find.text(l10n.settingsTransactionHistoryDialogTitle), findsOneWidget);
    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.byType(WalletTransactionCard), findsNothing);

    service.releaseHistory!.complete();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(InlineLoading), findsNothing);
    final card = tester
        .widget<WalletTransactionCard>(find.byType(WalletTransactionCard));
    expect(card.transaction.fromAddress, senderB);
  });

  for (final failedPart in <String>['balance', 'token list']) {
    testWidgets(
        'receive does not claim empty history after $failedPart failure',
        (tester) async {
      final wallet = _Wallet()..historyWasRead = false;
      if (failedPart == 'balance') {
        wallet.balanceFailed = true;
      } else {
        wallet.tokenListFailed = true;
      }
      final l = await _open(tester, const ReceiveTokenScreen(), wallet);

      expect(find.text(l.receiveTokenActivityDidNotLoad), findsOneWidget);
      expect(
          find.text(l.receiveTokenSidebarNoActivityDescription), findsNothing);
    });
  }

  testWidgets('receive says no activity after an empty history was read',
      (tester) async {
    final wallet = _Wallet()..historyWasRead = true;
    final l = await _open(tester, const ReceiveTokenScreen(), wallet);

    expect(find.text(l.receiveTokenActivityDidNotLoad), findsNothing);
    expect(
        find.text(l.receiveTokenSidebarNoActivityDescription), findsOneWidget);
  });

  testWidgets('without an address Receive shows one reason and no QR',
      (tester) async {
    final wallet = _Wallet()..setCurrentWalletAddressForTesting(null);
    final l = await _open(tester, const ReceiveTokenScreen(), wallet);

    expect(find.byType(QrImageView), findsNothing);
    expect(find.text(l.receiveTokenQrRequiresWallet), findsOneWidget);
    expect(find.text(l.receiveTokenRequiresWalletToReceive), findsNothing);
    expect(find.text(l.receiveTokenFinishSetupToShare), findsNothing);
  });

  // Comparing only final text and token let stale MAX overwrite a new payment.
  for (final change in ['address', 'clear', 'token', 'wallet', 'network']) {
    testWidgets('MAX ignores an old answer after changing $change',
        (tester) async {
      final wallet = _Wallet()
        ..tokens = [_holding('native', 1, symbol: 'SOL'), _holding('MintB', 5)]
        ..feeAnswer = Completer<int>();
      final l = await _open(tester, const SendTokenScreen(), wallet);
      final fields = find.byType(TextField);
      await tester.tap(find.text(l.sendTokenMaxButton));
      await tester.pump();
      if (change == 'address') await tester.enterText(fields.last, _recipient);
      if (change == 'clear') {
        await tester.enterText(fields.first, '0.2');
        await tester.enterText(fields.first, '');
      }
      if (change == 'token') {
        final rows = find.byType(KubusTokenChoiceRow);
        await tester.tap(rows.last);
        await tester.pump();
        await tester.tap(rows.first);
      }
      if (change == 'wallet') {
        wallet.setCurrentWalletAddressForTesting(_recipient);
        wallet.setCurrentWalletAddressForTesting(_address);
      }
      if (change == 'network') {
        wallet.changeNetwork('fake-network');
        wallet.changeNetwork('devnet');
      }
      wallet.feeAnswer!.complete(5000);
      await tester.pump();
      expect(tester.widget<TextField>(fields.first).controller!.text, isEmpty);
    });
  }

  // Confirmation still exported the phrase through keyboard Cut and Copy.
  testWidgets('confirmation permits paste and select all but no export',
      (tester) async {
    final wallet = _Wallet()
      ..connected = false
      ..storageFailure = true;
    final l = await _open(tester, const ConnectWallet(initialStep: 2), wallet);
    await tester.tap(find.text(l.connectWalletCreateGenerateButton));
    await tester.pump();
    wallet.creation.complete({'address': _address, 'mnemonic': _words});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('mnemonic_phrase_box')), findsOneWidget);
    expect(
        find.text(l.walletCreationRecoveryPhraseStorageFailed), findsOneWidget);
    final field = find.byType(TextField);
    await tester.enterText(field, _words);
    clipboard = 'other';
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    final controller = tester.widget<TextField>(field).controller!;
    expect(controller.selection.textInside(controller.text), _words);
    final editable = tester.state<EditableTextState>(
        find.descendant(of: field, matching: find.byType(EditableText)));
    final toolbar = tester.widget<TextField>(field).contextMenuBuilder!(
        tester.element(field), editable) as AdaptiveTextSelectionToolbar;
    for (final item in toolbar.buttonItems!) {
      expect(item.type,
          anyOf(ContextMenuButtonType.selectAll, ContextMenuButtonType.paste));
    }
    // A screen reader called the field's own Copy and Cut, past both guards.
    final semantics = tester.ensureSemantics();
    await tester.pump();
    final data = tester
        .getSemantics(
            find.descendant(of: field, matching: find.byType(EditableText)))
        .getSemanticsData();
    expect(data.value, _words);
    expect(data.hasAction(SemanticsAction.copy), isFalse);
    expect(data.hasAction(SemanticsAction.cut), isFalse);
    expect(data.hasAction(SemanticsAction.setSelection), isTrue);
    semantics.dispose();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    expect(clipboard, 'other');
    expect(controller.text, _words);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, 'other');
  });

  // An early signer left the page Back action targeting hidden options.
  testWidgets('failed creation releases Back even with a signer',
      (tester) async {
    final wallet = _Wallet()..connected = false;
    var closed = false;
    final page =
        ConnectWallet(initialStep: 2, onRequestClose: () => closed = true);
    final l = await _open(tester, page, wallet);
    await tester.tap(find.text(l.connectWalletCreateGenerateButton));
    await tester.pump();
    wallet.creation.completeError(StateError('fake failure'));
    await tester.pump();
    expect(
        ModalRoute.of(tester.element(find.byType(ConnectWallet)))!
            .popDisposition,
        isNot(RoutePopDisposition.doNotPop));
    tester.widget<KubusPage>(find.byType(KubusPage)).onBack!();
    expect(closed, isTrue);
  });

  testWidgets('Back leaves the step the flow was opened at', (tester) async {
    final wallet = _Wallet()..connected = false;
    for (final step in [0, 1, 3]) {
      var closed = 0;
      final page = ConnectWallet(
          key: ValueKey(step),
          initialStep: step,
          onRequestClose: () => closed++);
      await _open(tester, page, wallet);
      tester.widget<KubusPage>(find.byType(KubusPage)).onBack!();
      await tester.pump();
      expect(closed, 1, reason: 'opened at step $step');
    }
  });

  // Early signer events exposed Start exploring before createWallet returned.
  testWidgets('early signer cannot bypass recovery offer', (tester) async {
    final wallet = _Wallet()
      ..connected = false
      ..storageFailure = true;
    final l = await _open(tester, const ConnectWallet(initialStep: 2), wallet);
    await tester.tap(find.text(l.connectWalletCreateGenerateButton));
    await tester.pump();
    expect(
        find.text(l.connectWalletConnectedStartExploringButton), findsNothing);
    expect(
        await Navigator.of(tester.element(find.byType(ConnectWallet)))
            .maybePop(),
        isTrue);
    await tester.pump();
    expect(find.byType(ConnectWallet), findsOneWidget);
    expect(find.byKey(const Key('mnemonic_phrase_box')), findsNothing);
    // Creation formerly requested a background backend login before consent.
    expect(wallet.creationSync, isFalse);
    wallet.creation.complete({'address': _address, 'mnemonic': _words});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('mnemonic_phrase_box')), findsOneWidget);
    expect(
        find.text(l.walletCreationRecoveryPhraseStorageFailed), findsOneWidget);
    await tester.tap(find.text(l.commonRetry));
    await tester.pump();
    expect(find.byKey(const Key('mnemonic_phrase_box')), findsOneWidget);
    expect(
        find.text(l.walletCreationRecoveryPhraseStorageFailed), findsNothing);
    // System selection previously bypassed sensitive clipboard expiry.
    final phrase = find.descendant(
        of: find.byKey(const Key('mnemonic_phrase_box')),
        matching: find.byType(SelectableText));
    expect(tester.widget<SelectableText>(phrase).enableInteractiveSelection,
        isFalse);
    await tester.tap(find.text(l.commonCopy));
    await tester.pump();
    expect(clipboard, _words);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('mnemonic_phrase_box')), findsNothing);
    await tester.pump(const Duration(seconds: 61));
    expect(clipboard, isNot(_words));
  });

  // Masked copy skipped reauthentication and left an indefinite clipboard copy.
  for (final replace in [false, true]) {
    testWidgets(
        'masked copy verifies and expires after exit, replaced=$replace',
        (tester) async {
      final gate = _Gate();
      final l = await _open(tester, const MnemonicRevealScreen(), _Wallet(),
          gate: gate);
      gate.allow = false;
      await tester.tap(find.text(l.commonCopy));
      await tester.pump();
      expect(gate.checks, 2);
      expect(clipboard, isNull);
      gate.allow = true;
      await tester.tap(find.text(l.commonCopy));
      await tester.pump();
      expect(clipboard, _words);
      expect(find.text('fake-word-1'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('fake-word')), findsNothing);
      await tester.tap(find.text(l.mnemonicRevealShowButton));
      await tester.pump();
      // Shown on purpose, the words are there for a screen reader too.
      expect(find.bySemanticsLabel(RegExp('fake-word')), findsWidgets);
      Navigator.of(tester.element(find.byType(MnemonicRevealScreen))).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 59));
      expect(clipboard, _words);
      if (replace) clipboard = 'later copy';
      await tester.pump(const Duration(seconds: 1));
      expect(clipboard, replace ? 'later copy' : '');
    });
  }
}
