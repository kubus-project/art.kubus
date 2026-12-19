import 'dart:async';

import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/external_wallet_signer_matchers.dart';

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

class _SessionModalConnector extends ChangeNotifier
    implements ExternalWalletModalConnector {
  bool connected = true;
  ExternalWalletModalCallbacks? callbacks;
  ExternalWalletModalSession? _lastObservedSession;
  bool _isObserving = false;
  String? lastDisconnectEventTopic;

  @override
  bool get isConnected => connected;

  @override
  Future<void> initialize(
    BuildContext context,
    ExternalWalletModalCallbacks callbacks,
  ) async {
    this.callbacks = callbacks;
    if (!_isObserving) {
      addListener(_observeSession);
      _isObserving = true;
    }
    _lastObservedSession = currentSession();
  }

  @override
  ExternalWalletModalSession? currentSession() => connected
      ? const ExternalWalletModalSession(
          address: 'provider-wallet-address',
          walletName: 'Test wallet',
          sessionIdentity: 'provider-session-topic',
          topic: 'provider-session-topic',
        )
      : null;

  @override
  Future<void> openModalView() async {}

  @override
  Future<void> disconnect() async {
    connected = false;
    notifyListeners();
  }

  @override
  Future<void> disconnectSession(String topic) async {
    connected = false;
    notifyListeners();
  }

  void _observeSession() {
    final current = currentSession();
    if (_lastObservedSession != null && current == null) {
      callbacks?.onSessionEnded();
    }
    _lastObservedSession = current;
  }

  Future<void> endSessionAndBroadcastDisconnect() async {
    connected = false;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    lastDisconnectEventTopic = currentSession()?.topic;
    callbacks?.onDisconnect();
  }

  @override
  Future<bool> dispatchEnvelope(String uri) async => false;

  @override
  String? solanaChainId() => 'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1';

  @override
  ExternalWalletTransactionChainState transactionChainState() =>
      ExternalWalletTransactionChainState.devnet;

  @override
  Future<dynamic> requestSolana({
    required String method,
    required Map<String, dynamic> params,
    String? chainId,
  }) async =>
      <String, String>{'signature': 'signature'};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final signer = ExternalWalletSignerService.instance;

  tearDown(() {
    signer.resetBrowserWalletService();
    signer.resetModalConnectorForTesting();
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

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
    expect(browser.disconnectCalls, 1);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.externalSignerName, isNull);
    expect(provider.externalWalletConnected, isFalse);
    expect(listenerCalls, 1);
  });

  testWidgets('Reown disconnect clears the provider binding once',
      (tester) async {
    final modal = _SessionModalConnector();
    signer.replaceModalConnectorForTesting(modal);
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (value) {
          context = value;
          return const SizedBox.shrink();
        },
      ),
    );
    await signer.initialize(context);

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

    final disconnectEvent = modal.endSessionAndBroadcastDisconnect();
    await tester.pump(const Duration(milliseconds: 200));
    await disconnectEvent;
    expect(modal.lastDisconnectEventTopic, isNull);

    expect(signer.connectedAddress, isNull);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.externalSignerName, isNull);
    expect(provider.externalWalletConnected, isFalse);
    expect(listenerCalls, 1);
  });
}
