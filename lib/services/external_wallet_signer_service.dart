import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../config/api_keys.dart';
import '../config/build_features.dart';
import '../utils/wallet_utils.dart';
import 'browser_solana_wallet_service.dart';
import 'external_wallet_chain_state.dart';
import 'external_wallet_modal_connector.dart';
import 'external_wallet_reown_connector.dart' deferred as reown_connector;
import 'wallet_reload.dart';

/// A deferred web library can belong to a newer deployment.
class WalletReloadRequired implements Exception {
  const WalletReloadRequired();
}

class ExternalWalletConnectionResult {
  const ExternalWalletConnectionResult({
    required this.address,
    required this.walletName,
    required this.connectionGeneration,
  });

  final String address;
  final String walletName;
  final int connectionGeneration;
}

/// A transaction was refused because Reown or Wallet Standard reports a
/// non-Devnet chain. UI surfaces map this to existing generic send failure
/// copy until dedicated localized network copy is approved.
class ExternalWalletNetworkMismatchException implements Exception {
  const ExternalWalletNetworkMismatchException();
}

class ExternalWalletSignerService extends ChangeNotifier {
  @visibleForTesting
  static int debugConstructionCount = 0;

  ExternalWalletSignerService._() {
    assert(() {
      debugConstructionCount += 1;
      return true;
    }());
  }

  static final ExternalWalletSignerService instance =
      ExternalWalletSignerService._();

  static const String callbackScheme = kExternalWalletCallbackScheme;
  static const String callbackHost = kExternalWalletCallbackHost;
  static const String callbackUri = kExternalWalletCallbackUri;

  BrowserSolanaWalletService _browserWalletService =
      createBrowserSolanaWalletService();
  bool? _isWebForTesting;
  bool? _reownAvailableForTesting;

  // The Reown/WalletConnect stack is by far the largest optional dependency
  // in the web bundle, but it is only needed once a user connects an
  // external wallet. It lives behind a deferred import so dart2js splits it
  // out of main.dart.js; [_loadModalConnector] pulls the part in on demand.
  ExternalWalletModalConnector? _modalConnector;
  Future<void>? _connectorLibraryLoad;
  BuildContext? _context;
  String? _connectedAddress;
  String? _connectedWalletName;
  String? _connectedSessionIdentity;
  String? _connectedSessionTopic;
  _ExternalWalletConnectAttempt? _pendingConnection;
  Future<void>? _initialization;
  int _modalCallbackEpoch = 0;
  bool _hasInitializedModal = false;
  _ExternalWalletConnectorMode _connectorMode =
      _ExternalWalletConnectorMode.none;
  int _connectionGeneration = 0;

  /// Counts how often the person or the app ended the connection, so a request
  /// that was still being prepared does not go on afterwards. Unlike the
  /// generation it stays the same when a held session is taken over.
  int _endings = 0;
  final Set<void Function(Object error)> _endingWaiters =
      <void Function(Object error)>{};

  String? get connectedAddress => _connectedAddress;
  String? get connectedWalletName => _connectedWalletName;
  bool get isConnected {
    final connectedAddress = (_connectedAddress ?? '').trim();
    if (connectedAddress.isEmpty) return false;
    if (_connectorMode == _ExternalWalletConnectorMode.browserInjected) {
      return true;
    }
    return _modalConnector?.isConnected ?? false;
  }

  /// Confirms that [result] still names the connection it returned from.
  /// Provider rollback uses this to avoid disconnecting a newer session.
  bool isConnectionCurrent(ExternalWalletConnectionResult result) {
    return result.connectionGeneration == _connectionGeneration &&
        isConnected &&
        WalletUtils.equals(_connectedAddress, result.address);
  }

  @visibleForTesting
  void replaceBrowserWalletService(BrowserSolanaWalletService service) {
    assert(() {
      _connectionGeneration++;
      _browserWalletService = service;
      _connectedAddress = null;
      _connectedWalletName = null;
      _connectedSessionIdentity = null;
      _connectedSessionTopic = null;
      _connectorMode = _ExternalWalletConnectorMode.none;
      return true;
    }());
  }

  @visibleForTesting
  void replaceModalConnectorForTesting(
    ExternalWalletModalConnector connector,
  ) {
    assert(() {
      _connectionGeneration++;
      _modalConnector = connector;
      _context = null;
      _hasInitializedModal = false;
      _modalCallbackEpoch++;
      final session = connector.currentSession();
      if (session != null) _adoptSession(session);
      return true;
    }());
  }

  @visibleForTesting
  void resetModalConnectorForTesting() {
    assert(() {
      _connectionGeneration++;
      _modalConnector = null;
      _context = null;
      _initialization = null;
      _hasInitializedModal = false;
      _modalCallbackEpoch++;
      _connectedAddress = null;
      _connectedWalletName = null;
      _connectedSessionIdentity = null;
      _connectedSessionTopic = null;
      _connectorMode = _ExternalWalletConnectorMode.none;
      return true;
    }());
  }

  @visibleForTesting
  void setBrowserWalletSessionForTesting({
    required String address,
    required String walletName,
  }) {
    assert(() {
      _connectionGeneration++;
      _connectedAddress = address;
      _connectedWalletName = walletName;
      _connectedSessionIdentity = null;
      _connectedSessionTopic = null;
      _connectorMode = _ExternalWalletConnectorMode.browserInjected;
      return true;
    }());
  }

  @visibleForTesting
  void resetBrowserWalletService() {
    assert(() {
      _connectionGeneration++;
      _browserWalletService = createBrowserSolanaWalletService();
      _isWebForTesting = null;
      _reownAvailableForTesting = null;
      _connectedAddress = null;
      _connectedWalletName = null;
      _connectedSessionIdentity = null;
      _connectedSessionTopic = null;
      _connectorMode = _ExternalWalletConnectorMode.none;
      return true;
    }());
  }

  @visibleForTesting
  void setConnectEnvironmentForTesting({
    required bool isWeb,
    required bool reownAvailable,
  }) {
    _isWebForTesting = isWeb;
    _reownAvailableForTesting = reownAvailable;
  }

  Future<ExternalWalletModalConnector> _loadModalConnector() async {
    final existing = _modalConnector;
    if (existing != null) return existing;
    try {
      await (_connectorLibraryLoad ??= reown_connector.loadLibrary());
    } catch (error) {
      _connectorLibraryLoad = null;
      if (kIsWeb && await walletReloadRequired(error)) {
        throw const WalletReloadRequired();
      }
      rethrow;
    }
    return _modalConnector ??= reown_connector.createReownConnector();
  }

  Future<void> initialize(BuildContext context) async {
    final modalContext = resolveExternalWalletRootContext(context);
    if (!modalContext.mounted) return;
    if (_pendingConnection != null) return;
    if (_isInitializedFor(modalContext)) return;

    // One initialization runs at a time. A caller that waited reads the
    // running operation again before it starts its own, so two callers queued
    // behind the same operation cannot both reach the connector.
    var running = _initialization;
    while (running != null) {
      await running;
      if (!modalContext.mounted) return;
      if (_pendingConnection != null || _isInitializedFor(modalContext)) {
        return;
      }
      running = _initialization;
    }

    final operation = _initializeForContext(modalContext);
    _initialization = operation;
    try {
      await operation;
    } finally {
      if (identical(_initialization, operation)) _initialization = null;
    }
  }

  bool _isInitializedFor(BuildContext modalContext) {
    final current = _context;
    return _modalConnector != null &&
        current != null &&
        identical(current, modalContext) &&
        current.mounted;
  }

  Future<void> _initializeForContext(BuildContext context) async {
    if (!context.mounted) return;
    final endingsAtStart = _endings;
    final previousMode = _connectorMode;
    final previousAddress = _connectedAddress;
    final previousIdentity = _connectedSessionIdentity;
    final connector = await _loadModalConnector();
    if (!context.mounted || endingsAtStart != _endings) return;

    final callbackEpoch = ++_modalCallbackEpoch;
    bool isCurrentCallback() => callbackEpoch == _modalCallbackEpoch;
    try {
      await connector.initialize(
        context,
        ExternalWalletModalCallbacks(
          onConnectOrUpdate: () {
            if (isCurrentCallback()) _handleModalConnectOrUpdate();
          },
          onSessionEnded: () {
            if (isCurrentCallback()) _handleModalSessionEnded();
          },
          onModalClosed: () {
            if (isCurrentCallback()) _handleModalClosed();
          },
          onDisconnect: () {
            if (isCurrentCallback()) _handleModalDisconnect();
          },
          onSessionExpire: (topic) {
            if (isCurrentCallback()) _handleModalSessionExpire(topic);
          },
          onError: (message) {
            if (isCurrentCallback()) _handleModalError(message);
          },
        ),
      );
    } catch (_) {
      if (endingsAtStart != _endings) return;
      _context = null;
      if (previousMode == _ExternalWalletConnectorMode.reownModal &&
          previousAddress != null) {
        _endReownSession();
      }
      rethrow;
    }
    if (!isCurrentCallback() ||
        endingsAtStart != _endings ||
        !identical(_modalConnector, connector)) {
      return;
    }
    _context = connector.initializedContext ?? context;

    final current = connector.currentSession();
    if (previousMode == _ExternalWalletConnectorMode.reownModal &&
        previousAddress != null) {
      if (current == null ||
          current.address != previousAddress ||
          current.sessionIdentity != previousIdentity) {
        _endReownSession();
      } else {
        _adoptSession(current);
      }
    } else if (!_hasInitializedModal &&
        previousMode == _ExternalWalletConnectorMode.none &&
        current != null) {
      // The first modal initialization may restore a prior wallet session.
      _adoptSession(current);
    }
    _hasInitializedModal = true;
  }

  /// Reconciles the signer with the modal's current session. A session is
  /// adopted only as the outcome of a waiting connect attempt or as an update
  /// of the connection already held; anything else needs a fresh Connect.
  void _handleModalConnectOrUpdate() {
    final session = _modalConnector?.currentSession();
    if (session == null) return;

    final pending = _pendingConnection;
    if (pending != null && !pending.isCompleted) {
      _adoptSession(session);
      pending.complete(
        ExternalWalletConnectionResult(
          address: session.address,
          walletName: _connectedWalletName ?? 'External wallet',
          connectionGeneration: _connectionGeneration,
        ),
      );
      return;
    }

    if (_connectorMode != _ExternalWalletConnectorMode.reownModal ||
        _connectedAddress == null) {
      // An unsolicited session or a late approval is not an explicit choice.
      return;
    }
    if (_connectedSessionIdentity == session.sessionIdentity &&
        _connectedAddress == session.address) {
      _adoptSession(session);
    } else {
      // Account switches and replacement sessions require a fresh Connect.
      _endReownSession();
    }
  }

  void _handleModalDisconnect() {
    if (_connectorMode != _ExternalWalletConnectorMode.reownModal ||
        _modalConnector?.currentSession() != null) {
      return;
    }

    // Delayed disconnects are only a fallback if the synchronous modal
    // listener missed an end. They never complete a pending connect attempt.
    _endReownSession();
  }

  void _handleModalSessionEnded() {
    _endReownSession();
  }

  void _handleModalClosed() {
    final pending = _pendingConnection;
    if (pending == null || pending.isCompleted) return;

    if (_modalConnector?.hasWalletSession == true) return;
    pending.completeError(StateError('External wallet disconnected.'));
  }

  void _endReownSession() {
    if (_connectorMode != _ExternalWalletConnectorMode.reownModal ||
        _connectedAddress == null) {
      return;
    }

    _connectionGeneration++;
    _connectedAddress = null;
    _connectedWalletName = null;
    _connectedSessionIdentity = null;
    _connectedSessionTopic = null;
    _connectorMode = _ExternalWalletConnectorMode.none;
    notifyListeners();
  }

  void _handleModalSessionExpire(String topic) {
    if (_connectorMode != _ExternalWalletConnectorMode.reownModal ||
        _connectedSessionTopic == null ||
        topic != _connectedSessionTopic) {
      return;
    }

    final connector = _modalConnector;
    _endReownSession();
    if (connector != null) {
      unawaited(_disconnectExpiredSession(connector, topic));
    }
  }

  Future<void> _disconnectExpiredSession(
    ExternalWalletModalConnector connector,
    String topic,
  ) async {
    try {
      await connector.disconnectSession(topic);
    } catch (_) {
      // Reown may have already removed the expired session; local state has
      // still been invalidated above.
    }
  }

  void _handleModalError(String? message) {
    final pending = _pendingConnection;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(
        StateError(message ?? 'External wallet connection failed.'),
      );
    }
  }

  void _adoptSession(ExternalWalletModalSession session) {
    final walletName = session.walletName.trim();
    final resolvedWalletName =
        walletName.isEmpty ? 'External wallet' : walletName;
    final sameConnection =
        _connectorMode == _ExternalWalletConnectorMode.reownModal &&
            _connectedSessionIdentity == session.sessionIdentity &&
            _connectedAddress == session.address;
    if (!sameConnection) {
      _connectionGeneration++;
    }
    _connectorMode = _ExternalWalletConnectorMode.reownModal;
    _connectedAddress = session.address;
    _connectedWalletName = resolvedWalletName;
    _connectedSessionIdentity = session.sessionIdentity;
    _connectedSessionTopic = session.topic;
    if (!sameConnection) notifyListeners();
  }

  Future<ExternalWalletConnectPlan> prepareConnectionPlan(
    BuildContext context,
  ) async {
    final isWeb = _isWebForTesting ?? kIsWeb;
    final reownAvailable =
        _reownAvailableForTesting ?? ApiKeys.hasWalletConnectProjectId;
    if (!isWeb) {
      return buildExternalWalletConnectPlan(
        isWeb: false,
        browserWallets: const <BrowserSolanaWalletDefinition>[],
        reownAvailable: reownAvailable,
      );
    }

    List<BrowserSolanaWalletDefinition> browserWallets;
    try {
      browserWallets = await _browserWalletService.discoverCompatibleWallets();
    } catch (error) {
      _log(
        'browser wallet discovery failed: $error; '
        '${reownAvailable ? 'using Reown fallback' : 'no fallback available'}',
      );
      browserWallets = const <BrowserSolanaWalletDefinition>[];
    }
    final plan = buildExternalWalletConnectPlan(
      isWeb: true,
      browserWallets: browserWallets,
      reownAvailable: reownAvailable,
    );
    _log(
      'prepared web connection plan ${plan.route.name} '
      '(${browserWallets.length} injected wallet(s))',
    );
    return plan;
  }

  Future<ExternalWalletConnectionResult> connect(
    BuildContext context, {
    String? browserWalletId,
    bool preferBrowserWallet = true,
  }) {
    final waiting = _pendingConnection;
    if (waiting != null) return waiting.future;
    final endings = _endings;
    // A caller that listens later still gets the error; one that never does
    // causes no uncaught error, as with the shared attempt itself.
    return _raceEnding(
      _connect(
        context,
        browserWalletId: browserWalletId,
        preferBrowserWallet: preferBrowserWallet,
        endings: endings,
      ),
      endings,
    )..ignore();
  }

  Future<T> _raceEnding<T>(Future<T> operation, int endings) async {
    if (endings != _endings) throw _notConnectedError();
    final cancelled = Completer<T>();
    void cancel(Object error) {
      if (!cancelled.isCompleted) {
        cancelled.completeError(error);
      }
    }

    _endingWaiters.add(cancel);
    try {
      return await Future.any<T>(<Future<T>>[operation, cancelled.future]);
    } finally {
      _endingWaiters.remove(cancel);
    }
  }

  Future<ExternalWalletConnectionResult> _connect(
    BuildContext context, {
    required String? browserWalletId,
    required bool preferBrowserWallet,
    required int endings,
  }) async {
    void stopIfEnded() {
      if (endings != _endings) throw _notConnectedError();
    }

    if ((_isWebForTesting ?? kIsWeb) && preferBrowserWallet) {
      final plan = await prepareConnectionPlan(context);
      stopIfEnded();
      final waiting = _pendingConnection;
      if (waiting != null) return waiting.future;
      final selectedWalletId =
          (browserWalletId ?? plan.preferredBrowserWallet?.id ?? '').trim();
      if (selectedWalletId.isNotEmpty) {
        final askedAt = _connectionGeneration;
        try {
          return await _connectBrowserWallet(
            walletId: selectedWalletId,
            chainId: _solanaChainId(),
          );
        } catch (error) {
          // Called off meanwhile: no second chooser opens on its own.
          if (_isRecognizedBrowserWalletRefusal(error)) rethrow;
          if (!plan.reownAvailable || askedAt != _connectionGeneration) {
            rethrow;
          }
          _log(
            'browser wallet $selectedWalletId failed: $error; '
            'falling back to Reown modal',
          );
        }
      } else if (plan.route ==
          ExternalWalletConnectRoute.browserWalletChooser) {
        throw StateError('Select a browser wallet before continuing.');
      }
    }

    final waiting = _pendingConnection;
    if (waiting != null) return waiting.future;
    if (!context.mounted) {
      throw StateError('External wallet context is no longer mounted.');
    }
    if (_modalConnector == null && !ApiKeys.hasWalletConnectProjectId) {
      throw StateError('The Reown wallet fallback is not configured.');
    }
    await initialize(context);
    stopIfEnded();
    final waitingAfterInitialize = _pendingConnection;
    if (waitingAfterInitialize != null) return waitingAfterInitialize.future;
    final connector = _modalConnector;
    if (connector == null) {
      throw StateError('External wallet signer is not initialized.');
    }

    final existing = connector.currentSession();
    if (existing != null) {
      _adoptSession(existing);
      return ExternalWalletConnectionResult(
        address: existing.address,
        walletName: _connectedWalletName ?? 'External wallet',
        connectionGeneration: _connectionGeneration,
      );
    }

    final attempt = _createConnectAttempt();
    unawaited(_openModalForAttempt(attempt, connector));
    return attempt.future;
  }

  _ExternalWalletConnectAttempt _createConnectAttempt() {
    late final _ExternalWalletConnectAttempt attempt;
    attempt = _ExternalWalletConnectAttempt(
      onSettled: () {
        if (identical(_pendingConnection, attempt)) _pendingConnection = null;
      },
    );
    _pendingConnection = attempt;
    return attempt;
  }

  Future<void> _openModalForAttempt(
    _ExternalWalletConnectAttempt attempt,
    ExternalWalletModalConnector connector,
  ) async {
    try {
      await connector.openModalView();
      if (!identical(_pendingConnection, attempt) || attempt.isCompleted) {
        return;
      }

      final session = connector.currentSession();
      if (session != null) {
        _adoptSession(session);
        attempt.complete(
          ExternalWalletConnectionResult(
            address: session.address,
            walletName: _connectedWalletName ?? 'External wallet',
            connectionGeneration: _connectionGeneration,
          ),
        );
      } else if (connector.hasWalletSession) {
        // The modal returned but still owns a connected session that is not
        // usable yet. Bound that post-close wait for every caller together.
        attempt.startLimit();
      } else {
        attempt.completeError(StateError('External wallet disconnected.'));
      }
    } catch (error, stackTrace) {
      attempt.completeError(error, stackTrace);
    }
  }

  Future<void> disconnect() async {
    _connectionGeneration++;
    _endings++;
    final endingError = _notConnectedError();
    for (final cancel in List<void Function(Object error)>.of(_endingWaiters)) {
      cancel(endingError);
    }
    _modalCallbackEpoch++;
    _context = null;
    _initialization = null;
    _hasInitializedModal = false;
    _pendingConnection?.completeError(endingError);
    final connector = _modalConnector;
    _connectedAddress = null;
    _connectedWalletName = null;
    _connectedSessionIdentity = null;
    _connectedSessionTopic = null;
    final connectorMode = _connectorMode;
    _connectorMode = _ExternalWalletConnectorMode.none;
    if (connectorMode == _ExternalWalletConnectorMode.browserInjected) {
      await _browserWalletService.disconnect();
    }
    if (connector != null && connector.isConnected) {
      await connector.disconnect();
    }
  }

  Future<bool> dispatchEnvelope(Uri uri) async {
    if (!isWalletReturnUri(uri)) return false;
    // No connector means no connection was initiated this session; nothing
    // can consume the envelope, so don't pull the deferred library in.
    final connector = _modalConnector;
    if (connector == null) return false;
    final handled = await connector.dispatchEnvelope(uri.toString());
    // A wallet's return envelope is reconciled like any other session event:
    // it never adopts a session the person did not ask for.
    if (handled) _handleModalConnectOrUpdate();
    return handled;
  }

  bool isWalletReturnUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != callbackScheme) return false;
    final host = uri.host.toLowerCase();
    return host.isEmpty || host == callbackHost;
  }

  Future<String> signMessageBase64(String messageBase64) async {
    final mode = _connectorMode;
    final generation = _captureConnectionGeneration(mode);
    if (mode == _ExternalWalletConnectorMode.browserInjected) {
      try {
        final signature =
            await _browserWalletService.signMessageBase64(messageBase64);
        _requireCurrentConnection(generation, mode);
        if (_browserWalletService.transactionChainState ==
            ExternalWalletTransactionChainState.otherChain) {
          await _disconnectIfCurrent(generation, mode);
          throw _notConnectedError();
        }
        return signature;
      } on StateError {
        if (_isCurrentConnection(generation, mode) &&
            _browserWalletService.transactionChainState ==
                ExternalWalletTransactionChainState.otherChain) {
          await disconnect();
        }
        rethrow;
      }
    }
    final connector = _requireConnectedConnector();
    final result = await connector.requestSolana(
      method: 'solana_signMessage',
      params: {
        'message': messageBase64,
        'pubkey': _connectedAddress,
      },
    );
    _requireCurrentConnection(generation, mode);
    return _extractSignature(result);
  }

  Future<String> signTransactionBase64(String transactionBase64) async {
    final mode = _connectorMode;
    final generation = _captureConnectionGeneration(mode);
    if (mode == _ExternalWalletConnectorMode.browserInjected) {
      final chainState = _browserWalletService.transactionChainState;
      if (chainState == ExternalWalletTransactionChainState.otherChain) {
        await disconnect();
        throw _notConnectedError();
      }
      _requireDevnetTransactionChain(
        chainState,
      );
      try {
        final signedTransaction =
            await _browserWalletService.signTransactionBase64(
          transactionBase64: transactionBase64,
          chainId: _solanaChainId(),
        );
        _requireCurrentConnection(generation, mode);
        if (_browserWalletService.transactionChainState ==
            ExternalWalletTransactionChainState.otherChain) {
          await _disconnectIfCurrent(generation, mode);
          throw _notConnectedError();
        }
        return signedTransaction;
      } on StateError {
        if (_isCurrentConnection(generation, mode) &&
            _browserWalletService.transactionChainState ==
                ExternalWalletTransactionChainState.otherChain) {
          await disconnect();
        }
        rethrow;
      }
    }
    final connector = _requireConnectedConnector();
    _requireDevnetTransactionChain(connector.transactionChainState());
    final result = await connector.requestSolana(
      method: 'solana_signTransaction',
      params: {
        'transaction': transactionBase64,
        'pubkey': _connectedAddress,
        'feePayer': _connectedAddress,
      },
      chainId: _solanaChainId(),
    );
    _requireCurrentConnection(generation, mode);
    return _extractTransaction(result);
  }

  Future<ExternalWalletConnectionResult> _connectBrowserWallet({
    required String walletId,
    required String chainId,
  }) async {
    final startGeneration = _connectionGeneration;
    final result = await _browserWalletService.connect(
      walletId: walletId,
      chainId: chainId,
    );
    if (_connectionGeneration != startGeneration) {
      await _browserWalletService.disconnect();
      throw _notConnectedError();
    }
    _connectionGeneration++;
    _connectorMode = _ExternalWalletConnectorMode.browserInjected;
    _connectedAddress = result.address;
    _connectedWalletName = result.walletName;
    _connectedSessionIdentity = null;
    _connectedSessionTopic = null;
    return ExternalWalletConnectionResult(
      address: result.address,
      walletName: result.walletName,
      connectionGeneration: _connectionGeneration,
    );
  }

  ExternalWalletModalConnector _requireConnectedConnector() {
    final connector = _modalConnector;
    if (connector == null || !isConnected) {
      throw StateError('External wallet signer is not connected.');
    }
    return connector;
  }

  int _captureConnectionGeneration(_ExternalWalletConnectorMode mode) {
    if (mode == _ExternalWalletConnectorMode.none ||
        !_isCurrentConnection(_connectionGeneration, mode)) {
      throw _notConnectedError();
    }
    return _connectionGeneration;
  }

  bool _isCurrentConnection(
    int generation,
    _ExternalWalletConnectorMode mode,
  ) {
    return generation == _connectionGeneration &&
        mode == _connectorMode &&
        isConnected;
  }

  void _requireCurrentConnection(
    int generation,
    _ExternalWalletConnectorMode mode,
  ) {
    if (!_isCurrentConnection(generation, mode)) {
      throw _notConnectedError();
    }
  }

  Future<void> _disconnectIfCurrent(
    int generation,
    _ExternalWalletConnectorMode mode,
  ) async {
    if (_isCurrentConnection(generation, mode)) await disconnect();
  }

  StateError _notConnectedError() =>
      StateError('External wallet signer is not connected.');

  bool _isRecognizedBrowserWalletRefusal(Object error) {
    Object? code;
    try {
      code = (error as dynamic).code;
    } catch (_) {}
    if (error == 4001 || code == 4001 || code?.toString() == '4001') {
      return true;
    }
    final message = error.toString().toLowerCase();
    return message.contains('user rejected') ||
        message.contains('user denied') ||
        message.contains('rejected by user') ||
        message.contains('denied by user') ||
        message.contains('user cancelled') ||
        message.contains('user canceled');
  }

  void _requireDevnetTransactionChain(
    ExternalWalletTransactionChainState chainState,
  ) {
    switch (chainState) {
      case ExternalWalletTransactionChainState.devnet:
        return;
      case ExternalWalletTransactionChainState.notReported:
        // An unreportable wallet is only asked to sign app-built transactions;
        // the app submits the signed bytes through its fixed-Devnet RPC. A
        // reported different chain is refused clearly before requesting a sig.
        return;
      case ExternalWalletTransactionChainState.otherChain:
        _log(
          'refused external wallet transaction on a non-Devnet chain state',
        );
        throw const ExternalWalletNetworkMismatchException();
    }
  }

  String _solanaChainId() {
    if (!BuildFeatures.web3Enabled) return '';
    return ApiKeys.solanaDevnetChainId;
  }

  String _extractSignature(dynamic result) {
    final parsed = _extractStringValue(
      result,
      const ['signature', 'txid', 'hash', 'result'],
    );
    if (parsed != null) return parsed;
    if (result is String && result.trim().isNotEmpty) return result.trim();
    throw StateError('External wallet did not return a signature.');
  }

  String _extractTransaction(dynamic result) {
    final parsed = _extractStringValue(
      result,
      const [
        'transaction',
        'signedTransaction',
        'signed_transaction',
        'result'
      ],
    );
    if (parsed != null) return parsed;
    if (result is String && result.trim().isNotEmpty) return result.trim();
    throw StateError('External wallet did not return a signed transaction.');
  }

  String? _extractStringValue(dynamic result, List<String> keys) {
    if (result is Map) {
      for (final key in keys) {
        final value = result[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      final data = result['data'];
      if (data is Map) {
        return _extractStringValue(data, keys);
      }
    }
    if (result is List && result.isNotEmpty) {
      return _extractStringValue(result.first, keys);
    }
    if (result is String) {
      final trimmed = result.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          return _extractStringValue(jsonDecode(trimmed), keys);
        } catch (_) {
          return null;
        }
      }
    }
    return null;
  }

  bool matchesCanonicalWallet(String? canonicalWallet) {
    final expected = (canonicalWallet ?? '').trim();
    final connected = (_connectedAddress ?? '').trim();
    if (expected.isEmpty || connected.isEmpty) return false;
    return WalletUtils.equals(expected, connected);
  }

  void _log(String message) {
    if (!kDebugMode) return;
    debugPrint('ExternalWalletSignerService: $message');
  }
}

enum _ExternalWalletConnectorMode {
  none,
  reownModal,
  browserInjected,
}

class _ExternalWalletConnectAttempt {
  _ExternalWalletConnectAttempt({required this.onSettled}) {
    // A modal can close or fail before connect() starts awaiting this future.
    // Install an observer at creation so an early failure is never unhandled.
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object _, StackTrace __) {},
      ),
    );
  }

  final void Function() onSettled;
  final Completer<ExternalWalletConnectionResult> _completer =
      Completer<ExternalWalletConnectionResult>();
  Timer? _limit;

  Future<ExternalWalletConnectionResult> get future => _completer.future;
  bool get isCompleted => _completer.isCompleted;

  void startLimit() {
    _limit ??= Timer(const Duration(minutes: 3), () {
      completeError(TimeoutException('External wallet approval timed out.'));
    });
  }

  void complete(ExternalWalletConnectionResult result) {
    if (isCompleted) return;
    _limit?.cancel();
    onSettled();
    _completer.complete(result);
  }

  void completeError(Object error, [StackTrace? stackTrace]) {
    if (isCompleted) return;
    _limit?.cancel();
    onSettled();
    _completer.completeError(error, stackTrace);
  }
}
