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
import 'package:art_kubus/screens/web3/wallet/send_token_screen.dart';
import 'package:art_kubus/screens/web3/wallet/token_swap.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/wallet_transfer.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/wallet_transaction_card.dart';
import 'package:art_kubus/widgets/wallet/kubus_token_choice_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true) {
    setCurrentWalletAddressForTesting(_address);
  }

  final creation = Completer<Map<String, String>>();
  bool? creationSync;
  final submission = Completer<WalletTransactionSubmissionResult>();
  final sent = <(String, double, String)>[];
  bool connected = true;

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
  Future<void> refreshData() async {}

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
  Future<String?> readCachedMnemonic() async => _words;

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

Future<AppLocalizations> _open(WidgetTester tester, Widget page, _Wallet wallet,
    {_Gate? gate}) async {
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
      ChangeNotifierProvider<PlatformProvider>.value(value: PlatformProvider()),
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

void main() {
  String? clipboard;

  setUp(() {
    clipboard = null;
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
    expect(find.text('42.000'), findsNothing);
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
    expect(find.textContaining('2.00000001 ABC'), findsWidgets);
    expect(find.textContaining(_recipient), findsWidgets);
    expect(find.textContaining('MintB'), findsWidgets);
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
    final wallet = _Wallet()..connected = false;
    final l = await _open(tester, const ConnectWallet(initialStep: 2), wallet);
    await tester.tap(find.text(l.connectWalletCreateGenerateButton));
    await tester.pump();
    wallet.creation.complete({'address': _address, 'mnemonic': _words});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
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

  // Early signer events exposed Start exploring before createWallet returned.
  testWidgets('early signer cannot bypass recovery offer', (tester) async {
    final wallet = _Wallet()..connected = false;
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
