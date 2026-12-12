import 'dart:async';

import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart' show Comment;
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import 'wallet_provider.dart';

typedef _Apply = List<Comment> Function(List<Comment>);

class CommentSendUnconfirmed implements Exception {
  const CommentSendUnconfirmed();
}

class CommentWriteCancelled implements Exception {
  const CommentWriteCancelled();
}

class CommunityCommentsProvider extends ChangeNotifier {
  CommunityCommentsProvider({BackendApiService? api})
      : _api = api ?? BackendApiService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  final BackendApiService _api;
  WalletProvider? _walletProvider;
  String? _boundWallet;
  Timer? _walletDebounce;
  int _authEpoch = 0;
  String _heldAccountKey = AccountIdentity.accountKey;

  final Map<String, List<Comment>> _commentsByPostId =
      <String, List<Comment>>{};
  final Map<String, bool> _loadingByPostId = <String, bool>{};
  final Map<String, String?> _errorByPostId = <String, String?>{};
  final Map<String, Object> _reads = {};
  final Set<String> _liveThreads = {};
  final Set<(int, String, String)> _busy = {};
  final Set<String> _complete = {};

  int get session => _authEpoch;

  bool isLoading(String postId) => _loadingByPostId[postId] ?? false;
  String? errorForPost(String postId) => _errorByPostId[postId];
  bool hasLoadedComments(String postId) => _complete.contains(postId);

  List<Comment> commentsForPost(String postId) =>
      List.unmodifiable(_commentsByPostId[postId] ?? const <Comment>[]);

  int totalCountForPost(String postId) {
    final roots = _commentsByPostId[postId];
    return roots == null ? 0 : _countWithReplies(roots);
  }

  int displayCountForPost(String postId, {required int knownCount}) {
    final visible = totalCountForPost(postId);
    return !hasLoadedComments(postId) && knownCount > visible
        ? knownCount
        : visible;
  }

  void bindWalletProvider(WalletProvider? walletProvider) {
    if (_walletProvider == walletProvider) {
      _handleWalletMaybeChanged();
      return;
    }
    _walletProvider?.removeListener(_handleWalletMaybeChanged);
    _walletProvider = walletProvider;
    _boundWallet = _normalizedWallet(walletProvider?.currentWalletAddress);
    walletProvider?.addListener(_handleWalletMaybeChanged);
  }

  @override
  void dispose() {
    _authEpoch++;
    _walletDebounce?.cancel();
    _walletProvider?.removeListener(_handleWalletMaybeChanged);
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  Future<void> loadComments(
    String postId, {
    bool force = false,
    int page = 1,
    int limit = 200,
  }) async {
    if (postId.trim().isEmpty) return;
    if (!force && isLoading(postId)) return;
    if (!force && hasLoadedComments(postId) && errorForPost(postId) == null) {
      return;
    }
    await _read(postId, page: page, limit: limit);
  }

  Future<bool> _read(String postId,
      {int page = 1, int limit = 200, bool liveOnly = false}) async {
    if (kDebugMode) {
      debugPrint(
          'CommunityCommentsProvider: load comments postId=$postId page=$page limit=$limit liveOnly=$liveOnly');
    }

    final requestEpoch = _captureAuthEpoch();
    final read = _reads[postId] = Object();
    bool current() =>
        requestEpoch == _authEpoch && identical(_reads[postId], read);
    _loadingByPostId[postId] = true;
    _errorByPostId[postId] = null;
    notifyListeners();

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
      return !snapshot;
    } catch (e) {
      if (current()) _errorByPostId[postId] = e.toString();
      return false;
    } finally {
      if (current()) {
        _reads.remove(postId);
        _loadingByPostId[postId] = false;
        notifyListeners();
      }
    }
  }

  Future<void> addComment({
    required String postId,
    required String content,
    String? parentCommentId,
  }) async {
    final text = content.trim();
    if (postId.trim().isEmpty || text.isEmpty) return;
    final parent = parentCommentId?.trim() ?? '';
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
        return parent.isEmpty
            ? [...roots, created]
            : _change(roots, parent,
                (c) => c.copyWith(replies: [...c.replies, created]));
      };
    });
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

  Comment? _find(List<Comment> rows, String id) {
    for (final row in rows) {
      if (row.id == id) return row;
      final child = _find(row.replies, id);
      if (child != null) return child;
    }
    return null;
  }

  // This lock lasts only for the current tap. Never retain a draft or queue
  // a retry. Only edits and deletes have an existing ID we can check.
  Future<void> _write(
      String postId, String target, Future<_Apply> Function() send,
      {bool Function(Comment?)? changed}) async {
    final epoch = _captureAuthEpoch();
    final button = (epoch, postId, target);
    if (!_busy.add(button)) throw const CommentWriteCancelled();
    try {
      late final _Apply apply;
      try {
        apply = await send();
      } catch (error) {
        if (epoch != _authEpoch) throw const CommentWriteCancelled();
        if (!isUncertainCommentResponse(error)) rethrow;
        final live = await _read(postId, liveOnly: true);
        if (epoch != _authEpoch) throw const CommentWriteCancelled();
        if (changed == null) throw const CommentSendUnconfirmed();
        if (live && changed(_find(commentsForPost(postId), target))) return;
        rethrow;
      }
      if (epoch != _authEpoch) throw const CommentWriteCancelled();
      _commentsByPostId[postId] = apply(commentsForPost(postId));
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

  int _countWithReplies(List<Comment> roots) {
    int total = 0;
    for (final c in roots) {
      total++;
      if (c.replies.isNotEmpty) {
        total += _countWithReplies(c.replies);
      }
    }
    return total;
  }

  void _handleWalletMaybeChanged() {
    _walletDebounce?.cancel();
    _walletDebounce = Timer(const Duration(milliseconds: 120), () {
      final nextWallet =
          _normalizedWallet(_walletProvider?.currentWalletAddress);
      if (nextWallet == _boundWallet) return;
      _boundWallet = nextWallet;
      _clearAccountState();
    });
  }

  void _handleAccountIdentityChanged() {
    _walletDebounce?.cancel();
    _boundWallet = _normalizedWallet(_walletProvider?.currentWalletAddress);
    // A same-account change (wallet link, re-issued token) keeps the comments.
    final key = AccountIdentity.accountKey;
    if (key.isNotEmpty && key == _heldAccountKey) return;
    _clearAccountState();
  }

  /// Starts a request under the current account. Its response is applied only
  /// while the account is unchanged, so the held account is recorded here.
  int _captureAuthEpoch() {
    _heldAccountKey = AccountIdentity.accountKey;
    return _authEpoch;
  }

  void _clearAccountState() {
    final signingIn =
        _heldAccountKey.isEmpty && AccountIdentity.accountKey.isNotEmpty;
    _authEpoch += 1;
    _heldAccountKey = AccountIdentity.accountKey;
    _complete.clear();
    _commentsByPostId.clear();
    _reads.clear();
    _liveThreads.clear();
    _loadingByPostId.clear();
    _errorByPostId.clear();
    // Onboarding can start a session during build. Invalidate old requests
    // synchronously, then notify before the next timer or frame.
    if (signingIn) {
      final epoch = _authEpoch;
      Future<void>.microtask(() {
        if (epoch == _authEpoch) notifyListeners();
      });
    } else {
      notifyListeners();
    }
  }

  String? _normalizedWallet(String? wallet) {
    final trimmed = wallet?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.toLowerCase();
  }
}
