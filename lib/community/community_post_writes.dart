import 'community_interactions.dart' show CommunityPost;

/// Shared by saved items and the Feed. A read may replace only fields that
/// have not been written since it was requested, including on a new copy.
class CommunityPostWrites {
  int _version = 0;
  int get version => _version;
  final _likes = <String, (int, bool, int)>{};
  final _saves = <String, (int, bool)>{};

  void like(CommunityPost post) {
    _likes[post.id] = (++_version, post.isLiked, post.likeCount);
  }

  void save(String id, bool saved) {
    _saves[id] = (++_version, saved);
  }

  bool savedSince(String id, int start) => (_saves[id]?.$1 ?? 0) > start;

  void protect(CommunityPost post, int start) {
    final like = _likes[post.id];
    if (like != null && like.$1 > start) {
      post.isLiked = like.$2;
      post.likeCount = like.$3;
    }
    final save = _saves[post.id];
    if (save != null && save.$1 > start) post.isBookmarked = save.$2;
  }

  void clear() {
    _likes.clear();
    _saves.clear();
  }
}
