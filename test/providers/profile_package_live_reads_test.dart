import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/profile_fixtures.dart';

const _wallet = ProfileFixtures.wallet;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Replies to single-post reads, by post id.
  late Map<String, Completer<http.Response>> posts;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('viewer-A');
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    posts = <String, Completer<http.Response>>{};
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(MockClient((request) {
      if (request.url.path == '/api/community/posts') {
        return Future.value(_json(<Object?>[_post('old')]));
      }
      final id = request.url.pathSegments.last;
      return (posts[id] ??= Completer<http.Response>()).future;
    }));
  });

  tearDown(() async {
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    await UserService.clearCache();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  void answer(String id) =>
      (posts[id] ??= Completer<http.Response>()).complete(_json(_post(id)));

  Future<ProfilePackageController> open(User user) async {
    final controller = ProfilePackageController(
      walletAddress: user.id,
      resolveFollowState: false,
    );
    controller.applyCritical(ProfileFixtures.critical(user: user));
    ProfilePackageService.setCachedCriticalPackageForTesting(
      controller.package!.critical,
    );
    await controller.loadPosts();
    return controller;
  }

  for (final change in <String>['page', 'person', 'viewer', 'posts']) {
    test('an incoming post is dropped once the $change has changed', () async {
      final target = ProfileFixtures.user(isFollowing: true, postsCount: 5);
      final controller = await open(target);
      final pending = controller.handleIncomingPostData(_event('new'));

      switch (change) {
        case 'page':
          controller.dispose();
        case 'person':
          controller.applyCritical(ProfileFixtures.critical(
            user: target.copyWith(
              userId: '0b6a5c1e-1111-4222-8333-944455556666',
            ),
          ));
        case 'viewer':
          AccountIdentity.setAccountKey('viewer-B');
        case 'posts':
          controller.resetPostsForViewerChange(publicOnly: true);
      }
      final next = target.copyWith(isFollowing: false, postsCount: 73);
      UserService.setUsersInCache(<User>[next]);
      ProfilePackageService.setCachedCriticalPackageForTesting(
        ProfileFixtures.critical(user: next),
      );

      answer('new');
      await pending;

      final cached = ProfilePackageService.getCachedCriticalPackage(_wallet)!;
      expect(cached.user.isFollowing, isFalse);
      expect(cached.user.postsCount, 73);
      expect(UserService.getCachedUser(_wallet)!.isFollowing, isFalse);
      expect(UserService.getCachedUser(_wallet)!.postsCount, 73);
      expect(controller.posts.map((post) => post.id), isNot(contains('new')));
      if (change != 'page') controller.dispose();
    });
  }

  test('a post delivered twice is one row and counts once', () async {
    final controller = await open(ProfileFixtures.user(postsCount: 83));
    final first = controller.handleIncomingPostData(_event('new'));
    final second = controller.handleIncomingPostData(_event('new'));

    answer('new');
    await Future.wait(<Future<void>>[first, second]);

    expect(controller.posts.map((post) => post.id), <String>['new', 'old']);
    expect(controller.user!.postsCount, 84);
    controller.dispose();
  });

  test('new posts add to the total, not to the number of rows read', () async {
    final controller = await open(ProfileFixtures.user(postsCount: 83));
    final first = controller.handleIncomingPostData(_event('one'));
    final second = controller.handleIncomingPostData(_event('two'));

    answer('two');
    await second;
    answer('one');
    await first;

    expect(controller.posts, hasLength(3));
    expect(controller.package!.publicStats['posts'], 85);
    final cached = ProfilePackageService.getCachedCriticalPackage(_wallet)!;
    expect(cached.publicStats['posts'], 85);
    expect(cached.user.postsCount, 85);
    controller.dispose();
  });

  test('a posts change keeps the follower count a follow has raised', () async {
    final controller = await open(ProfileFixtures.user(followersCount: 10));
    controller.patchStats(<String, int>{'followers': 10});

    controller.patchUser((user) => user.copyWith(followersCount: 11));
    controller.patchStats(<String, int>{'posts': 90});

    expect(controller.user!.followersCount, 11);
    expect(controller.package!.publicStats['followers'], 11);
    final cached = ProfilePackageService.getCachedCriticalPackage(_wallet)!;
    expect(cached.user.followersCount, 11);
    expect(cached.publicStats['followers'], 11);
    controller.dispose();
  });

  test('a cached follow change reaches both counts', () {
    ProfilePackageService.setCachedCriticalPackageForTesting(
      ProfileFixtures.critical(
        user: ProfileFixtures.user(followersCount: 10),
      ).copyWith(publicStats: <String, int>{'followers': 10}),
    );

    ProfilePackageService.patchUser(
      _wallet,
      (user) => user.copyWith(followersCount: 11),
    );
    ProfilePackageService.patchStats(_wallet, <String, int>{'posts': 90});

    final cached = ProfilePackageService.getCachedCriticalPackage(_wallet)!;
    expect(cached.user.followersCount, 11);
    expect(cached.publicStats['followers'], 11);
  });

  test('a follow settled during the second read keeps its people counts',
      () async {
    final stats = _HeldStats();
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      followMutation: (target, _) async => UserFollowMutationResult(
        isFollowing: true,
        targetWallet: target.id,
        followersCount: 11,
        hasCanonicalPayload: true,
      ),
    );
    controller.applyCritical(ProfileFixtures.critical(
      user: ProfileFixtures.user(followersCount: 10),
    ));

    final pending = controller.loadStats(statsProvider: stats);
    stats.answer(0, <String, int>{'followers': 10, 'posts': 50});
    await pumpEventQueue();
    await controller.toggleFollow();
    stats.answer(1, const <String, int>{});
    await pending;

    expect(controller.user!.followersCount, 11);
    expect(controller.user!.postsCount, 50);
    controller.dispose();
    stats.dispose();
  });

  test('a status read alone does not keep older people counts', () async {
    final stats = _HeldStats();
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      followStateResolver: (_) async => true,
    );
    controller.applyCritical(ProfileFixtures.critical(
      user: ProfileFixtures.user(followersCount: 10),
    ));

    final pending = controller.loadStats(statsProvider: stats);
    stats.answer(0, <String, int>{'followers': 25, 'following': 7});
    await pumpEventQueue();
    await controller.refreshFollowStateFromServer();
    stats.answer(1, const <String, int>{});
    await pending;

    expect(controller.user!.isFollowing, isTrue);
    expect(controller.user!.followersCount, 25);
    expect(controller.user!.followingCount, 7);
    controller.dispose();
    stats.dispose();
  });

  test('a changed follow status leaves newer stored counts alone', () async {
    final controller = await open(ProfileFixtures.user(followersCount: 10));
    ProfilePackageService.patchStats(_wallet, <String, int>{'followers': 25});

    controller.patchUser((user) => user.copyWith(isFollowing: true));

    final cached = ProfilePackageService.getCachedCriticalPackage(_wallet)!;
    expect(cached.user.isFollowing, isTrue);
    expect(cached.user.followersCount, 25);
    expect(cached.publicStats['followers'], 25);
    controller.dispose();
  });

  test('an incoming post keeps the stored works', () async {
    final controller = await open(ProfileFixtures.user());
    ProfilePackageService.setCachedExtendedPackageForTesting(
      _wallet,
      ProfileExtendedPackage(
        artistCollections: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'collection'},
        ],
        fetchedAt: DateTime.utc(2027, 1, 2),
      ),
    );

    final incoming = controller.handleIncomingPostData(_event('new'));
    answer('new');
    await incoming;

    final cached = ProfilePackageService.getCachedExtendedPackage(_wallet)!;
    expect(cached.artistCollections, hasLength(1));
    expect(cached.initialPosts!.map((post) => post.id), <String>['new', 'old']);
    controller.dispose();
  });

  test('posts alone do not stand in for a whole package', () async {
    final controller = await open(ProfileFixtures.user());

    expect(ProfilePackageService.getCachedExtendedPackage(_wallet), isNull);
    controller.dispose();
  });
}

class _HeldStats extends StatsProvider {
  final List<Completer<StatsSnapshot?>> _reads = <Completer<StatsSnapshot?>>[];

  void answer(int read, Map<String, int> counters) =>
      _reads[read].complete(StatsSnapshot(
        entityType: 'user',
        entityId: _wallet,
        scope: 'public',
        metrics: counters.keys.toList(),
        counters: counters,
        generatedAt: DateTime.utc(2027, 1, 2),
      ));

  @override
  Future<StatsSnapshot?> ensureSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) {
    _reads.add(Completer<StatsSnapshot?>());
    return _reads.last.future;
  }
}

Map<String, dynamic> _event(String id) =>
    <String, dynamic>{'id': id, 'walletAddress': _wallet};

Map<String, Object?> _post(String id) => <String, Object?>{
      'id': id,
      'content': 'Post $id',
      'createdAt': '2027-01-01T00:00:00.000Z',
      'author': <String, Object?>{'walletAddress': _wallet},
    };

http.Response _json(Object? data) => http.Response(
      jsonEncode(<String, Object?>{'success': true, 'data': data}),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
