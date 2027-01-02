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
  _collectionMembershipAccountSwitches();

  test('add and remove publish their returned collection', () async {
    Map<String, dynamic> record(int count) => <String, dynamic>{
          'id': 'collection-a',
          'name': 'A collection',
          'walletAddress': 'wallet-a',
          'isPublic': false,
          'artworkCount': count,
          'artworks': <dynamic>[],
        };

    final api = _MembershipApi();
    final provider = CollectionsProvider(api: api);
    addTearDown(provider.dispose);
    var notifications = 0;
    provider.addListener(() => notifications++);

    api.collectionAnswer = Completer<Map<String, dynamic>>()
      ..complete(record(2));
    final added = await provider.addArtworks(
      collectionId: 'collection-a',
      artworkIds: const <String>['work-a'],
    );
    expect(added?.artworkCount, 2);
    expect(provider.getCollectionById('collection-a')?.artworkCount, 2);

    api.collectionAnswer = Completer<Map<String, dynamic>>()
      ..complete(record(1));
    final removed = await provider.removeArtwork(
      collectionId: 'collection-a',
      artworkId: 'work-a',
    );
    expect(removed?.artworkCount, 1);
    expect(provider.getCollectionById('collection-a')?.artworkCount, 1);
    expect(notifications, greaterThan(0));
  });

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

    // A failed read is a failure, never an account without collections.
    await expectLater(
      api.getCollections(
        walletAddress: 'WalletOther11111111111111111111111111111',
        limit: 6,
      ),
      throwsA(isA<Exception>()
          .having((error) => '$error', 'message', contains('500'))),
    );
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

  test('an account without a wallet: an unread list is a failure, not "none"',
      () async {
    final api = BackendApiService();
    api.setHttpClient(MockClient((_) async => http.Response('down', 503)));
    await expectLater(api.getCollections(limit: 6),
        throwsA(isA<BackendApiRequestException>()));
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
      {required String collectionId, required String artworkId}) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MembershipApi implements BackendApiService {
  Completer<Map<String, dynamic>>? collectionAnswer;
  Completer<void>? createGate;
  Completer<void> createStarted = Completer<void>();
  Map<String, dynamic> createAnswer = <String, dynamic>{
    'id': 'created-under-a',
  };
  Completer<List<Map<String, dynamic>>>? collectionListAnswer;
  Completer<void> collectionListStarted = Completer<void>();
  int collectionListCalls = 0;
  List<Map<String, dynamic>> collectionList = <Map<String, dynamic>>[];
  Completer<void>? addGate;
  Completer<void>? deleteGate;
  final collectionReadStarted = Completer<void>();
  final addStarted = Completer<void>();
  final deleteStarted = Completer<void>();
  int addCalls = 0;
  int removeCalls = 0;

  @override
  Future<void> addArtworkToCollection({
    required String collectionId,
    required String artworkId,
  }) async {
    addCalls += 1;
    if (!addStarted.isCompleted) addStarted.complete();
    await addGate?.future;
  }

  @override
  Future<Map<String, dynamic>> createCollection({
    required String name,
    String? description,
    bool isPublic = true,
    String? thumbnailUrl,
  }) async {
    if (!createStarted.isCompleted) createStarted.complete();
    final gate = createGate;
    if (gate != null) await gate.future;
    return createAnswer;
  }

  @override
  Future<List<Map<String, dynamic>>> getCollections({
    String? walletAddress,
    int page = 1,
    int limit = 20,
    String? legacyWalletAddress,
  }) async {
    collectionListCalls += 1;
    if (!collectionListStarted.isCompleted) collectionListStarted.complete();
    final answer = collectionListAnswer;
    if (answer != null) return await answer.future;
    return collectionList;
  }

  @override
  Future<void> deleteCollection(String collectionId) async {
    if (!deleteStarted.isCompleted) deleteStarted.complete();
    await deleteGate?.future;
  }

  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) {
    if (!collectionReadStarted.isCompleted) collectionReadStarted.complete();
    return collectionAnswer!.future;
  }

  @override
  Future<void> removeArtworkFromCollection({
    required String collectionId,
    required String artworkId,
  }) async {
    removeCalls += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _collectionMembershipAccountSwitches() {
  for (final remove in <bool>[false, true]) {
    test(
        '${remove ? 'remove' : 'add'} reload failure after a switch leaves B untouched',
        () async {
      final api = _MembershipApi()
        ..collectionAnswer = Completer<Map<String, dynamic>>();
      final provider = CollectionsProvider(api: api);
      addTearDown(provider.dispose);
      final snapshots = <({List<String> ids, bool loading, String? error})>[];
      provider.addListener(() => snapshots.add((
            ids: provider.collections.map((item) => item.id).toList(),
            loading: provider.isLoading('collection-a'),
            error: provider.errorFor('collection-a'),
          )));

      final pending = remove
          ? provider.removeArtwork(
              collectionId: 'collection-a', artworkId: 'work-a')
          : provider.addArtworks(
              collectionId: 'collection-a', artworkIds: const ['work-a']);
      await api.collectionReadStarted.future;
      provider.clearAccountScopedState();
      final bSnapshotCount = snapshots.length;
      api.collectionAnswer!.completeError(StateError('A reload failed'));

      expect(await pending, isNull);
      expect(provider.collections, isEmpty);
      expect(provider.getCollectionById('collection-a'), isNull);
      expect(provider.isLoading('collection-a'), isFalse);
      expect(provider.errorFor('collection-a'), isNull);
      expect(snapshots.skip(bSnapshotCount), isEmpty);
    });
  }

  test('multi-add stops before a second membership write after a switch',
      () async {
    final api = _MembershipApi()..addGate = Completer<void>();
    final provider = CollectionsProvider(api: api);
    addTearDown(provider.dispose);

    final pending = provider.addArtworks(
      collectionId: 'collection-a',
      artworkIds: const <String>['work-one', 'work-two'],
    );
    await api.addStarted.future;
    provider.clearAccountScopedState();
    api.addGate!.complete();

    expect(await pending, isNull);
    expect(api.addCalls, 1);
    expect(provider.collections, isEmpty);
    expect(provider.isLoading('collection-a'), isFalse);
    expect(provider.errorFor('collection-a'), isNull);
  });

  test('a cancelled collection lookup after creation is not success', () async {
    final api = _MembershipApi()
      ..collectionAnswer = Completer<Map<String, dynamic>>();
    final provider = CollectionsProvider(api: api);
    addTearDown(provider.dispose);

    final pending = provider.createCollection(name: 'A collection');
    await api.collectionReadStarted.future;
    provider.clearAccountScopedState();
    api.collectionAnswer!.complete(<String, dynamic>{
      'id': 'created-under-a',
      'name': 'A collection',
    });

    final result = await pending;
    expect(result.success, isFalse);
    expect(result.collectionId, isNull);
    expect(result.record, isNull);
    expect(provider.getCollectionById('created-under-a'), isNull);
  });

  test('a failed collection lookup after a switch is cancelled', () async {
    final api = _MembershipApi()
      ..collectionAnswer = Completer<Map<String, dynamic>>();
    final provider = CollectionsProvider(api: api);
    addTearDown(provider.dispose);

    final pending = provider.createCollection(name: 'A collection');
    await api.collectionReadStarted.future;
    provider.clearAccountScopedState();
    api.collectionAnswer!.completeError(StateError('A lookup failed'));

    final result = await pending;
    expect(result.success, isFalse);
    expect(result.collectionId, isNull);
    expect(result.refreshRequired, isFalse);
    expect(provider.getCollectionById('created-under-a'), isNull);
    expect(provider.listError, isNull);
  });

  test('a same-account collection lookup failure keeps the created ID',
      () async {
    final api = _MembershipApi()
      ..collectionAnswer = Completer<Map<String, dynamic>>();
    final provider = CollectionsProvider(api: api);
    addTearDown(provider.dispose);

    final pending = provider.createCollection(name: 'A collection');
    await api.collectionReadStarted.future;
    api.collectionAnswer!.completeError(StateError('lookup unavailable'));

    final result = await pending;
    expect(result.success, isTrue);
    expect(result.collectionId, 'created-under-a');
    expect(result.refreshRequired, isTrue);
  });

  for (final failPost in <bool>[false, true]) {
    test(
        'a switch during collection POST ${failPost ? 'failure' : 'success'} is cancelled',
        () async {
      final api = _MembershipApi()..createGate = Completer<void>();
      final provider = CollectionsProvider(api: api);
      addTearDown(provider.dispose);

      final pending = provider.createCollection(name: 'A collection');
      await api.createStarted.future;
      provider.clearAccountScopedState();
      if (failPost) {
        api.createGate!.completeError(StateError('A create failed'));
      } else {
        api.createGate!.complete();
      }

      final result = await pending;
      expect(result.success, isFalse);
      expect(result.collectionId, isNull);
      expect(result.refreshRequired, isFalse);
      expect(api.collectionReadStarted.isCompleted, isFalse);
      expect(provider.listError, isNull);
    });
  }

  test('a switch during an ID-less collection fallback is cancelled', () async {
    final api = _MembershipApi()
      ..createAnswer = <String, dynamic>{'name': 'A collection'}
      ..collectionListAnswer = Completer<List<Map<String, dynamic>>>();
    final provider = CollectionsProvider(api: api);
    addTearDown(provider.dispose);

    final pending = provider.createCollection(name: 'A collection');
    await api.collectionListStarted.future;
    provider.clearAccountScopedState();
    provider.seedPublicPresentation(<String, dynamic>{
      'id': 'collection-b',
      'title': 'B collection',
      'itemCount': 2,
    });
    api.collectionListAnswer!.complete(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'created-under-a',
        'name': 'A collection',
        'walletAddress': 'wallet-a',
        'is_public': false,
      },
    ]);

    final result = await pending;
    expect(result.success, isFalse);
    expect(result.collectionId, isNull);
    expect(result.refreshRequired, isFalse);
    expect(api.collectionListCalls, 1);
    expect(provider.getCollectionById('collection-b')?.name, 'B collection');
    expect(provider.getCollectionById('created-under-a'), isNull);
  });

  for (final remove in <bool>[false, true]) {
    test(
        '${remove ? 'remove' : 'plural add'} reload failure after a switch keeps B private state',
        () async {
      Map<String, dynamic> record(String id, String name, String wallet) =>
          <String, dynamic>{
            'id': id,
            'name': name,
            'walletAddress': wallet,
            'isPublic': false,
            'artworkCount': 1,
            'artworks': <dynamic>[],
          };

      final api = _MembershipApi()
        ..collectionList = <Map<String, dynamic>>[
          record('collection-a', 'A private collection', 'wallet-a'),
        ];
      final provider = CollectionsProvider(api: api);
      addTearDown(provider.dispose);
      await provider.loadCollections(
        refresh: true,
        walletAddress: 'account-a',
      );
      expect(provider.getCollectionById('collection-a')?.isPublic, isFalse);

      api.collectionAnswer = Completer<Map<String, dynamic>>();
      final pending = remove
          ? provider.removeArtwork(
              collectionId: 'collection-a', artworkId: 'work-a')
          : provider.addArtworks(
              collectionId: 'collection-a',
              artworkIds: const <String>['work-a'],
            );
      await api.collectionReadStarted.future;
      provider.clearAccountScopedState();
      api.collectionList = <Map<String, dynamic>>[
        record('collection-b', 'B private collection', 'wallet-b'),
      ];
      await provider.loadCollections(
        refresh: true,
        walletAddress: 'account-b',
      );
      final bNotifications = <List<String>>[];
      provider.addListener(() => bNotifications.add(
            provider.collections.map((item) => item.id).toList(),
          ));
      final notificationCount = bNotifications.length;

      api.collectionAnswer!.completeError(StateError('A reload failed'));
      expect(await pending, isNull);

      expect(provider.collections.map((item) => item.id), <String>[
        'collection-b',
      ]);
      expect(provider.getCollectionById('collection-a'), isNull);
      expect(provider.getCollectionById('collection-b')?.walletAddress,
          'wallet-b');
      expect(provider.isLoading('collection-a'), isFalse);
      expect(provider.errorFor('collection-a'), isNull);
      expect(bNotifications.skip(notificationCount), isEmpty);
    });
  }

  for (final fail in <bool>[false, true]) {
    test(
        'collection delete ${fail ? 'failure' : 'success'} after switch writes no B state',
        () async {
      final api = _MembershipApi()..deleteGate = Completer<void>();
      final provider = CollectionsProvider(api: api);
      addTearDown(provider.dispose);
      provider.seedPublicPresentation(<String, dynamic>{
        'id': 'same-id',
        'title': 'A collection',
        'itemCount': 1,
      });

      final pending = provider.deleteCollection('same-id');
      await api.deleteStarted.future;
      provider.clearAccountScopedState();
      provider.seedPublicPresentation(<String, dynamic>{
        'id': 'same-id',
        'title': 'B collection',
        'itemCount': 2,
      });
      if (fail) {
        api.deleteGate!.completeError(StateError('delete failed'));
        await expectLater(pending, throwsStateError);
      } else {
        api.deleteGate!.complete();
        await pending;
      }

      expect(provider.getCollectionById('same-id')?.name, 'B collection');
      expect(provider.isLoading('same-id'), isFalse);
      expect(provider.errorFor('same-id'), isNull);
    });
  }
}
