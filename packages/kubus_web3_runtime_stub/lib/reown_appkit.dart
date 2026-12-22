import 'package:flutter/widgets.dart';
import 'web3_unavailable_error.dart';

enum LogLevel { error, nothing }

class Redirect {
  const Redirect({required this.native, required this.universal});
  final String native;
  final String universal;
}

class PairingMetadata {
  const PairingMetadata({
    required this.name,
    required this.description,
    required this.url,
    required this.icons,
    required this.redirect,
  });
  final String name;
  final String description;
  final String url;
  final List<String> icons;
  final Redirect redirect;
}

class RequiredNamespace {
  const RequiredNamespace({
    required this.chains,
    required this.methods,
    required this.events,
  });
  final List<String> chains;
  final List<String> methods;
  final List<String> events;
}

class SessionRequestParams {
  const SessionRequestParams({required this.method, required this.params});
  final String method;
  final Map<String, dynamic> params;
}

class ReownEvent<T> {
  void subscribe(void Function(T?) callback) {}
  void unsubscribe(void Function(T?) callback) {}
}

enum ReownAppKitModalStatus { idle, initializing, initialized, error }

class SessionExpire {
  String get topic => web3Unavailable('SessionExpire.topic');
}

class ReownSessionService {
  String get name => web3Unavailable('ReownSessionService.name');
  bool get isMagic => web3Unavailable('ReownSessionService.isMagic');
}

class ReownRelayClient {
  Future<void> disconnect() async =>
      _unsupported('ReownRelayClient.disconnect');
}

class ReownCore {
  ReownRelayClient get relayClient => ReownRelayClient();
}

class ReownAppKitCore {
  ReownCore get core => ReownCore();
}

class ModalConnect {}

class ModalDisconnect {}

class ModalError {
  String? get message => null;
}

class ModalUpdate {}

class ReownAppKitModalSession {
  String? getAddress(String namespace) =>
      web3Unavailable('ReownAppKitModalSession.getAddress');
  String? get connectedWalletName =>
      web3Unavailable('ReownAppKitModalSession.connectedWalletName');
  String? get topic => web3Unavailable('ReownAppKitModalSession.topic');
  ReownSessionService get sessionService =>
      web3Unavailable('ReownAppKitModalSession.sessionService');
  String get chainId => web3Unavailable('ReownAppKitModalSession.chainId');
}

class ReownChain {
  String get chainId => web3Unavailable('ReownChain.chainId');
}

class ReownWalletListing {
  String get name => web3Unavailable('ReownWalletListing.name');
}

class ReownWallet {
  ReownWalletListing get listing => ReownWalletListing();
}

class ReownNetwork {
  String get chainId => web3Unavailable('ReownNetwork.chainId');
}

class ReownAppKitModalNetworks {
  static List<ReownNetwork> getAllSupportedNetworks(
          {required String namespace}) =>
      const <ReownNetwork>[];
}

class NetworkUtils {
  static const Map<String, List<String>> defaultNetworkMethods = {};
  static const Map<String, List<String>> defaultNetworkEvents = {};
}

class ReownAppKitModal {
  ReownAppKitModal({
    required BuildContext context,
    required String projectId,
    required PairingMetadata metadata,
    required Map<String, RequiredNamespace> optionalNamespaces,
    required LogLevel logLevel,
    required bool enableAnalytics,
    bool? disconnectOnDispose,
  });

  ReownAppKitCore? get appKit => null;
  ReownAppKitModalStatus get status => ReownAppKitModalStatus.idle;
  bool get isOpen => false;
  void addListener(VoidCallback listener) {}
  void removeListener(VoidCallback listener) {}
  Future<void> dispose() async {}

  bool get isConnected => false;
  ReownEvent<ModalConnect> get onModalConnect => ReownEvent<ModalConnect>();
  ReownEvent<ModalConnect> get onModalUpdate => ReownEvent<ModalConnect>();
  ReownEvent<ModalDisconnect> get onModalDisconnect =>
      ReownEvent<ModalDisconnect>();
  ReownEvent<ModalError> get onModalError => ReownEvent<ModalError>();
  ReownEvent<SessionExpire> get onSessionExpireEvent =>
      ReownEvent<SessionExpire>();
  ReownAppKitModalSession? get session => null;
  ReownWallet? get selectedWallet => null;
  ReownChain? get selectedChain => null;
  Future<void> init() async => _unsupported('ReownAppKitModal.init');
  Future<void> openModalView() async =>
      _unsupported('ReownAppKitModal.openModalView');
  Future<void> disconnect({bool disconnectAllSessions = true}) async =>
      _unsupported('ReownAppKitModal.disconnect');
  List<String>? getApprovedChains({String? namespace}) => null;
  Future<bool> dispatchEnvelope(String uri) async =>
      _unsupported('ReownAppKitModal.dispatchEnvelope');
  Future<dynamic> request({
    required String? topic,
    required String chainId,
    required SessionRequestParams request,
  }) async =>
      _unsupported('ReownAppKitModal.request');
}

Never _unsupported(String memberName) => web3Unavailable(memberName);
