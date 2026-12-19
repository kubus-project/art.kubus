import 'dart:async';

import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/config/api_keys.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _mainnetChainId = 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp';
const _devnetChainId = 'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1';

class _ModalConnector implements ExternalWalletModalConnector {
  _ModalConnector({
    required this.approvedChainIds,
    this.selectedChainId,
    this.delayedMessageResult,
    this.delayedTransactionResult,
  });

  final List<String> approvedChainIds;
  final String? selectedChainId;
  final Completer<dynamic>? delayedMessageResult;
  final Completer<dynamic>? delayedTransactionResult;
  final List<String> requests = <String>[];
  final List<String?> requestedChainIds = <String?>[];

  @override
  bool get isConnected => true;

  @override
  Future<void> initialize(
    BuildContext context,
    ExternalWalletModalCallbacks callbacks,
  ) async {}

  @override
  ExternalWalletModalSession currentSession() =>
      const ExternalWalletModalSession(
        address: 'wallet-test-address',
        walletName: 'Test wallet',
      );

  @override
  Future<void> openModalView() async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<bool> dispatchEnvelope(String uri) async => false;

  @override
  String? solanaChainId() =>
      selectedChainId ??
      (approvedChainIds.isEmpty ? null : approvedChainIds.first);

  @override
  ExternalWalletTransactionChainState transactionChainState() =>
      reownTransactionChainState(approvedChainIds);

  @override
  Future<dynamic> requestSolana({
    required String method,
    required Map<String, dynamic> params,
    String? chainId,
  }) async {
    requests.add(method);
    requestedChainIds.add(chainId);
    if (method == 'solana_signMessage' && delayedMessageResult != null) {
      return delayedMessageResult!.future;
    }
    if (method == 'solana_signTransaction' &&
        delayedTransactionResult != null) {
      return delayedTransactionResult!.future;
    }
    return method == 'solana_signTransaction'
        ? <String, String>{'transaction': 'signed'}
        : <String, String>{'signature': 'signature'};
  }
}

class _BrowserConnector implements BrowserSolanaWalletService {
  _BrowserConnector(
    this.transactionChainState, {
    this.rejectMessage = false,
    this.delayedMessageResult,
    this.delayedTransactionResult,
  });

  @override
  ExternalWalletTransactionChainState transactionChainState;
  final bool rejectMessage;
  final Completer<String>? delayedMessageResult;
  final Completer<String>? delayedTransactionResult;
  final List<String> requests = <String>[];
  int disconnectCalls = 0;

  @override
  Future<List<BrowserSolanaWalletDefinition>>
      discoverCompatibleWallets() async =>
          const <BrowserSolanaWalletDefinition>[];

  @override
  Future<BrowserSolanaWalletConnectionResult> connect({
    required String walletId,
    required String chainId,
  }) async =>
      const BrowserSolanaWalletConnectionResult(
        address: 'wallet-test-address',
        walletName: 'Test wallet',
      );

  @override
  Future<void> disconnect() async {
    disconnectCalls++;
  }

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    if (rejectMessage) throw StateError('Wallet Standard account is stale.');
    if (delayedMessageResult != null) return delayedMessageResult!.future;
    return 'signature';
  }

  @override
  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) async {
    requests.add('sign');
    if (delayedTransactionResult != null) {
      return delayedTransactionResult!.future;
    }
    return 'signed';
  }
}

void main() {
  final signer = ExternalWalletSignerService.instance;

  tearDown(() {
    signer.resetModalConnectorForTesting();
    signer.resetBrowserWalletService();
  });

  test('Reown transactions use Devnet only when the session approves it',
      () async {
    expect(
      reownTransactionChainState(<String>[_mainnetChainId, _devnetChainId]),
      ExternalWalletTransactionChainState.devnet,
      reason: 'Devnet is usable even if Mainnet sorts first or is selected',
    );
    expect(
      reownTransactionChainState(<String>[_mainnetChainId]),
      ExternalWalletTransactionChainState.otherChain,
    );
    expect(
      reownTransactionChainState(null),
      ExternalWalletTransactionChainState.otherChain,
      reason: 'an unavailable or synthetic approval list fails closed',
    );
    expect(
      reownApprovedDevnetTransactionChainId(<String>[_mainnetChainId]),
      isNull,
    );
    expect(
      reownApprovedDevnetTransactionChainId(
        <String>[_mainnetChainId, _devnetChainId],
      ),
      ApiKeys.solanaDevnetChainId,
    );

    final mainnet = _ModalConnector(
      approvedChainIds: <String>[_mainnetChainId],
      selectedChainId: _mainnetChainId,
    );
    signer.replaceModalConnectorForTesting(mainnet);

    expect(await signer.signMessageBase64('sign-in challenge'), 'signature');
    expect(mainnet.requests, ['solana_signMessage'],
        reason: 'mainnet message signing remains available for sign-in');
    mainnet.requests.clear();
    mainnet.requestedChainIds.clear();

    await expectLater(
      signer.signTransactionBase64('unsigned'),
      throwsA(isA<ExternalWalletNetworkMismatchException>()),
    );
    expect(mainnet.requests, isEmpty,
        reason: 'mainnet requests are refused before reaching Reown');

    final devnet = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    );
    signer.replaceModalConnectorForTesting(devnet);
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(devnet.requests, ['solana_signTransaction']);
    expect(devnet.requestedChainIds, [_devnetChainId]);

    final bothApprovedWithoutSelection = _ModalConnector(
      approvedChainIds: <String>[_mainnetChainId, _devnetChainId],
    );
    signer.replaceModalConnectorForTesting(bothApprovedWithoutSelection);
    expect(
      bothApprovedWithoutSelection.solanaChainId(),
      _mainnetChainId,
      reason: 'the session-chain fallback can sort Mainnet first',
    );
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(bothApprovedWithoutSelection.requestedChainIds, [_devnetChainId]);

    final mainnetSelectedWithDevnetApproved = _ModalConnector(
      approvedChainIds: <String>[_mainnetChainId, _devnetChainId],
      selectedChainId: _mainnetChainId,
    );
    signer.replaceModalConnectorForTesting(mainnetSelectedWithDevnetApproved);
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(
        mainnetSelectedWithDevnetApproved.requestedChainIds, [_devnetChainId]);
  });

  test('legacy injected wallet can sign when its chain is not reportable',
      () async {
    final phantom = _BrowserConnector(
      ExternalWalletTransactionChainState.notReported,
    );
    signer.replaceBrowserWalletService(phantom);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Phantom',
    );

    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(phantom.requests, ['sign']);
  });

  test('Wallet Standard accounts are checked against their reported chains',
      () async {
    final devnetState = walletStandardSolanaChainState(['solana:devnet']);
    expect(devnetState, ExternalWalletTransactionChainState.devnet);
    final devnet = _BrowserConnector(devnetState);
    signer.replaceBrowserWalletService(devnet);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(devnet.requests, ['sign']);

    final mainnetState = walletStandardSolanaChainState(['solana:mainnet']);
    expect(mainnetState, ExternalWalletTransactionChainState.otherChain);
    final mainnet = _BrowserConnector(mainnetState);
    signer.replaceBrowserWalletService(mainnet);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );
    await expectLater(
      signer.signTransactionBase64('unsigned'),
      throwsA(isA<StateError>()),
    );
    expect(mainnet.requests, isEmpty,
        reason: 'mainnet must be refused before the browser wallet call');
    expect(signer.connectedAddress, isNull);
    expect(mainnet.disconnectCalls, 1);
  });

  test('stale Wallet Standard message signing uses the disconnect path',
      () async {
    final staleWallet = _BrowserConnector(
      ExternalWalletTransactionChainState.otherChain,
      rejectMessage: true,
    );
    signer.replaceBrowserWalletService(staleWallet);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );

    await expectLater(
      signer.signMessageBase64('sign-in challenge'),
      throwsA(isA<StateError>()),
    );
    expect(signer.connectedAddress, isNull);
    expect(staleWallet.disconnectCalls, 1);
  });

  test('browser transaction signature is discarded after disconnect', () async {
    final pendingSignature = Completer<String>();
    final browser = _BrowserConnector(
      ExternalWalletTransactionChainState.devnet,
      delayedTransactionResult: pendingSignature,
    );
    signer.replaceBrowserWalletService(browser);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );

    final signing = signer.signTransactionBase64('unsigned');
    await Future<void>.delayed(Duration.zero);
    await signer.disconnect();
    pendingSignature.complete('signed-after-disconnect');

    await expectLater(signing, throwsA(isA<StateError>()));
    expect(signer.connectedAddress, isNull);
  });

  test('message signature is discarded after same-address reconnect', () async {
    final pendingSignature = Completer<String>();
    final browser = _BrowserConnector(
      ExternalWalletTransactionChainState.devnet,
      delayedMessageResult: pendingSignature,
    );
    signer.replaceBrowserWalletService(browser);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );

    final signing = signer.signMessageBase64('sign-in challenge');
    await Future<void>.delayed(Duration.zero);
    await signer.disconnect();
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );
    pendingSignature.complete('old-connection-signature');

    await expectLater(signing, throwsA(isA<StateError>()));
    expect(signer.connectedAddress, 'wallet-test-address');
  });

  test('Reown signature is discarded after disconnect', () async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    );
    signer.replaceModalConnectorForTesting(reown);

    final signing = signer.signMessageBase64('sign-in challenge');
    await Future<void>.delayed(Duration.zero);
    await signer.disconnect();
    pendingMessage.complete(<String, String>{'signature': 'old-signature'});

    await expectLater(signing, throwsA(isA<StateError>()));
  });

  test('Reown transaction signature is discarded after disconnect', () async {
    final pendingTransaction = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedTransactionResult: pendingTransaction,
    );
    signer.replaceModalConnectorForTesting(reown);

    final signing = signer.signTransactionBase64('unsigned');
    await Future<void>.delayed(Duration.zero);
    await signer.disconnect();
    pendingTransaction.complete(<String, String>{'transaction': 'old-sig'});

    await expectLater(signing, throwsA(isA<StateError>()));
  });
}
