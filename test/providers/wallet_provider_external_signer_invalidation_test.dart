import 'dart:async';

import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _PendingBrowserSigner implements BrowserSolanaWalletService {
  _PendingBrowserSigner(this.pendingTransaction);

  final Completer<String> pendingTransaction;
  ExternalWalletTransactionChainState state =
      ExternalWalletTransactionChainState.devnet;
  int disconnectCalls = 0;

  @override
  ExternalWalletTransactionChainState get transactionChainState => state;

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
        address: 'provider-wallet-address',
        walletName: 'Test wallet',
      );

  @override
  Future<void> disconnect() async {
    disconnectCalls++;
  }

  @override
  Future<String> signMessageBase64(String messageBase64) async => 'signature';

  @override
  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) =>
      pendingTransaction.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final signer = ExternalWalletSignerService.instance;

  tearDown(() {
    signer.resetBrowserWalletService();
  });

  test('stale signing clears the provider binding and notifies once', () async {
    final pendingTransaction = Completer<String>();
    final browser = _PendingBrowserSigner(pendingTransaction);
    signer.replaceBrowserWalletService(browser);
    signer.setBrowserWalletSessionForTesting(
      address: 'provider-wallet-address',
      walletName: 'Test wallet',
    );

    final provider = WalletProvider(deferInit: true);
    addTearDown(provider.dispose);
    provider.setCurrentWalletAddressForTesting('provider-wallet-address');
    await provider.bindExternalSigner(
      address: 'provider-wallet-address',
      walletName: 'Test wallet',
      syncBackend: false,
    );
    var listenerCalls = 0;
    provider.addListener(() => listenerCalls++);

    final signing = provider.signTransactionBase64('unsigned');
    await Future<void>.delayed(Duration.zero);
    browser.state = ExternalWalletTransactionChainState.otherChain;
    pendingTransaction.complete('signed-after-account-change');

    await expectLater(signing, throwsA(isA<StateError>()));
    expect(browser.disconnectCalls, 1);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.externalSignerName, isNull);
    expect(provider.externalWalletConnected, isFalse);
    expect(listenerCalls, 1);
  });
}
