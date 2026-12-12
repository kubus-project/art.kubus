import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

Comment _comment(String id) => Comment(
      id: id,
      authorId: 'account-A',
      authorName: 'Account A',
      content: 'A comment',
      timestamp: DateTime.utc(2026, 11, 14),
      isLiked: true,
    );

class _GatedCommentsApi implements BackendApiService {
  int _calls = 0;
  final Completer<void> staleRequestStarted = Completer<void>();
  final Completer<List<Comment>> staleResponse = Completer<List<Comment>>();

  @override
  Future<List<Comment>> getComments({
    required String postId,
    int page = 1,
    int limit = 50,
    bool allowSnapshot = true,
  }) {
    _calls += 1;
    if (_calls == 1) {
      return Future<List<Comment>>.value([_comment('comment-A')]);
    }
    staleRequestStarted.complete();
    return staleResponse.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThreadApi implements BackendApiService {
  int reads = 0;
  int writes = 0;
  final refresh = Completer<List<Comment>>();
  final stale = Completer<List<Comment>>();
  bool holdOldRead = false;
  final snapshotAllowed = <bool>[];

  @override
  Future<List<Comment>> getComments(
      {required String postId,
      int page = 1,
      int limit = 50,
      bool allowSnapshot = true}) async {
    snapshotAllowed.add(allowSnapshot);
    reads++;
    if (reads == 1) return [_comment('one'), _comment('two')];
    if (holdOldRead && reads == 2) return stale.future;
    if (!refresh.isCompleted) return refresh.future;
    return [_comment('two')];
  }

  @override
  Future<void> deleteComment(String commentId) async {
    writes++;
  }

  @override
  Future<Comment> editComment(
      {required String commentId, required String content}) async {
    writes++;
    return _comment(commentId).copyWith(content: content);
  }

  @override
  Future<Comment> createComment(
      {required String postId,
      required String content,
      String? parentCommentId}) async {
    writes++;
    return _comment('reply').copyWith(content: content);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(AccountIdentity.resetForTesting);

  for (final action in ['delete', 'edit', 'reply', 'add']) {
    test(
        'confirmed $action survives a slow failed refresh and retries only the read',
        () async {
      final api = _ThreadApi();
      final provider = CommunityCommentsProvider(api: api);
      addTearDown(provider.dispose);
      await provider.loadComments('post');
      final write = switch (action) {
        'delete' => provider.deleteComment(postId: 'post', commentId: 'one'),
        'edit' => provider.editComment(
            postId: 'post', commentId: 'one', content: 'Updated'),
        'add' => provider.addComment(postId: 'post', content: 'Reply'),
        _ => provider.addComment(
            postId: 'post', parentCommentId: 'one', content: 'Reply'),
      };
      await Future<void>.delayed(Duration.zero);
      final pending = provider.commentsForPost('post');
      api.refresh.completeError(StateError('read failed'));
      await write;
      await Future<void>.delayed(Duration.zero);
      for (final rows in [pending, provider.commentsForPost('post')]) {
        expect(rows.map((c) => c.id), contains('two'));
        if (action == 'delete') {
          expect(rows.map((c) => c.id), ['two']);
        } else if (action == 'edit') {
          expect(rows.first.content, 'Updated');
        } else if (action == 'add') {
          expect(rows.last.content, 'Reply');
        } else {
          expect(rows.first.replies.single.content, 'Reply');
        }
      }
      expect(provider.errorForPost('post'), isNotNull);
      await provider.loadComments('post');
      expect(api.reads, 3);
      expect(api.snapshotAllowed, [true, false, false]);
      expect(api.writes, 1);
      expect(provider.errorForPost('post'), isNull);
    });
  }

  test('an earlier comments read cannot undo a confirmed deletion', () async {
    final api = _ThreadApi()..holdOldRead = true;
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);
    await provider.loadComments('post');
    final old = provider.loadComments('post', force: true);
    final deletion = provider.deleteComment(postId: 'post', commentId: 'one');
    await Future<void>.delayed(Duration.zero);
    api.refresh.complete([_comment('two')]);
    await deletion;
    await Future<void>.delayed(Duration.zero);
    api.stale.complete([_comment('one'), _comment('two')]);
    await old;
    expect(provider.commentsForPost('post').map((c) => c.id), ['two']);
  });

  test('walletless account change clears comments and drops stale A response',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedCommentsApi();
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);
    await provider.loadComments('post-A');
    expect(provider.commentsForPost('post-A'), hasLength(1));
    expect(provider.commentsForPost('post-A').single.isLiked, isTrue);

    final pending = provider.loadComments('post-A', force: true);
    await api.staleRequestStarted.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    expect(provider.commentsForPost('post-A'), isEmpty);
    expect(provider.hasLoadedComments('post-A'), isFalse);

    api.staleResponse.complete([_comment('comment-stale-A')]);
    await pending;
    expect(provider.commentsForPost('post-A'), isEmpty);
    expect(provider.hasLoadedComments('post-A'), isFalse);
  });

  test('same-account token refresh preserves loaded comments', () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityCommentsProvider(api: _GatedCommentsApi());
    addTearDown(provider.dispose);
    await provider.loadComments('post-A');

    AccountIdentity.setAccountKey('account-A');

    expect(provider.commentsForPost('post-A'), hasLength(1));
  });

  test('same-account identity notification keeps loaded comments', () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityCommentsProvider(api: _GatedCommentsApi());
    addTearDown(provider.dispose);
    await provider.loadComments('post-A');

    // A wallet link re-issues the token: the notification fires, the account
    // does not change.
    AccountIdentity.notifyListenersChanged();

    expect(provider.commentsForPost('post-A'), hasLength(1));
  });
}
