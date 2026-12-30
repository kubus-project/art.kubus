import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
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
      savedAt: DateTime.utc(2026, 11, 14),
    );

class _GatedSavedItemsApi implements BackendApiService {
  final List<String> dispatchedIds = <String>[];
  final Completer<void> firstSaveStarted = Completer<void>();
  final Completer<SavedItemRecord> firstSaveResponse =
      Completer<SavedItemRecord>();
  final Completer<void> firstDeleteStarted = Completer<void>();
  final Completer<void> firstDeleteResponse = Completer<void>();
  int deleteCalls = 0;
  int statusCalls = 0;
  bool holdFirstSave = true;
  bool holdFirstDelete = false;
  bool failDelete = false;
  bool failSave = false;
  bool authSession = true;

  @override
  bool get hasAuthSession => authSession;

  @override
  Future<void> ensureAuthLoaded({String? walletAddress}) async {}

  @override
  Future<SavedItemRecord> saveSavedItem(SavedItemRecord item) {
    if (failSave) {
      return Future<SavedItemRecord>.error(StateError('save failed'));
    }
    dispatchedIds.add(item.id);
    if (!holdFirstSave) return Future<SavedItemRecord>.value(item);
    if (dispatchedIds.length == 1) {
      firstSaveStarted.complete();
      return firstSaveResponse.future;
    }
    return Future<SavedItemRecord>.value(item);
  }

  @override
  Future<void> deleteSavedItem(SavedItemType type, String id) async {
    deleteCalls += 1;
    if (holdFirstDelete && deleteCalls == 1) {
      firstDeleteStarted.complete();
      await firstDeleteResponse.future;
    }
    if (failDelete) throw StateError('delete failed');
  }

  @override
  Future<Map<String, bool>> getSavedBatchStatus(
    Iterable<SavedItemRecord> items,
  ) async {
    statusCalls += 1;
    return <String, bool>{
      for (final item in items) '${item.type.storageKey}:${item.id}': false,
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(AccountIdentity.resetForTesting);

  test('cache write uses its entry owner and drops a changed generation',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final repository = SavedItemsRepository(api: _GatedSavedItemsApi());
    addTearDown(repository.dispose);

    final titledItem = _item('private-A').copyWith(title: 'Private A');
    final pending = repository.cacheItems(<SavedItemRecord>[titledItem]);
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    await pending;

    expect(await repository.loadCachedItems(), isEmpty);
  });

  test('A replay stops before queued and direct mutations dispatch as B',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'saved_items_v3_outbox',
        jsonEncode([
          {
            'action': 'save',
            'ownerAccountKey': 'account-A',
            'type': 'artwork',
            'id': 'queued-A1',
            'item': _item('queued-A1').toJson()
          },
          {
            'action': 'save',
            'ownerAccountKey': 'account-A',
            'type': 'artwork',
            'id': 'queued-A2',
            'item': _item('queued-A2').toJson()
          },
        ]));
    final api = _GatedSavedItemsApi();
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    final pending = repository.replayPendingMutations();
    await api.firstSaveStarted.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();

    api.firstSaveResponse.complete(_item('queued-A1'));
    await pending;

    expect(api.dispatchedIds, <String>['queued-A1']);
  });

  test('same-account token refresh does not cancel an outbox replay', () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'saved_items_v3_outbox',
        jsonEncode([
          {
            'action': 'save',
            'ownerAccountKey': 'account-A',
            'type': 'artwork',
            'id': 'queued-A1',
            'item': _item('queued-A1').toJson()
          },
          {
            'action': 'save',
            'ownerAccountKey': 'account-A',
            'type': 'artwork',
            'id': 'queued-A2',
            'item': _item('queued-A2').toJson()
          },
        ]));
    final api = _GatedSavedItemsApi();
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    final pending = repository.replayPendingMutations();
    await api.firstSaveStarted.future;
    AccountIdentity.setAccountKey('account-A');
    AccountIdentity.notifyListenersChanged();
    api.firstSaveResponse.complete(_item('queued-A1'));
    await pending;

    expect(api.dispatchedIds, <String>['queued-A1', 'queued-A2']);
  });

  test('a later removal wins over a successful save response already in flight',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    final item = SavedItemRecord(
      type: SavedItemType.communityPost,
      id: 'held-post',
      savedAt: DateTime.utc(2026, 12, 1),
      title: 'Held post',
      authorName: 'Owner',
    );
    final api = _GatedSavedItemsApi();
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api, prefs: prefs),
    );
    var providerDisposed = false;
    addTearDown(() {
      if (!providerDisposed) provider.dispose();
    });
    await provider.initialize(syncBackend: false);
    final savedCallbacks = <bool>[];
    provider.onCommunityPostSaved = (postId, isSaved) {
      if (postId == item.id) savedCallbacks.add(isSaved);
    };

    var removalObserved = false;
    var reappearedAfterRemoval = false;
    final removed = Completer<void>();
    provider.addListener(() {
      final saved = provider.isPostSaved(item.id);
      if (!saved) {
        if (!removed.isCompleted) removed.complete();
        removalObserved = true;
      } else if (removalObserved) {
        reappearedAfterRemoval = true;
      }
    });

    final saving = provider.saveItem(item);
    await api.firstSaveStarted.future;
    final removing = provider.removeItem(item.type, item.id);
    await removed.future;
    api.firstSaveResponse.complete(item);
    await Future.wait<void>(<Future<void>>[saving, removing]);

    expect(reappearedAfterRemoval, isFalse);
    expect(provider.isPostSaved(item.id), isFalse);
    expect(savedCallbacks, <bool>[false]);
    expect(api.deleteCalls, 1);
    final cache = jsonDecode(prefs.getString('saved_items_v3_cache')!) as Map;
    expect(cache['items'], isEmpty);
    expect(
        jsonDecode(prefs.getString('saved_items_v3_outbox') ?? '[]'), isEmpty);

    providerDisposed = true;
    provider.dispose();
    api.authSession = false;
    SharedPreferences.resetStatic();
    final reopened = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(reopened.dispose);
    await reopened.initialize(syncBackend: false);
    expect(reopened.isPostSaved(item.id), isFalse);
  });

  test('a held removal cannot overwrite a newer successful save', () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    final item = SavedItemRecord(
      type: SavedItemType.communityPost,
      id: 'held-removal-post',
      savedAt: DateTime.utc(2026, 12, 1),
      title: 'Held removal post',
      authorName: 'Owner',
    );
    final feedPost = CommunityPost(
      id: item.id,
      authorId: 'owner-account',
      authorName: 'Owner',
      content: item.title!,
      timestamp: item.savedAt,
    );
    final api = _GatedSavedItemsApi()
      ..holdFirstSave = false
      ..holdFirstDelete = true;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api, prefs: prefs),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);
    final callbacks = <bool>[];
    provider.onCommunityPostSaved = (postId, isSaved) {
      if (postId != item.id) return;
      callbacks.add(isSaved);
      feedPost.isBookmarked = isSaved;
    };

    await provider.saveItem(item);
    expect(feedPost.isBookmarked, isTrue);
    callbacks.clear();
    final savedAgain = Completer<void>();
    provider.addListener(() {
      if (provider.isPostSaved(item.id) && !savedAgain.isCompleted) {
        savedAgain.complete();
      }
    });

    final removing = provider.removeItem(item.type, item.id);
    await api.firstDeleteStarted.future;
    final saving = provider.saveItem(item);
    await savedAgain.future;
    api.firstDeleteResponse.complete();
    await Future.wait<void>(<Future<void>>[removing, saving]);

    expect(callbacks, <bool>[true]);
    expect(feedPost.isBookmarked, isTrue);
    expect(provider.isPostSaved(item.id), isTrue);
    expect(api.deleteCalls, 1);
    final cached = jsonDecode(prefs.getString('saved_items_v3_cache')!) as Map;
    expect(cached['items'], <Map<String, dynamic>>[item.toJson()]);
  });

  test('a direct save replaces a failed queued removal for the same item',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'saved_items_v3_outbox',
        jsonEncode([
          {
            'action': 'delete',
            'ownerAccountKey': 'account-A',
            'type': 'artwork',
            'id': 'same-item'
          },
        ]));
    final api = _GatedSavedItemsApi()
      ..holdFirstSave = false
      ..failDelete = true
      ..failSave = true;
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    await repository.save(_item('same-item'));

    final outbox =
        jsonDecode(prefs.getString('saved_items_v3_outbox')!) as List;
    expect(outbox, hasLength(1));
    expect((outbox.single as Map)['action'], 'save');
    expect((outbox.single as Map)['id'], 'same-item');
  });

  test('a successful direct save clears an older queued removal', () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'saved_items_v3_outbox',
        jsonEncode([
          {
            'action': 'delete',
            'ownerAccountKey': 'account-A',
            'type': 'artwork',
            'id': 'same-item'
          },
        ]));
    final api = _GatedSavedItemsApi()
      ..holdFirstSave = false
      ..failDelete = true;
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    await repository.save(_item('same-item'));

    expect(jsonDecode(prefs.getString('saved_items_v3_outbox')!), isEmpty);
  });

  test('a replay preserves a save queued while its older answer is held',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'saved_items_v3_outbox',
        jsonEncode([
          {
            'action': 'delete',
            'ownerAccountKey': 'account-A',
            'type': 'artwork',
            'id': 'old-item'
          },
        ]));
    final api = _GatedSavedItemsApi()
      ..holdFirstDelete = true
      ..holdFirstSave = false
      ..failDelete = true
      ..failSave = true;
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    final replay = repository.replayPendingMutations();
    await api.firstDeleteStarted.future;
    await repository.save(_item('new-item'));
    api.firstDeleteResponse.complete();
    await replay;

    final outbox =
        jsonDecode(prefs.getString('saved_items_v3_outbox')!) as List;
    expect(outbox.map((entry) => (entry as Map)['id']),
        containsAll(<String>['old-item', 'new-item']));
  });

  test('a status read never replays a queued account mutation', () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'saved_items_v3_outbox',
      jsonEncode([
        {
          'action': 'delete',
          'ownerAccountKey': 'account-A',
          'type': 'artwork',
          'id': 'saved-for-A',
        },
      ]),
    );
    final api = _GatedSavedItemsApi()
      ..holdFirstSave = false
      ..failDelete = true;
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    await repository.getSavedBatchStatus(<SavedItemRecord>[
      _item('opened-by-B'),
      SavedItemRecord(
        type: SavedItemType.communityPost,
        id: 'post-opened-by-B',
        savedAt: DateTime.utc(2026, 12, 1),
      ),
    ]);

    expect(api.deleteCalls, 0,
        reason: 'status reads are observational and cannot dispatch writes');
    expect(api.statusCalls, 1);
  });

  test('status cannot replay a queued removal past a later restore', () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'saved_items_v3_outbox',
      jsonEncode([
        {
          'action': 'delete',
          'ownerAccountKey': 'account-A',
          'type': 'artwork',
          'id': 'unrelated-Y',
        },
        {
          'action': 'delete',
          'ownerAccountKey': 'account-A',
          'type': 'artwork',
          'id': 'restored-X',
        },
      ]),
    );
    final api = _GatedSavedItemsApi()
      ..holdFirstSave = false
      ..failDelete = true;
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    await repository.getSavedBatchStatus(
      <SavedItemRecord>[_item('restored-X')],
    );
    await repository.save(_item('restored-X'));

    expect(api.deleteCalls, 0,
        reason: 'a status read cannot keep a stale delete in flight');
    expect(api.dispatchedIds, <String>['restored-X']);
    final outbox =
        jsonDecode(prefs.getString('saved_items_v3_outbox')!) as List;
    expect(
      outbox.map((entry) => (entry as Map)['id']),
      <String>['unrelated-Y'],
    );
  });

  test('B status during A replay never dispatches A again as B', () async {
    AccountIdentity.setAccountKey('account-A');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'saved_items_v3_outbox',
      jsonEncode([
        {
          'action': 'delete',
          'ownerAccountKey': 'account-A',
          'type': 'artwork',
          'id': 'private-to-A',
        },
      ]),
    );
    final api = _GatedSavedItemsApi()..holdFirstDelete = true;
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    final replayA = repository.replayPendingMutations();
    await api.firstDeleteStarted.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    final statusB = await repository.getSavedBatchStatus(<SavedItemRecord>[
      _item('opened-by-B'),
      SavedItemRecord(
        type: SavedItemType.communityPost,
        id: 'post-opened-by-B',
        savedAt: DateTime.utc(2026, 12, 1),
      ),
    ]);
    api.firstDeleteResponse.complete();
    await replayA;

    expect(api.deleteCalls, 1,
        reason: 'the one request already submitted belonged to A');
    expect(api.statusCalls, 1);
    expect(statusB, <String, bool>{
      'artwork:opened-by-B': false,
      'community_post:post-opened-by-B': false,
    });
  });

  test('missing and foreign account outbox rows are discarded without send',
      () async {
    AccountIdentity.setAccountKey('account-B');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'saved_items_v3_outbox',
      jsonEncode([
        {'action': 'delete', 'type': 'artwork', 'id': 'unowned'},
        {
          'action': 'delete',
          'ownerAccountKey': 'account-A',
          'type': 'artwork',
          'id': 'owned-by-A',
        },
      ]),
    );
    final api = _GatedSavedItemsApi()..holdFirstSave = false;
    final repository = SavedItemsRepository(api: api, prefs: prefs);
    addTearDown(repository.dispose);

    await repository.replayPendingMutations();

    expect(api.deleteCalls, 0);
    expect(jsonDecode(prefs.getString('saved_items_v3_outbox')!), isEmpty);
  });
}
