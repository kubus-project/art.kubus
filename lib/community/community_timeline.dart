import 'dart:async';

import 'package:flutter/foundation.dart';

import '../providers/community_interactions_provider.dart';
import '../services/backend_api_service.dart';
import '../services/block_list_service.dart';
import 'community_interactions.dart';

typedef CommunityTimelinePageFetcher = Future<List<CommunityPost>> Function({
  required int page,
  required int limit,
  required void Function(int rawPageCount) onRawPageCount,
});

const int _communityTimelinePageSize = 24;

typedef _TimelinePage = ({
  List<CommunityPost> posts,
  int rawPageCount,
});

/// One mounted timeline with one in-flight read at a time.
class CommunityTimeline {
  CommunityTimeline(
    this.following, {
    this.pageSize = _communityTimelinePageSize,
    this.allowMore = true,
  });

  final bool following;
  final int pageSize;
  final bool allowMore;
  List<CommunityPost> posts = [];
  String? error;
  Object? _request;
  Completer<void>? _requestCompletion;

  /// Whether the running request reads the first page: a second refresh joins
  /// it, while one asked for during paging runs after it.
  bool _readingFirstPage = false;
  bool _pendingFirstPageRead = false;
  DateTime? lastFetched;
  int _page = 0;
  bool hasMore = true;
  bool loadingMore = false;
  String? moreError;
  bool get loaded => lastFetched != null;
  bool get loading => _request != null && !loaded;

  /// Waits for current and queued first-page reads without asking for another.
  Future<void> waitForCurrentRead() async {
    while (_request != null) {
      final completion = _requestCompletion;
      if (completion == null) return;
      await completion.future;
    }
  }

  static bool isBlocked(CommunityPost post) {
    final blocks = BlockListService();
    bool authorIsBlocked(CommunityPost item) => blocks.currentlyBlocks(
          wallet: item.authorWallet,
          accountId: item.authorUserId,
        );

    if (authorIsBlocked(post)) return true;
    final type = (post.postType ?? '').trim().toLowerCase();
    final displaysOriginal = type == 'repost' ||
        (type == 'shared_post' && post.content.trim().isEmpty);
    return displaysOriginal &&
        post.originalPost != null &&
        authorIsBlocked(post.originalPost!);
  }

  int removeBlocked() {
    final before = posts.length;
    posts = posts.where((post) => !isBlocked(post)).toList();
    return before - posts.length;
  }

  void reset() {
    posts = [];
    _request = null;
    final requestCompletion = _requestCompletion;
    _requestCompletion = null;
    if (requestCompletion != null && !requestCompletion.isCompleted) {
      requestCompletion.complete();
    }
    lastFetched = null;
    _page = 0;
    hasMore = true;
    loadingMore = false;
    moreError = null;
    error = null;
    _pendingFirstPageRead = false;
  }

  void demand(
      CommunityInteractionsProvider owner, Future<void> Function() load) {
    owner.loadWhenMissing(
        () => _request == null && !loaded && error == null, load);
  }

  Future<void> read(
    CommunityInteractionsProvider owner, {
    required String sort,
    required VoidCallback changed,
    required bool Function() mounted,
    required void Function(List<CommunityPost>) prime,
    String? wallet,
    CommunityTimelinePageFetcher? fetch,
  }) async {
    final requestedSession = owner.session;
    while (_request != null) {
      final requestCompletion = _requestCompletion;
      if (requestCompletion == null) return;
      final joins = _readingFirstPage;
      if (joins) _pendingFirstPageRead = true;
      await requestCompletion.future;
      if (joins || !mounted() || requestedSession != owner.session) return;
    }
    final token = _request = Object();
    final requestCompletion = Completer<void>();
    _requestCompletion = requestCompletion;
    _readingFirstPage = true;
    final person = owner.session;
    final postIdsAtStart = posts.map((post) => post.id).toSet();
    bool current() => mounted() && person == owner.session && _request == token;
    error = null;
    moreError = null;
    loadingMore = false;
    changed();
    try {
      final api = BackendApiService();
      await api.ensureAuthLoaded(walletAddress: wallet);
      if (!current()) return;
      final blocked = await BlockListService().readBlockedWallets();
      if (!current()) return;
      final page = await _fetchPage(
        api,
        fetch: fetch,
        page: 1,
        sort: sort,
      );
      if (!current()) return;
      final next = page.posts
          .where((p) => !owner.isPostDeleted(p.id))
          .where((p) => !BlockListService.blocksAuthor(blocked,
              wallet: p.authorWallet, accountId: p.authorUserId))
          .toList();
      await owner.refreshPostStates(next);
      if (!current()) return;
      // A block can be confirmed while interaction counts are loading.
      next.removeWhere(isBlocked);
      final addedWhileReading = posts
          .where((post) => !postIdsAtStart.contains(post.id))
          .where((post) => !owner.isPostDeleted(post.id))
          .toList();
      final addedIds = addedWhileReading.map((post) => post.id).toSet();
      final combined = <CommunityPost>[
        ...addedWhileReading,
        ...next.where((post) => !addedIds.contains(post.id)),
      ];
      prime(combined);
      posts = combined;
      _page = 1;
      hasMore = allowMore && page.rawPageCount >= pageSize;
      lastFetched = DateTime.now();
      error = null;
      moreError = null;
    } catch (e) {
      if (current()) error = e.toString();
    } finally {
      if (_request == token) {
        _request = null;
        if (identical(_requestCompletion, requestCompletion)) {
          _requestCompletion = null;
        }
        if (!requestCompletion.isCompleted) requestCompletion.complete();
        final runPendingRead = _pendingFirstPageRead;
        _pendingFirstPageRead = false;
        if (mounted()) {
          if (person != owner.session) {
            // A read that crossed an account transition cannot publish its
            // rows. Clear the old person's copy, settle the loading state and
            // immediately read for the current owner.
            loadingMore = false;
            _reloadForCurrentSession(
              owner,
              sort: sort,
              changed: changed,
              mounted: mounted,
              prime: prime,
              fetch: fetch,
            );
          } else {
            changed();
            if (runPendingRead) {
              unawaited(read(
                owner,
                sort: sort,
                wallet: wallet,
                changed: changed,
                mounted: mounted,
                prime: prime,
                fetch: fetch,
              ));
            }
          }
        }
      }
    }
  }

  void _reloadForCurrentSession(
    CommunityInteractionsProvider owner, {
    required String sort,
    required VoidCallback changed,
    required bool Function() mounted,
    required void Function(List<CommunityPost>) prime,
    CommunityTimelinePageFetcher? fetch,
  }) {
    posts = [];
    lastFetched = null;
    _page = 0;
    hasMore = true;
    moreError = null;
    error = null;
    changed();
    unawaited(read(
      owner,
      sort: sort,
      wallet: null,
      changed: changed,
      mounted: mounted,
      prime: prime,
      fetch: fetch,
    ));
  }

  Future<void> loadMore(
    CommunityInteractionsProvider owner, {
    required String sort,
    required VoidCallback changed,
    required bool Function() mounted,
    required void Function(List<CommunityPost>) prime,
    String? wallet,
    CommunityTimelinePageFetcher? fetch,
  }) async {
    if (_request != null || !loaded || (!hasMore && moreError == null)) return;
    final token = _request = Object();
    _readingFirstPage = false;
    final requestCompletion = Completer<void>();
    _requestCompletion = requestCompletion;
    final person = owner.session;
    bool current() => mounted() && person == owner.session && _request == token;
    loadingMore = true;
    moreError = null;
    changed();
    try {
      final api = BackendApiService();
      await api.ensureAuthLoaded(walletAddress: wallet);
      if (!current()) return;
      for (var attempt = 0; attempt < 3; attempt++) {
        final nextPage = _page + 1;
        final blocked = await BlockListService().readBlockedWallets();
        if (!current()) return;
        final page = await _fetchPage(
          api,
          fetch: fetch,
          page: nextPage,
          sort: sort,
        );
        if (!current()) return;

        final existingIds = posts.map((post) => post.id).toSet();
        final pageIds = <String>{};
        final uniquePagePosts = page.posts
            .where((post) =>
                !existingIds.contains(post.id) && pageIds.add(post.id))
            .toList(growable: false);
        final pageHasMore = allowMore && page.rawPageCount >= pageSize;
        if (uniquePagePosts.isEmpty) {
          // Pins and newly ranked rows can leave a whole offset page with no
          // unseen posts. Advance quietly and try the next page, bounded to
          // three reads for one press.
          _page = nextPage;
          hasMore = pageHasMore;
          moreError = null;
          if (hasMore && attempt < 2) continue;
          return;
        }

        final next = uniquePagePosts
            .where((post) => !owner.isPostDeleted(post.id))
            .where((post) => !BlockListService.blocksAuthor(blocked,
                wallet: post.authorWallet, accountId: post.authorUserId))
            .toList();
        await owner.refreshPostStates(next);
        if (!current()) return;
        next.removeWhere(isBlocked);
        prime(next);
        posts = <CommunityPost>[...posts, ...next];
        _page = nextPage;
        hasMore = pageHasMore;
        moreError = null;
        return;
      }
    } catch (e) {
      if (current()) moreError = e.toString();
    } finally {
      if (_request == token) {
        _request = null;
        if (identical(_requestCompletion, requestCompletion)) {
          _requestCompletion = null;
        }
        if (!requestCompletion.isCompleted) requestCompletion.complete();
        loadingMore = false;
        if (mounted()) {
          if (person != owner.session) {
            _reloadForCurrentSession(
              owner,
              sort: sort,
              changed: changed,
              mounted: mounted,
              prime: prime,
              fetch: fetch,
            );
          } else {
            changed();
          }
        }
      }
    }
  }

  Future<_TimelinePage> _fetchPage(
    BackendApiService api, {
    required CommunityTimelinePageFetcher? fetch,
    required int page,
    required String sort,
  }) async {
    var rawPageCount = -1;
    void recordCount(int count) => rawPageCount = count;
    final rows = fetch != null
        ? await fetch(
            page: page,
            limit: pageSize,
            onRawPageCount: recordCount,
          )
        : await api.getCommunityPosts(
            page: page,
            limit: pageSize,
            followingOnly: following,
            surface: following ? 'following' : 'discover',
            sort: sort,
            onRawPageCount: recordCount,
          );
    return (
      posts: rows,
      rawPageCount: rawPageCount < 0 ? rows.length : rawPageCount,
    );
  }
}
