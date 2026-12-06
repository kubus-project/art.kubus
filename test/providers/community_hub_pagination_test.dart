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

  T _take<T>(_ListKind requestedKind, int page) {
    requestedPages.add(page);
    if (requestedKind != kind) {
      throw StateError('Unexpected list request: $requestedKind');
    }
    if (pages.isEmpty) throw StateError('No page fixture remains');
    final response = pages.removeAt(0);
    if (response is Error) throw response;
    if (response is Exception) throw response;
    return response as T;
  }

  @override
  Future<List<CommunityGroupSummary>> listCommunityGroups({
    int page = 1,
    int limit = 20,
    String? search,
  }) async =>
      _take<List<CommunityGroupSummary>>(_ListKind.groups, page);

  @override
  Future<List<CommunityPost>> getGroupPosts(
    String groupId, {
    int page = 1,
    int limit = 50,
  }) async =>
      _take<List<CommunityPost>>(_ListKind.groupPosts, page);

  @override
  Future<List<CommunityPost>> getCommunityArtFeed({
    required double latitude,
    required double longitude,
    double radiusKm = 3,
    int limit = 20,
    int page = 1,
    String sort = 'hybrid',
    bool includeGeneral = false,
  }) async =>
      _take<List<CommunityPost>>(_ListKind.artFeed, page);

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
        _ListKind.groups => provider.loadGroups(refresh: true),
        _ListKind.groupPosts =>
          provider.loadGroupPosts('group-1', refresh: true),
        _ListKind.artFeed => provider.loadArtFeed(
            latitude: 46,
            longitude: 14,
            refresh: true,
          ),
      };

  Future<void> loadMore() => switch (kind) {
        _ListKind.groups => provider.loadGroups(),
        _ListKind.groupPosts => provider.loadGroupPosts('group-1'),
        _ListKind.artFeed => provider.loadArtFeed(
            latitude: 46,
            longitude: 14,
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
        final harness = _harness(kind, <Object>[_shortPage(kind)]);
        addTearDown(harness.dispose);

        await harness.loadFirst();
        expect(harness.hasMore, isFalse);
        await harness.loadMore();

        expect(harness.api.requestedPages, hasLength(1));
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
    });
  }
}

Object _empty(_ListKind kind) => switch (kind) {
      _ListKind.groups => <CommunityGroupSummary>[],
      _ListKind.groupPosts || _ListKind.artFeed => <CommunityPost>[],
    };
