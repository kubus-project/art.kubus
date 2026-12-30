import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/node/node_identity_proof.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemoryCredentialStore implements KubusNodeCredentialStore {
  final values = <String, String>{};
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Real key material for the fake Node: the service will not trust an HTTP
/// endpoint that cannot sign the nonce it chose.
class _NodeIdentity {
  _NodeIdentity(this.keyPair, this.publicKey);
  final SimpleKeyPair keyPair;
  final Uint8List publicKey;

  String get publicKeyBase64Url => base64Url.encode(publicKey);
  String get fingerprint => nodeFingerprintFromPublicKey(publicKey);

  static Future<_NodeIdentity> create() async {
    final keyPair = await Ed25519().newKeyPairFromSeed(List<int>.filled(32, 5));
    final key = await keyPair.extractPublicKey();
    return _NodeIdentity(keyPair, Uint8List.fromList(key.bytes));
  }

  Future<http.Response> proofFor(http.Request request) async {
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    final nonce = Uint8List.fromList(
      base64.decode(base64.normalize(body['nonce'].toString())),
    );
    final signature = await Ed25519().sign(
      buildIdentityProofMessage(
        protocolVersion: kIdentityProofProtocolVersion,
        sessionId: kHttpIdentitySessionId,
        nonce: nonce,
        publicKey: publicKey,
        clientRole: 'client',
      ),
      keyPair: keyPair,
    );
    return http.Response(
      jsonEncode({
        'protocolVersion': kIdentityProofProtocolVersion,
        'sessionId': kHttpIdentitySessionId,
        'nodeId': 'node-1',
        'fingerprint': fingerprint,
        'publicKey': publicKeyBase64Url,
        'signature': base64.encode(signature.bytes),
      }),
      200,
    );
  }
}

late final _NodeIdentity _node;

String _accountToken() {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'id': 'account-a',
        'sub': 'account-a',
        'exp': (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600,
      })))
      .replaceAll('=', '');
  return 'e30.$payload.';
}

/// A paired service whose Node answers only while [reachable] is true.
///
/// Models the cold start this test is about: the app opens away from the Node's
/// LAN, so the only rung it has fails, and the remote rung arrives afterwards.
Future<KubusNodeService> _pairedService(bool Function() reachable) async {
  final store = _MemoryCredentialStore();
  await store.write('kubus_node_endpoint_v1', 'http://192.168.1.8:8787');
  await store.write('kubus_node_credential_v1', 'kubus_local_testtoken');
  await store.write('kubus_node_id_v2', 'node-1');
  await store.write('kubus_node_fingerprint_v1', _node.fingerprint);
  await store.write('kubus_node_public_key_v1', _node.publicKeyBase64Url);
  final service = KubusNodeService(
    credentialStore: store,
    isWeb: false,
    client: MockClient((request) async {
      if (!reachable()) throw http.ClientException('off-lan');
      if (request.url.path.endsWith('/identity/proof')) {
        return _node.proofFor(request);
      }
      if (request.url.path.endsWith('/info')) {
        return http.Response(
          jsonEncode({'nodeId': 'node-1', 'fingerprint': _node.fingerprint}),
          200,
        );
      }
      if (request.url.path.endsWith('/jobs')) {
        return http.Response(jsonEncode({'jobs': []}), 200);
      }
      return http.Response(jsonEncode({'status': 'online'}), 200);
    }),
  );
  await service.initialize();
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Ruling on node review finding 2: a pairing belongs to an account, and a
  // guest reads none. These pairings are a signed-in account's.
  setUp(() => AccountIdentity.setAccountKey('account-a'));
  tearDown(AccountIdentity.resetForTesting);

  setUpAll(() async {
    _node = await _NodeIdentity.create();
  });

  test(
      'a corrupted remote identity is an identity error and keeps saved pairing',
      () async {
    final store = _MemoryCredentialStore();
    final saved = jsonEncode({
      'nodeId': 'node-1',
      'publicKey': _node.publicKeyBase64Url,
      'fingerprint': '0' * 64,
      'credential': 'kubus_local_testtoken',
    });
    await store.write('kubus_node_remote_pairing_v1', saved);
    final provider = KubusNodeProvider(
      service: KubusNodeService(credentialStore: store, isWeb: false),
    );
    await provider.initialize();
    expect(provider.state, KubusNodeConnectionState.error);
    expect(
        provider.connectionDetail, KubusNodeConnectionDetail.identityMismatch);
    // The account it went to keeps it.
    expect(store.values['kubus_node_remote_pairing_v1.account-a'], saved);
    provider.dispose();
  });

  // What regressed was the decision to re-read, not the connection: a working
  // remote rung was installed and nothing ever asked the Node anything again,
  // so the UI kept showing an unreachable Node. `refresh()` notifies its
  // listeners however it ends, so a notification is exactly "it re-read".

  test('a restored remote route re-reads state', () async {
    var reachable = false;
    final provider =
        KubusNodeProvider(service: await _pairedService(() => reachable));

    // Cold start off-LAN: the only rung there is fails.
    await provider.refresh();
    expect(provider.state, KubusNodeConnectionState.unavailable);

    var notifications = 0;
    provider.addListener(() => notifications++);

    // The remote rung is up. Before this fix, nothing followed.
    reachable = true;
    await provider.refreshAfterRouteRestored(true);

    expect(notifications, greaterThan(0),
        reason: 'installing a working route must be followed by a re-read');
  });

  test('a route that never came up does not trigger a pointless round trip',
      () async {
    final provider =
        KubusNodeProvider(service: await _pairedService(() => false));
    await provider.refresh();
    expect(provider.state, KubusNodeConnectionState.unavailable);

    var notifications = 0;
    provider.addListener(() => notifications++);

    await provider.refreshAfterRouteRestored(false);

    expect(notifications, isZero,
        reason: 'state must follow an actual Node response, not an attempt');
  });

  test('an already-paired provider is not refreshed a second time', () async {
    final provider =
        KubusNodeProvider(service: await _pairedService(() => true));
    await provider.refresh();
    expect(provider.state, KubusNodeConnectionState.paired);

    var notifications = 0;
    provider.addListener(() => notifications++);

    // The LAN rung already answered; asking again would tell us what we know.
    await provider.refreshAfterRouteRestored(true);

    expect(notifications, isZero);
    expect(provider.state, KubusNodeConnectionState.paired);
  });

  test('compute discovery reads the app API without sending its token to Node',
      () async {
    final api = BackendApiService();
    final token = _accountToken();
    api.setAuthTokenForTesting(token);
    final apiRequests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      apiRequests.add(request);
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'nodes': [
              {
                'nodeId': 'provider-1',
                'label': 'studio-node-47',
                'encryptionPublicKey': 'x25519-public',
                'signingPublicKey': 'ed25519-public',
                'gpu': {'model': 'RTX 4090', 'totalVramBytes': 25769803776},
                'queue': {'queuedJobs': 0},
                'reliability': {'successRate': 0.994},
                'worker': {'version': '1.1.5'},
              },
            ],
          },
        }),
        200,
      );
    }));
    final nodeRequests = <http.Request>[];
    final service = KubusNodeService(
      credentialStore: _MemoryCredentialStore(),
      isWeb: false,
      client: MockClient((request) async {
        nodeRequests.add(request);
        if (request.url.path.endsWith('/identity/proof')) {
          return _node.proofFor(request);
        }
        if (request.url.path.endsWith('/info')) {
          return http.Response(
            jsonEncode({'nodeId': 'node-1', 'fingerprint': _node.fingerprint}),
            200,
          );
        }
        if (request.url.path.endsWith('/pairing/exchange')) {
          return http.Response(
            jsonEncode({'token': 'kubus_local_testtoken'}),
            201,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    await service.pair(KubusNodePairingPayload(
      endpoint: Uri.parse('http://192.168.1.8:8787'),
      sessionId: 'session-1',
      secret: 'one-time-secret',
      nodeId: 'node-1',
      fingerprint: _node.fingerprint,
      publicKey: _node.publicKeyBase64Url,
    ));
    nodeRequests.clear();
    final provider = KubusNodeProvider(service: service);
    addTearDown(provider.dispose);
    addTearDown(() {
      api.setAuthTokenForTesting(null);
      api.setHttpClient(createPlatformHttpClient());
    });

    final candidates = await provider.loadComputeCandidates(
      inputBytes: 4096,
      minimumVramBytes: 8192,
    );

    expect(apiRequests, hasLength(1));
    expect(apiRequests.single.method, 'GET');
    expect(apiRequests.single.url.path, '/api/compute/nodes/available');
    expect(apiRequests.single.url.scheme, 'https');
    expect(apiRequests.single.url.host, Uri.parse(AppConfig.baseApiUrl).host);
    expect(apiRequests.single.url.queryParameters, {
      'type': 'spatial.reconstruct',
      'inputBytes': '4096',
      'minimumVramBytes': '8192',
    });
    expect(apiRequests.single.headers['Authorization'], 'Bearer $token');
    expect(candidates.single.nodeId, 'provider-1');
    expect(candidates.single.label, 'studio-node-47');
    expect(candidates.single.jobsAhead, 0);
    expect(provider.computeCandidates, candidates);
    expect(
      nodeRequests.any((request) =>
          request.body.contains(token) ||
          request.headers.values.any((value) => value.contains(token))),
      isFalse,
    );
  });

  test('compute discovery asks a visitor to sign in before any request',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    var requests = 0;
    api.setHttpClient(MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    }));
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    final provider = KubusNodeProvider(
      service: KubusNodeService(
        credentialStore: _MemoryCredentialStore(),
        isWeb: false,
      ),
    );
    addTearDown(provider.dispose);

    await expectLater(
      provider.loadComputeCandidates(inputBytes: 4096),
      throwsStateError,
    );
    expect(requests, 0);
  });
}
