import 'dart:async';

import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart' show Comment;
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import 'wallet_provider.dart';

typedef _Intent = ({String postId, String action, String target, String text});
typedef _Apply = List<Comment> Function(List<Comment>);

class _Recovery {
  _Recovery(this.saved);
  final bool Function(List<Comment>) saved;
  final result = Completer<bool>();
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
  final Set<String> _awaitingLiveRefresh = {};
  final Set<String> _complete = {};
  final Map<_Intent, Future<void>> _sending = {};
  final Map<_Intent, _Recovery> _uncertain = {};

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
    _cancelWrites();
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
    if (!force &&
        hasLoadedComments(postId) &&
        errorForPost(postId) == null &&
        !_awaitingLiveRefresh.contains(postId)) {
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
        // A snapshot can predate the visible thread or an uncertain write.
        allowSnapshot: !_awaitingLiveRefresh.contains(postId) &&
            !_commentsByPostId.containsKey(postId),
      );
      if (!current()) return;
      final complete = page == 1 && _countWithReplies(comments) < limit;
      if (complete) {
        _complete.add(postId);
      } else {
        _complete.remove(postId);
      }
      for (final intent
          in _uncertain.keys.where((i) => i.postId == postId).toList()) {
        final check = _uncertain[intent]!;
        final saved = check.saved(comments);
        // A missing row on a partial page cannot settle the outcome.
        if (!complete && (intent.action == 'delete' ? saved : !saved)) continue;
        _uncertain.remove(intent);
        check.result.complete(saved);
      }
      if (_uncertain.keys.any((i) => i.postId == postId)) {
        _errorByPostId[postId] = 'Incomplete comment thread';
      } else {
        _awaitingLiveRefresh.remove(postId);
      }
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
    bool Function(Comment)? isAuthor,
    bool waitForRecovery = false,
  }) async {
    final text = content.trim();
    if (postId.trim().isEmpty || text.isEmpty) return;
    final parent = parentCommentId?.trim() ?? '';
    final before = _tree(commentsForPost(postId)).map((c) => c.id).toSet();
    await _write(
      (postId: postId, action: 'add', target: parent, text: text),
      waitForRecovery: waitForRecovery,
      saved: (rows) => _tree(rows).any((c) =>
          !before.contains(c.id) &&
          c.content.trim() == text &&
          (c.parentCommentId ?? '') == parent &&
          (isAuthor?.call(c) ?? true)),
      send: () async {
        final created = await _api.createComment(
            postId: postId,
            content: text,
            parentCommentId: parent.isEmpty ? null : parent);
        if (created.id.trim().isEmpty) {
          throw const FormatException('Missing comment ID');
        }
        return (List<Comment> roots) {
          if (_tree(roots).any((c) => c.id == created.id)) return roots;
          return parent.isEmpty
              ? [...roots, created]
              : _change(roots, parent,
                  (c) => c.copyWith(replies: [...c.replies, created]));
        };
      },
    );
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
    await _write(
      (postId: postId, action: 'edit', target: commentId, text: text),
      saved: (rows) =>
          _tree(rows).any((c) => c.id == commentId && c.content.trim() == text),
      send: () async {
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
      },
    );
  }

  Future<void> deleteComment({
    required String postId,
    required String commentId,
  }) async {
    if (postId.trim().isEmpty || commentId.trim().isEmpty) return;
    await _write(
      (postId: postId, action: 'delete', target: commentId, text: ''),
      saved: (rows) => !_tree(rows).any((c) => c.id == commentId),
      send: () async {
        await _api.deleteComment(commentId);
        return (List<Comment> roots) => _change(roots, commentId, (_) => null);
      },
    );
  }

  Iterable<Comment> _tree(List<Comment> rows) sync* {
    for (final row in rows) {
      yield row;
      yield* _tree(row.replies);
    }
  }

  // While a reply is missing, another tap may retry the read, never the
  // write. A complete negative read permits a later, deliberate new attempt.
  Future<void> _write(
    _Intent intent, {
    required Future<_Apply> Function() send,
    required bool Function(List<Comment>) saved,
    bool waitForRecovery = false,
  }) async {
    final postId = intent.postId;
    final epoch = _captureAuthEpoch();
    final running = _sending[intent];
    final pending = _uncertain[intent];
    if (pending != null) {
      if (running != null && isLoading(postId)) return running;
      return _check(intent, pending, epoch, false);
    }
    if (running != null) return running;
    Future<void> perform() async {
      late final _Apply apply;
      try {
        apply = await send();
      } catch (error) {
        if (epoch != _authEpoch ||
            (error is BackendApiRequestException &&
                error.statusCode > 0 &&
                !const {408, 502, 504, 522, 524}.contains(error.statusCode))) {
          rethrow;
        }
        final recovery = _uncertain[intent] = _Recovery(saved);
        _awaitingLiveRefresh.add(postId);
        return _check(intent, recovery, epoch, waitForRecovery);
      }
      if (epoch != _authEpoch) throw StateError('Account changed');
      _commentsByPostId[postId] = apply(commentsForPost(postId));
      _awaitingLiveRefresh.add(postId);
      unawaited(loadComments(postId, force: true));
    }

    _sending[intent] = perform();
    try {
      await _sending[intent];
    } finally {
      if (epoch == _authEpoch) _sending.remove(intent);
    }
  }

  Future<void> _check(
      _Intent intent, _Recovery pending, int epoch, bool wait) async {
    await loadComments(intent.postId, force: true);
    // An open composer may wait for a later reopen. An edit dialog must
    // release its Save button when the check fails.
    if ((pending.result.isCompleted || wait) &&
        await pending.result.future &&
        epoch == _authEpoch) {
      return;
    }
    throw StateError('Comment write not confirmed');
  }

  void _cancelWrites() {
    _sending.clear();
    for (final check in _uncertain.values) {
      check.result.complete(false);
    }
    _uncertain.clear();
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
    _cancelWrites();
    _commentsByPostId.clear();
    _reads.clear();
    _awaitingLiveRefresh.clear();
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
