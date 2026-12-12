import 'package:flutter/foundation.dart';

import '../providers/community_interactions_provider.dart';
import '../services/backend_api_service.dart';
import '../services/block_list_service.dart';
import 'community_interactions.dart';

/// One mounted timeline. Install a replacement only after its complete viewer
/// state is available. The old selection stays usable while refreshing.
class CommunityTimeline {
  CommunityTimeline(this.following);
  final bool following;
  List<CommunityPost> posts = [];
  String? error;
  int _revision = -1;
  Object? _request;
  DateTime? lastFetched;
  bool get loaded => lastFetched != null;
  bool get loading => _request != null && !loaded;

  void reset() {
    posts = [];
    _request = null;
    lastFetched = null;
    error = null;
    _revision = -1;
  }

  void demand(
      CommunityInteractionsProvider owner, Future<void> Function() load) {
    owner.loadWhenMissing(
        () => _request == null && _revision != owner.viewer, load);
  }

  Future<void> read(
    CommunityInteractionsProvider owner, {
    required String sort,
    required VoidCallback changed,
    required bool Function() mounted,
    required void Function(List<CommunityPost>) prime,
    String? wallet,
    Future<List<CommunityPost>> Function(bool quiet)? fetch,
  }) async {
    if (_request != null) return;
    final token = _request = Object();
    final person = owner.session;
    final start = owner.version;
    final quiet = loaded && _revision != owner.viewer;
    _revision = owner.viewer;
    bool current() => mounted() && person == owner.session && _request == token;
    if (!quiet) {
      error = null;
      changed();
    }
    try {
      final api = BackendApiService();
      await api.ensureAuthLoaded(walletAddress: wallet);
      if (!current()) return;
      _revision = owner.viewer;
      final rows = fetch != null
          ? await fetch(quiet)
          : await api.getCommunityPosts(
              page: 1,
              limit: posts.length > 24 ? posts.length : 24,
              followingOnly: following,
              surface: following ? 'following' : 'discover',
              sort: sort);
      if (!current() || _revision != owner.viewer) return;
      final blocked = await BlockListService().loadBlockedWallets();
      if (!current() || _revision != owner.viewer) return;
      final next = rows
          .where((p) => !BlockListService.blocksAuthor(blocked,
              wallet: p.authorWallet, accountId: p.authorUserId))
          .toList();
      await owner.refreshPostStates(next,
          force: true, since: start, strict: quiet);
      if (!current() || _revision != owner.viewer) return;
      prime(next);
      posts = next;
      lastFetched = DateTime.now();
      error = null;
    } catch (e) {
      if (current() && !quiet) error = e.toString();
    } finally {
      if (current()) {
        _request = null;
        changed();
      }
    }
  }
}
