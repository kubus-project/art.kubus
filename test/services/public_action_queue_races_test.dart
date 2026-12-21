import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _walletAddress = 'SyntheticWallet111111111111111111111111111';
const _queueKey = 'public_action_outbox_v1_$_walletAddress';

class _FakeWalletService extends SolanaWalletService {
  _FakeWalletService(this.walletAddress);

  final String walletAddress;

  @override
  bool get hasActiveKeyPair => true;

  @override
  String? get activePublicKey => walletAddress;

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    return base64Encode(utf8.encode('synthetic-signature:$messageBase64'));
  }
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
      walletService: _FakeWalletService(_walletAddress),
      walletAddressResolver: () => _walletAddress,
    );
    await outboxService.initialize();
  });

  tearDown(() async {
    await outboxService.resetForTesting();
    await fallbackService.resetForTesting();
  });

  test('keeps a same-wallet enqueue made while an applied replay is pending',
      () async {
    const firstActionId = 'synthetic-queued-profile-action';
    final firstAction = _queuedFollow(
      clientActionId: firstActionId,
      entityId: 'synthetic-profile-first',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _queueKey,
      <String>[jsonEncode(firstAction.toJson())],
    );

    final requestStarted = Completer<void>();
    final releaseResponse = Completer<void>();
    final replayedActionIds = <String>[];
    outboxService.bindHttpClient(
      MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final actions = body['actions'] as List<dynamic>;
        final requestActionIds = actions
            .map((rawAction) =>
                (rawAction as Map<String, dynamic>)['clientActionId']
                    .toString())
            .toList(growable: false);
        replayedActionIds.addAll(requestActionIds);
        if (!requestStarted.isCompleted) {
          requestStarted.complete();
          await releaseResponse.future;
        }
        final results = requestActionIds.map((clientActionId) {
          return <String, dynamic>{
            'clientActionId': clientActionId,
            'status': clientActionId == firstActionId
                ? 'applied'
                : 'retryable_error',
          };
        }).toList(growable: false);
        return http.Response(
          jsonEncode(<String, dynamic>{'results': results}),
          200,
        );
      }),
    );

    final flush = outboxService.flush();
    await requestStarted.future;
    final secondAction = await outboxService.enqueueSignedAction(
      const PublicActionDraftPayload(
        actionType: 'follow',
        entityType: 'profile',
        entityId: 'synthetic-profile-second',
      ),
    );
    releaseResponse.complete();
    final flushResult = await flush;

    final persisted = prefs.getStringList(_queueKey) ?? const <String>[];
    final persistedRecords = persisted
        .map((entry) => PublicQueuedActionRecord.fromJson(
              Map<String, dynamic>.from(jsonDecode(entry) as Map),
            ))
        .toList(growable: false);

    expect(replayedActionIds, contains(firstActionId));
    expect(persistedRecords.map((record) => record.clientActionId),
        <String>[secondAction.clientActionId]);
    expect(persistedRecords.single.entityId, 'synthetic-profile-second');
    expect(flushResult.remainingCount, 1);
    expect(outboxService.queuedActionCount, 1);
  });

  test('simultaneous same-signer enqueues both remain in the stored queue',
      () async {
    final enqueued = await Future.wait(<Future<PublicQueuedActionRecord>>[
      outboxService.enqueueSignedAction(
        const PublicActionDraftPayload(
          actionType: 'follow',
          entityType: 'profile',
          entityId: 'synthetic-profile-concurrent-a',
        ),
      ),
      outboxService.enqueueSignedAction(
        const PublicActionDraftPayload(
          actionType: 'follow',
          entityType: 'profile',
          entityId: 'synthetic-profile-concurrent-b',
        ),
      ),
    ]);

    final prefs = await SharedPreferences.getInstance();
    final persisted = prefs.getStringList(_queueKey) ?? const <String>[];
    final persistedRecords = persisted
        .map((entry) => PublicQueuedActionRecord.fromJson(
              Map<String, dynamic>.from(jsonDecode(entry) as Map),
            ))
        .toList(growable: false);

    expect(persistedRecords, hasLength(2));
    expect(
      persistedRecords.map((record) => record.clientActionId).toSet(),
      enqueued.map((record) => record.clientActionId).toSet(),
    );
    expect(
      persistedRecords.map((record) => record.entityId).toSet(),
      <String>{
        'synthetic-profile-concurrent-a',
        'synthetic-profile-concurrent-b',
      },
    );
    expect(outboxService.queuedActionCount, 2);
  });
}

PublicQueuedActionRecord _queuedFollow({
  required String clientActionId,
  required String entityId,
}) {
  return PublicQueuedActionRecord(
    clientActionId: clientActionId,
    walletAddress: _walletAddress,
    actionType: 'follow',
    entityType: 'profile',
    entityId: entityId,
    createdAt: '2026-12-20T10:00:00.000Z',
    payload: const <String, dynamic>{},
    signature: 'synthetic-signature-$clientActionId',
    publicKey: _walletAddress,
  );
}
