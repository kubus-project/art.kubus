import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/community/community_timeline.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountA = 'community-timeline-account-a';
const _accountB = 'community-timeline-account-b';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    AccountIdentity.setAccountKey('');
    BackendApiService()
      ..setHttpClient(
        MockClient((request) async {
          if (request.url.path == '/api/blocks') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'success': true,
                'data': <Object?>[],
                'hasMore': false,
              }),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{'posts': <Object?>{}},
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }),
      )
      ..setAuthTokenForTesting(null);
  });

  tearDown(() {
    AccountIdentity.setAccountKey('');
    BackendApiService().setAuthTokenForTesting(null);
  });

  test(
    'a feed read crossing an account switch reloads for the new owner',
    () async {
      AccountIdentity.setAccountKey(_accountA);
      final owner = CommunityInteractionsProvider();
      addTearDown(owner.dispose);
      final timeline = CommunityTimeline(false);
      final firstReadStarted = Completer<void>();
      final releaseFirstRead = Completer<void>();
      final secondReadFinished = Completer<void>();
      var reads = 0;

      final read = timeline.read(
        owner,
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
          onRawPageCount(1);
          if (reads == 1) {
            firstReadStarted.complete();
            await releaseFirstRead.future;
          } else if (reads == 2) {
            secondReadFinished.complete();
          }
          return <CommunityPost>[
            CommunityPost(
              id: 'new-owner-post',
              authorName: 'Ana',
              content: 'A new owner feed row.',
              timestamp: DateTime.utc(2026, 12, 12),
            ),
          ];
        },
      );

      await firstReadStarted.future;
      AccountIdentity.setAccountKey(_accountB);
      AccountIdentity.notifyListenersChanged();
      releaseFirstRead.complete();
      await secondReadFinished.future.timeout(const Duration(seconds: 2));
      await read;

      for (var round = 0; round < 100 && !timeline.loaded; round++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(reads, 2);
      expect(timeline.loaded, isTrue);
      expect(timeline.error, isNull);
      expect(timeline.posts.single.id, 'new-owner-post');
    },
  );

  test('removeBlocked drops reposts whose displayed original author is blocked',
      () async {
    const blockedAuthorId = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
    AccountIdentity.setAccountKey(_accountA);
    final blocks = BlockListService();
    blocks.setReadAccountSetOverrideForTesting(
      (_) async => <String>{blockedAuthorId},
    );
    addTearDown(() => blocks.setReadAccountSetOverrideForTesting(null));
    await blocks.readBlockedWallets();

    CommunityPost repost({String type = 'repost'}) => CommunityPost(
          id: 'repost-by-x-$type',
          authorId: 'reposter-x',
          authorName: 'X',
          content: '',
          postType: type,
          originalPost: CommunityPost(
            id: 'original-by-y',
            authorId: blockedAuthorId,
            authorName: 'Y',
            content: 'Words from Y',
            timestamp: DateTime.utc(2026, 12, 12),
          ),
          timestamp: DateTime.utc(2026, 12, 13),
        );

    final timeline = CommunityTimeline(false)
      ..posts = <CommunityPost>[
        repost(),
        repost(type: 'shared_post'),
      ];
    expect(timeline.removeBlocked(), 2);
    expect(timeline.posts, isEmpty);

    blocks.setReadAccountSetOverrideForTesting((_) async => <String>{});
    await blocks.readBlockedWallets();
    timeline.posts = <CommunityPost>[repost()];
    expect(timeline.removeBlocked(), 0);
    expect(timeline.posts.single.originalPost?.content, 'Words from Y');
  });

  test('removeBlocked follows whether a repost displays its original',
      () async {
    const blockedAuthorId = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
    AccountIdentity.setAccountKey(_accountA);
    final blocks = BlockListService();
    blocks.setReadAccountSetOverrideForTesting(
      (_) async => <String>{blockedAuthorId},
    );
    addTearDown(() => blocks.setReadAccountSetOverrideForTesting(null));
    await blocks.readBlockedWallets();

    CommunityPost repost(String type) => CommunityPost(
          id: 'repost-$type',
          authorId: 'reposter-x',
          authorName: 'X',
          content: 'X words of their own',
          postType: type,
          originalPost: CommunityPost(
            id: 'original-by-y',
            authorId: blockedAuthorId,
            authorName: 'Y',
            content: 'Words from Y',
            timestamp: DateTime.utc(2026, 12, 12),
          ),
          timestamp: DateTime.utc(2026, 12, 13),
        );

    final ownTextRepost = repost('repost');
    final ownTextSharedPost = repost('shared_post');
    final timeline = CommunityTimeline(false)
      ..posts = <CommunityPost>[ownTextRepost, ownTextSharedPost];

    expect(timeline.removeBlocked(), 1);
    expect(timeline.posts, <CommunityPost>[ownTextSharedPost]);
  });

  test(
    'a refresh requested during paging runs after the page settles',
    () async {
      final owner = CommunityInteractionsProvider();
      addTearDown(owner.dispose);
      final timeline = CommunityTimeline(false, pageSize: 2);
      final pageTwoStarted = Completer<void>();
      final releasePageTwo = Completer<void>();
      final refreshPageStarted = Completer<void>();
      final releaseRefreshPage = Completer<void>();
      final pages = <int>[];
      var firstPageReads = 0;

      Future<List<CommunityPost>> fetch({
        required int page,
        required int limit,
        required void Function(int rawPageCount) onRawPageCount,
      }) async {
        pages.add(page);
        if (page == 1) {
          firstPageReads++;
          onRawPageCount(2);
          if (firstPageReads > 1) {
            refreshPageStarted.complete();
            await releaseRefreshPage.future;
          }
          return <CommunityPost>[
            CommunityPost(
              id: 'post-a',
              authorName: 'Ana',
              content: firstPageReads == 1 ? 'Initial page' : 'Refreshed page',
              timestamp: DateTime.utc(2026, 12, 12),
            ),
            CommunityPost(
              id: 'post-b',
              authorName: 'Ana',
              content: 'Second page one row',
              timestamp: DateTime.utc(2026, 12, 11),
            ),
          ];
        }
        pageTwoStarted.complete();
        onRawPageCount(2);
        await releasePageTwo.future;
        return <CommunityPost>[
          CommunityPost(
            id: 'post-c',
            authorName: 'Ana',
            content: 'Older page row',
            timestamp: DateTime.utc(2026, 12, 10),
          ),
        ];
      }

      Future<void> read() => timeline.read(
            owner,
            sort: 'hybrid',
            changed: () {},
            mounted: () => true,
            prime: (_) {},
            fetch: fetch,
          );

      await read();
      final paging = timeline.loadMore(
        owner,
        sort: 'hybrid',
        changed: () {},
        mounted: () => true,
        prime: (_) {},
        fetch: fetch,
      );
      await pageTwoStarted.future;

      var refreshCompleted = false;
      final refresh = read().then((_) {
        refreshCompleted = true;
      });
      await Future<void>.delayed(Duration.zero);
      expect(pages, <int>[1, 2]);
      expect(refreshCompleted, isFalse);

      releasePageTwo.complete();
      await refreshPageStarted.future;
      expect(refreshCompleted, isFalse);
      releaseRefreshPage.complete();
      await Future.wait(<Future<void>>[paging, refresh]);

      expect(pages, <int>[1, 2, 1]);
      expect(refreshCompleted, isTrue);
      expect(
          timeline.posts.map((post) => post.id), <String>['post-a', 'post-b']);
      expect(timeline.posts.first.content, 'Refreshed page');
    },
  );

  test('two refreshes at once read the first page once', () async {
    final owner = CommunityInteractionsProvider();
    addTearDown(owner.dispose);
    final timeline = CommunityTimeline(false, pageSize: 2);
    final release = Completer<void>();
    var reads = 0;
    Future<void> read() => timeline.read(
          owner,
          sort: 'hybrid',
          changed: () {},
          mounted: () => true,
          prime: (_) {},
          fetch: (
              {required int page,
              required int limit,
              required void Function(int) onRawPageCount}) async {
            reads++;
            onRawPageCount(0);
            await release.future;
            return <CommunityPost>[];
          },
        );

    final first = read();
    var secondEnded = false;
    final second = read().then((_) => secondEnded = true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(secondEnded, isFalse);
    release.complete();
    await Future.wait(<Future<void>>[first, second]);
    expect(reads, 1);
  });

  test('a failed block read withholds the first timeline page until Retry',
      () async {
    AccountIdentity.setAccountKey(_accountA);
    var blockReads = 0;
    var storeWorks = false;
    BlockListService().setReadAccountSetOverrideForTesting((_) async {
      blockReads++;
      if (!storeWorks) throw StateError('store unavailable');
      return <String>{};
    });
    addTearDown(
        () => BlockListService().setReadAccountSetOverrideForTesting(null));
    final owner = CommunityInteractionsProvider();
    addTearDown(owner.dispose);
    final timeline = CommunityTimeline(false);
    var postReads = 0;

    Future<void> read() => timeline.read(
          owner,
          sort: 'hybrid',
          changed: () {},
          mounted: () => true,
          prime: (_) {},
          fetch: ({
            required int page,
            required int limit,
            required void Function(int rawPageCount) onRawPageCount,
          }) async {
            postReads++;
            onRawPageCount(1);
            return <CommunityPost>[
              CommunityPost(
                id: 'retry-community-post',
                authorName: 'Ana',
                content: 'Visible after retry',
                timestamp: DateTime.utc(2026, 12, 12),
              ),
            ];
          },
        );

    await read();
    expect(timeline.error, isNotNull);
    expect(timeline.posts, isEmpty);
    expect(postReads, 0,
        reason: 'the timeline page is not fetched before block-list success');

    final readsBeforeRetry = blockReads;
    storeWorks = true;
    await read();

    expect(blockReads, readsBeforeRetry + 1);
    expect(postReads, 1);
    expect(timeline.error, isNull);
    expect(timeline.posts.single.content, 'Visible after retry');
  });

  test(
    'Following skips repeated pages and stops quietly within three reads',
    () async {
      final owner = CommunityInteractionsProvider();
      addTearDown(owner.dispose);
      final timeline = CommunityTimeline(true, pageSize: 2);
      final pages = <int>[];
      final original = <CommunityPost>[
        CommunityPost(
          id: 'pinned-a',
          authorName: 'Ana',
          content: 'Pinned one',
          timestamp: DateTime.utc(2026, 12, 12),
        ),
        CommunityPost(
          id: 'pinned-b',
          authorName: 'Ana',
          content: 'Pinned two',
          timestamp: DateTime.utc(2026, 12, 11),
        ),
      ];
      Future<List<CommunityPost>> fetch({
        required int page,
        required int limit,
        required void Function(int rawPageCount) onRawPageCount,
      }) async {
        pages.add(page);
        if (page == 1) {
          onRawPageCount(2);
          return original;
        }
        if (page < 4) {
          onRawPageCount(2);
          return original;
        }
        onRawPageCount(0);
        return <CommunityPost>[];
      }

      await timeline.read(
        owner,
        sort: 'hybrid',
        changed: () {},
        mounted: () => true,
        prime: (_) {},
        fetch: fetch,
      );
      await timeline.loadMore(
        owner,
        sort: 'hybrid',
        changed: () {},
        mounted: () => true,
        prime: (_) {},
        fetch: fetch,
      );

      expect(pages, <int>[1, 2, 3, 4]);
      expect(timeline.posts.map((post) => post.id),
          <String>['pinned-a', 'pinned-b']);
      expect(timeline.hasMore, isFalse);
      expect(timeline.moreError, isNull);
    },
  );
}
