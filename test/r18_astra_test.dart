import 'dart:async';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/community/community_timeline.dart';
import 'package:art_kubus/models/community_subject.dart';
import 'support/account_session_fixture.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CommunityPost row() => CommunityPost(
    id: 'p', content: 'P', timestamp: DateTime.utc(2026), likeCount: 7);

class Api implements BackendApiService {
  final flags = Completer<void>();
  final like = Completer<int>();
  final more = Completer<void>();
  final sent = Completer<void>();
  @override
  Future<int?> likePost(String postId) => like.future;
  @override
  Future<int?> likeComment(String commentId) async => 1;
  @override
  Future<List<Comment>> getComments(
          {required String postId,
          int page = 1,
          int limit = 50,
          bool allowSnapshot = true,
          void Function()? onSnapshot}) async =>
      [Comment(id: 'c', content: 'C', timestamp: DateTime.utc(2026))];
  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates(
      {void Function()? onDispatch,
      Iterable<String> postIds = const [],
      Iterable<String> commentIds = const [],
      Iterable<String> artworkIds = const []}) async {
    onDispatch?.call();
    if (!sent.isCompleted) sent.complete();
    await flags.future;
    return CommunityInteractionStateBatch(posts: {
      for (final id in postIds)
        id: CommunityEntityInteractionState(
            id: id, isLiked: groupCalls > 1, likeCount: 7, isBookmarked: false)
    }, comments: {
      for (final id in commentIds)
        id: CommunityEntityInteractionState(
            id: id,
            isLiked: AccountIdentity.accountKey == 'person',
            likeCount: AccountIdentity.accountKey == 'person' ? 1 : 0)
    });
  }

  @override
  Future<List<CommunityGroupSummary>> listCommunityGroups(
      {int page = 1,
      int limit = 20,
      String? search,
      void Function()? onDispatch}) async {
    onDispatch?.call();
    if (page > 1) await more.future;
    if (groupCalls > 0) {
      return [
        CommunityGroupSummary(
            id: 'g',
            name: 'River',
            isPublic: true,
            ownerWallet: '',
            memberCount: 1,
            isMember: AccountIdentity.accountKey.isNotEmpty,
            isOwner: false)
      ];
    }
    return List.generate(
        limit,
        (i) => CommunityGroupSummary(
            id: '$page-$i',
            name: 'Group',
            isPublic: true,
            ownerWallet: '',
            memberCount: 1,
            isMember: false,
            isOwner: false));
  }

  @override
  Future<CommunityGroupSummary?> joinCommunityGroup(String groupId) async =>
      null;
  int groupCalls = 0;
  bool published = false;
  @override
  Future<List<CommunityPost>> getGroupPosts(String groupId,
      {void Function()? onDispatch,
      int page = 1,
      int limit = 50,
      void Function(int rawPageCount)? onRawPageCount}) async {
    onDispatch?.call();
    final first = ++groupCalls == 1;
    final includeNew = published;
    if (!first) await more.future;
    final posts = [if (includeNew) fresh(), row()..isLiked = !first];
    onRawPageCount?.call(posts.length);
    return posts;
  }

  CommunityPost fresh() =>
      CommunityPost(id: 'new', content: 'New', timestamp: DateTime.utc(2026));
  @override
  Future<CommunityPost> createGroupPost(String groupId,
      {required String content,
      String? idempotencyKey,
      String? imageUrl,
      List<String>? mediaUrls,
      List<String>? mediaCids,
      String? artworkId,
      String? subjectType,
      String? subjectId,
      List<CommunitySubjectRef>? subjects,
      String? postType,
      String category = 'post',
      List<String>? tags,
      List<String>? mentions,
      CommunityLocation? location,
      String? locationName,
      double? locationLat,
      double? locationLng}) async {
    published = true;
    return fresh();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const posts = SavedItemType.communityPost;
SavedItemRecord saved(String id) =>
    SavedItemRecord(type: posts, id: id, savedAt: DateTime.utc(2026));

class Repo extends SavedItemsRepository {
  Repo(Api api) : super(api: api);
  final page = Completer<SavedItemsPage>();
  final sent = Completer<void>();
  final saving = Completer<void>();
  final release = Completer<void>();
  @override
  Future<bool> hasBackendSession() async => true;
  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}
  @override
  Future<List<SavedItemRecord>> loadPendingSaves() async => [];
  @override
  Future<Set<String>> loadPendingDeleteKeys() async => {};
  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    saving.complete();
    await release.future;
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {}
  @override
  Future<SavedItemsPage> loadBackendItems(
      {SavedItemType? type, int limit = 50, String? cursor}) async {
    if (cursor == null) {
      return SavedItemsPage(items: [saved('p'), saved('q')], nextCursor: 'two');
    }
    sent.complete();
    return page.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AccountIdentity.setAccountKey('');
  });
  tearDown(AccountIdentity.resetForTesting);
  test('an in-flight timeline read keeps a later local publication', () async {
    final api = Api();
    final i = CommunityInteractionsProvider(api: api);
    addTearDown(i.dispose);
    final t = CommunityTimeline(false);
    addTearDown(AccountSessionFixture.end);
    var reads = 0;
    Future<void> read() => t.read(i,
        sort: 'hybrid',
        changed: () {},
        mounted: () => true,
        prime: (_) {},
        fetch: ({
          required int page,
          required int limit,
          required void Function(int rawPageCount) onRawPageCount,
        }) async {
          reads++;
          if (reads > 1) await api.more.future;
          onRawPageCount(1);
          return [row()];
        });
    api.flags.complete();
    await read();
    expect(t.posts.single.id, 'p');
    AccountSessionFixture.start(
        accountId: '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f');
    final pending = read();
    await Future<void>.delayed(Duration.zero);
    final created = api.fresh();
    i.registerCreatedPost(created);
    t.posts = [created, ...t.posts];
    api.more.complete();
    await pending;
    expect(t.posts.map((p) => p.id), ['new', 'p']);
  });
  for (final publish in [true, false]) {
    test('group viewer replacement during publish=$publish', () async {
      final api = Api();
      final h = CommunityHubProvider(apiService: api);
      addTearDown(h.dispose);
      final i = CommunityInteractionsProvider(api: api);
      addTearDown(i.dispose);
      api.flags.complete();
      h.visibleGroupPosts('g', interactions: i);
      await Future<void>.delayed(Duration.zero);
      expect(h.groupPosts('g').single.isLiked, false);
      AccountIdentity.setAccountKey('person');
      h.visibleGroupPosts('g');
      await Future<void>.delayed(Duration.zero);
      expect(api.groupCalls, 2);
      expect(h.joinedGroups.single.id, 'g');
      if (publish) {
        await h.submitGroupPost('g', content: 'New');
      } else {
        h.removeGroupPost('g', 'p');
      }
      api.more.complete();
      await Future<void>.delayed(Duration.zero);
      h.visibleGroupPosts('g');
      await Future<void>.delayed(Duration.zero);
      final rows = h.groupPosts('g');
      if (publish) {
        expect(rows.map((p) => p.id), ['new', 'p']);
        expect(rows.last.isLiked, true);
      } else {
        expect(rows, isEmpty);
      }
    });
  }
  test('page 2 keeps a confirmed membership on page 1', () async {
    AccountIdentity.setAccountKey('person');
    final api = Api();
    final h = CommunityHubProvider(apiService: api);
    addTearDown(h.dispose);
    await h.loadGroups(loadMore: false);
    final second = h.loadGroups(loadMore: true);
    await h.joinGroup('1-19');
    expect(h.joinedGroups.single.id, '1-19');
    api.more.complete();
    await second;
    expect(h.groups.length, 40);
    expect(h.joinedGroups.map((g) => g.id), ['1-19']);
  });
  test('r20 1 sign-in clears the guest thread and reloads new account flags',
      () async {
    AccountIdentity.setAccountKey('');
    final api = Api();
    final c = CommunityCommentsProvider(api: api);
    addTearDown(c.dispose);
    await c.loadComments('p');
    expect(c.commentsForPost('p').single.isLiked, isFalse);
    AccountIdentity.setAccountKey('person');
    expect(c.commentsForPost('p'), isEmpty);
    final reload = c.loadComments('p');
    await api.sent.future;
    api.flags.complete();
    await reload;
    expect(c.commentsForPost('p').single.isLiked, isTrue);
    expect(c.commentsForPost('p').single.likeCount, 1);
  });
  for (final refuse in [true, false]) {
    test('replacement before like settles, refusal=$refuse', () async {
      final api = Api();
      final i = CommunityInteractionsProvider(api: api);
      addTearDown(i.dispose);
      final shown = row(), replacement = row();
      final read =
          i.refreshPostStates([replacement], force: true, since: i.version);
      await api.sent.future;
      final write = i.togglePostLike(shown);
      api.flags.complete();
      await read;
      if (refuse) {
        api.like.completeError(Exception('refused'));
        await expectLater(write, throwsException);
      } else {
        api.like.complete(10);
        await write;
      }
      expect((replacement.isLiked, replacement.likeCount),
          (shown.isLiked, shown.likeCount));
    });
  }
  test('replacement before save confirmation keeps the bookmark', () async {
    AccountIdentity.setAccountKey('person');
    final api = Api();
    final repo = Repo(api);
    final s = SavedItemsProvider(repository: repo);
    final i = CommunityInteractionsProvider(api: api);
    i.bindSavedItemsProvider(s);
    addTearDown(s.dispose);
    addTearDown(i.dispose);
    final replacement = row();
    final read =
        i.refreshPostStates([replacement], force: true, since: i.version);
    await api.sent.future;
    final write = s.setPostSaved('p', true);
    await repo.saving.future;
    api.flags.complete();
    await read;
    repo.release.complete();
    await write;
    expect(s.isPostSaved('p'), true);
    expect(replacement.isBookmarked, true);
  });
  test('load more saved posts while removing another post', () async {
    AccountIdentity.setAccountKey('person');
    final repo = Repo(Api());
    final s = SavedItemsProvider(repository: repo);
    addTearDown(s.dispose);
    await s.loadMore(posts);
    final next = s.loadMore(posts);
    await repo.sent.future;
    await s.setPostSaved('p', false);
    repo.page.complete(SavedItemsPage(items: [saved('r')]));
    expect(await next, true);
    expect(s.isPostSaved('p'), false);
    expect(s.isPostSaved('r'), true);
  });
}
