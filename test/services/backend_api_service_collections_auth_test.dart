import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

class _FakeWalletService extends SolanaWalletService {
  _FakeWalletService(this.walletAddress);

  final String walletAddress;

  @override
  bool get hasActiveKeyPair => true;

  @override
  String? get activePublicKey => walletAddress;

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    return base64Encode(utf8.encode('sig:$messageBase64'));
  }
}

class _InactiveWalletService extends SolanaWalletService {
  @override
  bool get hasActiveKeyPair => false;

  @override
  String? get activePublicKey => null;

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    throw UnsupportedError('No signing key available');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PublicFallbackService().resetForTesting();
    final outbox = PublicActionOutboxService();
    await outbox.resetForTesting();
    outbox.bindSigner(
      walletService:
          _FakeWalletService('WalletTest111111111111111111111111111111'),
      walletAddressResolver: () => 'WalletTest111111111111111111111111111111',
    );
    await outbox.initialize();
    final api = BackendApiService();
    api.setPreferredWalletAddress(null);
    api.setAuthTokenForTesting(null);
  });

  group('collection detail', _collectionDetailReads);

  test('getCollections for another wallet does not auto-issue auth', () async {
    final requests = <http.Request>[];

    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requests.add(request);

      // The only expected call is an unauthenticated GET to /api/collections.
      if (request.method.toUpperCase() == 'GET' &&
          request.url.path.endsWith('/api/collections')) {
        return http.Response(
          jsonEncode(<String, Object?>{'data': <Object?>[]}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      // Anything else would indicate auth issuance or unexpected side-effects.
      return http.Response(
        jsonEncode(<String, Object?>{
          'error': 'unexpected request',
          'path': request.url.path,
          'method': request.method
        }),
        500,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    await api.getCollections(walletAddress: 'someone_else_wallet', limit: 6);

    expect(requests, isNotEmpty);
    expect(requests.every((r) => r.method.toUpperCase() == 'GET'), isTrue);
    expect(
      requests.every((r) => r.url.path.endsWith('/api/collections')),
      isTrue,
      reason:
          'Expected only collections fetch requests when viewing another user\'s collections.',
    );

    // Critical security behavior: no auth header should be attached for other users.
    expect(
      requests.every((r) =>
          !r.headers.keys.any((k) => k.toLowerCase() == 'authorization')),
      isTrue,
      reason:
          'Viewing another user\'s collections must not include Authorization nor trigger token issuance.',
    );
  });

  test('getCollections keeps implicit self requests scoped in snapshot mode',
      () async {
    const selfWallet = 'WalletSelf11111111111111111111111111111111';
    const selfCid =
        'bafybeigdyrzt5bq2dp2i5m2h3x2p6g7c6f3s4n5m6p7q8r9s0t1u2v3w4';
    const placeholderCid =
        'bafybeihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku';

    final registry = <String, dynamic>{
      'version': '2026-03-29',
      'generatedAt': '2026-03-29T12:00:00Z',
      'datasets': <String, dynamic>{
        for (final key in PublicFallbackService.requiredDatasetKeys)
          key: <String, dynamic>{
            'cid': key == 'collections' ? selfCid : placeholderCid,
            'generatedAt': '2026-03-29T12:00:00Z',
          },
      },
    };
    final collections = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'self-collection',
        'name': 'My Collection',
        'walletAddress': selfWallet,
      },
      <String, dynamic>{
        'id': 'other-collection',
        'name': 'Other Collection',
        'walletAddress': 'WalletOther11111111111111111111111111111',
      },
    ];

    SharedPreferences.setMockInitialValues(<String, Object>{
      'public_snapshot_registry_cache_v1': jsonEncode(registry),
      'public_snapshot_registry_raw_cache_v1': jsonEncode(registry),
      'public_snapshot_dataset_raw_cache_v1_collections':
          jsonEncode(collections),
      'public_snapshot_dataset_cid_cache_v1_collections': selfCid,
    });

    final fallbackService = PublicFallbackService();
    await fallbackService.resetForTesting();
    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i += 1) {
      fallbackService.recordBackendFailure();
    }

    final api = BackendApiService();
    api.setPreferredWalletAddress(selfWallet);

    final result = await api.getCollections(limit: 10);

    expect(fallbackService.mode, AppRuntimeMode.ipfsFallback);
    expect(result, hasLength(1));
    expect(result.single['id'], 'self-collection');
  });

  test('getCollections generic 500 does not increment primary outage counters',
      () async {
    final requests = <http.Request>[];
    final fallbackService = PublicFallbackService();
    final api = BackendApiService();

    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': false,
          'error': 'internal server error',
        }),
        500,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    final result = await api.getCollections(
      walletAddress: 'WalletOther11111111111111111111111111111',
      limit: 6,
    );

    expect(result, isEmpty);
    expect(fallbackService.mode, AppRuntimeMode.live);
    expect(fallbackService.consecutiveBackendFailures, 0);
    expect(requests, isNotEmpty);
    expect(
      requests.every((request) =>
          request.url.host == Uri.parse(AppConfig.baseApiUrl).host),
      isTrue,
      reason: 'Generic 500 responses are not outage signals.',
    );
  });

  test('queueable mutation failures do not increment primary outage counters',
      () async {
    final fallbackService = PublicFallbackService();
    final outboxService = PublicActionOutboxService();
    final api = BackendApiService();
    // An offline action is only signed for a session that names its account
    // and wallet.
    api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
      accountId: 'like-actor',
      wallet: 'WalletTest111111111111111111111111111111',
    ));

    api.setHttpClient(MockClient((request) async {
      if (request.url.path.contains('/api/artworks/') &&
          request.url.path.endsWith('/like')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': false,
            'error': 'temporary outage',
          }),
          503,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response(
        jsonEncode(<String, Object?>{'success': false, 'error': 'unexpected'}),
        500,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    final likes = await api.likeArtwork('art-queue-1');
    expect(likes, isNull);

    expect(fallbackService.consecutiveBackendFailures, 0);
    expect(fallbackService.mode, AppRuntimeMode.live);
    expect(outboxService.queuedActionCount, 1);
  });

  test('queueable writes preserve primary 4xx instead of queuing', () async {
    final requests = <http.Request>[];
    final outboxService = PublicActionOutboxService();
    final api = BackendApiService();

    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      if (request.url.host == Uri.parse(AppConfig.baseApiUrl).host) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': false,
            'error': 'artwork not found',
          }),
          404,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response(
        jsonEncode(<String, Object?>{
          'success': false,
          'error': 'unexpected second response',
        }),
        503,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    await expectLater(
      api.likeArtwork('missing-artwork'),
      throwsA(
        isA<BackendApiRequestException>().having(
          (error) => error.statusCode,
          'statusCode',
          404,
        ),
      ),
    );

    expect(requests, hasLength(1));
    expect(requests.single.url.host, Uri.parse(AppConfig.baseApiUrl).host);
    expect(outboxService.queuedActionCount, 0);
  });

  test('ipfs fallback write path does not queue when session cannot sign',
      () async {
    final fallbackService = PublicFallbackService();
    final outboxService = PublicActionOutboxService();
    final api = BackendApiService();

    await outboxService.resetForTesting();
    outboxService.bindSigner(
      walletService: _InactiveWalletService(),
      walletAddressResolver: () => 'WalletTest111111111111111111111111111111',
    );
    await outboxService.initialize();

    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i += 1) {
      fallbackService.recordBackendFailure();
    }

    await expectLater(
      api.likeArtwork('art-ipfs-no-signer'),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('public snapshot fallback'),
        ),
      ),
    );

    expect(fallbackService.mode, AppRuntimeMode.ipfsFallback);
    expect(outboxService.queuedActionCount, 0);
  });

  test('street art claims are blocked while snapshot fallback is active',
      () async {
    final fallbackService = PublicFallbackService();
    final api = BackendApiService();
    var requestCount = 0;

    api.setHttpClient(MockClient((request) async {
      requestCount += 1;
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': <Object?>[]}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i += 1) {
      fallbackService.recordBackendFailure();
    }

    await expectLater(
      api.getStreetArtClaims('marker-ipfs'),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('Street art claims is unavailable'),
        ),
      ),
    );

    expect(fallbackService.mode, AppRuntimeMode.ipfsFallback);
    expect(requestCount, 0);
  });

  test('an answered 404 read resets the outage counter before the threshold',
      () async {
    final fallbackService = PublicFallbackService();
    final api = BackendApiService();
    var status = 502;

    api.setHttpClient(MockClient((request) async {
      return http.Response(
        jsonEncode(<String, Object?>{'success': false}),
        status,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    for (var i = 0; i < AppConfig.backendOutageFailureThreshold - 1; i += 1) {
      await api.listEvents();
    }
    expect(
      fallbackService.consecutiveBackendFailures,
      AppConfig.backendOutageFailureThreshold - 1,
    );

    // A live server that answers 404 is reachable: the read is turned into an
    // empty list and the consecutive-failure counter starts again.
    status = 404;
    expect(await api.listEvents(), isEmpty);
    expect(fallbackService.consecutiveBackendFailures, 0);

    status = 502;
    await api.listEvents();
    expect(fallbackService.consecutiveBackendFailures, 1);
    expect(fallbackService.mode, AppRuntimeMode.live);
  });

  test('typed 502 event reads increment the outage counter', () async {
    final fallbackService = PublicFallbackService();
    final api = BackendApiService();

    api.setHttpClient(MockClient((request) async {
      return http.Response(
        jsonEncode(<String, Object?>{'success': false}),
        502,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    await api.listEvents();

    expect(fallbackService.consecutiveBackendFailures, 1);
  });
}

void _collectionDetailReads() {
  Future<List<String?>> sent(BackendApiService api, {int first = 200}) async {
    final headers = <String?>[];
    api.setHttpClient(MockClient((request) async {
      headers.add(request.headers['Authorization']);
      final status = headers.length == 1 ? first : 200;
      return http.Response(
          jsonEncode({
            'success': status == 200,
            'data': {'id': 'c-auth', 'name': 'Private'}
          }),
          status,
          headers: const {'content-type': 'application/json'});
    }));
    await api.getCollection('c-auth-$first-${headers.hashCode}');
    return headers;
  }

  test('the collection detail read carries the session', () async {
    final api = BackendApiService();
    AccountSessionFixture.start(accountId: 'owner');
    addTearDown(AccountSessionFixture.end);
    expect((await sent(api)).single, startsWith('Bearer '));
  });

  test('a public visitor reads a collection without one', () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    expect(await sent(api), [null]);
  });

  test('an answer to the previous account is not stored', () async {
    final answer = Completer<Map<String, dynamic>>();
    final provider = CollectionsProvider(api: _Late(answer.future));
    addTearDown(provider.dispose);
    final read = provider.fetchCollection('c1', force: true);
    provider.clearAccountScopedState();
    answer.complete({'id': 'c1', 'name': 'Somebody private'});
    expect(await read, isNull);
    expect(provider.getCollectionById('c1'), isNull);
    expect(provider.errorFor('c1'), isNull);
  });

  test('a changed record read for the previous account is not stored',
      () async {
    final answer = Completer<Map<String, dynamic>>();
    final provider = CollectionsProvider(api: _Late(answer.future));
    addTearDown(provider.dispose);
    final added =
        provider.addArtworks(collectionId: 'c1', artworkIds: const ['a1']);
    await pumpEventQueue();
    provider.clearAccountScopedState();
    answer.complete({'id': 'c1', 'name': 'Somebody private'});
    expect(await added, isNull);
    expect(provider.getCollectionById('c1'), isNull);
  });
}

class _Late implements BackendApiService {
  _Late(this.answer);
  final Future<Map<String, dynamic>> answer;
  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) => answer;
  @override
  Future<void> addArtworkToCollection(
      {required String collectionId,
      required String artworkId,
      String? notes}) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
