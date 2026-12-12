import 'dart:async';

import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart';
import '../community/community_post_writes.dart';
import '../models/community_subject.dart';
import 'community_session.dart';
import '../services/backend_api_service.dart';
import '../services/profile_package_mutation_tracker.dart';

typedef CommunityPostNormalizer = CommunityPost Function(CommunityPost post);

class CommunityInteractionsProvider extends CommunitySession {
  CommunityInteractionsProvider(
      {BackendApiService? api, CommunityPostWrites? writes})
      : _api = api ?? BackendApiService(),
        _writes = writes ?? CommunityPostWrites();

  static const Duration _interactionStateTtl = Duration(minutes: 2);
  static const Duration _likeListTtl = Duration(minutes: 2);

  final BackendApiService _api;

  final CommunityPostWrites _writes;
  int get version => _writes.version;
  final _pendingLikes = <CommunityPost, int>{};
  final Map<String, CommunityEntityInteractionState> _postStates = {};
  final Map<String, DateTime> _postStateFetchedAt = {};
  final _postStateInflight = <String>{};
  Timer? _postStateReconcileTimer;

  final Map<String, Future<List<CommunityLikeUser>>> _postLikeFutures = {};
  final Map<String, List<CommunityLikeUser>> _postLikeUsers = {};
  final Map<String, DateTime> _postLikeFetchedAt = {};

  final Map<String, Future<List<CommunityLikeUser>>> _commentLikeFutures = {};
  final Map<String, List<CommunityLikeUser>> _commentLikeUsers = {};
  final Map<String, DateTime> _commentLikeFetchedAt = {};

  CommunityEntityInteractionState? cachedPostState(String postId) =>
      _postStates[postId];

  List<CommunityLikeUser>? cachedPostLikes(String postId) =>
      _postLikeUsers[postId];

  List<CommunityLikeUser>? cachedCommentLikes(String commentId) =>
      _commentLikeUsers[commentId];

  @override
  void dispose() {
    _postStateReconcileTimer?.cancel();
    super.dispose();
  }

  void applyServerPostState(CommunityPost post) {
    _writes.like(post);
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
    _postStateFetchedAt[post.id] = DateTime.now();
  }

  void hydratePostsFromServer(List<CommunityPost> posts) {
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
    final epoch = session;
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
    if (epoch != session) return created;
    final resolved = normalizePost?.call(created) ?? created;
    registerCreatedPost(resolved);
    return resolved;
  }

  Future<CommunityPost> createRepost({
    required CommunityPost originalPost,
    String? content,
  }) async {
    final trimmedContent = content?.trim();
    final created = await _api.createRepost(
      originalPostId: originalPost.id,
      content: trimmedContent != null && trimmedContent.isNotEmpty
          ? trimmedContent
          : null,
    );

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
    await _api.deleteRepost(repost.id);
    _forgetPostState(repost.id);
    ProfilePackageMutationTracker.postDeleted(
      authorWallet: repost.authorWallet ?? repost.authorId,
    );
    _trackRepostDeleted(repost);
    notifyListeners();
  }

  Future<void> deleteCommunityPost(CommunityPost post) async {
    await _api.deleteCommunityPost(post.id);
    _forgetPostState(post.id);
    ProfilePackageMutationTracker.postDeleted(
      authorWallet: post.authorWallet ?? post.authorId,
    );
    notifyListeners();
  }

  void registerCreatedPost(CommunityPost post, {bool notify = true}) {
    _cache(post);
    ProfilePackageMutationTracker.postCreated(
      post: post,
      achievementResult: post.achievementResult,
    );
    if (notify) notifyListeners();
  }

  Future<void> refreshPostStates(
    Iterable<CommunityPost> posts, {
    bool force = false,
    int? since,
    bool strict = false,
    void Function()? onDispatch,
  }) async {
    final now = DateTime.now();
    final targets = posts.where((post) {
      if (post.id.trim().isEmpty) return false;
      final at = _postStateFetchedAt[post.id];
      return force ||
          (!_postStateInflight.contains(post.id) &&
              (at == null || now.difference(at) > _interactionStateTtl));
    }).toList();
    if (targets.isEmpty) return;
    final person = session;
    var revision = viewer;
    final start = since ?? version;
    final states = <String, CommunityEntityInteractionState>{};
    _postStateInflight.addAll(targets.map((p) => p.id));
    try {
      for (var i = 0; i < targets.length; i += 100) {
        final batch = await _api.getCommunityInteractionStates(
            postIds: targets.skip(i).take(100).map((p) => p.id),
            onDispatch: () {
              if (i == 0 && person == session) {
                revision = viewer;
                onDispatch?.call();
              }
            });
        if (revision != viewer) return;
        states.addAll(batch.posts);
      }
      for (final post in targets) {
        final state = states[post.id];
        if (state != null) {
          if (!_pendingLikes.containsKey(post)) {
            post.isLiked = state.isLiked;
            post.likeCount = state.likeCount ?? post.likeCount;
          }
          post.commentCount = state.commentCount ?? post.commentCount;
          post.isBookmarked = state.isBookmarked ?? post.isBookmarked;
        }
        _writes.protect(post, start);
        _cache(post);
      }
      if (states.isNotEmpty) notifyListeners();
    } catch (e) {
      if (strict) rethrow;
      if (revision != viewer) return;
      for (final post in targets) {
        _writes.protect(post, start);
      }
      if (kDebugMode) {
        debugPrint('CommunityInteractionsProvider.refreshPostStates: $e');
      }
    } finally {
      if (person == session) {
        _postStateInflight.removeAll(targets.map((post) => post.id));
      }
    }
  }

  Future<void> prefetchForPosts(
    Iterable<CommunityPost> posts, {
    bool reconcile = false,
  }) async {
    final list = posts.where((post) => post.id.trim().isNotEmpty).toList();
    if (list.isEmpty) return;

    hydratePostsFromServer(list);
    if (reconcile) {
      unawaited(refreshPostStates(list, force: true));
    } else if (kDebugMode) {
      debugPrint(
          'CommunityInteractionsProvider: hydrated ${list.length} post states from feed payload');
    }
  }

  void reconcilePostStatesAfterFirstPaint(
    Iterable<CommunityPost> posts, {
    Duration delay = const Duration(milliseconds: 250),
    bool force = false,
  }) {
    final list = posts.where((post) => post.id.trim().isNotEmpty).toList();
    if (list.isEmpty) return;

    _postStateReconcileTimer?.cancel();
    _postStateReconcileTimer = Timer(delay, () {
      unawaited(refreshPostStates(list, force: force));
    });
  }

  Future<void> togglePostLike(CommunityPost post) async {
    final requestEpoch = session;
    final previousLiked = post.isLiked;
    final previousCount = post.likeCount;
    _pendingLikes[post] = previousCount;

    post.isLiked = !previousLiked;
    post.likeCount =
        (post.likeCount + (post.isLiked ? 1 : -1)).clamp(0, 1 << 30).toInt();
    applyServerPostState(post);
    notifyListeners();

    try {
      final updatedCount = post.isLiked
          ? await _api.likePost(post.id)
          : await _api.unlikePost(post.id);
      if (requestEpoch != session) return;
      if (updatedCount != null && post.likeCount != updatedCount) {
        post.likeCount = updatedCount;
      }
      applyServerPostState(post);
      ProfilePackageMutationTracker.postUpdated(post: post);
      _postLikeFetchedAt.remove(post.id);
      _postLikeUsers.remove(post.id);
      notifyListeners();
    } catch (e) {
      if (requestEpoch != session) return;
      post.isLiked = previousLiked;
      post.likeCount = previousCount;
      applyServerPostState(post);
      notifyListeners();
      rethrow;
    } finally {
      if (requestEpoch == session) _pendingLikes.remove(post);
    }
  }

  Future<void> toggleCommentLike({
    required String postId,
    required Comment comment,
  }) async {
    if (postId.trim().isEmpty) return;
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
      if (updatedCount != null) {
        comment.likeCount = updatedCount;
      }
      _commentLikeFetchedAt.remove(comment.id);
      _commentLikeUsers.remove(comment.id);
      notifyListeners();
    } catch (e) {
      comment.isLiked = previousLiked;
      comment.likeCount = previousCount;
      notifyListeners();
      rethrow;
    }
  }

  Future<List<CommunityLikeUser>> loadPostLikes(
    String postId, {
    bool force = false,
  }) {
    final cached = _postLikeUsers[postId];
    final fetchedAt = _postLikeFetchedAt[postId];
    if (!force &&
        cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) <= _likeListTtl) {
      return Future.value(cached);
    }

    final inFlight = _postLikeFutures[postId];
    if (!force && inFlight != null) return inFlight;

    if (kDebugMode) {
      debugPrint(
          'CommunityInteractionsProvider: load post likes postId=$postId force=$force');
    }

    final requestEpoch = session;
    final future = _api.getPostLikes(postId).then((users) {
      if (requestEpoch != session) return const <CommunityLikeUser>[];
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

  Future<List<CommunityLikeUser>> loadCommentLikes(
    String commentId, {
    bool force = false,
  }) {
    final cached = _commentLikeUsers[commentId];
    final fetchedAt = _commentLikeFetchedAt[commentId];
    if (!force &&
        cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) <= _likeListTtl) {
      return Future.value(cached);
    }

    final inFlight = _commentLikeFutures[commentId];
    if (!force && inFlight != null) return inFlight;

    if (kDebugMode) {
      debugPrint(
          'CommunityInteractionsProvider: load comment likes commentId=$commentId force=$force');
    }

    final requestEpoch = session;
    final future = _api.getCommentLikes(commentId).then((users) {
      if (requestEpoch != session) return const <CommunityLikeUser>[];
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
    for (final entry in _pendingLikes.entries) {
      entry.key.isLiked = false;
      entry.key.likeCount = entry.value;
    }
    _pendingLikes.clear();
    _writes.clear();
    _postStateReconcileTimer?.cancel();
    _postStateReconcileTimer = null;
    _postStates.clear();
    _postStateFetchedAt.clear();
    _postStateInflight.clear();
    _postLikeFutures.clear();
    _postLikeUsers.clear();
    _postLikeFetchedAt.clear();
    _commentLikeFutures.clear();
    _commentLikeUsers.clear();
    _commentLikeFetchedAt.clear();
  }

  void _forgetPostState(String postId) {
    _postStates.remove(postId);
    _postStateFetchedAt.remove(postId);
    _postStateInflight.remove(postId);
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
