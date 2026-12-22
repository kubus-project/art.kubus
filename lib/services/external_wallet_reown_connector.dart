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
import 'package:kubus_web3_runtime/reown_appkit.dart';

import '../config/api_keys.dart';
import '../config/build_features.dart';
import '../config/config.dart';
import 'external_wallet_chain_state.dart';
import 'external_wallet_initialization.dart';
import 'external_wallet_modal_connector.dart';

class ReownConnectorConstructionProbe {
  @visibleForTesting
  static int debugConstructionCount = 0;
}

ExternalWalletModalConnector createReownConnector() {
  assert(() {
    ReownConnectorConstructionProbe.debugConstructionCount += 1;
    return true;
  }());
  return _ReownModalConnector();
}

class _ReownModalConnector implements ExternalWalletModalConnector {
  static const String _solanaNamespace = 'solana';

  ReownAppKitModal? _modal;
  BuildContext? _context;
  final ExternalWalletInitializationMemo _initializationMemo =
      ExternalWalletInitializationMemo();
  ReownAppKitModal? _subscribedModal;
  VoidCallback? _modalStateListener;
  void Function(ModalConnect?)? _connectHandler;
  void Function(ModalConnect?)? _updateHandler;
  void Function(ModalDisconnect?)? _disconnectHandler;
  void Function(ModalError?)? _errorHandler;
  void Function(SessionExpire?)? _expireHandler;
  ReownAppKitModalSession? _lastObservedPackageSession;
  ExternalWalletModalSession? _lastObservedSession;
  bool _lastModalOpen = false;
  bool _lastModalConnected = false;

  @override
  bool get isConnected => _modal?.isConnected ?? false;

  @override
  bool get hasWalletSession => _modal?.session != null;

  @override
  BuildContext? get initializedContext => _context;

  @override
  Future<void> initialize(
    BuildContext context,
    ExternalWalletModalCallbacks callbacks,
  ) async {
    if (!BuildFeatures.web3Enabled) return;
    final rootContext = resolveExternalWalletRootContext(context);
    if (!rootContext.mounted) return;
    final projectId = ApiKeys.walletConnectProjectId.trim();
    if (!ApiKeys.hasWalletConnectProjectId) {
      throw StateError('WalletConnect project ID is not configured.');
    }
    if (!ApiKeys.isValidWalletConnectProjectId(projectId)) {
      throw StateError('WalletConnect project ID is not valid.');
    }
    if (_initializationMemo.hasFailure) {
      await _initializationMemo.run(() async {});
      return;
    }

    final existing = _modal;
    if (existing != null) {
      final existingContext = _context;
      if (existingContext != null && existingContext.mounted) {
        // One modal belongs to the app's root navigator for this app run.
        // A different incoming context does not justify a second core while
        // the modal's own root context is still alive.
        _subscribe(existing, callbacks);
        return;
      }

      _unsubscribe(existing);
      _modal = null;
      _context = null;
      // Released in the same step that drops the modal: a remembered success
      // must never stand for a modal that is gone, whatever the awaits below do.
      _initializationMemo.releaseSuccessfulModal();
      // ReownAppKitModal has no public core dispose API. Stop its relay first,
      // then ask the modal to release what its dispose supports. The pinned
      // package leaves ITransfersService and IDWEService registered even after
      // dispose; this branch exists only after the root navigator is unmounted.
      try {
        await existing.appKit?.core.relayClient.disconnect();
      } catch (_) {
        // A relay that never initialized is already disconnected.
      }
      try {
        await existing.dispose();
      } catch (_) {
        // Best effort: the old root is gone and the new core can still start.
      }
      if (!rootContext.mounted) return;
    }
    await _initializationMemo.run(() async {
      ReownAppKitModal? modal;
      try {
        modal = ReownAppKitModal(
          context: rootContext,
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
                  .where(
                    (method) => method != 'solana_signAndSendTransaction',
                  )
                  .toList(),
              events: NetworkUtils.defaultNetworkEvents[_solanaNamespace] ??
                  const <String>[],
            ),
          },
          logLevel: kDebugMode ? LogLevel.error : LogLevel.nothing,
          enableAnalytics: AppConfig.enableAnalytics,
          disconnectOnDispose: false,
        );

        _modal = modal;
        _context = rootContext;
        _subscribe(modal, callbacks);
        await modal.init();
        if (modal.status != ReownAppKitModalStatus.initialized) {
          throw StateError(
            'Reown modal initialization returned status ${modal.status}.',
          );
        }
      } catch (error, stackTrace) {
        if (modal != null) _unsubscribe(modal);
        _context = null;
        // The constructor registers process-wide services before init. Keep
        // the original cause in the debug log and expose only restart guidance.
        AppConfig.debugPrint(
          'ExternalWalletReownConnector.init failed: $error\n$stackTrace',
        );
        Error.throwWithStackTrace(
          StateError(
            'External wallet initialization failed; restart the app to retry.',
          ),
          stackTrace,
        );
      }
    });
  }

  void _subscribe(
    ReownAppKitModal modal,
    ExternalWalletModalCallbacks callbacks,
  ) {
    if (identical(_subscribedModal, modal)) {
      _unsubscribe(modal);
    }
    _subscribedModal = modal;
    _lastObservedPackageSession = modal.session;
    _lastObservedSession = currentSession();
    _lastModalOpen = modal.isOpen;
    _lastModalConnected = modal.isConnected;
    _modalStateListener = () => _observeModalState(modal, callbacks);
    _connectHandler = (event) {
      if (!_isCurrentModal(modal)) return;
      _observeModalState(modal, callbacks);
      callbacks.onConnectOrUpdate();
    };
    _updateHandler = (event) {
      if (!_isCurrentModal(modal)) return;
      _observeModalState(modal, callbacks);
      callbacks.onConnectOrUpdate();
    };
    _disconnectHandler = (event) {
      if (_isCurrentModal(modal)) callbacks.onDisconnect();
    };
    _errorHandler = (event) {
      if (_isCurrentModal(modal)) callbacks.onError(event?.message);
    };
    _expireHandler = (event) {
      if (!_isCurrentModal(modal)) return;
      final topic = event?.topic;
      if (topic != null) callbacks.onSessionExpire(topic);
    };
    modal.addListener(_modalStateListener!);
    modal.onModalConnect.subscribe(_connectHandler!);
    modal.onModalUpdate.subscribe(_updateHandler!);
    modal.onModalDisconnect.subscribe(_disconnectHandler!);
    modal.onModalError.subscribe(_errorHandler!);
    modal.onSessionExpireEvent.subscribe(_expireHandler!);
  }

  bool _isCurrentModal(ReownAppKitModal modal) =>
      identical(_subscribedModal, modal) && identical(_modal, modal);

  void _unsubscribe(ReownAppKitModal modal) {
    if (!identical(_subscribedModal, modal)) return;
    final listener = _modalStateListener;
    if (listener != null) modal.removeListener(listener);
    final connect = _connectHandler;
    if (connect != null) modal.onModalConnect.unsubscribe(connect);
    final update = _updateHandler;
    if (update != null) modal.onModalUpdate.unsubscribe(update);
    final disconnect = _disconnectHandler;
    if (disconnect != null) modal.onModalDisconnect.unsubscribe(disconnect);
    final error = _errorHandler;
    if (error != null) modal.onModalError.unsubscribe(error);
    final expire = _expireHandler;
    if (expire != null) modal.onSessionExpireEvent.unsubscribe(expire);
    _subscribedModal = null;
    _modalStateListener = null;
    _connectHandler = null;
    _updateHandler = null;
    _disconnectHandler = null;
    _errorHandler = null;
    _expireHandler = null;
  }

  void _observeModalState(
    ReownAppKitModal modal,
    ExternalWalletModalCallbacks callbacks,
  ) {
    if (!_isCurrentModal(modal)) return;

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
        !_sameConnection(previousSession, session);
    final modalClosedWithoutSession =
        _lastModalOpen && !modal.isOpen && packageSession == null;

    _lastObservedPackageSession = packageSession;
    _lastObservedSession = session;
    _lastModalOpen = modal.isOpen;
    _lastModalConnected = modal.isConnected;

    if (sessionEnded || sessionReplaced) {
      callbacks.onSessionEnded();
    }
    if (modalClosedWithoutSession) {
      callbacks.onModalClosed();
    }
  }

  bool _sameConnection(
    ExternalWalletModalSession previous,
    ExternalWalletModalSession current,
  ) {
    // Reown copies package session objects for ordinary updates. A matching
    // (topic-or-service, address) tuple keeps those updates in one connection.
    return previous.sessionIdentity == current.sessionIdentity &&
        previous.address == current.address;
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
