import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _mainnetChainId = 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp';
const _devnetChainId = 'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1';

class _ModalConnector implements ExternalWalletModalConnector {
  _ModalConnector(this.chainId);

  final String chainId;
  final List<String> requests = <String>[];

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
  String? solanaChainId() => chainId;

  @override
  ExternalWalletTransactionChainState transactionChainState() =>
      externalWalletChainStateFromReportedChainId(chainId);

  @override
  Future<dynamic> requestSolana({
    required String method,
    required Map<String, dynamic> params,
  }) async {
    requests.add(method);
    return method == 'solana_signTransaction'
        ? <String, String>{'transaction': 'signed'}
        : <String, String>{'signature': 'signature'};
  }
}

class _BrowserConnector implements BrowserSolanaWalletService {
  _BrowserConnector(this.transactionChainState);

  @override
  final ExternalWalletTransactionChainState transactionChainState;
  final List<String> requests = <String>[];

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
  Future<void> disconnect() async {}

  @override
  Future<String> signMessageBase64(String messageBase64) async => 'signature';

  @override
  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) async {
    requests.add('sign');
    return 'signed';
  }

  @override
  Future<String> signAndSendTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) async {
    requests.add('send');
    return 'signature';
  }
}

void main() {
  final signer = ExternalWalletSignerService.instance;

  tearDown(() {
    signer.resetModalConnectorForTesting();
    signer.resetBrowserWalletService();
  });

  test('Reown transaction signing and sending require the Devnet chain',
      () async {
    final mainnet = _ModalConnector(_mainnetChainId);
    signer.replaceModalConnectorForTesting(mainnet);

    expect(await signer.signMessageBase64('sign-in challenge'), 'signature');
    expect(mainnet.requests, ['solana_signMessage'],
        reason: 'mainnet message signing remains available for sign-in');
    mainnet.requests.clear();

    await expectLater(
      signer.signTransactionBase64('unsigned'),
      throwsA(isA<ExternalWalletNetworkMismatchException>()),
    );
    await expectLater(
      signer.signAndSendTransactionBase64('unsigned'),
      throwsA(isA<ExternalWalletNetworkMismatchException>()),
    );
    expect(mainnet.requests, isEmpty,
        reason: 'mainnet requests are refused before reaching Reown');

    final devnet = _ModalConnector(_devnetChainId);
    signer.replaceModalConnectorForTesting(devnet);
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(await signer.signAndSendTransactionBase64('unsigned'), 'signature');
    expect(devnet.requests,
        ['solana_signTransaction', 'solana_signAndSendTransaction']);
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
    expect(await signer.signAndSendTransactionBase64('unsigned'), 'signature');
    expect(phantom.requests, ['sign', 'send']);
  });

  test('Wallet Standard accounts are checked against their reported chains',
      () async {
    final devnetState = walletStandardSolanaChainState([_devnetChainId]);
    expect(devnetState, ExternalWalletTransactionChainState.devnet);
    final devnet = _BrowserConnector(devnetState);
    signer.replaceBrowserWalletService(devnet);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(devnet.requests, ['sign']);

    final mainnetState = walletStandardSolanaChainState([_mainnetChainId]);
    expect(mainnetState, ExternalWalletTransactionChainState.otherChain);
    final mainnet = _BrowserConnector(mainnetState);
    signer.replaceBrowserWalletService(mainnet);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );
    await expectLater(
      signer.signTransactionBase64('unsigned'),
      throwsA(isA<ExternalWalletNetworkMismatchException>()),
    );
    expect(mainnet.requests, isEmpty,
        reason: 'mainnet must be refused before the browser wallet call');
  });
}
