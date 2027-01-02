import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/follow_queue_signer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const wallet = 'profile_follow_pending_boundaries_target';
  const actorWallet = 'fake_profile_follow_pending_boundaries_actor';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting(
      'synthetic-profile-follow-pending-boundaries-session',
    );
  });

  tearDown(() async {
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('late initial critical package cannot restore viewer A follow state',
      () async {
    AccountIdentity.setAccountKey('profile-pending-boundaries-viewer-a');
    final initialCritical =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialCriticalPackageFuture: initialCritical.future,
    );

    final load = controller.load(includeExtended: false);
    AccountIdentity.setAccountKey('profile-pending-boundaries-viewer-b');
    AccountIdentity.notifyListenersChanged();

    // The page asks once more for the viewer who is here now.
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/profiles/$wallet') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'id': wallet,
              'walletAddress': wallet,
              'username': 'pending.boundaries.fixture',
              'displayName': 'Asked again for viewer B',
              'isFollowing': false,
              'stats': <String, dynamic>{
                'followersCount': 12,
                'followingCount': 5,
                'postsCount': 4,
              },
            },
          }),
          200,
        );
      }
      return http.Response(jsonEncode(<String, dynamic>{'success': true}), 200);
    }));
    initialCritical.complete(
      PublicEntityFound<ProfileCriticalPackage>(
        _critical(wallet: wallet, isFollowing: true),
      ),
    );
    await load;

    expect(controller.user?.name, 'Asked again for viewer B');

    expect(
      controller.user?.isFollowing,
      isFalse,
      reason: 'the delayed package carried viewer A follow state into viewer B',
    );

    controller.dispose();
  });

  test('outbox changes during a pending mutation reconcile only after drain',
      () async {
    final mutationStarted = Completer<void>();
    final releaseMutation = Completer<UserFollowMutationResult>();
    var statusReads = 0;
    final reconciled = Completer<void>();
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) {
        if (!mutationStarted.isCompleted) mutationStarted.complete();
        return releaseMutation.future;
      },
      followStateResolver: (_) async {
        statusReads += 1;
        return true;
      },
    );
    controller.applyCritical(_critical(wallet: wallet));
    controller.addListener(() {
      if (!controller.isFollowPending &&
          controller.user?.isFollowing == true &&
          !reconciled.isCompleted) {
        reconciled.complete();
      }
    });

    final mutation = controller.toggleFollow();
    await mutationStarted.future.timeout(const Duration(seconds: 2));
    await _queueFollow(actorWallet: actorWallet, targetId: wallet);
    PublicActionOutboxService().notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('public_action_outbox_v1_$actorWallet');
    PublicActionOutboxService().notifyListeners();

    expect(statusReads, 0,
        reason: 'the mutation has not yet reported a pending result');
    releaseMutation.complete(_pendingFollow(wallet));
    final result = await mutation;
    expect(result?.pending, isTrue);
    await reconciled.future.timeout(const Duration(seconds: 2));

    expect(statusReads, 1,
        reason: 'the recorded drain should cause one authoritative read');
    expect(controller.isFollowPending, isFalse);
    expect(controller.user?.isFollowing, isTrue);

    controller.dispose();

    final queuedMutationStarted = Completer<void>();
    final releaseQueuedMutation = Completer<UserFollowMutationResult>();
    var queuedStatusReads = 0;
    final queuedController = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) {
        if (!queuedMutationStarted.isCompleted) {
          queuedMutationStarted.complete();
        }
        return releaseQueuedMutation.future;
      },
      followStateResolver: (_) async {
        queuedStatusReads += 1;
        return true;
      },
    );
    queuedController.applyCritical(_critical(wallet: wallet));

    final queuedMutation = queuedController.toggleFollow();
    await queuedMutationStarted.future.timeout(const Duration(seconds: 2));
    await _queueFollow(actorWallet: actorWallet, targetId: wallet);
    PublicActionOutboxService().notifyListeners();
    releaseQueuedMutation.complete(_pendingFollow(wallet));
    await queuedMutation;
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(queuedStatusReads, 0,
        reason: 'an enqueue without a drain cannot prove the action completed');
    expect(queuedController.isFollowPending, isTrue);
    queuedController.dispose();
  });

  test('pending follow does not add to a counter already refreshed by stats',
      () async {
    await _queueFollow(actorWallet: actorWallet, targetId: wallet);
    final statusReadStarted = Completer<void>();
    final releaseStatusRead = Completer<bool?>();
    final pendingWasCleared = Completer<void>();
    var statusReads = 0;
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async => _pendingFollow(target.id),
      followStateResolver: (_) {
        statusReads += 1;
        if (!statusReadStarted.isCompleted) statusReadStarted.complete();
        return releaseStatusRead.future;
      },
    );
    controller.applyCritical(_critical(wallet: wallet));
    controller.addListener(() {
      if (!controller.isFollowPending && !pendingWasCleared.isCompleted) {
        pendingWasCleared.complete();
      }
    });

    final mutation = await controller.toggleFollow();
    expect(mutation?.pending, isTrue);
    controller.patchStats(<String, int>{'followers': 13});

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('public_action_outbox_v1_$actorWallet');
    PublicActionOutboxService().notifyListeners();
    await statusReadStarted.future.timeout(const Duration(seconds: 2));
    releaseStatusRead.complete(true);
    await pendingWasCleared.future.timeout(const Duration(seconds: 2));

    expect(statusReads, 1);
    expect(controller.user?.isFollowing, isTrue);
    expect(
      controller.user?.followersCount,
      13,
      reason: 'the refreshed counter already includes the completed follow',
    );

    controller.dispose();
  });

  ProfilePackageController reopened(FollowStateReads reads) =>
      ProfilePackageController(
        walletAddress: wallet,
        initialCriticalPackageFuture: Future.value(
          PublicEntityFound<ProfileCriticalPackage>(_critical(wallet: wallet)),
        ),
        followMutation: (target, _) async =>
            throw StateError('a waiting follow must not be sent twice'),
        followStateResolver: (_) async {
          reads.count += 1;
          return true;
        },
      );

  test('a profile opened again shows the follow that still waits', () async {
    await _queueFollow(actorWallet: actorWallet, targetId: wallet);
    final reads = FollowStateReads();
    final controller = reopened(reads);
    await controller.load(includeExtended: false);
    await pumpEventQueue();

    expect(controller.isFollowPending, isTrue);
    expect((await controller.toggleFollow())?.pending, isTrue);
    expect(reads.count, 0);

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('public_action_outbox_v1_$actorWallet');
    PublicActionOutboxService().notifyListeners();
    await pumpEventQueue();

    expect(reads.count, 1);
    expect(controller.isFollowPending, isFalse);
    expect(controller.user?.isFollowing, isTrue);
    controller.dispose();
  });

  test('a profile opened again without a waiting follow stays open', () async {
    await _queueFollow(actorWallet: actorWallet, targetId: 'someone-else');
    final controller = reopened(FollowStateReads());
    await controller.load(includeExtended: false);
    await pumpEventQueue();

    expect(controller.isFollowPending, isFalse);
    controller.dispose();
  });

  test('a waiting follow is not shown to an account that arrives meanwhile',
      () async {
    AccountIdentity.setAccountKey('reopen-viewer-a');
    await _queueFollow(actorWallet: actorWallet, targetId: wallet);
    final controller = reopened(FollowStateReads());
    await controller.load(includeExtended: false);
    AccountIdentity.setAccountKey('reopen-viewer-b');
    bindFollowQueueSigner('fake_next_account_signer');
    await pumpEventQueue();

    expect(controller.isFollowPending, isFalse);
    controller.dispose();
  });

  // The queue is read asynchronously. Whatever moment the account changes in,
  // the answer of the previous account must not look like a drained follow of
  // the next one, whose own pending follow is then settled by any unrelated
  // change of the queue.
  for (final phase in <String>['press', 'refresh']) {
    test('a queue read during $phase does not reach the next account',
        () async {
      for (var turns = 0; turns < 40; turns += 1) {
        AccountIdentity.setAccountKey('queue-read-viewer-a-$turns');
        // Each account has its own follow waiting in its own queue.
        await _queueFollow(
          actorWallet: 'fake_next_account_signer',
          targetId: wallet,
        );
        await _queueFollow(actorWallet: actorWallet, targetId: wallet);
        var statusReads = 0;
        final controller = ProfilePackageController(
          walletAddress: wallet,
          followMutation: (target, _) async => _pendingFollow(target.id),
          followStateResolver: (_) async {
            statusReads += 1;
            return true;
          },
        )..applyCritical(_critical(wallet: wallet));

        final press = controller.toggleFollow();
        if (phase == 'refresh') {
          await press;
          unawaited(controller.reconcileFollowState());
        } else {
          unawaited(press);
        }
        final next = Completer<UserFollowMutationResult?>();
        void after(int remaining) {
          if (remaining > 0) {
            scheduleMicrotask(() => after(remaining - 1));
            return;
          }
          AccountIdentity.setAccountKey('queue-read-viewer-b-$turns');
          bindFollowQueueSigner('fake_next_account_signer');
          next.complete(controller.toggleFollow());
        }

        after(turns);
        await pumpEventQueue();
        expect((await next.future)?.pending, isTrue);

        PublicActionOutboxService().notifyListeners();
        await pumpEventQueue();

        expect(statusReads, 0, reason: 'account changed after $turns turns');
        expect(controller.isFollowPending, isTrue);
        controller.dispose();
      }
    });
  }
}

class FollowStateReads {
  int count = 0;
}

UserFollowMutationResult _pendingFollow(String targetId) =>
    UserFollowMutationResult(
      isFollowing: false,
      targetWallet: targetId,
      pending: true,
      requestedIsFollowing: true,
    );

Future<void> _queueFollow({
  required String actorWallet,
  required String targetId,
}) async {
  bindFollowQueueSigner(actorWallet);
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList('public_action_outbox_v1_$actorWallet', <String>[
    jsonEncode(<String, Object?>{
      'clientActionId': 'fake-follow-pending-boundaries-action',
      'walletAddress': actorWallet,
      'actionType': 'follow',
      'entityType': 'profile',
      'entityId': targetId,
      'createdAt': '2026-12-20T10:00:00.000Z',
      'payload': <String, Object?>{},
      'signature': 'fake-signature',
      'publicKey': actorWallet,
    }),
  ]);
}

ProfileCriticalPackage _critical({
  required String wallet,
  bool isFollowing = false,
}) {
  final user = User(
    id: wallet,
    name: 'Pending Boundaries Fixture',
    username: 'pending.boundaries.fixture',
    bio: '',
    followersCount: 12,
    followingCount: 5,
    postsCount: 4,
    isFollowing: isFollowing,
    isVerified: false,
    joinedDate: 'Joined 5/2026',
  );
  return ProfileCriticalPackage(
    user: user,
    achievementProgress: const [],
    achievementDefinitions: const [],
    publicStats: const <String, int>{
      'posts': 4,
      'followers': 12,
      'following': 5,
    },
    fetchedAt: DateTime.now(),
    isComplete: true,
  );
}
