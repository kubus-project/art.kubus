import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../config/api_keys.dart';
import '../utils/wallet_utils.dart';
import 'browser_solana_wallet_service.dart';
import 'external_wallet_chain_state.dart';
import 'external_wallet_modal_connector.dart';
import 'external_wallet_reown_connector.dart' deferred as reown_connector;

class ExternalWalletConnectionResult {
  const ExternalWalletConnectionResult({
    required this.address,
    required this.walletName,
  });

  final String address;
  final String walletName;
}

/// A transaction was refused because Reown or Wallet Standard reports a
/// non-Devnet chain. UI surfaces map this to existing generic send failure
/// copy until dedicated localized network copy is approved.
class ExternalWalletNetworkMismatchException implements Exception {
  const ExternalWalletNetworkMismatchException();
}

class ExternalWalletSignerService extends ChangeNotifier {
  ExternalWalletSignerService._();

  static final ExternalWalletSignerService instance =
      ExternalWalletSignerService._();

  static const String callbackScheme = kExternalWalletCallbackScheme;
  static const String callbackHost = kExternalWalletCallbackHost;
  static const String callbackUri = kExternalWalletCallbackUri;

  BrowserSolanaWalletService _browserWalletService =
      createBrowserSolanaWalletService();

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
  Completer<ExternalWalletConnectionResult>? _pendingConnection;
  _ExternalWalletConnectorMode _connectorMode =
      _ExternalWalletConnectorMode.none;
  int _connectionGeneration = 0;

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
      _syncFromConnector();
      return true;
    }());
  }

  @visibleForTesting
  void resetModalConnectorForTesting() {
    assert(() {
      _connectionGeneration++;
      _modalConnector = null;
      _context = null;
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
      _connectedAddress = null;
      _connectedWalletName = null;
      _connectedSessionIdentity = null;
      _connectedSessionTopic = null;
      _connectorMode = _ExternalWalletConnectorMode.none;
      return true;
    }());
  }

  Future<ExternalWalletModalConnector> _loadModalConnector() async {
    final existing = _modalConnector;
    if (existing != null) return existing;
    try {
      await (_connectorLibraryLoad ??= reown_connector.loadLibrary());
    } catch (e) {
      _connectorLibraryLoad = null;
      throw StateError('Wallet connector failed to load: $e');
    }
    return _modalConnector ??= reown_connector.createReownConnector();
  }

  Future<void> initialize(BuildContext context) async {
    if (_modalConnector != null && identical(_context, context)) {
      return;
    }

    _context = context;
    final connector = await _loadModalConnector();
    if (!context.mounted) return;
    await connector.initialize(
      context,
      ExternalWalletModalCallbacks(
        onConnectOrUpdate: _handleModalConnectOrUpdate,
        onSessionEnded: _handleModalSessionEnded,
        onModalClosed: _handleModalClosed,
        onDisconnect: _handleModalDisconnect,
        onSessionExpire: _handleModalSessionExpire,
        onError: _handleModalError,
      ),
    );
    _syncFromConnector();
  }

  void _handleModalConnectOrUpdate() {
    final result = _syncFromConnector();
    if (result == null) return;
    final pending = _pendingConnection;
    if (pending != null && !pending.isCompleted) {
      pending.complete(result);
      _pendingConnection = null;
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

    _pendingConnection = null;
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
      _pendingConnection = null;
      pending.completeError(
        StateError(message ?? 'External wallet connection failed.'),
      );
    }
  }

  ExternalWalletConnectionResult? _syncFromConnector() {
    final session = _modalConnector?.currentSession();
    if (session == null) return null;

    final walletName = session.walletName.trim();
    final resolvedWalletName =
        walletName.isEmpty ? 'External wallet' : walletName;
    if (_connectorMode != _ExternalWalletConnectorMode.reownModal ||
        _connectedSessionIdentity != session.sessionIdentity ||
        _connectedAddress != session.address) {
      _connectionGeneration++;
    }
    _connectorMode = _ExternalWalletConnectorMode.reownModal;
    _connectedAddress = session.address;
    _connectedWalletName = resolvedWalletName;
    _connectedSessionIdentity = session.sessionIdentity;
    _connectedSessionTopic = session.topic;
    return ExternalWalletConnectionResult(
      address: session.address,
      walletName: _connectedWalletName!,
    );
  }

  Future<ExternalWalletConnectPlan> prepareConnectionPlan(
    BuildContext context,
  ) async {
    if (!kIsWeb) {
      return buildExternalWalletConnectPlan(
        isWeb: false,
        browserWallets: const <BrowserSolanaWalletDefinition>[],
        reownAvailable: ApiKeys.hasWalletConnectProjectId,
      );
    }

    final reownAvailable = ApiKeys.hasWalletConnectProjectId;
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
  }) async {
    if (kIsWeb && preferBrowserWallet) {
      final plan = await prepareConnectionPlan(context);
      final selectedWalletId =
          (browserWalletId ?? plan.preferredBrowserWallet?.id ?? '').trim();
      if (selectedWalletId.isNotEmpty) {
        try {
          return await _connectBrowserWallet(
            walletId: selectedWalletId,
            chainId: _solanaChainId(),
          );
        } catch (error) {
          if (!plan.reownAvailable) rethrow;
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

    if (!context.mounted) {
      throw StateError('External wallet context is no longer mounted.');
    }
    if (_modalConnector == null && !ApiKeys.hasWalletConnectProjectId) {
      throw StateError('The Reown wallet fallback is not configured.');
    }
    await initialize(context);
    final connector = _modalConnector;
    if (connector == null) {
      throw StateError('External wallet signer is not initialized.');
    }

    final existing = _syncFromConnector();
    if (existing != null) return existing;

    final existingAttempt = _pendingConnection;
    if (existingAttempt != null && !existingAttempt.isCompleted) {
      return existingAttempt.future;
    }

    _connectorMode = _ExternalWalletConnectorMode.reownModal;
    final completer = Completer<ExternalWalletConnectionResult>();
    _pendingConnection = completer;
    try {
      await connector.openModalView();
      return await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () {
          throw TimeoutException('External wallet approval timed out.');
        },
      );
    } finally {
      if (identical(_pendingConnection, completer)) {
        _pendingConnection = null;
      }
    }
  }

  Future<void> disconnect() async {
    _connectionGeneration++;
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
    _syncFromConnector();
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
