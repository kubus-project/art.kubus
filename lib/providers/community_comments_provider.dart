import 'dart:async';

import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart' show Comment;
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import 'wallet_provider.dart';

class CommunityCommentsProvider extends ChangeNotifier {
  CommunityCommentsProvider({BackendApiService? api})
      : _api = api ?? BackendApiService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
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
  final Set<String> _awaitingLiveRefresh = {};

  bool isLoading(String postId) => _loadingByPostId[postId] ?? false;
  String? errorForPost(String postId) => _errorByPostId[postId];
  bool hasLoadedComments(String postId) =>
      _commentsByPostId.containsKey(postId);

  List<Comment> commentsForPost(String postId) =>
      List.unmodifiable(_commentsByPostId[postId] ?? const <Comment>[]);

  int totalCountForPost(String postId) {
    final roots = _commentsByPostId[postId];
    if (roots == null || roots.isEmpty) return 0;
    return _countWithReplies(roots);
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

    if (kDebugMode) {
      debugPrint(
          'CommunityCommentsProvider: load comments postId=$postId page=$page limit=$limit force=$force');
    }

    final requestEpoch = _captureAuthEpoch();
    final read = _reads[postId] = Object();
    bool current() =>
        requestEpoch == _authEpoch && identical(_reads[postId], read);
    _loadingByPostId[postId] = true;
    _errorByPostId[postId] = null;
    notifyListeners();

    try {
      final comments = await _api.getComments(
        postId: postId,
        page: page,
        limit: limit,
        // A public snapshot can predate a write we just confirmed.
        allowSnapshot: !_awaitingLiveRefresh.contains(postId),
      );
      if (!current()) return;
      _awaitingLiveRefresh.remove(postId);
      _commentsByPostId[postId] = comments;
    } catch (e) {
      if (!current()) return;
      _errorByPostId[postId] = e.toString();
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
    if (postId.trim().isEmpty) return;
    if (content.trim().isEmpty) return;

    final epoch = _captureAuthEpoch();
    final parent = parentCommentId?.trim() ?? '';
    final created = await _api.createComment(
      postId: postId,
      content: content.trim(),
      parentCommentId: parent.isEmpty ? null : parent,
    );
    if (epoch != _authEpoch) return;
    final roots = commentsForPost(postId);
    // A concurrent read may already include the new comment.
    bool contains(List<Comment> rows) =>
        rows.any((c) => c.id == created.id || contains(c.replies));
    if (!contains(roots)) {
      _commentsByPostId[postId] = parent.isEmpty
          ? [...roots, created]
          : _change(roots, parent,
              (c) => c.copyWith(replies: [...c.replies, created]));
    }
    _refreshAfterWrite(postId);
  }

  Future<void> editComment({
    required String postId,
    required String commentId,
    required String content,
  }) async {
    if (postId.trim().isEmpty) return;
    if (commentId.trim().isEmpty) return;
    if (content.trim().isEmpty) return;

    final epoch = _captureAuthEpoch();
    final edited =
        await _api.editComment(commentId: commentId, content: content.trim());
    if (epoch != _authEpoch) return;
    _commentsByPostId[postId] = _change(
        commentsForPost(postId),
        commentId,
        (c) => c.copyWith(
            content: edited.content,
            editedAt: edited.editedAt,
            originalContent: edited.originalContent));
    _refreshAfterWrite(postId);
  }

  Future<void> deleteComment({
    required String postId,
    required String commentId,
  }) async {
    if (postId.trim().isEmpty) return;
    if (commentId.trim().isEmpty) return;

    final epoch = _captureAuthEpoch();
    await _api.deleteComment(commentId);
    if (epoch != _authEpoch) return;
    _commentsByPostId[postId] =
        _change(commentsForPost(postId), commentId, (_) => null);
    _refreshAfterWrite(postId);
  }

  void _refreshAfterWrite(String postId) {
    _awaitingLiveRefresh.add(postId);
    unawaited(loadComments(postId, force: true));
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
    _authEpoch += 1;
    _commentsByPostId.clear();
    _reads.clear();
    _awaitingLiveRefresh.clear();
    _loadingByPostId.clear();
    _errorByPostId.clear();
    notifyListeners();
  }

  String? _normalizedWallet(String? wallet) {
    final trimmed = wallet?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.toLowerCase();
  }
}
