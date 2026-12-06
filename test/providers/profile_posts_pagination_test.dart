import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/achievements.dart' as achievements;
import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CommunityPost _post(String id) => CommunityPost(
      id: id,
      authorWallet: 'profile-wallet',
      content: 'Post $id',
      timestamp: DateTime.utc(2026, 12, 1),
    );

List<CommunityPost> _posts(String prefix, int count) =>
    List<CommunityPost>.generate(count, (index) => _post('$prefix-$index'));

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
  }) async {
    requestedPages.add(page);
    if (responses.isEmpty) return <CommunityPost>[];
    final response = responses.removeAt(0);
    if (response is Error) throw response;
    if (response is Exception) throw response;
    return response as List<CommunityPost>;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProfileCriticalPackage _criticalProfile() {
  final user = User(
    id: 'profile-wallet',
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
    walletAddress: 'profile-wallet',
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
      walletAddress: 'profile-wallet',
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    await controller.loadMorePosts();
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1, 2]);
    expect(controller.isLastPage, isTrue);
  });

  test('a short profile-post page ends paging', () async {
    final api = _ProfilePostsApi(<Object>[_posts('short', 4)]);
    final controller = ProfilePackageController(
      walletAddress: 'profile-wallet',
      backendApiService: api,
    )..applyCritical(_criticalProfile());
    addTearDown(controller.dispose);

    await controller.loadPosts();
    expect(controller.isLastPage, isTrue);
    await controller.loadMorePosts();

    expect(api.requestedPages, <int>[1]);
  });

  test('a profile-post page containing only rows already held ends paging',
      () async {
    final firstPage = _posts('same', 20);
    final api = _ProfilePostsApi(<Object>[firstPage, firstPage]);
    final controller = ProfilePackageController(
      walletAddress: 'profile-wallet',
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
      walletAddress: 'profile-wallet',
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
}
