import 'dart:async';

import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/config/api_keys.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/external_wallet_signer_matchers.dart';

const _mainnetChainId = 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp';
const _devnetChainId = 'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1';

class _ModalConnector extends ChangeNotifier
    implements ExternalWalletModalConnector {
  _ModalConnector({
    required this.approvedChainIds,
    this.selectedChainId,
    this.delayedMessageResult,
    this.delayedTransactionResult,
  });

  final List<String> approvedChainIds;
  final String? selectedChainId;
  Completer<dynamic>? delayedMessageResult;
  final Completer<dynamic>? delayedTransactionResult;
  String address = 'wallet-test-address';
  String? topic = 'session-topic-a';
  String sessionService = 'phantom';
  String walletName = 'Test wallet';
  final List<String> requests = <String>[];
  final List<String?> requestedChainIds = <String?>[];
  ExternalWalletModalCallbacks? callbacks;
  Object? _packageSessionObject = Object();
  Object? _lastObservedPackageSessionObject;
  ExternalWalletModalSession? _lastObservedSession;
  bool _isObserving = false;
  bool _lastModalOpen = false;
  bool connected = true;
  bool modalOpen = false;
  String? lastDisconnectEventTopic;
  int disconnectSessionCalls = 0;
  bool disconnectSessionThrows = false;

  void updateSession(
      {String? nextAddress,
      String? nextTopic,
      String? nextIdentity,
      String? nextName}) {
    connected = true;
    if (nextAddress != null) address = nextAddress;
    if (nextTopic != null) topic = nextTopic;
    if (nextIdentity != null) sessionService = nextIdentity;
    if (nextName != null) walletName = nextName;
    _packageSessionObject = Object();
    notifyListeners();
    callbacks?.onConnectOrUpdate();
  }

  Future<void> endSessionAndBroadcastDisconnect() async {
    connected = false;
    _packageSessionObject = null;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // Reown resolves the topic inside its delayed callback, from the session
    // that happens to be current when the 200 ms delay ends.
    lastDisconnectEventTopic = currentSession()?.topic;
    callbacks?.onDisconnect();
  }

  void _observeSession() {
    final current = currentSession();
    final previous = _lastObservedSession;
    final packageSessionObject = _packageSessionObject;
    final previousPackageSessionObject = _lastObservedPackageSessionObject;
    final sessionEnded =
        previousPackageSessionObject != null && packageSessionObject == null;
    final sessionReplaced = previousPackageSessionObject != null &&
        packageSessionObject != null &&
        previous != null &&
        current != null &&
        !_sameSession(previous, current);
    final modalClosed = _lastModalOpen && !modalOpen && current == null;

    if (sessionEnded || sessionReplaced) {
      callbacks?.onSessionEnded();
    }
    if (modalClosed) {
      callbacks?.onModalClosed();
    }
    _lastObservedSession = current;
    _lastObservedPackageSessionObject = packageSessionObject;
    _lastModalOpen = modalOpen;
  }

  bool _sameSession(
    ExternalWalletModalSession previous,
    ExternalWalletModalSession current,
  ) {
    return previous.sessionIdentity == current.sessionIdentity &&
        previous.address == current.address;
  }

  void emitSessionExpire(String expiredTopic) {
    callbacks?.onSessionExpire(expiredTopic);
  }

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
    _lastObservedPackageSessionObject = _packageSessionObject;
    _lastObservedSession = currentSession();
    _lastModalOpen = modalOpen;
  }

  @override
  ExternalWalletModalSession? currentSession() {
    if (!connected) return null;

    final currentTopic = (topic ?? '').trim();
    return ExternalWalletModalSession(
      address: address,
      walletName: walletName,
      sessionIdentity: currentTopic.isEmpty ? sessionService : currentTopic,
      topic: currentTopic.isEmpty ? null : currentTopic,
    );
  }

  @override
  Future<void> openModalView() async {
    modalOpen = true;
    notifyListeners();
  }

  void closeModalView() {
    modalOpen = false;
    notifyListeners();
  }

  @override
  Future<void> disconnect() async {
    connected = false;
    _packageSessionObject = null;
    notifyListeners();
  }

  @override
  Future<void> disconnectSession(String expiredTopic) async {
    disconnectSessionCalls++;
    if (topic == expiredTopic) {
      connected = false;
      _packageSessionObject = null;
      notifyListeners();
      if (disconnectSessionThrows) {
        throw StateError('session has already expired');
      }
    }
  }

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

  test('built-in Reown connector session without a topic connects and signs',
      () async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )..topic = null;
    signer.replaceModalConnectorForTesting(reown);

    expect(signer.connectedAddress, 'wallet-test-address');
    expect(signer.connectedWalletName, 'Test wallet');
    expect(await signer.signMessageBase64('sign-in challenge'), 'signature');
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(reown.requests, <String>[
      'solana_signMessage',
      'solana_signTransaction',
    ]);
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
      throwsA(externalWalletNotConnectedError),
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
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'Wallet Standard account is stale.',
        ),
      ),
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

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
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

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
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

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
  });

  testWidgets('same-session Reown update preserves an in-flight signature',
      (tester) async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    );
    signer.replaceModalConnectorForTesting(reown);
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

    final signing = signer.signMessageBase64('sign-in challenge');
    await tester.pump();
    reown.updateSession(nextName: 'Renamed wallet');
    pendingMessage.complete(<String, String>{'signature': 'current-signature'});

    expect(await signing, 'current-signature');
    expect(signer.connectedWalletName, 'Renamed wallet');
  });

  testWidgets('same-identity topicless update preserves a pending signature',
      (tester) async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    )..topic = null;
    signer.replaceModalConnectorForTesting(reown);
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

    final signing = signer.signMessageBase64('sign-in challenge');
    await tester.pump();
    reown.updateSession(nextName: 'Renamed Phantom');
    pendingMessage.complete(<String, String>{'signature': 'same-session'});

    expect(await signing, 'same-session');
    expect(signer.connectedAddress, 'wallet-test-address');
    expect(signer.connectedWalletName, 'Renamed Phantom');
  });

  testWidgets('changed topicless connector identity invalidates pending work',
      (tester) async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    )..topic = null;
    signer.replaceModalConnectorForTesting(reown);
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

    final signing = signer.signMessageBase64('sign-in challenge');
    await tester.pump();
    reown.updateSession(nextIdentity: 'solflare');
    pendingMessage.complete(<String, String>{'signature': 'old-service'});

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
    expect(signer.connectedAddress, 'wallet-test-address');
    expect(signer.isConnected, isTrue);
  });

  testWidgets('Reown expiry invalidates pending signatures once',
      (tester) async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    )..disconnectSessionThrows = true;
    signer.replaceModalConnectorForTesting(reown);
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
    var listenerCalls = 0;
    void listener() => listenerCalls++;
    signer.addListener(listener);
    addTearDown(() => signer.removeListener(listener));

    final signing = signer.signMessageBase64('sign-in challenge');
    await tester.pump();
    reown.emitSessionExpire('session-topic-a');
    expect(signer.connectedAddress, isNull);
    expect(signer.connectedWalletName, isNull);
    expect(signer.isConnected, isFalse);
    await tester.pump();
    expect(reown.disconnectSessionCalls, 1);
    expect(reown.isConnected, isFalse);
    expect(listenerCalls, 1);

    pendingMessage.complete(<String, String>{'signature': 'expired-signature'});
    await expectLater(signing, throwsA(externalWalletNotConnectedError));
    expect(listenerCalls, 1);
  });

  testWidgets('expiry for another Reown topic leaves the session alone',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    );
    signer.replaceModalConnectorForTesting(reown);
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

    reown.emitSessionExpire('another-session-topic');

    expect(signer.connectedAddress, 'wallet-test-address');
    expect(signer.isConnected, isTrue);
    expect(reown.disconnectSessionCalls, 0);
    expect(await signer.signMessageBase64('sign-in challenge'), 'signature');
  });

  testWidgets('old built-in disconnect cannot clear a relabeled WC session',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )..topic = null;
    signer.replaceModalConnectorForTesting(reown);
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

    final oldDisconnectEvent = reown.endSessionAndBroadcastDisconnect();
    reown.updateSession(
      nextAddress: 'reconnected-wallet-address',
      nextTopic: 'session-topic-b',
      nextIdentity: 'walletconnect',
    );
    // Reown's old delayed callback evaluates _currentSession.topic at delivery,
    // so the built-in session's null topic is relabeled as the WC topic.
    await tester.pump(const Duration(milliseconds: 200));
    await oldDisconnectEvent;
    expect(reown.lastDisconnectEventTopic, 'session-topic-b');

    expect(signer.connectedAddress, 'reconnected-wallet-address');
    expect(signer.connectedWalletName, 'Test wallet');
    expect(signer.isConnected, isTrue);
  });

  testWidgets('clearing a topicless session is observed before its event',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    );
    signer.replaceModalConnectorForTesting(reown);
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

    final disconnectEvent = reown.endSessionAndBroadcastDisconnect();
    expect(signer.connectedAddress, isNull);
    expect(signer.connectedWalletName, isNull);
    await tester.pump(const Duration(milliseconds: 200));
    await disconnectEvent;
    expect(reown.lastDisconnectEventTopic, isNull);
    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);
  });

  testWidgets(
      'same-address topicless reconnect rejects the old signature and survives its event',
      (tester) async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    )..topic = null;
    signer.replaceModalConnectorForTesting(reown);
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

    final signing = signer.signMessageBase64('old connection');
    await tester.pump();
    final disconnectEvent = reown.endSessionAndBroadcastDisconnect();
    reown.updateSession();
    pendingMessage.complete(<String, String>{'signature': 'old-signature'});

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
    expect(signer.connectedAddress, 'wallet-test-address');
    expect(signer.isConnected, isTrue);

    await tester.pump(const Duration(milliseconds: 200));
    await disconnectEvent;
    expect(signer.connectedAddress, 'wallet-test-address');

    reown.delayedMessageResult = null;
    expect(await signer.signMessageBase64('new connection'), 'signature');
  });

  testWidgets('old disconnect event cannot fail a new pending connect attempt',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )..topic = null;
    signer.replaceModalConnectorForTesting(reown);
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

    final oldDisconnectEvent = reown.endSessionAndBroadcastDisconnect();
    final connection = signer.connect(context, preferBrowserWallet: false);
    final connectionExpectation = expectLater(
      connection,
      completion(
        isA<ExternalWalletConnectionResult>().having(
          (result) => result.address,
          'address',
          'replacement-phantom-address',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await oldDisconnectEvent;
    expect(reown.lastDisconnectEventTopic, isNull);

    reown.updateSession(nextAddress: 'replacement-phantom-address');
    await tester.pump();
    await connectionExpectation;

    expect(signer.connectedAddress, 'replacement-phantom-address');
    expect(signer.isConnected, isTrue);
  });

  testWidgets('topicless session ignores Reown expiry events', (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )..topic = null;
    signer.replaceModalConnectorForTesting(reown);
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

    reown.emitSessionExpire('unrelated-walletconnect-topic');

    expect(signer.connectedAddress, 'wallet-test-address');
    expect(signer.connectedWalletName, 'Test wallet');
    expect(signer.isConnected, isTrue);
    expect(reown.disconnectSessionCalls, 0);
  });

  testWidgets('same Reown topic and address after reconnect is a new session',
      (tester) async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    );
    signer.replaceModalConnectorForTesting(reown);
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

    final signing = signer.signMessageBase64('sign-in challenge');
    await tester.pump();
    await signer.disconnect();
    reown.updateSession();
    pendingMessage.complete(<String, String>{'signature': 'old-signature'});

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
    expect(signer.connectedAddress, 'wallet-test-address');
    expect(signer.isConnected, isTrue);
  });

  testWidgets('an address change on the Reown topic invalidates old signing',
      (tester) async {
    final pendingMessage = Completer<dynamic>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
      delayedMessageResult: pendingMessage,
    );
    signer.replaceModalConnectorForTesting(reown);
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

    final signing = signer.signMessageBase64('sign-in challenge');
    await tester.pump();
    reown.updateSession(nextAddress: 'changed-address');
    pendingMessage.complete(<String, String>{'signature': 'old-signature'});

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
    expect(signer.connectedAddress, 'changed-address');
    expect(signer.isConnected, isTrue);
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

    await expectLater(signing, throwsA(externalWalletNotConnectedError));
  });
}
