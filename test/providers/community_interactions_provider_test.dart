import 'dart:async';
import 'dart:developer' show reachabilityBarrier;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/community_subject.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_session.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBackendApiService implements BackendApiService {
  int interactionStateCalls = 0;
  int createPostCalls = 0;
  int createRepostCalls = 0;
  int deleteRepostCalls = 0;
  int deletePostCalls = 0;
  final List<String> analyticsEvents = <String>[];

  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const <String>[],
    Iterable<String> commentIds = const <String>[],
  }) async {
    interactionStateCalls += 1;
    return CommunityInteractionStateBatch(
      posts: {
        for (final id in postIds)
          id: CommunityEntityInteractionState(
            id: id,
            isLiked: false,
            likeCount: 0,
            commentCount: 0,
            isBookmarked: false,
          ),
      },
    );
  }

  @override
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
  }) async {
    createPostCalls += 1;
    return _post(id: 'created-post').copyWith(
      content: content,
      category: category,
      mediaUrls: mediaUrls,
      tags: tags,
      mentions: mentions,
      subjectType: subjectType,
      subjectId: subjectId,
    );
  }

  @override
  Future<CommunityPost> createRepost({
    required String originalPostId,
    String? content,
  }) async {
    createRepostCalls += 1;
    return CommunityPost(
      id: 'repost-1',
      authorIdentityData: ProfileIdentityData.fromIdentityPayload(
        {
          'author': const {
            'displayName': 'Reposter',
            'walletAddress': 'reposter-wallet',
          }
        },
        fallbackLabel: 'Unknown author',
      ),
      content: content ?? '',
      timestamp: DateTime.utc(2026, 6, 15),
      postType: 'repost',
      originalPostId: originalPostId,
    );
  }

  @override
  Future<void> deleteRepost(String repostId) async {
    deleteRepostCalls += 1;
  }

  @override
  Future<void> deleteCommunityPost(String postId) async {
    deletePostCalls += 1;
  }

  @override
  Future<void> trackAnalyticsEvent({
    required String eventType,
    String? postId,
    String? targetType,
    String? targetId,
    String? eventCategory,
    Map<String, dynamic>? metadata,
  }) async {
    analyticsEvents.add(eventType);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GatedCommunityMutationApi extends _FakeBackendApiService {
  final Completer<CommunityPost> repostResult = Completer<CommunityPost>();
  final Completer<void> deleteRepostResult = Completer<void>();
  final Completer<void> deletePostResult = Completer<void>();
  final Completer<int?> commentLikeResult = Completer<int?>();
  final Completer<void> commentLikeStarted = Completer<void>();

  @override
  Future<CommunityPost> createRepost({
    required String originalPostId,
    String? content,
  }) =>
      repostResult.future;

  @override
  Future<void> deleteRepost(String repostId) => deleteRepostResult.future;

  @override
  Future<void> deleteCommunityPost(String postId) => deletePostResult.future;

  @override
  Future<int?> likeComment(String commentId) {
    if (!commentLikeStarted.isCompleted) commentLikeStarted.complete();
    return commentLikeResult.future;
  }
}

CommunityPost _post({
  String id = 'post-1',
  bool isLiked = true,
  bool isBookmarked = true,
  int shareCount = 0,
}) {
  return CommunityPost(
    id: id,
    authorIdentityData: ProfileIdentityData.fromIdentityPayload(
      {
        'author': const {
          'displayName': 'Feed Author',
          'username': 'feed_author',
          'walletAddress': 'feed-author-wallet',
        }
      },
      fallbackLabel: 'Unknown author',
    ),
    content: 'Feed payload post',
    timestamp: DateTime.utc(2026, 6, 14),
    likeCount: 7,
    commentCount: 3,
    shareCount: shareCount,
    isLiked: isLiked,
    isBookmarked: isBookmarked,
  );
}

/// A state read that stays in flight until the test releases it.
class _GatedInteractionApi extends _FakeBackendApiService {
  final Completer<CommunityInteractionStateBatch> _gate =
      Completer<CommunityInteractionStateBatch>();

  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const <String>[],
    Iterable<String> commentIds = const <String>[],
  }) {
    interactionStateCalls += 1;
    return _gate.future;
  }

  void release(
      {required bool isLiked, required int likeCount, required String postId}) {
    _gate.complete(CommunityInteractionStateBatch(posts: {
      postId: CommunityEntityInteractionState(
        id: postId,
        isLiked: isLiked,
        likeCount: likeCount,
        commentCount: 3,
        isBookmarked: false,
      ),
    }));
  }
}

class _GatedLikeMutationApi extends _FakeBackendApiService {
  final Completer<void> started = Completer<void>();
  final Completer<int?> result = Completer<int?>();

  @override
  Future<int?> likePost(String postId) {
    if (!started.isCompleted) started.complete();
    return result.future;
  }
}

class _GatedLikeListApi extends _FakeBackendApiService {
  final Completer<void> started = Completer<void>();
  final Completer<List<CommunityLikeUser>> result =
      Completer<List<CommunityLikeUser>>();

  @override
  Future<List<CommunityLikeUser>> getPostLikes(String postId) {
    if (!started.isCompleted) started.complete();
    return result.future;
  }

  @override
  Future<List<CommunityLikeUser>> getCommentLikes(String commentId) {
    if (!started.isCompleted) started.complete();
    return result.future;
  }
}

class _Wallet extends WalletProvider {
  _Wallet(String? address)
      : _address = address,
        super(deferInit: true);

  String? _address;

  @override
  String? get currentWalletAddress => _address;

  void switchTo(String? address) {
    _address = address;
    notifyListeners();
  }
}

void main() {
  tearDown(AccountIdentity.resetForTesting);

  test('account identity change clears and invalidates community state reads',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedInteractionApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final post = _post(id: 'post-A', isLiked: true);
    provider.applyServerPostState(post);

    final pending = provider.refreshPostStates([post]);
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();

    expect(provider.cachedPostState(post.id), isNull);
    api.release(isLiked: false, likeCount: 0, postId: post.id);
    await pending;
    expect(provider.cachedPostState(post.id), isNull);
  });

  test('same-account token refresh does not clear community state', () {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    addTearDown(provider.dispose);
    final post = _post(id: 'post-A');
    provider.applyServerPostState(post);

    // Credential refreshes for the same account do not announce an identity
    // change through AccountIdentity.
    AccountIdentity.setAccountKey('account-A');

    expect(provider.cachedPostState(post.id), isNotNull);
  });

  test('switching linked wallets clears the previous viewer flags', () {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-A');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    final post = _post(id: 'wallet-switch');
    provider.hydratePostsFromServer([post]);
    final session = provider.session;

    wallet.switchTo('wallet-B');

    expect(provider.cachedPostState(post.id), isNull);
    expect(provider.session, session + 1);
  });

  test('unlinking the active wallet clears the previous viewer flags', () {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-B');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    final post = _post(id: 'wallet-unlink');
    provider.hydratePostsFromServer([post]);
    final session = provider.session;

    wallet.switchTo(null);

    expect(provider.cachedPostState(post.id), isNull);
    expect(provider.session, session + 1);
  });

  test('notifying the same linked wallet does not reset viewer state', () {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-A');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    final post = _post(id: 'wallet-same');
    provider.hydratePostsFromServer([post]);
    final session = provider.session;

    wallet.switchTo(' wallet-A ');

    expect(provider.cachedPostState(post.id), isNotNull);
    expect(provider.session, session);
  });

  test('linking the first wallet clears walletless viewer flags', () {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet(null);
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    final post = _post(id: 'first-wallet-link');
    provider.hydratePostsFromServer([post]);
    final session = provider.session;

    wallet.switchTo('wallet-A');

    expect(provider.cachedPostState(post.id), isNull);
    expect(provider.session, session + 1);
  });

  test('one wallet then account change coalesces to one session reset', () {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-A');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    final session = provider.session;

    wallet.switchTo('wallet-B');
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();

    expect(provider.session, session + 1);
  });

  test('an account change then a wallet change in a later turn reset twice',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-A');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    // Binding a first wallet is itself a reset: let that turn end, so the
    // flags start clear and the case tests only the change under it.
    await Future<void>.delayed(Duration.zero);
    final session = provider.session;

    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    expect(provider.session, session + 1);
    // The coalescing ends with the turn: a later, separate change counts.
    await Future<void>.delayed(Duration.zero);
    wallet.switchTo('wallet-B');

    expect(provider.session, session + 2);
  });

  test('a wallet change then an account change in a later turn reset twice',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-A');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    // Binding a first wallet is itself a reset: let that turn end, so the
    // flags start clear and the case tests only the change under it.
    await Future<void>.delayed(Duration.zero);
    final session = provider.session;

    wallet.switchTo('wallet-B');
    expect(provider.session, session + 1);
    await Future<void>.delayed(Duration.zero);
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();

    expect(provider.session, session + 2);
  });

  test('wallet changes for a guest do not reset public interaction state', () {
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-A');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    final post = _post(id: 'guest-wallet-change');
    provider.hydratePostsFromServer([post]);
    final session = provider.session;

    wallet.switchTo('wallet-B');

    expect(provider.cachedPostState(post.id), isNotNull);
    expect(provider.session, session);
  });

  test('a same-account identity notification keeps interaction state', () {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    addTearDown(provider.dispose);
    final post = _post(id: 'post-A');
    provider.applyServerPostState(post);

    // A wallet link or re-issued token announces the change, same account.
    AccountIdentity.notifyListenersChanged();

    expect(provider.cachedPostState(post.id), isNotNull);
  });

  test('a same-account identity notification keeps a read of A in flight',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedInteractionApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final post = _post(id: 'post-A', isLiked: false);

    final pending = provider.refreshPostStates([post]);
    AccountIdentity.notifyListenersChanged();
    api.release(isLiked: true, likeCount: 8, postId: post.id);
    await pending;

    expect(provider.cachedPostState(post.id)?.isLiked, isTrue);
  });

  test('r18 3 a flag read during a like cannot change what was confirmed',
      () async {
    final api = _GatedLikeMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final post = _post(isLiked: false);
    final write = provider.togglePostLike(post);
    await api.started.future;
    await provider.refreshPostStates([post]);
    api.result.complete(8);
    await write;
    expect((post.isLiked, post.likeCount), (true, 8));
    expect(provider.cachedPostState(post.id)?.isLiked, isTrue);
  });

  test('a second press on a like waits for the first answer', () async {
    final api = _GatedLikeMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final post = _post(isLiked: false);
    final copy = _post(isLiked: false);
    await provider.refreshPostStates([post, copy]);

    final first = provider.togglePostLike(post);
    await api.started.future;
    expect(await provider.togglePostLike(post), isFalse);
    expect(await provider.togglePostLike(copy), isFalse);
    api.result.complete(8);
    await first;

    expect((post.isLiked, post.likeCount), (true, 8));
    expect((copy.isLiked, copy.likeCount), (true, 8));
  });

  test('only the copies some page still holds are kept up to date', () async {
    final provider =
        CommunityInteractionsProvider(api: _FakeBackendApiService());
    addTearDown(provider.dispose);
    final feed = _post();
    final detail = _post();
    await provider.refreshPostStates([feed]);
    await provider.refreshPostStates([detail]);
    for (var i = 0; i < 20; i++) {
      await provider.refreshPostStates([_post()]);
    }
    await _collectGarbage();

    expect(provider.heldPostCopies(feed.id), 2);
    provider.recordPostBookmark(feed.id, true);
    expect((feed.isBookmarked, detail.isBookmarked), (true, true));
  });

  test('r18 6 leaving retires the pending like count before the refusal',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedLikeMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final post = _post(isLiked: false, isBookmarked: false);
    final pending = provider.togglePostLike(post);
    expect(provider.isPostLikeUnderWay(post.id), isTrue);
    await api.started.future;
    expect(post.likeCount, 8);
    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    final leaving = (post.isLiked, post.likeCount);
    api.result.completeError(StateError('refused'));
    await pending;
    expect(provider.isPostLikeUnderWay(post.id), isFalse);
    expect(leaving, (false, 7));
    expect((post.isLiked, post.likeCount), (false, 7));
  });

  test('late post-like success from A cannot repopulate B interaction state',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedLikeMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final post = _post(id: 'post-A', isLiked: false);

    final pending = provider.togglePostLike(post);
    await api.started.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    expect(provider.cachedPostState(post.id), isNull);

    api.result.complete(8);
    await pending;
    expect(provider.cachedPostState(post.id), isNull);
  });

  test('late post-like error from A cannot restore A interaction state',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedLikeMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final post = _post(id: 'post-A', isLiked: false);

    final pending = provider.togglePostLike(post);
    await api.started.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();

    api.result.completeError(StateError('synthetic A failure'));
    await expectLater(pending, completes);
    expect(provider.cachedPostState(post.id), isNull);
  });

  test('a read that was in flight does not undo a newer confirmed like',
      () async {
    final api = _GatedInteractionApi();
    final provider = CommunityInteractionsProvider(api: api);
    final post = _post(isLiked: false); // likeCount 7

    final pending = provider.refreshPostStates([post]);
    // The like is confirmed while the read is still out.
    post
      ..isLiked = true
      ..likeCount = 8;
    provider.applyServerPostState(post);
    // The older read lands last and still says "not liked, 7".
    api.release(isLiked: false, likeCount: 7, postId: post.id);
    await pending;

    expect(post.isLiked, isTrue);
    expect(post.likeCount, 8);
    expect(provider.cachedPostState(post.id)!.likeCount, 8);
  });

  test('feed posts hydrate their state without an immediate refresh', () async {
    final api = _FakeBackendApiService();
    final provider = CommunityInteractionsProvider(api: api);
    final post = _post();

    provider.hydratePostsFromServer([post]);

    expect(api.interactionStateCalls, 0);
    final cached = provider.cachedPostState(post.id);
    expect(cached, isNotNull);
    expect(cached!.isLiked, isTrue);
    expect(cached.isBookmarked, isTrue);
    expect(cached.likeCount, 7);
    expect(cached.commentCount, 3);
  });

  test('createCommunityPost tracks and hydrates created post state', () async {
    final api = _FakeBackendApiService();
    final provider = CommunityInteractionsProvider(api: api);

    final created = await provider.createCommunityPost(
      content: 'Hello',
      category: 'post',
      normalizePost: (post) => post.copyWith(subjectType: 'artwork'),
    );

    expect(api.createPostCalls, 1);
    expect(created.id, 'created-post');
    expect(created.subjectType, 'artwork');
    expect(provider.cachedPostState(created.id), isNotNull);
  });

  test('createRepost updates original share count and tracks analytics',
      () async {
    final api = _FakeBackendApiService();
    final provider = CommunityInteractionsProvider(api: api);
    final original = _post(shareCount: 2);

    final repost = await provider.createRepost(
      originalPost: original,
      content: 'Worth seeing',
    );
    await Future<void>.delayed(Duration.zero);

    expect(api.createRepostCalls, 1);
    expect(repost.originalPostId, original.id);
    expect(original.shareCount, 3);
    expect(provider.cachedPostState(original.id), isNotNull);
    expect(provider.cachedPostState(repost.id), isNotNull);
    expect(api.analyticsEvents, contains('repost_created'));
  });

  test('delete mutations clear cached post state', () async {
    final api = _FakeBackendApiService();
    final provider = CommunityInteractionsProvider(api: api);
    final post = _post();
    provider.hydratePostsFromServer([post]);

    await provider.deleteCommunityPost(post);

    expect(api.deletePostCalls, 1);
    expect(provider.cachedPostState(post.id), isNull);
    expect(provider.isPostDeleted(post.id), isTrue);

    final repost = _post(id: 'repost-1');
    provider.hydratePostsFromServer([repost]);
    await provider.deleteRepost(repost);
    await Future<void>.delayed(Duration.zero);

    expect(api.deleteRepostCalls, 1);
    expect(provider.cachedPostState(repost.id), isNull);
    expect(provider.isPostDeleted(repost.id), isTrue);
    expect(api.analyticsEvents, contains('repost_deleted'));
  });

  test('late repost completion cannot repopulate the next account state',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedCommunityMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final original = _post(id: 'original-A', shareCount: 4);
    final pending = provider.createRepost(originalPost: original);

    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    final newSession = provider.session;
    api.repostResult.complete(_post(id: 'repost-A'));
    Object? failure;
    try {
      await pending;
    } catch (error) {
      failure = error;
    }

    expect(failure, isNotNull,
        reason: 'the caller must be told that the completion was discarded');
    expect(provider.session, newSession);
    expect(provider.cachedPostState('repost-A'), isNull);
    expect(provider.isPostDeleted('repost-A'), isFalse);
    expect(original.shareCount, 4);
    expect(api.analyticsEvents, isNot(contains('repost_created')));
  });

  test('late delete completions cannot mark a post deleted in the next session',
      () async {
    for (final isRepost in [false, true]) {
      AccountIdentity.setAccountKey('account-A');
      final api = _GatedCommunityMutationApi();
      final provider = CommunityInteractionsProvider(api: api);
      addTearDown(provider.dispose);
      final post = _post(id: isRepost ? 'repost-A' : 'post-A');
      provider.hydratePostsFromServer([post]);
      final pending = isRepost
          ? provider.deleteRepost(post)
          : provider.deleteCommunityPost(post);

      AccountIdentity.setAccountKey('account-B');
      AccountIdentity.notifyListenersChanged();
      final newSession = provider.session;
      if (isRepost) {
        api.deleteRepostResult.complete();
      } else {
        api.deletePostResult.complete();
      }
      Object? failure;
      try {
        await pending;
      } catch (error) {
        failure = error;
      }

      expect(failure, isNotNull);
      expect(provider.session, newSession);
      expect(provider.isPostDeleted(post.id), isFalse);
      expect(api.analyticsEvents, isNot(contains('repost_deleted')));
    }
  });

  test('late comment-like response does not write or notify after reset',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedCommunityMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final comment = Comment(
      id: 'comment-A',
      content: 'Comment',
      timestamp: DateTime.utc(2026),
      likeCount: 3,
    );
    var notifications = 0;
    provider.addListener(() => notifications++);

    final pending = provider.toggleCommentLike(
      postId: 'post-A',
      comment: comment,
    );
    await api.commentLikeStarted.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    final notificationsAfterReset = notifications;
    api.commentLikeResult.complete(40);
    await expectLater(pending, throwsA(isA<CommunitySessionChanged>()));

    expect(comment.likeCount, 4,
        reason:
            'the detached A comment keeps only its pre-reset optimistic edit');
    expect(notifications, notificationsAfterReset,
        reason: 'the stale completion must not notify B consumers');
  });

  test('a second press on a comment like waits for the first answer', () async {
    AccountIdentity.setAccountKey('account-A');
    final api = _GatedCommunityMutationApi();
    final provider = CommunityInteractionsProvider(api: api);
    addTearDown(provider.dispose);
    final comment = Comment(
      id: 'comment-A',
      content: 'Comment',
      timestamp: DateTime.utc(2026),
      likeCount: 3,
    );

    final like = provider.toggleCommentLike(
      postId: 'post-A',
      comment: comment,
    );
    await api.commentLikeStarted.future;
    await provider.toggleCommentLike(postId: 'post-A', comment: comment);
    expect(comment.isLiked, isTrue);
    expect(comment.likeCount, 4);

    api.commentLikeResult.complete(4);
    await like;
    expect(comment.isLiked, isTrue);
    expect(comment.likeCount, 4);
  });

  test('late like-list reads report account cancellation', () async {
    for (final load in ['post', 'comment']) {
      AccountIdentity.setAccountKey('account-A');
      final api = _GatedLikeListApi();
      final provider = CommunityInteractionsProvider(api: api);
      final pending = load == 'post'
          ? provider.loadPostLikes('post-A')
          : provider.loadCommentLikes('comment-A');
      await api.started.future;

      AccountIdentity.setAccountKey('account-B');
      AccountIdentity.notifyListenersChanged();
      var notifications = 0;
      provider.addListener(() => notifications++);
      api.result.complete(const <CommunityLikeUser>[]);

      await expectLater(pending, throwsA(isA<CommunitySessionChanged>()));
      expect(notifications, 0);
      expect(
        load == 'post'
            ? provider.cachedPostLikes('post-A')
            : provider.cachedCommentLikes('comment-A'),
        isNull,
      );
      provider.dispose();
    }
  });
}

Future<void> _collectGarbage() async {
  final barrier = reachabilityBarrier;
  final filler = <List<int>>[];
  while (reachabilityBarrier < barrier + 2) {
    filler.add(List<int>.filled(100000, 0));
    if (filler.length > 100) filler.removeAt(0);
    await Future<void>.delayed(Duration.zero);
  }
}
