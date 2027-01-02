import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

SavedItemRecord _post(String id) => SavedItemRecord(
      type: SavedItemType.communityPost,
      id: id,
      savedAt: DateTime.utc(2026, 12, 1),
    );

String _key(SavedItemRecord item) => '${item.type.storageKey}:${item.id}';

class _SavedItemsApi implements BackendApiService {
  final Map<String, SavedItemRecord> serverItems = <String, SavedItemRecord>{};
  final Map<String, bool> statusAnswers = <String, bool>{};
  final List<SavedItemType?> pageReads = <SavedItemType?>[];
  final List<String> saveAttempts = <String>[];
  final List<SavedItemRecord> saveBodies = <SavedItemRecord>[];
  final List<String> successfulSaves = <String>[];
  final List<SavedItemRecord> successfulSaveBodies = <SavedItemRecord>[];
  final List<String> deleteAttempts = <String>[];
  final List<String> successfulDeletes = <String>[];
  bool authSession = true;
  int statusCalls = 0;
  int failedSavesRemaining = 0;
  int failedDeletesRemaining = 0;
  Completer<void>? saveStarted;
  Completer<void>? saveRelease;
  Completer<void>? deleteStarted;
  Completer<void>? deleteRelease;

  @override
  bool get hasAuthSession => authSession;

  @override
  Future<void> ensureAuthLoaded({String? walletAddress}) async {}

  @override
  Future<SavedItemsPage> getSavedItems({
    SavedItemType? type,
    int limit = 50,
    String? cursor,
  }) async {
    pageReads.add(type);
    return SavedItemsPage(
      items: serverItems.values
          .where((item) => type == null || item.type == type)
          .toList(growable: false),
    );
  }

  @override
  Future<SavedItemRecord> saveSavedItem(SavedItemRecord item) async {
    saveAttempts.add(_key(item));
    saveBodies.add(item);
    final gate = saveRelease;
    if (gate != null) {
      saveRelease = null;
      if (!(saveStarted?.isCompleted ?? true)) saveStarted!.complete();
      await gate.future;
    }
    if (failedSavesRemaining > 0) {
      failedSavesRemaining -= 1;
      throw StateError('save failed');
    }
    serverItems[_key(item)] = item;
    successfulSaves.add(_key(item));
    successfulSaveBodies.add(item);
    return item;
  }

  @override
  Future<void> deleteSavedItem(SavedItemType type, String id) async {
    final key = '${type.storageKey}:$id';
    deleteAttempts.add(key);
    final gate = deleteRelease;
    if (gate != null) {
      deleteRelease = null;
      if (!(deleteStarted?.isCompleted ?? true)) deleteStarted!.complete();
      await gate.future;
    }
    if (failedDeletesRemaining > 0) {
      failedDeletesRemaining -= 1;
      throw StateError('delete failed');
    }
    serverItems.remove(key);
    successfulDeletes.add(key);
  }

  @override
  Future<Map<String, bool>> getSavedBatchStatus(
    Iterable<SavedItemRecord> items,
  ) async {
    statusCalls += 1;
    return <String, bool>{
      for (final item in items)
        _key(item):
            statusAnswers[_key(item)] ?? serverItems.containsKey(_key(item)),
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailOutboxRemovalOnce extends InMemorySharedPreferencesStore {
  _FailOutboxRemovalOnce() : super.empty();

  bool failedOutboxRemoval = false;
  final attemptedRemovals = <String>[];

  @override
  Future<bool> remove(String key) async {
    attemptedRemovals.add(key);
    if (key == 'flutter.saved_items_v3_outbox' && !failedOutboxRemoval) {
      failedOutboxRemoval = true;
      throw StateError('outbox removal failed once');
    }
    return super.remove(key);
  }
}

class _RefuseOutboxWriteOnce extends InMemorySharedPreferencesStore {
  _RefuseOutboxWriteOnce() : super.empty();

  bool refuseNextOutboxWrite = false;
  int outboxWriteAttempts = 0;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.saved_items_v3_outbox') {
      outboxWriteAttempts += 1;
      if (refuseNextOutboxWrite) {
        refuseNextOutboxWrite = false;
        return false;
      }
    }
    return super.setValue(valueType, key, value);
  }
}

class _FailCacheRemovalOnce extends InMemorySharedPreferencesStore {
  _FailCacheRemovalOnce() : super.empty();

  bool failedCacheRemoval = false;

  @override
  Future<bool> remove(String key) async {
    if (key == 'flutter.saved_items_v3_cache' && !failedCacheRemoval) {
      failedCacheRemoval = true;
      throw StateError('cache removal failed once');
    }
    return super.remove(key);
  }
}

class _SwitchAfterCacheEntryRepository extends SavedItemsRepository {
  _SwitchAfterCacheEntryRepository({required BackendApiService api})
      : super(api: api);

  bool switchAfterNextEntry = true;

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) {
    final pending = super.cacheItems(items);
    if (switchAfterNextEntry) {
      switchAfterNextEntry = false;
      AccountIdentity.setAccountKey('account-b');
      AccountIdentity.notifyListenersChanged();
    }
    return pending;
  }
}

class _FailBookmarkRemovalOnce extends InMemorySharedPreferencesStore {
  _FailBookmarkRemovalOnce() : super.empty();

  bool failedBookmarkRemoval = false;
  final attemptedRemovals = <String>[];

  @override
  Future<bool> remove(String key) async {
    attemptedRemovals.add(key);
    if (key == 'flutter.community_bookmarks' && !failedBookmarkRemoval) {
      failedBookmarkRemoval = true;
      throw StateError('bookmark removal failed once');
    }
    return super.remove(key);
  }
}

Future<_FailOutboxRemovalOnce> _installFailingPreferences() async {
  final store = _FailOutboxRemovalOnce();
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
  await store.setValue(
    'String',
    'flutter.saved_items_v3_cache',
    jsonEncode(<String, Object>{
      'ownerAccountKey': 'account-a',
      'items': <Map<String, dynamic>>[_post('private-post-a').toJson()],
    }),
  );
  await store.setValue(
    'String',
    'flutter.saved_items_v3_outbox',
    jsonEncode(<Map<String, Object>>[
      <String, Object>{
        'action': 'delete',
        'ownerAccountKey': 'account-a',
        'type': SavedItemType.communityPost.storageKey,
        'id': 'private-post-a',
      },
    ]),
  );
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    AccountIdentity.resetForTesting();
  });

  tearDown(AccountIdentity.resetForTesting);

  test('failed outbox cleanup cannot show A cache for B or after reopen',
      () async {
    final store = await _installFailingPreferences();
    final api = _SavedItemsApi()
      ..serverItems[_key(_post('post-b'))] = _post('post-b');
    AccountIdentity.setAccountKey('account-a');
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);
    expect(provider.savedPostIds, <String>{'private-post-a'});

    final notifications = <Set<String>>[];
    provider.addListener(() => notifications.add(provider.savedPostIds));
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    await provider.identityCleanupForTesting;
    await provider.initialize();

    expect(store.failedOutboxRemoval, isTrue);
    expect(
        store.attemptedRemovals,
        containsAll(<String>[
          'flutter.saved_items_v3_cache',
          'flutter.saved_items_v3_outbox',
        ]));
    expect(api.pageReads, containsAll(SavedItemType.values));
    expect(api.saveAttempts, isEmpty);
    expect(provider.savedPostIds, <String>{'post-b'});
    expect(
        notifications.every((ids) => !ids.contains('private-post-a')), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final cache = jsonDecode(prefs.getString('saved_items_v3_cache')!) as Map;
    expect(cache['ownerAccountKey'], 'account-b');
    expect(
      (cache['items'] as List).map((item) => (item as Map)['id']),
      <String>['post-b'],
    );

    final reopened = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(reopened.dispose);
    await reopened.initialize(syncBackend: false);
    expect(reopened.savedPostIds, <String>{'post-b'});
    expect(reopened.savedPostIds, isNot(contains('private-post-a')));
  });

  test('a cache write held across an account switch never becomes B data',
      () async {
    final store = _FailCacheRemovalOnce();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    await store.setValue(
      'String',
      'flutter.saved_items_v3_cache',
      jsonEncode(<String, Object>{
        'ownerAccountKey': 'account-a',
        'items': <Map<String, dynamic>>[_post('private-post-a').toJson()],
      }),
    );
    AccountIdentity.setAccountKey('account-a');
    final api = _SavedItemsApi();
    final provider = SavedItemsProvider(
      repository: _SwitchAfterCacheEntryRepository(api: api),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);

    await expectLater(
      provider.saveItem(_post('another-private-post-a')),
      throwsA(isA<SavedItemsOperationCancelled>()),
    );
    await provider.identityCleanupForTesting;
    expect(store.failedCacheRemoval, isTrue);
    expect(api.saveAttempts, isEmpty);

    SharedPreferences.resetStatic();
    final reopened = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(reopened.dispose);
    final firstLoads = <Set<String>>[];
    reopened.addListener(() => firstLoads.add(reopened.savedPostIds));
    await reopened.initialize(syncBackend: false);

    expect(reopened.savedPostIds, isEmpty);
    expect(firstLoads.every((ids) => ids.isEmpty), isTrue);
  });

  for (final failBookmarkRemoval in <bool>[false, true]) {
    test(
        'unowned legacy records stay hidden after B refresh and reopen'
        '${failBookmarkRemoval ? ' when bookmark removal fails once' : ''}',
        () async {
      final store = _FailBookmarkRemovalOnce();
      SharedPreferencesStorePlatform.instance = store;
      SharedPreferences.resetStatic();
      await store.setValue(
        'String',
        'flutter.saved_items_v2',
        jsonEncode(<Map<String, dynamic>>[_post('unowned-v2').toJson()]),
      );
      await store.setValue(
        'StringList',
        'flutter.community_bookmarks',
        <String>['unowned-bookmark'],
      );
      await store.setValue(
        'String',
        'flutter.saved_timestamps',
        jsonEncode(<String, String>{
          'community_post:post-b': '2099-01-01T00:00:00.000Z',
        }),
      );

      if (failBookmarkRemoval) {
        AccountIdentity.setAccountKey('account-a');
        final oldAccount = SavedItemsProvider(
          repository: SavedItemsRepository(api: _SavedItemsApi()),
        );
        await oldAccount.initialize(syncBackend: false);
        AccountIdentity.setAccountKey('account-b');
        AccountIdentity.notifyListenersChanged();
        await oldAccount.identityCleanupForTesting;
        oldAccount.dispose();
        await store.setValue(
          'String',
          'flutter.saved_items_v2',
          jsonEncode(<Map<String, dynamic>>[_post('unowned-v2').toJson()]),
        );
        await store.setValue(
          'String',
          'flutter.saved_timestamps',
          jsonEncode(<String, String>{
            'community_post:post-b': '2099-01-01T00:00:00.000Z',
          }),
        );
      } else {
        AccountIdentity.setAccountKey('account-b');
      }

      final api = _SavedItemsApi()
        ..serverItems[_key(_post('post-b'))] = _post('post-b');
      final provider = SavedItemsProvider(
        repository: SavedItemsRepository(api: api),
      );
      var providerDisposed = false;
      addTearDown(() {
        if (providerDisposed) return;
        providerDisposed = true;
        provider.dispose();
      });
      final notifications = <Set<String>>[];
      provider.addListener(() => notifications.add(provider.savedPostIds));
      await provider.initialize();

      expect(provider.savedPostIds, <String>{'post-b'});
      expect(api.saveAttempts, isEmpty);
      expect(
        notifications.every((ids) =>
            !ids.contains('unowned-v2') && !ids.contains('unowned-bookmark')),
        isTrue,
      );
      if (failBookmarkRemoval) {
        expect(store.failedBookmarkRemoval, isTrue);
        expect(
            store.attemptedRemovals, contains('flutter.community_bookmarks'));
      }

      providerDisposed = true;
      provider.dispose();
      // Reload the platform-backed values after the one refused removal.
      SharedPreferences.resetStatic();
      final reopened = SavedItemsProvider(
        repository: SavedItemsRepository(api: api),
      );
      addTearDown(reopened.dispose);
      final reopenedNotifications = <Set<String>>[];
      reopened
          .addListener(() => reopenedNotifications.add(reopened.savedPostIds));
      await reopened.initialize();

      expect(reopened.savedPostIds, <String>{'post-b'});
      expect(
          reopened.savedPostItems.single.savedAt.isBefore(DateTime.utc(2099)),
          isTrue);
      expect(
        reopenedNotifications.every((ids) =>
            !ids.contains('unowned-v2') && !ids.contains('unowned-bookmark')),
        isTrue,
      );
      expect(api.saveAttempts, isEmpty);
    });
  }

  test('batch status cannot restore a pending offline removal; replay is once',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('account-a');
    final item = _post('offline-delete');
    final api = _SavedItemsApi()
      ..serverItems[_key(item)] = item
      ..failedDeletesRemaining = 1
      ..statusAnswers[_key(item)] = true;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    await provider.initialize();
    await provider.removeItem(item.type, item.id);
    expect(provider.isPostSaved(item.id), isFalse);

    await provider.hydrateSavedBatchStatus(<SavedItemType, Iterable<String>>{
      item.type: <String>[item.id],
    });
    expect(provider.isPostSaved(item.id), isFalse);
    final prefs = await SharedPreferences.getInstance();
    final cache = jsonDecode(prefs.getString('saved_items_v3_cache')!) as Map;
    expect(cache['items'], isEmpty);
    expect(
        prefs.getString('saved_items_v3_outbox'), contains('offline-delete'));

    provider.dispose();
    final reopened = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(reopened.dispose);
    await reopened.initialize();

    expect(reopened.isPostSaved(item.id), isFalse);
    expect(api.successfulDeletes, <String>[_key(item)]);
    expect(api.successfulSaves, isEmpty);
    expect(
        (await SharedPreferences.getInstance())
            .getString('saved_items_v3_outbox'),
        '[]');
  });

  test('pending offline save keeps its full cache record and replays once',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('account-a');
    final item = SavedItemRecord(
      type: SavedItemType.communityPost,
      id: 'offline-save',
      savedAt: DateTime.utc(2025, 6, 12, 9, 30),
      title: 'Saved offline title',
      subtitle: 'A complete saved post',
      imageUrl: 'https://example.test/offline-cover.jpg',
      authorId: 'offline-author-id',
      authorName: 'Offline Author',
      metadata: const <String, dynamic>{
        'tags': <String>['offline', 'saved']
      },
    );
    final api = _SavedItemsApi()
      ..failedSavesRemaining = 1
      ..statusAnswers[_key(item)] = false;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    await provider.initialize();
    await provider.saveItem(item);
    expect(provider.isPostSaved(item.id), isTrue);

    await provider.reconcileVisibleItems(<SavedItemRecord>[item]);
    expect(provider.isPostSaved(item.id), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final cache = jsonDecode(prefs.getString('saved_items_v3_cache')!) as Map;
    expect(cache['ownerAccountKey'], 'account-a');
    expect((cache['items'] as List).single, item.toJson());
    final queued =
        jsonDecode(prefs.getString('saved_items_v3_outbox')!) as List;
    expect((queued.single as Map)['item'], item.toJson());

    provider.dispose();
    api.authSession = false;
    final reopened = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(reopened.dispose);
    await reopened.initialize();

    expect(reopened.isPostSaved(item.id), isTrue);
    final restored = reopened.savedPostItems.single;
    expect(restored.title, item.title);
    expect(restored.authorName, item.authorName);
    expect(restored.authorId, item.authorId);
    expect(restored.imageUrl, item.imageUrl);
    expect(restored.savedAt, item.savedAt);
    expect(restored.metadata, item.metadata);

    api.authSession = true;
    await reopened.refreshFromBackend();
    expect(api.successfulSaves, <String>[_key(item)]);
    expect(api.successfulSaveBodies.single.toJson(), item.toJson());
    expect(api.successfulDeletes, isEmpty);
    expect(
        (await SharedPreferences.getInstance())
            .getString('saved_items_v3_outbox'),
        '[]');
  });

  test('restoring from nobody keeps only the arriving account records',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);
    AccountIdentity.setAccountKey('account-a');
    final savedOffline = SavedItemRecord(
      type: SavedItemType.communityPost,
      id: 'startup-offline-save',
      savedAt: DateTime.utc(2025, 6, 12, 9, 30),
      title: 'Saved offline title',
      subtitle: 'A complete saved post',
      imageUrl: 'https://example.test/startup-cover.jpg',
      authorId: 'startup-author-id',
      authorName: 'Startup Author',
      metadata: const <String, dynamic>{
        'tags': <String>['startup', 'saved']
      },
    );
    final removedOffline = _post('startup-offline-delete');
    final api = _SavedItemsApi()
      ..serverItems[_key(removedOffline)] = removedOffline
      ..failedSavesRemaining = 1
      ..failedDeletesRemaining = 1;
    final first = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    await first.initialize(syncBackend: false);
    await first.saveItem(savedOffline);
    await first.removeItem(removedOffline.type, removedOffline.id);
    expect(first.savedPostItems.single.toJson(), savedOffline.toJson());
    first.dispose();

    SharedPreferences.resetStatic();
    AccountIdentity.resetForTesting();
    final restored = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    var restoredDisposed = false;
    addTearDown(() {
      if (!restoredDisposed) restored.dispose();
    });
    await restored.initialize(syncBackend: false);
    expect(restored.savedPostItems, isEmpty);

    AccountIdentity.setAccountKey('account-a');
    await restored.initialize(syncBackend: false);
    expect(restored.savedPostItems.single.toJson(), savedOffline.toJson());
    expect(restored.isPostSaved(removedOffline.id), isFalse);
    final queuedForA = jsonDecode(
      (await SharedPreferences.getInstance())
          .getString('saved_items_v3_outbox')!,
    ) as List<dynamic>;
    expect(
      queuedForA.map((row) => (row as Map)['action']),
      containsAll(<String>['save', 'delete']),
    );
    expect(
      queuedForA.every((row) => (row as Map)['ownerAccountKey'] == 'account-a'),
      isTrue,
    );

    final saveAttemptsBeforeReplay = api.saveAttempts.length;
    final deleteAttemptsBeforeReplay = api.deleteAttempts.length;
    await restored.refreshFromBackend();
    expect(api.saveAttempts.length - saveAttemptsBeforeReplay, 1);
    expect(api.deleteAttempts.length - deleteAttemptsBeforeReplay, 1);
    expect(api.successfulSaves, <String>[_key(savedOffline)]);
    expect(api.successfulDeletes, <String>[_key(removedOffline)]);
    restoredDisposed = true;
    restored.dispose();

    SharedPreferences.setMockInitialValues(<String, Object>{
      'saved_items_v3_cache': jsonEncode(<String, Object>{
        'ownerAccountKey': 'account-a',
        'items': <Map<String, dynamic>>[savedOffline.toJson()],
      }),
      'saved_items_v3_outbox': jsonEncode(<Map<String, Object>>[
        <String, Object>{
          'action': 'save',
          'ownerAccountKey': 'account-a',
          'type': savedOffline.type.storageKey,
          'id': savedOffline.id,
          'item': savedOffline.toJson(),
        },
        <String, Object>{
          'action': 'delete',
          'ownerAccountKey': 'account-a',
          'type': removedOffline.type.storageKey,
          'id': removedOffline.id,
        },
      ]),
    });
    AccountIdentity.resetForTesting();
    final apiForB = _SavedItemsApi();
    final restoredForB = SavedItemsProvider(
      repository: SavedItemsRepository(api: apiForB),
    );
    addTearDown(restoredForB.dispose);
    await restoredForB.initialize(syncBackend: false);
    AccountIdentity.setAccountKey('account-b');
    await restoredForB.initialize(syncBackend: false);
    expect(restoredForB.savedPostItems, isEmpty);
    SharedPreferences.resetStatic();
    final prefsAfterB = await SharedPreferences.getInstance();
    final cacheAfterB =
        jsonDecode(prefsAfterB.getString('saved_items_v3_cache')!) as Map;
    expect(cacheAfterB['ownerAccountKey'], 'account-a');
    expect(cacheAfterB['items'], <Map<String, dynamic>>[savedOffline.toJson()]);
    final queueAfterB =
        jsonDecode(prefsAfterB.getString('saved_items_v3_outbox')!) as List;
    expect(queueAfterB, hasLength(2));
    expect(
      queueAfterB
          .every((row) => (row as Map)['ownerAccountKey'] == 'account-a'),
      isTrue,
    );
    await restoredForB.refreshFromBackend();
    expect(apiForB.saveAttempts, isEmpty);
    expect(apiForB.deleteAttempts, isEmpty);
  });

  test('refused outbox write fails and rolls back an optimistic save',
      () async {
    final store = _RefuseOutboxWriteOnce();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    AccountIdentity.setAccountKey('account-a');
    final item = _post('refused-outbox-save');
    final api = _SavedItemsApi()..failedSavesRemaining = 1;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);

    store.refuseNextOutboxWrite = true;
    await expectLater(
      provider.saveItem(item),
      throwsA(isA<StateError>()),
    );
    expect(store.outboxWriteAttempts, 1);
    expect(provider.isPostSaved(item.id), isFalse);

    SharedPreferences.resetStatic();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('saved_items_v3_outbox'), isNull);
    final cache = jsonDecode(prefs.getString('saved_items_v3_cache')!) as Map;
    expect(cache['items'], isEmpty);
  });

  test('refused successful-delete cleanup is retried before reopen', () async {
    final store = _RefuseOutboxWriteOnce();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    AccountIdentity.setAccountKey('account-a');
    final item = _post('cleanup-after-delete');
    await store.setValue(
      'String',
      'flutter.saved_items_v3_cache',
      jsonEncode(<String, Object>{
        'ownerAccountKey': 'account-a',
        'items': <Map<String, dynamic>>[item.toJson()],
      }),
    );
    await store.setValue(
      'String',
      'flutter.saved_items_v3_outbox',
      jsonEncode(<Map<String, Object>>[
        <String, Object>{
          'action': 'save',
          'ownerAccountKey': 'account-a',
          'type': item.type.storageKey,
          'id': item.id,
          'item': item.toJson(),
        },
      ]),
    );
    // Anything that read the preferences before these values were written
    // would keep its own empty copy.
    SharedPreferences.resetStatic();
    store.outboxWriteAttempts = 0;
    final api = _SavedItemsApi()..serverItems[_key(item)] = item;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    var providerDisposed = false;
    addTearDown(() {
      if (!providerDisposed) provider.dispose();
    });
    await provider.initialize(syncBackend: false);
    expect(provider.isPostSaved(item.id), isTrue);

    store.refuseNextOutboxWrite = true;
    await provider.removeItem(item.type, item.id);
    expect(store.outboxWriteAttempts, 2);
    expect(provider.isPostSaved(item.id), isFalse);
    expect(api.successfulDeletes, <String>[_key(item)]);
    providerDisposed = true;
    provider.dispose();

    SharedPreferences.resetStatic();
    final reopened = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(reopened.dispose);
    await reopened.initialize();
    expect(reopened.isPostSaved(item.id), isFalse);
    expect(api.successfulSaves, isEmpty);
  });

  test('same-account notice keeps a failed held save queued for replay',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('account-a');
    final item = _post('same-account-held-save');
    final saveStarted = Completer<void>();
    final saveRelease = Completer<void>();
    final api = _SavedItemsApi()
      ..saveStarted = saveStarted
      ..saveRelease = saveRelease
      ..failedSavesRemaining = 1;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);

    final saving = provider.saveItem(item);
    await saveStarted.future;
    AccountIdentity.notifyListenersChanged();
    saveRelease.complete();
    await saving;

    expect(provider.isPostSaved(item.id), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final queued =
        jsonDecode(prefs.getString('saved_items_v3_outbox')!) as List;
    expect((queued.single as Map)['item'], item.toJson());
    await provider.refreshFromBackend();
    expect(api.successfulSaves, <String>[_key(item)]);
    expect(provider.isPostSaved(item.id), isTrue);
  });

  Future<(SavedItemsProvider, _SavedItemsApi, SavedItemRecord)>
      waitingSave() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('account-a');
    final item = _post('waiting-save');
    final api = _SavedItemsApi()..failedSavesRemaining = 1;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);
    await provider.saveItem(item);
    expect(api.successfulSaves, isEmpty);
    return (provider, api, item);
  }

  Future<List<String?>> storedState() async {
    final prefs = await SharedPreferences.getInstance();
    return <String?>[
      prefs.getString('saved_items_v3_cache'),
      prefs.getString('saved_items_v3_outbox'),
    ];
  }

  test('a session that merely ended keeps a save that still waits', () async {
    final (provider, api, item) = await waitingSave();

    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    await AccountIdentity.runCleanup(
      AccountCleanupKind.session,
      AccountIdentity.purgeChangedAccount,
    );
    await provider.identityCleanupForTesting;
    await provider.initialize(syncBackend: false);
    expect(provider.savedPostIds, isEmpty, reason: 'a guest sees none of it');

    AccountIdentity.setAccountKey('account-a');
    AccountIdentity.notifyListenersChanged();
    await provider.initialize();
    expect(api.successfulSaves, <String>[_key(item)]);
    expect(provider.isPostSaved(item.id), isTrue);
    await provider.refreshFromBackend();
    expect(api.successfulSaves, hasLength(1), reason: 'sent once');
  });

  test('another person signing in after an ended session drops what waited',
      () async {
    final (provider, api, _) = await waitingSave();

    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    await AccountIdentity.runCleanup(
      AccountCleanupKind.session,
      AccountIdentity.purgeChangedAccount,
    );
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    await provider.identityCleanupForTesting;
    expect(await storedState(), everyElement(isNull));
    await provider.initialize();
    expect(provider.savedPostIds, isEmpty);
    expect(api.successfulSaves, isEmpty);
  });

  test('a sign-out on purpose drops what waited', () async {
    final (provider, api, _) = await waitingSave();

    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    await AccountIdentity.runCleanup(
      AccountCleanupKind.signOut,
      AccountIdentity.purgeChangedAccount,
    );
    await pumpEventQueue();
    await provider.identityCleanupForTesting;
    expect(await storedState(), everyElement(isNull));

    AccountIdentity.setAccountKey('account-a');
    AccountIdentity.notifyListenersChanged();
    await provider.initialize();
    expect(api.successfulSaves, isEmpty);
  });

  test('same-account notice keeps a failed held delete queued for replay',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('account-a');
    final item = _post('same-account-held-delete');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'saved_items_v3_cache',
      jsonEncode(<String, Object>{
        'ownerAccountKey': 'account-a',
        'items': <Map<String, dynamic>>[item.toJson()],
      }),
    );
    final deleteStarted = Completer<void>();
    final deleteRelease = Completer<void>();
    final api = _SavedItemsApi()
      ..serverItems[_key(item)] = item
      ..deleteStarted = deleteStarted
      ..deleteRelease = deleteRelease
      ..failedDeletesRemaining = 1;
    final provider = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);

    final deleting = provider.removeItem(item.type, item.id);
    await deleteStarted.future;
    AccountIdentity.notifyListenersChanged();
    deleteRelease.complete();
    await deleting;

    expect(provider.isPostSaved(item.id), isFalse);
    final queued =
        jsonDecode(prefs.getString('saved_items_v3_outbox')!) as List;
    expect((queued.single as Map)['action'], 'delete');
    await provider.refreshFromBackend();
    expect(api.successfulDeletes, <String>[_key(item)]);
    expect(provider.isPostSaved(item.id), isFalse);
  });

  test('a removal on another device stays removed after reopening', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('account-a');
    final removedElsewhere = _post('removed-on-another-device');
    final api = _SavedItemsApi()
      ..serverItems[_key(removedElsewhere)] = removedElsewhere;
    final first =
        SavedItemsProvider(repository: SavedItemsRepository(api: api));
    await first.initialize();
    expect(first.isPostSaved(removedElsewhere.id), isTrue);
    first.dispose();

    api.serverItems.remove(_key(removedElsewhere));
    api.statusAnswers[_key(removedElsewhere)] = false;
    final reopened = SavedItemsProvider(
      repository: SavedItemsRepository(api: api),
    );
    addTearDown(reopened.dispose);
    await reopened.initialize();

    expect(reopened.isPostSaved(removedElsewhere.id), isFalse);
    expect(api.saveAttempts, isEmpty);
    expect(api.statusCalls, 0);
    final prefs = await SharedPreferences.getInstance();
    expect(
      jsonDecode(prefs.getString('saved_items_v3_outbox') ?? '[]'),
      isEmpty,
    );
  });
}
