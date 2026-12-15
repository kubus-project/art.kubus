import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/account_session_fixture.dart';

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
  int get calls => _calls;
  final Completer<void> staleRequestStarted = Completer<void>();
  final Completer<List<Comment>> staleResponse = Completer<List<Comment>>();

  @override
  Future<List<Comment>> getComments({
    required String postId,
    int page = 1,
    int limit = 50,
    bool allowSnapshot = true,
    void Function()? onSnapshot,
  }) {
    _calls += 1;
    if (_calls == 1) {
      return Future<List<Comment>>.value([_comment('comment-A')]);
    }
    staleRequestStarted.complete();
    return staleResponse.future;
  }

  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const [],
    Iterable<String> commentIds = const [],
    Iterable<String> artworkIds = const [],
  }) async =>
      CommunityInteractionStateBatch(
        comments: {
          for (final id in commentIds)
            id: CommunityEntityInteractionState(id: id, isLiked: true),
        },
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CommentsWithInteractionReadCount implements BackendApiService {
  int interactionReads = 0;

  @override
  Future<List<Comment>> getComments({
    required String postId,
    int page = 1,
    int limit = 50,
    bool allowSnapshot = true,
    void Function()? onSnapshot,
  }) async =>
      [_comment(postId)];

  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const [],
    Iterable<String> commentIds = const [],
    Iterable<String> artworkIds = const [],
  }) async {
    interactionReads++;
    return const CommunityInteractionStateBatch();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThreadApi implements BackendApiService {
  Object? writeError;
  List<Comment>? recovered;
  Completer<void>? holdWrite;
  Future<void> _write() async {
    writes++;
    await holdWrite?.future;
    if (writeError case final error?) throw error;
  }

  int reads = 0;
  int writes = 0;
  final refresh = Completer<List<Comment>>();
  final stale = Completer<List<Comment>>();
  bool holdOldRead = false;
  bool firstSnapshot = false;
  final snapshotAllowed = <bool>[];

  @override
  Future<List<Comment>> getComments(
      {required String postId,
      int page = 1,
      int limit = 50,
      bool allowSnapshot = true,
      void Function()? onSnapshot}) async {
    snapshotAllowed.add(allowSnapshot);
    reads++;
    if (reads == 1 && firstSnapshot) onSnapshot?.call();
    if (reads == 1) return [_comment('one'), _comment('two')];
    if (holdOldRead && reads == 2) return stale.future;
    if (!refresh.isCompleted) return refresh.future;
    return recovered ?? [_comment('two')];
  }

  @override
  Future<void> deleteComment(String commentId) async {
    await _write();
  }

  @override
  Future<Comment> editComment(
      {required String commentId, required String content}) async {
    await _write();
    return _comment(commentId).copyWith(content: content);
  }

  @override
  Future<Comment> createComment(
      {required String postId,
      required String content,
      String? parentCommentId}) async {
    await _write();
    return _comment('reply').copyWith(content: content);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(AccountIdentity.resetForTesting);

  test('comment interaction refresh asks the profile owner, not the key',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final profile = ProfileProvider();
    final api = _CommentsWithInteractionReadCount();
    final provider = CommunityCommentsProvider(api: api)
      ..bindProfileProvider(profile);
    addTearDown(provider.dispose);
    addTearDown(profile.dispose);
    addTearDown(AccountSessionFixture.end);

    // A session scope key alone is not the owner's signed-in answer.
    await provider.loadComments('guest-post');
    expect(api.interactionReads, 0);

    AccountSessionFixture.start(accountId: 'account-A');
    profile.setCurrentUser(
      UserProfile(
        id: 'profile-row-A',
        userId: 'account-A',
        walletAddress: '',
        username: 'account_a',
        displayName: 'Account A',
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
    expect(profile.isSignedIn, isTrue);

    await provider.loadComments('signed-in-post');
    expect(api.interactionReads, 1);
  });

  test('an unbound reader refreshes for an account scope present at creation',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _CommentsWithInteractionReadCount();
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);

    await provider.loadComments('account-post');

    expect(api.interactionReads, 1);
  });

  test('an unbound reader stops refreshing after its account scope clears',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _CommentsWithInteractionReadCount();
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);
    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();

    await provider.loadComments('guest-post');

    expect(api.interactionReads, 0);
  });

  for (final action in ['add', 'edit', 'delete']) {
    Future<void> write(CommunityCommentsProvider provider) => switch (action) {
          'add' => provider.addComment(postId: 'post', content: 'New'),
          'edit' => provider.editComment(
              postId: 'post', commentId: 'one', content: 'New'),
          _ => provider.deleteComment(postId: 'post', commentId: 'one'),
        };
    final saved = [
      if (action != 'delete')
        _comment('one')
            .copyWith(content: action == 'edit' ? 'New' : 'A comment'),
      _comment('two'),
      if (action == 'add') _comment('three').copyWith(content: 'New'),
    ];
    for (final failedRead in [false, true]) {
      test(
          'lost $action response uses a live read only, failedRead=$failedRead',
          () async {
        final api = _ThreadApi()
          ..writeError = TimeoutException('lost')
          ..recovered = saved;
        final provider = CommunityCommentsProvider(api: api);
        addTearDown(provider.dispose);
        await provider.loadComments('post');
        final result = write(provider).then((_) => true, onError: (_) => false);
        await Future<void>.delayed(Duration.zero);
        expect(api.snapshotAllowed, [true, false]);
        if (failedRead) {
          api.refresh.completeError(StateError('offline'));
          expect(await result, isFalse);
          await provider.loadComments('post');
        } else {
          api.refresh.complete(saved);
          expect(await result, action != 'add');
        }
        await provider.loadComments('post');
        expect(api.snapshotAllowed, [true, false, if (failedRead) false]);
        expect(api.writes, 1);
        expect(provider.commentsForPost('post'), saved);
      });
    }

    test('lost $action blocks double tap and ignores stale failure', () async {
      final api = _ThreadApi()
        ..holdOldRead = true
        ..writeError = TimeoutException('dropped');
      final provider = CommunityCommentsProvider(api: api);
      addTearDown(provider.dispose);
      await provider.loadComments('post');
      final stale = provider.loadComments('post', force: true);
      final first = write(provider).then((_) => true, onError: (_) => false);
      await Future<void>.delayed(Duration.zero);
      await expectLater(write(provider), throwsA(isA<CommentWriteCancelled>()));
      api.refresh.complete(saved);
      expect(await first, action != 'add');
      api.stale.completeError(TimeoutException('old'));
      await stale;
      expect(api.snapshotAllowed, [true, false, false]);
      expect(api.writes, 1);
      expect(provider.errorForPost('post'), isNull);
      expect(provider.commentsForPost('post'), saved);
    });

    if (action != 'add') {
      test('unchanged live row after lost $action permits explicit retry',
          () async {
        final api = _ThreadApi()..writeError = TimeoutException('lost');
        final provider = CommunityCommentsProvider(api: api);
        addTearDown(provider.dispose);
        await provider.loadComments('post');
        final failed =
            expectLater(write(provider), throwsA(isA<TimeoutException>()));
        await Future<void>.delayed(Duration.zero);
        api.refresh.complete([_comment('one')]);
        await failed;
        expect(api.writes, 1);
        api.writeError = null;
        await write(provider);
        expect(api.writes, 2);
      });
    }

    test('refused $action leaves the thread alone', () async {
      final api = _ThreadApi()
        ..writeError = const BackendApiRequestException(
            statusCode: 403, path: '/comments');
      final provider = CommunityCommentsProvider(api: api);
      addTearDown(provider.dispose);
      await provider.loadComments('post');
      await expectLater(
          write(provider), throwsA(isA<BackendApiRequestException>()));
      expect(api.reads, 1);
      expect(provider.totalCountForPost('post'), 2);
    });

    for (final losesAnswer in [false, true]) {
      test(
          'late $action write and repeated tap across accounts lost=$losesAnswer',
          () async {
        AccountIdentity.setAccountKey('A');
        final gate = Completer<void>();
        final api = _ThreadApi()
          ..holdWrite = gate
          ..writeError = losesAnswer ? TimeoutException('lost') : null;
        final provider = CommunityCommentsProvider(api: api);
        addTearDown(provider.dispose);
        await provider.loadComments('post');
        final replies = [
          for (var i = 0; i < 2; i++)
            write(provider).then((_) => true, onError: (_) => false)
        ];
        AccountIdentity.setAccountKey('B');
        AccountIdentity.notifyListenersChanged();
        gate.complete();
        expect(await Future.wait(replies), [false, false]);
        expect(api.writes, 1);
        expect(api.reads, 1);
        expect(provider.commentsForPost('post'), isEmpty);
      });
    }

    test('late $action recovery cannot cross accounts', () async {
      AccountIdentity.setAccountKey('A');
      final api = _ThreadApi()..writeError = TimeoutException('lost');
      final provider = CommunityCommentsProvider(api: api);
      addTearDown(provider.dispose);
      await provider.loadComments('post');
      final result = write(provider).then((_) => true, onError: (_) => false);
      await Future<void>.delayed(Duration.zero);
      expect(api.reads, 2);
      AccountIdentity.setAccountKey('B');
      AccountIdentity.notifyListenersChanged();
      api.refresh.complete(saved);
      expect(await result, isFalse);
      expect(provider.commentsForPost('post'), isEmpty);
      expect(provider.errorForPost('post'), isNull);
    });
  }

  test('live confirmation of a last deletion supersedes the first snapshot',
      () async {
    final api = _ThreadApi()
      ..firstSnapshot = true
      ..writeError = TimeoutException('lost');
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);
    await provider.loadComments('post');
    final deletion = provider.deleteComment(postId: 'post', commentId: 'one');
    await Future<void>.delayed(Duration.zero);
    api.refresh.complete([]);
    await deletion;
    await provider.loadComments('post', force: true);
    expect(api.snapshotAllowed, [true, false, false]);
  });

  test('lost delete cannot be confirmed by a partial page', () async {
    final api = _ThreadApi()..writeError = TimeoutException('dropped');
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);
    await provider.loadComments('post');
    final deletion = provider.deleteComment(postId: 'post', commentId: 'one');
    await Future<void>.delayed(Duration.zero);
    api.refresh.complete(List.generate(200, (i) => _comment('row-$i')));
    await expectLater(deletion, throwsA(isA<TimeoutException>()));
    expect(provider.errorForPost('post'), isNull);
    expect(provider.hasLoadedComments('post'), isFalse);
    expect(provider.displayCountForPost('post', knownCount: 250), 250);
    api.writeError = null;
    await provider.deleteComment(postId: 'post', commentId: 'one');
    expect(api.snapshotAllowed, [true, false, false]);
    expect(api.writes, 2);
  });

  test('lost reply never infers success from the returned text and parent',
      () async {
    final api = _ThreadApi()
      ..writeError =
          const BackendApiRequestException(statusCode: 504, path: '/comments');
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);
    await provider.loadComments('post');
    final sent = provider.addComment(
        postId: 'post', parentCommentId: 'one', content: 'Same');
    await Future<void>.delayed(Duration.zero);
    api.refresh.complete([
      Comment(
          id: 'other',
          parentCommentId: 'one',
          content: 'Same',
          timestamp: DateTime.utc(2020))
    ]);
    await expectLater(sent, throwsA(isA<CommentSendUnconfirmed>()));
    expect(api.snapshotAllowed, [true, false]);
    expect(api.writes, 1);
  });

  test('lost add does not claim an older identical comment', () async {
    final api = _ThreadApi()..writeError = TimeoutException('lost');
    final provider = CommunityCommentsProvider(api: api);
    addTearDown(provider.dispose);
    await provider.loadComments('post');
    final result = provider
        .addComment(postId: 'post', content: 'A comment')
        .then((_) => true, onError: (_) => false);
    await Future<void>.delayed(Duration.zero);
    expect(api.reads, 2);
    api.refresh.complete([_comment('one'), _comment('two')]);
    expect(await result, isFalse);
    expect(api.writes, 1);
  });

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

  test('dispose drops a held comments read and blocks a later request',
      () async {
    final api = _GatedCommentsApi();
    final provider = CommunityCommentsProvider(api: api);
    await provider.loadComments('post-A');
    final pending = provider.loadComments('post-A', force: true);
    await api.staleRequestStarted.future;

    var notifications = 0;
    provider.addListener(() => notifications++);
    provider.dispose();
    final commentsAtDispose = provider.commentsForPost('post-A');
    final notificationsAtDispose = notifications;
    final callsAtDispose = api.calls;

    await provider.loadComments('post-A', force: true);
    api.staleResponse.complete([_comment('late-after-dispose')]);
    await pending;

    expect(api.calls, callsAtDispose,
        reason: 'a disposed provider must not dispatch another read');
    expect(provider.commentsForPost('post-A'), commentsAtDispose);
    expect(notifications, notificationsAtDispose);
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
