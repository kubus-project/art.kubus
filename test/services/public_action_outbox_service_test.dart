import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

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

class _RefuseSignedQueueWriteOnce extends InMemorySharedPreferencesStore {
  _RefuseSignedQueueWriteOnce() : super.empty();

  bool refused = false;
  int removalAttempts = 0;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!refused && key.startsWith('flutter.public_action_outbox_v1_')) {
      refused = true;
      return false;
    }
    return super.setValue(valueType, key, value);
  }

  /// An emptied queue is removed, not written.
  @override
  Future<bool> remove(String key) async {
    if (key.startsWith('flutter.public_action_outbox_v1_')) {
      removalAttempts += 1;
    }
    if (!refused && key.startsWith('flutter.public_action_outbox_v1_')) {
      refused = true;
      return false;
    }
    return super.remove(key);
  }
}

Future<void> _waitUntil(bool Function() predicate) async {
  for (var index = 0; index < 20; index += 1) {
    if (predicate()) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Timed out waiting for expected condition.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PublicFallbackService fallbackService;
  late PublicActionOutboxService outboxService;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fallbackService = PublicFallbackService();
    await fallbackService.resetForTesting();
    outboxService = PublicActionOutboxService();
    await outboxService.resetForTesting();
    outboxService.bindSigner(
      walletService:
          _FakeWalletService('WalletTest111111111111111111111111111111'),
      walletAddressResolver: () => 'WalletTest111111111111111111111111111111',
    );
    await outboxService.initialize();
  });

  tearDown(() async {
    await outboxService.resetForTesting();
  });

  test('enqueueSignedAction persists a wallet-scoped signed queue entry',
      () async {
    final record = await outboxService.enqueueSignedAction(
      const PublicActionDraftPayload(
        actionType: 'like',
        entityType: 'artwork',
        entityId: 'art-1',
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getKeys().singleWhere(
          (entry) => entry.startsWith('public_action_outbox_v1_'),
        );
    final stored = prefs.getStringList(key);
    final decoded = jsonDecode(stored!.single) as Map<String, dynamic>;

    expect(outboxService.queuedActionCount, 1);
    expect(record.entityId, 'art-1');
    expect(decoded['clientActionId'], record.clientActionId);
    expect(decoded['walletAddress'], record.walletAddress);
    expect(decoded['signature'], isNotEmpty);
  });

  test('a refused signed queue write fails and leaves nothing on disk',
      () async {
    final store = _RefuseSignedQueueWriteOnce();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();

    await expectLater(
      outboxService.enqueueSignedAction(
        const PublicActionDraftPayload(
          actionType: 'like',
          entityType: 'post',
          entityId: 'refused-post',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(store.refused, isTrue);

    SharedPreferences.resetStatic();
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().where(
            (key) => key.startsWith('public_action_outbox_v1_'),
          ),
      isEmpty,
    );
    expect(outboxService.queuedActionCount, 0);
  });

  test('refused cleanup after server acceptance is retried without failure',
      () async {
    final store = _RefuseSignedQueueWriteOnce()..refused = true;
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    await outboxService.enqueueSignedAction(
      const PublicActionDraftPayload(
        actionType: 'like',
        entityType: 'post',
        entityId: 'accepted-post',
      ),
    );
    store.refused = false;
    outboxService.bindHttpClient(MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final actions = body['actions'] as List<dynamic>;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'results': actions.map((raw) {
            final action = raw as Map<String, dynamic>;
            return <String, String>{
              'clientActionId': action['clientActionId'] as String,
              'status': 'applied',
            };
          }).toList(growable: false),
        }),
        200,
      );
    }));

    final result = await outboxService.flush();
    expect(store.refused, isTrue);
    expect(store.removalAttempts, 2);
    expect(result.sentCount, 1);
    expect(result.removedCount, 1);
    expect(result.remainingCount, 0);
    expect(outboxService.queuedActionCount, 0);

    SharedPreferences.resetStatic();
    final prefs = await SharedPreferences.getInstance();
    const walletKey =
        'public_action_outbox_v1_WalletTest111111111111111111111111111111';
    expect(prefs.getStringList(walletKey), isNull);
  });

  test('targeted follow queue lookup only matches queued profile actions',
      () async {
    const actorWallet = 'fake_actor_wallet';
    outboxService.bindSigner(
      walletService: _FakeWalletService(actorWallet),
      walletAddressResolver: () => actorWallet,
    );
    final prefs = await SharedPreferences.getInstance();
    final entries = <PublicQueuedActionRecord>[
      PublicQueuedActionRecord(
        clientActionId: 'fake-follow',
        walletAddress: actorWallet,
        actionType: 'follow',
        entityType: 'profile',
        entityId: 'target-profile',
        createdAt: '2026-12-20T10:00:00.000Z',
        payload: const <String, dynamic>{},
        signature: 'fake-signature',
        publicKey: actorWallet,
      ),
      PublicQueuedActionRecord(
        clientActionId: 'fake-like',
        walletAddress: actorWallet,
        actionType: 'like',
        entityType: 'artwork',
        entityId: 'artwork-1',
        createdAt: '2026-12-20T10:00:01.000Z',
        payload: const <String, dynamic>{},
        signature: 'fake-signature',
        publicKey: actorWallet,
      ),
    ];
    await prefs.setStringList(
      'public_action_outbox_v1_$actorWallet',
      entries.map((entry) => jsonEncode(entry.toJson())).toList(),
    );

    expect(
        await outboxService.hasQueuedFollowForTarget('target-profile'), isTrue);
    expect(await outboxService.hasQueuedFollowForTarget('target-profile-2'),
        isFalse);
    expect(await outboxService.hasQueuedFollowForTarget('artwork-1'), isFalse);
  });

  test(
      'flush removes applied-like statuses, keeps retryable errors, and does not resend retryables in the same call',
      () async {
    const walletAddress = 'WalletTest111111111111111111111111111111';
    final queuedActions = <PublicQueuedActionRecord>[
      for (var index = 1; index <= 4; index += 1)
        PublicQueuedActionRecord(
          clientActionId: 'action-$index',
          walletAddress: walletAddress,
          actionType: 'like',
          entityType: 'artwork',
          entityId: 'art-$index',
          createdAt: '2026-01-01T00:00:0$index.000Z',
          payload: const <String, dynamic>{},
          signature: 'signature-$index',
          publicKey: walletAddress,
        ),
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'public_action_outbox_v1_$walletAddress',
      queuedActions.map((entry) => jsonEncode(entry.toJson())).toList(),
    );

    final requestHosts = <String>[];
    final requestPaths = <String>[];
    outboxService.bindHttpClient(
      MockClient((request) async {
        requestHosts.add(request.url.host);
        requestPaths.add(request.url.path);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final actions = body['actions'] as List<dynamic>;
        final results = actions.map((rawAction) {
          final action = rawAction as Map<String, dynamic>;
          final entityId = action['entityId'];
          final status = switch (entityId) {
            'art-1' => 'applied',
            'art-2' => 'duplicate',
            'art-3' => 'rejected',
            _ => 'retryable_error',
          };
          return <String, dynamic>{
            'clientActionId': action['clientActionId'],
            'status': status,
          };
        }).toList(growable: false);
        return http.Response(
            jsonEncode(<String, dynamic>{'results': results}), 200);
      }),
    );

    final result = await outboxService.flush();
    final key = prefs.getKeys().singleWhere(
          (entry) => entry.startsWith('public_action_outbox_v1_'),
        );
    final stored = prefs.getStringList(key);
    final remaining = jsonDecode(stored!.single) as Map<String, dynamic>;
    final flushedActionIds = result.results
        .map((entry) => (entry['clientActionId'] ?? '').toString())
        .toList(growable: false);

    expect(result.sentCount, 4);
    expect(result.removedCount, 3);
    expect(result.remainingCount, 1);
    expect(flushedActionIds.length, 4);
    expect(flushedActionIds.toSet().length, flushedActionIds.length);
    expect(outboxService.queuedActionCount, 1);
    expect(remaining['entityId'], 'art-4');
    expect(requestHosts, <String>[Uri.parse(AppConfig.baseApiUrl).host]);
    expect(requestPaths, <String>['/api/public-sync/actions']);
  });

  test(
      'a 200 replay answer without results keeps the queue and counts as a failure',
      () async {
    var requestCount = 0;
    outboxService.bindHttpClient(
      MockClient((request) async {
        requestCount += 1;
        return http.Response(jsonEncode(<String, dynamic>{}), 200);
      }),
    );
    await outboxService.enqueueSignedAction(
      const PublicActionDraftPayload(
        actionType: 'like',
        entityType: 'artwork',
        entityId: 'art-malformed',
      ),
    );
    final failuresBefore = fallbackService.consecutiveBackendFailures;

    final result = await outboxService.flush();

    expect(result.removedCount, 0);
    expect(result.remainingCount, 1);
    expect(outboxService.queuedActionCount, 1);
    expect(requestCount, 1);
    expect(fallbackService.consecutiveBackendFailures, failuresBefore + 1);
  });

  test('recovery from IPFS fallback triggers an automatic flush', () async {
    for (var index = 0;
        index < AppConfig.backendOutageFailureThreshold;
        index += 1) {
      fallbackService.recordBackendFailure();
    }
    expect(fallbackService.mode, AppRuntimeMode.ipfsFallback);

    await outboxService.enqueueSignedAction(
      const PublicActionDraftPayload(
        actionType: 'follow',
        entityType: 'profile',
        entityId: 'WalletTarget11111111111111111111111111111',
      ),
    );

    outboxService.bindHttpClient(
      MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final actions = body['actions'] as List<dynamic>;
        final results = actions.map((rawAction) {
          final action = rawAction as Map<String, dynamic>;
          return <String, dynamic>{
            'clientActionId': action['clientActionId'],
            'status': 'applied',
          };
        }).toList(growable: false);
        return http.Response(
            jsonEncode(<String, dynamic>{'results': results}), 200);
      }),
    );

    fallbackService.recordBackendSuccess();
    expect(outboxService.queuedActionCount, 1);

    fallbackService.recordBackendSuccess();
    await _waitUntil(() => outboxService.queuedActionCount == 0);

    expect(fallbackService.mode, AppRuntimeMode.live);
    expect(outboxService.queuedActionCount, 0);
  });

  test('initialize flushes queued actions when runtime mode is already live',
      () async {
    await outboxService.enqueueSignedAction(
      const PublicActionDraftPayload(
        actionType: 'bookmark',
        entityType: 'post',
        entityId: 'post-1',
      ),
    );

    await outboxService.resetForTesting();
    outboxService.bindHttpClient(
      MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final actions = body['actions'] as List<dynamic>;
        final results = actions.map((rawAction) {
          final action = rawAction as Map<String, dynamic>;
          return <String, dynamic>{
            'clientActionId': action['clientActionId'],
            'status': 'applied',
          };
        }).toList(growable: false);
        return http.Response(
          jsonEncode(<String, dynamic>{'results': results}),
          200,
        );
      }),
    );

    await outboxService.initialize();
    await _waitUntil(() => outboxService.queuedActionCount == 0);

    expect(outboxService.queuedActionCount, 0);
  });
}
