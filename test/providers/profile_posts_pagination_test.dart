import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/achievements.dart' as achievements;
import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The controller asks for the posts of a real address only.
const String _wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

CommunityPost _post(String id) => CommunityPost(
      id: id,
      authorWallet: _wallet,
      content: 'Post $id',
      timestamp: DateTime.utc(2026, 12, 1),
    );

List<CommunityPost> _posts(String prefix, int count) =>
    List<CommunityPost>.generate(count, (index) => _post('$prefix-$index'));

class _RawProfilePostsPage {
  const _RawProfilePostsPage(this.posts, {required this.rawCount});

  final List<CommunityPost> posts;
  final int rawCount;
}

class _ProfilePostsApi implements BackendApiService {
  _ProfilePostsApi(this.responses);

  final List<Object> responses;
  final List<int> requestedPages = <int>[];

  @override
  Future<List<CommunityPost>> getCommunityPosts({
    int page = 1,
    int limit = 20,
    bool? arOnly,
    String? authorWallet,
    String? authorUserId,
    bool? followingOnly,
    String? surface,
    String? tag,
    String? sort,
    void Function(int rawPageCount)? onRawPageCount,
    bool publicOnly = false,
  }) async {
    requestedPages.add(page);
    if (responses.isEmpty) return <CommunityPost>[];
    var response = responses.removeAt(0);
    if (response is Future) response = await response;
    if (response is Error) throw response;
    if (response is Exception) throw response;
    if (response is _RawProfilePostsPage) {
      onRawPageCount?.call(response.rawCount);
      return response.posts;
    }
    final posts = response as List<CommunityPost>;
    onRawPageCount?.call(posts.length);
    return posts;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProfileCriticalPackage _criticalProfile({String wallet = _wallet}) {
  final user = User(
    id: wallet,
    name: 'Profile',
    username: 'profile',
    bio: '',
    followersCount: 0,
    followingCount: 0,
    postsCount: 40,
    isFollowing: false,
    isVerified: false,
    joinedDate: 'Joined 6/2026',
    achievementProgress: const <AchievementProgress>[],
    achievementDefinitions: const <achievements.AchievementDefinition>[],
  );
  return ProfileCriticalPackage(
    user: user,
    achievementProgress: const <AchievementProgress>[],
    achievementDefinitions: const <achievements.AchievementDefinition>[],
    publicStats: const <String, int>{'posts': 40},
    fetchedAt: DateTime.utc(2026, 12, 1),
    isComplete: true,
  );
}

ProfilePackageController _controller(List<Object> responses) {
  final controller = ProfilePackageController(
    walletAddress: _wallet,
    backendApiService: _ProfilePostsApi(responses),
  );
  controller.applyCritical(_criticalProfile());
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('an empty profile-post page ends paging despite a larger profile count',
      () async {
    final api = _ProfilePostsApi(<Object>[
      _posts('first', 20),
      <CommunityPost>[],
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1, 2]);
    expect(controller.isLastPage, isTrue);
  });

  test('a failed refresh preserves the posts that were already read', () async {
    final controller = _controller(<Object>[
      _posts('known', 3),
      StateError('temporary refresh failure'),
    ]);
    addTearDown(controller.dispose);

    await controller.loadPosts();
    expect(controller.postsReadSucceeded, isTrue);
    expect(controller.postsReadCount, 3);

    await controller.loadPosts();

    expect(controller.posts.map((post) => post.id), <String>[
      'known-0',
      'known-1',
      'known-2',
    ]);
    expect(controller.postsError, isNotNull);
    expect(controller.postsLoadFailed, isTrue);
    expect(controller.postsRefreshFailed, isTrue);
  });

  test('a failed further page is not a failed refresh', () async {
    final controller = _controller(<Object>[
      _posts('first', 20),
      StateError('temporary failure'),
    ]);
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();

    expect(controller.postsError, isNotNull);
    expect(controller.postsRefreshFailed, isFalse);
  });

  test('a full page is not the whole list, a short one is', () async {
    final controller = _controller(<Object>[
      _posts('first', 20),
      _posts('second', 5),
    ]);
    addTearDown(controller.dispose);

    await controller.loadPosts();
    expect(controller.postsReadAll, isFalse);
    await controller.loadMorePosts();
    expect(controller.postsReadCount, 25);
    expect(controller.postsReadAll, isTrue);
  });

  test('a successful empty read is recorded as empty', () async {
    final controller = _controller(<Object>[<CommunityPost>[]]);
    addTearDown(controller.dispose);

    await controller.loadPosts();

    expect(controller.postsReadSucceeded, isTrue);
    expect(controller.postsReadCount, 0);
    expect(controller.posts, isEmpty);
    expect(controller.postsError, isNull);
  });

  test('profile posts skip a full ID-dropped page and show page two', () async {
    final api = _ProfilePostsApi(<Object>[
      const _RawProfilePostsPage(<CommunityPost>[], rawCount: 20),
      _RawProfilePostsPage(<CommunityPost>[_post('profile-page-two')],
          rawCount: 20),
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    expect(controller.isLastPage, isFalse);
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1, 2]);
    expect(api.requestedPages.toSet(), hasLength(2));
    expect(
        controller.posts.map((post) => post.id), <String>['profile-page-two']);
  });

  test('profile load-more also advances past a fully ID-dropped page',
      () async {
    final api = _ProfilePostsApi(<Object>[
      _posts('profile-first', 20),
      const _RawProfilePostsPage(<CommunityPost>[], rawCount: 20),
      _RawProfilePostsPage(<CommunityPost>[_post('profile-page-three')],
          rawCount: 1),
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();
    expect(controller.isLastPage, isFalse);
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1, 2, 3]);
    expect(api.requestedPages.toSet(), hasLength(3));
    expect(controller.posts.last.id, 'profile-page-three');
  });

  test('a short profile-post page continues to the empty page', () async {
    final api =
        _ProfilePostsApi(<Object>[_posts('short', 4), <CommunityPost>[]]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    expect(controller.isLastPage, isFalse);
    await controller.loadMorePosts();
    expect(controller.isLastPage, isTrue);

    expect(api.requestedPages, <int>[1, 2]);
  });

  test('short full pages continue when the server serves fewer than asked',
      () async {
    final api = _ProfilePostsApi(<Object>[
      _posts('first', 10),
      _posts('second', 10),
      <CommunityPost>[],
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    expect(controller.isLastPage, isFalse);
    await controller.loadMorePosts();
    expect(controller.isLastPage, isFalse);
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1, 2, 3]);
    expect(controller.isLastPage, isTrue);
  });

  test('a profile-post page containing only rows already held ends paging',
      () async {
    final firstPage = _posts('same', 20);
    final api = _ProfilePostsApi(<Object>[firstPage, firstPage]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1, 2]);
    expect(controller.isLastPage, isTrue);
    expect(controller.posts, hasLength(20));
  });

  test('profile posts continue on a full page when no total is provided',
      () async {
    final controller = _controller(<Object>[_posts('full', 20)]);
    addTearDown(controller.dispose);

    await controller.loadPosts();

    expect(controller.isLastPage, isFalse);
  });

  test('a failed profile-post page keeps its page number for retry', () async {
    final api = _ProfilePostsApi(<Object>[
      _posts('first', 20),
      StateError('temporary page failure'),
      <CommunityPost>[],
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();
    expect(controller.isLastPage, isFalse);
    expect(controller.postsError, isNotNull);
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1, 2, 2]);
    expect(controller.isLastPage, isTrue);
  });

  test('refresh drops a stale profile-post page and requests page two again',
      () async {
    final stalePage = Completer<List<CommunityPost>>();
    final api = _ProfilePostsApi(<Object>[
      _posts('first', 20),
      stalePage.future,
      _posts('refreshed', 20),
      _posts('next', 20),
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    final staleLoad = controller.loadMorePosts();
    await Future<void>.delayed(Duration.zero);
    await controller.loadPosts();
    stalePage.complete(_posts('stale', 20));
    await staleLoad;

    expect(controller.loadingMore, isFalse);
    expect(controller.posts.map((post) => post.id),
        _posts('refreshed', 20).map((post) => post.id));
    await controller.loadMorePosts();
    expect(api.requestedPages, <int>[1, 2, 1, 2]);
    expect(controller.posts.map((post) => post.id), <String>[
      ...List<String>.generate(20, (index) => 'refreshed-$index'),
      ...List<String>.generate(20, (index) => 'next-$index'),
    ]);
  });

  test('load more during a first profile-post page runs when it lands',
      () async {
    final firstPage = Completer<List<CommunityPost>>();
    final api = _ProfilePostsApi(<Object>[
      firstPage.future,
      _posts('next', 20),
      <CommunityPost>[],
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    final firstLoad = controller.loadPosts();
    await Future<void>.delayed(Duration.zero);
    await controller.loadMorePosts();
    expect(api.requestedPages, <int>[1]);

    firstPage.complete(_posts('first', 20));
    await firstLoad;

    expect(api.requestedPages, <int>[1, 2]);
    expect(controller.posts, hasLength(40));
    expect(controller.posts.last.id, 'next-19');

    await controller.loadMorePosts();
    expect(api.requestedPages, <int>[1, 2, 3]);
  });

  test('load more during a profile-post refresh runs after refreshed page one',
      () async {
    final refreshedPage = Completer<List<CommunityPost>>();
    final api = _ProfilePostsApi(<Object>[
      _posts('first', 20),
      refreshedPage.future,
      _posts('next', 20),
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);
    await controller.loadPosts();

    final refresh = controller.loadPosts();
    await Future<void>.delayed(Duration.zero);
    final loadDuringRefresh = controller.loadMorePosts();
    expect(api.requestedPages, <int>[1, 1]);

    refreshedPage.complete(_posts('refreshed', 20));
    await Future.wait<void>(<Future<void>>[refresh, loadDuringRefresh]);

    expect(api.requestedPages, <int>[1, 1, 2]);
    expect(controller.posts, hasLength(40));
    expect(controller.posts.first.id, 'refreshed-0');
    expect(controller.posts.last.id, 'next-19');
    expect(controller.loadingMore, isFalse);
  });

  test('a pending profile-post load is dropped when page one is empty',
      () async {
    final firstPage = Completer<List<CommunityPost>>();
    final api = _ProfilePostsApi(<Object>[
      firstPage.future,
      _posts('must-not-load', 20),
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    final firstLoad = controller.loadPosts();
    await Future<void>.delayed(Duration.zero);
    await controller.loadMorePosts();
    firstPage.complete(<CommunityPost>[]);
    await firstLoad;

    expect(api.requestedPages, <int>[1]);
    expect(controller.isLastPage, isTrue);
  });

  test('overlapping profile-post load more calls share the in-flight page',
      () async {
    final secondPage = Completer<List<CommunityPost>>();
    final api =
        _ProfilePostsApi(<Object>[_posts('first', 20), secondPage.future]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);
    await controller.loadPosts();

    var secondCallFinished = false;
    final firstCall = controller.loadMorePosts();
    final overlappingCall = controller.loadMorePosts().then((_) {
      secondCallFinished = true;
    });
    await Future<void>.delayed(Duration.zero);

    expect(secondCallFinished, isFalse);
    expect(api.requestedPages, <int>[1, 2]);
    secondPage.complete(_posts('second', 20));
    await Future.wait<void>(<Future<void>>[firstCall, overlappingCall]);

    expect(secondCallFinished, isTrue);
    expect(controller.posts, hasLength(40));
  });

  test('refresh restarts profile posts after an empty page', () async {
    final api = _ProfilePostsApi(<Object>[
      _posts('first', 20),
      <CommunityPost>[],
      _posts('refreshed', 20),
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();
    expect(controller.isLastPage, isTrue);
    await controller.loadPosts();

    expect(api.requestedPages, <int>[1, 2, 1]);
    expect(controller.isLastPage, isFalse);
  });

  test('a profile identity change resets an ended posts session', () async {
    final api = _ProfilePostsApi(<Object>[
      _posts('first', 20),
      <CommunityPost>[],
      _posts('other-profile', 20),
    ]);
    final controller = ProfilePackageController(
      walletAddress: _wallet,
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();
    expect(controller.isLastPage, isTrue);
    controller.applyCritical(_criticalProfile(wallet: 'other-profile'));
    await controller.loadPosts();

    expect(api.requestedPages, <int>[1, 2, 1]);
    expect(controller.isLastPage, isFalse);
    expect(controller.posts.first.id, 'other-profile-0');
  });
}
