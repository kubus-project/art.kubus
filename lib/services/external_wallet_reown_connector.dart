/// Reown AppKit implementation of [ExternalWalletModalConnector].
///
/// This library is loaded via a `deferred` import from
/// `external_wallet_signer_service.dart`; keep it the ONLY importer of
/// `package:reown_appkit` so the whole WalletConnect stack stays out of the
/// initial web bundle.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:reown_appkit/reown_appkit.dart';

import '../config/api_keys.dart';
import '../config/config.dart';
import 'external_wallet_chain_state.dart';
import 'external_wallet_modal_connector.dart';

ExternalWalletModalConnector createReownConnector() => _ReownModalConnector();

class _ReownModalConnector implements ExternalWalletModalConnector {
  static const String _solanaNamespace = 'solana';

  ReownAppKitModal? _modal;
  BuildContext? _context;
  ReownAppKitModal? _subscribedModal;
  ExternalWalletModalCallbacks? _callbacks;
  ReownAppKitModalSession? _lastObservedPackageSession;
  ExternalWalletModalSession? _lastObservedSession;
  bool _lastModalOpen = false;
  bool _lastModalConnected = false;

  @override
  bool get isConnected => _modal?.isConnected ?? false;

  @override
  Future<void> initialize(
    BuildContext context,
    ExternalWalletModalCallbacks callbacks,
  ) async {
    _callbacks = callbacks;
    final existing = _modal;
    if (existing != null && identical(_context, context)) {
      return;
    }

    _context = context;
    final projectId = ApiKeys.walletConnectProjectId.trim();
    if (projectId.isEmpty || projectId == 'YOUR_WALLETCONNECT_PROJECT_ID') {
      throw StateError('WalletConnect project ID is not configured.');
    }

    final modal = ReownAppKitModal(
      context: context,
      projectId: projectId,
      metadata: const PairingMetadata(
        name: 'art.kubus',
        description: 'Noncustodial art.kubus wallet signing',
        url: 'https://app.kubus.site',
        icons: ['https://app.kubus.site/app-icons/Icon-512.png'],
        redirect: Redirect(
          native: kExternalWalletCallbackUri,
          universal: 'https://app.kubus.site/walletconnect',
        ),
      ),
      optionalNamespaces: {
        _solanaNamespace: RequiredNamespace(
          chains: ReownAppKitModalNetworks.getAllSupportedNetworks(
            namespace: _solanaNamespace,
          ).map((network) => network.chainId).toList(),
          methods: (NetworkUtils.defaultNetworkMethods[_solanaNamespace] ??
                  const <String>[
                    'solana_signMessage',
                    'solana_signTransaction',
                    'solana_signAllTransactions',
                    'solana_signAndSendTransaction',
                  ])
              .where((method) => method != 'solana_signAndSendTransaction')
              .toList(),
          events: NetworkUtils.defaultNetworkEvents[_solanaNamespace] ??
              const <String>[],
        ),
      },
      logLevel: kDebugMode ? LogLevel.error : LogLevel.nothing,
      enableAnalytics: AppConfig.enableAnalytics,
    );
    _modal = modal;
    await modal.init();
    _subscribe(modal);
  }

  void _subscribe(ReownAppKitModal modal) {
    if (identical(_subscribedModal, modal)) return;
    _subscribedModal?.removeListener(_handleModalStateChanged);
    _subscribedModal = modal;
    _lastObservedPackageSession = modal.session;
    _lastObservedSession = currentSession();
    _lastModalOpen = modal.isOpen;
    _lastModalConnected = modal.isConnected;
    modal.addListener(_handleModalStateChanged);
    modal.onModalConnect.subscribe(_handleModalConnect);
    modal.onModalUpdate.subscribe(_handleModalConnect);
    modal.onModalDisconnect.subscribe(_handleModalDisconnect);
    modal.onModalError.subscribe(_handleModalError);
    modal.onSessionExpireEvent.subscribe(_handleSessionExpire);
  }

  void _handleModalConnect(ModalConnect? event) {
    _observeModalState();
    _callbacks?.onConnectOrUpdate();
  }

  void _handleModalDisconnect(ModalDisconnect? event) {
    // Reown computes event.topic at delayed delivery time. It can therefore
    // identify a replacement session, so the signer must not use it to
    // attribute the disconnect.
    _callbacks?.onDisconnect();
  }

  void _handleModalStateChanged() {
    _observeModalState();
  }

  void _observeModalState() {
    final modal = _subscribedModal;
    if (modal == null || !identical(modal, _modal)) return;

    final packageSession = modal.session;
    final session = currentSession();
    final previousPackageSession = _lastObservedPackageSession;
    final previousSession = _lastObservedSession;
    final sessionEnded = previousPackageSession != null &&
        (packageSession == null || (_lastModalConnected && !modal.isConnected));
    final sessionReplaced = previousPackageSession != null &&
        packageSession != null &&
        previousSession != null &&
        session != null &&
        !_sameConnection(
            previousPackageSession, previousSession, packageSession, session);
    final modalClosedWithoutSession =
        _lastModalOpen && !modal.isOpen && packageSession == null;

    _lastObservedPackageSession = packageSession;
    _lastObservedSession = session;
    _lastModalOpen = modal.isOpen;
    _lastModalConnected = modal.isConnected;

    if (sessionEnded || sessionReplaced) {
      _callbacks?.onSessionEnded();
    }
    if (modalClosedWithoutSession) {
      _callbacks?.onModalClosed();
    }
  }

  bool _sameConnection(
    ReownAppKitModalSession previousPackageSession,
    ExternalWalletModalSession previous,
    ReownAppKitModalSession packageSession,
    ExternalWalletModalSession current,
  ) {
    final sameIdentity = previous.sessionIdentity == current.sessionIdentity &&
        previous.address == current.address;
    if (identical(previousPackageSession, packageSession)) {
      return sameIdentity;
    }
    // Reown copies package session objects for ordinary updates. A matching
    // (topic-or-service, address) tuple keeps those updates in one connection.
    return sameIdentity;
  }

  void _handleSessionExpire(SessionExpire? event) {
    final topic = event?.topic;
    if (topic != null) _callbacks?.onSessionExpire(topic);
  }

  void _handleModalError(ModalError? event) {
    _callbacks?.onError(event?.message);
  }

  @override
  ExternalWalletModalSession? currentSession() {
    final modal = _modal;
    final session = modal?.session;
    if (modal == null || session == null) return null;

    final address = (session.getAddress(_solanaNamespace) ?? '').trim();
    final topic = (session.topic ?? '').trim();
    final sessionIdentity = topic.isEmpty ? session.sessionService.name : topic;
    if (address.isEmpty || sessionIdentity == 'none') return null;
    final walletName = (session.connectedWalletName ??
            modal.selectedWallet?.listing.name ??
            '')
        .trim();

    return ExternalWalletModalSession(
      address: address,
      walletName: walletName,
      sessionIdentity: sessionIdentity,
      topic: topic.isEmpty ? null : topic,
    );
  }

  @override
  Future<void> openModalView() async {
    final modal = _modal;
    if (modal == null) {
      throw StateError('External wallet signer is not initialized.');
    }
    await modal.openModalView();
  }

  @override
  Future<void> disconnect() async {
    final modal = _modal;
    if (modal != null && modal.isConnected) {
      await modal.disconnect();
    }
  }

  @override
  Future<void> disconnectSession(String topic) async {
    final modal = _modal;
    if (modal == null || modal.session?.topic != topic) return;
    await modal.disconnect(disconnectAllSessions: false);
  }

  @override
  Future<bool> dispatchEnvelope(String uri) async {
    final modal = _modal;
    if (modal == null) return false;
    return modal.dispatchEnvelope(uri);
  }

  @override
  String? solanaChainId() {
    final modal = _modal;
    final selected = (modal?.selectedChain?.chainId ?? '').trim();
    if (selected.contains(':')) return selected;
    if (selected.isNotEmpty) return '$_solanaNamespace:$selected';

    final sessionChain = (modal?.session?.chainId ?? '').trim();
    if (sessionChain.contains(':')) return sessionChain;
    if (sessionChain.isNotEmpty) return '$_solanaNamespace:$sessionChain';
    return null;
  }

  @override
  ExternalWalletTransactionChainState transactionChainState() {
    return reownTransactionChainState(_approvedSolanaTransactionChainIds());
  }

  Iterable<String>? _approvedSolanaTransactionChainIds() {
    final modal = _modal;
    final session = modal?.session;
    if (modal == null || session == null || session.sessionService.isMagic) {
      // Reown 1.8.3 reports every supported chain for Magic because it cannot
      // identify that session's actual approvals. Treat that synthetic list as
      // unverified instead of granting transaction access to Devnet.
      return null;
    }
    return modal.getApprovedChains(namespace: _solanaNamespace);
  }

  @override
  Future<dynamic> requestSolana({
    required String method,
    required Map<String, dynamic> params,
    String? chainId,
  }) async {
    final modal = _modal;
    final session = modal?.session;
    if (modal == null || session == null) {
      throw StateError('External wallet signer is not connected.');
    }
    final requestChainId = chainId ?? solanaChainId() ?? '';
    if (chainId != null &&
        reownApprovedDevnetTransactionChainId(
              _approvedSolanaTransactionChainIds(),
            ) !=
            chainId) {
      throw StateError(
          'The Reown session has not approved the requested chain.');
    }
    return modal.request(
      topic: session.topic,
      chainId: requestChainId,
      request: SessionRequestParams(
        method: method,
        params: params,
      ),
    );
  }
}
