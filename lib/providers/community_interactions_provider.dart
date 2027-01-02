import 'dart:async';

import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart';
import '../models/community_subject.dart';
import 'community_session.dart';
import 'saved_items_provider.dart';
import '../services/backend_api_service.dart';
import '../services/profile_package_mutation_tracker.dart';
import '../services/user_action_logger.dart';

typedef CommunityPostNormalizer = CommunityPost Function(CommunityPost post);

class CommunityInteractionsProvider extends CommunitySession {
  CommunityInteractionsProvider({BackendApiService? api})
      : _api = api ?? BackendApiService();

  static const Duration _likeListTtl = Duration(minutes: 2);

  final BackendApiService _api;
  int get version => 0;

  /// The like on its way per post id, with the count it started from.
  final _pendingLikes = <String, (CommunityPost, int)>{};
  final Map<String, CommunityEntityInteractionState> _postStates = {};
  final Map<String, int> _postStateWrites = {};
  final Map<String, List<WeakReference<CommunityPost>>> _postCopies = {};
  SavedItemsProvider? _savedItems;
  final Set<String> _deletedPostIds = {};

  final Map<String, Future<List<CommunityLikeUser>>> _postLikeFutures = {};
  final Map<String, List<CommunityLikeUser>> _postLikeUsers = {};
  final Map<String, DateTime> _postLikeFetchedAt = {};

  final Map<String, Future<List<CommunityLikeUser>>> _commentLikeFutures = {};
  final Map<String, List<CommunityLikeUser>> _commentLikeUsers = {};
  final Map<String, DateTime> _commentLikeFetchedAt = {};
  final _commentLikesUnderWay = <String>{};

  CommunityEntityInteractionState? cachedPostState(String postId) =>
      _postStates[postId];

  void bindSavedItemsProvider(SavedItemsProvider savedItems) {
    if (isDisposed) return;
    if (identical(_savedItems, savedItems)) return;
    _savedItems?.onCommunityPostSaved = null;
    _savedItems = savedItems;
    savedItems.onCommunityPostSaved = recordPostBookmark;
  }

  void recordPostBookmark(String postId, bool isSaved) {
    if (isDisposed) return;
    if (isPostDeleted(postId)) return;
    _postStateWrites[postId] = (_postStateWrites[postId] ?? 0) + 1;
    for (final copy in _copiesOf(postId)) {
      copy.isBookmarked = isSaved;
    }
    final latest = _postStates[postId];
    if (latest != null) {
      _postStates[postId] = CommunityEntityInteractionState(
        id: postId,
        isLiked: latest.isLiked,
        likeCount: latest.likeCount,
        commentCount: latest.commentCount,
        isBookmarked: isSaved,
      );
    }
    notifyListeners();
  }

  bool isPostDeleted(String postId) => _deletedPostIds.contains(postId);

  /// The copies of a post some page still holds. A replaced row is let go.
  Iterable<CommunityPost> _copiesOf(String postId) {
    final copies = _postCopies[postId];
    if (copies == null) return const <CommunityPost>[];
    copies.removeWhere((copy) => copy.target == null);
    return copies.map((copy) => copy.target).nonNulls;
  }

  @visibleForTesting
  int heldPostCopies(String postId) => _copiesOf(postId).length;

  List<CommunityPost> withoutDeletedPosts(Iterable<CommunityPost> posts) =>
      posts.where((post) => !isPostDeleted(post.id)).toList(growable: false);

  void markPostDeleted(String postId) {
    if (isDisposed) return;
    if (postId.isEmpty || !_deletedPostIds.add(postId)) return;
    _forgetPostState(postId);
    _postCopies.remove(postId);
    notifyListeners();
  }

  @visibleForTesting
  List<CommunityLikeUser>? cachedPostLikes(String postId) =>
      _postLikeUsers[postId];

  @visibleForTesting
  List<CommunityLikeUser>? cachedCommentLikes(String commentId) =>
      _commentLikeUsers[commentId];

  @override
  void dispose() {
    if (_savedItems?.onCommunityPostSaved == recordPostBookmark) {
      _savedItems?.onCommunityPostSaved = null;
    }
    clearAccount();
    super.dispose();
  }

  void applyServerPostState(CommunityPost post) {
    if (isDisposed) return;
    _postStateWrites[post.id] = (_postStateWrites[post.id] ?? 0) + 1;
    _cache(post);
  }

  void _cache(CommunityPost post) {
    _postStates[post.id] = CommunityEntityInteractionState(
      id: post.id,
      isLiked: post.isLiked,
      likeCount: post.likeCount,
      commentCount: post.commentCount,
      isBookmarked: post.isBookmarked,
    );
  }

  void hydratePostsFromServer(List<CommunityPost> posts) {
    if (isDisposed) return;
    if (posts.isEmpty) return;
    for (final post in posts) {
      _cache(post);
    }
  }

  Future<CommunityPost> createCommunityPost({
    required String content,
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
    double? locationLng,
    CommunityPostNormalizer? normalizePost,
  }) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final fence = CommunitySessionFence(this);
    final created = await _api.createCommunityPost(
      content: content,
      idempotencyKey: idempotencyKey,
      imageUrl: imageUrl,
      mediaUrls: mediaUrls,
      mediaCids: mediaCids,
      artworkId: artworkId,
      subjectType: subjectType,
      subjectId: subjectId,
      subjects: subjects,
      postType: postType,
      category: category,
      tags: tags,
      mentions: mentions,
      location: location,
      locationName: locationName,
      locationLat: locationLat,
      locationLng: locationLng,
    );
    fence.throwIfStale();
    final resolved = normalizePost?.call(created) ?? created;
    registerCreatedPost(resolved);
    return resolved;
  }

  Future<CommunityPost> createRepost({
    required CommunityPost originalPost,
    String? content,
  }) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final fence = CommunitySessionFence(this);
    final trimmedContent = content?.trim();
    final created = await _api.createRepost(
      originalPostId: originalPost.id,
      content: trimmedContent != null && trimmedContent.isNotEmpty
          ? trimmedContent
          : null,
    );
    fence.throwIfStale();

    originalPost.shareCount =
        (originalPost.shareCount + 1).clamp(0, 1 << 30).toInt();
    _cache(originalPost);
    registerCreatedPost(created, notify: false);
    ProfilePackageMutationTracker.postUpdated(post: originalPost);
    _trackRepostCreated(
      originalPostId: originalPost.id,
      hasComment: trimmedContent != null && trimmedContent.isNotEmpty,
    );
    notifyListeners();
    return created;
  }

  Future<void> deleteRepost(CommunityPost repost) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final fence = CommunitySessionFence(this);
    await _api.deleteRepost(repost.id);
    fence.throwIfStale();
    markPostDeleted(repost.id);
    ProfilePackageMutationTracker.postDeleted(
      authorWallet: repost.authorWallet ?? repost.authorId,
    );
    _trackRepostDeleted(repost);
    notifyListeners();
  }

  Future<void> deleteCommunityPost(CommunityPost post) async {
    if (isDisposed) throw const CommunitySessionChanged();
    final fence = CommunitySessionFence(this);
    await _api.deleteCommunityPost(post.id);
    fence.throwIfStale();
    markPostDeleted(post.id);
    ProfilePackageMutationTracker.postDeleted(
      authorWallet: post.authorWallet ?? post.authorId,
    );
    notifyListeners();
  }

  void registerCreatedPost(CommunityPost post, {bool notify = true}) {
    if (isDisposed) return;
    _cache(post);
    ProfilePackageMutationTracker.postCreated(
      post: post,
      achievementResult: post.achievementResult,
    );
    if (notify) notifyListeners();
  }

  Future<void> refreshPostStates(
    Iterable<CommunityPost> posts, {
    int? since,
    bool strict = false,
    void Function()? onDispatch,
  }) async {
    if (isDisposed) return;
    final targets = posts
        .where((post) => post.id.trim().isNotEmpty && !isPostDeleted(post.id))
        .toList();
    if (targets.isEmpty) return;
    final person = session;
    final writeVersions = {
      for (final post in targets) post.id: _postStateWrites[post.id] ?? 0,
    };
    for (final post in targets) {
      if (!_copiesOf(post.id).contains(post)) {
        (_postCopies[post.id] ??= []).add(WeakReference(post));
      }
    }
    final states = <String, CommunityEntityInteractionState>{};
    try {
      for (var i = 0; i < targets.length; i += 100) {
        final batch = await _api.getCommunityInteractionStates(
            postIds: targets.skip(i).take(100).map((p) => p.id),
            onDispatch: () {
              if (i == 0 && person == session) onDispatch?.call();
            });
        if (person != session) return;
        states.addAll(batch.posts);
      }
      for (final post in targets) {
        if (isPostDeleted(post.id)) continue;
        final state = states[post.id];
        final latest = _postStates[post.id];
        final pendingLike = _pendingLikes[post.id]?.$1;
        if ((_postStateWrites[post.id] ?? 0) != writeVersions[post.id] &&
            latest != null) {
          post
            ..isLiked = latest.isLiked
            ..likeCount = latest.likeCount ?? post.likeCount
            ..commentCount = latest.commentCount ?? post.commentCount
            ..isBookmarked = latest.isBookmarked ?? post.isBookmarked;
        } else if (state != null) {
          if (pendingLike != null) {
            post
              ..isLiked = pendingLike.isLiked
              ..likeCount = pendingLike.likeCount;
          } else {
            post.isLiked = state.isLiked;
            post.likeCount = state.likeCount ?? post.likeCount;
          }
          post.commentCount = state.commentCount ?? post.commentCount;
          post.isBookmarked = state.isBookmarked ?? post.isBookmarked;
        }
        _cache(post);
      }
      if (states.isNotEmpty) notifyListeners();
    } catch (e) {
      if (strict) rethrow;
      if (person != session) return;
      if (kDebugMode) {
        debugPrint('CommunityInteractionsProvider.refreshPostStates: $e');
      }
    }
  }

  /// A like of this post is on its way; a second press waits for its answer.
  bool isPostLikeUnderWay(String postId) => _pendingLikes.containsKey(postId);

  Future<bool> togglePostLike(CommunityPost post) async {
    if (isDisposed || isPostLikeUnderWay(post.id)) return false;
    final requestEpoch = session;
    final previousLiked = post.isLiked;
    final previousCount = post.likeCount;
    _pendingLikes[post.id] = (post, previousCount);

    post.isLiked = !previousLiked;
    post.likeCount =
        (post.likeCount + (post.isLiked ? 1 : -1)).clamp(0, 1 << 30).toInt();
    applyServerPostState(post);
    notifyListeners();

    try {
      final updatedCount = post.isLiked
          ? await _api.likePost(post.id)
          : await _api.unlikePost(post.id);
      if (requestEpoch != session) return false;
      if (updatedCount != null && post.likeCount != updatedCount) {
        post.likeCount = updatedCount;
      }
      _publishLike(post);
      ProfilePackageMutationTracker.postUpdated(post: post);
      _postLikeFetchedAt.remove(post.id);
      _postLikeUsers.remove(post.id);
      notifyListeners();
      if (!previousLiked && requestEpoch == session) {
        await UserActionLogger.logPostLike(
          postId: post.id,
          authorId: post.authorId,
          authorName: post.authorName,
          postContent: post.content,
        );
        return requestEpoch == session;
      }
      return false;
    } catch (e) {
      if (requestEpoch != session) return false;
      post.isLiked = previousLiked;
      post.likeCount = previousCount;
      _publishLike(post);
      notifyListeners();
      rethrow;
    } finally {
      if (requestEpoch == session) {
        _pendingLikes.remove(post.id);
      }
    }
  }

  /// Keeps [post]'s heart and count, and shows them on its other copies.
  void _publishLike(CommunityPost post) {
    applyServerPostState(post);
    for (final copy in _copiesOf(post.id)) {
      copy
        ..isLiked = post.isLiked
        ..likeCount = post.likeCount;
    }
  }

  /// A second press is ignored until the first has its answer.
  Future<void> toggleCommentLike({
    required String postId,
    required Comment comment,
  }) async {
    if (isDisposed) throw const CommunitySessionChanged();
    if (postId.trim().isEmpty || !_commentLikesUnderWay.add(comment.id)) {
      return;
    }
    final fence = CommunitySessionFence(this);
    final previousLiked = comment.isLiked;
    final previousCount = comment.likeCount;

    comment.isLiked = !previousLiked;
    comment.likeCount = (comment.likeCount + (comment.isLiked ? 1 : -1))
        .clamp(0, 1 << 30)
        .toInt();
    notifyListeners();

    try {
      final updatedCount = comment.isLiked
          ? await _api.likeComment(comment.id)
          : await _api.unlikeComment(comment.id);
      fence.throwIfStale();
      if (updatedCount != null) {
        comment.likeCount = updatedCount;
      }
      _commentLikeFetchedAt.remove(comment.id);
      _commentLikeUsers.remove(comment.id);
      notifyListeners();
    } catch (e) {
      fence.throwIfStale();
      comment.isLiked = previousLiked;
      comment.likeCount = previousCount;
      notifyListeners();
      rethrow;
    } finally {
      if (fence.isCurrent) _commentLikesUnderWay.remove(comment.id);
    }
  }

  Future<List<CommunityLikeUser>> loadPostLikes(String postId) {
    if (isDisposed) {
      return Future<List<CommunityLikeUser>>.error(
        const CommunitySessionChanged(),
      );
    }
    final cached = _postLikeUsers[postId];
    final fetchedAt = _postLikeFetchedAt[postId];
    if (cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) <= _likeListTtl) {
      return Future.value(cached);
    }

    final inFlight = _postLikeFutures[postId];
    if (inFlight != null) return inFlight;

    if (kDebugMode) {
      debugPrint(
          'CommunityInteractionsProvider: load post likes postId=$postId force=false');
    }

    final requestEpoch = session;
    final future = _api.getPostLikes(postId).then((users) {
      if (isDisposed || requestEpoch != session) {
        throw const CommunitySessionChanged();
      }
      _postLikeUsers[postId] = users;
      _postLikeFetchedAt[postId] = DateTime.now();
      notifyListeners();
      return users;
    }).whenComplete(() {
      if (requestEpoch == session) _postLikeFutures.remove(postId);
    });
    _postLikeFutures[postId] = future;
    return future;
  }

  Future<List<CommunityLikeUser>> loadCommentLikes(String commentId) {
    if (isDisposed) {
      return Future<List<CommunityLikeUser>>.error(
        const CommunitySessionChanged(),
      );
    }
    final cached = _commentLikeUsers[commentId];
    final fetchedAt = _commentLikeFetchedAt[commentId];
    if (cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) <= _likeListTtl) {
      return Future.value(cached);
    }

    final inFlight = _commentLikeFutures[commentId];
    if (inFlight != null) return inFlight;

    if (kDebugMode) {
      debugPrint(
          'CommunityInteractionsProvider: load comment likes commentId=$commentId force=false');
    }

    final requestEpoch = session;
    final future = _api.getCommentLikes(commentId).then((users) {
      if (isDisposed || requestEpoch != session) {
        throw const CommunitySessionChanged();
      }
      _commentLikeUsers[commentId] = users;
      _commentLikeFetchedAt[commentId] = DateTime.now();
      notifyListeners();
      return users;
    }).whenComplete(() {
      if (requestEpoch == session) _commentLikeFutures.remove(commentId);
    });
    _commentLikeFutures[commentId] = future;
    return future;
  }

  @override
  void clearAccount() {
    if (isDisposed) return;
    for (final (post, count) in _pendingLikes.values) {
      post.isLiked = false;
      post.likeCount = count;
    }
    _pendingLikes.clear();
    _postStates.clear();
    _postStateWrites.clear();
    _postCopies.clear();
    _deletedPostIds.clear();
    _postLikeFutures.clear();
    _postLikeUsers.clear();
    _postLikeFetchedAt.clear();
    _commentLikeFutures.clear();
    _commentLikeUsers.clear();
    _commentLikeFetchedAt.clear();
    _commentLikesUnderWay.clear();
  }

  void _forgetPostState(String postId) {
    _postStates.remove(postId);
    _postLikeFutures.remove(postId);
    _postLikeUsers.remove(postId);
    _postLikeFetchedAt.remove(postId);
  }

  void _trackRepostCreated({
    required String originalPostId,
    required bool hasComment,
  }) {
    unawaited(
      _api.trackAnalyticsEvent(
        eventType: 'repost_created',
        postId: originalPostId,
        metadata: {'has_comment': hasComment},
      ).catchError((Object e) {
        if (kDebugMode) {
          debugPrint(
              'CommunityInteractionsProvider.createRepost analytics: $e');
        }
      }),
    );
  }

  void _trackRepostDeleted(CommunityPost repost) {
    unawaited(
      _api.trackAnalyticsEvent(
        eventType: 'repost_deleted',
        postId: repost.originalPostId ?? repost.id,
        metadata: {'repost_id': repost.id},
      ).catchError((Object e) {
        if (kDebugMode) {
          debugPrint(
              'CommunityInteractionsProvider.deleteRepost analytics: $e');
        }
      }),
    );
  }
}
