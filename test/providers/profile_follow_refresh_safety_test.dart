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

  const wallet = 'profile_follow_refresh_wallet';
  const actorWallet = 'fake_profile_follow_actor';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting('synthetic-profile-follow-session');
  });

  tearDown(() async {
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('refresh preserves authoritative follow state and counters in cache',
      () async {
    final followStatusReadCompleted = Completer<void>();
    final achievementReadStarted = Completer<void>();
    final releaseAchievementRead = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      return _profilePackageResponse(
        request,
        wallet: wallet,
        followStatusReadCompleted: followStatusReadCompleted,
        achievementReadStarted: achievementReadStarted,
        releaseAchievementRead: releaseAchievementRead,
      );
    }));

    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async =>
          UserFollowMutationResult(
        isFollowing: shouldFollow,
        targetWallet: target.id,
        followersCount: 42,
        followingCount: 9,
        hasCanonicalPayload: true,
      ),
    );
    controller.applyCritical(_critical(wallet: wallet));

    final refresh = controller.refresh();
    await achievementReadStarted.future.timeout(const Duration(seconds: 2));

    final mutation = await controller.toggleFollow();
    expect(mutation?.pending, isFalse);
    expect(controller.user?.isFollowing, isTrue);
    expect(controller.user?.followersCount, 42);
    expect(controller.user?.followingCount, 9);

    releaseAchievementRead.complete();
    await refresh;

    expect(controller.user?.isFollowing, isTrue);
    expect(controller.user?.followersCount, 42);
    expect(controller.user?.followingCount, 9);
    final cached = ProfilePackageService.getCachedCriticalPackage(wallet);
    expect(cached?.user.isFollowing, isTrue);
    expect(cached?.user.followersCount, 42);
    expect(cached?.user.followingCount, 9);

    controller.dispose();
  });

  test('background critical refresh preserves a newer authoritative follow',
      () async {
    final followStatusReadCompleted = Completer<void>();
    final achievementReadStarted = Completer<void>();
    final releaseAchievementRead = Completer<void>();
    final freshPackageApplied = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      return _profilePackageResponse(
        request,
        wallet: wallet,
        followStatusReadCompleted: followStatusReadCompleted,
        achievementReadStarted: achievementReadStarted,
        releaseAchievementRead: releaseAchievementRead,
      );
    }));

    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialCriticalPackage: _critical(wallet: wallet),
      followMutation: (target, shouldFollow) async =>
          UserFollowMutationResult(
        isFollowing: shouldFollow,
        targetWallet: target.id,
        followersCount: 42,
        followingCount: 9,
        hasCanonicalPayload: true,
      ),
    );
    controller.addListener(() {
      if (controller.package?.publicStats['followers'] == 12 &&
          !freshPackageApplied.isCompleted) {
        freshPackageApplied.complete();
      }
    });

    await controller.load(includeExtended: false);
    await achievementReadStarted.future.timeout(const Duration(seconds: 2));

    await controller.toggleFollow();
    releaseAchievementRead.complete();
    await freshPackageApplied.future.timeout(const Duration(seconds: 2));

    expect(controller.user?.isFollowing, isTrue);
    expect(controller.user?.followersCount, 42);
    expect(controller.user?.followingCount, 9);
    final cached = ProfilePackageService.getCachedCriticalPackage(wallet);
    expect(cached?.user.isFollowing, isTrue);
    expect(cached?.user.followersCount, 42);
    expect(cached?.user.followingCount, 9);

    controller.dispose();
  });

  test('refresh drops a late critical package after account switch', () async {
    AccountIdentity.setAccountKey('profile-package-account-a');
    final followStatusReadCompleted = Completer<void>();
    final achievementReadStarted = Completer<void>();
    final releaseAchievementRead = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      return _profilePackageResponse(
        request,
        wallet: wallet,
        followStatusReadCompleted: followStatusReadCompleted,
        achievementReadStarted: achievementReadStarted,
        releaseAchievementRead: releaseAchievementRead,
      );
    }));

    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(_critical(wallet: wallet));

    final refresh = controller.refresh();
    await achievementReadStarted.future.timeout(const Duration(seconds: 2));
    AccountIdentity.setAccountKey('profile-package-account-b');
    await AccountIdentity.notifyChanged();
    releaseAchievementRead.complete();
    await refresh;

    expect(controller.package?.publicStats['followers'], 1);
    expect(controller.user?.isFollowing, isFalse);

    controller.dispose();
  });

  test('refresh drops a late critical package for a replaced profile',
      () async {
    const replacementWallet = 'replacement_profile_wallet';
    final followStatusReadCompleted = Completer<void>();
    final achievementReadStarted = Completer<void>();
    final releaseAchievementRead = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      return _profilePackageResponse(
        request,
        wallet: wallet,
        followStatusReadCompleted: followStatusReadCompleted,
        achievementReadStarted: achievementReadStarted,
        releaseAchievementRead: releaseAchievementRead,
      );
    }));

    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(_critical(wallet: wallet));

    final refresh = controller.refresh();
    await achievementReadStarted.future.timeout(const Duration(seconds: 2));
    controller.applyCritical(_critical(wallet: replacementWallet));
    releaseAchievementRead.complete();
    await refresh;

    expect(controller.user?.id, replacementWallet);
    expect(controller.package?.publicStats['followers'], 1);

    controller.dispose();
  });

  test('queued follow survives refresh and retries an unknown read explicitly',
      () async {
    await _queueFollow(actorWallet: actorWallet, targetId: wallet);
    BackendApiService().setHttpClient(MockClient((request) async {
      return _profilePackageResponse(request, wallet: wallet);
    }));

    var mutationCalls = 0;
    var statusReads = 0;
    final firstStatusReadStarted = Completer<void>();
    final pendingWasCleared = Completer<void>();
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async {
        mutationCalls += 1;
        return UserFollowMutationResult(
          isFollowing: !shouldFollow,
          targetWallet: target.id,
          pending: true,
          requestedIsFollowing: shouldFollow,
        );
      },
      followStateResolver: (_) async {
        statusReads += 1;
        if (statusReads == 1) {
          if (!firstStatusReadStarted.isCompleted) {
            firstStatusReadStarted.complete();
          }
          return null;
        }
        return true;
      },
    );
    controller.applyCritical(_critical(wallet: wallet));
    controller.addListener(() {
      if (!controller.isFollowPending && !pendingWasCleared.isCompleted) {
        pendingWasCleared.complete();
      }
    });

    final first = await controller.toggleFollow();
    expect(first?.pending, isTrue);
    expect(controller.isFollowPending, isTrue);

    await controller.refresh();
    final duplicate = await controller.toggleFollow();
    expect(duplicate?.pending, isTrue);
    expect(mutationCalls, 1);
    expect(controller.isFollowPending, isTrue);

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('public_action_outbox_v1_$actorWallet');
    PublicActionOutboxService().notifyListeners();
    await Future.any<void>(<Future<void>>[
      firstStatusReadStarted.future,
      pendingWasCleared.future,
    ]).timeout(const Duration(seconds: 2));

    expect(statusReads, 1,
        reason: 'a refresh must not discard the queued follow intent');
    expect(controller.isFollowPending, isTrue,
        reason: 'an unknown server read cannot be reported as success');

    await controller.refresh();

    expect(statusReads, 2,
        reason: 'an explicit refresh retries a failed follow status read');
    expect(controller.isFollowPending, isFalse);
    expect(controller.user?.isFollowing, isTrue);
    expect(mutationCalls, 1);

    controller.dispose();
  });

  test('late follow reconciliation is isolated from a switched account',
      () async {
    AccountIdentity.setAccountKey('profile-follow-account-a');
    await _queueFollow(actorWallet: actorWallet, targetId: wallet);

    final statusReadStarted = Completer<void>();
    final releaseStatusRead = Completer<bool?>();
    var statusReads = 0;
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async =>
          UserFollowMutationResult(
        isFollowing: !shouldFollow,
        targetWallet: target.id,
        pending: true,
        requestedIsFollowing: shouldFollow,
      ),
      followStateResolver: (_) {
        statusReads += 1;
        if (statusReads == 1) {
          if (!statusReadStarted.isCompleted) statusReadStarted.complete();
          return releaseStatusRead.future;
        }
        return Future<bool?>.value(false);
      },
    );
    controller.applyCritical(_critical(wallet: wallet));

    await controller.toggleFollow();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('public_action_outbox_v1_$actorWallet');
    PublicActionOutboxService().notifyListeners();
    await statusReadStarted.future.timeout(const Duration(seconds: 2));

    AccountIdentity.setAccountKey('profile-follow-account-b');
    await AccountIdentity.notifyChanged();
    releaseStatusRead.complete(true);
    await Future<void>.delayed(Duration.zero);

    expect(controller.isFollowPending, isFalse);
    expect(controller.user?.isFollowing, isFalse);
    expect(statusReads, greaterThanOrEqualTo(1));

    controller.dispose();
  });
}

ProfileCriticalPackage _critical({required String wallet}) {
  final user = User(
    id: wallet,
    name: 'Refresh Fixture',
    username: 'refresh.fixture',
    bio: '',
    followersCount: 1,
    followingCount: 2,
    postsCount: 3,
    isFollowing: false,
    isVerified: false,
    joinedDate: 'Joined 5/2026',
  );
  return ProfileCriticalPackage(
    user: user,
    achievementProgress: const [],
    achievementDefinitions: const [],
    publicStats: const <String, int>{
      'posts': 3,
      'followers': 1,
      'following': 2,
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
      'clientActionId': 'fake-follow-action',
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
  Completer<void>? followStatusReadCompleted,
  Completer<void>? achievementReadStarted,
  Completer<void>? releaseAchievementRead,
}) async {
  final path = request.url.path;
  if (path.contains('/api/profiles/')) {
    return _jsonResponse(<String, Object?>{
      'data': <String, Object?>{
        'walletAddress': wallet,
        'username': 'refresh.fixture',
        'displayName': 'Refresh Fixture',
        'bio': 'Synthetic regression fixture.',
        'isArtist': false,
        'isInstitution': false,
        'createdAt': '2026-05-25T00:00:00.000Z',
      },
    });
  }
  if (path.contains('/api/community/follow/') && path.endsWith('/status')) {
    if (followStatusReadCompleted != null &&
        !followStatusReadCompleted.isCompleted) {
      followStatusReadCompleted.complete();
    }
    return _jsonResponse(<String, Object?>{
      'success': true,
      'isFollowing': false,
    });
  }
  if (path.contains('/api/achievements/users/')) {
    await followStatusReadCompleted?.future;
    if (achievementReadStarted != null &&
        !achievementReadStarted.isCompleted) {
      achievementReadStarted.complete();
    }
    await releaseAchievementRead?.future;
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
