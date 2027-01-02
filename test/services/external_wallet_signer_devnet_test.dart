import 'dart:async';

import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_initialization.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/config/api_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/external_wallet_signer_matchers.dart';

const _mainnetChainId = 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp';
const _devnetChainId = 'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1';

/// The chain state the Wallet Standard adapter reports for an account.
ExternalWalletTransactionChainState _walletStandardState(List<String> chains) {
  final account = WalletStandardAccountSnapshot(
    address: 'wallet-test-address',
    chains: chains,
  );
  return resolveWalletStandardAccount(
    pickedAddress: account.address,
    connectResultAccount: account,
    hasSeenLiveAccount: false,
    currentAccounts: [account],
  ).transactionChainState;
}

Future<Object> _captureOutcome<T>(Future<T> future) => future.then<Object>(
      (value) => value as Object,
      onError: (Object error, StackTrace _) => error,
    );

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
  bool usableSession = true;
  bool throwWhenOpening = false;
  bool closeImmediatelyWhenOpening = false;
  bool clearOnNextInitialize = false;

  /// Thrown by every `initialize` while set. It stands in for the production
  /// connector's memo, which answers a failed start the same way each time
  /// (the memo itself is tested directly below).
  Object? initializationError;

  /// While set, every `initialize` waits for it, so a test can hold a start
  /// open and queue other callers behind it.
  Completer<void>? initializeGate;
  int activeInitializeCalls = 0;
  int maxActiveInitializeCalls = 0;
  int initializeCalls = 0;
  int modalBuilds = 0;
  int sessionEndedCallbackCalls = 0;
  int openModalCalls = 0;
  BuildContext? lastContext;
  BuildContext? _initializedContext;
  Completer<void>? _openModalCompletion;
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
    usableSession = true;
    notifyListeners();
    callbacks?.onConnectOrUpdate();
    if (modalOpen) closeModalView();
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
      sessionEndedCallbackCalls++;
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
  bool get hasWalletSession => _packageSessionObject != null;

  @override
  BuildContext? get initializedContext => _initializedContext;

  @override
  Future<void> initialize(
    BuildContext context,
    ExternalWalletModalCallbacks callbacks,
  ) async {
    initializeCalls++;
    final error = initializationError;
    if (error != null) throw error;
    final gate = initializeGate;
    if (gate != null) {
      activeInitializeCalls++;
      if (activeInitializeCalls > maxActiveInitializeCalls) {
        maxActiveInitializeCalls = activeInitializeCalls;
      }
      try {
        await gate.future;
      } finally {
        activeInitializeCalls--;
      }
    }
    final storedContext = _initializedContext;
    if (storedContext == null || !storedContext.mounted) {
      modalBuilds++;
      _initializedContext = context;
    }
    lastContext = context;
    this.callbacks = callbacks;
    _lastObservedPackageSessionObject = _packageSessionObject;
    _lastObservedSession = currentSession();
    _lastModalOpen = modalOpen;
    if (!_isObserving) {
      addListener(_observeSession);
      _isObserving = true;
    }
    if (clearOnNextInitialize) {
      connected = false;
      _packageSessionObject = null;
      clearOnNextInitialize = false;
      notifyListeners();
    }
  }

  @override
  ExternalWalletModalSession? currentSession() {
    if (!connected || !usableSession) return null;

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
    openModalCalls++;
    modalOpen = true;
    notifyListeners();
    _openModalCompletion = Completer<void>();
    if (closeImmediatelyWhenOpening) closeModalView();
    if (throwWhenOpening) throw StateError('Modal open failed.');
    await _openModalCompletion!.future;
  }

  void closeModalView() {
    modalOpen = false;
    notifyListeners();
    if (_openModalCompletion != null && !_openModalCompletion!.isCompleted) {
      _openModalCompletion!.complete();
    }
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

  /// What the wallet's return envelope does to the session, if anything.
  void Function()? onEnvelope;

  @override
  Future<bool> dispatchEnvelope(String uri) async {
    final apply = onEnvelope;
    if (apply == null) return false;
    apply();
    return true;
  }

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
    this.discoveredWallets = const <BrowserSolanaWalletDefinition>[],
    this.connectionError,
  });

  @override
  ExternalWalletTransactionChainState transactionChainState;
  final bool rejectMessage;
  final Completer<String>? delayedMessageResult;
  final Completer<String>? delayedTransactionResult;
  final List<BrowserSolanaWalletDefinition> discoveredWallets;
  final Object? connectionError;
  final List<String> requests = <String>[];
  int disconnectCalls = 0;

  @override
  Future<List<BrowserSolanaWalletDefinition>>
      discoverCompatibleWallets() async => discoveredWallets;

  @override
  Future<BrowserSolanaWalletConnectionResult> connect({
    required String walletId,
    required String chainId,
  }) async {
    final error = connectionError;
    if (error != null) throw error;
    return const BrowserSolanaWalletConnectionResult(
      address: 'wallet-test-address',
      walletName: 'Test wallet',
    );
  }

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

class _BrowserWalletError implements Exception {
  const _BrowserWalletError(this.code, this.message);

  final int code;
  final String message;

  @override
  String toString() => message;
}

void main() {
  final signer = ExternalWalletSignerService.instance;

  tearDown(() {
    signer.resetModalConnectorForTesting();
    signer.replaceBrowserWalletService(createBrowserSolanaWalletService());
    signer.setConnectEnvironmentForTesting(
      isWeb: false,
      reownAvailable: false,
    );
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
    final devnetState = _walletStandardState(['solana:devnet']);
    expect(devnetState, ExternalWalletTransactionChainState.devnet);
    final devnet = _BrowserConnector(devnetState);
    signer.replaceBrowserWalletService(devnet);
    signer.setBrowserWalletSessionForTesting(
      address: 'wallet-test-address',
      walletName: 'Wallet Standard',
    );
    expect(await signer.signTransactionBase64('unsigned'), 'signed');
    expect(devnet.requests, ['sign']);

    final mainnetState = _walletStandardState(['solana:mainnet']);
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
    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);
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

  testWidgets(
      'old built-in disconnect leaves an unrequested WC session unadopted',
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

    expect(signer.connectedAddress, isNull);
    expect(signer.connectedWalletName, isNull);
    expect(signer.isConnected, isFalse);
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
    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);

    await tester.pump(const Duration(milliseconds: 200));
    await disconnectEvent;
    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);

    final openedModalCount = reown.openModalCalls;
    final reconnected = await signer.connect(
      context,
      preferBrowserWallet: false,
    );
    expect(reconnected.address, 'wallet-test-address');
    expect(reown.openModalCalls, openedModalCount);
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
    expect(signer.connectedAddress, isNull);
    final result = await signer.connect(context, preferBrowserWallet: false);
    expect(result.address, 'wallet-test-address');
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
    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);
    final openedModalCount = reown.openModalCalls;
    final result = await signer.connect(context, preferBrowserWallet: false);
    expect(result.address, 'changed-address');
    expect(reown.openModalCalls, openedModalCount);
    expect(signer.connectedAddress, 'changed-address');
  });

  testWidgets('late approval after close is picked up by explicit Connect',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null
      ..closeImmediatelyWhenOpening = true;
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

    final firstAttempt = signer.connect(context, preferBrowserWallet: false);
    final outcome = await _captureOutcome(firstAttempt);
    expect(outcome, isA<StateError>());
    expect((outcome as StateError).message, 'External wallet disconnected.');

    reown.updateSession(nextAddress: 'late-approved-address');
    expect(signer.connectedAddress, isNull);
    final openedModalCount = reown.openModalCalls;
    final result = await signer.connect(context, preferBrowserWallet: false);
    expect(result.address, 'late-approved-address');
    expect(reown.openModalCalls, openedModalCount);
    expect(signer.connectedAddress, 'late-approved-address');
  });

  testWidgets('a return envelope completes the waiting connect attempt',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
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

    final attempt = signer.connect(context, preferBrowserWallet: false);
    await tester.pump();
    expect(reown.modalOpen, isTrue);
    // The envelope establishes the session before the package's own connect
    // event is delivered.
    reown.onEnvelope = () {
      reown
        ..connected = true
        ..address = 'approved-in-wallet-app'
        .._packageSessionObject = Object();
    };

    final handled = await signer.dispatchEnvelope(
      Uri.parse('${ExternalWalletSignerService.callbackScheme}://'),
    );

    expect(handled, isTrue);
    expect((await attempt).address, 'approved-in-wallet-app');
    expect(signer.connectedAddress, 'approved-in-wallet-app');
    reown.closeModalView();
    await tester.pump();
    expect(signer.connectedAddress, 'approved-in-wallet-app');
  });

  testWidgets('a return envelope never adopts another account by itself',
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
    expect(signer.connectedAddress, 'wallet-test-address');
    var notifications = 0;
    void count() => notifications++;
    signer.addListener(count);
    addTearDown(() => signer.removeListener(count));

    // The person switched account in the wallet app and came back. No event
    // of the package has been delivered yet: the envelope is the first sign.
    reown.onEnvelope = () {
      reown
        ..address = 'switched-in-wallet-app'
        .._packageSessionObject = Object();
    };
    final handled = await signer.dispatchEnvelope(
      Uri.parse('${ExternalWalletSignerService.callbackScheme}://'),
    );

    expect(handled, isTrue);
    expect(signer.isConnected, isFalse);
    expect(signer.connectedAddress, isNull);
    expect(notifications, 1);
    await expectLater(
      signer.signMessageBase64('challenge'),
      throwsA(externalWalletNotConnectedError),
    );

    final openedModalCount = reown.openModalCalls;
    final result = await signer.connect(context, preferBrowserWallet: false);
    expect(result.address, 'switched-in-wallet-app');
    expect(reown.openModalCalls, openedModalCount);
  });

  testWidgets('one connect attempt is shared and joins across contexts',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
    signer.replaceModalConnectorForTesting(reown);
    late BuildContext firstContext;
    late BuildContext secondContext;
    await tester.pumpWidget(
      Column(
        children: [
          Builder(
            builder: (value) {
              firstContext = value;
              return const SizedBox.shrink();
            },
          ),
          Builder(
            builder: (value) {
              secondContext = value;
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );

    final first = signer.connect(firstContext, preferBrowserWallet: false);
    await tester.pump();
    final initializeCalls = reown.initializeCalls;
    final second = signer.connect(secondContext, preferBrowserWallet: false);
    expect(reown.openModalCalls, 1);
    expect(reown.initializeCalls, initializeCalls);

    reown.updateSession(nextAddress: 'shared-result-address');
    expect(await first, isA<ExternalWalletConnectionResult>());
    expect(await second, isA<ExternalWalletConnectionResult>());
    expect((await first).address, 'shared-result-address');
    expect((await second).address, 'shared-result-address');
    expect(reown.openModalCalls, 1);
  });

  testWidgets('three screen contexts share one root modal context',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    );
    signer.replaceModalConnectorForTesting(reown);
    late BuildContext firstContext;
    late BuildContext secondContext;
    late BuildContext thirdContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            Builder(
              builder: (value) {
                firstContext = value;
                return const SizedBox.shrink();
              },
            ),
            Builder(
              builder: (value) {
                secondContext = value;
                return const SizedBox.shrink();
              },
            ),
            Builder(
              builder: (value) {
                thirdContext = value;
                return const SizedBox.shrink();
              },
            ),
          ],
        ),
      ),
    );

    final root = resolveExternalWalletRootContext(firstContext);
    expect(identical(root, resolveExternalWalletRootContext(secondContext)),
        isTrue);
    expect(identical(root, resolveExternalWalletRootContext(thirdContext)),
        isTrue);
    await signer.connect(firstContext, preferBrowserWallet: false);
    await signer.connect(secondContext, preferBrowserWallet: false);
    await signer.connect(thirdContext, preferBrowserWallet: false);

    expect(reown.initializeCalls, 1);
    expect(reown.modalBuilds, 1);
  });

  testWidgets('a failed modal start surfaces each time and ends a held session',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    );
    signer.replaceModalConnectorForTesting(reown);
    late BuildContext firstContext;
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey<String>('first-root'),
        home: Builder(
          builder: (value) {
            firstContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await signer.connect(firstContext, preferBrowserWallet: false);
    expect(signer.isConnected, isTrue);

    // A new root navigator: the signer has to initialize again.
    late BuildContext secondContext;
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey<String>('second-root'),
        home: Builder(
          builder: (value) {
            secondContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final failure = StateError(
      'External wallet initialization failed; restart the app to retry.',
    );
    reown.initializationError = failure;
    final callsBefore = reown.initializeCalls;

    await expectLater(
      signer.initialize(secondContext),
      throwsA(same(failure)),
    );
    expect(signer.isConnected, isFalse);
    // Nothing was cached as initialized: the next call asks the connector
    // again and gets the same answer.
    await expectLater(
      signer.initialize(secondContext),
      throwsA(same(failure)),
    );
    expect(reown.initializeCalls, callsBefore + 2);
  });

  testWidgets('callers queued behind one start reach the connector in turn',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null
      ..initializeGate = Completer<void>();
    signer.replaceModalConnectorForTesting(reown);
    late BuildContext firstContext;
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey<String>('first-root'),
        home: Builder(
          builder: (value) {
            firstContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final first = signer.initialize(firstContext);
    await tester.pump();
    expect(reown.initializeCalls, 1);

    // The root navigator is replaced while the first start is still running;
    // two callers from the new root queue behind it.
    late BuildContext secondContext;
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey<String>('second-root'),
        home: Builder(
          builder: (value) {
            secondContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final second = signer.initialize(secondContext);
    final third = signer.initialize(secondContext);
    await tester.pump();
    expect(reown.initializeCalls, 1);

    // The second start is held open by a gate of its own, so the third
    // caller can be watched while that start is still inside the connector.
    final firstGate = reown.initializeGate!;
    final secondGate = Completer<void>();
    reown.initializeGate = secondGate;
    var thirdFinished = false;
    unawaited(third.then((_) => thirdFinished = true));

    firstGate.complete();
    await first;
    await tester.pump();
    expect(reown.initializeCalls, 2);
    expect(thirdFinished, isFalse);

    secondGate.complete();
    await Future.wait(<Future<void>>[second, third]);

    // The second caller initialized for the new root; the third waited for
    // that, found it done and never reached the connector.
    expect(thirdFinished, isTrue);
    expect(reown.maxActiveInitializeCalls, 1);
    expect(reown.initializeCalls, 2);
    expect(reown.modalBuilds, 2);
    expect(
      identical(
        reown.initializedContext,
        resolveExternalWalletRootContext(secondContext),
      ),
      isTrue,
    );
  });

  test('WalletConnect project IDs match the pinned format', () {
    expect(
      ApiKeys.isValidWalletConnectProjectId('0123456789abcdefABCDEF0123456789'),
      isTrue,
    );
    expect(
      ApiKeys.isValidWalletConnectProjectId('0123456789abcdefABCDEF012345678'),
      isFalse,
    );
    expect(
      ApiKeys.isValidWalletConnectProjectId('0123456789abcdefABCDEF012345678g'),
      isFalse,
    );
    expect(ApiKeys.isValidWalletConnectProjectId('abc'), isFalse);
    expect(ApiKeys.isValidWalletConnectProjectId(''), isFalse);
    expect(
      ApiKeys.isValidWalletConnectProjectId('YOUR_WALLETCONNECT_PROJECT_ID'),
      isFalse,
    );
  });

  test('initialization memo remembers a failure for the app run', () async {
    final memo = ExternalWalletInitializationMemo();
    final failure = StateError(
      'External wallet initialization failed; restart the app to retry.',
    );
    var builds = 0;
    expect(memo.hasFailure, isFalse);

    final first = memo.run(() async {
      builds++;
      throw failure;
    });
    await expectLater(first, throwsA(same(failure)));
    expect(memo.hasFailure, isTrue);

    // A failed start is never released: the failed modal stays the only one.
    memo.releaseSuccessfulModal();
    expect(memo.hasFailure, isTrue);
    final second = memo.run(() async {
      builds++;
    });
    await expectLater(second, throwsA(same(failure)));
    expect(builds, 1);
  });

  test('initialization memo shares a pending attempt', () async {
    final memo = ExternalWalletInitializationMemo();
    final gate = Completer<void>();
    var builds = 0;

    final first = memo.run(() async {
      builds++;
      await gate.future;
    });
    // Releasing while the attempt is pending must not open a second build.
    memo.releaseSuccessfulModal();
    final second = memo.run(() async {
      builds++;
    });
    gate.complete();
    await Future.wait(<Future<void>>[first, second]);

    expect(builds, 1);
    expect(memo.hasFailure, isFalse);
  });

  test('initialization memo releases a successful modal', () async {
    final memo = ExternalWalletInitializationMemo();
    var builds = 0;

    await memo.run(() async {
      builds++;
    });
    // Without a release a remembered success is answered without a build.
    await memo.run(() async {
      builds++;
    });
    expect(builds, 1);

    memo.releaseSuccessfulModal();
    await memo.run(() async {
      builds++;
    });
    expect(builds, 2);
  });

  testWidgets('adopting a waiting connection notifies listeners once',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
    signer.replaceModalConnectorForTesting(reown);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await signer.initialize(context);

    var listenerCalls = 0;
    void countListener() => listenerCalls++;
    signer.addListener(countListener);
    addTearDown(() => signer.removeListener(countListener));

    final connection = signer.connect(context, preferBrowserWallet: false);
    await tester.pump();
    reown.updateSession(nextAddress: 'adopted-wallet-address');

    expect((await connection).address, 'adopted-wallet-address');
    expect(signer.connectedAddress, 'adopted-wallet-address');
    expect(listenerCalls, 1);
  });

  testWidgets('disconnect fails a pending connection with the shared error',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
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

    final first = signer.connect(context, preferBrowserWallet: false);
    await tester.pump();
    final second = signer.connect(context, preferBrowserWallet: false);
    expect(reown.openModalCalls, 1);
    final firstOutcome = _captureOutcome(first);
    final secondOutcome = _captureOutcome(second);

    await signer.disconnect();

    final firstError = await firstOutcome;
    expect(firstError, externalWalletNotConnectedError);
    expect(await secondOutcome, same(firstError));
    expect(signer.connectedAddress, isNull);
    reown.closeModalView();
  });

  testWidgets('modal close fails every joined caller once without zone errors',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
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

    final uncaughtErrors = <Object>[];
    final finished = Completer<void>();
    runZonedGuarded(() async {
      final first = signer.connect(context, preferBrowserWallet: false);
      await tester.pump();
      final second = signer.connect(context, preferBrowserWallet: false);
      final firstOutcomeFuture = _captureOutcome(first);
      final secondOutcomeFuture = _captureOutcome(second);
      reown.closeModalView();
      final firstOutcome = await firstOutcomeFuture;
      final secondOutcome = await secondOutcomeFuture;
      expect(firstOutcome, isA<StateError>());
      expect(secondOutcome, same(firstOutcome));
      expect((firstOutcome as StateError).message,
          'External wallet disconnected.');
      finished.complete();
    }, (error, _) {
      uncaughtErrors.add(error);
      if (!finished.isCompleted) finished.complete();
    });
    await finished.future;
    expect(uncaughtErrors, isEmpty);
  });

  testWidgets('post-close timeout is shared by every caller', (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )..usableSession = false;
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

    final first = signer.connect(context, preferBrowserWallet: false);
    await tester.pump();
    final second = signer.connect(context, preferBrowserWallet: false);
    reown.closeModalView();
    await tester.pump();
    await tester.pump(const Duration(minutes: 3));
    final firstOutcome = await _captureOutcome(first);
    final secondOutcome = await _captureOutcome(second);
    expect(firstOutcome, isA<TimeoutException>());
    expect(secondOutcome, same(firstOutcome));
    expect((firstOutcome as TimeoutException).message,
        'External wallet approval timed out.');
  });

  testWidgets('open error fails the shared attempt for all callers',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null
      ..throwWhenOpening = true;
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

    final first = signer.connect(context, preferBrowserWallet: false);
    final second = signer.connect(context, preferBrowserWallet: false);
    await tester.pump();
    final firstOutcome = await _captureOutcome(first);
    final secondOutcome = await _captureOutcome(second);
    expect(firstOutcome, isA<StateError>());
    expect(secondOutcome, same(firstOutcome));
    expect((firstOutcome as StateError).message, 'Modal open failed.');
    expect(reown.openModalCalls, 1);
  });

  testWidgets(
      'called off while the wallet library starts settles and frees a new request',
      (tester) async {
    final gate = Completer<void>();
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null
      ..initializeGate = gate;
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

    final first =
        _captureOutcome(signer.connect(context, preferBrowserWallet: false));
    var firstSettledBeforeRelease = false;
    unawaited(first.then((_) => firstSettledBeforeRelease = true));
    await tester.pump();
    await signer.disconnect();
    await tester.pump(const Duration(milliseconds: 50));

    reown.initializeGate = null;
    final second =
        _captureOutcome(signer.connect(context, preferBrowserWallet: false));
    await tester.pump();
    final secondStartedWhileOldStartWaited = reown.initializeCalls == 2;
    if (secondStartedWhileOldStartWaited && reown.openModalCalls > 0) {
      reown.updateSession(nextAddress: 'new-wallet-after-cancel');
      await tester.pump();
    }
    if (!gate.isCompleted) gate.complete();
    await tester.pump();
    if (reown.openModalCalls > 0 && reown.currentSession() == null) {
      reown.updateSession(nextAddress: 'new-wallet-after-cancel');
      await tester.pump();
    }

    final firstResult = await first;
    final secondResult = await second;
    expect(firstSettledBeforeRelease, isTrue);
    expect(secondStartedWhileOldStartWaited, isTrue);
    expect(firstResult, externalWalletNotConnectedError);
    expect(secondResult, isA<ExternalWalletConnectionResult>());
    expect(reown.openModalCalls, 1);
    expect(signer.connectedAddress, 'new-wallet-after-cancel');
  });

  testWidgets('recognized browser wallet refusal does not open Reown again',
      (tester) async {
    signer.setConnectEnvironmentForTesting(isWeb: true, reownAvailable: true);
    final injected = _BrowserConnector(
      ExternalWalletTransactionChainState.devnet,
      discoveredWallets: const <BrowserSolanaWalletDefinition>[
        BrowserSolanaWalletDefinition(
          id: 'phantom',
          name: 'Phantom',
          source: BrowserSolanaWalletSource.phantomInjected,
          isPhantom: true,
        ),
      ],
      connectionError: StateError('User rejected the request.'),
    );
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
    signer
      ..replaceBrowserWalletService(injected)
      ..replaceModalConnectorForTesting(reown);
    late BuildContext context;
    await tester.pumpWidget(
      Builder(builder: (value) {
        context = value;
        return const SizedBox.shrink();
      }),
    );

    final connection = _captureOutcome(
      signer.connect(context, browserWalletId: 'phantom'),
    );
    await tester.pump();
    final reownChooserCalls = reown.openModalCalls;
    await signer.disconnect();
    await tester.pump();

    expect(reownChooserCalls, 0);
    expect(await connection, isA<StateError>());
  });

  testWidgets('a non-refusal browser error still falls back to Reown',
      (tester) async {
    signer.setConnectEnvironmentForTesting(isWeb: true, reownAvailable: true);
    final injected = _BrowserConnector(
      ExternalWalletTransactionChainState.devnet,
      discoveredWallets: const <BrowserSolanaWalletDefinition>[
        BrowserSolanaWalletDefinition(
          id: 'phantom',
          name: 'Phantom',
          source: BrowserSolanaWalletSource.phantomInjected,
          isPhantom: true,
        ),
      ],
      connectionError: StateError('Browser wallet transport unavailable.'),
    );
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
    signer
      ..replaceBrowserWalletService(injected)
      ..replaceModalConnectorForTesting(reown);
    late BuildContext context;
    await tester.pumpWidget(
      Builder(builder: (value) {
        context = value;
        return const SizedBox.shrink();
      }),
    );

    final connection = signer.connect(context, browserWalletId: 'phantom');
    await tester.pump();
    expect(reown.openModalCalls, 1);
    reown.updateSession(nextAddress: 'reown-after-transport-error');

    expect((await connection).address, 'reown-after-transport-error');
  });

  testWidgets('browser wallet code 4001 does not open Reown again',
      (tester) async {
    signer.setConnectEnvironmentForTesting(isWeb: true, reownAvailable: true);
    final injected = _BrowserConnector(
      ExternalWalletTransactionChainState.devnet,
      discoveredWallets: const <BrowserSolanaWalletDefinition>[
        BrowserSolanaWalletDefinition(
          id: 'phantom',
          name: 'Phantom',
          source: BrowserSolanaWalletSource.phantomInjected,
          isPhantom: true,
        ),
      ],
      connectionError: const _BrowserWalletError(4001, 'Prompt dismissed.'),
    );
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    )
      ..connected = false
      .._packageSessionObject = null;
    signer
      ..replaceBrowserWalletService(injected)
      ..replaceModalConnectorForTesting(reown);
    late BuildContext context;
    await tester.pumpWidget(
      Builder(builder: (value) {
        context = value;
        return const SizedBox.shrink();
      }),
    );

    final connection = _captureOutcome(
      signer.connect(context, browserWalletId: 'phantom'),
    );
    await tester.pump();
    final reownChooserCalls = reown.openModalCalls;
    if (reownChooserCalls > 0) {
      await signer.disconnect();
      await tester.pump();
    }
    await connection;

    expect(reownChooserCalls, 0);
  });

  testWidgets('replaced modal callbacks cannot fail a new attempt',
      (tester) async {
    final reown = _ModalConnector(
      approvedChainIds: <String>[_devnetChainId],
      selectedChainId: _devnetChainId,
    );
    signer.replaceModalConnectorForTesting(reown);
    late BuildContext firstRootContext;
    late BuildContext secondRootContext;
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey<String>('first-root'),
        home: Builder(
          builder: (value) {
            firstRootContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await signer.initialize(firstRootContext);
    final oldCallbacks = reown.callbacks!;

    await tester.pumpWidget(const SizedBox.shrink());
    expect(reown.initializedContext!.mounted, isFalse);
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey<String>('second-root'),
        home: Builder(
          builder: (value) {
            secondRootContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    reown.clearOnNextInitialize = true;
    await signer.initialize(secondRootContext);
    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);
    expect(reown.modalBuilds, 2);
    expect(reown.sessionEndedCallbackCalls, 1);

    reown.connected = false;
    reown._packageSessionObject = null;
    final pending =
        signer.connect(secondRootContext, preferBrowserWallet: false);
    await tester.pump();
    oldCallbacks.onError('late replaced modal error');
    reown.updateSession(nextAddress: 'new-attempt-address');
    expect((await pending).address, 'new-attempt-address');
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
