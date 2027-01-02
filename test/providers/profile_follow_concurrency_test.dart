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
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/follow_queue_signer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const wallet = 'profile_follow_concurrency_target';
  const actorWallet = 'fake_profile_follow_concurrency_actor';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting(
      'synthetic-profile-follow-concurrency-session',
    );
  });

  tearDown(() async {
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('late force load cannot apply account A follow state to account B',
      () async {
    AccountIdentity.setAccountKey('profile-follow-load-account-a');
    final followReadStarted = Completer<void>();
    final releaseFollowRead = Completer<void>();
    final accountBFollowReadStarted = Completer<void>();
    var followReads = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path.contains('/api/community/follow/') &&
          request.url.path.endsWith('/status')) {
        followReads += 1;
        if (followReads == 1) {
          followReadStarted.complete();
          await releaseFollowRead.future;
          return _jsonResponse(<String, Object?>{
            'success': true,
            'isFollowing': true,
          });
        }
        if (!accountBFollowReadStarted.isCompleted) {
          accountBFollowReadStarted.complete();
        }
        return _jsonResponse(<String, Object?>{
          'success': true,
          'isFollowing': false,
        });
      }
      return _profilePackageResponse(
        request,
        wallet: wallet,
        isFollowing: false,
      );
    }));

    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(_critical(wallet: wallet));

    final load = controller.load(forceRefresh: true, includeExtended: false);
    await followReadStarted.future.timeout(const Duration(seconds: 2));
    AccountIdentity.setAccountKey('profile-follow-load-account-b');
    AccountIdentity.notifyListenersChanged();
    await accountBFollowReadStarted.future.timeout(const Duration(seconds: 2));
    releaseFollowRead.complete();
    await load;

    expect(controller.user, isNotNull);
    expect(
      controller.user?.isFollowing,
      isFalse,
      reason: 'account A follow state must not be applied after switching to B',
    );

    controller.dispose();
  });

  test('drained queued follow increments followers once and persists the patch',
      () async {
    BackendApiService().setHttpClient(MockClient((request) async {
      return _profilePackageResponse(
        request,
        wallet: wallet,
        isFollowing: false,
      );
    }));
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async => UserFollowMutationResult(
        isFollowing: !shouldFollow,
        targetWallet: target.id,
        pending: true,
        requestedIsFollowing: shouldFollow,
      ),
      followStateResolver: (_) async => true,
    );
    await controller.load(forceRefresh: true, includeExtended: false);
    expect(controller.user?.followersCount, 12);

    await _queueFollow(actorWallet: actorWallet, targetId: wallet);
    final reconciled = Completer<void>();
    controller.addListener(() {
      if (!controller.isFollowPending &&
          controller.user?.isFollowing == true &&
          !reconciled.isCompleted) {
        reconciled.complete();
      }
    });

    final mutation = await controller.toggleFollow();
    expect(mutation?.pending, isTrue);
    expect(controller.user?.isFollowing, isFalse);

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('public_action_outbox_v1_$actorWallet');
    PublicActionOutboxService().notifyListeners();
    await reconciled.future.timeout(const Duration(seconds: 2));

    expect(controller.user?.isFollowing, isTrue);
    expect(controller.user?.followersCount, 13);
    expect(
      ProfilePackageService.getCachedCriticalPackage(wallet)
          ?.user
          .followersCount,
      13,
      reason:
          'the reconciled follower count must be persisted in profile cache',
    );

    await controller.refreshFollowStateFromServer();
    expect(controller.user?.followersCount, 13);
    expect(
      ProfilePackageService.getCachedCriticalPackage(wallet)
          ?.user
          .followersCount,
      13,
      reason: 're-reading the same confirmed state must not count twice',
    );

    controller.dispose();
  });

  test('concurrent same-target follows submit only one mutation', () async {
    final mutationStarted = Completer<void>();
    final releaseMutation = Completer<UserFollowMutationResult>();
    var mutationCalls = 0;
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) {
        mutationCalls += 1;
        if (!mutationStarted.isCompleted) mutationStarted.complete();
        return releaseMutation.future;
      },
    );
    controller.applyCritical(_critical(wallet: wallet));

    final first = controller.toggleFollow();
    await mutationStarted.future.timeout(const Duration(seconds: 2));
    final second = controller.toggleFollow();
    final callsBeforeResolution = mutationCalls;
    releaseMutation.complete(
      UserFollowMutationResult(
        isFollowing: true,
        targetWallet: wallet,
        followersCount: 2,
        followingCount: 3,
        hasCanonicalPayload: true,
      ),
    );
    final results = await Future.wait(<Future<UserFollowMutationResult?>>[
      first,
      second,
    ]);

    expect(callsBeforeResolution, 1);
    expect(results, everyElement(isNotNull));
    expect(controller.user?.isFollowing, isTrue);

    controller.dispose();
  });
}

ProfileCriticalPackage _critical({required String wallet}) {
  final user = User(
    id: wallet,
    name: 'Concurrency Fixture',
    username: 'concurrency.fixture',
    bio: '',
    followersCount: 12,
    followingCount: 5,
    postsCount: 4,
    isFollowing: false,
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

Future<void> _queueFollow({
  required String actorWallet,
  required String targetId,
}) async {
  bindFollowQueueSigner(actorWallet);
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList('public_action_outbox_v1_$actorWallet', <String>[
    jsonEncode(<String, Object?>{
      'clientActionId': 'fake-follow-concurrency-action',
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

Future<http.Response> _profilePackageResponse(
  http.Request request, {
  required String wallet,
  required bool isFollowing,
}) async {
  final path = request.url.path;
  if (path.contains('/api/profiles/')) {
    return _jsonResponse(<String, Object?>{
      'data': <String, Object?>{
        'walletAddress': wallet,
        'username': 'concurrency.fixture',
        'displayName': 'Concurrency Fixture',
        'bio': 'Synthetic regression fixture.',
        'isArtist': false,
        'isInstitution': false,
        'createdAt': '2026-05-25T00:00:00.000Z',
      },
    });
  }
  if (path.contains('/api/community/follow/') && path.endsWith('/status')) {
    return _jsonResponse(<String, Object?>{
      'success': true,
      'isFollowing': isFollowing,
    });
  }
  if (path.contains('/api/achievements/users/')) {
    return _jsonResponse(<String, Object?>{
      'success': true,
      'definitions': <Object?>[],
      'progress': <Object?>[],
      'unlocked': <Object?>[],
      'totalKub8Earned': 0,
    });
  }
  if (path.contains('/api/stats/user/')) {
    return _jsonResponse(<String, Object?>{
      'data': <String, Object?>{
        'entityType': 'user',
        'entityId': wallet,
        'scope': 'public',
        'metrics': <String>['posts', 'followers', 'following'],
        'counters': <String, int>{
          'posts': 4,
          'followers': 12,
          'following': 5,
        },
      },
    });
  }
  if (path.contains('/api/community/posts')) {
    return _jsonResponse(<String, Object?>{'data': <Object?>[]});
  }
  return http.Response('Not found', 404);
}

http.Response _jsonResponse(Map<String, Object?> payload) => http.Response(
      jsonEncode(payload),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
