import 'dart:async';

import 'package:art_kubus/core/deep_link_bootstrap_screen.dart'
    show publicPresentationApiId;
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/artwork_comment.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeArtworkApi implements ArtworkBackendApi, ArtworkCurrentMediaApi {
  int getArtworkCalls = 0;
  int currentMediaCalls = 0;
  final callOrder = <String>[];
  final requestedIds = <String>[];
  final editCommentContents = <String>[];
  final editCommentIds = <String>[];
  final Map<String, Completer<ArtworkComment>> editCommentAnswers = {};
  final List<Future<List<ArtworkComment>>> commentReadAnswers = [];
  final List<String> commentReadWorkIds = [];
  final List<String> addedCommentContents = [];
  final Map<String, Completer<int?>> likeCommentAnswers = {};
  final Map<String, Completer<int?>> unlikeCommentAnswers = {};
  int deleteCommentCalls = 0;
  Completer<Artwork>? completer;
  Completer<List<Artwork>>? artworksCompleter;
  Completer<ArtworkComment>? editCommentCompleter;
  Completer<ArtworkComment>? createCommentCompleter;
  Completer<int?>? deleteCommentCompleter;

  @override
  Future<Artwork> getArtwork(String artworkId) {
    callOrder.add('detail');
    getArtworkCalls += 1;
    requestedIds.add(artworkId);
    final c = completer;
    if (c != null) return c.future;
    throw StateError('completer not set');
  }

  @override
  @override
  int get authSessionEpoch => 0;

  @override
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    required bool includeAuth,
  }) async {
    callOrder.add('current');
    currentMediaCalls += 1;
    requestedIds.add(identifier);
    final c = completer;
    if (c == null) throw StateError('completer not set');
    return ArtworkCurrentMediaDetail(
      artwork: await c.future,
      publicMediaAllowed: true,
    );
  }

  // Unused endpoints for these tests.
  @override
  Future<List<Artwork>> getArtworks({
    String? category,
    bool? arEnabled,
    int page = 1,
    int limit = 20,
    String? walletAddress,
    bool includePrivateForWallet = false,
    List<String>? ids,
    bool mine = false,
    String? authorProfileId,
  }) {
    final c = artworksCompleter;
    if (c != null) return c.future;
    throw UnimplementedError();
  }

  @override
  Future<Artwork?> updateArtwork(
          String artworkId, Map<String, dynamic> updates) =>
      throw UnimplementedError();

  @override
  Future<Artwork?> publishArtwork(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<Artwork?> unpublishArtwork(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<int?> likeArtwork(String artworkId) => throw UnimplementedError();

  @override
  Future<int?> unlikeArtwork(String artworkId) => throw UnimplementedError();

  @override
  Future<int?> discoverArtworkWithCount(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<int?> recordArtworkView(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<List<ArtworkComment>> getArtworkComments({
    required String artworkId,
    int page = 1,
    int limit = 50,
  }) {
    commentReadWorkIds.add(artworkId);
    if (commentReadAnswers.isNotEmpty) {
      return commentReadAnswers.removeAt(0);
    }
    return Future<List<ArtworkComment>>.value(comments);
  }

  List<ArtworkComment> comments = const [];

  @override
  Future<ArtworkComment> createArtworkComment({
    required String artworkId,
    required String content,
    String? parentCommentId,
  }) {
    addedCommentContents.add(content);
    final pending = createCommentCompleter;
    if (pending == null) throw UnimplementedError();
    return pending.future;
  }

  @override
  Future<ArtworkComment> editArtworkComment({
    required String commentId,
    required String content,
  }) {
    editCommentIds.add(commentId);
    editCommentContents.add(content);
    final pending = editCommentAnswers[commentId] ?? editCommentCompleter;
    if (pending == null) throw UnimplementedError();
    return pending.future;
  }

  @override
  Future<int?> deleteArtworkComment(String commentId) {
    deleteCommentCalls += 1;
    final pending = deleteCommentCompleter;
    if (pending == null) throw UnimplementedError();
    return pending.future;
  }

  @override
  Future<int?> likeComment(String commentId) {
    final pending = likeCommentAnswers[commentId];
    if (pending == null) throw UnimplementedError();
    return pending.future;
  }

  @override
  Future<int?> unlikeComment(String commentId) {
    final pending = unlikeCommentAnswers[commentId];
    if (pending == null) throw UnimplementedError();
    return pending.future;
  }
}

void main() {
  setUp(() {
    AccountIdentity.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(AccountIdentity.resetForTesting);

  test('a second edit of the same comment is refused until the first settles',
      () async {
    final api = _FakeArtworkApi()
      ..editCommentCompleter = Completer<ArtworkComment>();
    final provider = ArtworkProvider(backendApi: api);
    final first = provider.editArtworkComment(
      artworkId: 'art-1',
      commentId: 'comment-1',
      content: 'First words',
    );

    await expectLater(
      provider.editArtworkComment(
        artworkId: 'art-1',
        commentId: 'comment-1',
        content: 'Second words',
      ),
      throwsA(isA<ArtworkCommentEditAlreadyInFlightException>()),
    );
    expect(api.editCommentContents, <String>['First words']);

    api.editCommentCompleter!.complete(
      ArtworkComment(
        id: 'comment-1',
        artworkId: 'art-1',
        userId: 'owner-1',
        userName: 'Owner',
        content: 'First words',
        createdAt: DateTime.utc(2026),
      ),
    );
    await first;
    await provider.editArtworkComment(
      artworkId: 'art-1',
      commentId: 'comment-1',
      content: 'Second words',
    );
    expect(api.editCommentContents, <String>['First words', 'Second words']);
    provider.dispose();
  });

  for (final olderReadFails in <bool>[false, true]) {
    test(
        'N420 older comment read cannot replace a later edit answer (fails=$olderReadFails)',
        () async {
      ArtworkComment comment(String id, String content) => ArtworkComment(
            id: id,
            artworkId: 'art-1',
            userId: 'owner-1',
            userName: 'Owner',
            content: content,
            createdAt: DateTime.utc(2026, id == 'comment-1' ? 1 : 2),
          );

      final api = _FakeArtworkApi()
        ..comments = <ArtworkComment>[
          comment('comment-1', 'First before'),
          comment('comment-2', 'Second before'),
        ];
      final provider = ArtworkProvider(backendApi: api);
      addTearDown(provider.dispose);
      provider.addOrUpdateArtwork(_artwork('art-1').copyWith(commentsCount: 0));
      await provider.loadComments('art-1');
      expect(provider.getArtworkById('art-1')!.reportedCommentsCount, 2);

      final firstWrite = Completer<ArtworkComment>();
      final secondWrite = Completer<ArtworkComment>();
      final olderRead = Completer<List<ArtworkComment>>();
      final newerRead = Completer<List<ArtworkComment>>();
      api.editCommentAnswers['comment-1'] = firstWrite;
      api.editCommentAnswers['comment-2'] = secondWrite;
      api.commentReadAnswers
        ..add(olderRead.future)
        ..add(newerRead.future);

      final firstEdit = provider.editArtworkComment(
        artworkId: 'art-1',
        commentId: 'comment-1',
        content: 'First after edit',
      );
      final secondEdit = provider.editArtworkComment(
        artworkId: 'art-1',
        commentId: 'comment-2',
        content: 'Second after edit',
      );
      expect(api.editCommentIds, <String>['comment-1', 'comment-2']);

      firstWrite.complete(comment('comment-1', 'First after edit'));
      await Future<void>.delayed(Duration.zero);
      expect(api.commentReadWorkIds, <String>['art-1', 'art-1']);

      secondWrite.complete(comment('comment-2', 'Second after edit'));
      await Future<void>.delayed(Duration.zero);
      expect(api.commentReadWorkIds, <String>['art-1', 'art-1', 'art-1']);
      newerRead.complete(<ArtworkComment>[
        comment('comment-1', 'First after edit'),
        comment('comment-2', 'Second after edit'),
      ]);
      await secondEdit;

      expect(
        provider.getComments('art-1').map((item) => item.content),
        <String>['First after edit', 'Second after edit'],
        reason: 'N420 newest read applies both edits',
      );
      expect(provider.getArtworkById('art-1')!.reportedCommentsCount, 2,
          reason: 'N420 newest read owns the count');
      expect(provider.isLoading('load_comments_art-1'), isFalse,
          reason: 'N420 newest read owns loading state');
      expect(provider.commentLoadError('art-1'), isNull,
          reason: 'N420 newest successful read clears its error');

      if (olderReadFails) {
        olderRead.completeError(StateError('older thread read failed'));
      } else {
        olderRead.complete(<ArtworkComment>[
          comment('comment-1', 'First after edit'),
        ]);
      }
      await firstEdit;

      expect(
        provider.getComments('art-1').map((item) => item.content),
        <String>['First after edit', 'Second after edit'],
        reason: 'N420 stale success or failure cannot replace the thread',
      );
      expect(provider.getArtworkById('art-1')!.reportedCommentsCount, 2,
          reason: 'N420 stale read cannot replace the count');
      expect(provider.isLoading('load_comments_art-1'), isFalse,
          reason: 'N420 stale read cannot change loading state');
      expect(provider.commentLoadError('art-1'), isNull,
          reason: 'N420 stale failure cannot replace current error state');
      expect(provider.error, isNull,
          reason: 'N420 stale failure cannot set the provider error');
    });
  }

  for (final holdAccountBRead in <bool>[false, true]) {
    test(
        'old comment write refusals cannot alter account B with held read $holdAccountBRead',
        () async {
      AccountIdentity.setAccountKey('art-account-a');
      final api = _FakeArtworkApi()
        ..comments = <ArtworkComment>[
          _comment('comment-x', 'A words X'),
          _comment('comment-y', 'A words Y'),
          _comment('comment-z', 'A words Z', liked: true, likes: 8),
        ]
        ..createCommentCompleter = Completer<ArtworkComment>()
        ..editCommentAnswers['comment-x'] = Completer<ArtworkComment>()
        ..deleteCommentCompleter = Completer<int?>()
        ..unlikeCommentAnswers['comment-z'] = Completer<int?>();
      final provider = ArtworkProvider(backendApi: api);
      addTearDown(provider.dispose);
      provider.addOrUpdateArtwork(_artwork('art-1').copyWith(commentsCount: 0));
      await provider.loadComments('art-1');

      final add = provider.addComment(
        artworkId: 'art-1',
        content: 'A new comment',
      );
      final edit = provider.editArtworkComment(
        artworkId: 'art-1',
        commentId: 'comment-x',
        content: 'A edited X',
      );
      final delete = provider.deleteArtworkComment(
        artworkId: 'art-1',
        commentId: 'comment-y',
      );
      final unlike = provider.toggleCommentLike('art-1', 'comment-z');
      expect(provider.getComments('art-1').last.isLikedByCurrentUser, isFalse);

      AccountIdentity.setAccountKey('art-account-b');
      await AccountIdentity.notifyChanged();
      provider.addOrUpdateArtwork(_artwork('art-1').copyWith(commentsCount: 0));
      final accountB = <ArtworkComment>[
        _comment('comment-x', 'B words X'),
        _comment('comment-y', 'B words Y', liked: true, likes: 12),
        _comment('comment-z', 'B words Z', likes: 3),
      ];
      api.comments = accountB;
      final heldRead = Completer<List<ArtworkComment>>();
      api.commentReadAnswers.add(
        holdAccountBRead ? heldRead.future : Future.value(accountB),
      );
      final read = provider.loadComments('art-1');
      if (!holdAccountBRead) await read;

      api.createCommentCompleter!.completeError(StateError('A add refused'));
      api.editCommentAnswers['comment-x']!
          .completeError(StateError('A edit refused'));
      api.deleteCommentCompleter!.completeError(StateError('A delete refused'));
      api.unlikeCommentAnswers['comment-z']!
          .completeError(StateError('A unlike refused'));
      await expectLater(add, throwsA(isA<StateError>()));
      await expectLater(edit, throwsA(isA<StateError>()));
      await expectLater(delete, throwsA(isA<StateError>()));
      await expectLater(unlike, throwsA(isA<StateError>()));

      if (holdAccountBRead) {
        heldRead.complete(accountB);
        await read;
      }

      expect(
        provider.getComments('art-1').map((item) => item.content),
        <String>['B words X', 'B words Y', 'B words Z'],
      );
      expect(provider.getComments('art-1')[1].isLikedByCurrentUser, isTrue);
      expect(provider.getComments('art-1')[2].isLikedByCurrentUser, isFalse);
      expect(provider.getArtworkById('art-1')!.reportedCommentsCount, 3);
      expect(api.commentReadWorkIds, <String>['art-1', 'art-1']);
      expect(provider.commentSubmitError('art-1'), isNull);
      expect(provider.commentLoadError('art-1'), isNull);
      expect(provider.error, isNull);
    });
  }

  test('a refused edit leaves another edit read current', () async {
    final api = _FakeArtworkApi()
      ..comments = <ArtworkComment>[
        _comment('comment-x', 'X before'),
        _comment('comment-y', 'Y before'),
      ];
    final provider = ArtworkProvider(backendApi: api);
    addTearDown(provider.dispose);
    provider.addOrUpdateArtwork(_artwork('art-1').copyWith(commentsCount: 0));
    await provider.loadComments('art-1');

    final xAnswer = Completer<ArtworkComment>();
    final yAnswer = Completer<ArtworkComment>();
    final xRead = Completer<List<ArtworkComment>>();
    api.editCommentAnswers['comment-x'] = xAnswer;
    api.editCommentAnswers['comment-y'] = yAnswer;
    api.commentReadAnswers.add(xRead.future);
    final editX = provider.editArtworkComment(
      artworkId: 'art-1',
      commentId: 'comment-x',
      content: 'X after edit',
    );
    final editY = provider.editArtworkComment(
      artworkId: 'art-1',
      commentId: 'comment-y',
      content: 'Y proposed edit',
    );

    xAnswer.complete(_comment('comment-x', 'X after edit'));
    await Future<void>.delayed(Duration.zero);
    yAnswer.completeError(StateError('Y edit refused'));
    await expectLater(editY, throwsA(isA<StateError>()));
    xRead.complete(<ArtworkComment>[
      _comment('comment-x', 'X after edit'),
      _comment('comment-y', 'Y before'),
    ]);
    await editX;

    expect(
      provider.getComments('art-1').map((item) => item.content),
      <String>['X after edit', 'Y before'],
    );
    expect(provider.commentSubmitError('art-1'), contains('Failed to edit'));
  });

  test('a failed like rolls back only its comment in the current thread',
      () async {
    final api = _FakeArtworkApi()
      ..comments = <ArtworkComment>[
        _comment('comment-like', 'Like target', likes: 5),
        _comment('comment-neighbour', 'Neighbour before'),
      ];
    final provider = ArtworkProvider(backendApi: api);
    addTearDown(provider.dispose);
    provider.addOrUpdateArtwork(_artwork('art-1').copyWith(commentsCount: 0));
    await provider.loadComments('art-1');

    final likeAnswer = Completer<int?>();
    final changedRead = Completer<List<ArtworkComment>>();
    api.likeCommentAnswers['comment-like'] = likeAnswer;
    final like = provider.toggleCommentLike('art-1', 'comment-like');
    api.commentReadAnswers.add(changedRead.future);
    final read = provider.loadComments('art-1', force: true);
    changedRead.complete(<ArtworkComment>[
      _comment('comment-like', 'Like target', likes: 5),
      _comment('comment-neighbour', 'Neighbour changed elsewhere'),
    ]);
    await read;

    likeAnswer.completeError(StateError('like refused'));
    await expectLater(like, throwsA(isA<StateError>()));

    expect(provider.getComments('art-1')[0].isLikedByCurrentUser, isFalse);
    expect(provider.getComments('art-1')[0].likesCount, 5);
    expect(
      provider.getComments('art-1')[1].content,
      'Neighbour changed elsewhere',
    );
  });

  test('a second press on a comment like waits for the first answer', () async {
    final api = _FakeArtworkApi()
      ..comments = <ArtworkComment>[
        _comment('comment-like', 'Like target', likes: 5),
      ];
    final provider = ArtworkProvider(backendApi: api);
    addTearDown(provider.dispose);
    await provider.loadComments('art-1');

    final likeAnswer = Completer<int?>();
    final unlikeAnswer = Completer<int?>();
    api.likeCommentAnswers['comment-like'] = likeAnswer;
    api.unlikeCommentAnswers['comment-like'] = unlikeAnswer;
    final like = provider.toggleCommentLike('art-1', 'comment-like');
    await provider.toggleCommentLike('art-1', 'comment-like');
    expect(provider.getComments('art-1')[0].isLikedByCurrentUser, isTrue);
    expect(provider.getComments('art-1')[0].likesCount, 6);

    likeAnswer.complete(6);
    await like;
    expect(provider.getComments('art-1')[0].isLikedByCurrentUser, isTrue);

    final unlike = provider.toggleCommentLike('art-1', 'comment-like');
    unlikeAnswer.complete(5);
    await unlike;
    expect(provider.getComments('art-1')[0].isLikedByCurrentUser, isFalse);
    expect(provider.getComments('art-1')[0].likesCount, 5);
  });

  test('a confirmed like starts a fresh read when an older read is pending',
      () async {
    final api = _FakeArtworkApi()
      ..comments = <ArtworkComment>[
        _comment('comment-like', 'Like target', liked: true, likes: 5),
        _comment('comment-neighbour', 'Neighbour stays'),
      ];
    final provider = ArtworkProvider(backendApi: api);
    addTearDown(provider.dispose);
    await provider.loadComments('art-1');

    final oldReadAnswer = Completer<List<ArtworkComment>>();
    final confirmedReadAnswer = Completer<List<ArtworkComment>>();
    final unlikeAnswer = Completer<int?>();
    api.commentReadAnswers
      ..add(oldReadAnswer.future)
      ..add(confirmedReadAnswer.future);
    api.unlikeCommentAnswers['comment-like'] = unlikeAnswer;
    final oldRead = provider.loadComments('art-1', force: true);
    final unlike = provider.toggleCommentLike('art-1', 'comment-like');

    unlikeAnswer.complete(9);
    await unlike;
    await Future<void>.delayed(Duration.zero);
    expect(api.commentReadWorkIds, <String>['art-1', 'art-1', 'art-1']);
    expect(provider.getComments('art-1')[0].isLikedByCurrentUser, isFalse);
    expect(provider.getComments('art-1')[0].likesCount, 9);

    oldReadAnswer.complete(<ArtworkComment>[
      _comment('comment-like', 'Like target', liked: true, likes: 5),
      _comment('comment-neighbour', 'Neighbour stays'),
    ]);
    await oldRead;
    expect(provider.getComments('art-1')[0].isLikedByCurrentUser, isFalse);
    confirmedReadAnswer.complete(<ArtworkComment>[
      _comment('comment-like', 'Like target', likes: 9),
      _comment('comment-neighbour', 'Neighbour stays'),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(provider.getComments('art-1')[0].isLikedByCurrentUser, isFalse);
    expect(provider.getComments('art-1')[0].likesCount, 9);
  });

  test('a second delete does not report completion before the first settles',
      () async {
    final api = _FakeArtworkApi()..deleteCommentCompleter = Completer<int?>();
    final provider = ArtworkProvider(backendApi: api);
    final first = provider.deleteArtworkComment(
      artworkId: 'art-1',
      commentId: 'comment-1',
    );

    expect(
      await provider.deleteArtworkComment(
        artworkId: 'art-1',
        commentId: 'comment-1',
      ),
      isFalse,
    );
    expect(api.deleteCommentCalls, 1);

    api.deleteCommentCompleter!.complete(0);
    expect(await first, isTrue);
    provider.dispose();
  });

  test(
      'collectible bootstrap revalidates the backing artwork, never the route ID',
      () async {
    final api = _FakeArtworkApi()..completer = Completer<Artwork>();
    final provider = ArtworkProvider(backendApi: api);
    final presentation = <String, dynamic>{
      'version': 2,
      'type': 'collectible',
      'id': 'collectible-route',
      'backingArtworkId': 'backing-record',
      'title': 'Public edition',
    };
    provider.seedPublicPresentation(presentation);
    final id = publicPresentationApiId(presentation);
    expect(id, 'backing-record');
    final refresh = provider.refreshArtwork(id!);
    expect(api.requestedIds, ['backing-record']);
    api.completer!.complete(Artwork(
        id: 'backing-record',
        title: 'Fresh',
        artist: 'Artist',
        description: '',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime(2026),
        isNft: true));
    await refresh;
    expect(provider.getArtworkById('backing-record')?.title, 'Fresh');
    expect(provider.getArtworkById('collectible-route'), isNull);
  });

  test('artwork bootstrap and legacy collectible resolve their API identity',
      () {
    expect(
        publicPresentationApiId({'type': 'artwork', 'id': ' art-1 '}), 'art-1');
    expect(publicPresentationApiId({'type': 'collectible', 'id': 'c'}), isNull);
  });

  test(
      'collectible bootstrap caches the explicit backing record, not the route ID',
      () {
    final provider = ArtworkProvider(backendApi: _FakeArtworkApi());
    provider.seedPublicPresentation({
      'version': 2,
      'type': 'collectible',
      'id': 'collectible-route',
      'backingArtworkId': 'backing-record',
      'title': 'Public edition',
    });
    expect(provider.getArtworkById('collectible-route'), isNull);
    expect(provider.getArtworkById('backing-record')?.isNft, isTrue);
  });

  test(
      'older collectible bootstrap without backing identity falls back to fetch',
      () async {
    final api = _FakeArtworkApi()..completer = Completer<Artwork>();
    final provider = ArtworkProvider(backendApi: api);
    provider.seedPublicPresentation({
      'version': 2,
      'type': 'collectible',
      'id': 'opened-mint',
      'title': 'Public edition',
    });
    expect(provider.getArtworkById('opened-mint'), isNull);
    final fetch = provider.fetchArtworkIfNeeded('opened-mint');
    await Future<void>.delayed(Duration.zero);
    expect(api.getArtworkCalls, 0);
    expect(api.callOrder, <String>['current']);
    api.completer!.complete(Artwork(
        id: 'backing-record',
        title: 'Public edition',
        artist: 'Artist',
        description: '',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime(2026),
        isNft: true,
        nftMintAddress: 'opened-mint'));
    expect((await fetch)?.id, 'backing-record');
    expect(provider.getArtworkById('opened-mint'), isNull);
    expect(provider.getArtworkById('backing-record')?.isNft, isTrue);
  });

  test(
      'ArtworkProvider.fetchArtworkIfNeeded dedupes in-flight getArtwork calls',
      () async {
    final api = _FakeArtworkApi()..completer = Completer<Artwork>();
    final provider = ArtworkProvider(backendApi: api);

    final f1 = provider.fetchArtworkIfNeeded('a1');
    final f2 = provider.fetchArtworkIfNeeded('a1');

    await Future<void>.delayed(Duration.zero);
    expect(api.getArtworkCalls, 0);
    expect(api.currentMediaCalls, 1);
    expect(api.callOrder, <String>['current']);

    api.completer!.complete(
      Artwork(
        id: 'a1',
        title: 'Test',
        artist: 'Artist',
        description: 'Desc',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime.utc(2025, 1, 1),
      ),
    );

    final results = await Future.wait([f1, f2]);
    expect(results.first?.id, 'a1');
    expect(results.last?.id, 'a1');

    // Subsequent call should hit local cache, not backend.
    final f3 = await provider.fetchArtworkIfNeeded('a1');
    expect(f3?.id, 'a1');
    expect(api.getArtworkCalls, 0);
  });

  test('ArtworkProvider retains a deep-link detail fetched during list startup',
      () async {
    final api = _FakeArtworkApi()
      ..completer = Completer<Artwork>()
      ..artworksCompleter = Completer<List<Artwork>>();
    final provider = ArtworkProvider(backendApi: api);

    final listLoad = provider.loadArtworks(refresh: true);
    final detailLoad = provider.fetchArtworkIfNeeded('deep-link-artwork');

    api.completer!.complete(_artwork('deep-link-artwork'));
    await detailLoad;
    expect(
        provider.getArtworkById('deep-link-artwork')?.id, 'deep-link-artwork');

    api.artworksCompleter!.complete(<Artwork>[_artwork('homepage-artwork')]);
    await listLoad;

    expect(
        provider.getArtworkById('deep-link-artwork')?.id, 'deep-link-artwork');
    expect(
      provider.artworks.map((artwork) => artwork.id),
      containsAll(<String>['deep-link-artwork', 'homepage-artwork']),
    );
  });

  Future<ArtworkProvider> readThenList({required int listed}) async {
    final api = _FakeArtworkApi()
      ..completer = Completer<Artwork>()
      ..artworksCompleter = Completer<List<Artwork>>()
      ..comments = [
        ArtworkComment(
          id: 'c1',
          artworkId: 'opened',
          userId: 'u1',
          userName: 'Neža',
          content: 'I had to step back.',
          createdAt: DateTime.utc(2026),
        ),
      ];
    final provider = ArtworkProvider(backendApi: api);
    final detailLoad = provider.fetchArtworkIfNeeded('opened');
    api.completer!.complete(_artwork('opened'));
    await detailLoad;
    expect(provider.commentsKnown('opened'), isFalse);

    final listLoad = provider.loadArtworks(refresh: true);
    await provider.loadComments('opened');
    expect(provider.commentsKnown('opened'), isTrue);
    api.artworksCompleter!
        .complete([_artwork('opened').copyWith(commentsCount: listed)]);
    await listLoad;
    return provider;
  }

  test('a list load keeps the comments already read', () async {
    final provider = await readThenList(listed: 1);
    expect(provider.commentsKnown('opened'), isTrue);
    expect(provider.getComments('opened').single.id, 'c1');
  });

  test('a list that counts another number has the comments read again',
      () async {
    final provider = await readThenList(listed: 0);
    expect(provider.commentsKnown('opened'), isFalse);
    expect(provider.getComments('opened'), isEmpty);
    expect(provider.getArtworkById('opened')!.commentsCount, 0);
  });

  for (final refused in [false, true]) {
    test(
        'a ${refused ? 'refused' : 'confirmed'} like leaves a dropped thread '
        'unread', () async {
      final api = _FakeArtworkApi()
        ..completer = Completer<Artwork>()
        ..artworksCompleter = Completer<List<Artwork>>()
        ..comments = <ArtworkComment>[_comment('comment-like', 'Only one')];
      final provider = ArtworkProvider(backendApi: api);
      addTearDown(provider.dispose);
      final detailLoad = provider.fetchArtworkIfNeeded('art-1');
      api.completer!.complete(_artwork('art-1'));
      await detailLoad;
      await provider.loadComments('art-1');

      final likeAnswer = Completer<int?>();
      api.likeCommentAnswers['comment-like'] = likeAnswer;
      final like = provider.toggleCommentLike('art-1', 'comment-like');
      final listLoad = provider.loadArtworks(refresh: true);
      api.artworksCompleter!
          .complete([_artwork('art-1').copyWith(commentsCount: 2)]);
      await listLoad;
      expect(provider.commentsKnown('art-1'), isFalse);

      if (refused) {
        likeAnswer.completeError(StateError('like refused'));
        await expectLater(like, throwsA(isA<StateError>()));
      } else {
        likeAnswer.complete(1);
        await like;
      }
      expect(provider.commentsKnown('art-1'), isFalse,
          reason: 'an unread thread is not an empty one');
    });
  }

  test('ArtworkProvider retains a deep-link detail fetched before list startup',
      () async {
    final api = _FakeArtworkApi()
      ..completer = Completer<Artwork>()
      ..artworksCompleter = Completer<List<Artwork>>();
    final provider = ArtworkProvider(backendApi: api);

    final detailLoad = provider.fetchArtworkIfNeeded('deep-link-artwork');
    api.completer!.complete(_artwork('deep-link-artwork'));
    await detailLoad;

    final listLoad = provider.loadArtworks(refresh: true);
    api.artworksCompleter!.complete(<Artwork>[_artwork('homepage-artwork')]);
    await listLoad;

    expect(
        provider.getArtworkById('deep-link-artwork')?.id, 'deep-link-artwork');
    expect(
      provider.artworks.map((artwork) => artwork.id),
      containsAll(<String>['deep-link-artwork', 'homepage-artwork']),
    );
  });
}

Artwork _artwork(String id) {
  return Artwork(
    id: id,
    title: 'Test $id',
    artist: 'Artist',
    description: 'Desc',
    position: const LatLng(0, 0),
    rewards: 0,
    createdAt: DateTime.utc(2025, 1, 1),
  );
}

ArtworkComment _comment(
  String id,
  String content, {
  bool liked = false,
  int likes = 0,
}) =>
    ArtworkComment(
      id: id,
      artworkId: 'art-1',
      userId: 'owner-1',
      userName: 'Owner',
      content: content,
      createdAt: DateTime.utc(
        2026,
        1,
        switch (id) {
          'comment-x' => 1,
          'comment-y' => 2,
          'comment-z' || 'comment-like' => 3,
          'comment-neighbour' => 4,
          _ => 5,
        },
      ),
      isLikedByCurrentUser: liked,
      likesCount: likes,
    );
