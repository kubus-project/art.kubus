import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/external_wallet_signer_matchers.dart';
import '../support/account_session_fixture.dart';

const _secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
const _savedPhrase = 'abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon abandon abandon about';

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
  String address = 'provider-wallet-address';
  String sessionIdentity = 'coinbase';
  String? topic;
  ExternalWalletModalCallbacks? callbacks;
  ExternalWalletModalSession? _lastObservedSession;
  bool _isObserving = false;
  bool clearOnNextInitialize = false;
  int initializeCalls = 0;
  int modalBuilds = 0;
  int sessionEndedCallbackCalls = 0;
  bool endOnNextCurrentSessionRead = false;
  int disconnectCalls = 0;
  int openModalCalls = 0;
  Completer<void>? openModalCompletion;
  String? lastDisconnectEventTopic;
  bool handleEnvelope = false;
  BuildContext? _initializedContext;

  @override
  bool get isConnected => connected;

  @override
  bool get hasWalletSession => connected;

  @override
  BuildContext? get initializedContext => _initializedContext;

  @override
  Future<void> initialize(
    BuildContext context,
    ExternalWalletModalCallbacks callbacks,
  ) async {
    initializeCalls++;
    final storedContext = _initializedContext;
    if (storedContext == null || !storedContext.mounted) {
      modalBuilds++;
      _initializedContext = context;
    }
    this.callbacks = callbacks;
    _lastObservedSession = currentSession();
    if (!_isObserving) {
      addListener(_observeSession);
      _isObserving = true;
    }
    if (clearOnNextInitialize) {
      connected = false;
      clearOnNextInitialize = false;
      notifyListeners();
    }
  }

  @override
  ExternalWalletModalSession? currentSession() {
    if (!connected) return null;
    final session = ExternalWalletModalSession(
      address: address,
      walletName: 'Test wallet',
      sessionIdentity: sessionIdentity,
      topic: topic,
    );
    if (endOnNextCurrentSessionRead) {
      endOnNextCurrentSessionRead = false;
      scheduleMicrotask(() {
        connected = false;
        notifyListeners();
      });
    }
    return session;
  }

  @override
  Future<void> openModalView() async {
    openModalCalls++;
    await openModalCompletion?.future;
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls++;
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
    final previous = _lastObservedSession;
    if (previous != null &&
        (current == null ||
            previous.address != current.address ||
            previous.sessionIdentity != current.sessionIdentity)) {
      sessionEndedCallbackCalls++;
      callbacks?.onSessionEnded();
    }
    _lastObservedSession = current;
  }

  void updateSession({required String address, String? sessionIdentity}) {
    this.address = address;
    if (sessionIdentity != null) this.sessionIdentity = sessionIdentity;
    connected = true;
    notifyListeners();
    callbacks?.onConnectOrUpdate();
  }

  Future<void> endSessionAndBroadcastDisconnect() async {
    connected = false;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    lastDisconnectEventTopic = currentSession()?.topic;
    callbacks?.onDisconnect();
  }

  @override
  Future<bool> dispatchEnvelope(String uri) async => handleEnvelope;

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

class _PausedIdentityProvider extends WalletProvider {
  _PausedIdentityProvider() : super(deferInit: true);

  final Completer<void> identityReady = Completer<void>();
  final Completer<void> resumeBinding = Completer<void>();

  @override
  Future<EncryptedWalletBackupDefinition?> refreshEncryptedWalletBackupStatus({
    String? walletAddress,
    bool notify = true,
  }) async =>
      null;

  @override
  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) async {
    await super.setReadOnlyWalletIdentity(
      address,
      persist: persist,
      // The race concerns the identity commit. Avoid unrelated wallet and
      // backend reads so the test pauses at the binding boundary itself.
      loadData: false,
      syncBackend: syncBackend,
      expectedAuthEpoch: expectedAuthEpoch,
      accountScope: accountScope,
      sessionStillValid: sessionStillValid,
      expectedAccountKey: expectedAccountKey,
    );
    if (!identityReady.isCompleted) identityReady.complete();
    await resumeBinding.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final signer = ExternalWalletSignerService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A device that answers and holds no phrase. An account link reads the
    // store first, and an unreadable one next to a current wallet is refused.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, null);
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

  testWidgets(
      'account-link rejects a session that ends before its binding continuation',
      (tester) async {
    final modal = _SessionModalConnector()..connected = false;
    signer.replaceModalConnectorForTesting(modal);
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

    final provider = WalletProvider(deferInit: true);
    addTearDown(provider.dispose);
    provider.setCurrentWalletAddressForTesting('original-wallet-address');
    final beforeLink = provider.currentWalletAddress;
    var listenerCalls = 0;
    provider.addListener(() => listenerCalls++);
    modal.openModalCompletion = Completer<void>();

    final accountLink = provider.connectExternalWalletForAccountLink(context);
    await tester.pump();
    expect(modal.openModalCalls, 1);
    modal.endOnNextCurrentSessionRead = true;
    modal.updateSession(address: 'provider-wallet-address');
    await expectLater(accountLink, throwsA(externalWalletNotConnectedError));
    modal.openModalCompletion!.complete();
    await tester.pump();

    expect(provider.currentWalletAddress, beforeLink);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.externalSignerName, isNull);
    expect(provider.externalWalletConnected, isFalse);
    expect(provider.hasExternalSignerInvalidationListenerForTesting, isFalse);
    expect(signer.isConnected, isFalse);
    expect(modal.disconnectCalls, 0);
    expect(listenerCalls, 0);
  });

  testWidgets('account-link binding invalidates when its session ends later',
      (tester) async {
    final modal = _SessionModalConnector();
    signer.replaceModalConnectorForTesting(modal);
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

    final provider = WalletProvider(deferInit: true);
    addTearDown(provider.dispose);
    final address = await provider.connectExternalWalletForAccountLink(context);
    expect(address, 'provider-wallet-address');
    expect(provider.externalWalletConnected, isTrue);
    expect(provider.canTransact, isTrue);
    expect(provider.hasExternalSignerInvalidationListenerForTesting, isTrue);

    var listenerCalls = 0;
    provider.addListener(() => listenerCalls++);
    final disconnectEvent = modal.endSessionAndBroadcastDisconnect();
    await tester.pump(const Duration(milliseconds: 200));
    await disconnectEvent;

    expect(provider.externalSignerAddress, isNull);
    expect(provider.externalSignerName, isNull);
    expect(provider.externalWalletConnected, isFalse);
    expect(provider.hasExternalSignerInvalidationListenerForTesting, isFalse);
    expect(provider.currentWalletAddress, address);
    expect(provider.canTransact, isFalse);
    expect(listenerCalls, 1);
  });

  testWidgets('an outside wallet waits for the cached phrase to be saved',
      (tester) async {
    final values = <String, String>{'cached_mnemonic': _savedPhrase};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, (call) async {
      final args = (call.arguments as Map?) ?? const {};
      final key = args['key'] as String?;
      if (call.method == 'read') return values[key];
      if (call.method == 'write') values[key!] = args['value'] as String;
      if (call.method == 'delete') values.remove(key);
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, null));
    AccountSessionFixture.start(accountId: 'account-b');
    addTearDown(AccountSessionFixture.end);

    final walletAddress =
        (await SolanaWalletService().derivePreferredKeyPair(_savedPhrase))
            .address;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      PreferenceKeys.linkWalletMadeForV1,
      '$walletAddress|account-a',
    );

    final modal = _SessionModalConnector();
    signer.replaceModalConnectorForTesting(modal);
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
    final provider = WalletProvider(deferInit: true);
    addTearDown(provider.dispose);
    await provider.applyAuthenticatedWalletResolution(
      walletKnown: true,
      accountKey: 'account-b',
    );

    await expectLater(
      provider.connectExternalWalletForAccountLink(context),
      throwsA(isA<UnsavedRecoveryPhraseException>()),
    );
    expect(modal.openModalCalls, 0);
    expect(
      await provider.markMnemonicBackedUp(walletAddress: walletAddress),
      isTrue,
    );

    expect(
      await provider.connectExternalWalletForAccountLink(context),
      'provider-wallet-address',
    );
    expect(provider.externalSignerAddress, 'provider-wallet-address');
  });

  testWidgets('Coinbase account update clears old provider binding',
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

    modal.updateSession(address: 'coinbase-new-address');

    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.externalSignerName, isNull);
    expect(provider.externalWalletConnected, isFalse);
    expect(listenerCalls, 1);
    await expectLater(
      signer.signMessageBase64('challenge'),
      throwsA(externalWalletNotConnectedError),
    );

    final openCalls = modal.openModalCalls;
    final result = await signer.connect(context, preferBrowserWallet: false);
    expect(result.address, 'coinbase-new-address');
    expect(modal.openModalCalls, openCalls);
    expect(signer.connectedAddress, 'coinbase-new-address');
  });

  testWidgets('modal restore cleanup clears signer and provider once',
      (tester) async {
    final modal = _SessionModalConnector();
    signer.replaceModalConnectorForTesting(modal);
    late BuildContext firstContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            firstContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await signer.initialize(firstContext);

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

    await tester.pumpWidget(const SizedBox.shrink());
    late BuildContext secondContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            secondContext = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    modal.clearOnNextInitialize = true;
    await signer.initialize(secondContext);

    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.externalWalletConnected, isFalse);
    expect(listenerCalls, 1);
    expect(modal.sessionEndedCallbackCalls, 1);
    expect(modal.modalBuilds, 2);
  });

  testWidgets(
      'connect binding rejects a session that ends during identity load',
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

    final provider = _PausedIdentityProvider();
    addTearDown(provider.dispose);
    var listenerCalls = 0;
    provider.addListener(() => listenerCalls++);
    final binding = provider.connectExternalWallet(
      context,
      preferBrowserWallet: false,
      syncBackend: false,
    );
    await provider.identityReady.future;
    expect(provider.currentWalletAddress, 'provider-wallet-address');
    expect(provider.hasExternalSignerInvalidationListenerForTesting, isFalse);

    final notificationsAtPause = listenerCalls;
    final ended = modal.endSessionAndBroadcastDisconnect();
    expect(signer.isConnected, isFalse);
    expect(listenerCalls, notificationsAtPause);
    await tester.pump(const Duration(milliseconds: 200));
    provider.resumeBinding.complete();
    await expectLater(binding, throwsA(externalWalletNotConnectedError));
    await ended;

    expect(provider.externalWalletConnected, isFalse);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.hasExternalSignerInvalidationListenerForTesting, isFalse);
    expect(signer.isConnected, isFalse);
    expect(listenerCalls, notificationsAtPause);
  });

  testWidgets(
      'failed old bind cannot disconnect a newer session after account replacement',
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

    final provider = _PausedIdentityProvider();
    addTearDown(provider.dispose);
    var listenerCalls = 0;
    provider.addListener(() => listenerCalls++);
    final binding = provider.connectExternalWallet(
      context,
      preferBrowserWallet: false,
      syncBackend: false,
    );
    await provider.identityReady.future;

    modal.updateSession(address: 'replacement-wallet-address');
    expect(signer.connectedAddress, isNull);
    expect(signer.isConnected, isFalse);
    final newer = await signer.connect(context, preferBrowserWallet: false);
    expect(newer.address, 'replacement-wallet-address');
    expect(signer.isConnected, isTrue);

    provider.resumeBinding.complete();
    await expectLater(binding, throwsA(externalWalletNotConnectedError));
    expect(provider.externalWalletConnected, isFalse);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.hasExternalSignerInvalidationListenerForTesting, isFalse);
    expect(signer.connectedAddress, 'replacement-wallet-address');
    expect(signer.isConnected, isTrue);
    expect(listenerCalls, 1);
  });

  testWidgets(
      'wallet return binding rejects a session ended during identity load',
      (tester) async {
    final modal = _SessionModalConnector()..handleEnvelope = true;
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

    final provider = _PausedIdentityProvider();
    addTearDown(provider.dispose);
    var listenerCalls = 0;
    provider.addListener(() => listenerCalls++);
    final returned = provider.dispatchExternalWalletReturn(
      Uri.parse('artkubus://walletconnect?result=connected'),
    );
    await provider.identityReady.future;
    final notificationsAtPause = listenerCalls;

    final ended = modal.endSessionAndBroadcastDisconnect();
    expect(signer.isConnected, isFalse);
    expect(listenerCalls, notificationsAtPause);
    await tester.pump(const Duration(milliseconds: 200));
    provider.resumeBinding.complete();
    await expectLater(returned, throwsA(externalWalletNotConnectedError));
    await ended;

    expect(provider.externalWalletConnected, isFalse);
    expect(provider.externalSignerAddress, isNull);
    expect(provider.hasExternalSignerInvalidationListenerForTesting, isFalse);
    expect(signer.isConnected, isFalse);
    expect(notificationsAtPause, greaterThan(0));
    expect(listenerCalls, notificationsAtPause);
  });
}
