import 'dart:convert';

import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/follow_queue_signer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
  const id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  const key = 'public_action_outbox_v1_$wallet';
  late final outbox = PublicActionOutboxService();
  late final api = BackendApiService();
  late SharedPreferences prefs;

  void signIn(String owner, [String? signer]) {
    api.setAuthTokenForTesting(
      AccountSessionFixture.jwt(accountId: owner, wallet: signer),
    );
  }

  Future<void> enqueue(String target) async {
    await prefs.setStringList(key, [
      jsonEncode({
        'clientActionId': 'test-follow',
        'walletAddress': wallet,
        'actionType': 'follow',
        'entityType': 'profile',
        'entityId': target,
        'createdAt': '2026-12-20T10:00:00.000Z',
        'payload': <String, Object?>{},
        'signature': 'test',
        'publicKey': wallet,
      }),
    ]);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    await outbox.resetForTesting();
    bindFollowQueueSigner(wallet);
    signIn('viewer-a', wallet);
    addTearDown(() => api.setAuthTokenForTesting(null));
  });

  List<bool> watch() {
    final changes = <bool>[];
    final stop = ProfilePackageController.watchAccountFollowQueue(
      accountUserId: id,
      scope: AccountCacheScope.capture(),
      onChange: changes.add,
    );
    addTearDown(stop);
    return changes;
  }

  test('restores a queued follow and observes its removal exactly once',
      () async {
    await enqueue(id);
    final changes = watch();
    await pumpEventQueue();
    expect(changes, [true]);
    await prefs.remove(key);
    outbox.notifyListeners();
    outbox.notifyListeners();
    await pumpEventQueue();
    expect(changes, [true, false]);
  });

  test('does not borrow a previous signer for a walletless viewer', () async {
    await enqueue(id);
    signIn('viewer-b');
    final changes = watch();
    await pumpEventQueue();
    expect(changes, isEmpty);
  });

  test('ignores a different follow target and a late previous viewer read',
      () async {
    await enqueue('different-target');
    final wrongTarget = watch();
    await pumpEventQueue();
    expect(wrongTarget, [false]);
    await enqueue(id);
    final previous = watch();
    signIn('viewer-b');
    await pumpEventQueue();
    expect(previous, isEmpty);
  });

  test('losing the local signer does not remove a pending action', () async {
    await enqueue(id);
    final changes = watch();
    await pumpEventQueue();
    expect(changes, [true]);
    await outbox.resetForTesting();
    await pumpEventQueue();
    expect(outbox.canQueueSignedActions, isFalse);
    expect(changes, [true]);
    expect(prefs.getStringList(key), hasLength(1));
    await prefs.remove(key);
    outbox.notifyListeners();
    await pumpEventQueue();
    expect(changes, [true, false]);
  });

  test('a walletless viewer does not see the queue of a retained signer',
      () async {
    await enqueue(id);
    expect(await ProfilePackageController.hasQueuedFollow(id), isTrue);
    signIn('viewer-b');
    expect(outbox.canQueueSignedActions, isTrue);
    expect(await ProfilePackageController.hasQueuedFollow(id), isFalse);
  });

  test('a viewer with another wallet does not see the retained signer queue',
      () async {
    await enqueue(id);
    signIn('viewer-b', '9xQeWvG816bUx9EPjHmaT23yvVM2ZWbrrpZb9PusVFin');
    expect(await ProfilePackageController.hasQueuedFollow(id), isFalse);
  });

  test('a locked signer is no proof that the queued follow was sent', () async {
    await enqueue(id);
    await outbox.resetForTesting();
    expect(outbox.canQueueSignedActions, isFalse);
    expect(await ProfilePackageController.hasQueuedFollow(id), isTrue);
    await prefs.remove(key);
    expect(await ProfilePackageController.hasQueuedFollow(id), isFalse);
  });

  test('a pending profile follow survives a locked signer until it is sent',
      () async {
    var statusReads = 0;
    final controller = ProfilePackageController(
      walletAddress: id,
      followMutation: (target, shouldFollow) async => UserFollowMutationResult(
        isFollowing: false,
        targetWallet: target.id,
        pending: true,
        requestedIsFollowing: true,
      ),
      followStateResolver: (_) async {
        statusReads += 1;
        return true;
      },
    );
    addTearDown(controller.dispose);
    controller.applyCritical(_critical(id));
    await enqueue(id);
    await controller.toggleFollow();
    expect(controller.isFollowPending, isTrue);

    await outbox.resetForTesting();
    outbox.notifyListeners();
    await pumpEventQueue();
    expect(statusReads, 0, reason: 'the signed action is still stored');
    expect(controller.isFollowPending, isTrue);

    await prefs.remove(key);
    outbox.notifyListeners();
    await pumpEventQueue();
    expect(statusReads, 1);
    expect(controller.isFollowPending, isFalse);
  });

  test('unsubscribing cancels the initial read', () async {
    await enqueue(id);
    final changes = <bool>[];
    final stop = ProfilePackageController.watchAccountFollowQueue(
      accountUserId: id,
      scope: AccountCacheScope.capture(),
      onChange: changes.add,
    );
    stop();
    await pumpEventQueue();
    expect(changes, isEmpty);
  });
}

ProfileCriticalPackage _critical(String id) => ProfileCriticalPackage(
      user: User(
        id: id,
        name: 'Queued Follow Fixture',
        username: 'queued.follow.fixture',
        bio: '',
        followersCount: 12,
        followingCount: 5,
        postsCount: 4,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined 5/2026',
      ),
      achievementProgress: const [],
      achievementDefinitions: const [],
      publicStats: const <String, int>{'followers': 12},
      fetchedAt: DateTime.now(),
      isComplete: true,
    );
