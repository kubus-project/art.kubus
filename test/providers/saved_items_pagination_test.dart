import 'dart:async';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SavedItemRecord _item(String id) => SavedItemRecord(
      type: SavedItemType.artwork,
      id: id,
      savedAt: DateTime.utc(2026, 12, 1),
    );

List<SavedItemRecord> _items(String prefix, int count) =>
    List<SavedItemRecord>.generate(count, (index) => _item('$prefix-$index'));

class _UnusedBackendApi implements BackendApiService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ScriptedSavedItemsRepository extends SavedItemsRepository {
  _ScriptedSavedItemsRepository(this.artworkPages)
      : super(api: _UnusedBackendApi());

  final List<Object> artworkPages;
  final List<String?> artworkCursors = <String?>[];
  Completer<bool>? sessionGate;
  final postStarted = Completer<void>();
  Completer<SavedItemsPage>? postAnswer;

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async => item;

  @override
  Future<void> unsave(SavedItemType type, String id) async {}

  @override
  Future<bool> hasBackendSession() async =>
      sessionGate == null ? true : sessionGate!.future;

  @override
  Future<void> replayPendingMutations() async {}

  @override
  Future<List<SavedItemRecord>> loadPendingSaves() async =>
      const <SavedItemRecord>[];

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
    if (type == SavedItemType.communityPost && postAnswer != null) {
      postStarted.complete();
      return postAnswer!.future;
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

    await expectLater(
      provider.loadMore(SavedItemType.artwork),
      throwsA(isA<StateError>()),
    );
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    await provider.loadMore(SavedItemType.artwork);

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
