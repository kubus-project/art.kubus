/// Reown-free contract for the external wallet (WalletConnect) modal.
///
/// `package:reown_appkit` is one of the largest dependencies in the web
/// bundle, yet it is only exercised when a user explicitly connects an
/// external wallet. [ExternalWalletSignerService] loads the concrete
/// implementation (`external_wallet_reown_connector.dart`) through a
/// `deferred` import, so dart2js can split the whole Reown stack out of
/// `main.dart.js`. This file must therefore never import reown types.
library;

import 'package:flutter/widgets.dart';

import '../config/build_features.dart';
import 'external_wallet_chain_state.dart';

/// Deep-link scheme/host used for wallet-return callbacks. Shared here so
/// both the signer service and the deferred Reown implementation can
/// reference them without importing each other.
const String kExternalWalletCallbackScheme =
    BuildFeatures.web3Enabled ? 'artkubus' : '';
const String kExternalWalletCallbackHost =
    BuildFeatures.web3Enabled ? 'walletconnect' : '';
const String kExternalWalletCallbackUri =
    BuildFeatures.web3Enabled ? 'artkubus://walletconnect' : '';

/// Resolves any screen context to the app's one root wallet-modal context.
BuildContext resolveExternalWalletRootContext(BuildContext context) {
  return Navigator.maybeOf(context, rootNavigator: true)?.context ?? context;
}

/// Snapshot of the connected modal session (solana namespace).
class ExternalWalletModalSession {
  const ExternalWalletModalSession({
    required this.address,
    required this.walletName,
    required this.sessionIdentity,
    required this.topic,
  });

  final String address;
  final String walletName;
  final String sessionIdentity;
  final String? topic;
}

/// Callbacks the modal implementation raises back into the signer service.
class ExternalWalletModalCallbacks {
  const ExternalWalletModalCallbacks({
    required this.onConnectOrUpdate,
    required this.onSessionEnded,
    required this.onModalClosed,
    required this.onDisconnect,
    required this.onSessionExpire,
    required this.onError,
  });

  final void Function() onConnectOrUpdate;
  final void Function() onSessionEnded;
  final void Function() onModalClosed;
  final void Function() onDisconnect;
  final void Function(String topic) onSessionExpire;
  final void Function(String? message) onError;
}

abstract class ExternalWalletModalConnector {
  /// Whether the underlying modal reports an active connection.
  bool get isConnected;

  /// Whether the package still holds a session, even if it has no usable
  /// Solana address yet.
  bool get hasWalletSession;

  /// Context of the package modal, or null before it has been built.
  BuildContext? get initializedContext;

  /// Initializes the modal for the root navigator containing [context].
  /// Implementations reuse that modal while its root context is mounted.
  Future<void> initialize(
    BuildContext context,
    ExternalWalletModalCallbacks callbacks,
  );

  /// Current session details, or null when there is no usable session.
  ExternalWalletModalSession? currentSession();

  /// Opens the wallet-selection modal UI.
  Future<void> openModalView();

  Future<void> disconnect();

  /// Ends the current modal session only when it is still [topic].
  Future<void> disconnectSession(String topic);

  /// Forwards a wallet deep-link return payload. Returns whether it was
  /// handled by the modal engine.
  Future<bool> dispatchEnvelope(String uri);

  /// Fully-qualified solana chain id (`solana:<cluster>`) derived from the
  /// modal's selected chain/session, or null when unknown.
  String? solanaChainId();

  /// Typed decision state used to gate transaction requests. A missing Reown
  /// chain is treated as an unverified, non-Devnet chain.
  ExternalWalletTransactionChainState transactionChainState();

  /// Issues a solana JSON-RPC style request over the connected session.
  Future<dynamic> requestSolana({
    required String method,
    required Map<String, dynamic> params,
    String? chainId,
  });
}
