import 'dart:convert';

import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const actorA = 'fake_follow_actor_a';
  const actorB = 'fake_follow_actor_b';
  const targetAccountId = 'fake_follow_target_account_id';

  late PublicActionOutboxService outboxService;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    outboxService = PublicActionOutboxService();
    await outboxService.resetForTesting();
    outboxService.bindSigner(
      walletService: _FakeWalletService(actorA),
      walletAddressResolver: () => actorA,
    );
  });

  tearDown(() async {
    await outboxService.resetForTesting();
  });

  test('ignores actor B follow queued for the same account-ID target',
      () async {
    await _storeQueue(actorB, <PublicQueuedActionRecord>[
      _followRecord(
        clientActionId: 'fake-follow-actor-b-only',
        ownerWallet: actorB,
        targetId: targetAccountId,
      ),
    ]);

    expect(
      await outboxService.hasQueuedFollowForTarget(targetAccountId),
      isFalse,
    );
  });

  test('reports actor A follow only until A queue is drained', () async {
    await _storeQueue(actorA, <PublicQueuedActionRecord>[
      _followRecord(
        clientActionId: 'fake-follow-actor-a',
        ownerWallet: actorA,
        targetId: targetAccountId,
      ),
    ]);
    await _storeQueue(actorB, <PublicQueuedActionRecord>[
      _followRecord(
        clientActionId: 'fake-follow-actor-b-after-a-drains',
        ownerWallet: actorB,
        targetId: targetAccountId,
      ),
    ]);

    expect(
      await outboxService.hasQueuedFollowForTarget(targetAccountId),
      isTrue,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('public_action_outbox_v1_$actorA');

    expect(
      prefs.getStringList('public_action_outbox_v1_$actorB'),
      hasLength(1),
    );
    expect(
      await outboxService.hasQueuedFollowForTarget(targetAccountId),
      isFalse,
    );
  });

  test('rejects malformed entries and actor B records stored in actor A key',
      () async {
    await _storeQueue(actorA, <PublicQueuedActionRecord>[
      _followRecord(
        clientActionId: 'fake-follow-owner-mismatch',
        ownerWallet: actorB,
        targetId: targetAccountId,
      ),
    ], extraEntries: const <String>[
      '{malformed synthetic json'
    ]);

    expect(
      await outboxService.hasQueuedFollowForTarget(targetAccountId),
      isFalse,
    );
  });
}

PublicQueuedActionRecord _followRecord({
  required String clientActionId,
  required String ownerWallet,
  required String targetId,
}) {
  return PublicQueuedActionRecord(
    clientActionId: clientActionId,
    walletAddress: ownerWallet,
    actionType: 'follow',
    entityType: 'profile',
    entityId: targetId,
    createdAt: '2026-12-20T10:00:00.000Z',
    payload: const <String, dynamic>{},
    signature: 'fake-signature-$clientActionId',
    publicKey: ownerWallet,
  );
}

Future<void> _storeQueue(
  String keyOwner,
  List<PublicQueuedActionRecord> records, {
  List<String> extraEntries = const <String>[],
}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(
    'public_action_outbox_v1_$keyOwner',
    <String>[
      ...records.map((record) => jsonEncode(record.toJson())),
      ...extraEntries,
    ],
  );
}
