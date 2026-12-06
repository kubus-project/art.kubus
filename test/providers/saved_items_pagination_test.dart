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

  @override
  Future<bool> hasBackendSession() async => true;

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
    if (type != SavedItemType.artwork) {
      return const SavedItemsPage(items: <SavedItemRecord>[]);
    }
    artworkCursors.add(cursor);
    if (artworkPages.isEmpty) {
      return const SavedItemsPage(items: <SavedItemRecord>[]);
    }
    final response = artworkPages.removeAt(0);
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

  test('a short cursor page ends the saved-items list', () async {
    final (provider, repository) = await _loadSavedItems(<Object>[
      SavedItemsPage(items: _items('first', 100), nextCursor: 'cursor-1'),
      SavedItemsPage(items: _items('short', 4), nextCursor: 'cursor-2'),
    ]);
    addTearDown(provider.dispose);

    await provider.loadMore(SavedItemType.artwork);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
    await provider.loadMore(SavedItemType.artwork);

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
    ]);
    addTearDown(provider.dispose);

    await expectLater(
      provider.loadMore(SavedItemType.artwork),
      throwsA(isA<StateError>()),
    );
    expect(provider.hasMore(SavedItemType.artwork), isTrue);
    await provider.loadMore(SavedItemType.artwork);

    expect(repository.artworkCursors, <String?>[null, 'cursor-1', 'cursor-1']);
    expect(provider.hasMore(SavedItemType.artwork), isFalse);
  });
}
