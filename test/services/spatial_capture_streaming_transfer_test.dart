import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/models/spatial_capture_target.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/node/node_identity_proof.dart';
import 'package:art_kubus/services/spatial_capture_policy.dart';
import 'package:art_kubus/services/spatial_capture_store.dart';
import 'package:art_kubus/services/spatial_library_store.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import '../spatial/spatial_test_fixtures.dart';

/// A stand-in kubus Node speaking the real `/local/v1/captures/drafts` contract.
///
/// Modelled on `src/localApi/localApiRouter.ts` and `src/captures/captureStore.ts`
/// so the client is exercised against the routes, status codes and payload
/// shapes the node actually implements, rather than a shape invented here.
class FakeKubusNode {
  FakeKubusNode({this.failUploadsBefore = 0, this.supportsDrafts = true});

  /// Capture ids the node refuses to reconstruct, because their stored
  /// package is no longer complete.
  final Set<String> rejectReconstructionFor = <String>{};

  /// Durable captures by their client-supplied `localCaptureId`, as the real
  /// node's commit idempotency keeps them.
  final Map<String, String> capturesByLocalId = <String, String>{};

  /// Paths the node accepts and then does not actually keep.
  ///
  /// Models what a sweep running in a second process did on the owner's node:
  /// the upload is acknowledged, the file is not there at commit time. Cleared
  /// once reported, so the client's repair can succeed.
  final Set<String> losePaths = <String>{};

  /// Paths that were accepted and lost, awaiting a commit to report them.
  final Set<String> lostPaths = <String>{};

  /// Number of file uploads to reject before starting to accept them, so a
  /// resumable transfer can be exercised.
  int failUploadsBefore;

  /// When false, draft routes 404 the way a node predating the streaming API
  /// would.
  final bool supportsDrafts;

  /// Accept this many file uploads, then refuse every later one, so a
  /// transfer can be interrupted part-way through.
  int? failUploadsAfter;
  int _acceptedUploads = 0;

  /// When true, asking for a draft's progress fails, as a lookup that times
  /// out over a bad link would.
  bool failDraftLookup = false;

  /// When set, the reconstruction job ends `failed` with this code.
  String? failJobWith;

  HttpServer? _server;
  Uri get endpoint => Uri.parse('http://127.0.0.1:${_server!.port}');

  /// Drafts by id: path -> bytes received.
  final Map<String, Map<String, List<int>>> drafts = {};
  final Map<String, Map<String, dynamic>> draftMetadata = {};
  final List<String> committed = [];
  final List<int> processedVariant = List<int>.generate(4096, (i) => i % 251);
  static const manifestCid = 'Qmaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  static const variantCid = 'Qmbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  String? committedCaptureId;

  Map<String, dynamic> get spatialManifest => <String, dynamic>{
        'schema': 'kubus.spatial/1',
        'id': 'spatial-1',
        'type': 'gaussianSplat',
        'artworkId': 'art-1',
        'captureId': committedCaptureId,
        'capturedAt': '2026-08-18T00:00:00.000Z',
        'variants': <Map<String, dynamic>>[
          <String, dynamic>{
            'role': 'spatial_mobile',
            'cid': variantCid,
            'sizeBytes': processedVariant.length,
            'mimeType': 'application/octet-stream',
            'format': 'spz',
            'storageClass': 'warm',
          },
        ],
      };

  /// Every request line, so a test can assert nothing base64-shaped was posted.
  final List<String> requests = [];

  /// Bodies of any non-streaming JSON posts, for the same reason.
  final List<String> jsonBodies = [];

  int _uploadAttempts = 0;
  int _nextId = 0;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    unawaited(_serve());
  }

  Future<void> stop() async {
    await _server?.close(force: true);
  }

  Future<void> _serve() async {
    await for (final request in _server!) {
      try {
        await _handle(request);
      } catch (_) {
        request.response.statusCode = 500;
        await request.response.close();
      }
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    requests.add('${request.method} $path');

    if (request.method == 'GET' && path == '/local/v1/info') {
      return _json(request, 200, {
        'nodeId': _nodeIdentity.nodeId,
        'fingerprint': _nodeIdentity.fingerprint,
      });
    }

    // The app proves who answered before it sends the credential or a private
    // capture, and it will not accept a repeated identity string as proof, so
    // this fake signs the challenge with real key material.
    if (request.method == 'POST' && path == '/local/v1/identity/proof') {
      final raw = await utf8.decoder.bind(request).join();
      return _json(request, 200, await _nodeIdentity.proof(raw));
    }

    if (request.method == 'POST' && path == '/local/v1/jobs') {
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      final input = body is Map ? body['input'] : null;
      final captureId = input is Map ? input['captureId'] : null;
      if (captureId is String && rejectReconstructionFor.contains(captureId)) {
        // The stored package is no longer complete, so no GPU work starts.
        return _json(request, 422, {
          'error': 'capture_package_incomplete',
          'code': 'capture_package_incomplete',
          'details': {'missingPaths': <String>[], 'missingCount': 1},
        });
      }
      return _json(request, 201, {
        'id': 'job-1',
        'type': 'spatial.reconstruct',
        'state': 'queued',
        'progress': 0,
      });
    }

    if (request.method == 'GET' && path == '/local/v1/jobs/job-1') {
      final failure = failJobWith;
      if (failure != null) {
        return _json(request, 200, {
          'id': 'job-1',
          'type': 'spatial.reconstruct',
          'state': 'failed',
          'progress': null,
          'error': {'code': failure, 'message': 'worker reported $failure'},
        });
      }
      return _json(request, 200, {
        'id': 'job-1',
        'type': 'spatial.reconstruct',
        'state': 'completed',
        'progress': 1,
        'output': {'id': 'spatial-1'},
      });
    }

    if (request.method == 'GET' && path == '/local/v1/spatial/spatial-1') {
      return _json(request, 200, {
        'id': 'spatial-1',
        'manifestCid': manifestCid,
        'manifest': spatialManifest,
      });
    }

    if (request.method == 'GET' && path == '/local/v1/content/$manifestCid') {
      final bytes = utf8.encode(jsonEncode(spatialManifest));
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.json;
      request.response.contentLength = bytes.length;
      request.response.add(bytes);
      await request.response.close();
      return;
    }

    if (request.method == 'GET' && path == '/local/v1/content/$variantCid') {
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.binary;
      request.response.contentLength = processedVariant.length;
      request.response.add(processedVariant);
      await request.response.close();
      return;
    }

    if (request.method == 'POST' && path == '/local/v1/captures/drafts') {
      final body = await utf8.decoder.bind(request).join();
      jsonBodies.add(body);
      if (!supportsDrafts) {
        return _json(request, 404, {'error': 'local_route_not_found'});
      }
      final id = 'draft-${_nextId++}';
      drafts[id] = {};
      draftMetadata[id] = jsonDecode(body) as Map<String, dynamic>;
      return _json(request, 201, {
        'id': id,
        'state': 'draft',
        'fileCount': 0,
        'sizeBytes': 0,
      });
    }

    final fileMatch =
        RegExp(r'^/local/v1/captures/drafts/([^/]+)/files$').firstMatch(path);
    if (request.method == 'PUT' && fileMatch != null) {
      final id = fileMatch.group(1)!;
      final filePath = request.uri.queryParameters['path'];
      if (filePath == null) {
        return _json(request, 400, {'error': 'capture_file_path_invalid'});
      }
      final bytes = <int>[];
      await for (final chunk in request) {
        bytes.addAll(chunk);
      }
      _uploadAttempts++;
      if (_uploadAttempts <= failUploadsBefore) {
        return _json(request, 503, {'error': 'node_busy'});
      }
      final cutoff = failUploadsAfter;
      if (cutoff != null && _acceptedUploads >= cutoff) {
        return _json(request, 503, {'error': 'node_busy'});
      }
      _acceptedUploads++;
      final draft = drafts[id];
      if (draft == null) {
        return _json(request, 404, {'error': 'capture_draft_not_found'});
      }
      if (losePaths.remove(filePath)) {
        // Acknowledged, not kept.
        lostPaths.add(filePath);
      } else {
        // Re-uploading a path overwrites it, so a retry converges.
        draft[filePath] = bytes;
      }
      return _json(request, 200, {
        'id': id,
        'state': 'draft',
        'fileCount': draft.length,
        'sizeBytes': draft.values.fold<int>(0, (sum, b) => sum + b.length),
      });
    }

    final commitMatch =
        RegExp(r'^/local/v1/captures/drafts/([^/]+)/commit$').firstMatch(path);
    if (request.method == 'POST' && commitMatch != null) {
      final id = commitMatch.group(1)!;
      final draft = drafts[id];
      if (draft == null) {
        return _json(request, 404, {'error': 'capture_draft_not_found'});
      }
      if (draft.isEmpty) {
        return _json(request, 400, {'error': 'capture_package_empty'});
      }
      if (lostPaths.isNotEmpty) {
        final missing = lostPaths.toList()..sort();
        lostPaths.clear();
        // The real node keeps the draft so the client sends only the gap.
        return _json(request, 422, {
          'error': 'capture_package_incomplete',
          'code': 'capture_package_incomplete',
          'details': {
            'missingPaths': missing,
            'missingCount': missing.length,
          },
        });
      }
      final localCaptureId =
          (draftMetadata[id]?['metadata'] as Map?)?['localCaptureId'];
      if (localCaptureId is String) {
        final existing = capturesByLocalId[localCaptureId];
        // The real node answers a repeat commit with the capture it already
        // holds — unless that capture can no longer be processed, in which
        // case the repair replaces it rather than resurrecting the damage.
        if (existing != null && !rejectReconstructionFor.contains(existing)) {
          committedCaptureId = existing;
          return _json(request, 201, {
            'id': existing,
            'state': 'stored',
            'private': true,
            'fileCount': draft.length,
            'sizeBytes': draft.values.fold<int>(0, (sum, b) => sum + b.length),
          });
        }
        if (existing != null) {
          rejectReconstructionFor.remove(existing);
          capturesByLocalId.remove(localCaptureId);
        }
      }
      committed.add(id);
      committedCaptureId = 'capture-$id';
      if (localCaptureId is String) {
        capturesByLocalId[localCaptureId] = committedCaptureId!;
      }
      return _json(request, 201, {
        'id': committedCaptureId,
        'state': 'stored',
        'private': true,
        'fileCount': draft.length,
        'sizeBytes': draft.values.fold<int>(0, (sum, b) => sum + b.length),
      });
    }

    final draftMatch =
        RegExp(r'^/local/v1/captures/drafts/([^/]+)$').firstMatch(path);
    if (draftMatch != null) {
      final id = draftMatch.group(1)!;
      final draft = drafts[id];
      if (draft == null) {
        return _json(request, 404, {'error': 'capture_draft_not_found'});
      }
      if (request.method == 'DELETE') {
        drafts.remove(id);
        return _json(request, 200, {'discarded': true});
      }
      if (failDraftLookup) {
        return _json(request, 500, {'error': 'internal_error'});
      }
      return _json(request, 200, {
        'id': id,
        'state': 'draft',
        'fileCount': draft.length,
        'sizeBytes': draft.values.fold<int>(0, (sum, b) => sum + b.length),
        'files': draft.keys.toList(),
      });
    }

    // The old whole-package endpoint. Present so the test can prove the client
    // never falls back to it.
    if (request.method == 'POST' && path == '/local/v1/captures') {
      jsonBodies.add(await utf8.decoder.bind(request).join());
      return _json(request, 201, {'id': 'legacy-capture'});
    }

    return _json(request, 404, {'error': 'local_route_not_found'});
  }

  Future<void> _json(
    HttpRequest request,
    int status,
    Map<String, dynamic> body,
  ) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    await request.response.close();
  }
}

/// Minimal node provider exposing a service pointed at the fake node.
class _TestNodeProvider implements KubusNodeProvider {
  _TestNodeProvider(this.service);

  @override
  final KubusNodeService service;

  @override
  bool get isPaired => service.isPaired;

  @override
  KubusNodeSnapshot? get snapshot => const KubusNodeSnapshot(
        status: <String, dynamic>{},
        capabilities: <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'spatial.reconstruction',
            'available': true,
            'healthy': true,
          },
        ],
      );

  @override
  Future<KubusNodeJob> startReconstruction({
    required String captureId,
    required String artworkId,
    String? markerId,
  }) =>
      service.createJob(
        type: 'spatial.reconstruct',
        input: <String, dynamic>{
          'captureId': captureId,
          'artworkId': artworkId,
          if (markerId != null) 'markerId': markerId,
        },
        // Same durable identity the production caller uses, so the fake
        // exercises the real idempotency contract.
        requestId: captureId,
      );

  @override
  Future<void> refresh() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected node call: ${invocation.memberName}');
}

class _NetworkTestNodeProvider extends _TestNodeProvider {
  _NetworkTestNodeProvider(super.service);

  bool acknowledged = false;

  @override
  Future<KubusRemoteComputeJob> startRemoteReconstruction({
    required String captureId,
    required KubusComputeCandidate provider,
    required Map<String, dynamic> requirements,
  }) async =>
      const KubusRemoteComputeJob(
        id: 'network-job-1',
        state: 'REQUESTED',
        type: 'spatial.reconstruct',
        protocolVersion: 'kubus.compute/1',
        providerNodeId: 'provider-1',
      );

  @override
  Future<KubusRemoteComputeJob> refreshRemoteJob(String id) async =>
      const KubusRemoteComputeJob(
        id: 'network-job-1',
        state: 'OUTPUT_READY',
        type: 'spatial.reconstruct',
        protocolVersion: 'kubus.compute/1',
        providerNodeId: 'provider-1',
      );

  @override
  Future<Map<String, dynamic>> retrieveRemoteResult(String id) async =>
      <String, dynamic>{'id': 'spatial-1'};

  @override
  Future<KubusRemoteComputeJob> acknowledgeRemoteResult(
    String id, {
    required bool accepted,
    String? reason,
  }) async {
    acknowledged = accepted;
    return const KubusRemoteComputeJob(
      id: 'network-job-1',
      state: 'COMPLETED',
      type: 'spatial.reconstruct',
      protocolVersion: 'kubus.compute/1',
      providerNodeId: 'provider-1',
    );
  }
}

class _OfferingNodeProvider extends _NetworkTestNodeProvider {
  _OfferingNodeProvider(super.service);

  int submitted = 0;

  @override
  Future<List<KubusComputeCandidate>> loadComputeCandidates({
    required int inputBytes,
    int minimumVramBytes = 0,
  }) async =>
      const <KubusComputeCandidate>[
        KubusComputeCandidate(
          nodeId: 'provider-1',
          label: 'Provider',
          encryptionPublicKey: 'x25519-public',
          signingPublicKey: 'ed25519-public',
          gpu: <String, dynamic>{},
          worker: <String, dynamic>{},
          reliability: <String, dynamic>{},
          queue: <String, dynamic>{},
          rankScore: 1,
        ),
      ];

  @override
  Future<KubusRemoteComputeJob> startRemoteReconstruction({
    required String captureId,
    required KubusComputeCandidate provider,
    required Map<String, dynamic> requirements,
  }) {
    submitted++;
    return super.startRemoteReconstruction(
      captureId: captureId,
      provider: provider,
      requirements: requirements,
    );
  }
}

class _MemoryCredentialStore implements KubusNodeCredentialStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);
}

Map<String, dynamic> orbitFrame(int index) {
  final angle = (index / 12) * 2 * math.pi;
  return <String, dynamic>{
    'rgb': Uint8List.fromList(List<int>.filled(48, index % 256)),
    'timestampNanos': index,
    'poseTranslation': [math.cos(angle), 0.0, math.sin(angle)],
    'poseRotation': [0.0, math.sin(angle / 2), 0.0, math.cos(angle / 2)],
    'intrinsics': {'width': 640, 'height': 480},
    'depthAvailable': false,
  };
}

/// Real Ed25519 key material for the fake Node.
///
/// The app requires a signature over a nonce it chose before it will trust an
/// HTTP endpoint with the Node credential or a private capture. The node id and
/// fingerprint are printed in the pairing QR, so echoing them proves nothing —
/// only the key does. A fake without one cannot stand in for a Node.
class _FakeNodeIdentity {
  _FakeNodeIdentity(this.keyPair, this.publicKey);

  final SimpleKeyPair keyPair;
  final Uint8List publicKey;

  String get nodeId => 'fake-node-1';
  String get publicKeyBase64Url => base64Url.encode(publicKey);
  String get fingerprint => nodeFingerprintFromPublicKey(publicKey);

  static Future<_FakeNodeIdentity> create() async {
    final keyPair = await Ed25519().newKeyPairFromSeed(
      List<int>.filled(32, 11),
    );
    final key = await keyPair.extractPublicKey();
    return _FakeNodeIdentity(keyPair, Uint8List.fromList(key.bytes));
  }

  /// Answers a challenge exactly as `POST /local/v1/identity/proof` does.
  Future<Map<String, dynamic>> proof(String requestBody) async {
    final body = jsonDecode(requestBody) as Map<String, dynamic>;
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
    return <String, dynamic>{
      'protocolVersion': kIdentityProofProtocolVersion,
      'sessionId': kHttpIdentitySessionId,
      'nodeId': nodeId,
      'fingerprint': fingerprint,
      'publicKey': publicKeyBase64Url,
      'signature': base64.encode(signature.bytes),
    };
  }
}

late final _FakeNodeIdentity _nodeIdentity;

void main() {
  // Ruling on node review finding 2: a pairing belongs to an account, and a
  // guest reads none. These pairings are a signed-in account's.
  setUp(() => AccountIdentity.setAccountKey('account-a'));
  tearDown(AccountIdentity.resetForTesting);

  setUpAll(() async {
    _nodeIdentity = await _FakeNodeIdentity.create();
  });

  late Directory root;
  late FakeKubusNode node;
  late KubusNodeService service;

  setUp(() async {
    signInSpatialAccount();
    root = await Directory.systemTemp.createTemp('kubus_stream_');
    node = FakeKubusNode();
    await node.start();
    service = KubusNodeService(
      credentialStore: _MemoryCredentialStore(),
      isWeb: false,
    );
  });

  tearDown(() async {
    await node.stop();
    signOutSpatialAccount();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<KubusNodeProvider> pairedNode() async {
    final store = _MemoryCredentialStore();
    await store.write('kubus_node_endpoint_v1', node.endpoint.toString());
    await store.write('kubus_node_credential_v1', 'kubus_local_testtoken');
    await store.write('kubus_node_id_v2', _nodeIdentity.nodeId);
    await store.write('kubus_node_fingerprint_v1', _nodeIdentity.fingerprint);
    // Without the recorded public key there is nothing to verify a signature
    // against, and the service refuses the endpoint rather than falling back
    // to comparing values anyone could repeat.
    await store.write(
      'kubus_node_public_key_v1',
      _nodeIdentity.publicKeyBase64Url,
    );
    service = KubusNodeService(credentialStore: store, isWeb: false);
    await service.initialize();
    return _TestNodeProvider(service);
  }

  Future<SpatialCaptureProvider> readyCapture({
    SpatialLibraryStore? libraryStore,
    Future<void> Function()? onLibraryChanged,
  }) async {
    final provider = SpatialCaptureProvider(
      storageRoot: root,
      libraryStore: libraryStore,
      onLibraryChanged: onLibraryChanged,
      policy: const SpatialCapturePolicy(minSampleInterval: Duration.zero),
    );
    await provider.begin(
      target: const SpatialCaptureTarget(artworkId: 'art-1'),
      capturedBy: 'wallet-1',
    );
    for (var i = 0; i < 30; i++) {
      await provider.offerFrame(orbitFrame(i), isTracking: true);
    }
    expect(provider.canFinish, isTrue);
    return provider;
  }

  Future<SpatialLibraryProvider> openLibrary(
      KubusNodeProvider nodeProvider) async {
    final library = SpatialLibraryProvider(
      store: SpatialLibraryStore(
        root: Directory('${root.path}_spatial-library'),
      ),
      legacyCaptureRoot: root,
      pollInterval: Duration.zero,
    );
    library.bindNode(nodeProvider);
    await library.initialize();
    return library;
  }

  test('finish is durable before Node processing and result returns to phone',
      () async {
    final capture = await readyCapture();
    final accepted = capture.frameCount;
    final record = await capture.finish();

    expect(capture.state, SpatialCaptureState.complete);
    expect(record.sampleCount, accepted);
    expect(node.requests, isEmpty,
        reason: 'Finish Capture must not contact a processor');

    final nodeProvider = await pairedNode();
    final library = await openLibrary(nodeProvider);
    final ready = await library.processWithOwnNode(record.localSpatialId);

    expect(ready.processingState, SpatialLibraryProcessingState.readyPrivate);
    expect(ready.integrityState, SpatialLibraryIntegrityState.valid);
    expect(ready.rawPresent, isTrue);
    expect(await File(ready.resultManifestPath!).exists(), isTrue);
    expect(await File(ready.resultVariantPaths['spatial_mobile']!).exists(),
        isTrue);
    expect(node.committed, hasLength(1));
    final draft = node.drafts.values.single;
    expect(draft.length, accepted + 1);
    expect(draft.containsKey('frames.json'), isTrue);
  });

  test('Node outage cannot turn a successful finish into capture failure',
      () async {
    final capture = await readyCapture();
    final accepted = capture.frameCount;
    await node.stop();

    final record = await capture.finish();

    expect(capture.state, SpatialCaptureState.complete);
    expect(
        record.processingState, SpatialLibraryProcessingState.capturedPrivate);
    expect(record.sampleCount, accepted);
    expect(record.rawPresent, isTrue);
    expect(await Directory(record.sourcePath).exists(), isTrue);
  });

  test('finish immediately refreshes the app-wide Spatial Library', () async {
    final store = SpatialLibraryStore(
      root: Directory('${root.path}_spatial-library'),
    );
    final library = SpatialLibraryProvider(
      store: store,
      legacyCaptureRoot: root,
    );
    await library.initialize();
    final capture = await readyCapture(
      libraryStore: store,
      onLibraryChanged: library.reload,
    );

    final record = await capture.finish();

    expect(library.records.map((item) => item.localSpatialId),
        contains(record.localSpatialId));
  });

  test('initialization makes an interrupted processing record retryable',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final store = SpatialLibraryStore(
      root: Directory('${root.path}_spatial-library'),
    );
    await store.updateProcessing(
      record.localSpatialId,
      SpatialLibraryProcessingState.downloadingResult,
    );
    final library = SpatialLibraryProvider(
      store: store,
      legacyCaptureRoot: root,
    );

    await library.initialize();

    expect(library.records.single.processingState,
        SpatialLibraryProcessingState.failedRetryable);
    expect(library.records.single.lastErrorCode, 'result_download_interrupted');
  });

  /// Signs another account in once the first file of [id] has been delivered.
  void switchAfterFirstFile(SpatialLibraryProvider library, String id) {
    var switched = false;
    library.addListener(() {
      if (switched) return;
      if ((library.transferFor(id)?.uploadedFiles ?? 0) < 1) return;
      switched = true;
      signInSpatialAccount('account-b', 'wallet-b');
    });
  }

  test('an account switch during an upload stops it and starts no job',
      () async {
    final record = await (await readyCapture()).finish();
    final library = await openLibrary(await pairedNode());
    switchAfterFirstFile(library, record.localSpatialId);

    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(anything),
    );

    expect(node.committed, isEmpty);
    expect(node.drafts.values.single.length, 1);
    expect(library.records, isEmpty);
    final paused = (await library.store.get(record.localSpatialId))!;
    expect(
      paused.processingState,
      SpatialLibraryProcessingState.waitingForProcessor,
    );
    expect(paused.jobId, isNull);

    signInSpatialAccount();
    final ready = await library.processWithOwnNode(record.localSpatialId);
    expect(ready.processingState, SpatialLibraryProcessingState.readyPrivate);
    expect(node.committed, hasLength(1));
  });

  test('a network request paused mid-upload stays open for its account',
      () async {
    final record = await (await readyCapture()).finish();
    final paired = await pairedNode();
    final compute = _OfferingNodeProvider(paired.service);
    final library = await openLibrary(compute);
    await library.openNetworkRequest(record.localSpatialId);
    switchAfterFirstFile(library, record.localSpatialId);

    expect(
      await library.advanceNetworkRequest(record.localSpatialId),
      isFalse,
    );
    expect(compute.submitted, 0);
    expect(node.committed, isEmpty);
    var stored = (await library.store.get(record.localSpatialId))!;
    expect(stored.hasActiveNetworkRequest, isTrue);
    expect(stored.lastErrorCode, isNull);

    // Signing back in is enough: the request is picked up again by itself.
    signInSpatialAccount();
    for (var i = 0; i < 400; i++) {
      stored = (await library.store.get(record.localSpatialId))!;
      if (!stored.hasActiveNetworkRequest) break;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(compute.submitted, 1);
    expect(compute.acknowledged, isTrue);
    expect(
      stored.networkRequest!.state,
      SpatialNetworkRequestState.complete,
    );
    library.dispose();
  });

  test('processing streams files and never creates aggregate base64 JSON',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final nodeProvider = await pairedNode();
    final library = await openLibrary(nodeProvider);

    await library.processWithOwnNode(record.localSpatialId);

    expect(node.requests.where((r) => r == 'POST /local/v1/captures'), isEmpty);
    for (final body in node.jsonBodies) {
      expect(body.contains('contentBase64'), isFalse);
      expect(body.contains('"files"'), isFalse);
      expect(body.length, lessThan(4096));
    }
  });

  test('measured upload progress is persisted in the library record', () async {
    final capture = await readyCapture();
    final accepted = capture.frameCount;
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());

    final ready = await library.processWithOwnNode(record.localSpatialId);

    expect(ready.uploadedFiles, accepted + 1);
    expect(ready.totalFiles, accepted + 1);
    expect(ready.uploadedBytes, ready.totalUploadBytes);
    expect(ready.uploadedBytes, greaterThan(0));
  });

  test('an interrupted upload resumes the persisted draft', () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    node.failUploadsBefore = 5;

    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(anything),
    );
    final failed = await library.store.get(record.localSpatialId);
    expect(failed!.processingState,
        SpatialLibraryProcessingState.waitingForProcessor);
    expect(failed.draftId, isNotNull);
    final draftsAfterFailure = node.drafts.length;

    node.failUploadsBefore = 0;
    final ready = await library.processWithOwnNode(record.localSpatialId);
    expect(ready.processingState, SpatialLibraryProcessingState.readyPrivate);
    expect(node.drafts.length, draftsAfterFailure);
    expect(node.committed, hasLength(1));
  });

  test('a missing Node draft is recreated without duplicate final capture',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    node.failUploadsBefore = 3;
    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(anything),
    );
    node.drafts.clear();
    node.failUploadsBefore = 0;

    final ready = await library.processWithOwnNode(record.localSpatialId);

    expect(ready.processingState, SpatialLibraryProcessingState.readyPrivate);
    expect(node.committed, hasLength(1));
  });

  test('a capture transferred to a different Node is uploaded again', () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    await library.store.recordNodeTransfer(
      record.localSpatialId,
      nodeId: 'previous-node',
      draftId: 'previous-draft',
      nodeCaptureId: 'previous-capture',
      uploadedFiles: record.sampleCount,
      uploadedBytes: record.sourceBytes,
    );

    final ready = await library.processWithOwnNode(record.localSpatialId);

    expect(ready.nodeId, 'fake-node-1');
    expect(ready.nodeCaptureId, isNot('previous-capture'));
    expect(node.committed, hasLength(1));
  });

  test('a node without streaming reports typed incompatibility and keeps raw',
      () async {
    await node.stop();
    node = FakeKubusNode(supportsDrafts: false);
    await node.start();
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());

    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(isA<KubusNodeUnsupportedException>()),
    );
    final preserved = await library.store.get(record.localSpatialId);
    expect(preserved!.rawPresent, isTrue);
    expect(await Directory(preserved.sourcePath).exists(), isTrue);
    expect(node.requests.where((r) => r == 'POST /local/v1/captures'), isEmpty);
  });

  test('network GPU uses the same durable record and result import pipeline',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final baseProvider = await pairedNode();
    final networkProvider = _NetworkTestNodeProvider(baseProvider.service);
    final library = await openLibrary(networkProvider);
    const candidate = KubusComputeCandidate(
      nodeId: 'provider-1',
      label: 'Shared GPU',
      encryptionPublicKey: 'x25519-public',
      signingPublicKey: 'ed25519-public',
      gpu: <String, dynamic>{'model': 'RTX 4090'},
      worker: <String, dynamic>{'version': '1.1.5'},
      reliability: <String, dynamic>{'successRate': 1},
      queue: <String, dynamic>{'queuedJobs': 0},
      rankScore: 1,
    );

    final ready =
        await library.processWithNetwork(record.localSpatialId, candidate);

    expect(ready.processingState, SpatialLibraryProcessingState.readyPrivate);
    expect(ready.networkProviderNodeId, 'provider-1');
    expect(ready.networkRequestId, 'network-job-1');
    expect(ready.integrityState, SpatialLibraryIntegrityState.valid);
    expect(ready.rawPresent, isTrue);
    expect(networkProvider.acknowledged, isTrue);
    expect(await File(ready.resultVariantPaths['spatial_mobile']!).exists(),
        isTrue);
  });

  test('a commit the Node refuses is repaired, not restarted', () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    // The node acknowledges this frame and then does not keep it, exactly as
    // an outside sweep did on the owner's node.
    node.losePaths.add('rgb/00000.jpg');

    final frames = <SpatialTransferProgress>[];
    library.addListener(() {
      final live = library.transferFor(record.localSpatialId);
      if (live != null) frames.add(live);
    });

    final ready = await library.processWithOwnNode(record.localSpatialId);

    // Repairing a gap takes the withdrawn bytes back out of the confirmed
    // total. Without that the bar pins at 100%, the readout claims more
    // delivered than the capture holds, and the countdown reads "1 sec" for
    // the whole repair.
    expect(frames, isNotEmpty);
    for (final frame in frames) {
      expect(
        frame.uploadedBytes,
        lessThanOrEqualTo(frame.totalBytes),
        reason: 'no frame may claim more delivered than the capture contains',
      );
      expect(frame.confirmedBytes, greaterThanOrEqualTo(0));
      expect(frame.uploadedFiles, lessThanOrEqualTo(frame.totalFiles));
    }
    expect(
      frames.any((f) => f.phase == SpatialTransferPhase.repairing),
      isTrue,
      reason: 'the repair is a phase of its own, not silent',
    );
    // A repaired file is withdrawn and then delivered again: counted back
    // in, so the transfer does not end claiming files are still missing.
    final lastMoving = frames.lastWhere(
      (f) => f.phase == SpatialTransferPhase.validating,
    );
    expect(lastMoving.uploadedFiles, lastMoving.totalFiles);
    expect(ready.uploadedFiles, ready.totalFiles);
    expect(ready.processingState, SpatialLibraryProcessingState.readyPrivate);
    // One draft and one durable capture: the transfer was completed, not
    // started again.
    expect(node.drafts, hasLength(1));
    expect(node.committed, hasLength(1));
    expect(node.drafts.values.single.containsKey('rgb/00000.jpg'), isTrue);
  });

  test('a resume that cannot reach its draft keeps the progress it had',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    node.failUploadsAfter = 5;
    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(anything),
    );
    final interrupted = await library.store.get(record.localSpatialId);
    expect(interrupted!.uploadedFiles, 5);

    // The next attempt cannot even ask the node what it holds.
    node.failDraftLookup = true;
    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(anything),
    );

    final after = await library.store.get(record.localSpatialId);
    expect(after!.uploadedFiles, 5,
        reason: 'the draft still holds five files; "0 of N" would be false');
    expect(after.totalFiles, interrupted.totalFiles);
  });

  test('a job the Node ran and failed is not "waiting for a processor"',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    node.failJobWith = 'worker_failed';

    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(anything),
    );

    final failed = await library.store.get(record.localSpatialId);
    expect(failed!.lastErrorCode, 'processing_failed');
    expect(failed.processingState,
        isNot(SpatialLibraryProcessingState.waitingForProcessor));
  });

  test('a job that found the package incomplete offers the upload again',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    node.failJobWith = 'capture_frame_file_missing';

    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(anything),
    );

    final failed = await library.store.get(record.localSpatialId);
    expect(failed!.lastErrorCode, 'capture_frame_file_missing');
  });

  test('a capture missing a file on this device never reaches the Node',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    final stored = await library.store.get(record.localSpatialId);
    await File('${stored!.sourcePath}/rgb/00000.jpg').delete();

    await expectLater(
      library.processWithOwnNode(record.localSpatialId),
      throwsA(isA<SpatialSourceIncomplete>()),
    );

    // Nothing was opened on the node, so nothing can be committed from it.
    expect(node.drafts, isEmpty);
    expect(node.committed, isEmpty);
    final failed = await library.store.get(record.localSpatialId);
    expect(failed!.lastErrorCode, 'source_incomplete');
    // The raw capture is still the user's, minus the file that vanished.
    expect(failed.rawPresent, isTrue);
  });

  test(
      'a Node replica that can no longer be processed is replaced, not retried',
      () async {
    final capture = await readyCapture();
    final record = await capture.finish();
    final library = await openLibrary(await pairedNode());
    await library.processWithOwnNode(record.localSpatialId);
    final first = await library.store.get(record.localSpatialId);
    final firstReplica = first!.nodeCaptureId;
    expect(firstReplica, isNotNull);

    // The node's copy lost files after it was stored, so it refuses to start
    // GPU work against it.
    node.rejectReconstructionFor.add(firstReplica!);

    final ready = await library.processWithOwnNode(record.localSpatialId);

    expect(ready.processingState, SpatialLibraryProcessingState.readyPrivate);
    // Re-uploaded rather than reprocessed...
    expect(node.committed.length, 2);
    // ...and the damaged replica was replaced, not joined: one local capture
    // still maps to exactly one durable copy.
    expect(node.capturesByLocalId, hasLength(1));
    expect(ready.nodeCaptureId, isNot(firstReplica));
    expect(node.capturesByLocalId.values.single, ready.nodeCaptureId);
  }, timeout: Timeout(Duration(minutes: 2)));
}
