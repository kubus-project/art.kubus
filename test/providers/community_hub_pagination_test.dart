import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

enum _ListKind { groups, groupPosts, artFeed }

class _ScriptedCommunityApi implements BackendApiService {
  _ScriptedCommunityApi(this.kind, this.pages);

  final _ListKind kind;
  final List<Object> pages;
  final List<int> requestedPages = <int>[];
  final List<int> requestedLimits = <int>[];
  final List<String?> requestedSearches = <String?>[];
  final List<int?> rawPageCounts = <int?>[];

  Future<T> _take<T>(_ListKind requestedKind, int page, int limit) async {
    requestedPages.add(page);
    requestedLimits.add(limit);
    if (requestedKind != kind) {
      throw StateError('Unexpected list request: $requestedKind');
    }
    if (pages.isEmpty) throw StateError('No page fixture remains');
    var response = pages.removeAt(0);
    if (response is Future) response = await response;
    if (response is Error) throw response;
    if (response is Exception) throw response;
    return response as T;
  }

  @override
  Future<List<CommunityGroupSummary>> listCommunityGroups({
    int page = 1,
    int limit = 20,
    String? search,
    void Function()? onDispatch,
  }) async {
    onDispatch?.call();
    requestedSearches.add(search);
    return _take<List<CommunityGroupSummary>>(_ListKind.groups, page, limit);
  }

  @override
  Future<List<CommunityPost>> getGroupPosts(
    String groupId, {
    void Function()? onDispatch,
    int page = 1,
    int limit = 50,
    void Function(int rawPageCount)? onRawPageCount,
  }) async {
    final posts =
        await _take<List<CommunityPost>>(_ListKind.groupPosts, page, limit);
    onRawPageCount?.call(
      page <= rawPageCounts.length
          ? rawPageCounts[page - 1] ?? posts.length
          : posts.length,
    );
    return posts;
  }

  @override
  Future<List<CommunityPost>> getCommunityArtFeed({
    required double latitude,
    required double longitude,
    double radiusKm = 3,
    int limit = 20,
    int page = 1,
    String sort = 'hybrid',
    bool includeGeneral = false,
    void Function(int rawPageCount)? onRawPageCount,
  }) async {
    final posts =
        await _take<List<CommunityPost>>(_ListKind.artFeed, page, limit);
    onRawPageCount?.call(
      page <= rawPageCounts.length
          ? rawPageCounts[page - 1] ?? posts.length
          : posts.length,
    );
    return posts;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CommunityHarness {
  const _CommunityHarness(this.kind, this.api, this.provider);

  final _ListKind kind;
  final _ScriptedCommunityApi api;
  final CommunityHubProvider provider;

  bool get hasMore => switch (kind) {
        _ListKind.groups => provider.hasMoreGroups,
        _ListKind.groupPosts => provider.groupPostsHasMore('group-1'),
        _ListKind.artFeed => provider.artFeedHasMore,
      };

  String? get error => switch (kind) {
        _ListKind.groups => provider.groupsError,
        _ListKind.groupPosts => provider.groupPostsError('group-1'),
        _ListKind.artFeed => provider.artFeedError,
      };

  Future<void> loadFirst() => switch (kind) {
        _ListKind.groups => provider.loadGroups(
            refresh: true,
            loadMore: false,
          ),
        _ListKind.groupPosts => provider.loadGroupPosts(
            'group-1',
            refresh: true,
            loadMore: false,
          ),
        _ListKind.artFeed => provider.loadArtFeed(
            latitude: 46,
            longitude: 14,
            refresh: true,
            loadMore: false,
          ),
      };

  Future<void> ensureLoaded() => switch (kind) {
        _ListKind.groups => provider.loadGroups(loadMore: false),
        _ListKind.groupPosts =>
          provider.loadGroupPosts('group-1', loadMore: false),
        _ListKind.artFeed => provider.loadArtFeed(
            latitude: 46,
            longitude: 14,
            loadMore: false,
          ),
      };

  Future<void> loadMore() => switch (kind) {
        _ListKind.groups => provider.loadGroups(loadMore: true),
        _ListKind.groupPosts =>
          provider.loadGroupPosts('group-1', loadMore: true),
        _ListKind.artFeed => provider.loadArtFeed(
            latitude: 46,
            longitude: 14,
            loadMore: true,
          ),
      };

  void dispose() => provider.dispose();
}

CommunityGroupSummary _group(String id) => CommunityGroupSummary(
      id: id,
      name: 'Group $id',
      isPublic: true,
      ownerWallet: 'owner',
      memberCount: 0,
      isMember: false,
      isOwner: false,
    );

CommunityPost _post(String id) => CommunityPost(
      id: id,
      content: 'Post $id',
      timestamp: DateTime.utc(2026, 12, 1),
    );

Object _fullPage(_ListKind kind, String prefix) => switch (kind) {
      _ListKind.groups => List<CommunityGroupSummary>.generate(
          20, (index) => _group('$prefix-$index')),
      _ListKind.groupPosts =>
        List<CommunityPost>.generate(30, (index) => _post('$prefix-$index')),
      _ListKind.artFeed =>
        List<CommunityPost>.generate(20, (index) => _post('$prefix-$index')),
    };

Object _shortPage(_ListKind kind) => switch (kind) {
      _ListKind.groups => <CommunityGroupSummary>[_group('short')],
      _ListKind.groupPosts || _ListKind.artFeed => <CommunityPost>[
          _post('short')
        ],
    };

_CommunityHarness _harness(_ListKind kind, List<Object> pages) {
  AccountIdentity.setAccountKey('account-a');
  final api = _ScriptedCommunityApi(kind, pages);
  final provider = CommunityHubProvider(apiService: api);
  return _CommunityHarness(kind, api, provider);
}

void main() {
  tearDown(AccountIdentity.resetForTesting);

  for (final kind in _ListKind.values) {
    group('${kind.name} pagination', () {
      test('an empty page ends paging even when totals are not supplied',
          () async {
        final firstPage = _fullPage(kind, 'first');
        final harness = _harness(kind, <Object>[firstPage, _empty(kind)]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        expect(harness.hasMore, isTrue);
        await harness.loadMore();
        await harness.loadMore();

        expect(harness.api.requestedPages, <int>[1, 2]);
        expect(harness.hasMore, isFalse);
      });

      test('a short page ends paging', () async {
        final shortCanEnd =
            kind == _ListKind.groups || kind == _ListKind.groupPosts;
        final harness = _harness(kind, <Object>[
          _shortPage(kind),
          _fullPage(kind, 'next'),
        ]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        expect(harness.hasMore, !shortCanEnd);
        await harness.loadMore();

        expect(
            harness.api.requestedPages, shortCanEnd ? <int>[1] : <int>[1, 2]);
      });

      test('a full page of rows already held ends paging', () async {
        final firstPage = _fullPage(kind, 'same');
        final harness = _harness(kind, <Object>[firstPage, firstPage]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        await harness.loadMore();
        await harness.loadMore();

        expect(harness.api.requestedPages, <int>[1, 2]);
        expect(harness.hasMore, isFalse);
      });

      test('a full page without a total can continue', () async {
        final harness = _harness(kind, <Object>[
          _fullPage(kind, 'first'),
          _empty(kind),
        ]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        expect(harness.hasMore, isTrue);
        await harness.loadMore();
        expect(harness.hasMore, isFalse);
      });

      test('a failed page remains retryable', () async {
        final harness = _harness(kind, <Object>[
          _fullPage(kind, 'first'),
          StateError('temporary page failure'),
          _empty(kind),
        ]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        await harness.loadMore();
        expect(harness.hasMore, isTrue);
        expect(harness.error, isNotNull);
        await harness.loadMore();
        expect(harness.hasMore, isFalse);

        expect(harness.api.requestedPages, <int>[1, 2, 2]);
      });

      test('refresh resets an ended page session', () async {
        final harness = _harness(kind, <Object>[
          _fullPage(kind, 'first'),
          _empty(kind),
          _fullPage(kind, 'refreshed'),
        ]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        await harness.loadMore();
        expect(harness.hasMore, isFalse);
        await harness.loadFirst();

        expect(harness.api.requestedPages, <int>[1, 2, 1]);
        expect(harness.hasMore, isTrue);
      });

      test('account changes reset the list session', () async {
        final harness = _harness(kind, <Object>[
          _fullPage(kind, 'first'),
          _empty(kind),
          _fullPage(kind, 'account-b'),
        ]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        await harness.loadMore();
        expect(harness.hasMore, isFalse);
        AccountIdentity.setAccountKey('account-b');
        await harness.loadFirst();

        expect(harness.api.requestedPages, <int>[1, 2, 1]);
        expect(harness.hasMore, isTrue);
      });

      if (kind == _ListKind.groups) {
        test('a search change starts a new group session', () async {
          final harness = _harness(kind, <Object>[
            _fullPage(kind, 'first'),
            _empty(kind),
            _fullPage(kind, 'search'),
          ]);
          addTearDown(harness.dispose);

          await harness.loadFirst();
          await harness.loadMore();
          expect(harness.hasMore, isFalse);
          await harness.provider.loadGroups(
            search: 'new search',
            loadMore: false,
          );

          expect(harness.api.requestedPages, <int>[1, 2, 1]);
          expect(harness.api.requestedSearches,
              <String?>[null, null, 'new search']);
          expect(harness.hasMore, isTrue);
        });
      }

      if (kind == _ListKind.artFeed) {
        test('a location filter change starts a new feed session', () async {
          final harness = _harness(kind, <Object>[
            _fullPage(kind, 'first'),
            _empty(kind),
            _fullPage(kind, 'new-location'),
          ]);
          addTearDown(harness.dispose);

          await harness.loadFirst();
          await harness.loadMore();
          expect(harness.hasMore, isFalse);
          await harness.provider.loadArtFeed(
            latitude: 47,
            longitude: 14,
            loadMore: false,
          );

          expect(harness.api.requestedPages, <int>[1, 2, 1]);
          expect(harness.hasMore, isTrue);
        });
      }

      test('ensure-loaded call during a first page does not request page two',
          () async {
        final firstPage = Completer<Object>();
        final harness = _harness(kind, <Object>[
          firstPage.future,
          _fullPage(kind, 'next'),
        ]);
        addTearDown(harness.dispose);

        final firstLoad = harness.loadFirst();
        await Future<void>.delayed(Duration.zero);
        final ensureLoadedDuringFirstPage = harness.ensureLoaded();
        expect(harness.api.requestedPages, <int>[1]);

        firstPage.complete(_fullPage(kind, 'first'));
        await Future.wait<void>(<Future<void>>[
          firstLoad,
          ensureLoadedDuringFirstPage,
        ]);

        expect(harness.api.requestedPages, <int>[1]);
        await harness.loadMore();
        expect(harness.api.requestedPages, <int>[1, 2]);
      });

      test('load more during a first page is remembered for page two',
          () async {
        final firstPage = Completer<Object>();
        final harness = _harness(kind, <Object>[
          firstPage.future,
          _fullPage(kind, 'next'),
        ]);
        addTearDown(harness.dispose);

        final firstLoad = harness.loadFirst();
        await Future<void>.delayed(Duration.zero);
        final loadMoreDuringFirstPage = harness.loadMore();
        expect(harness.api.requestedPages, <int>[1]);

        firstPage.complete(_fullPage(kind, 'first'));
        await Future.wait<void>(<Future<void>>[
          firstLoad,
          loadMoreDuringFirstPage,
        ]);

        expect(harness.api.requestedPages, <int>[1, 2]);
        expect(harness.hasMore, isTrue);
      });

      test('a pending load-more is dropped when the first page is empty',
          () async {
        final firstPage = Completer<Object>();
        final harness = _harness(kind, <Object>[
          firstPage.future,
          _fullPage(kind, 'must-not-load'),
        ]);
        addTearDown(harness.dispose);

        final firstLoad = harness.loadFirst();
        await Future<void>.delayed(Duration.zero);
        final loadMoreDuringFirstPage = harness.loadMore();
        firstPage.complete(_empty(kind));
        await Future.wait<void>(<Future<void>>[
          firstLoad,
          loadMoreDuringFirstPage,
        ]);

        expect(harness.api.requestedPages, <int>[1]);
        expect(harness.hasMore, isFalse);
      });

      test('overlapping load-more callers share one page result', () async {
        final secondPage = Completer<Object>();
        final harness = _harness(kind, <Object>[
          _fullPage(kind, 'first'),
          secondPage.future,
        ]);
        addTearDown(harness.dispose);
        await harness.loadFirst();

        var secondCallFinished = false;
        final firstCall = harness.loadMore();
        final overlappingCall = harness.loadMore().then((_) {
          secondCallFinished = true;
        });
        await Future<void>.delayed(Duration.zero);

        expect(secondCallFinished, isFalse);
        expect(harness.api.requestedPages, <int>[1, 2]);
        secondPage.complete(_fullPage(kind, 'second'));
        await Future.wait<void>(<Future<void>>[firstCall, overlappingCall]);
        expect(secondCallFinished, isTrue);
        expect(harness.hasMore, isTrue);
      });

      test('refresh drops a stale load-more response', () async {
        final stalePage = Completer<Object>();
        final harness = _harness(kind, <Object>[
          _fullPage(kind, 'first'),
          stalePage.future,
          _fullPage(kind, 'refreshed'),
          _fullPage(kind, 'next'),
        ]);
        addTearDown(harness.dispose);
        await harness.loadFirst();

        final staleLoad = harness.loadMore();
        await Future<void>.delayed(Duration.zero);
        await harness.loadFirst();
        stalePage.complete(_fullPage(kind, 'stale'));
        await staleLoad;

        final rows = switch (kind) {
          _ListKind.groups => harness.provider.groups.map((group) => group.id),
          _ListKind.groupPosts =>
            harness.provider.groupPosts('group-1').map((post) => post.id),
          _ListKind.artFeed =>
            harness.provider.artFeedPosts.map((post) => post.id),
        };
        final prefix = kind == _ListKind.groups ? 'refreshed' : 'refreshed';
        expect(rows, _expectedIds(kind, prefix));
        await harness.loadMore();
        expect(harness.api.requestedPages, <int>[1, 2, 1, 2]);
        expect(rows, isNot(contains('stale-0')));
      });
    });
  }

  test('group post paging uses the raw page size after transport filtering',
      () async {
    final harness = _harness(
      _ListKind.groupPosts,
      <Object>[
        List<CommunityPost>.generate(29, (index) => _post('kept-$index')),
        _empty(_ListKind.groupPosts),
      ],
    );
    harness.api.rawPageCounts.addAll(<int?>[30, 0]);
    addTearDown(harness.dispose);

    await harness.loadFirst();
    expect(harness.provider.groupPosts('group-1'), hasLength(29));
    expect(harness.hasMore, isTrue,
        reason: 'one dropped raw row does not make a full server page short');
    await harness.loadMore();

    expect(harness.api.requestedPages, <int>[1, 2]);
    expect(harness.hasMore, isFalse);
  });

  test('group posts skip a full ID-dropped page and show page two', () async {
    final harness = _harness(
      _ListKind.groupPosts,
      <Object>[
        _empty(_ListKind.groupPosts),
        <CommunityPost>[_post('group-page-two')],
      ],
    );
    harness.api.rawPageCounts.addAll(<int?>[30, 1]);
    addTearDown(harness.dispose);

    await harness.loadFirst();
    expect(harness.provider.groupPosts('group-1'), isEmpty);
    expect(harness.hasMore, isTrue);
    await harness.loadMore();

    expect(harness.api.requestedPages, <int>[1, 2]);
    expect(harness.api.requestedPages.toSet(), hasLength(2));
    expect(harness.provider.groupPosts('group-1').map((post) => post.id),
        <String>['group-page-two']);
  });

  test('three fully ID-dropped group pages stop before page four', () async {
    final harness = _harness(
      _ListKind.groupPosts,
      <Object>[
        _empty(_ListKind.groupPosts),
        _empty(_ListKind.groupPosts),
        _empty(_ListKind.groupPosts),
        _fullPage(_ListKind.groupPosts, 'must-not-load'),
      ],
    );
    harness.api.rawPageCounts.addAll(<int?>[30, 30, 30, 30]);
    addTearDown(harness.dispose);

    await harness.loadFirst();
    expect(harness.hasMore, isTrue);
    await harness.loadMore();
    expect(harness.hasMore, isTrue);
    await harness.loadMore();
    expect(harness.hasMore, isFalse);
    await harness.loadMore();

    expect(harness.api.requestedPages, <int>[1, 2, 3]);
    expect(harness.api.requestedPages.toSet(), hasLength(3));
  });

  test('a new group row resets the consecutive dropped-page bound', () async {
    final harness = _harness(
      _ListKind.groupPosts,
      <Object>[
        _empty(_ListKind.groupPosts),
        _empty(_ListKind.groupPosts),
        List<CommunityPost>.generate(
            30, (index) => _post('group-middle-$index')),
        _empty(_ListKind.groupPosts),
        <CommunityPost>[_post('group-after-reset')],
      ],
    );
    harness.api.rawPageCounts.addAll(<int?>[30, 30, 30, 30, 1]);
    addTearDown(harness.dispose);

    await harness.loadFirst();
    expect(harness.hasMore, isTrue);
    await harness.loadMore();
    expect(harness.hasMore, isTrue);
    await harness.loadMore();
    expect(harness.hasMore, isTrue);
    await harness.loadMore();
    expect(harness.hasMore, isTrue);
    await harness.loadMore();

    expect(harness.api.requestedPages, <int>[1, 2, 3, 4, 5]);
    expect(harness.api.requestedPages.toSet(), hasLength(5));
    expect(harness.provider.groupPosts('group-1').last.id, 'group-after-reset');
    expect(harness.hasMore, isFalse);
    await harness.loadMore();
    expect(harness.api.requestedPages, <int>[1, 2, 3, 4, 5]);
  });

  test('a read sent after its page closed reports to nobody', () async {
    final api = _LateDispatchApi();
    final provider = CommunityHubProvider(apiService: api);
    final read = provider.loadGroups(loadMore: false, refresh: true);
    provider.dispose();
    api.credentials.complete();
    await expectLater(read, completes);
  });

  test('art feed skips a full ID-dropped page and shows page two', () async {
    final harness = _harness(
      _ListKind.artFeed,
      <Object>[
        _empty(_ListKind.artFeed),
        <CommunityPost>[_post('art-page-two')],
      ],
    );
    harness.api.rawPageCounts.addAll(<int?>[20, 1]);
    addTearDown(harness.dispose);

    await harness.loadFirst();
    expect(harness.provider.artFeedPosts, isEmpty);
    expect(harness.hasMore, isTrue);
    await harness.loadMore();

    expect(harness.api.requestedPages, <int>[1, 2]);
    expect(harness.api.requestedPages.toSet(), hasLength(2));
    expect(harness.provider.artFeedPosts.map((post) => post.id),
        <String>['art-page-two']);
  });
}

/// The request is sent only once the held credentials have been read.
class _LateDispatchApi implements BackendApiService {
  final credentials = Completer<void>();

  @override
  Future<List<CommunityGroupSummary>> listCommunityGroups({
    int page = 1,
    int limit = 20,
    String? search,
    void Function()? onDispatch,
  }) async {
    await credentials.future;
    onDispatch?.call();
    return <CommunityGroupSummary>[];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Object _empty(_ListKind kind) => switch (kind) {
      _ListKind.groups => <CommunityGroupSummary>[],
      _ListKind.groupPosts || _ListKind.artFeed => <CommunityPost>[],
    };

Iterable<String> _expectedIds(_ListKind kind, String prefix) => switch (kind) {
      _ListKind.groups =>
        List<String>.generate(20, (index) => '$prefix-$index'),
      _ListKind.groupPosts || _ListKind.artFeed => List<String>.generate(
          kind == _ListKind.groupPosts ? 30 : 20, (index) => '$prefix-$index'),
    };
