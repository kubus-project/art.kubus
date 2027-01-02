import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../models/kubus_node_models.dart';
import 'account_identity.dart';
import 'backend_api_service.dart';
import 'node/http_node_transport.dart';
import 'node/kubus_node_transport.dart';
import 'node/node_identity_proof.dart';
import 'node/node_idempotency_key.dart';
import 'node/node_transport_factory.dart';
import 'node/node_transport_health.dart';
import 'node/node_transport_resolver.dart';
import 'node/rtc/node_rtc_connector.dart';
import 'node/rtc/node_signaling_client.dart';
import 'node/turn_configuration.dart';
import 'storage_config.dart';

/// A request the paired node rejected, carrying its stable error code.
///
/// Typed so the UI can map an expected failure to localized product language
/// instead of showing a raw HTTP body.
class KubusNodeRequestException implements Exception {
  const KubusNodeRequestException({
    required this.statusCode,
    required this.code,
    this.details = const <String, dynamic>{},
  });

  final int statusCode;

  /// The node's machine-readable error code, or `node_request_failed`.
  final String code;

  /// Structured facts the node attached to the failure.
  ///
  /// A rejected capture commit carries the capture-relative paths it is
  /// missing, which is what lets the app repair the gap instead of restarting
  /// the whole transfer.
  final Map<String, dynamic> details;

  /// Capture-relative paths the node reported missing, if any.
  List<String> get missingPaths {
    final raw = details['missingPaths'];
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }

  @override
  String toString() => 'KubusNodeRequestException($statusCode): $code';
}

/// The paired node does not implement a route this app version requires.
///
/// Distinct from an ordinary failure: the remedy is updating the node, not
/// retrying.
class KubusNodeUnsupportedException implements Exception {
  const KubusNodeUnsupportedException(this.route);

  final String route;

  @override
  String toString() => 'KubusNodeUnsupportedException($route)';
}

/// An address answered, but it did not prove it is the paired Node.
///
/// Raised *before* anything is sent, so nothing was disclosed: a reachable
/// address is never enough authority to receive the Node credential or a
/// private spatial capture. Treat it as a security failure rather than a
/// transient one — retrying the same address is not a remedy, and failing over
/// private traffic to it is exactly what must not happen.
class KubusNodeIdentityException implements Exception {
  const KubusNodeIdentityException([this.origin]);

  /// The scheme/host/port that failed to prove itself, for diagnostics.
  final String? origin;

  @override
  String toString() =>
      'KubusNodeIdentityException${origin == null ? '' : '($origin)'}';
}

abstract class KubusNodeCredentialStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureKubusNodeCredentialStore implements KubusNodeCredentialStore {
  SecureKubusNodeCredentialStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class KubusContentCandidate {
  const KubusContentCandidate({
    required this.uri,
    required this.source,
    this.headers = const {},
  });
  final Uri uri;
  final String source;
  final Map<String, String> headers;
}

class KubusNodeService {
  KubusNodeService({
    http.Client? client,
    KubusNodeCredentialStore? credentialStore,
    bool? isWeb,
    KubusNodeTransport? transport,
    String? Function()? owner,
  })  : _client = client ?? http.Client(),
        _ownerOf = owner ?? _sessionOwner,
        _store = credentialStore ?? SecureKubusNodeCredentialStore(),
        _isWeb = isWeb ?? kIsWeb {
    final resolver = transport == null
        ? NodeTransportFactory.build(
            endpoint: _requireEndpoint,
            credential: () => _credential,
            remoteEndpoint: () => _remoteEndpoint,
            client: _client,
            contextForOperation: () => _network.read(),
          )
        : null;
    // Every rung is refused until it proves it still reaches the paired Node.
    // Installed here rather than passed to the factory because the factory
    // assembles the ladder while this service is still constructing.
    resolver?.identityGuard = _proveRungBeforeSend;
    resolver?.mayCarryAccount = _isEncryptedRung;
    _resolver = resolver;
    _transport = transport ?? resolver!;
  }
  static const _endpointKey = 'kubus_node_endpoint_v1';
  static const _credentialKey = 'kubus_node_credential_v1';
  static const _remotePairingKey = 'kubus_node_remote_pairing_v1';
  static const _deviceIdKey = 'kubus_node_device_id_v1';
  static const _fingerprintKey = 'kubus_node_fingerprint_v1';

  /// The paired Node's Ed25519 public key, base64url.
  ///
  /// Recorded at pairing and never updated from a live connection: a peer that
  /// could rewrite this could then verify as itself, which is the whole attack
  /// the key exists to stop. Changing it requires re-pairing.
  static const _publicKeyKey = 'kubus_node_public_key_v1';

  /// The Node's stable public id, used to reach it via the control plane.
  ///
  /// `_v2` is deliberate and must not be lowered: every device already paired
  /// on a shipped build wrote its node id under this exact name. Reading a
  /// different key would find nothing, leave [nodeId] null, and — now that a
  /// missing id makes the identity guard refuse every HTTP rung — silently
  /// unpair every existing user until they scanned a new code.
  static const _nodeIdKey = 'kubus_node_id_v2';
  static const _remoteEndpointKey = 'kubus_node_remote_endpoint_v1';

  /// A key this build no longer writes, still deleted on unpair.
  ///
  /// Earlier builds persisted the Node's full advertised address list here.
  /// This one keeps a LAN address and an HTTPS address in their own keys and
  /// never touches this one — which is exactly why it has to be named: a key
  /// nothing reads is also a key nothing cleans up, and the list holds the
  /// user's LAN addresses and internal hostnames. Unpairing is an explicit
  /// instruction to forget the Node, so it must not leave that behind on a
  /// device that has upgraded.
  static const _legacyEndpointsKey = 'kubus_node_endpoints_v2';

  /// Everything one pairing is stored under. A pairing belongs to the account
  /// that made it, so each account has its own copy of these keys; the bare
  /// names are what builds before that wrote, and have no owner.
  static const _pairingKeys = <String>[
    _endpointKey,
    _credentialKey,
    _fingerprintKey,
    _publicKeyKey,
    _nodeIdKey,
    _remoteEndpointKey,
    _remotePairingKey,
  ];

  /// Set for an account that ended its own pairing while a guest's was stored
  /// on this device: that Node must not take its place unasked.
  static const _unpairedKey = 'kubus_node_unpaired_v1';

  static String? _sessionOwner() => BackendApiService().hasPendingAccountSwitch
      ? null
      : AccountIdentity.accountKey;

  static String _keyFor(String base, String owner) =>
      AccountIdentity.scopedKey(base, accountKey: owner) ?? '$base.guest';

  /// Whose pairing this device speaks for now: an account's key, empty for a
  /// guest, or null while one account is taking over from another.
  String? get currentOwner => _ownerOf();
  final String? Function() _ownerOf;

  /// Raised when the pairing in memory is put down, so that work begun for it
  /// installs nothing and sends nothing afterwards.
  int _epoch = 0;

  /// Raised when the channels to a Node are ended, so that one still being
  /// negotiated is not installed afterwards.
  int _pairings = 0;
  Future<void> _adoption = Future<void>.value();

  void _requireSameOwner(String? owner, int epoch) {
    if (owner == null || epoch != _epoch || owner != _ownerOf()) {
      throw StateError('The account changed.');
    }
  }

  final http.Client _client;
  final KubusNodeCredentialStore _store;
  final bool _isWeb;

  /// The route Node API operations travel over.
  ///
  /// Injectable so a test can assert the service's protocol behaviour without
  /// a socket, and so later rungs (WebRTC direct, relayed) can be substituted
  /// without touching any caller.
  late final KubusNodeTransport _transport;

  /// Present for the app-owned production transport. Null for a test-injected
  /// transport, where changing route health would be surprising.
  late final KubusNodeTransportResolver? _resolver;

  final NetworkContextSource _network = NetworkContextSource();

  Uri? _endpoint;
  String? _credential;
  String? _fingerprint;
  String? _publicKeyBase64Url;
  String? _nodeId;
  Uri? _remoteEndpoint;
  NodeSignalingClient? _signaling;

  /// How long a proved endpoint identity is reused before it is proved again.
  ///
  /// See [_proveEndpointIdentity] for the full caching rule.
  static const Duration _identityVerificationTtl = Duration(minutes: 5);

  /// Origins (scheme, host, port) proved to belong to the paired Node, and
  /// when. Deliberately in memory only — see [_proveEndpointIdentity].
  final Map<String, DateTime> _provenOrigins = <String, DateTime>{};

  /// Probes currently in flight, keyed by origin.
  ///
  /// [fetchSnapshot] issues five requests at once; without this every one of
  /// them would open its own identity probe against the same host before the
  /// first had answered.
  final Map<String, Future<void>> _probesInFlight = <String, Future<void>>{};

  Uri? get endpoint => _endpoint;
  String? get fingerprint => _fingerprint;
  String? get nodeId => _nodeId;

  /// The route that last delivered a Node request, for diagnostics/UI state.
  KubusNodeTransportKind? get activeTransport => _resolver?.activeKind;

  Map<KubusNodeTransportKind, TransportHealthRecord> get transportHealth =>
      _resolver?.health ??
      const <KubusNodeTransportKind, TransportHealthRecord>{};

  /// Adds a rung as a connected WebRTC channel is added, without the wire.
  @visibleForTesting
  void adoptTransportForTesting(KubusNodeTransport transport) =>
      _resolver?.adopt(transport);

  /// Opens a verified channel. A test answers it without the wire.
  @visibleForTesting
  Future<KubusNodeTransport> Function(NodeRtcConnector connector, String nodeId)
      connectChannel = (connector, nodeId) => connector.connect(nodeId);

  /// The paired Node's public key, or null when this pairing predates it.
  ///
  /// Returned as raw bytes because that is what verification needs, and
  /// decoding in one place means a corrupt stored value fails here rather than
  /// somewhere deep in a handshake.
  Uint8List? get pairedPublicKey {
    final encoded = _publicKeyBase64Url;
    if (encoded == null || encoded.isEmpty) return null;
    try {
      final bytes = base64Url.decode(base64Url.normalize(encoded));
      return bytes.length == 32 ? Uint8List.fromList(bytes) : null;
    } on FormatException {
      return null;
    }
  }

  /// Whether this pairing can support a verified remote connection.
  ///
  /// A pairing without a public key still works on the local network, where
  /// the user chose the address, but it cannot prove the identity of a peer
  /// that dials in from elsewhere. Surfacing this lets the app ask for a
  /// re-pair instead of silently treating an unverifiable route as safe.
  bool get supportsRemoteIdentityVerification => pairedPublicKey != null;

  bool get isPaired =>
      (_endpoint != null ||
          ((_nodeId ?? '').isNotEmpty && pairedPublicKey != null)) &&
      (_credential ?? '').startsWith('kubus_local_');

  /// True when the paired Node is currently reached over the local network.
  ///
  /// False for a paired Node reached over remote HTTPS or a WebRTC rung, and
  /// false when there is no endpoint at all. The distinction matters to the
  /// user: reaching *their* Node over the LAN and reaching *their* Node over
  /// the internet are the same trust relationship shown differently, and
  /// neither is the same as handing the capture to a stranger's GPU.
  bool get isEndpointOnLocalNetwork {
    final active = activeTransport;
    if (active != null && active != KubusNodeTransportKind.localDirect) {
      return false;
    }
    final endpoint = _endpoint;
    return endpoint != null && isPrivateNetworkHost(endpoint);
  }

  Future<bool> initialize() async {
    // Routing decisions must see a real network class before the first
    // request. A route that failed on the old network is reset immediately on
    // a switch rather than needlessly remaining in cooldown at the new one.
    unawaited(
      _network.start(
        onChanged: (_) {
          // The same address can name a different machine on a different
          // network, so a proof taken on the old one is worth nothing here.
          _provenOrigins.clear();
          _resolver?.onNetworkChanged();
        },
      ),
    );
    return open();
  }

  /// Reads the pairing of the account that is signed in now.
  Future<bool> open() async {
    final owner = _ownerOf();
    if (owner == null) return false;
    final epoch = _epoch;
    if (owner.isNotEmpty) await _adoptPairing(owner);
    Future<String?> read(String base) => _store.read(_keyFor(base, owner));
    var endpoint = _readStoredEndpoint(await read(_endpointKey));
    var credential = await read(_credentialKey);
    var fingerprint = await read(_fingerprintKey);
    var publicKeyBase64Url = await read(_publicKeyKey);
    var nodeId = await read(_nodeIdKey);
    var remoteEndpoint = _readStoredEndpoint(await read(_remoteEndpointKey));
    final remoteRecord = await read(_remotePairingKey);
    if (remoteRecord != null) {
      final record = jsonDecode(remoteRecord) as Map<String, dynamic>;
      final publicKey = _decodePublicKey(record['publicKey'] as String);
      if (publicKey == null ||
          sha256.convert(publicKey).toString() != record['fingerprint']) {
        throw const KubusNodeIdentityException();
      }
      nodeId = record['nodeId'] as String;
      publicKeyBase64Url = record['publicKey'] as String;
      fingerprint = record['fingerprint'] as String;
      credential = record['credential'] as String;
      endpoint = null;
      remoteEndpoint = null;
    }
    if (epoch != _epoch || owner != _ownerOf()) return false;
    _provenOrigins.clear();
    _endpoint = endpoint;
    _credential = credential;
    _fingerprint = fingerprint;
    _publicKeyBase64Url = publicKeyBase64Url;
    _nodeId = nodeId;
    _remoteEndpoint = remoteEndpoint;
    _syncHttpTransports();
    return isPaired;
  }

  /// A pairing stored before pairings had owners goes to the account that is
  /// signed in when it is first read. One made as a guest moves to the account
  /// too, unless that account has its own or ended it; then the guest's stays
  /// where it is.
  /// One read at a time, so that two accounts can never both take either.
  Future<void> _adoptPairing(String owner) {
    final adoption = _adoption.catchError((_) {}).then((_) async {
      await _movePairing((base) => base, owner);
      final own = await _store.read(_keyFor(_credentialKey, owner)) ??
          await _store.read(_keyFor(_remotePairingKey, owner)) ??
          await _store.read(_keyFor(_unpairedKey, owner));
      if (own == null) {
        await _movePairing((base) => _keyFor(base, ''), owner);
      }
    });
    _adoption = adoption;
    return adoption;
  }

  Future<void> _movePairing(String Function(String) from, String owner) async {
    final moved = <String, String>{};
    for (final base in _pairingKeys) {
      final value = await _store.read(from(base));
      if (value != null) moved[base] = value;
    }
    if (moved.isEmpty) return;
    for (final base in _pairingKeys) {
      final value = moved[base];
      if (value == null) {
        await _store.delete(_keyFor(base, owner));
      } else {
        await _store.write(_keyFor(base, owner), value);
      }
    }
    for (final base in moved.keys) {
      await _store.delete(from(base));
    }
  }

  /// Puts the pairing down: every channel to the Node is closed and nothing of
  /// it stays in memory. What is stored stays, for its owner.
  void close() {
    _epoch++;
    _endChannels();
    final resolver = _resolver;
    if (resolver != null) {
      for (final kind in KubusNodeTransportKind.values) {
        _detachRung(resolver.release(kind));
      }
    }
    _endpoint = null;
    _credential = null;
    _fingerprint = null;
    _publicKeyBase64Url = null;
    _nodeId = null;
    _remoteEndpoint = null;
    _provenOrigins.clear();
    _probesInFlight.clear();
  }

  /// Ends signalling and every channel negotiated through it.
  void _endChannels() {
    _pairings++;
    final signaling = _signaling;
    _signaling = null;
    if (signaling != null) unawaited(signaling.dispose());
    final resolver = _resolver;
    if (resolver == null) return;
    _detachRung(resolver.release(KubusNodeTransportKind.webRtcDirect));
    _detachRung(resolver.release(KubusNodeTransportKind.webRtcRelay));
  }

  /// Re-reads a stored address, dropping one this build would refuse to store.
  ///
  /// The scheme rule is applied on the way in as well as on the way out: a
  /// pairing written by an earlier build must not grant a public cleartext
  /// address the credential just because it is already on disk.
  static Uri? _readStoredEndpoint(String? raw) {
    final parsed = Uri.tryParse(raw ?? '');
    if (parsed == null || !isCredentialSafeEndpoint(parsed)) return null;
    return parsed;
  }

  /// Negotiates and installs a cryptographically verified WebRTC route.
  ///
  /// The calling UI supplies its authenticated backend token; the Node's local
  /// credential never goes to the control plane. On failure the existing LAN
  /// and HTTPS rungs remain untouched, so a coordination outage cannot turn a
  /// paired Node into a global failure.
  Future<KubusNodeTransportKind?> connectRemote({
    required String signalingBaseUrl,
    required Future<String?> Function() authToken,
    required Future<IceConfiguration> Function() iceConfiguration,
  }) async {
    final resolver = _resolver;
    final nodeId = _nodeId;
    if (resolver == null || nodeId == null || nodeId.isEmpty) return null;
    if (!supportsRemoteIdentityVerification) {
      throw StateError('Re-pair this Node before enabling remote access.');
    }
    final epoch = _epoch;
    final pairing = _pairings;
    bool stale() => epoch != _epoch || pairing != _pairings;
    final previous = _signaling;
    if (previous != null) await previous.dispose();
    if (stale()) return null;
    final signaling = NodeSignalingClient(
      baseUrl: signalingBaseUrl,
      authToken: () async => stale() ? null : authToken(),
    );
    _signaling = signaling;
    try {
      final transport = await connectChannel(
          NodeRtcConnector(
            signaling: signaling,
            iceConfiguration: iceConfiguration,
            pairedPublicKey: () => pairedPublicKey,
            credential: () => stale() ? null : _credential,
          ),
          nodeId);
      if (stale()) {
        transport.close();
        await signaling.dispose();
        return null;
      }
      // Only a previous WebRTC rung can be displaced here — kinds match — and
      // this service built it on a peer connection of its own, so it is this
      // service's to close.
      resolver.adopt(transport)?.close();
      return transport.kind;
    } on Object {
      if (identical(_signaling, signaling)) _signaling = null;
      await signaling.dispose();
      rethrow;
    }
  }

  /// First-time account-authorized attachment. No LAN address or QR is used.
  Future<void> attachRemote({
    required String nodeId,
    required String publicKey,
    required String fingerprint,
    required String signalingBaseUrl,
    required Future<String?> Function() authToken,
    required Future<IceConfiguration> Function() iceConfiguration,
    required Future<Map<String, dynamic>> Function(
            String sessionId, String deviceId, String verifierHash)
        authorize,
  }) async {
    final expectedKey = _decodePublicKey(publicKey);
    if (expectedKey == null ||
        sha256.convert(expectedKey).toString() != fingerprint) {
      throw const KubusNodeIdentityException();
    }
    if (isPaired && _nodeId == nodeId && _publicKeyBase64Url != publicKey) {
      throw const KubusNodeIdentityException();
    }
    final resolver = _resolver;
    if (resolver == null) {
      throw StateError('Remote Node transport is unavailable.');
    }
    final random = Random.secure();
    String randomValue() => base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final owner = _ownerOf();
    final epoch = _epoch;
    _requireSameOwner(owner, epoch);
    final pairing = _pairings;
    void requireWanted() {
      _requireSameOwner(owner, epoch);
      if (pairing != _pairings) throw StateError('Another Node was paired.');
    }

    var deviceId = await _store.read(_deviceIdKey);
    if (deviceId == null) {
      deviceId = randomValue();
      await _store.write(_deviceIdKey, deviceId);
    }
    final verifier = randomValue();
    final signaling = NodeSignalingClient(
      baseUrl: signalingBaseUrl,
      authToken: () async => epoch == _epoch ? authToken() : null,
    );
    String? credential;
    try {
      final transport = await connectChannel(
          NodeRtcConnector(
            signaling: signaling,
            iceConfiguration: iceConfiguration,
            pairedPublicKey: () => expectedKey,
            authorizeVerifiedChannel: (transport, sessionId) async {
              // Never authorized in the name of whoever signed in meanwhile.
              requireWanted();
              final authorization = await authorize(sessionId, deviceId!,
                  sha256.convert(utf8.encode(verifier)).toString());
              final response = await transport.request(KubusNodeRequest(
                method: 'POST',
                path: '/local/v1/pairing/remote-attach',
                jsonBody: {
                  'authorization': authorization,
                  'verifier': verifier
                },
              ));
              final result = _decode(response);
              final issued = result['token'];
              if (issued is! String || !issued.startsWith('kubus_local_')) {
                throw StateError('Node did not authorize this device.');
              }
              credential = issued;
              return issued;
            },
          ),
          nodeId);
      try {
        // One secure-storage write is the commit point, preventing mixed keys
        // and credentials if the process dies between individual writes.
        requireWanted();
        await _store.write(
            _keyFor(_remotePairingKey, owner!),
            jsonEncode({
              'nodeId': nodeId,
              'publicKey': publicKey,
              'fingerprint': fingerprint,
              'credential': credential,
            }));
      } on Object {
        transport.close();
        rethrow;
      }
      await _signaling?.dispose();
      if (epoch != _epoch || pairing != _pairings) {
        transport.close();
        throw StateError('The pairing changed.');
      }
      _pairings++;
      _signaling = signaling;
      for (final kind in KubusNodeTransportKind.values) {
        _detachRung(resolver.release(kind));
      }
      _nodeId = nodeId;
      _publicKeyBase64Url = publicKey;
      _fingerprint = fingerprint;
      _credential = credential;
      _endpoint = null;
      _remoteEndpoint = null;
      _provenOrigins.clear();
      resolver.adopt(transport);
    } on Object {
      await signaling.dispose();
      rethrow;
    }
  }

  /// Drops sockets and network subscriptions owned by this service.
  Future<void> dispose() async {
    await _signaling?.dispose();
    _signaling = null;
    await _network.dispose();
  }

  Future<void> pair(
    KubusNodePairingPayload payload, {
    String label = 'art.kubus app',
  }) async {
    final owner = _ownerOf();
    final epoch = _epoch;
    _requireSameOwner(owner, epoch);
    final candidates = payload.endpoints;
    // Scheme policy is enforced here, at the transport boundary, and not only
    // in the QR parser: a caller can build a [KubusNodePairingPayload] by hand,
    // so the parser is a convenience and this is the boundary. Nothing has
    // been sent at this point, so a refusal costs the attacker nothing and
    // discloses nothing.
    for (final endpoint in candidates) {
      if (!isCredentialSafeEndpoint(endpoint)) {
        throw const FormatException(
          'A kubus Node reached over the public internet must use HTTPS; '
          'cleartext HTTP is accepted only for a private network address.',
        );
      }
      if (_isWeb && endpoint.scheme != 'https') {
        throw StateError('A secure HTTPS local node route is required on web.');
      }
    }
    final nodeId = (payload.nodeId ?? '').trim();
    final fingerprint = (payload.fingerprint ?? '').trim();
    if (nodeId.isEmpty || fingerprint.isEmpty) {
      throw const FormatException('Pairing code is missing Node identity.');
    }
    // The Node's public key must match the fingerprint printed beside the QR.
    // If they disagree, the payload was tampered with in transit and the
    // fingerprint the user just compared means nothing — refuse rather than
    // pair against an identity nobody actually verified.
    final publicKey = (payload.publicKey ?? '').trim();
    if (publicKey.isNotEmpty) {
      final decoded = _decodePublicKey(publicKey);
      if (decoded == null) {
        throw StateError('Node returned a malformed identity key.');
      }
      if (nodeFingerprintFromPublicKey(decoded) != fingerprint.toLowerCase()) {
        throw StateError('Node identity does not match its fingerprint.');
      }
    }

    // A proof recorded for a previous pairing says nothing about this one.
    _provenOrigins.clear();

    Uri? connected;
    String? token;
    Object? lastError;
    for (final endpoint in candidates) {
      try {
        // Identity first, secret second. The pairing secret is single-use but
        // it is still a secret, and an address that cannot show the node id,
        // fingerprint and public key from the QR has no business receiving it.
        await _probeEndpointIdentity(
          endpoint,
          expectedNodeId: nodeId,
          expectedFingerprint: fingerprint,
          expectedPublicKey: publicKey.isEmpty ? null : publicKey,
        );
        // Pairing deliberately bypasses the transport: it runs against the
        // endpoint in the scanned payload, before any credential exists to
        // authenticate a transport with. Its response still goes through the
        // same protocol decoder, so error semantics are identical everywhere.
        final response = await _client
            .post(
              _resolve(endpoint, '/local/v1/pairing/exchange'),
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'sessionId': payload.sessionId,
                'secret': payload.secret,
                'label': label,
              }),
            )
            .timeout(const Duration(seconds: 10));
        final data = _decode(
          KubusNodeResponse(
            statusCode: response.statusCode,
            body: response.body,
            requestPath: response.request?.url.path,
          ),
        );
        final issued = (data['token'] ?? '').toString();
        if (!issued.startsWith('kubus_local_')) {
          throw StateError('Node returned an invalid local credential.');
        }
        connected = endpoint;
        token = issued;
        break;
      } on Object catch (error) {
        lastError = error;
      }
    }
    if (connected == null || token == null) {
      _provenOrigins.clear();
      throw StateError('Unable to reach this paired kubus Node: $lastError');
    }

    _requireSameOwner(owner, epoch);
    // Nothing negotiated with the last Node may carry this one's traffic.
    if (nodeId != _nodeId) _endChannels();
    String key(String base) => _keyFor(base, owner!);
    _endpoint = connected;
    _credential = token;
    _fingerprint = fingerprint;
    _publicKeyBase64Url = publicKey.isEmpty ? null : publicKey;
    _nodeId = nodeId;
    _remoteEndpoint = _httpsEndpoint(candidates);
    _syncHttpTransports();
    await _store.write(key(_endpointKey), connected.toString());
    await _store.write(key(_credentialKey), token);
    await _store.write(key(_fingerprintKey), fingerprint);
    await _store.write(key(_nodeIdKey), nodeId);
    if (publicKey.isNotEmpty) {
      await _store.write(key(_publicKeyKey), publicKey);
    } else {
      // An older payload carries no key. Clear any key from a previous pairing
      // rather than leaving a stale one that would verify the wrong Node.
      await _store.delete(key(_publicKeyKey));
    }
    final remote = _remoteEndpoint;
    if (remote != null) {
      await _store.write(key(_remoteEndpointKey), remote.toString());
    } else {
      await _store.delete(key(_remoteEndpointKey));
    }
    await _store.delete(key(_remotePairingKey));
  }

  /// The first address in [endpoints] that can work from outside the LAN.
  static Uri? _httpsEndpoint(List<Uri> endpoints) {
    for (final endpoint in endpoints) {
      if (endpoint.scheme == 'https' && endpoint.hasAuthority) return endpoint;
    }
    return null;
  }

  /// Rebuilds the HTTP rungs from the pairing this service currently holds.
  ///
  /// The single place HTTP routes are installed and removed, so there is one
  /// answer to "which Node does this rung talk to": whichever one is paired
  /// right now. Both rungs read [_endpoint] and [_remoteEndpoint] through
  /// method tear-offs rather than capturing a URL, so no closure can outlive a
  /// pairing holding the previous Node's address — the defect that let a
  /// surviving remote rung route Node B's credential to Node A.
  void _syncHttpTransports() {
    final resolver = _resolver;
    if (resolver == null) return;
    if (_endpoint == null) {
      _detachRung(resolver.release(KubusNodeTransportKind.localDirect));
    } else {
      _detachRung(
        resolver.adopt(
          HttpNodeTransport(
            endpoint: _requireEndpoint,
            credential: () => _credential,
            kind: KubusNodeTransportKind.localDirect,
            client: _client,
          ),
        ),
      );
    }
    if (_remoteEndpoint == null) {
      _detachRung(resolver.release(KubusNodeTransportKind.remoteHttps));
    } else {
      _detachRung(
        resolver.adopt(
          NodeTransportFactory.remoteHttps(
            endpoint: _requireRemoteEndpoint,
            credential: () => _credential,
            client: _client,
          ),
        ),
      );
    }
  }

  /// Disposes a rung the ladder no longer holds.
  ///
  /// Both HTTP rungs are built on [_client], which this service also uses for
  /// pairing, identity probes and content fetches. `HttpNodeTransport.close()`
  /// closes the client it was given, so closing one detached HTTP rung would
  /// close every other HTTP route with it. An HTTP rung owns nothing else —
  /// two callbacks and a borrowed client — so dropping the reference disposes
  /// it completely. A WebRTC rung owns a peer connection and a data channel
  /// and leaks unless it is closed.
  void _detachRung(KubusNodeTransport? rung) {
    if (rung == null) return;
    switch (rung.kind) {
      case KubusNodeTransportKind.localDirect:
      case KubusNodeTransportKind.remoteHttps:
        return;
      case KubusNodeTransportKind.webRtcDirect:
      case KubusNodeTransportKind.webRtcRelay:
        rung.close();
    }
  }

  Uri _requireEndpoint() {
    final endpoint = _endpoint;
    if (endpoint == null) throw StateError('No kubus Node is paired.');
    return endpoint;
  }

  Uri _requireRemoteEndpoint() {
    final endpoint = _remoteEndpoint;
    if (endpoint == null) {
      throw StateError('This kubus Node has no remote HTTPS endpoint.');
    }
    return endpoint;
  }

  static Uint8List? _decodePublicKey(String encoded) {
    try {
      final bytes = base64Url.decode(base64Url.normalize(encoded));
      return bytes.length == 32 ? Uint8List.fromList(bytes) : null;
    } on FormatException {
      return null;
    }
  }

  // --- Endpoint identity ----------------------------------------------------
  //
  // A stored address is a hint about where the Node was, never a statement
  // about who is there now. DHCP reassigns a LAN lease, a home router's DNS
  // changes, an operator's ingress is repointed — and the address the app
  // recorded at pairing keeps resolving, to somebody else. Reachability is not
  // identity, so every rung proves who it is before it is trusted with the
  // Node credential or a private capture.

  /// Whether others on the same network cannot read what this rung carries.
  ///
  /// The Node's address at home is usually plain HTTP. That is enough for the
  /// Node's own credential, which is worth nothing anywhere else, but not for
  /// the person's kubus sign-in, which opens their whole account.
  bool _isEncryptedRung(KubusNodeTransport transport) {
    final Uri? endpoint;
    switch (transport.kind) {
      case KubusNodeTransportKind.webRtcDirect:
      case KubusNodeTransportKind.webRtcRelay:
        return true;
      case KubusNodeTransportKind.localDirect:
        endpoint = _endpoint;
      case KubusNodeTransportKind.remoteHttps:
        endpoint = _remoteEndpoint;
    }
    if (endpoint == null) return false;
    return endpoint.scheme == 'https' ||
        const {'localhost', '127.0.0.1', '::1'}.contains(endpoint.host);
  }

  /// Whether a request with the person's sign-in could be sent right now.
  bool get hasAccountRoute => _resolver?.hasAccountRoute ?? true;

  /// The guard the resolver runs before anything is sent on a rung.
  ///
  /// WebRTC rungs are exempt for a real reason rather than convenience: a
  /// WebRTC rung only exists because the peer signed a challenge with the
  /// paired Ed25519 private key while the connection was being set up. That is
  /// a strictly stronger proof than this one, and it is bound to the very
  /// channel the bytes travel on. Probing an HTTP address would prove nothing
  /// about it.
  Future<void> _proveRungBeforeSend(
    KubusNodeTransport transport,
    KubusNodeRequest request,
  ) async {
    final Uri? endpoint;
    switch (transport.kind) {
      case KubusNodeTransportKind.localDirect:
        endpoint = _endpoint;
      case KubusNodeTransportKind.remoteHttps:
        endpoint = _remoteEndpoint;
      case KubusNodeTransportKind.webRtcDirect:
      case KubusNodeTransportKind.webRtcRelay:
        return;
    }
    if (endpoint == null) {
      throw KubusNodeIdentityException(transport.kind.name);
    }
    final epoch = _epoch;
    await _proveEndpointIdentity(
      endpoint,
      fresh: _carriesPrivatePayload(request),
    );
    // The proof was for the pairing that was here when it began.
    if (epoch != _epoch) {
      throw KubusNodeIdentityException(transport.kind.name);
    }
  }

  /// Whether [request] carries — or returns — data that must never reach the
  /// wrong machine even once.
  ///
  /// Capture routes carry the spatial capture itself. Content routes return
  /// it. Spatial and compute routes carry manifests and the user's backend
  /// authorization. All of them prove identity again immediately before
  /// sending rather than trusting a cached verdict, because "verified four
  /// minutes ago" and "verified now" are different claims and only one of them
  /// is worth a capture.
  static bool _carriesPrivatePayload(KubusNodeRequest request) =>
      request.path.startsWith('/local/v1/captures/') ||
      request.path.startsWith('/local/v1/content/') ||
      request.path.startsWith('/local/v1/spatial/') ||
      request.path.startsWith('/local/v1/compute/');

  /// Proves [endpoint] still belongs to the paired Node.
  ///
  /// ## The caching rule
  ///
  /// A verdict is cached against the endpoint's *origin* — scheme, host and
  /// port — because that is exactly what decides which machine receives the
  /// bytes; a different path on the same origin is the same machine. Four
  /// rules bound how stale a cached verdict can be:
  ///
  ///  * it lives in memory only, so a new process or session starts with
  ///    nothing proved and re-proves on its first request;
  ///  * it expires after [_identityVerificationTtl];
  ///  * a network change clears it outright, because the same address can name
  ///    a different machine on a different network;
  ///  * [fresh] bypasses it entirely, and every private transfer sets it.
  ///
  /// A resolved endpoint that changes host or port is a different origin with
  /// no entry of its own, so it is proved before it is used. Concurrent
  /// callers share one probe rather than opening one each.
  Future<void> _proveEndpointIdentity(
    Uri endpoint, {
    required bool fresh,
  }) {
    final origin = _originOf(endpoint);
    // Joining a probe that is already running is safe even for a fresh check:
    // it started moments ago and has not answered yet.
    final inFlight = _probesInFlight[origin];
    if (inFlight != null) return inFlight;
    if (!fresh) {
      final provenAt = _provenOrigins[origin];
      if (provenAt != null &&
          DateTime.now().toUtc().difference(provenAt) <
              _identityVerificationTtl) {
        return Future<void>.value();
      }
    }
    final nodeId = _nodeId;
    final fingerprint = _fingerprint;
    if ((nodeId ?? '').isEmpty || (fingerprint ?? '').isEmpty) {
      // Nothing to compare against. Refuse rather than treat "we cannot check"
      // as "it checked out".
      return Future<void>.error(
        KubusNodeIdentityException(origin),
        StackTrace.current,
      );
    }
    final probe = _probeEndpointIdentity(
      endpoint,
      expectedNodeId: nodeId!,
      expectedFingerprint: fingerprint!,
      expectedPublicKey: _publicKeyBase64Url,
    );
    _probesInFlight[origin] = probe;
    return probe.whenComplete(() => _probesInFlight.remove(origin));
  }

  /// Requires [endpoint] to *prove* it is the paired Node, and records it.
  ///
  /// The request is unauthenticated. That is the whole point: this is the only
  /// thing this app is willing to send to an address it has not yet proved, so
  /// it must disclose nothing. Attaching the bearer credential here would hand
  /// the Node credential to whoever answered — precisely the disclosure this
  /// check exists to prevent — and inspecting the response of a request that
  /// already carried the credential would be too late to matter.
  ///
  /// ## Why a signature, and not a matching node id or fingerprint
  ///
  /// Reading identity fields back from the endpoint and comparing them proves
  /// nothing. The node id, fingerprint and public key are all printed in the
  /// pairing QR code, so anyone who has seen it — or seen any earlier answer
  /// from any endpoint — can repeat all three. Comparing them catches a DHCP
  /// lease that moved; it does not catch anybody who is trying.
  ///
  /// The only thing that distinguishes the real Node is possession of the
  /// private key whose public half this device recorded at pairing. So this
  /// picks a fresh random challenge and requires a signature over it, verified
  /// against the recorded key — the same proof, built by the same canonical
  /// builder, that the data channel demands after it opens.
  ///
  /// A live relay that forwards the challenge to the real Node and returns its
  /// answer is not defeated by this, and cannot be without binding the proof to
  /// the channel. On an HTTPS rung TLS already authenticates the host; on a
  /// cleartext LAN rung the attacker must already be on the network.
  ///
  /// The node id and fingerprint are still compared, after the signature: the
  /// signature settles *who* answered, and those settle that it is the same
  /// record this device is holding.
  Future<void> _probeEndpointIdentity(
    Uri endpoint, {
    required String expectedNodeId,
    required String expectedFingerprint,
    String? expectedPublicKey,
  }) async {
    final origin = _originOf(endpoint);
    // Without the Node's public key there is nothing to verify a signature
    // against, and this refuses rather than falling back to comparing values
    // anyone could repeat. A pairing recorded before the Node published its
    // key has to be made again: "we cannot check" must never read as "it
    // checked out".
    final pairedKey = _decodePublicKey(expectedPublicKey ?? '');
    if (pairedKey == null) throw KubusNodeIdentityException(origin);

    final challenge = NodeIdentityChallenge.generate(
      sessionId: kHttpIdentitySessionId,
    );
    // A route that will not answer at all is a transport failure, not an
    // identity failure, and is allowed to propagate as one so the ladder can
    // fail over normally.
    final response = await _client
        .post(
          _resolve(endpoint, '/local/v1/identity/proof'),
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(challenge.toRequestMetadata()),
        )
        .timeout(const Duration(seconds: 10));
    Object? body;
    try {
      body = jsonDecode(response.body.isEmpty ? '{}' : response.body);
    } on FormatException {
      body = null;
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        body is! Map<String, dynamic>) {
      throw KubusNodeIdentityException(origin);
    }
    final info = body['success'] == true && body['data'] is Map<String, dynamic>
        ? body['data'] as Map<String, dynamic>
        : body;
    try {
      await verifyNodeIdentityProof(
        challenge: challenge,
        response: info,
        pairedPublicKey: pairedKey,
      );
    } on NodeIdentityException {
      // Deliberately collapsed: the ladder only needs to know this rung is not
      // the paired Node. Why it failed is a diagnostic, not a routing input.
      throw KubusNodeIdentityException(origin);
    }
    if (!_identityMatches(
      info,
      expectedNodeId: expectedNodeId,
      expectedFingerprint: expectedFingerprint,
      expectedPublicKey: expectedPublicKey,
    )) {
      throw KubusNodeIdentityException(origin);
    }
    _provenOrigins[origin] = DateTime.now().toUtc();
  }

  /// Whether an `/local/v1/info` answer is the paired Node's.
  ///
  /// The node id and the fingerprint are both compared because they fail
  /// differently: an id is what the control plane routes on, a fingerprint is
  /// what a person compared on screen at pairing. When this device also
  /// recorded the Node's Ed25519 public key, the endpoint must present the
  /// same key — a v3 pairing means the Node publishes it, so an endpoint that
  /// cannot show it is not that Node.
  static bool _identityMatches(
    Map<String, dynamic> info, {
    required String expectedNodeId,
    required String expectedFingerprint,
    String? expectedPublicKey,
  }) {
    if ((info['nodeId'] ?? '').toString().trim() != expectedNodeId) {
      return false;
    }
    if ((info['fingerprint'] ?? '').toString().trim().toLowerCase() !=
        expectedFingerprint.toLowerCase()) {
      return false;
    }
    if ((expectedPublicKey ?? '').isEmpty) return true;
    final expected = _decodePublicKey(expectedPublicKey!);
    final presented = _decodePublicKey((info['publicKey'] ?? '').toString());
    if (expected == null || presented == null) return false;
    return listEquals(expected, presented);
  }

  /// Scheme, host and port — what actually decides which machine is reached.
  static String _originOf(Uri endpoint) =>
      '${endpoint.scheme}://${endpoint.host}:${endpoint.port}';

  /// An HTTP endpoint that has just proved it is the paired Node.
  ///
  /// Used by the streaming download, which is not yet a transport operation.
  /// Candidates are proved one at a time and never on each other's authority:
  /// a failure on the LAN address does not authorize the HTTPS ingress.
  Future<Uri> _provenHttpEndpoint() async {
    final seen = <String>{};
    Object? lastError;
    StackTrace? lastStack;
    for (final endpoint
        in <Uri?>[_endpoint, _remoteEndpoint].whereType<Uri>()) {
      if (!seen.add(_originOf(endpoint))) continue;
      try {
        await _proveEndpointIdentity(endpoint, fresh: true);
        return endpoint;
      } on Object catch (error, stack) {
        lastError = error;
        lastStack = stack;
      }
    }
    if (lastError != null) {
      Error.throwWithStackTrace(lastError, lastStack ?? StackTrace.current);
    }
    throw const KubusNodeIdentityException();
  }

  // --- Endpoint address policy ----------------------------------------------

  /// Whether [endpoint] may be trusted with the Node credential.
  ///
  /// HTTPS is allowed on ordinary trust rules — the transport authenticates
  /// the host and encrypts the credential. Cleartext HTTP is allowed only for
  /// an address that cannot exist outside a private network, because a pairing
  /// secret or a bearer token sent in the clear across the public internet is
  /// readable by every hop in between.
  static bool isCredentialSafeEndpoint(Uri endpoint) {
    if (!endpoint.hasAuthority || endpoint.host.isEmpty) return false;
    if (endpoint.scheme == 'https') return true;
    if (endpoint.scheme != 'http') return false;
    return isPrivateNetworkHost(endpoint);
  }

  /// Whether [endpoint] names a host that can only exist on a private network.
  ///
  /// Answers the question the scheme rule needs: could these bytes cross the
  /// public internet? An IP literal is decided by its range; a name is decided
  /// by whether it belongs to a namespace that cannot be delegated publicly.
  ///
  /// Names are matched on whole labels, never as substrings, so
  /// `192.168.1.1.evil.com` — a perfectly ordinary public name that happens to
  /// begin with a private address — is rejected, as is `notlocal`.
  static bool isPrivateNetworkHost(Uri endpoint) {
    var host = endpoint.host.toLowerCase();
    if (host.isEmpty) return false;
    // A fully qualified name may carry a trailing root label.
    if (host.endsWith('.')) host = host.substring(0, host.length - 1);
    if (host.isEmpty) return false;

    final address = InternetAddress.tryParse(host);
    if (address != null) return _isPrivateAddress(address);

    // Not an IP literal, so it is a name.
    if (host == 'localhost') return true;
    return host.endsWith('.localhost') ||
        // mDNS, and the namespaces reserved for names that never leave a site.
        host.endsWith('.local') ||
        host.endsWith('.home.arpa') ||
        host.endsWith('.internal');
  }

  static bool _isPrivateAddress(InternetAddress address) {
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      return _isPrivateIPv4(bytes);
    }
    if (bytes.length != 16) return false;
    // ::1 — loopback.
    if (_allZero(bytes, 0, 15) && bytes[15] == 1) return true;
    // fe80::/10 — link-local.
    if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) return true;
    // fc00::/7 — unique local addresses.
    if ((bytes[0] & 0xfe) == 0xfc) return true;
    // ::ffff:a.b.c.d — an IPv4 address wearing an IPv6 shape. Judge it by the
    // address it actually carries, or a public host reached as
    // `[::ffff:203.0.113.9]` would slip past every IPv4 rule above.
    if (_allZero(bytes, 0, 10) && bytes[10] == 0xff && bytes[11] == 0xff) {
      return _isPrivateIPv4(bytes.sublist(12));
    }
    // ::a.b.c.d — the deprecated IPv4-compatible form, judged the same way.
    // `::` and `::1` are already handled above.
    if (_allZero(bytes, 0, 12)) return _isPrivateIPv4(bytes.sublist(12));
    return false;
  }

  static bool _isPrivateIPv4(List<int> b) {
    if (b.length != 4) return false;
    // 10.0.0.0/8
    if (b[0] == 10) return true;
    // 127.0.0.0/8 — loopback.
    if (b[0] == 127) return true;
    // 169.254.0.0/16 — link-local.
    if (b[0] == 169 && b[1] == 254) return true;
    // 172.16.0.0/12
    if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
    // 192.168.0.0/16
    if (b[0] == 192 && b[1] == 168) return true;
    // 100.64.0.0/10 — carrier-grade NAT. Not the user's own network, but it is
    // never routed across the public internet either.
    if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true;
    return false;
  }

  static bool _allZero(List<int> bytes, int start, int end) {
    for (var i = start; i < end; i++) {
      if (bytes[i] != 0) return false;
    }
    return true;
  }

  /// Forgets the paired Node completely.
  ///
  /// Every rung goes, not just the WebRTC ones: a surviving remote HTTPS rung
  /// kept the previous Node's URL alive, and pairing a second Node then let
  /// that rung carry the *new* Node's credential, requests and capture uploads
  /// to the *old* Node's address whenever the LAN route was unavailable. The
  /// proof cache goes with them, so the next pairing proves every address from
  /// scratch instead of inheriting a verdict about a Node that is no longer
  /// paired.
  Future<void> unpair() async {
    final owner = _ownerOf();
    if (owner == null) return;
    close();
    final guestPairing = owner.isEmpty
        ? null
        : await _store.read(_keyFor(_credentialKey, '')) ??
            await _store.read(_keyFor(_remotePairingKey, ''));
    await Future.wait([
      if (guestPairing != null) _store.write(_keyFor(_unpairedKey, owner), '1'),
      for (final base in _pairingKeys) _store.delete(_keyFor(base, owner)),
      // The address list of earlier builds, which nothing reads.
      _store.delete(_legacyEndpointsKey),
    ]);
  }

  Future<KubusNodeSnapshot> fetchSnapshot() async {
    final responses = await Future.wait([
      _get('/local/v1/info'),
      _get('/local/v1/status'),
      _get('/local/v1/capabilities'),
      _get('/local/v1/storage'),
      _get('/local/v1/network'),
    ]);
    final capabilityData = responses[2];
    return KubusNodeSnapshot(
      info: responses[0],
      status: responses[1],
      capabilities:
          (capabilityData['capabilities'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .toList(growable: false),
      worker: capabilityData['worker'] is Map<String, dynamic>
          ? capabilityData['worker'] as Map<String, dynamic>
          : const {},
      storage: responses[3],
      network: responses[4],
    );
  }

  Future<Map<String, dynamic>> fetchStorage() => _get('/local/v1/storage');
  Future<Map<String, dynamic>> fetchNetwork() => _get('/local/v1/network');

  Future<Map<String, dynamic>> getCapture(String id) =>
      _get('/local/v1/captures/${Uri.encodeComponent(id)}');

  /// Deletes a capture.
  ///
  /// Keyed on the capture itself: deleting `c1` twice is deleting `c1`, so a
  /// failover that replays this converges instead of doing something new.
  Future<void> deleteCapture(String id) async {
    await _request(
      'DELETE',
      '/local/v1/captures/${Uri.encodeComponent(id)}',
      idempotencyKey:
          NodeIdempotencyKey.forOperation('capture.delete', scope: id),
    );
  }

  // --- Streaming capture transfer -------------------------------------------
  //
  // Spatial captures are streamed into a node-side draft one file at a time.
  // The older whole-package JSON endpoint required base64-encoding the entire
  // capture into a single document, which inflated it by a third on the wire
  // and forced both sides to hold every frame at once — unusable for a
  // continuous mobile capture.

  /// Opens a draft the capture's files are streamed into.
  ///
  /// Throws [KubusNodeUnsupportedException] when the paired node predates the
  /// streaming API, so the caller can ask the user to update it rather than
  /// surfacing a bare 404.
  ///
  /// [localCaptureId] is the capture's stable client-side identity and is what
  /// the draft is keyed on. It must be the same value across every retry of
  /// the same capture — including after an app restart — or the Node cannot
  /// tell a resumed upload from a second capture of the same scene.
  ///
  /// It is required, and cannot be derived from [metadata]. A digest of the
  /// metadata is not an identity: two genuinely distinct captures of the same
  /// scene, taken with the same device against the same artwork, produce byte
  /// identical metadata and would collide onto one idempotency key — the Node
  /// would answer the second with the first capture's draft and the second
  /// capture would be silently discarded. Only the caller knows which capture
  /// this is, so only the caller can name it.
  Future<KubusCaptureDraft> beginCaptureDraft(
    Map<String, dynamic> metadata, {
    required String localCaptureId,
  }) async =>
      KubusCaptureDraft.fromJson(
        await _post(
          '/local/v1/captures/drafts',
          metadata,
          idempotencyKey: NodeIdempotencyKey.forOperation(
            'capture.draft',
            scope: localCaptureId,
          ),
        ),
      );

  /// Streams one file into a draft straight off disk.
  ///
  /// The body is a [Stream], so a frame is never materialized in Dart memory
  /// as a whole capture — only the HTTP client's own buffer is in play.
  /// Re-uploading a path overwrites it, so a retry converges rather than
  /// duplicating.
  Future<KubusCaptureDraft> uploadCaptureDraftFile({
    required String draftId,
    required String path,
    required File file,
    required String mimeType,
    Duration timeout = const Duration(minutes: 5),
    void Function(int sentBytes)? onBytesSent,
    NodeTransferCancellation? cancellation,
  }) async {
    if (!isPaired) throw StateError('No kubus Node is paired.');
    final response = await _transport.streamUpload(
      KubusNodeRequest(
        method: 'PUT',
        path: '/local/v1/captures/drafts/${Uri.encodeComponent(draftId)}/files',
        query: <String, String>{'path': path},
        timeout: timeout,
        // A PUT names the exact slot it fills, so replaying it rewrites the
        // same file rather than appending a second one. That is what makes an
        // interrupted large upload safe to resume on a different rung.
        idempotencyKey: NodeIdempotencyKey.forOperation(
          'capture.draft-file',
          scope: '$draftId:$path',
        ),
      ),
      file: file,
      contentType: mimeType,
      onBytesSent: onBytesSent,
      cancellation: cancellation,
    );
    return KubusCaptureDraft.fromJson(_decode(response));
  }

  /// Draft progress, so an interrupted transfer resumes instead of restarting.
  Future<KubusCaptureDraft> getCaptureDraft(String draftId) async =>
      KubusCaptureDraft.fromJson(
        await _get('/local/v1/captures/drafts/${Uri.encodeComponent(draftId)}'),
      );

  /// Finalizes a draft into a durable capture record.
  ///
  /// The highest-stakes mutation in the flow: a commit whose response is lost
  /// is indistinguishable from one that never ran, and an unkeyed retry would
  /// produce a second durable capture of the same scene. Keyed on the draft,
  /// which is stable for the life of the transfer, so the Node returns the
  /// already-committed record instead of committing again.
  Future<Map<String, dynamic>> commitCaptureDraft(String draftId) => _post(
        '/local/v1/captures/drafts/${Uri.encodeComponent(draftId)}/commit',
        const {},
        timeout: const Duration(minutes: 5),
        idempotencyKey:
            NodeIdempotencyKey.forOperation('capture.commit', scope: draftId),
      );

  /// Abandons a draft and everything already uploaded into it.
  Future<void> discardCaptureDraft(String draftId) async {
    await _request(
      'DELETE',
      '/local/v1/captures/drafts/${Uri.encodeComponent(draftId)}',
      idempotencyKey: NodeIdempotencyKey.forOperation(
        'capture.draft-discard',
        scope: draftId,
      ),
    );
  }

  /// Creates a processing job.
  ///
  /// [requestId] is the caller's stable identity for *this* request and must
  /// be held across retries — minting a fresh one per attempt would defeat
  /// deduplication and start the same reconstruction twice. Callers that
  /// already have a durable handle (a capture id) should pass it.
  Future<KubusNodeJob> createJob({
    required String type,
    required Map<String, dynamic> input,
    required String requestId,
  }) async =>
      KubusNodeJob.fromJson(
        await _post(
          '/local/v1/jobs',
          {'type': type, 'input': input},
          idempotencyKey:
              NodeIdempotencyKey.forOperation('job.create', scope: requestId),
        ),
      );
  Future<List<KubusNodeJob>> listJobs() async =>
      ((await _get('/local/v1/jobs'))['jobs'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(KubusNodeJob.fromJson)
          .toList(growable: false);
  Future<KubusNodeJob> getJob(String id) async => KubusNodeJob.fromJson(
        await _get('/local/v1/jobs/${Uri.encodeComponent(id)}'),
      );
  Future<KubusNodeJob> cancelJob(String id) async => KubusNodeJob.fromJson(
        await _post(
          '/local/v1/jobs/${Uri.encodeComponent(id)}/cancel',
          const {},
          idempotencyKey:
              NodeIdempotencyKey.forOperation('job.cancel', scope: id),
        ),
      );
  Future<Map<String, dynamic>> getSpatial(String id) =>
      _get('/local/v1/spatial/${Uri.encodeComponent(id)}');

  /// Streams a private Node content object straight to disk.
  ///
  /// Used for processed variants, which are far too large to sit in the Dart
  /// heap: `bodyBytes` would retain the whole splat until it reached the phone
  /// library. The bytes go from the socket to the file and are never
  /// accumulated.
  ///
  /// This route still bypasses the transport ladder — it needs a raw streamed
  /// response, which the ladder does not model yet — so it proves the
  /// endpoint's identity itself via [_provenHttpEndpoint] rather than relying
  /// on the resolver's guard. The proof happens *before* the bearer credential
  /// is attached: a private capture and the Node credential are exactly what
  /// must not reach a host that turned out to be someone else.
  Future<void> downloadContentToFile(String cid, File destination) async {
    if (!isPaired) throw StateError('No kubus Node is paired.');
    final epoch = _epoch;
    final endpoint = await _provenHttpEndpoint();
    if (epoch != _epoch) throw StateError('No kubus Node is paired.');
    final path = '/local/v1/content/${Uri.encodeComponent(cid)}';
    final request = http.Request('GET', _resolve(endpoint, path))
      ..headers['Authorization'] = 'Bearer $_credential';
    final response =
        await _client.send(request).timeout(const Duration(minutes: 5));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Lets the shared decoder raise the Node's own error, rather than
      // inventing a second error vocabulary for this one route. The body is
      // only drained on the failure path, where it is small.
      final failure = await http.Response.fromStream(response);
      _decode(
        KubusNodeResponse(
          statusCode: failure.statusCode,
          body: failure.body,
          requestPath: path,
        ),
      );
    }
    await destination.parent.create(recursive: true);
    final sink = destination.openWrite();
    try {
      await sink.addStream(response.stream);
    } finally {
      await sink.close();
    }
  }

  /// Requests reconstruction on someone else's GPU.
  ///
  /// Keyed on the capture and the chosen provider: a lost response must not
  /// dispatch the same private capture to a second paid provider.
  Future<KubusRemoteComputeJob> createRemoteComputeJob({
    required String backendAuthorization,
    required String captureId,
    required KubusComputeCandidate provider,
    required Map<String, dynamic> requirements,
  }) async =>
      KubusRemoteComputeJob.fromJson(
        await _post(
          '/local/v1/compute/jobs',
          {
            'backendAuthorization': backendAuthorization,
            'captureId': captureId,
            'provider': provider.toJson(),
            'requirements': requirements,
            'type': 'spatial.reconstruct',
          },
          timeout: const Duration(minutes: 10),
          idempotencyKey: NodeIdempotencyKey.forOperation(
            'compute.job',
            scope: '$captureId:${provider.nodeId}',
          ),
        ),
      );

  Future<KubusRemoteComputeJob> getRemoteComputeJob(
    String id,
    String backendAuthorization,
  ) async =>
      KubusRemoteComputeJob.fromJson(
        await _post(
          '/local/v1/compute/jobs/${Uri.encodeComponent(id)}/status',
          {'backendAuthorization': backendAuthorization},
          idempotencyKey: NodeIdempotencyKey.forOperation(
            'compute.job-status',
            scope: id,
          ),
        ),
      );

  Future<Map<String, dynamic>> retrieveRemoteComputeResult(
    String id,
    String backendAuthorization,
  ) =>
      _post(
        '/local/v1/compute/jobs/${Uri.encodeComponent(id)}/retrieve',
        {'backendAuthorization': backendAuthorization},
        timeout: const Duration(minutes: 10),
        idempotencyKey: NodeIdempotencyKey.forOperation(
          'compute.job-retrieve',
          scope: id,
        ),
      );

  Future<KubusRemoteComputeJob> acknowledgeRemoteComputeResult({
    required String id,
    required String backendAuthorization,
    required bool accepted,
    String? reason,
  }) async =>
      KubusRemoteComputeJob.fromJson(
        await _post(
          '/local/v1/compute/jobs/${Uri.encodeComponent(id)}/acknowledge',
          {
            'backendAuthorization': backendAuthorization,
            'accepted': accepted,
            if (reason != null) 'reason': reason,
          },
          // The verdict is part of the key: re-sending "accepted" is a replay,
          // but a later rejection is a different decision and must get through.
          idempotencyKey: NodeIdempotencyKey.forOperation(
            'compute.job-acknowledge',
            scope: '$id:${accepted ? 'accept' : 'reject'}',
          ),
        ),
      );

  Future<KubusRemoteComputeJob> cancelRemoteComputeJob(
    String id,
    String backendAuthorization,
  ) async =>
      KubusRemoteComputeJob.fromJson(
        await _post(
          '/local/v1/compute/jobs/${Uri.encodeComponent(id)}/cancel',
          {'backendAuthorization': backendAuthorization},
          idempotencyKey: NodeIdempotencyKey.forOperation(
            'compute.job-cancel',
            scope: id,
          ),
        ),
      );

  Future<Map<String, dynamic>> getComputeSettings() =>
      _get('/local/v1/compute/settings');

  /// Replaces the Node's remote-compute settings.
  ///
  /// Keyed on a digest of the settings themselves: replaying the same write is
  /// a no-op the Node can recognise, while a genuinely different update is a
  /// different key and is never mistaken for a replay.
  Future<Map<String, dynamic>> updateComputeSettings(
    Map<String, dynamic> settings,
  ) async =>
      _decode(
        await _request(
          'PUT',
          '/local/v1/compute/settings',
          body: settings,
          idempotencyKey: NodeIdempotencyKey.forOperation(
            'compute.settings',
            scope: sha256
                .convert(utf8.encode(jsonEncode(settings)))
                .toString()
                .substring(0, 32),
          ),
        ),
      );

  Future<List<KubusContentCandidate>> resolveContentCandidates(
    String raw, {
    String? localPath,
    bool allowPublic = true,
  }) async {
    // A variant already downloaded to this device is offered before any
    // network route: it is the same object, costs nothing to read, and works
    // with no connectivity at all. A path that no longer exists is skipped
    // rather than returned, so a cache the OS reclaimed falls through to the
    // network instead of failing the load.
    final local = localPath == null ? null : File(localPath);
    final localCandidates = <KubusContentCandidate>[];
    if (local != null && await local.exists()) {
      localCandidates.add(
        KubusContentCandidate(uri: local.uri, source: 'spatial_library'),
      );
    }
    final cid = _extractCid(raw);
    if (cid == null) {
      return <KubusContentCandidate>[
        ...localCandidates,
        if (allowPublic)
          ...StorageConfig.resolveAllUrls(raw).map(
            (url) => KubusContentCandidate(
              uri: Uri.parse(url),
              source: 'configured',
            ),
          ),
      ];
    }
    final candidates = <KubusContentCandidate>[...localCandidates];
    if (localCandidates.isEmpty && !_isWeb && isPaired) {
      final epoch = _epoch;
      try {
        final endpoint = await _provenHttpEndpoint();
        if (epoch == _epoch) {
          candidates.add(
            KubusContentCandidate(
              uri: _resolve(
                endpoint,
                '/local/v1/content/${Uri.encodeComponent(cid)}',
              ),
              source: 'kubus_node',
              headers: {'Authorization': 'Bearer $_credential'},
            ),
          );
        }
      } catch (_) {
        // The Node's credential goes only to an address that has just proved
        // it is this Node; without that proof the other routes remain.
      }
    }
    if (!allowPublic) return candidates;
    candidates.addAll(
      StorageConfig.resolveAllUrls('ipfs://$cid').map(
        (url) =>
            KubusContentCandidate(uri: Uri.parse(url), source: 'ipfs_gateway'),
      ),
    );
    final backend = StorageConfig.httpBackend;
    if (backend.isNotEmpty) {
      candidates.add(
        KubusContentCandidate(
          uri: Uri.parse('$backend/uploads/${Uri.encodeComponent(cid)}'),
          source: 'legacy_static_upload',
        ),
      );
    }
    return candidates;
  }

  Future<Uint8List> fetchContent(String raw) async {
    Object? lastError;
    for (final candidate in await resolveContentCandidates(raw)) {
      try {
        final response = await _client
            .get(candidate.uri, headers: candidate.headers)
            .timeout(const Duration(seconds: 30));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response.bodyBytes;
        }
        lastError = StateError(
          '${candidate.source} returned ${response.statusCode}',
        );
      } catch (error) {
        lastError = error;
      }
    }
    throw StateError('Content is unavailable: $lastError');
  }

  /// Asks the paired Node to begin an account-authorized permission rotation.
  ///
  /// The Node — not this app — mints the grant, because the grant is bound to
  /// the Node's Ed25519 identity and only the Node can prove it. The app's part
  /// is to authorize the returned installation with the signed-in account.
  Future<Map<String, dynamic>> beginComputePermissionUpdate() =>
      _post('/local/v1/compute/permission-update', const {});

  /// Current phase of an in-flight permission rotation, driven by the Node.
  Future<Map<String, dynamic>> computePermissionUpdateStatus() =>
      _get('/local/v1/compute/permission-update');

  Future<Map<String, dynamic>> _get(String path) async =>
      _decode(await _request('GET', path));
  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 20),
    NodeIdempotencyKey? idempotencyKey,
  }) async =>
      _decode(await _request(
        'POST',
        path,
        body: body,
        timeout: timeout,
        idempotencyKey: idempotencyKey,
      ));
  Future<KubusNodeResponse> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 20),
    NodeIdempotencyKey? idempotencyKey,
  }) async {
    if (!isPaired) throw StateError('No kubus Node is paired.');
    return _transport.request(
      KubusNodeRequest(
        method: method,
        path: path,
        jsonBody: body,
        timeout: timeout,
        idempotencyKey: idempotencyKey,
        carriesAccount: body?.containsKey('backendAuthorization') ?? false,
      ),
    );
  }

  static Map<String, dynamic> _decode(KubusNodeResponse response) {
    final Object? body;
    try {
      body = jsonDecode(response.body.isEmpty ? '{}' : response.body);
    } on FormatException {
      throw KubusNodeRequestException(
        statusCode: response.statusCode,
        code: 'node_response_invalid',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // `code` is the machine-readable fact; `error` is its message, which
      // for a typed node failure is the same string but for an unexpected one
      // is free text.
      final code = body is Map
          ? (body['code'] ?? body['error'] ?? 'node_request_failed').toString()
          : 'node_request_failed';
      final details = body is Map && body['details'] is Map
          ? Map<String, dynamic>.from(body['details'] as Map)
          : const <String, dynamic>{};
      // A node that has never heard of a route is a version mismatch, not a
      // transient failure: the client asks the user to update it.
      if (response.statusCode == 404 &&
          const {
            'local_route_not_found',
            'not_found',
            'route_not_found',
            'node_request_failed',
          }.contains(code)) {
        throw KubusNodeUnsupportedException(
          response.requestPath ?? 'unknown',
        );
      }
      throw KubusNodeRequestException(
        statusCode: response.statusCode,
        code: code,
        details: details,
      );
    }
    if (body is Map<String, dynamic> &&
        body['success'] == true &&
        body['data'] is Map<String, dynamic>) {
      return body['data'] as Map<String, dynamic>;
    }
    if (body is Map<String, dynamic>) return body;
    throw const FormatException('Invalid kubus Node response');
  }

  static Uri _resolve(Uri base, String path) =>
      base.replace(path: path, query: null, fragment: null);
  static String? _extractCid(String raw) {
    var value = raw.trim();
    if (StorageConfig.isLikelyCid(value)) return value;
    if (value.startsWith('ipfs://')) value = value.substring(7);
    if (value.startsWith('/ipfs/')) value = value.substring(6);
    if (value.startsWith('ipfs/')) value = value.substring(5);
    final cid = value.split('/').first;
    return StorageConfig.isLikelyCid(cid) ? cid : null;
  }
}
