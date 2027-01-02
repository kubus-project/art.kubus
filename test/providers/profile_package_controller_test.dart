import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/achievement_preview_data_state.dart';
import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/achievements.dart' as achievements;
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/utils/profile_package_prefetcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/follow_queue_signer.dart';
import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() async {
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('controller starts in loading state', () {
    final controller = ProfilePackageController(walletAddress: wallet);

    expect(controller.isLoadingCritical, isTrue);
    expect(controller.user, isNull);

    controller.dispose();
  });

  test('public preview critical load does not resolve follow state', () async {
    var followStateReads = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path.contains('/api/community/follow/')) {
        followStateReads++;
      }
      return _mockProfilePackageResponse(
        request,
        wallet: wallet,
        achievementTitle: 'Backend Milestone',
      );
    }));
    final controller = ProfilePackageController(
      walletAddress: wallet,
      resolveFollowState: false,
    );

    await controller.load(includeExtended: false);

    expect(controller.user, isNotNull);
    expect(controller.user!.isFollowing, isFalse);
    expect(followStateReads, 0);
    controller.dispose();
  });

  test('a fresh answer under another identity reads the lists again', () async {
    BackendApiService().setHttpClient(MockClient(
      (request) async => _mockProfilePackageResponse(
        request,
        wallet: wallet,
        achievementTitle: 'Backend Milestone',
      ),
    ));
    final first = _critical(wallet: wallet, title: 'Backend Milestone');
    final controller = ProfilePackageController(
      walletAddress: wallet,
      resolveFollowState: false,
      initialCriticalPackage: first.copyWith(
        user: first.user.copyWith(
          profileId: '10000000-0000-4000-8000-0000000000c1',
        ),
      ),
      initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.value(
        ProfileExtendedPackage(
          initialPosts: const <CommunityPost>[],
          fetchedAt: DateTime.now(),
        ),
      ),
    );

    await controller.load();
    await pumpEventQueue(times: 100);

    expect(controller.user!.profileId, isNot(endsWith('c1')));
    expect(controller.artistDataLoaded, isTrue);
    controller.dispose();
  });

  test('controller applies critical before extended package', () {
    final controller = ProfilePackageController(walletAddress: wallet);
    final critical = _critical(wallet: wallet, title: 'Backend Milestone');
    final post = _post(wallet: wallet);

    controller.applyCritical(critical);

    expect(controller.isLoadingCritical, isFalse);
    expect(controller.user!.id, wallet);
    expect(controller.posts, isEmpty);
    expect(controller.achievementPreviewDataState,
        AchievementPreviewDataState.ready);

    controller.applyExtended(
      ProfileExtendedPackage(
        initialPosts: <CommunityPost>[post],
        artistArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'artwork-1', 'title': 'Work'}
        ],
        fetchedAt: DateTime.now(),
      ),
    );

    expect(controller.posts.single.id, post.id);
    expect(controller.artistArtworks.single['id'], 'artwork-1');
    expect(controller.package!.achievementDefinitions.single.title,
        'Backend Milestone');

    controller.dispose();
  });

  for (final liveFirst in const <bool>[false, true]) {
    test(
        'a live post survives the first package read when '
        '${liveFirst ? 'the post' : 'the package'} answers first', () async {
      const postId = 'live-during-first-read';
      final packageAnswer = Completer<ProfileExtendedPackage?>();
      final postAnswer = Completer<http.Response>();
      final postReadStarted = Completer<void>();
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/community/posts/$postId') {
          if (!postReadStarted.isCompleted) postReadStarted.complete();
          return postAnswer.future;
        }
        return http.Response('Not found', 404);
      }));
      final controller = ProfilePackageController(
        walletAddress: wallet,
        resolveFollowState: false,
        initialExtendedPackageFuture: packageAnswer.future,
      );
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));

      final packageRead = controller.loadExtended();
      final liveRead = controller.handleIncomingPostData(
        <String, Object?>{'walletAddress': wallet, 'id': postId},
      );
      await postReadStarted.future;
      if (liveFirst) {
        postAnswer.complete(_jsonResponse(<String, Object?>{
          'data': _walletPostJson(id: postId, wallet: wallet),
        }));
        await liveRead;
        packageAnswer.complete(
          ProfileExtendedPackage(
            initialPosts: const [],
            fetchedAt: DateTime.now(),
          ),
        );
        await packageRead;
      } else {
        packageAnswer.complete(
          ProfileExtendedPackage(
            initialPosts: const [],
            fetchedAt: DateTime.now(),
          ),
        );
        await packageRead;
        postAnswer.complete(_jsonResponse(<String, Object?>{
          'data': _walletPostJson(id: postId, wallet: wallet),
        }));
        await liveRead;
      }

      expect(controller.posts.map((post) => post.id), <String>[postId]);
      controller.dispose();
    });
  }

  test('a live read is dropped after the viewer changes', () async {
    addTearDown(AccountSessionFixture.end);
    AccountSessionFixture.start(
      accountId: '10000000-0000-4000-8000-0000000000a1',
    );
    const postId = 'old-viewer-live-post';
    final postAnswer = Completer<http.Response>();
    final postReadStarted = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts/$postId') {
        if (!postReadStarted.isCompleted) postReadStarted.complete();
        return postAnswer.future;
      }
      return http.Response('Not found', 404);
    }));
    final controller = ProfilePackageController(
      walletAddress: wallet,
      resolveFollowState: false,
    );
    controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));

    final liveRead = controller.handleIncomingPostData(
      <String, Object?>{'walletAddress': wallet, 'id': postId},
    );
    await postReadStarted.future;
    AccountSessionFixture.start(
      accountId: '10000000-0000-4000-8000-0000000000a2',
    );
    postAnswer.complete(_jsonResponse(<String, Object?>{
      'data': _walletPostJson(id: postId, wallet: wallet),
    }));
    await liveRead;

    expect(controller.posts, isEmpty);
    controller.dispose();
  });

  test('a live post already in the first page appears once', () async {
    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));
    final post = _post(wallet: wallet, id: 'already-in-package');
    controller.applyExtended(
      ProfileExtendedPackage(
        initialPosts: <CommunityPost>[post],
        fetchedAt: DateTime.now(),
      ),
    );

    await controller.handleIncomingPostData(<String, Object?>{
      'walletAddress': wallet,
      'id': post.id,
    });

    expect(controller.posts.map((item) => item.id), <String>[post.id]);
    controller.dispose();
  });

  test('settled follow matches the canonical target and profile row id', () {
    final profile = User(
      id: 'profile-row-id',
      name: 'Controller Profile',
      username: 'controller.profile',
      bio: '',
      followersCount: 1,
      followingCount: 2,
      postsCount: 3,
      isFollowing: false,
      isVerified: false,
      joinedDate: 'Joined 5/2026',
      walletAddress: wallet,
    );
    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone', user: profile),
    );

    expect(controller.matchesSettledFollowTarget(' $wallet ', profile), isTrue);
    expect(
      controller.matchesSettledFollowTarget('profile-row-id', profile),
      isTrue,
    );
    expect(
      controller.matchesSettledFollowTarget('other-profile-id', profile),
      isFalse,
    );

    controller.dispose();
  });

  test('background refresh replaces critical package atomically', () async {
    final cached = _critical(wallet: wallet, title: 'Old Backend Milestone');
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialCriticalPackage: cached,
    );
    controller.applyCritical(cached);

    BackendApiService().setHttpClient(MockClient((request) async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return _mockProfilePackageResponse(
        request,
        wallet: wallet,
        achievementTitle: 'Fresh Backend Milestone',
      );
    }));

    final refresh = controller.refresh();
    expect(controller.package!.achievementDefinitions.single.title,
        'Old Backend Milestone');

    await refresh;

    expect(controller.package!.achievementDefinitions.single.title,
        'Fresh Backend Milestone');

    controller.dispose();
  });

  test('follow patch preserves achievement definitions', () {
    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    controller.patchUser(
      (current) => current.copyWith(isFollowing: true, followersCount: 42),
    );

    expect(controller.user!.isFollowing, isTrue);
    expect(controller.user!.followersCount, 42);
    expect(controller.package!.achievementDefinitions.single.title,
        'Backend Milestone');

    controller.dispose();
  });

  test('profile post wallet filter follows identity case rules', () {
    const ethereum = '0xABCDEF0123456789abcdef0123456789ABCDEF01';
    const otherEthereum = '0xabcdef0123456789abcdef0123456789abcdef02';
    final filter = ProfilePostAuthorFilter(authorWallet: ethereum);
    final base58Filter = ProfilePostAuthorFilter(authorWallet: wallet);
    final unnamed = CommunityPost(
      id: 'unnamed-post',
      authorIdentityData: ProfileIdentityData.fromIdentityPayload(
        const {'author': <String, dynamic>{}},
        fallbackLabel: 'Unknown author',
      ),
      content: 'Post without a named wallet',
      timestamp: DateTime.now(),
    );

    expect(filter.matches(_post(wallet: ethereum.toLowerCase())), isTrue);
    expect(filter.matches(_post(wallet: otherEthereum)), isFalse);
    expect(base58Filter.matches(_post(wallet: wallet)), isTrue);
    expect(base58Filter.matches(_post(wallet: wallet.toLowerCase())), isFalse);
    expect(filter.matches(unnamed), isTrue,
        reason: 'rows with no named wallet keep the existing allowance');
  });

  test('late follow status cannot overwrite a completed follow', () async {
    final staleRead = Completer<bool?>();
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async => UserFollowMutationResult(
        isFollowing: shouldFollow,
        targetWallet: target.id,
        followersCount: 2,
        followingCount: 3,
        actorFollowingCount: 4,
        changed: true,
        hasCanonicalPayload: true,
      ),
      followStateResolver: (_) => staleRead.future,
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    final oldStatusRead = controller.reconcileFollowState();
    final mutation = await controller.toggleFollow();
    expect(mutation?.pending, isFalse);
    expect(controller.user!.isFollowing, isTrue);

    staleRead.complete(false);
    expect(await oldStatusRead, isNull);
    expect(controller.user!.isFollowing, isTrue);
    controller.dispose();
  });

  test('disposed profile stats reads cannot enter the next account cache',
      () async {
    for (final heldRead in const <int>[1, 2]) {
      AccountIdentity.setAccountKey('stats-account-A-$heldRead');
      final target = User(
        id: wallet,
        name: 'Controller Profile',
        username: 'controller.profile',
        bio: '',
        followersCount: 1,
        followingCount: 2,
        postsCount: 3,
        isFollowing: true,
        isVerified: false,
        joinedDate: 'Joined 5/2026',
        walletAddress: wallet,
      );
      final stats = _DeferredStatsProvider(
        autoCompleteAfterFirst: heldRead == 1,
      );
      final controller = ProfilePackageController(
        walletAddress: target.id,
        initialPackage: ProfilePackage(user: target, isComplete: true),
      );

      final pending = controller.loadStats(
        statsProvider: stats,
        forceRefresh: true,
      );
      await stats.readStarted(1);
      if (heldRead == 2) {
        stats.completeRead(1, _statsSnapshot(target.id));
        await stats.readStarted(2);
      }

      controller.dispose();
      AccountIdentity.setAccountKey('stats-account-B-$heldRead');
      final nextAccountUser = target.copyWith(
        isFollowing: false,
        followersCount: 73,
        followingCount: 29,
      );
      UserService.setUsersInCache(<User>[nextAccountUser]);

      stats.completeRead(heldRead, _statsSnapshot(target.id));
      await pending;

      final cached = UserService.getCachedUser(target.id)!;
      expect(cached.isFollowing, isFalse, reason: 'held read $heldRead');
      expect(cached.followersCount, 73, reason: 'held read $heldRead');
      expect(cached.followingCount, 29, reason: 'held read $heldRead');
      stats.dispose();
    }
  });

  test('identity change reloads follow state for the newly committed account',
      () async {
    final readStarted = Completer<void>();
    final reloaded = Completer<void>();
    AccountIdentity.setAccountKey('account-a');
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followStateResolver: (_) async {
        if (!readStarted.isCompleted) readStarted.complete();
        return true;
      },
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );
    controller.patchUser((current) => current.copyWith(isFollowing: true));
    var awaitingReload = true;
    controller.addListener(() {
      if (awaitingReload && controller.user?.isFollowing == true) {
        if (!reloaded.isCompleted) reloaded.complete();
      }
    });

    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    await readStarted.future;
    await reloaded.future;

    expect(controller.user!.isFollowing, isTrue);
    awaitingReload = false;
    controller.dispose();
  });

  test('pending follow blocks duplicate actions until outbox reconciliation',
      () async {
    const actorWallet = 'fake_actor_wallet';
    bindFollowQueueSigner(actorWallet);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'public_action_outbox_v1_$actorWallet',
      [
        jsonEncode(<String, Object?>{
          'clientActionId': 'fake-follow-action',
          'walletAddress': actorWallet,
          'actionType': 'follow',
          'entityType': 'profile',
          'entityId': wallet,
          'createdAt': '2026-12-20T10:00:00.000Z',
          'payload': <String, Object?>{},
          'signature': 'fake-signature',
          'publicKey': actorWallet,
        }),
      ],
    );

    var mutationCalls = 0;
    final statusReadStarted = Completer<void>();
    final releaseStatusRead = Completer<bool?>();
    final pendingCleared = Completer<void>();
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
      followStateResolver: (_) {
        if (!statusReadStarted.isCompleted) statusReadStarted.complete();
        return releaseStatusRead.future;
      },
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );
    controller.addListener(() {
      if (!controller.isFollowPending &&
          controller.user?.isFollowing == true &&
          !pendingCleared.isCompleted) {
        pendingCleared.complete();
      }
    });

    final first = await controller.toggleFollow();
    final duplicate = await controller.toggleFollow();
    expect(first?.pending, isTrue);
    expect(duplicate?.pending, isTrue);
    expect(mutationCalls, 1);
    expect(controller.user!.isFollowing, isFalse,
        reason: 'a queued action is not shown as confirmed');

    await prefs.remove('public_action_outbox_v1_$actorWallet');
    PublicActionOutboxService().notifyListeners();
    await statusReadStarted.future;
    releaseStatusRead.complete(true);
    await pendingCleared.future;

    expect(controller.isFollowPending, isFalse);
    expect(controller.user!.isFollowing, isTrue);
    expect(mutationCalls, 1);
    controller.dispose();
  });

  test('a queue drained before the first read reconciles the pending follow',
      () async {
    const actorWallet = 'fake_actor_wallet';
    bindFollowQueueSigner(actorWallet);
    final prefs = await SharedPreferences.getInstance();
    final queueKey = 'public_action_outbox_v1_$actorWallet';
    await prefs.setStringList(queueKey, <String>[
      _queuedFollowRecord(actorWallet, wallet),
    ]);
    var statusReads = 0;
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async {
        await prefs.remove(queueKey);
        PublicActionOutboxService().notifyListeners();
        return UserFollowMutationResult(
          isFollowing: !shouldFollow,
          targetWallet: target.id,
          pending: true,
          requestedIsFollowing: shouldFollow,
        );
      },
      followStateResolver: (_) async {
        statusReads += 1;
        return true;
      },
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    await controller.toggleFollow();
    await pumpEventQueue();

    expect(statusReads, 1);
    expect(controller.isFollowPending, isFalse);
    expect(controller.user!.isFollowing, isTrue);
    controller.dispose();
  });

  test('a drained queue with an unreadable status settles on a refresh',
      () async {
    const actorWallet = 'fake_actor_wallet';
    bindFollowQueueSigner(actorWallet);
    final prefs = await SharedPreferences.getInstance();
    final queueKey = 'public_action_outbox_v1_$actorWallet';
    await prefs.setStringList(queueKey, <String>[
      _queuedFollowRecord(actorWallet, wallet),
    ]);
    var statusReads = 0;
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async {
        await prefs.remove(queueKey);
        PublicActionOutboxService().notifyListeners();
        return UserFollowMutationResult(
          isFollowing: !shouldFollow,
          targetWallet: target.id,
          pending: true,
          requestedIsFollowing: shouldFollow,
        );
      },
      followStateResolver: (_) async {
        statusReads += 1;
        return statusReads == 1 ? null : true;
      },
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    await controller.toggleFollow();
    await pumpEventQueue();

    expect(statusReads, 1);
    expect(controller.isFollowPending, isTrue);
    expect(controller.user!.isFollowing, isFalse,
        reason: 'an unreadable status cannot invent a follow');

    await controller.reconcileFollowState();
    expect(statusReads, 2);
    expect(controller.isFollowPending, isFalse);
    expect(controller.user!.isFollowing, isTrue);
    controller.dispose();
  });

  test('a still-queued follow stays pending until the later drain event',
      () async {
    const actorWallet = 'fake_actor_wallet';
    bindFollowQueueSigner(actorWallet);
    final prefs = await SharedPreferences.getInstance();
    final queueKey = 'public_action_outbox_v1_$actorWallet';
    await prefs.setStringList(queueKey, <String>[
      _queuedFollowRecord(actorWallet, wallet),
    ]);
    var statusReads = 0;
    final controller = ProfilePackageController(
      walletAddress: wallet,
      followMutation: (target, shouldFollow) async => UserFollowMutationResult(
        isFollowing: !shouldFollow,
        targetWallet: target.id,
        pending: true,
        requestedIsFollowing: shouldFollow,
      ),
      followStateResolver: (_) async {
        statusReads += 1;
        return true;
      },
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    await controller.toggleFollow();
    await pumpEventQueue();
    expect(controller.isFollowPending, isTrue);
    expect(statusReads, 0);

    await prefs.remove(queueKey);
    PublicActionOutboxService().notifyListeners();
    await pumpEventQueue();

    expect(statusReads, 1);
    expect(controller.isFollowPending, isFalse);
    expect(controller.user!.isFollowing, isTrue);
    controller.dispose();
  });

  for (final intermediateCount in const <int>[10, 11]) {
    test(
        'a queued follow rereads the count after an intervening $intermediateCount',
        () async {
      const actorWallet = 'fake_actor_wallet';
      bindFollowQueueSigner(actorWallet);
      final prefs = await SharedPreferences.getInstance();
      final queueKey = 'public_action_outbox_v1_$actorWallet';
      await prefs.setStringList(queueKey, <String>[
        _queuedFollowRecord(actorWallet, wallet),
      ]);
      var followerCountReads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/stats/user/$wallet') {
          followerCountReads++;
          expect(request.url.queryParameters['metrics'], 'followers');
          return _jsonResponse(<String, Object?>{
            'data': <String, Object?>{
              'entityType': 'user',
              'entityId': wallet,
              'scope': 'public',
              'metrics': <String>['followers'],
              'counters': <String, int>{'followers': 11},
            },
          });
        }
        return http.Response('Not found', 404);
      }));
      final controller = ProfilePackageController(
        walletAddress: wallet,
        followMutation: (target, shouldFollow) async =>
            UserFollowMutationResult(
          isFollowing: !shouldFollow,
          targetWallet: target.id,
          pending: true,
          requestedIsFollowing: shouldFollow,
        ),
        followStateResolver: (_) async => true,
      );
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));

      await controller.toggleFollow();
      await pumpEventQueue();
      controller.applyCritical(_critical(
        wallet: wallet,
        title: 'Intervening read',
        user: controller.user!.copyWith(followersCount: intermediateCount),
      ));
      await prefs.remove(queueKey);
      PublicActionOutboxService().notifyListeners();
      await pumpEventQueue();

      expect(controller.user!.isFollowing, isTrue);
      expect(controller.user!.followersCount, 11);
      expect(followerCountReads, 1);
      expect(controller.isFollowPending, isFalse);
      controller.dispose();
    });
  }

  test('stale async critical result is ignored after newer refresh', () async {
    final oldCritical =
        _critical(wallet: wallet, title: 'Old Backend Milestone');
    final pendingInitial =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialCriticalPackageFuture: pendingInitial.future,
    );

    BackendApiService().setHttpClient(MockClient((request) async {
      return _mockProfilePackageResponse(
        request,
        wallet: wallet,
        achievementTitle: 'Fresh Backend Milestone',
      );
    }));

    final initialLoad = controller.load();
    final refresh = controller.refresh();
    await refresh;
    pendingInitial.complete(PublicEntityFound(oldCritical));
    await initialLoad;

    expect(controller.package!.achievementDefinitions.single.title,
        'Fresh Backend Milestone');

    controller.dispose();
  });

  test('stale async extended result is ignored after newer extended load',
      () async {
    final staleExtended = ProfileExtendedPackage(
      initialPosts: <CommunityPost>[_post(wallet: wallet)],
      fetchedAt: DateTime.now(),
    );
    final pendingInitial = Completer<ProfileExtendedPackage?>();
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialExtendedPackageFuture: pendingInitial.future,
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    BackendApiService().setHttpClient(MockClient((request) async {
      return _mockProfilePackageResponse(
        request,
        wallet: wallet,
        achievementTitle: 'Backend Milestone',
      );
    }));

    final firstLoad = controller.loadExtended();
    await Future<void>.delayed(Duration.zero);
    await controller.loadExtended(forceRefresh: true);
    pendingInitial.complete(staleExtended);
    await firstLoad;

    expect(controller.posts, isEmpty);
    expect(controller.package!.achievementDefinitions.single.title,
        'Backend Milestone');

    controller.dispose();
  });

  for (final fails in [false, true]) {
    test(
        'an account change while the lists ${fails ? 'fail' : 'load'} reads '
        'them for the new viewer', () async {
      AccountIdentity.setAccountKey('account-a');
      addTearDown(() => AccountIdentity.setAccountKey(''));
      final pending = Completer<ProfileExtendedPackage?>();
      final controller = ProfilePackageController(
        walletAddress: wallet,
        initialExtendedPackageFuture: pending.future,
      );
      controller.applyCritical(
        _critical(wallet: wallet, title: 'Backend Milestone'),
      );
      var reads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        reads += 1;
        return _mockProfilePackageResponse(
          request,
          wallet: wallet,
          achievementTitle: 'Backend Milestone',
        );
      }));

      final load = controller.loadExtended();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isLoadingExtended, isTrue);
      AccountIdentity.setAccountKey('account-b');
      if (fails) {
        pending.completeError(Exception('refused'));
      } else {
        pending.complete(ProfileExtendedPackage(
          initialPosts: <CommunityPost>[_post(wallet: wallet)],
          fetchedAt: DateTime.now(),
        ));
      }
      await load;

      expect(reads, greaterThan(0));
      expect(controller.posts, isEmpty,
          reason: 'the former viewer\'s answer is not shown');
      expect(controller.isLoadingExtended, isFalse);
      expect(controller.artistDataLoading, isFalse);
      expect(controller.postsLoading, isFalse);
      controller.dispose();
    });
  }

  test('null extended read settles every list as unavailable', () async {
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.value(null),
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    await controller.loadExtended();

    expect(controller.isLoadingExtended, isFalse);
    expect(controller.artistDataLoading, isFalse);
    expect(controller.postsLoading, isFalse);
    expect(controller.postsLoadFailed, isTrue);
    expect(controller.worksLoadFailed, isTrue);
    expect(controller.publicArtLoadFailed, isTrue);
    expect(controller.collectionsLoadFailed, isTrue);
    expect(controller.eventsLoadFailed, isTrue);
    expect(controller.extendedReadFailedWithoutData, isTrue);

    controller.dispose();
  });

  test('thrown extended read settles every list as unavailable', () async {
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.error(
        StateError('offline'),
      ),
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );

    await controller.loadExtended();

    expect(controller.isLoadingExtended, isFalse);
    expect(controller.artistDataLoading, isFalse);
    expect(controller.postsLoading, isFalse);
    expect(controller.postsLoadFailed, isTrue);
    expect(controller.worksLoadFailed, isTrue);
    expect(controller.publicArtLoadFailed, isTrue);
    expect(controller.collectionsLoadFailed, isTrue);
    expect(controller.eventsLoadFailed, isTrue);
    expect(controller.extendedReadFailedWithoutData, isTrue);

    controller.dispose();
  });

  test('failed extended refresh keeps each previously read list', () {
    final oldPost = _post(wallet: wallet);
    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );
    controller.applyExtended(
      ProfileExtendedPackage(
        initialPosts: <CommunityPost>[oldPost],
        artistArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'old-work'}
        ],
        documentedArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'old-public-art'}
        ],
        artistCollections: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'old-collection'}
        ],
        artistEvents: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'old-event'}
        ],
        fetchedAt: DateTime.now(),
      ),
    );

    // This is the service's response to a refresh where all five reads failed.
    controller.applyExtended(
      ProfileExtendedPackage(
        postsUnavailable: true,
        authoredArtworksUnavailable: true,
        documentedArtworksUnavailable: true,
        collectionsUnavailable: true,
        eventsUnavailable: true,
        fetchedAt: DateTime.now(),
      ),
    );

    expect(controller.posts.single.id, oldPost.id);
    expect(controller.artistArtworks.single['id'], 'old-work');
    expect(controller.documentedArtworks.single['id'], 'old-public-art');
    expect(controller.artistCollections.single['id'], 'old-collection');
    expect(controller.artistEvents.single['id'], 'old-event');
    expect(controller.postsLoadFailed, isTrue);
    expect(controller.worksLoadFailed, isTrue);
    expect(controller.publicArtLoadFailed, isTrue);
    expect(controller.collectionsLoadFailed, isTrue);
    expect(controller.eventsLoadFailed, isTrue);
    expect(controller.extendedReadFailedWithoutData, isFalse);

    controller.applyExtended(
      ProfileExtendedPackage(
        initialPosts: const <CommunityPost>[],
        fetchedAt: DateTime.now(),
      ),
    );
    expect(controller.postsLoadFailed, isFalse);
    expect(controller.worksLoadFailed, isFalse);
    expect(controller.publicArtLoadFailed, isFalse);
    expect(controller.collectionsLoadFailed, isFalse);
    expect(controller.eventsLoadFailed, isFalse);
    expect(controller.artistArtworks, isEmpty);

    controller.dispose();
  });

  test('late extended answer for a replaced profile changes nothing', () async {
    final staleExtended = Completer<ProfileExtendedPackage?>();
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialExtendedPackageFuture: staleExtended.future,
    );
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Old Profile'),
    );

    final oldLoad = controller.loadExtended();
    controller.applyCritical(
      _critical(wallet: 'another_profile', title: 'New Profile'),
    );
    staleExtended.complete(
      ProfileExtendedPackage(
        initialPosts: <CommunityPost>[_post(wallet: wallet)],
        artistArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'stale-work'}
        ],
        fetchedAt: DateTime.now(),
      ),
    );
    await oldLoad;

    expect(controller.user!.id, 'another_profile');
    expect(controller.posts, isEmpty);
    expect(controller.artistArtworks, isEmpty);
    expect(controller.isLoadingExtended, isFalse);
    expect(controller.worksLoadFailed, isFalse);

    controller.dispose();
  });

  test('extended failure does not clear critical package', () async {
    final controller = ProfilePackageController(walletAddress: wallet);
    controller.applyCritical(
      _critical(wallet: wallet, title: 'Backend Milestone'),
    );
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path.contains('/api/community/posts')) {
        return http.Response('failed', 500);
      }
      return _mockProfilePackageResponse(
        request,
        wallet: wallet,
        achievementTitle: 'Backend Milestone',
      );
    }));

    await controller.loadExtended(forceRefresh: true);

    expect(controller.isLoadingExtended, isFalse);
    expect(controller.package!.achievementDefinitions.single.title,
        'Backend Milestone');

    controller.dispose();
  });

  test('extended package without a critical package clears the loading state',
      () async {
    // A critical load that failed leaves no package to attach the extended
    // data to. The loading flags must still clear, or the sections spin.
    final controller = ProfilePackageController(
      walletAddress: wallet,
      initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.value(
        ProfileExtendedPackage(fetchedAt: DateTime.now()),
      ),
    );

    await controller.loadExtended();

    expect(controller.user, isNull);
    expect(controller.isLoadingExtended, isFalse);
    expect(controller.artistDataLoading, isFalse);
    expect(controller.postsLoading, isFalse);

    controller.dispose();
  });

  group('profile posts query', () {
    const accountUuid = '3f2b9c1e-7a4d-4e8b-9c2a-1d2e3f4a5b6c';
    const foreignUuid = '9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d';

    test('wallet profile sends authorWallet for its posts', () async {
      final controller = ProfilePackageController(walletAddress: wallet);
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));
      final requests = <Uri>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          requests.add(request.url);
          return _jsonResponse(<String, Object?>{'data': <Object?>[]});
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts();

      expect(requests, hasLength(1));
      expect(requests.single.queryParameters['authorWallet'], wallet);
      expect(
          requests.single.queryParameters.containsKey('authorUserId'), isFalse);
      expect(controller.postsError, isNull);

      controller.dispose();
    });

    test('walletless profile sends authorUserId and drops foreign posts',
        () async {
      final controller = ProfilePackageController(walletAddress: accountUuid);
      controller.applyCritical(_critical(
        wallet: accountUuid,
        title: 'Milestone',
        accountId: accountUuid,
      ));
      final requests = <Uri>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          requests.add(request.url);
          // An older backend ignores authorUserId and returns the global feed.
          return _jsonResponse(<String, Object?>{
            'data': <Object?>[
              _postJson(id: 'own-post', authorUserId: accountUuid),
              _postJson(id: 'foreign-post', authorUserId: foreignUuid),
            ],
          });
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts();

      expect(requests.single.queryParameters['authorUserId'], accountUuid);
      expect(
          requests.single.queryParameters.containsKey('authorWallet'), isFalse);
      expect(controller.posts.map((post) => post.id), <String>['own-post']);
      expect(controller.postsError, isNull);

      controller.dispose();
    });

    test('a profile id is never selected as its wallet', () {
      const profileId = '0x1111111111111111111111111111111111111111';
      final profile = User(
        id: profileId,
        userId: accountUuid,
        profileId: profileId,
        name: 'Walletless Profile',
        username: 'walletless.profile',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      );

      final author = profilePostAuthorFilter(profile);

      expect(author.authorWallet, isNull);
      expect(author.authorUserId, accountUuid);
    });

    test('walletless profile uses its account id on preview and both pages',
        () async {
      const profileUuid = '22222222-2222-4222-8222-222222222222';
      final accountUser = User(
        id: profileUuid,
        userId: accountUuid,
        profileId: profileUuid,
        walletAddress: null,
        name: 'Walletless Profile',
        username: 'walletless.profile',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 22,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined 12/2026',
      );
      final requests = <Uri>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          requests.add(request.url);
          final page = request.url.queryParameters['page'];
          return _jsonResponse(<String, Object?>{
            'data': page == '1'
                ? <Object?>[
                    for (var index = 0; index < 19; index++)
                      _postJson(
                        id: 'own-page-1-$index',
                        authorUserId: accountUuid,
                      ),
                    _postJson(
                      id: 'foreign-page-1',
                      authorUserId: foreignUuid,
                    ),
                  ]
                : <Object?>[
                    _postJson(
                      id: 'own-page-2',
                      authorUserId: accountUuid,
                    ),
                    _postJson(
                      id: 'foreign-page-2',
                      authorUserId: foreignUuid,
                    ),
                  ],
          });
        }
        return http.Response('Not found', 404);
      }));

      final preview =
          await ProfilePackageService.loadPublicProfileExtendedPackage(
              profileUuid,
              forceRefresh: true,
              user: accountUser);
      expect(preview?.initialPosts?.map((post) => post.id), <String>[
        'own-page-1-0',
        for (var index = 1; index < 19; index++) 'own-page-1-$index'
      ]);
      expect(requests, hasLength(1));
      expect(requests.single.queryParameters['authorUserId'], accountUuid);
      expect(
          requests.single.queryParameters.containsKey('authorWallet'), isFalse);

      requests.clear();
      final controller = ProfilePackageController(walletAddress: profileUuid);
      controller.applyCritical(
        _critical(wallet: profileUuid, title: 'Milestone', user: accountUser),
      );

      await controller.loadPosts();
      expect(controller.posts.map((post) => post.id), <String>[
        'own-page-1-0',
        for (var index = 1; index < 19; index++) 'own-page-1-$index'
      ]);
      await controller.loadMorePosts();

      expect(requests, hasLength(2));
      expect(requests.map((request) => request.queryParameters['page']),
          <String>['1', '2']);
      for (final request in requests) {
        expect(request.queryParameters['authorUserId'], accountUuid);
        expect(request.queryParameters.containsKey('authorWallet'), isFalse);
      }
      expect(controller.posts.last.id, 'own-page-2');
      expect(controller.posts.any((post) => post.id.startsWith('foreign-')),
          isFalse);
      controller.dispose();
    });

    test('a linked_auth placeholder is never the wallet key; the account id is',
        () async {
      final controller = ProfilePackageController(walletAddress: accountUuid);
      controller.applyCritical(
        _critical(
          wallet: 'linked_auth:$accountUuid',
          title: 'Milestone',
          accountId: accountUuid,
        ),
      );
      final requests = <Uri>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          requests.add(request.url);
          return _jsonResponse(<String, Object?>{
            'data': <Object?>[
              _postJson(id: 'own-post', authorUserId: accountUuid),
            ],
          });
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts();

      expect(requests.single.queryParameters['authorUserId'], accountUuid);
      expect(
          requests.single.queryParameters.containsKey('authorWallet'), isFalse);
      expect(controller.posts.map((post) => post.id), <String>['own-post']);

      controller.dispose();
    });

    test('failed posts request surfaces postsError, not an empty feed',
        () async {
      final controller = ProfilePackageController(walletAddress: accountUuid);
      controller.applyCritical(_critical(
        wallet: accountUuid,
        title: 'Milestone',
        accountId: accountUuid,
      ));
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          return http.Response('failed', 500);
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts(errorMessage: 'posts failed');

      expect(controller.postsLoading, isFalse);
      expect(controller.postsError, 'posts failed');
      expect(controller.posts, isEmpty);

      controller.dispose();
    });

    test('wallet profile shows its wallet-authored posts', () async {
      final controller = ProfilePackageController(walletAddress: wallet);
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          return _jsonResponse(<String, Object?>{
            'data': <Object?>[
              _walletPostJson(id: 'wallet-post', wallet: wallet),
            ],
          });
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts();

      expect(controller.posts.map((post) => post.id), <String>['wallet-post']);
      expect(controller.postsError, isNull);

      controller.dispose();
    });

    test(
        'account-uuid profile resolving to a wallet sends only authorWallet '
        'and keeps legacy wallet-authored posts', () async {
      // The account UUID is the route key, while the loaded user id is the
      // wallet: both identifiers are known, but only the wallet is sent.
      final controller = ProfilePackageController(walletAddress: accountUuid);
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));
      final requests = <Uri>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          requests.add(request.url);
          // Legacy posts carry only the wallet, with no author userId.
          return _jsonResponse(<String, Object?>{
            'data': <Object?>[
              _walletPostJson(id: 'legacy-post', wallet: wallet),
            ],
          });
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts();

      expect(requests, hasLength(1));
      expect(requests.single.queryParameters['authorWallet'], wallet);
      expect(
          requests.single.queryParameters.containsKey('authorUserId'), isFalse);
      expect(controller.posts.map((post) => post.id), <String>['legacy-post']);
      expect(controller.postsError, isNull);

      controller.dispose();
    });

    test('profile with no posts yields an empty list without error', () async {
      final controller = ProfilePackageController(walletAddress: wallet);
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          return _jsonResponse(<String, Object?>{'data': <Object?>[]});
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts();

      expect(controller.posts, isEmpty);
      expect(controller.postsError, isNull);
      expect(controller.postsLoading, isFalse);
      expect(controller.isLastPage, isTrue);

      controller.dispose();
    });

    test('loadMorePosts reuses the single author key on page two', () async {
      final controller = ProfilePackageController(walletAddress: wallet);
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));
      final requests = <Uri>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/api/community/posts')) {
          requests.add(request.url);
          final page = request.url.queryParameters['page'];
          final ids = page == '2'
              ? <String>['page-2-a', 'page-2-b', 'page-2-c']
              : List<String>.generate(20, (i) => 'page-1-$i');
          return _jsonResponse(<String, Object?>{
            'data': <Object?>[
              for (final id in ids) _walletPostJson(id: id, wallet: wallet),
            ],
          });
        }
        return http.Response('Not found', 404);
      }));

      await controller.loadPosts();

      expect(controller.posts, hasLength(20));
      expect(controller.isLastPage, isFalse);

      await controller.loadMorePosts();

      expect(requests, hasLength(2));
      expect(requests.last.queryParameters['page'], '2');
      for (final request in requests) {
        expect(request.queryParameters['authorWallet'], wallet);
        expect(request.queryParameters.containsKey('authorUserId'), isFalse);
      }
      expect(controller.posts, hasLength(23));
      expect(controller.posts.last.id, 'page-2-c');
      // The posts route filters after paging, so a short page alone does not end it.
      expect(controller.isLastPage, isFalse);
      expect(controller.postsError, isNull);

      controller.dispose();
    });

    test(
        'page progress and ids survive repeated rows and a live insert during hydration',
        () async {
      const liveId = 'live-during-hydration';
      final savedStatusStarted = Completer<void>();
      final savedStatusAnswer = Completer<Map<String, bool>>();
      final repository = _HeldSavedItemsRepository(
        started: savedStatusStarted,
        answer: savedStatusAnswer,
      );
      final savedItems = SavedItemsProvider(repository: repository);
      addTearDown(() {
        savedItems.dispose();
        repository.dispose();
      });
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/community/posts') {
          if (request.url.queryParameters['page'] == '2') {
            return _jsonResponse(<String, Object?>{
              'data': <Object?>[
                _walletPostJson(id: 'page-1-0', wallet: wallet),
                _walletPostJson(id: 'page-2-new', wallet: wallet),
                _walletPostJson(id: 'page-2-new', wallet: wallet),
                _walletPostJson(id: liveId, wallet: wallet),
              ],
            });
          }
          return _jsonResponse(<String, Object?>{
            'data': <Object?>[
              for (var index = 0; index < 20; index++)
                _walletPostJson(id: 'page-1-$index', wallet: wallet),
            ],
          });
        }
        if (request.url.path == '/api/community/posts/$liveId') {
          return _jsonResponse(<String, Object?>{
            'data': _walletPostJson(id: liveId, wallet: wallet),
          });
        }
        return http.Response('Not found', 404);
      }));
      final controller = ProfilePackageController(walletAddress: wallet);
      controller.applyCritical(_critical(wallet: wallet, title: 'Milestone'));
      await controller.loadPosts();

      final pageTwo = controller.loadMorePosts(savedItemsProvider: savedItems);
      await savedStatusStarted.future;
      await controller.handleIncomingPostData(
        <String, Object?>{'walletAddress': wallet, 'id': liveId},
      );
      savedStatusAnswer.complete(const <String, bool>{});
      await pageTwo;

      expect(controller.isLastPage, isFalse);
      expect(controller.posts, hasLength(22));
      expect(controller.posts.where((post) => post.id == liveId), hasLength(1));
      expect(
        controller.posts.where((post) => post.id == 'page-2-new'),
        hasLength(1),
      );
      controller.dispose();
    });
  });
  group('public profile entry under a failed lookup', () {
    test(
        'a resolved username refresh reads by profile id and keeps the page '
        'when the read fails', () async {
      const profileId = '22222222-2222-4222-8222-222222222222';
      const accountId = '33333333-3333-4333-8333-333333333333';
      final resolvedUser = User(
        id: profileId,
        userId: accountId,
        name: 'Resolved Ana',
        username: 'ana',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      );
      var searchReads = 0;
      var profileReads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/search') {
          searchReads++;
          return http.Response('{}', 404);
        }
        if (request.url.path == '/api/profiles/$profileId') {
          profileReads++;
          return http.Response('unavailable', 503);
        }
        return http.Response('Not found', 404);
      }));

      final controller = ProfilePackageController(
        walletAddress: '',
        username: 'ana',
        resolveFollowState: false,
      )..applyCritical(
          _critical(
            wallet: profileId,
            title: 'Resolved',
            user: resolvedUser,
          ),
        );

      expect(await controller.refresh(), isFalse);

      expect(profileReads, greaterThanOrEqualTo(1));
      expect(searchReads, 0,
          reason: 'a resolved profile does not ask for its username again');
      expect(controller.user?.id, profileId,
          reason: 'a read that failed says nothing about the profile');
      expect(controller.criticalLoadFailedTransiently, isFalse);
      controller.dispose();
    });

    test('a confirmed refresh miss clears the old profile without posts',
        () async {
      const profileId = '22222222-2222-4222-8222-222222222222';
      const accountId = '33333333-3333-4333-8333-333333333333';
      final resolvedUser = User(
        id: profileId,
        userId: accountId,
        name: 'Resolved Ana',
        username: 'ana',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      );
      var profileReads = 0;
      var searchReads = 0;
      var postReads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/search') {
          searchReads++;
          return http.Response('{}', 404);
        }
        if (request.url.path == '/api/profiles/$profileId') {
          profileReads++;
          return http.Response('{}', 404);
        }
        if (request.url.path.contains('/api/community/posts')) {
          postReads++;
        }
        return http.Response('{}', 404);
      }));

      final controller = ProfilePackageController(
        walletAddress: '',
        username: 'ana',
        resolveFollowState: false,
      )..applyCritical(
          _critical(
            wallet: profileId,
            title: 'Resolved',
            user: resolvedUser,
          ),
        );

      await controller.refresh();

      expect(profileReads, 1);
      expect(searchReads, 0,
          reason: 'a resolved profile refreshes by profile id');
      expect(postReads, 0,
          reason: 'a confirmed miss skips the old profile extended read');
      expect(controller.user, isNull);
      expect(controller.criticalLoadNotFound, isTrue);
      expect(controller.criticalLoadFailedTransiently, isFalse);
      expect(controller.postsLoading, isFalse);
      controller.dispose();
    });

    test('an expired session does not take a shown profile away', () async {
      BackendApiService().setHttpClient(
          MockClient((request) async => http.Response('{}', 401)));
      final controller = ProfilePackageController(
        walletAddress: wallet,
        resolveFollowState: false,
      )..applyCritical(_critical(wallet: wallet, title: 'Shown'));

      await controller.refresh();

      expect(controller.user?.id, wallet);
      expect(controller.criticalLoadNotFound, isFalse);
      expect(controller.criticalLoadFailedTransiently, isTrue);
      controller.dispose();
    });

    test('an id miss clears every remembered profile for loads and prefetch',
        () async {
      const profileId = '22222222-2222-4222-8222-222222222222';
      const accountId = '33333333-3333-4333-8333-333333333333';
      final cachedUser = User(
        id: profileId,
        profileId: profileId,
        userId: accountId,
        walletAddress: wallet,
        name: 'Cached Ana',
        username: 'ana',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 1,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      );
      final critical = _critical(
        wallet: profileId,
        title: 'Cached profile',
        user: cachedUser,
      );
      final cached = ProfilePackage.fromParts(
        critical: critical,
        extended: ProfileExtendedPackage(
          initialPosts: <CommunityPost>[_post(wallet: profileId)],
          fetchedAt: DateTime.now(),
        ),
      );
      for (final identity in <String>[profileId, accountId, wallet]) {
        final identityUser = cachedUser.copyWith(id: identity);
        ProfilePackageService.setCachedPackageForTesting(
          ProfilePackage.fromParts(
            critical: _critical(
              wallet: identity,
              title: 'Cached $identity',
              user: identityUser,
            ),
            extended: ProfileExtendedPackage(
              initialPosts: <CommunityPost>[_post(wallet: identity)],
              fetchedAt: DateTime.now(),
            ),
          ),
        );
      }
      ProfilePackageService.patchStats(profileId, <String, int>{'posts': 2});
      final persistedBeforeMiss =
          await AccountCacheStore.read('profile_critical_cache_v3');
      expect(persistedBeforeMiss, isA<Map>());
      expect((persistedBeforeMiss as Map).keys, contains(wallet));
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/profiles/$profileId') {
          return http.Response('{}', 404);
        }
        return http.Response('{}', 404);
      }));

      final refreshController = ProfilePackageController(
        walletAddress: profileId,
        username: 'ana',
        resolveFollowState: false,
      );
      await refreshController.refresh();
      expect(refreshController.user, isNull);
      for (final identity in <String>[profileId, accountId, wallet]) {
        expect(
            ProfilePackageService.getCachedCriticalPackage(identity), isNull);
        expect(
            ProfilePackageService.getCachedExtendedPackage(identity), isNull);
      }
      expect(
        await AccountCacheStore.read('profile_critical_cache_v3'),
        isNull,
      );
      refreshController.dispose();

      ProfilePackageService.clearMemoryCacheForTesting();
      for (final identity in <String>[accountId, wallet]) {
        final identityUser = cachedUser.copyWith(id: identity);
        ProfilePackageService.setCachedPackageForTesting(
          ProfilePackage.fromParts(
            critical: _critical(
              wallet: identity,
              title: 'Cached $identity',
              user: identityUser,
            ),
            extended: ProfileExtendedPackage(
              initialPosts: <CommunityPost>[_post(wallet: identity)],
              fetchedAt: DateTime.now(),
            ),
          ),
        );
      }
      ProfilePackageService.patchStats(wallet, <String, int>{'posts': 2});
      final persistedBeforePrefetch =
          await AccountCacheStore.read('profile_critical_cache_v3');
      expect(persistedBeforePrefetch, isA<Map>());
      expect((persistedBeforePrefetch as Map).keys, contains(wallet));
      ProfilePackagePrefetcher.resetForTesting();
      addTearDown(ProfilePackagePrefetcher.resetForTesting);
      BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('{}', 404)),
      );
      ProfilePackagePrefetcher.prefetchVisible(
        profileId,
        username: 'ana',
      );
      await Future<void>.delayed(const Duration(milliseconds: 350));
      for (final identity in <String>[profileId, accountId, wallet]) {
        expect(
            ProfilePackageService.getCachedCriticalPackage(identity), isNull);
        expect(
            ProfilePackageService.getCachedExtendedPackage(identity), isNull);
      }
      expect(
        await AccountCacheStore.read('profile_critical_cache_v3'),
        isNull,
      );

      ProfilePackageService.clearMemoryCacheForTesting();
      ProfilePackageService.setCachedPackageForTesting(cached);
      final readStarted = Completer<void>();
      final readGate = Completer<void>();
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/profiles/$profileId') {
          if (!readStarted.isCompleted) readStarted.complete();
          await readGate.future;
          return http.Response('{}', 404);
        }
        return http.Response('{}', 404);
      }));
      final backgroundController = ProfilePackageController(
        walletAddress: profileId,
        resolveFollowState: false,
      );
      await backgroundController.load(includeExtended: false);
      expect(backgroundController.user?.name, 'Cached Ana');
      await readStarted.future;
      readGate.complete();
      await Future<void>.delayed(Duration.zero);

      expect(backgroundController.user, isNull,
          reason: 'a held background 404 clears the visible profile');
      expect(backgroundController.criticalLoadNotFound, isTrue);
      expect(ProfilePackageService.getCachedCriticalPackage(profileId), isNull);
      expect(ProfilePackageService.getCachedExtendedPackage(profileId), isNull);
      backgroundController.dispose();

      ProfilePackageService.clearMemoryCacheForTesting();
      ProfilePackageService.setCachedPackageForTesting(cached);
      BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('{}', 503)),
      );
      final transientController = ProfilePackageController(
        walletAddress: profileId,
        initialPackage: cached,
        resolveFollowState: false,
      );
      await transientController.load(
        includeExtended: false,
        forceRefresh: true,
      );
      expect(transientController.user?.name, 'Cached Ana',
          reason: 'transient reads keep loaded profile content');
      expect(transientController.criticalLoadNotFound, isFalse);
      expect(
          ProfilePackageService.getCachedCriticalPackage(profileId), isNotNull);
      expect(
          ProfilePackageService.getCachedExtendedPackage(profileId), isNotNull);
      transientController.dispose();
    });

    test('a rate-limited profile is a transient failure, never not found',
        () async {
      const limitedWallet = 'profile_controller_rate_limited_wallet';
      BackendApiService().setHttpClient(MockClient((request) async {
        return http.Response('{"error":"Too many requests"}', 429);
      }));

      final outcome =
          await ProfilePackageService.loadPublicProfileCriticalOutcome(
        limitedWallet,
      );
      expect(
          outcome, isA<PublicEntityTransientFailure<ProfileCriticalPackage>>());

      final controller = ProfilePackageController(walletAddress: limitedWallet);
      await controller.load();
      expect(controller.criticalLoadFailedTransiently, isTrue);
      expect(controller.criticalLoadNotFound, isFalse,
          reason: 'a failed lookup is never the not-found answer');
      expect(controller.user, isNull);
      expect(controller.isLoadingCritical, isFalse);
      controller.dispose();
    });

    test('a sign-out retries once and settles the current answer', () async {
      const storage =
          MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(storage, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(storage, null));
      for (final secondReadFails in <bool>[false, true]) {
        await UserService.clearCache();
        ProfilePackageService.clearMemoryCacheForTesting();
        await AccountCacheStore.remove('profile_critical_cache_v3');
        final firstAnswer = Completer<void>();
        final secondAnswer = Completer<void>();
        final secondReadStarted = Completer<void>();
        var reads = 0;
        BackendApiService().setHttpClient(MockClient((request) async {
          if (request.url.queryParameters['source'] == 'orbit') {
            // The failed read's own second source, not another question.
            return http.Response('Unavailable', 503);
          }
          if (request.url.path.contains('/api/profiles/')) {
            reads++;
            if (reads == 1) await firstAnswer.future;
            if (reads == 2) {
              secondReadStarted.complete();
              if (secondReadFails) {
                await secondAnswer.future;
                return http.Response('Unavailable', 503);
              }
            }
          }
          return _mockProfilePackageResponse(
            request,
            wallet: wallet,
            achievementTitle: 'Backend Milestone',
          );
        }));
        final controller = ProfilePackageController(walletAddress: wallet);

        final load = controller.load(includeExtended: false);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(reads, 1);
        await BackendApiService().clearAuth();
        firstAnswer.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final retried = secondReadStarted.isCompleted;
        if (retried && secondReadFails) {
          expect(controller.isLoadingCritical, isTrue);
          expect(controller.postsLoading, isTrue);
          secondAnswer.complete();
        }
        await load;

        expect(retried, isTrue,
            reason: 'a changed session gets one current-scope read');
        expect(reads, 2);
        if (secondReadFails) {
          expect(controller.criticalLoadFailedTransiently, isTrue);
          expect(controller.criticalLoadNotFound, isFalse);
          expect(controller.user, isNull);
          expect(controller.isLoadingCritical, isFalse);
          expect(controller.postsLoading, isFalse);
        } else {
          expect(controller.criticalLoadFailedTransiently, isFalse);
          expect(controller.user?.id, wallet);
        }
        controller.dispose();
      }
    });

    test('a profile asked for by its id opens after its wallet was refreshed',
        () async {
      const id = '067b604c-3e37-4eb6-b140-f189fe546d3e';
      BackendApiService().setHttpClient(
          MockClient((request) async => _mockProfilePackageResponse(
                request,
                wallet: wallet,
                achievementTitle: 'Backend Milestone',
              )));
      ProfilePackageService.invalidate(wallet);
      final controller = ProfilePackageController(walletAddress: id);

      await controller.load(includeExtended: false);

      expect(controller.criticalLoadNotFound, isFalse);
      expect(controller.user?.id, wallet);
      controller.dispose();
    });

    for (final closed in [false, true]) {
      test(
          closed
              ? 'a page closed during the read asks nothing more'
              : 'a "not found" from before a change of the profile is asked again',
          () async {
        final firstAnswer = Completer<void>();
        var reads = 0;
        BackendApiService().setHttpClient(MockClient((request) async {
          if (request.url.path.contains('/api/profiles/')) {
            reads++;
            if (reads == 1) {
              await firstAnswer.future;
              return http.Response('{"error":"Not found"}', 404);
            }
          }
          return _mockProfilePackageResponse(
            request,
            wallet: wallet,
            achievementTitle: 'Backend Milestone',
          );
        }));
        final controller = ProfilePackageController(walletAddress: wallet);

        final load = controller.load(includeExtended: false);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(reads, 1);
        ProfilePackageService.invalidate(wallet);
        if (closed) controller.dispose();
        firstAnswer.complete();
        await load;

        if (closed) {
          expect(reads, 1);
          return;
        }
        expect(controller.criticalLoadNotFound, isFalse);
        expect(controller.user?.id, wallet);
        expect(reads, 2);
        controller.dispose();
      });
    }

    test('a missing profile (404) is not found, not a transient failure',
        () async {
      const missingWallet = 'profile_controller_missing_wallet';
      BackendApiService().setHttpClient(MockClient((request) async {
        return http.Response('{"error":"Not found"}', 404);
      }));

      final outcome =
          await ProfilePackageService.loadPublicProfileCriticalOutcome(
        missingWallet,
      );
      expect(outcome, isA<PublicEntityNotFound<ProfileCriticalPackage>>());

      final controller = ProfilePackageController(walletAddress: missingWallet);
      await controller.load();
      expect(controller.criticalLoadFailedTransiently, isFalse);
      // The answer resolves a pending takeover; it is not a failure.
      expect(controller.criticalLoadNotFound, isTrue);
      expect(controller.user, isNull);
      controller.dispose();
    });

    test('a prefetched transient failure reaches the controller as a failure',
        () async {
      final controller = ProfilePackageController(
        walletAddress: 'profile_controller_prefetch_wallet',
        initialCriticalPackageFuture:
            Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
          const PublicEntityTransientFailure<ProfileCriticalPackage>(
            statusCode: 429,
          ),
        ),
      );
      await controller.load();
      expect(controller.criticalLoadFailedTransiently, isTrue);
      expect(controller.user, isNull);
      expect(controller.isLoadingCritical, isFalse);
      controller.dispose();
    });

    test('a prefetched not-found answer reaches the controller as not found',
        () async {
      final controller = ProfilePackageController(
        walletAddress: 'profile_controller_prefetch_missing_wallet',
        initialCriticalPackageFuture:
            Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
          const PublicEntityNotFound<ProfileCriticalPackage>(),
        ),
      );
      await controller.load();
      expect(controller.criticalLoadNotFound, isTrue);
      expect(controller.criticalLoadFailedTransiently, isFalse);
      expect(controller.user, isNull);
      expect(controller.isLoadingCritical, isFalse);
      controller.dispose();
    });
  });
}

String _queuedFollowRecord(String actorWallet, String targetWallet) =>
    jsonEncode(<String, Object?>{
      'clientActionId': 'fake-follow-action',
      'walletAddress': actorWallet,
      'actionType': 'follow',
      'entityType': 'profile',
      'entityId': targetWallet,
      'createdAt': '2026-12-20T10:00:00.000Z',
      'payload': <String, Object?>{},
      'signature': 'fake-signature',
      'publicKey': actorWallet,
    });

ProfileCriticalPackage _critical({
  required String wallet,
  required String title,
  String? accountId,
  User? user,
}) {
  final definition = achievements.AchievementDefinition(
    code: 'backend_milestone',
    title: title,
    description: 'Backend-owned definition',
    category: 'community',
    rarity: 'rare',
    requiredCount: 1,
    kub8Reward: 4,
  );
  const progress = AchievementProgress(
    achievementId: 'backend_milestone',
    currentProgress: 1,
    isCompleted: true,
  );
  final resolvedUser = user ??
      User(
        id: wallet,
        userId: accountId,
        name: 'Controller Profile',
        username: 'controller.profile',
        bio: '',
        followersCount: 1,
        followingCount: 2,
        postsCount: 3,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined 5/2026',
        achievementProgress: const <AchievementProgress>[progress],
        achievementDefinitions: <achievements.AchievementDefinition>[
          definition
        ],
      );

  return ProfileCriticalPackage(
    user: resolvedUser,
    achievementProgress: const <AchievementProgress>[progress],
    achievementDefinitions: <achievements.AchievementDefinition>[definition],
    publicStats: const <String, int>{
      'posts': 3,
      'followers': 1,
      'following': 2,
    },
    fetchedAt: DateTime.now(),
    isComplete: true,
  );
}

CommunityPost _post({required String wallet, String id = 'post-1'}) {
  return CommunityPost(
    id: id,
    authorIdentityData: ProfileIdentityData.fromIdentityPayload(
      {
        'author': {
          'walletAddress': wallet,
          'displayName': 'Controller Profile',
        }
      },
      fallbackLabel: 'Unknown author',
    ),
    content: 'Post',
    timestamp: DateTime.now(),
  );
}

class _HeldSavedItemsRepository extends SavedItemsRepository {
  _HeldSavedItemsRepository({required this.started, required this.answer});

  final Completer<void> started;
  final Completer<Map<String, bool>> answer;

  @override
  Future<bool> hasBackendSession() async => true;

  @override
  Future<List<SavedItemRecord>> loadPendingSaves() async => const [];

  @override
  Future<Set<String>> loadPendingDeleteKeys() async => const {};

  @override
  Future<Map<String, bool>> getSavedBatchStatus(
    Iterable<SavedItemRecord> items,
  ) {
    if (!started.isCompleted) started.complete();
    return answer.future;
  }
}

class _DeferredStatsProvider extends StatsProvider {
  _DeferredStatsProvider({this.autoCompleteAfterFirst = false});

  final bool autoCompleteAfterFirst;
  final List<Completer<void>> _started = <Completer<void>>[
    Completer<void>(),
    Completer<void>(),
  ];
  final List<Completer<StatsSnapshot?>> _reads = <Completer<StatsSnapshot?>>[];

  Future<void> readStarted(int read) => _started[read - 1].future;

  void completeRead(int read, StatsSnapshot snapshot) {
    _reads[read - 1].complete(snapshot);
  }

  @override
  Future<StatsSnapshot?> ensureSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) {
    final read = Completer<StatsSnapshot?>();
    _reads.add(read);
    final index = _reads.length - 1;
    if (!_started[index].isCompleted) _started[index].complete();
    if (autoCompleteAfterFirst && index > 0) {
      return Future<StatsSnapshot?>.value(_statsSnapshot(entityId));
    }
    return read.future;
  }
}

StatsSnapshot _statsSnapshot(String entityId) => StatsSnapshot(
      entityType: 'user',
      entityId: entityId,
      scope: 'public',
      metrics: const <String>[
        'posts',
        'followers',
        'following',
        'authoredArtworks',
        'documentedArtworks',
      ],
      counters: const <String, int>{
        'posts': 900,
        'followers': 901,
        'following': 902,
        'authoredArtworks': 903,
        'documentedArtworks': 904,
      },
      generatedAt: DateTime.utc(2027, 1, 2),
    );

http.Response _mockProfilePackageResponse(
  http.Request request, {
  required String wallet,
  required String achievementTitle,
}) {
  final path = request.url.path;
  if (path.contains('/api/profiles/')) {
    return _jsonResponse(<String, Object?>{
      'data': <String, Object?>{
        'walletAddress': wallet,
        'username': 'controller.profile',
        'displayName': 'Controller Profile',
        'bio': 'Controller fixture.',
        'isArtist': false,
        'isInstitution': false,
        'createdAt': '2026-05-25T00:00:00.000Z',
      },
    });
  }

  if (path.contains('/api/community/follow/') && path.endsWith('/status')) {
    return _jsonResponse(<String, Object?>{
      'success': true,
      'isFollowing': false,
    });
  }

  if (path.contains('/api/achievements/users/')) {
    return _jsonResponse(<String, Object?>{
      'success': true,
      'definitions': <Map<String, Object?>>[
        <String, Object?>{
          'code': 'backend_milestone',
          'title': achievementTitle,
          'description': 'Backend-owned definition',
          'category': 'community',
          'rarity': 'rare',
          'requiredCount': 1,
          'kub8Reward': 4,
        },
      ],
      'progress': <Map<String, Object?>>[
        <String, Object?>{
          'achievementCode': 'backend_milestone',
          'currentProgress': 1,
          'requiredCount': 1,
          'isCompleted': true,
        },
      ],
      'unlocked': <Object?>[],
      'totalKub8Earned': 4,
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
          'publicStreetArtAdded': 2,
        },
      },
    });
  }

  if (path.contains('/api/community/posts')) {
    return _jsonResponse(<String, Object?>{'data': <Object?>[]});
  }

  return http.Response('Not found', 404);
}

Map<String, Object?> _postJson({
  required String id,
  required String authorUserId,
}) {
  return <String, Object?>{
    'id': id,
    'content': 'Post $id',
    'createdAt': '2026-05-25T00:00:00.000Z',
    'author': <String, Object?>{
      'userId': authorUserId,
      'displayName': 'Author $authorUserId',
    },
  };
}

Map<String, Object?> _walletPostJson({
  required String id,
  required String wallet,
}) {
  return <String, Object?>{
    'id': id,
    'content': 'Post $id',
    'createdAt': '2026-05-25T00:00:00.000Z',
    'author': <String, Object?>{
      'walletAddress': wallet,
      'displayName': 'Controller Profile',
    },
  };
}

http.Response _jsonResponse(Map<String, Object?> payload) {
  return http.Response(
    jsonEncode(payload),
    200,
    headers: const <String, String>{'content-type': 'application/json'},
  );
}
