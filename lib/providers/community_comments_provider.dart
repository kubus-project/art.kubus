import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart' show Comment;
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import 'community_session.dart';
import 'profile_provider.dart';

typedef _Apply = List<Comment> Function(List<Comment>);

class CommentSendUnconfirmed implements Exception {
  const CommentSendUnconfirmed();
}

class CommentWriteCancelled implements Exception {
  const CommentWriteCancelled();
}

class CommunityCommentsProvider extends CommunitySession {
  CommunityCommentsProvider({BackendApiService? api})
      : _api = api ?? BackendApiService();

  final BackendApiService _api;
  ProfileProvider? _profileProvider;

  void bindProfileProvider(ProfileProvider profileProvider) {
    if (isDisposed) return;
    _profileProvider = profileProvider;
  }

  final Map<String, List<Comment>> _commentsByPostId =
      <String, List<Comment>>{};
  final Map<String, String?> _errorByPostId = <String, String?>{};
  final Map<String, Object> _reads = {};
  final Set<String> _liveThreads = {};
  final Set<(int, String, String)> _busy = {};
  final Set<String> _complete = {};

  /// The count last shown for a post, and the least it can be once a comment
  /// sent from here was accepted while the thread itself could not be read.
  final _shownCount = <String, int>{};
  final _leastCount = <String, int>{};

  final _revision = <String, int>{};
  final _quiet = <String>{};

  List<Comment> visibleThread(String postId) {
    loadWhenMissing(
        () => !_reads.containsKey(postId) && _revision[postId] != viewer,
        () => _read(postId, quiet: _commentsByPostId.containsKey(postId)));
    return commentsForPost(postId);
  }

  bool isLoading(String postId) =>
      _reads.containsKey(postId) && !_quiet.contains(postId);
  String? errorForPost(String postId) => _errorByPostId[postId];
  bool hasLoadedComments(String postId) => _complete.contains(postId);

  List<Comment> commentsForPost(String postId) =>
      List.unmodifiable(_commentsByPostId[postId] ?? const <Comment>[]);

  Comment? commentById(String postId, String commentId) =>
      _find(_commentsByPostId[postId] ?? const <Comment>[], commentId);

  int totalCountForPost(String postId) {
    final roots = _commentsByPostId[postId];
    return roots == null ? 0 : _countWithReplies(roots);
  }

  int displayCountForPost(String postId, {required int knownCount}) {
    final count = hasLoadedComments(postId)
        ? totalCountForPost(postId)
        : math.max(knownCount, _leastCount[postId] ?? 0);
    return _shownCount[postId] = count;
  }

  Future<void> loadComments(
    String postId, {
    bool force = false,
    int page = 1,
    int limit = 200,
  }) async {
    if (isDisposed) return;
    if (postId.trim().isEmpty) return;
    if (!force && isLoading(postId)) return;
    if (!force && hasLoadedComments(postId) && errorForPost(postId) == null) {
      return;
    }
    await _read(postId, page: page, limit: limit);
  }

  Future<bool> _read(String postId,
      {int page = 1,
      int limit = 200,
      bool liveOnly = false,
      bool quiet = false}) async {
    if (isDisposed) return false;
    if (kDebugMode) {
      debugPrint(
          'CommunityCommentsProvider: load comments postId=$postId page=$page limit=$limit liveOnly=$liveOnly');
    }

    final requestEpoch = session;
    final before = _revision[postId] = viewer;
    final read = _reads[postId] = Object();
    bool current() =>
        requestEpoch == session && identical(_reads[postId], read);
    if (quiet) {
      _quiet.add(postId);
    } else {
      _quiet.remove(postId);
      _errorByPostId[postId] = null;
      notifyListeners();
    }

    try {
      var snapshot = false;
      final comments = await _api.getComments(
        postId: postId,
        page: page,
        limit: limit,
        allowSnapshot: !liveOnly && !_liveThreads.contains(postId),
        onSnapshot: () => snapshot = true,
      );
      if (!current()) return false;
      // The app uses ProfileProvider. A directly constructed standalone reader
      // retains its account-scope behavior without treating an epoch as state.
      final refreshScopedInteractions =
          _profileProvider?.isSignedIn ?? AccountIdentity.accountKey.isNotEmpty;
      if (!snapshot && refreshScopedInteractions) {
        await _refreshLikes(comments);
      }
      if (!current() || before != viewer) return false;
      if (quiet) {
        if (snapshot || before != viewer) return false;
        _errorByPostId[postId] = null;
      }
      final complete = page == 1 && _countWithReplies(comments) < limit;
      if (complete) {
        _complete.add(postId);
      } else {
        _complete.remove(postId);
      }
      if (!snapshot && (liveOnly || comments.isNotEmpty)) {
        _liveThreads.add(postId);
      }
      _commentsByPostId[postId] = comments;
      if (!snapshot && complete) _leastCount.remove(postId);
      return !snapshot;
    } catch (e) {
      if (current() && !quiet) _errorByPostId[postId] = e.toString();
      return false;
    } finally {
      if (current()) {
        _reads.remove(postId);
        _quiet.remove(postId);
        notifyListeners();
      }
    }
  }

  Future<void> addComment({
    required String postId,
    required String content,
    String? parentCommentId,
    FutureOr<void> Function()? onConfirmed,
  }) async {
    final text = content.trim();
    if (postId.trim().isEmpty || text.isEmpty) return;
    final parent = parentCommentId?.trim() ?? '';
    // Its comment was never read here: the thread cannot show it, it still
    // counts.
    var unplaced = false;
    await _write(postId, '', () async {
      final created = await _api.createComment(
          postId: postId,
          content: text,
          parentCommentId: parent.isEmpty ? null : parent);
      if (created.id.trim().isEmpty) {
        throw const FormatException('Missing comment ID');
      }
      return (List<Comment> roots) {
        if (_find(roots, created.id) != null) return roots;
        if (parent.isEmpty) return [...roots, created];
        unplaced = _find(roots, parent) == null;
        return _change(
            roots, parent, (c) => c.copyWith(replies: [...c.replies, created]));
      };
    }, onConfirmed: onConfirmed, unplaced: () => unplaced);
  }

  Future<void> editComment({
    required String postId,
    required String commentId,
    required String content,
  }) async {
    final text = content.trim();
    if (postId.trim().isEmpty || commentId.trim().isEmpty || text.isEmpty) {
      return;
    }
    await _write(postId, commentId, () async {
      final edited =
          await _api.editComment(commentId: commentId, content: text);
      if (edited.id != commentId) {
        throw const FormatException('Unexpected comment ID');
      }
      return (List<Comment> roots) => _change(
          roots,
          commentId,
          (c) => c.copyWith(
              content: edited.content,
              editedAt: edited.editedAt,
              originalContent: edited.originalContent));
    }, changed: (row) => row?.content.trim() == text);
  }

  Future<void> deleteComment({
    required String postId,
    required String commentId,
  }) async {
    if (postId.trim().isEmpty || commentId.trim().isEmpty) return;
    await _write(postId, commentId, () async {
      await _api.deleteComment(commentId);
      return (List<Comment> roots) => _change(roots, commentId, (_) => null);
    }, changed: (row) => row == null && hasLoadedComments(postId));
  }

  Comment? _find(List<Comment> rows, String id) =>
      _flatten(rows).where((row) => row.id == id).firstOrNull;

  // This lock lasts only for the current tap. Never retain a draft or queue
  // a retry. Only edits and deletes have an existing ID we can check.
  Future<void> _write(
      String postId, String target, Future<_Apply> Function() send,
      {bool Function(Comment?)? changed,
      FutureOr<void> Function()? onConfirmed,
      bool Function()? unplaced}) async {
    if (isDisposed) throw const CommentWriteCancelled();
    final epoch = session;
    final button = (epoch, postId, target);
    if (!_busy.add(button)) throw const CommentWriteCancelled();
    try {
      late final _Apply apply;
      try {
        apply = await send();
      } catch (error) {
        if (epoch != session) throw const CommentWriteCancelled();
        if (!isUncertainCommentResponse(error)) rethrow;
        final live = await _read(postId, liveOnly: true);
        if (epoch != session) throw const CommentWriteCancelled();
        if (changed == null) throw const CommentSendUnconfirmed();
        if (live && changed(_find(commentsForPost(postId), target))) {
          try {
            await onConfirmed?.call();
          } catch (_) {}
          return;
        }
        rethrow;
      }
      try {
        await onConfirmed?.call();
      } catch (_) {}
      if (epoch != session) throw const CommentWriteCancelled();
      final before = totalCountForPost(postId);
      _commentsByPostId[postId] = apply(commentsForPost(postId));
      final added = totalCountForPost(postId) -
          before +
          (unplaced?.call() == true ? 1 : 0);
      if (added > 0 && !hasLoadedComments(postId)) {
        _leastCount[postId] = (_shownCount[postId] ?? before) + added;
      }
      _liveThreads.add(postId);
      unawaited(_read(postId, liveOnly: true));
    } finally {
      _busy.remove(button);
    }
  }

  // Apply the confirmed write before the next read notifies listeners. The
  // thread stays usable even if that separate read is slow or fails.
  List<Comment> _change(
      List<Comment> rows, String id, Comment? Function(Comment) change) {
    return [
      for (final row in rows)
        if (row.id == id) ...[
          if (change(row) case final updated?) updated
        ] else if (row.replies.isNotEmpty)
          row.copyWith(replies: _change(row.replies, id, change))
        else
          row,
    ];
  }

  int _countWithReplies(List<Comment> roots) => _flatten(roots).length;

  Iterable<Comment> _flatten(Iterable<Comment> rows) sync* {
    for (final row in rows) {
      yield row;
      yield* _flatten(row.replies);
    }
  }

  Future<void> _refreshLikes(Iterable<Comment> roots) async {
    final revision = viewer;
    final rows = _flatten(roots).toList();
    for (var start = 0; start < rows.length; start += 100) {
      final batch = rows.skip(start).take(100);
      final states = await _api.getCommunityInteractionStates(
          commentIds: batch.map((row) => row.id));
      if (revision != viewer) return;
      for (final row in batch) {
        final state = states.comments[row.id];
        if (state == null) continue;
        row.isLiked = state.isLiked;
        row.likeCount = state.likeCount ?? row.likeCount;
      }
    }
  }

  @override
  void clearAccount() {
    if (isDisposed) return;
    _complete.clear();
    _shownCount.clear();
    _leastCount.clear();
    _commentsByPostId.clear();
    _reads.clear();
    _revision.clear();
    _quiet.clear();
    _liveThreads.clear();
    _errorByPostId.clear();
  }
}
