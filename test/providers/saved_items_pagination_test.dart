import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SavedItemRecord _item(
  String id, {
  SavedItemType type = SavedItemType.artwork,
}) =>
    SavedItemRecord(
      type: type,
      id: id,
      savedAt: DateTime.utc(2026, 12, 1),
    );

List<SavedItemRecord> _items(String prefix, int count) =>
    List<SavedItemRecord>.generate(count, (index) => _item('$prefix-$index'));

class _UnusedBackendApi implements BackendApiService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BookmarkedPostApi implements BackendApiService {
  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const <String>[],
    Iterable<String> commentIds = const <String>[],
  }) async {
    onDispatch?.call();
    return CommunityInteractionStateBatch(
      posts: <String, CommunityEntityInteractionState>{
        for (final id in postIds)
          id: CommunityEntityInteractionState(
            id: id,
            isLiked: false,
            likeCount: 0,
            commentCount: 0,
            isBookmarked: true,
          ),
      },
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ScriptedSavedItemsRepository extends SavedItemsRepository {
  _ScriptedSavedItemsRepository(this.artworkPages)
      : super(api: _UnusedBackendApi());

  final List<Object> artworkPages;
  final List<String?> artworkCursors = <String?>[];
  final List<String> unsaved = <String>[];
  final List<SavedItemRecord> saved = <SavedItemRecord>[];
  final List<String> queuedDeletes = <String>[];
  List<SavedItemRecord> pendingSaves = <SavedItemRecord>[];
  bool failUnsave = false;
  SavedItemType? heldType;
  Completer<SavedItemsPage>? heldPage;
  final heldPageStarted = Completer<void>();
  Completer<Map<String, bool>>? statusAnswer;
  Completer<void>? unsaveGate;
  final unsaveStarted = Completer<void>();
  Completer<void>? saveGate;
  final saveStarted = Completer<void>();
  Completer<bool>? sessionGate;
  final postStarted = Completer<void>();
  Completer<SavedItemsPage>? postAnswer;
  List<SavedItemRecord> eventItems = <SavedItemRecord>[];

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    saved.add(item);
    final gate = saveGate;
    if (gate != null) {
      if (!saveStarted.isCompleted) saveStarted.complete();
      await gate.future;
    }
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    unsaved.add('${type.storageKey}:$id');
    final gate = unsaveGate;
    if (gate != null) {
      if (!unsaveStarted.isCompleted) unsaveStarted.complete();
      await gate.future;
    }
    if (failUnsave) queuedDeletes.add('${type.storageKey}:$id');
  }

  @override
  Future<bool> hasBackendSession() async =>
      sessionGate == null ? true : sessionGate!.future;

  @override
  Future<void> replayPendingMutations() async {}

  @override
  Future<List<SavedItemRecord>> loadPendingSaves() async => pendingSaves;

  @override
  Future<Set<String>> loadPendingDeleteKeys() async => <String>{};

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemsPage> loadBackendItems({
    SavedItemType? type,
    int limit = 50,
    String? cursor,
  }) async {
    if (type == heldType && heldPage != null) {
      if (!heldPageStarted.isCompleted) heldPageStarted.complete();
      return heldPage!.future;
    }
    if (type == SavedItemType.communityPost && postAnswer != null) {
      postStarted.complete();
      return postAnswer!.future;
    }
    if (type == SavedItemType.event) {
      return SavedItemsPage(items: eventItems);
    }
    if (type != SavedItemType.artwork) {
      return const SavedItemsPage(items: <SavedItemRecord>[]);
    }
    artworkCursors.add(cursor);
    if (artworkPages.isEmpty) {
      return const SavedItemsPage(items: <SavedItemRecord>[]);
    }
    var response = artworkPages.removeAt(0);
    if (response is Future) response = await response;
    if (response is SavedItemsPage) return response;
    if (response is Error) throw response;
    if (response is Exception) throw response;
    throw StateError('Unexpected saved items page fixture');
  }

  @override
  Future<Map<String, bool>> getSavedBatchStatus(
      Iterable<SavedItemRecord> items) async {
    final answer = statusAnswer;
    if (answer != null) return answer.future;
    return <String, bool>{};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<(SavedItemsProvider, _ScriptedSavedItemsRepository)> _loadSavedItems(
  List<Object> artworkPages,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  AccountIdentity.setAccountKey('account-a');
  final repository = _ScriptedSavedItemsRepository(artworkPages);
  final provider = SavedItemsProvider(repository: repository);
  await provider.refreshFromBackend();
  return (provider, repository);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(AccountIdentity.resetForTesting);

  for (final save in [true, false]) {
    test('r18 3 a delayed saved list respects a newer save=$save', () async {
      final (provider, repository) = await _loadSavedItems([]);
      addTearDown(provider.dispose);
      if (!save) await provider.setPostSaved('one', true);
      final held = repository.postAnswer = Completer<SavedItemsPage>();
      final read = provider.refreshFromBackend();
      await repository.postStarted.future;
      await provider.setPostSaved('one', save);
      expect(provider.isPostSaved('one'), save);
      held.complete(SavedItemsPage(items: [
        if (!save)
          SavedItemRecord(
              type: SavedItemType.communityPost,
              id: 'one',
              savedAt: DateTime.utc(2026))
      ]));
      await read;
      expect(provider.isPostSaved('one'), save);
    });
  }

  test('an empty cursor page ends the saved-items list despite another cursor',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      const SavedItemsPage(items: <SavedItemRecord>[], nextCursor: 'cursor-2'),
    ]);
    addTearDown(provider.dispose);

    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    await provider.loadMore(SavedItemType.artwork);
    await provider.loadMore(SavedItemType.artwork);

    expect(repository.artworkCursors, <String?>[null, 'cursor-1']);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
  });

  test('a failed load more keeps its cursor and rows until a successful retry',
      () async {
    final firstItems = _items('first', 100);
    final retryItems = _items('retry', 4);
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: firstItems, nextCursor: 'cursor-1'),
      StateError('page two unavailable'),
      SavedItemsPage(items: retryItems, nextCursor: 'cursor-2'),
      StateError('page three unavailable'),
      SavedItemsPage(items: _items('refreshed', 100), nextCursor: 'fresh-1'),
    ]);
    addTearDown(provider.dispose);

    expect(await provider.loadMore(SavedItemType.artwork), isFalse);
    expect(provider.loadMoreFailed(SavedItemType.artwork), isTrue);
    expect(provider.savedArtworkIds, firstItems.map((item) => item.id).toSet());
    expect(provider.hasMore(SavedItemType.artwork), isTrue);

    expect(await provider.loadMore(SavedItemType.artwork), isTrue);
    expect(provider.loadMoreFailed(SavedItemType.artwork), isFalse);
    expect(repository.artworkCursors, <String?>[null, 'cursor-1', 'cursor-1']);
    expect(provider.savedArtworkIds, <String>{
      ...firstItems.map((item) => item.id),
      ...retryItems.map((item) => item.id),
    });

    expect(await provider.loadMore(SavedItemType.artwork), isFalse);
    expect(provider.loadMoreFailed(SavedItemType.artwork), isTrue);
    await provider.refreshFromBackend();
    expect(provider.loadMoreFailed(SavedItemType.artwork), isFalse);

    AccountIdentity.setAccountKey('account-b');
    await provider.identityCleanupForTesting;
    expect(provider.loadMoreFailed(SavedItemType.artwork), isFalse);
  });

  test('a held page returns cancelled after provider disposal', () async {
    final stalePage = Completer<SavedItemsPage>();
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      stalePage.future,
    ]);
    final itemsAtDispose = provider.savedArtworkItems;
    var notifications = 0;
    provider.addListener(() => notifications++);
    final pending = provider.loadMore(SavedItemType.artwork);
    await Future<void>.delayed(Duration.zero);
    expect(repository.artworkCursors, <String?>[null, 'cursor-1']);

    provider.dispose();
    final notificationsAtDispose = notifications;
    final afterDispose = provider.loadMore(SavedItemType.artwork);
    final afterDisposeSettlement = Completer<Object>();
    afterDispose.then<void>(
      afterDisposeSettlement.complete,
      onError: (Object error, StackTrace _) =>
          afterDisposeSettlement.complete(error),
    );
    await Future<void>.delayed(Duration.zero);
    final afterDisposeSettledBeforeRelease = afterDisposeSettlement.isCompleted;
    stalePage.complete(
      SavedItemsPage(items: _items('late', 4), nextCursor: 'cursor-2'),
    );

    final pendingResult = await pending.then<Object>(
      (value) => value,
      onError: (Object error, StackTrace _) => error,
    );
    final afterDisposeResult = await afterDisposeSettlement.future;

    expect(afterDisposeSettledBeforeRelease, isTrue);
    expect(pendingResult, isFalse);
    expect(afterDisposeResult, isFalse);
    expect(provider.savedArtworkItems, itemsAtDispose);
    expect(notifications, notificationsAtDispose);
  });

  test('a short cursor page continues while the server returns a cursor',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      SavedItemsPage(items: _items('short', 4), nextCursor: 'cursor-2'),
      SavedItemsPage(items: _items('next', 3), nextCursor: 'cursor-3'),
    ]);
    addTearDown(provider.dispose);

    await provider.loadMore(SavedItemType.artwork);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    await provider.loadMore(SavedItemType.artwork);

    expect(repository.artworkCursors, <String?>[null, 'cursor-1', 'cursor-2']);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
  });

  test('overlapping saved-item load more calls share the in-flight page',
      () async {
    final nextPage = Completer<SavedItemsPage>();
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      nextPage.future,
    ]);
    addTearDown(provider.dispose);

    var secondCallFinished = false;
    final firstCall = provider.loadMore(SavedItemType.artwork);
    final secondCall = provider.loadMore(SavedItemType.artwork).then((_) {
      secondCallFinished = true;
    });
    await Future<void>.delayed(Duration.zero);

    expect(secondCallFinished, isFalse);
    expect(repository.artworkCursors, <String?>[null, 'cursor-1']);
    nextPage.complete(
      SavedItemsPage(items: _items('next', 4), nextCursor: 'cursor-2'),
    );
    await Future.wait<void>(<Future<void>>[
      firstCall.then<void>((_) {}),
      secondCall,
    ]);

    expect(secondCallFinished, isTrue);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    expect(repository.artworkCursors, <String?>[null, 'cursor-1']);
  });

  test('a cursor page of saved items already held ends paging', () async {
    final firstPage = _items('same', 100);
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: firstPage, nextCursor: 'cursor-1'),
      SavedItemsPage(
        items: firstPage.take(50).toList(growable: false),
        nextCursor: 'cursor-2',
      ),
    ]);
    addTearDown(provider.dispose);

    await provider.loadMore(SavedItemType.artwork);
    await provider.loadMore(SavedItemType.artwork);

    expect(repository.artworkCursors, <String?>[null, 'cursor-1']);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
  });

  test('status arriving during a removal cannot restore the item', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[]);
    addTearDown(provider.dispose);
    await provider.setPostSaved('pending-delete', true);
    repository
      ..unsaveGate = Completer<void>()
      ..statusAnswer = Completer<Map<String, bool>>();

    final removal = provider.setPostSaved('pending-delete', false);
    await repository.unsaveStarted.future;
    final status = provider.reconcileVisibleItems(<SavedItemRecord>[
      SavedItemRecord(
        type: SavedItemType.communityPost,
        id: 'pending-delete',
        savedAt: DateTime.utc(2026),
      ),
    ]);
    repository.statusAnswer!.complete(<String, bool>{
      '${SavedItemType.communityPost.storageKey}:pending-delete': true,
    });
    await status;
    expect(provider.isPostSaved('pending-delete'), isFalse);

    repository.unsaveGate!.complete();
    await removal;
    expect(provider.isPostSaved('pending-delete'), isFalse);
  });

  test('a pending save snapshot cannot restore a later removed item', () async {
    final firstPage = _items('first', 100);
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: firstPage, nextCursor: 'page-2'),
    ]);
    addTearDown(provider.dispose);
    final stalePending = _item('pending-save');
    repository.pendingSaves = <SavedItemRecord>[stalePending];
    final page = repository.heldPage = Completer<SavedItemsPage>();
    repository.heldType = SavedItemType.artwork;

    final load = provider.loadMore(SavedItemType.artwork);
    await repository.heldPageStarted.future;
    await provider.setArtworkSaved(stalePending.id, false);
    page.complete(const SavedItemsPage(items: <SavedItemRecord>[]));
    await load;

    expect(provider.isArtworkSaved(stalePending.id), isFalse);
  });

  test('clear all reads and removes items beyond the first server page',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      const SavedItemsPage(items: <SavedItemRecord>[]),
    ]);
    addTearDown(provider.dispose);
    repository.artworkPages.addAll(<Object>[
      SavedItemsPage(items: _items('clear-first', 100), nextCursor: 'clear-2'),
      SavedItemsPage(items: _items('clear-last', 1)),
    ]);

    await provider.clearAll();

    expect(repository.unsaved, hasLength(101));
    expect(repository.unsaved, contains('artwork:clear-last-0'));
    expect(provider.savedArtworkIds, isEmpty);
    expect(repository.artworkCursors, <String?>[null, null, 'clear-2']);
    expect(repository.artworkPages, isEmpty);
  });

  test('clear all updates a loaded post and preserves a newer save', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[]);
    final interactions =
        CommunityInteractionsProvider(api: _BookmarkedPostApi());
    addTearDown(provider.dispose);
    addTearDown(interactions.dispose);
    interactions.bindSavedItemsProvider(provider);
    final post = CommunityPost(
      id: 'bulk-clear-post',
      authorId: 'author',
      authorName: 'Author',
      content: 'A saved community post.',
      timestamp: DateTime.utc(2026, 12, 1),
    );

    await interactions.refreshPostStates(<CommunityPost>[post]);
    expect(post.isBookmarked, isTrue);
    await provider.setPostSaved(post.id, true);
    await provider.clearAll();

    expect(post.isBookmarked, isFalse);
    expect(interactions.cachedPostState(post.id)?.isBookmarked, isFalse);
    await provider.setPostSaved(post.id, !post.isBookmarked);
    expect(post.isBookmarked, isTrue);
    expect(repository.saved.map((item) => item.id), contains(post.id));

    repository
      ..unsaveGate = Completer<void>()
      ..saveGate = Completer<void>();
    final clear = provider.clearAll();
    await repository.unsaveStarted.future;
    final laterSave = provider.setPostSaved(post.id, true);
    // The DELETE is on the wire; the newer save is registered meanwhile.
    await pumpEventQueue();
    repository.unsaveGate!.complete();
    await repository.saveStarted.future;
    expect(post.isBookmarked, isTrue,
        reason: 'the bulk removal cannot publish a stale false');
    repository.saveGate!.complete();
    await Future.wait<void>(<Future<void>>[clear, laterSave]);
    expect(post.isBookmarked, isTrue);
    expect(interactions.cachedPostState(post.id)?.isBookmarked, isTrue);
  });

  test('clear all follows the cursor when failed deletes repeat the first page',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[]);
    addTearDown(provider.dispose);
    repository.failUnsave = true;
    repository.artworkPages.addAll(<Object>[
      SavedItemsPage(items: _items('clear', 100), nextCursor: 'next-page'),
      SavedItemsPage(items: <SavedItemRecord>[_item('clear-100')]),
    ]);

    await provider.clearAll();

    expect(provider.savedArtworkIds, isEmpty);
    expect(repository.queuedDeletes, hasLength(101));
    expect(repository.queuedDeletes, contains('artwork:clear-100'));
    // The first null is the load before the clear.
    expect(repository.artworkCursors, <String?>[null, null, 'next-page']);
    expect(repository.artworkPages, isEmpty);
  });

  test('clear all reports a repeated page without progress and keeps removals',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[]);
    addTearDown(provider.dispose);
    repository
      ..failUnsave = true
      ..artworkPages.addAll(<Object>[
        SavedItemsPage(items: _items('stuck', 2), nextCursor: 'stuck-next'),
        SavedItemsPage(items: _items('stuck', 2), nextCursor: 'stuck-next'),
      ]);

    await expectLater(provider.clearAll(), throwsStateError);

    expect(provider.savedArtworkIds, isEmpty);
    expect(
      repository.queuedDeletes,
      <String>['artwork:stuck-0', 'artwork:stuck-1'],
    );
  });

  test('clear all leaves a save made after its boundary untouched', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[]);
    addTearDown(provider.dispose);
    final page = repository.heldPage = Completer<SavedItemsPage>();
    repository.heldType = SavedItemType.artwork;

    final clear = provider.clearAll();
    await repository.heldPageStarted.future;
    final laterSave = _item(
      'saved-after-clear-started',
      type: SavedItemType.event,
    );
    await provider.saveItem(laterSave);
    repository.eventItems = <SavedItemRecord>[laterSave];
    page.complete(const SavedItemsPage(items: <SavedItemRecord>[]));
    await clear;

    expect(provider.isEventSaved('saved-after-clear-started'), isTrue);
    expect(
      repository.unsaved,
      isNot(contains('event:saved-after-clear-started')),
    );
  });

  test('clear all says so when a page cannot be read, and restores nothing',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 2)),
    ]);
    addTearDown(provider.dispose);
    repository.artworkPages.add(StateError('offline'));

    await expectLater(provider.clearAll(), throwsStateError);

    expect(repository.unsaved, hasLength(2));
    expect(provider.savedArtworkIds, isEmpty);
  });

  test('clear all works for a guest, who has no list on the server', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 2)),
    ]);
    addTearDown(provider.dispose);
    repository
      ..sessionGate = (Completer<bool>()..complete(false))
      ..artworkPages.add(StateError('no session'));

    await provider.clearAll();

    expect(provider.savedArtworkIds, isEmpty);
    expect(repository.artworkCursors, hasLength(1));
  });

  test('a page arriving after a marker save keeps the local save', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      const SavedItemsPage(items: <SavedItemRecord>[]),
    ]);
    addTearDown(provider.dispose);
    repository
      ..heldType = SavedItemType.marker
      ..heldPage = Completer<SavedItemsPage>();

    final refresh = provider.refreshFromBackend();
    await repository.heldPageStarted.future;
    await provider.saveItem(SavedItemRecord(
      type: SavedItemType.marker,
      id: 'marker-race',
      savedAt: DateTime.utc(2026, 1, 1),
    ));
    repository.heldPage!.complete(const SavedItemsPage(
      items: <SavedItemRecord>[],
    ));
    await refresh;

    expect(provider.savedMarkerItems.any((item) => item.id == 'marker-race'),
        isTrue);
  });

  test('a stale marker page cannot restore an item being removed', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      const SavedItemsPage(items: <SavedItemRecord>[]),
    ]);
    addTearDown(provider.dispose);
    await provider.saveItem(SavedItemRecord(
      type: SavedItemType.marker,
      id: 'marker-remove-race',
      savedAt: DateTime.utc(2026, 1, 1),
    ));
    repository
      ..heldType = SavedItemType.marker
      ..heldPage = Completer<SavedItemsPage>()
      ..unsaveGate = Completer<void>();

    final refresh = provider.refreshFromBackend();
    await repository.heldPageStarted.future;
    final removal =
        provider.removeItem(SavedItemType.marker, 'marker-remove-race');
    await repository.unsaveStarted.future;
    repository.heldPage!.complete(SavedItemsPage(
      items: <SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.marker,
          id: 'marker-remove-race',
          savedAt: DateTime.utc(2026, 12, 1),
        ),
      ],
    ));
    // Let the serialized unsave finish before refresh's queued cache write.
    repository.unsaveGate!.complete();
    await removal;
    await refresh;
    expect(
        provider.savedMarkerItems
            .any((item) => item.id == 'marker-remove-race'),
        isFalse);
  });

  test('a status answer requested before a marker save cannot clear it',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      const SavedItemsPage(items: <SavedItemRecord>[]),
    ]);
    addTearDown(provider.dispose);
    repository.statusAnswer = Completer<Map<String, bool>>();

    final statusRead =
        provider.hydrateSavedBatchStatus(<SavedItemType, Iterable<String>>{
      SavedItemType.marker: <String>['marker-status-race'],
    });
    await Future<void>.delayed(Duration.zero);
    await provider.saveItem(SavedItemRecord(
      type: SavedItemType.marker,
      id: 'marker-status-race',
      savedAt: DateTime.utc(2026, 1, 1),
    ));
    repository.statusAnswer!.complete(<String, bool>{
      'marker:marker-status-race': false,
    });
    await statusRead;

    expect(
        provider.savedMarkerItems
            .any((item) => item.id == 'marker-status-race'),
        isTrue);
  });

  test('cursor paging works without a total until the next empty page',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      SavedItemsPage(items: _items('next', 50), nextCursor: 'cursor-2'),
      const SavedItemsPage(items: <SavedItemRecord>[], nextCursor: 'cursor-3'),
    ]);
    addTearDown(provider.dispose);

    await provider.loadMore(SavedItemType.artwork);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    await provider.loadMore(SavedItemType.artwork);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
    await provider.loadMore(SavedItemType.artwork);

    expect(repository.artworkCursors, <String?>[null, 'cursor-1', 'cursor-2']);
  });

  test('a failed cursor page stays retryable and retries the same cursor',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      StateError('temporary page failure'),
      SavedItemsPage(items: _items('retry', 3), nextCursor: 'cursor-2'),
      const SavedItemsPage(items: <SavedItemRecord>[], nextCursor: 'cursor-3'),
    ]);
    addTearDown(provider.dispose);

    expect(await provider.loadMore(SavedItemType.artwork), isFalse);
    expect(provider.loadMoreFailed(SavedItemType.artwork), isTrue);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    await provider.loadMore(SavedItemType.artwork);
    expect(provider.loadMoreFailed(SavedItemType.artwork), isFalse);

    expect(repository.artworkCursors, <String?>[null, 'cursor-1', 'cursor-1']);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    await provider.loadMore(SavedItemType.artwork);
    expect(repository.artworkCursors,
        <String?>[null, 'cursor-1', 'cursor-1', 'cursor-2']);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
  });

  test('an account change resets an ended saved-items cursor session',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      const SavedItemsPage(items: <SavedItemRecord>[], nextCursor: 'cursor-2'),
      SavedItemsPage(items: _items('account-b', 6), nextCursor: 'cursor-b'),
    ]);
    addTearDown(provider.dispose);

    await provider.loadMore(SavedItemType.artwork);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
    AccountIdentity.setAccountKey('account-b');
    await provider.identityCleanupForTesting;
    await provider.refreshFromBackend();

    expect(repository.artworkCursors, <String?>[null, 'cursor-1', null]);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    expect(provider.savedArtworkIds, contains('account-b-0'));
  });

  test('refresh drops a stale saved-items cursor page', () async {
    final stalePage = Completer<SavedItemsPage>();
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      stalePage.future,
      SavedItemsPage(items: _items('refreshed', 100), nextCursor: 'refresh-1'),
      SavedItemsPage(items: _items('next', 4), nextCursor: 'refresh-2'),
    ]);
    addTearDown(provider.dispose);

    final staleLoad = provider.loadMore(SavedItemType.artwork);
    await Future<void>.delayed(Duration.zero);
    await provider.refreshFromBackend();
    stalePage.complete(
      SavedItemsPage(items: _items('stale', 4), nextCursor: 'stale-2'),
    );
    await staleLoad;

    expect(provider.savedArtworkIds, contains('refreshed-0'));
    expect(provider.savedArtworkIds, isNot(contains('stale-0')));
    await provider.loadMore(SavedItemType.artwork);
    expect(repository.artworkCursors,
        <String?>[null, 'cursor-1', null, 'refresh-1']);
    expect(provider.savedArtworkIds, contains('next-0'));
  });

  test('a failed refresh preserves the saved-items cursor and rows', () async {
    final stalePage = Completer<SavedItemsPage>();
    final oldPages = <SavedItemRecord>[
      ..._items('first', 100),
      ..._items('second', 50),
      ..._items('third', 10),
    ];
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      SavedItemsPage(items: _items('second', 50), nextCursor: 'cursor-2'),
      SavedItemsPage(items: _items('third', 10), nextCursor: 'cursor-3'),
      stalePage.future,
      StateError('refresh failed'),
      SavedItemsPage(items: _items('fourth', 4), nextCursor: 'cursor-4'),
    ]);
    addTearDown(provider.dispose);

    await provider.loadMore(SavedItemType.artwork);
    await provider.loadMore(SavedItemType.artwork);
    final staleLoad = provider.loadMore(SavedItemType.artwork);
    await Future<void>.delayed(Duration.zero);
    await provider.refreshFromBackend();
    stalePage.complete(
      SavedItemsPage(items: _items('stale-fourth', 4), nextCursor: 'stale-5'),
    );
    await staleLoad;

    expect(provider.savedArtworkIds, oldPages.map((item) => item.id).toSet());
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    expect(provider.isSyncing, isFalse);

    await provider.loadMore(SavedItemType.artwork);

    expect(
      repository.artworkCursors,
      <String?>[null, 'cursor-1', 'cursor-2', 'cursor-3', null, 'cursor-3'],
    );
    expect(provider.savedArtworkIds, <String>{
      ...oldPages.map((item) => item.id),
      ..._items('fourth', 4).map((item) => item.id),
    });
  });

  test('load more during saved-items refresh runs after page one lands',
      () async {
    final refreshedPage = Completer<SavedItemsPage>();
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      refreshedPage.future,
      SavedItemsPage(items: _items('next', 4), nextCursor: 'cursor-2'),
    ]);
    addTearDown(provider.dispose);

    final refresh = provider.refreshFromBackend();
    await Future<void>.delayed(Duration.zero);
    await provider.loadMore(SavedItemType.artwork);
    expect(repository.artworkCursors, <String?>[null, null]);

    refreshedPage.complete(
      SavedItemsPage(items: _items('refreshed', 100), nextCursor: 'refresh-1'),
    );
    await refresh;

    expect(repository.artworkCursors, <String?>[null, null, 'refresh-1']);
    expect(provider.savedArtworkIds, contains('next-0'));
  });

  test('load more during saved-item session check runs after page one lands',
      () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      SavedItemsPage(items: _items('refreshed', 100), nextCursor: 'refresh-1'),
      SavedItemsPage(items: _items('next', 4), nextCursor: 'refresh-2'),
    ]);
    addTearDown(provider.dispose);
    repository.sessionGate = Completer<bool>();

    final refresh = provider.refreshFromBackend();
    await Future<void>.delayed(Duration.zero);
    final loadDuringSessionCheck = provider.loadMore(SavedItemType.artwork);
    repository.sessionGate!.complete(true);
    await refresh;
    await loadDuringSessionCheck;

    expect(repository.artworkCursors, <String?>[null, null, 'refresh-1']);
    expect(provider.savedArtworkIds, <String>{
      ..._items('refreshed', 100).map((item) => item.id),
      ..._items('next', 4).map((item) => item.id),
    });
  });

  test('a pending saved-item load is dropped when refreshed page one is empty',
      () async {
    final refreshedPage = Completer<SavedItemsPage>();
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      refreshedPage.future,
      SavedItemsPage(items: _items('must-not-load', 4), nextCursor: 'cursor-2'),
    ]);
    addTearDown(provider.dispose);

    final refresh = provider.refreshFromBackend();
    await Future<void>.delayed(Duration.zero);
    await provider.loadMore(SavedItemType.artwork);
    refreshedPage.complete(
      const SavedItemsPage(items: <SavedItemRecord>[], nextCursor: 'empty-2'),
    );
    await refresh;

    expect(repository.artworkCursors, <String?>[null, null]);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
  });

  test('refresh restarts a saved-items cursor after an empty page', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      const SavedItemsPage(items: <SavedItemRecord>[], nextCursor: 'cursor-2'),
      SavedItemsPage(items: _items('refreshed', 100), nextCursor: 'cursor-3'),
    ]);
    addTearDown(provider.dispose);

    await provider.loadMore(SavedItemType.artwork);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
    await provider.refreshFromBackend();

    expect(repository.artworkCursors, <String?>[null, 'cursor-1', null]);
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    expect(provider.savedArtworkIds, contains('refreshed-0'));
  });
}
