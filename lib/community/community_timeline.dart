import 'package:flutter/foundation.dart';

import '../providers/community_interactions_provider.dart';
import '../services/backend_api_service.dart';
import '../services/block_list_service.dart';
import 'community_interactions.dart';

/// One mounted timeline with one in-flight first-page read.
class CommunityTimeline {
  CommunityTimeline(this.following);
  final bool following;
  List<CommunityPost> posts = [];
  String? error;
  Object? _request;
  DateTime? lastFetched;
  bool get loaded => lastFetched != null;
  bool get loading => _request != null && !loaded;

  static bool isBlocked(CommunityPost post) => BlockListService()
      .currentlyBlocks(wallet: post.authorWallet, accountId: post.authorUserId);

  void removeBlocked() {
    posts = posts.where((post) => !isBlocked(post)).toList();
  }

  void reset() {
    posts = [];
    _request = null;
    lastFetched = null;
    error = null;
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
    Future<List<CommunityPost>> Function(bool quiet)? fetch,
    List<CommunityPost>? initialRows,
  }) async {
    if (_request != null) return;
    final token = _request = Object();
    final person = owner.session;
    bool current() => mounted() && person == owner.session && _request == token;
    error = null;
    changed();
    try {
      final api = BackendApiService();
      await api.ensureAuthLoaded(walletAddress: wallet);
      if (!current()) return;
      final rows = initialRows ??
          (fetch != null
              ? await fetch(false)
              : await api.getCommunityPosts(
                  page: 1,
                  limit: posts.length > 24 ? posts.length : 24,
                  followingOnly: following,
                  surface: following ? 'following' : 'discover',
                  sort: sort));
      if (!current()) return;
      final blocked = await BlockListService().loadBlockedWallets();
      if (!current()) return;
      final next = rows
          .where((p) => !owner.isPostDeleted(p.id))
          .where((p) => !BlockListService.blocksAuthor(blocked,
              wallet: p.authorWallet, accountId: p.authorUserId))
          .toList();
      await owner.refreshPostStates(next, force: true);
      if (!current()) return;
      // A block can be confirmed while interaction counts are loading.
      next.removeWhere(isBlocked);
      prime(next);
      posts = next;
      lastFetched = DateTime.now();
      error = null;
    } catch (e) {
      if (current()) error = e.toString();
    } finally {
      if (current()) {
        _request = null;
        changed();
      }
    }
  }
}
