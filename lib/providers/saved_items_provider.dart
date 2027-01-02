import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_item.dart';
import '../services/account_cache_store.dart';
import '../services/account_identity.dart';
import '../services/saved_items_repository.dart';
import '../services/user_action_logger.dart';
import '../utils/page_progress.dart';

class SavedItemsAuthenticationRequired implements Exception {
  const SavedItemsAuthenticationRequired();

  @override
  String toString() => 'Authentication required to change saved items';
}

/// A saved-item mutation stopped because its account owner was replaced or
/// its provider was disposed. Callers must not treat this as a completed save.
class SavedItemsOperationCancelled implements Exception {
  const SavedItemsOperationCancelled();

  @override
  String toString() => 'Saved-items operation cancelled';
}

class SavedItemsProvider extends ChangeNotifier {
  SavedItemsProvider({
    SavedItemsRepository? repository,
    @visibleForTesting
    Future<void> Function(AccountCacheScope scope)?
        institutionSaveLoggerForTesting,
  })  : _repository = repository ?? SavedItemsRepository(),
        _institutionSaveLoggerForTesting = institutionSaveLoggerForTesting {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
    AccountIdentity.addAnotherAccountListener(_forgetPersistedState);
  }

  static const _storageKeyV2 = 'saved_items_v2';
  static const _artworkKey = 'saved_artwork_ids';
  static const _postKey = 'saved_post_ids';
  static const _bookmarkKey = 'community_bookmarks';
  static const _timestampKey = 'saved_timestamps';

  final SavedItemsRepository _repository;
  final Future<void> Function(AccountCacheScope scope)?
      _institutionSaveLoggerForTesting;
  Future<void> _institutionSaveLogTail = Future<void>.value();
  int _institutionSaveLogGeneration = 0;

  @visibleForTesting
  Future<void> get institutionSaveLogForTesting => _institutionSaveLogTail;

  final Map<SavedItemType, Map<String, SavedItemRecord>> _itemsByType = {
    for (final type in SavedItemType.values) type: <String, SavedItemRecord>{},
  };
  final Map<SavedItemType, String?> _nextCursorByType = {
    for (final type in SavedItemType.values) type: null,
  };
  final Map<SavedItemType, bool> _typePageLoaded = {
    for (final type in SavedItemType.values) type: false,
  };
  final Map<SavedItemType, PageProgress> _pageProgressByType = {
    for (final type in SavedItemType.values) type: const PageProgress(),
  };
  final Map<SavedItemType, PageSession> _pageSessions = {
    for (final type in SavedItemType.values) type: PageSession(),
  };
  final Map<SavedItemType, Future<bool>> _loadMoreRequests =
      <SavedItemType, Future<bool>>{};
  final Map<SavedItemType, bool> _loadMoreFailedByType =
      <SavedItemType, bool>{};
  final Map<String, int> _itemMutationSequences = <String, int>{};
  final Map<String, int> _inFlightItemMutations = <String, int>{};
  int _itemMutationSequence = 0;

  /// An answer that was asked for before this change does not decide the item.
  void _markChanged(String itemKey) =>
      _itemMutationSequences[itemKey] = ++_itemMutationSequence;

  Set<String> _itemKeysChangedSince(int sequence) => <String>{
        for (final entry in _itemMutationSequences.entries)
          if (entry.value > sequence) entry.key,
        ..._inFlightItemMutations.keys,
      };

  bool _isItemMutationInFlight(String itemKey) =>
      (_inFlightItemMutations[itemKey] ?? 0) > 0;

  void _beginItemMutation(String itemKey) {
    _inFlightItemMutations.update(
      itemKey,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }

  void _endItemMutation(String itemKey) {
    final count = _inFlightItemMutations[itemKey] ?? 0;
    if (count <= 1) {
      _inFlightItemMutations.remove(itemKey);
    } else {
      _inFlightItemMutations[itemKey] = count - 1;
    }
  }

  Future<T> _trackItemMutation<T>(
    String itemKey,
    Future<T> Function() operation,
  ) {
    _beginItemMutation(itemKey);
    return operation().whenComplete(() => _endItemMutation(itemKey));
  }

  void Function(String postId, bool isSaved)? onCommunityPostSaved;

  bool _isInitialized = false;
  int _initializationCount = 0;
  // The account the held items were loaded for. A same-account identity change
  // (wallet link, re-issued token) keeps the items, the cache and the outbox.
  String _heldAccountKey = AccountIdentity.accountKey;
  bool _isSyncing = false;
  bool _refreshInFlight = false;
  bool _disposed = false;
  SharedPreferences? _prefs;
  int _identityGeneration = 0;
  Future<void> _identityCleanup = Future<void>.value();
  Future<void> _persistenceTail = Future<void>.value();
  final Map<String, _InstitutionMutationQueue> _itemMutations =
      <String, _InstitutionMutationQueue>{};

  bool get isInitialized => _isInitialized;

  /// Covers the complete first read, including disk and restored account
  /// session checks that finish after the local cache becomes available.
  bool get isInitializationInFlight => _initializationCount > 0;

  /// Whether the last read of the account's saved items did not arrive.
  bool get syncFailed => _syncFailed;
  bool _syncFailed = false;
  bool get isSyncing => _isSyncing;
  bool get isRefreshInFlight => _refreshInFlight || _isSyncing;

  @visibleForTesting
  Future<void> get identityCleanupForTesting => _identityCleanup;

  @override
  void dispose() {
    _disposed = true;
    _identityGeneration++;
    _institutionSaveLogGeneration++;
    _institutionSaveLogTail = Future<void>.value();
    for (final queue in _itemMutations.values) {
      _cancelInstitutionMutationQueue(queue);
    }
    _itemMutations.clear();
    for (final session in _pageSessions.values) {
      session.start();
    }
    _loadMoreRequests.clear();
    _isSyncing = false;
    _refreshInFlight = false;
    _initializationCount = 0;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    AccountIdentity.removeAnotherAccountListener(_forgetPersistedState);
    _repository.dispose();
    super.dispose();
  }

  Set<String> get savedArtworkIds =>
      Set.unmodifiable(_idsForType(SavedItemType.artwork));
  Set<String> get savedEventIds =>
      Set.unmodifiable(_idsForType(SavedItemType.event));
  Set<String> get savedCollectionIds =>
      Set.unmodifiable(_idsForType(SavedItemType.collection));
  Set<String> get savedExhibitionIds =>
      Set.unmodifiable(_idsForType(SavedItemType.exhibition));
  Set<String> get savedPostIds =>
      Set.unmodifiable(_idsForType(SavedItemType.communityPost));

  List<SavedItemRecord> get savedArtworkItems =>
      _sortedItemsForType(SavedItemType.artwork);
  List<SavedItemRecord> get savedEventItems =>
      _sortedItemsForType(SavedItemType.event);
  List<SavedItemRecord> get savedCollectionItems =>
      _sortedItemsForType(SavedItemType.collection);
  List<SavedItemRecord> get savedExhibitionItems =>
      _sortedItemsForType(SavedItemType.exhibition);
  List<SavedItemRecord> get savedPostItems =>
      _sortedItemsForType(SavedItemType.communityPost);
  List<SavedItemRecord> get savedArtistItems =>
      _sortedItemsForType(SavedItemType.artist);
  List<SavedItemRecord> get savedInstitutionItems =>
      _sortedItemsForType(SavedItemType.institution);
  List<SavedItemRecord> get savedGroupItems =>
      _sortedItemsForType(SavedItemType.group);
  List<SavedItemRecord> get savedMarkerItems =>
      _sortedItemsForType(SavedItemType.marker);

  int get savedArtworksCount => _countForType(SavedItemType.artwork);
  int get savedEventsCount => _countForType(SavedItemType.event);
  int get savedCollectionsCount => _countForType(SavedItemType.collection);
  int get savedExhibitionsCount => _countForType(SavedItemType.exhibition);
  int get savedPostsCount => _countForType(SavedItemType.communityPost);
  int get savedArtistsCount => _countForType(SavedItemType.artist);
  int get savedInstitutionsCount => _countForType(SavedItemType.institution);
  int get savedGroupsCount => _countForType(SavedItemType.group);
  int get savedMarkersCount => _countForType(SavedItemType.marker);

  int get totalSavedCount =>
      _itemsByType.values.fold<int>(0, (sum, items) => sum + items.length);

  bool hasMore(SavedItemType type) =>
      _pageProgressByType[type]?.hasMore ?? true;

  bool loadMoreFailed(SavedItemType type) =>
      _loadMoreFailedByType[type] ?? false;

  DateTime? get mostRecentSave {
    DateTime? latest;
    for (final items in _itemsByType.values) {
      for (final item in items.values) {
        if (latest == null || item.savedAt.isAfter(latest)) {
          latest = item.savedAt;
        }
      }
    }
    return latest;
  }

  void _handleAccountIdentityChanged() {
    final key = AccountIdentity.accountKey;
    if (key.isNotEmpty && key == _heldAccountKey) return;
    // A session that merely ended keeps what still waits to be sent: every row
    // names its owner and is shown to nobody else. It goes with a sign-out on
    // purpose and when another person signs in.
    _resetForIdentityChange(clearPersistedState: false);
    if (key.isEmpty) {
      AccountIdentity.whenLeavingOnPurpose(_forgetPersistedState);
    }
  }

  void _forgetPersistedState() {
    if (!_disposed) _identityCleanup = _clearPersistedAccountState();
  }

  void _resetForIdentityChange({bool clearPersistedState = true}) {
    if (_disposed) return;
    _heldAccountKey = AccountIdentity.accountKey;
    _identityGeneration += 1;
    for (final queue in _itemMutations.values) {
      _cancelInstitutionMutationQueue(queue);
    }
    _itemMutations.clear();
    _institutionSaveLogGeneration += 1;
    _institutionSaveLogTail = Future<void>.value();
    _itemMutationSequences.clear();
    _inFlightItemMutations.clear();
    _itemMutationSequence = 0;
    for (final session in _pageSessions.values) {
      session.start();
    }
    _loadMoreRequests.clear();
    _loadMoreFailedByType.clear();
    _replaceAll(const <SavedItemRecord>[]);
    _isInitialized = false;
    _syncFailed = false;
    _isSyncing = false;
    _refreshInFlight = false;
    notifyListeners();
    if (clearPersistedState) {
      _identityCleanup = _clearPersistedAccountState();
    }
  }

  Future<void> _clearPersistedAccountState() =>
      _serializePersistence<void>(() async {
        try {
          await _repository.clearCachedState();
        } catch (_) {}
        try {
          final prefs = _prefs ??= await SharedPreferences.getInstance();
          for (final key in <String>[
            _storageKeyV2,
            _artworkKey,
            _postKey,
            _bookmarkKey,
            _timestampKey,
            'saved_compat_owner_v1',
          ]) {
            try {
              await prefs.remove(key);
            } catch (_) {
              // Each compatibility key is independent; keep clearing the rest.
            }
          }
        } catch (_) {
          // Account changes still clear memory if local storage is unavailable.
        }
      });

  Future<T> _serializePersistence<T>(Future<T> Function() operation) {
    final result = _persistenceTail.then((_) => operation());
    _persistenceTail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  Future<void> _persistCurrentItems(int generation) {
    if (!_isCurrentIdentity(generation)) return Future<void>.value();
    return _serializePersistence<void>(() async {
      if (!_isCurrentIdentity(generation)) return;
      await _repository.cacheItems(_sortedRecords());
    });
  }

  bool _isCurrentIdentity(int generation) =>
      !_disposed && generation == _identityGeneration;

  void _cancelInstitutionMutationQueue(_InstitutionMutationQueue queue) {
    const cancellation = SavedItemsOperationCancelled();
    final active = queue.activeResult;
    if (!active.isCompleted) active.completeError(cancellation);
    final queued = queue.queued;
    queue.queued = null;
    if (queued != null && !queued.result.isCompleted) {
      queued.result.completeError(cancellation);
    }
  }

  void _throwIfIdentityChanged(int generation) {
    if (!_isCurrentIdentity(generation)) {
      throw const SavedItemsOperationCancelled();
    }
  }

  Future<void> initialize({bool syncBackend = true}) async {
    if (_disposed) return;
    _initializationCount++;
    notifyListeners();
    final generation = _identityGeneration;
    try {
      await _identityCleanup;
      if (!_isCurrentIdentity(generation)) return;
      if (!_isInitialized) {
        _prefs = await SharedPreferences.getInstance();
        if (!_isCurrentIdentity(generation)) return;
        for (final key in <String>[
          _artworkKey,
          _postKey,
          'saved_compat_owner_v1',
        ]) {
          try {
            await _prefs!.remove(key);
          } catch (_) {
            // A retired key must not block the labelled cache from loading.
          }
        }
        if (!_isCurrentIdentity(generation)) return;
        final cached = await _repository.loadCachedItems();
        if (!_isCurrentIdentity(generation)) return;
        _replaceAll(cached);
        _heldAccountKey = AccountIdentity.accountKey;
        _isInitialized = true;
        notifyListeners();
      }

      if (!syncBackend) return;
      final hasBackendSession = await _repository.hasBackendSession();
      if (!_isCurrentIdentity(generation) || !hasBackendSession) return;
      await refreshFromBackend();
    } finally {
      _initializationCount--;
      if (_initializationCount < 0) _initializationCount = 0;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refreshFromBackend() async {
    if (_disposed) return;
    if (_refreshInFlight || _isSyncing) return;
    final generation = _identityGeneration;
    final mutationSequence = _itemMutationSequence;
    _refreshInFlight = true;
    _syncFailed = false;
    _loadMoreFailedByType.clear();
    notifyListeners();
    final sessionIds = <SavedItemType, int>{
      for (final type in SavedItemType.values)
        type: _pageSessions[type]!.start(),
    };
    _loadMoreRequests.clear();
    var succeeded = false;
    try {
      await _identityCleanup;
      if (!_isCurrentIdentity(generation)) return;
      // Saved items are account-scoped; without a session every per-type page
      // request would just 401. Guests keep whatever is cached locally.
      final hasBackendSession = await _repository.hasBackendSession();
      if (!_isCurrentIdentity(generation) || !hasBackendSession) return;
      _isSyncing = true;
      notifyListeners();

      await _serializePersistence<void>(() async {
        if (_isCurrentIdentity(generation)) {
          await _repository.replayPendingMutations();
        }
      });
      if (!_isCurrentIdentity(generation)) return;
      final pendingSaves = await _repository.loadPendingSaves();
      if (!_isCurrentIdentity(generation)) return;
      final pendingDeleteKeys = await _repository.loadPendingDeleteKeys();
      if (!_isCurrentIdentity(generation)) return;
      for (final type in SavedItemType.values) {
        final session = sessionIds[type]!;
        final page = await _repository.loadBackendItems(type: type, limit: 100);
        if (!_isCurrentIdentity(generation)) return;
        if (!_pageSessions[type]!.isCurrent(session)) continue;
        final changedKeys = _itemKeysChangedSince(mutationSequence);
        final pageItems = page.items
            .where((item) => !changedKeys.contains(_itemKey(item)))
            .toList(growable: false);
        final safePendingSaves = pendingSaves
            .where((item) => !changedKeys.contains(_itemKey(item)))
            .toList(growable: false);
        final confirmedSaves = _itemsByType[type]!
            .values
            .where((item) => changedKeys.contains(_itemKey(item)))
            .toList(growable: false);
        final nextCursor = _usableCursor(page.nextCursor);
        final firstPageProgress = const PageProgress().afterPage(
          succeeded: true,
          returnedCount: page.returnedCount,
          newItemCount: _countNewServerItems(
            type,
            pageItems,
            pendingDeleteKeys: pendingDeleteKeys,
          ),
          pageSize: 100,
          serverHasMore: nextCursor != null,
          shortPageEndsList: false,
        );
        _nextCursorByType[type] = nextCursor;
        _typePageLoaded[type] = true;
        _pageProgressByType[type] = firstPageProgress;
        _replaceTypeWithBackendPage(
          type: type,
          serverItems: pageItems,
          pendingSaves: [...safePendingSaves, ...confirmedSaves],
          pendingDeleteKeys: pendingDeleteKeys,
        );
      }
      await _persistCurrentItems(generation);
      if (!_isCurrentIdentity(generation)) return;
      succeeded = true;
    } catch (_) {
      // Cached state remains authoritative for offline display until replay.
      if (_isCurrentIdentity(generation)) _syncFailed = true;
    } finally {
      final pendingLoads = <Future<void>>[];
      if (_isCurrentIdentity(generation)) {
        _isSyncing = false;
        _refreshInFlight = false;
        notifyListeners();
        for (final type in SavedItemType.values) {
          final pending = _pageSessions[type]!.takePendingLoadMore();
          if (succeeded &&
              pending &&
              (_typePageLoaded[type] ?? false) &&
              (_pageProgressByType[type]?.hasMore ?? false)) {
            pendingLoads.add(loadMore(type).then<void>(
              (_) {},
              onError: (_) {},
            ));
          }
        }
      }
      await Future.wait<void>(pendingLoads);
    }
  }

  Future<bool> loadMore(SavedItemType type) {
    if (_disposed) return Future<bool>.value(false);
    final sessionState = _pageSessions[type]!;
    if (_refreshInFlight || _isSyncing) {
      sessionState.markLoadMorePending();
      return Future<bool>.value(false);
    }
    final running = _loadMoreRequests[type];
    if (running != null) return running;
    if (!(_pageProgressByType[type]?.hasMore ?? true)) {
      return Future<bool>.value(false);
    }
    final session = sessionState.current;
    final initialIds = _itemsByType[type]!.keys.toSet();
    final mutationSequence = _itemMutationSequence;
    late final Future<bool> request;
    request = _runLoadMorePage(
      type,
      session,
      initialIds,
      mutationSequence,
    ).whenComplete(() {
      if (identical(_loadMoreRequests[type], request)) {
        _loadMoreRequests.remove(type);
      }
    });
    _loadMoreRequests[type] = request;
    return request;
  }

  Future<bool> _runLoadMorePage(
    SavedItemType type,
    int session,
    Set<String> initialIds,
    int mutationSequence,
  ) async {
    final generation = _identityGeneration;
    try {
      final succeeded = await _loadMorePage(
        type,
        session,
        initialIds,
        mutationSequence,
      );
      if (succeeded &&
          _isCurrentIdentity(generation) &&
          _pageSessions[type]!.isCurrent(session) &&
          _loadMoreFailedByType.remove(type) != null) {
        notifyListeners();
      }
      return succeeded;
    } catch (_) {
      if (_isCurrentIdentity(generation) &&
          _pageSessions[type]!.isCurrent(session)) {
        _loadMoreFailedByType[type] = true;
        notifyListeners();
      }
      return false;
    }
  }

  Future<bool> _loadMorePage(SavedItemType type, int session,
      Set<String> initialIds, int mutationSequence) async {
    final generation = _identityGeneration;
    await _identityCleanup;
    if (!_isCurrentIdentity(generation) ||
        !_pageSessions[type]!.isCurrent(session)) {
      return false;
    }
    final progress = _pageProgressByType[type] ?? const PageProgress();
    if (!progress.hasMore) return false;
    final cursor = _nextCursorByType[type];
    if ((_typePageLoaded[type] ?? false) && cursor == null) {
      _pageProgressByType[type] = progress.afterPage(
        succeeded: true,
        returnedCount: 0,
        newItemCount: 0,
        serverHasMore: false,
      );
      notifyListeners();
      return true;
    }
    final page = await _repository.loadBackendItems(
      type: type,
      limit: 50,
      cursor: cursor,
    );
    if (!_isCurrentIdentity(generation) ||
        !_pageSessions[type]!.isCurrent(session)) {
      return false;
    }
    final pendingSaves = await _repository.loadPendingSaves();
    if (!_isCurrentIdentity(generation) ||
        !_pageSessions[type]!.isCurrent(session)) {
      return false;
    }
    final pendingDeleteKeys = await _repository.loadPendingDeleteKeys();
    if (!_isCurrentIdentity(generation) ||
        !_pageSessions[type]!.isCurrent(session)) {
      return false;
    }
    final removedIds = initialIds.difference(_itemsByType[type]!.keys.toSet());
    final changedKeys = _itemKeysChangedSince(mutationSequence);
    final pageItems = page.items
        .where((item) =>
            !removedIds.contains(item.id) &&
            !changedKeys.contains(_itemKey(item)))
        .toList(growable: false);
    final confirmedSaves = _itemsByType[type]!
        .values
        .where((item) => changedKeys.contains(_itemKey(item)))
        .toList(growable: false);
    final safePendingSaves = pendingSaves
        .where((item) => !changedKeys.contains(_itemKey(item)))
        .toList(growable: false);
    final pageSaves = [...safePendingSaves, ...confirmedSaves];
    final previousItems = Map<String, SavedItemRecord>.of(_itemsByType[type]!);
    final previousCursor = _nextCursorByType[type];
    final previousPageLoaded = _typePageLoaded[type]!;
    final previousProgress = _pageProgressByType[type]!;
    final nextCursor = _usableCursor(page.nextCursor);
    _nextCursorByType[type] = nextCursor;
    _typePageLoaded[type] = true;
    final existingIds =
        cursor == null ? const <String>{} : _itemsByType[type]!.keys.toSet();
    final newItemCount = _countNewServerItems(
      type,
      pageItems,
      existingIds: existingIds,
      pendingDeleteKeys: pendingDeleteKeys,
    );
    _pageProgressByType[type] = progress.afterPage(
      succeeded: true,
      returnedCount: page.returnedCount,
      newItemCount: newItemCount,
      pageSize: 50,
      serverHasMore: nextCursor != null,
      shortPageEndsList: false,
    );
    if (cursor == null) {
      _replaceTypeWithBackendPage(
        type: type,
        serverItems: pageItems,
        pendingSaves: pageSaves,
        pendingDeleteKeys: pendingDeleteKeys,
      );
    } else {
      _upsertAll(
        pageItems.where((item) => !pendingDeleteKeys.contains(_itemKey(item))),
      );
      _upsertAll(pageSaves.where((item) => item.type == type));
    }
    try {
      await _persistCurrentItems(generation);
    } catch (_) {
      if (_isCurrentIdentity(generation) &&
          _pageSessions[type]!.isCurrent(session)) {
        final prefix = '${type.storageKey}:';
        final concurrentlyChanged = <String, SavedItemRecord?>{};
        for (final key in _itemKeysChangedSince(mutationSequence)) {
          if (!key.startsWith(prefix)) continue;
          final id = key.substring(prefix.length);
          concurrentlyChanged[id] = _itemsByType[type]![id];
        }
        _itemsByType[type]!
          ..clear()
          ..addAll(previousItems);
        for (final entry in concurrentlyChanged.entries) {
          final item = entry.value;
          if (item == null) {
            _itemsByType[type]!.remove(entry.key);
          } else {
            _itemsByType[type]![entry.key] = item;
          }
        }
        _nextCursorByType[type] = previousCursor;
        _typePageLoaded[type] = previousPageLoaded;
        _pageProgressByType[type] = previousProgress;
      }
      rethrow;
    }
    if (!_isCurrentIdentity(generation) ||
        !_pageSessions[type]!.isCurrent(session)) {
      return false;
    }
    notifyListeners();
    return true;
  }

  Future<void> hydrateSavedStatus({
    required SavedItemType type,
    required Iterable<String> ids,
  }) async {
    await hydrateSavedBatchStatus({type: ids});
  }

  Future<void> hydrateSavedBatchStatus(
    Map<SavedItemType, Iterable<String>> idsByType,
  ) async {
    if (_disposed) return;
    final generation = _identityGeneration;
    final mutationSequence = _itemMutationSequence;
    final items = <SavedItemRecord>[];
    for (final entry in idsByType.entries) {
      for (final rawId in entry.value) {
        final id = rawId.trim();
        if (id.isEmpty) continue;
        items.add(
          _itemsByType[entry.key]![id] ??
              SavedItemRecord(
                type: entry.key,
                id: id,
                savedAt: DateTime.fromMillisecondsSinceEpoch(0),
              ),
        );
      }
    }
    if (items.isEmpty) return;
    if (!await _repository.hasBackendSession() ||
        !_isCurrentIdentity(generation)) {
      return;
    }

    final pendingSaves = await _repository.loadPendingSaves();
    if (!_isCurrentIdentity(generation)) return;
    final pendingDeleteKeys = await _repository.loadPendingDeleteKeys();
    if (!_isCurrentIdentity(generation)) return;
    final pendingKeys = <String>{
      ...pendingSaves.map(_itemKey),
      ...pendingDeleteKeys,
    };
    final statusMap = await _repository.getSavedBatchStatus(items);
    if (statusMap.isEmpty || !_isCurrentIdentity(generation)) return;

    var changed = false;
    for (final item in items) {
      final key = '${item.type.storageKey}:${item.id}';
      if (pendingKeys.contains(key) ||
          (_itemMutationSequences[key] ?? 0) > mutationSequence ||
          _isItemMutationInFlight(key)) {
        continue;
      }
      final isSaved = statusMap[key];
      if (isSaved == null) continue;
      final bucket = _itemsByType[item.type]!;
      final existing = bucket[item.id];
      if (isSaved) {
        if (existing == null) {
          bucket[item.id] = item.savedAt.millisecondsSinceEpoch <= 0
              ? item.copyWith(savedAt: DateTime.now())
              : item;
          changed = true;
        }
      } else if (existing != null) {
        bucket.remove(item.id);
        changed = true;
      }
    }

    if (!changed) return;
    notifyListeners();
    await _persistCurrentItems(generation);
    if (!_isCurrentIdentity(generation)) return;
  }

  Future<void> saveItem(SavedItemRecord record) =>
      _trackItemMutation(_itemKey(record), () => _saveItem(record));

  Future<void> _saveItem(SavedItemRecord record) async {
    if (_disposed) throw const SavedItemsOperationCancelled();
    final generation = _identityGeneration;
    await _identityCleanup;
    _throwIfIdentityChanged(generation);
    final hasBackendSession = await _repository.hasBackendSession();
    _throwIfIdentityChanged(generation);
    if (!hasBackendSession) {
      throw const SavedItemsAuthenticationRequired();
    }
    final normalized = record.copyWith(
      savedAt: record.savedAt.millisecondsSinceEpoch <= 0
          ? DateTime.now()
          : record.savedAt,
    );
    final itemKey = _itemKey(normalized);
    final bucket = _itemsByType[normalized.type]!;
    final previous = bucket[normalized.id];
    _markChanged(itemKey);
    _upsert(normalized);
    final mutationSequence = _itemMutationSequences[itemKey];
    notifyListeners();
    late final SavedItemRecord synced;
    try {
      await _persistCurrentItems(generation);
      _throwIfIdentityChanged(generation);
      synced = await _serializePersistence<SavedItemRecord>(() async {
        if (!_isCurrentIdentity(generation)) return normalized;
        return _repository.save(normalized);
      });
      _throwIfIdentityChanged(generation);
    } catch (_) {
      if (_isCurrentIdentity(generation) &&
          _itemMutationSequences[itemKey] == mutationSequence) {
        if (previous == null) {
          bucket.remove(normalized.id);
        } else {
          bucket[normalized.id] = previous;
        }
        notifyListeners();
        try {
          await _persistCurrentItems(generation);
        } catch (_) {
          // Keep the original mutation failure for the caller's existing path.
        }
      }
      rethrow;
    }
    if (_itemMutationSequences[itemKey] != mutationSequence) return;
    _upsert(synced);
    _markChanged(itemKey);
    if (synced.type == SavedItemType.communityPost) {
      onCommunityPostSaved?.call(synced.id, true);
    }
    await _persistCurrentItems(generation);
    _throwIfIdentityChanged(generation);
    notifyListeners();
  }

  Future<void> _setSaved(
    SavedItemType type,
    String id,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    if (_disposed) {
      return Future<void>.error(const SavedItemsOperationCancelled());
    }
    final normalizedId = id.trim();
    if (normalizedId.isEmpty) return Future<void>.value();

    if (type == SavedItemType.institution) {
      return _requestInstitutionSaved(
        normalizedId,
        isSaved,
        timestamp: timestamp,
        title: title,
        subtitle: subtitle,
        imageUrl: imageUrl,
        authorId: authorId,
        authorName: authorName,
        metadata: metadata,
      ).then((_) {});
    }

    return _performSetSaved(
      type,
      normalizedId,
      isSaved,
      rollbackOnFailure: true,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  Future<bool> _requestInstitutionSaved(
    String normalizedId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    if (_disposed) {
      return Future<bool>.error(const SavedItemsOperationCancelled());
    }
    final key = '${SavedItemType.institution.storageKey}:$normalizedId';
    final pending = _itemMutations[key];
    if (pending != null && pending.identityGeneration == _identityGeneration) {
      if (pending.activeDesired == isSaved) {
        final queued = pending.queued;
        if (queued != null) {
          queued.result.complete(false);
          pending.queued = null;
        }
        return pending.activeResult.future;
      }

      final queued = pending.queued;
      if (queued != null && queued.desired == isSaved) {
        return queued.result.future;
      }
      queued?.result.complete(false);
      final result = Completer<bool>();
      pending.queued = _QueuedInstitutionMutation(
        desired: isSaved,
        result: result,
        run: () => _performSetSaved(
          SavedItemType.institution,
          normalizedId,
          isSaved,
          rollbackOnFailure: true,
          timestamp: timestamp,
          title: title,
          subtitle: subtitle,
          imageUrl: imageUrl,
          authorId: authorId,
          authorName: authorName,
          metadata: metadata,
        ),
      );
      return result.future;
    }

    final result = Completer<bool>();
    final queue = _InstitutionMutationQueue(
      identityGeneration: _identityGeneration,
      activeDesired: isSaved,
      activeResult: result,
    );
    _itemMutations[key] = queue;
    final wasSaved = isInstitutionSaved(normalizedId);
    unawaited(
      _completeInstitutionMutation(
        key: key,
        id: normalizedId,
        queue: queue,
        operation: () => _performSetSaved(
          SavedItemType.institution,
          normalizedId,
          isSaved,
          rollbackOnFailure: true,
          timestamp: timestamp,
          title: title,
          subtitle: subtitle,
          imageUrl: imageUrl,
          authorId: authorId,
          authorName: authorName,
          metadata: metadata,
        ),
        changed: wasSaved != isSaved,
      ),
    );
    return result.future;
  }

  Future<void> _completeInstitutionMutation({
    required String key,
    required String id,
    required _InstitutionMutationQueue queue,
    required Future<void> Function() operation,
    required bool changed,
  }) async {
    try {
      await operation();
      if (!queue.activeResult.isCompleted) {
        queue.activeResult.complete(changed);
      }
    } catch (error, stackTrace) {
      if (!queue.activeResult.isCompleted) {
        queue.activeResult.completeError(error, stackTrace);
      }
    }

    while (queue.queued != null) {
      final queued = queue.queued!;
      queue.queued = null;
      if (!_isCurrentIdentity(queue.identityGeneration) ||
          isInstitutionSaved(id) == queued.desired) {
        if (!queued.result.isCompleted) queued.result.complete(false);
        continue;
      }

      queue.activeDesired = queued.desired;
      queue.activeResult = queued.result;
      try {
        await queued.run();
        if (!queued.result.isCompleted) queued.result.complete(true);
      } catch (error, stackTrace) {
        if (!queued.result.isCompleted) {
          queued.result.completeError(error, stackTrace);
        }
      }
    }

    if (identical(_itemMutations[key], queue)) {
      _itemMutations.remove(key);
    }
  }

  Future<void> _performSetSaved(
    SavedItemType type,
    String normalizedId,
    bool isSaved, {
    required bool rollbackOnFailure,
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) =>
      _trackItemMutation(
        '${type.storageKey}:$normalizedId',
        () => _performSetSavedOperation(
          type,
          normalizedId,
          isSaved,
          rollbackOnFailure: rollbackOnFailure,
          timestamp: timestamp,
          title: title,
          subtitle: subtitle,
          imageUrl: imageUrl,
          authorId: authorId,
          authorName: authorName,
          metadata: metadata,
        ),
      );

  Future<void> _performSetSavedOperation(
    SavedItemType type,
    String normalizedId,
    bool isSaved, {
    required bool rollbackOnFailure,
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    final generation = _identityGeneration;
    _throwIfIdentityChanged(generation);

    if (isSaved) {
      final previous = _itemsByType[type]![normalizedId];
      try {
        await saveItem(
          SavedItemRecord(
            type: type,
            id: normalizedId,
            savedAt: timestamp ?? DateTime.now(),
            title: title,
            subtitle: subtitle,
            imageUrl: imageUrl,
            authorId: authorId,
            authorName: authorName,
            metadata: metadata,
          ),
        );
        if (type == SavedItemType.institution &&
            previous == null &&
            _isCurrentIdentity(generation)) {
          _queueInstitutionSaveLog(
            institutionId: normalizedId,
            institutionName:
                (title ?? '').trim().isEmpty ? normalizedId : title!.trim(),
            place: subtitle,
            scope: AccountCacheScope.capture(),
          );
        }
      } catch (_) {
        if (rollbackOnFailure && _isCurrentIdentity(generation)) {
          final bucket = _itemsByType[type]!;
          if (previous == null) {
            bucket.remove(normalizedId);
          } else {
            bucket[normalizedId] = previous;
          }
          notifyListeners();
          try {
            await _persistCurrentItems(generation);
          } catch (_) {
            // Preserve the original mutation error after restoring memory.
          }
        }
        rethrow;
      }
      return;
    }

    await _identityCleanup;
    _throwIfIdentityChanged(generation);
    final hasBackendSession = await _repository.hasBackendSession();
    _throwIfIdentityChanged(generation);
    if (!hasBackendSession) {
      throw const SavedItemsAuthenticationRequired();
    }

    final bucket = _itemsByType[type]!;
    final itemKey = '${type.storageKey}:$normalizedId';
    _markChanged(itemKey);
    final mutationSequence = _itemMutationSequences[itemKey];
    final removed = bucket.remove(normalizedId);
    notifyListeners();
    try {
      await _persistCurrentItems(generation);
      _throwIfIdentityChanged(generation);
      await _serializePersistence<void>(() async {
        if (_isCurrentIdentity(generation)) {
          await _repository.unsave(type, normalizedId);
        }
      });
      _throwIfIdentityChanged(generation);
      if (_itemMutationSequences[itemKey] != mutationSequence) return;
      _markChanged(itemKey);
      if (type == SavedItemType.communityPost) {
        onCommunityPostSaved?.call(normalizedId, false);
      }
      _throwIfIdentityChanged(generation);
      if (removed == null) notifyListeners();
    } catch (_) {
      if (rollbackOnFailure &&
          _isCurrentIdentity(generation) &&
          _itemMutationSequences[itemKey] == mutationSequence &&
          removed != null) {
        bucket[normalizedId] = removed;
        notifyListeners();
        try {
          await _persistCurrentItems(generation);
        } catch (_) {
          // Preserve the original mutation error after restoring memory.
        }
      }
      rethrow;
    }
  }

  Future<void> _logInstitutionSave({
    required String institutionId,
    required String institutionName,
    String? place,
    required AccountCacheScope scope,
  }) async {
    if (!scope.isCurrent) return;
    try {
      final testLogger = _institutionSaveLoggerForTesting;
      if (testLogger != null) {
        await testLogger(scope);
        return;
      }
      await UserActionLogger.logInstitutionSave(
        institutionId: institutionId,
        institutionName: institutionName,
        place: place,
        scope: scope,
      );
    } catch (error, stackTrace) {
      debugPrint(
          'SavedItemsProvider failed to log institution save: $error\n$stackTrace');
    }
  }

  void _queueInstitutionSaveLog({
    required String institutionId,
    required String institutionName,
    String? place,
    required AccountCacheScope scope,
  }) {
    if (!scope.isCurrent) return;
    final generation = _institutionSaveLogGeneration;
    _institutionSaveLogTail = _institutionSaveLogTail.then(
      (_) async {
        if (generation != _institutionSaveLogGeneration || !scope.isCurrent) {
          return;
        }
        await _logInstitutionSave(
          institutionId: institutionId,
          institutionName: institutionName,
          place: place,
          scope: scope,
        );
      },
    );
    unawaited(_institutionSaveLogTail);
  }

  Future<void> toggleArtworkSaved(String artworkId) async {
    await setArtworkSaved(artworkId, !isArtworkSaved(artworkId));
  }

  Future<void> setArtworkSaved(
    String artworkId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    return _setSaved(
      SavedItemType.artwork,
      artworkId,
      isSaved,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  Future<void> toggleEventSaved(String eventId) async {
    await setEventSaved(eventId, !isEventSaved(eventId));
  }

  Future<void> setEventSaved(
    String eventId,
    bool isSaved, {
    DateTime? timestamp,
  }) {
    return _setSaved(
      SavedItemType.event,
      eventId,
      isSaved,
      timestamp: timestamp,
    );
  }

  Future<void> toggleCollectionSaved(String collectionId) async {
    await setCollectionSaved(collectionId, !isCollectionSaved(collectionId));
  }

  Future<void> setCollectionSaved(
    String collectionId,
    bool isSaved, {
    DateTime? timestamp,
  }) {
    return _setSaved(
      SavedItemType.collection,
      collectionId,
      isSaved,
      timestamp: timestamp,
    );
  }

  Future<void> toggleExhibitionSaved(String exhibitionId) async {
    await setExhibitionSaved(exhibitionId, !isExhibitionSaved(exhibitionId));
  }

  Future<void> setExhibitionSaved(
    String exhibitionId,
    bool isSaved, {
    DateTime? timestamp,
  }) {
    return _setSaved(
      SavedItemType.exhibition,
      exhibitionId,
      isSaved,
      timestamp: timestamp,
    );
  }

  Future<void> togglePostSaved(String postId) async {
    await setPostSaved(postId, !isPostSaved(postId));
  }

  Future<void> setPostSaved(
    String postId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    return _setSaved(
      SavedItemType.communityPost,
      postId,
      isSaved,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  Future<void> toggleArtistSaved(String artistId) async {
    await setArtistSaved(artistId, !isArtistSaved(artistId));
  }

  Future<void> setArtistSaved(
    String artistId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    return _setSaved(
      SavedItemType.artist,
      artistId,
      isSaved,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  Future<void> toggleInstitutionSaved(
    String institutionId, {
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    final normalizedId = institutionId.trim();
    final pending =
        _itemMutations['${SavedItemType.institution.storageKey}:$normalizedId'];
    final currentPending =
        pending != null && pending.identityGeneration == _identityGeneration
            ? pending
            : null;
    final latestDesired = currentPending?.queued?.desired ??
        currentPending?.activeDesired ??
        isInstitutionSaved(normalizedId);
    await setInstitutionSaved(
      normalizedId,
      !latestDesired,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  Future<void> setInstitutionSaved(
    String institutionId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    return _setSaved(
      SavedItemType.institution,
      institutionId,
      isSaved,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  Future<void> toggleGroupSaved(String groupId) async {
    await setGroupSaved(groupId, !isGroupSaved(groupId));
  }

  Future<void> setGroupSaved(
    String groupId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    return _setSaved(
      SavedItemType.group,
      groupId,
      isSaved,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  Future<void> toggleMarkerSaved(String markerId) async {
    await setMarkerSaved(markerId, !isMarkerSaved(markerId));
  }

  Future<void> setMarkerSaved(
    String markerId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    return _setSaved(
      SavedItemType.marker,
      markerId,
      isSaved,
      timestamp: timestamp,
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      authorId: authorId,
      authorName: authorName,
      metadata: metadata,
    );
  }

  bool isArtworkSaved(String artworkId) =>
      _itemsByType[SavedItemType.artwork]!.containsKey(artworkId.trim());
  bool isEventSaved(String eventId) =>
      _itemsByType[SavedItemType.event]!.containsKey(eventId.trim());
  bool isCollectionSaved(String collectionId) =>
      _itemsByType[SavedItemType.collection]!.containsKey(collectionId.trim());
  bool isExhibitionSaved(String exhibitionId) =>
      _itemsByType[SavedItemType.exhibition]!.containsKey(exhibitionId.trim());
  bool isPostSaved(String postId) =>
      _itemsByType[SavedItemType.communityPost]!.containsKey(postId.trim());
  bool isArtistSaved(String artistId) =>
      _itemsByType[SavedItemType.artist]!.containsKey(artistId.trim());
  bool isInstitutionSaved(String institutionId) =>
      _itemsByType[SavedItemType.institution]!.containsKey(
        institutionId.trim(),
      );
  bool isGroupSaved(String groupId) =>
      _itemsByType[SavedItemType.group]!.containsKey(groupId.trim());
  bool isMarkerSaved(String markerId) =>
      _itemsByType[SavedItemType.marker]!.containsKey(markerId.trim());

  DateTime? getSavedTimestamp(String itemId, {SavedItemType? type}) {
    final normalizedId = itemId.trim();
    if (normalizedId.isEmpty) return null;
    if (type != null) return _itemsByType[type]![normalizedId]?.savedAt;
    DateTime? latest;
    for (final items in _itemsByType.values) {
      final savedAt = items[normalizedId]?.savedAt;
      if (savedAt == null) continue;
      if (latest == null || savedAt.isAfter(latest)) latest = savedAt;
    }
    return latest;
  }

  DateTime? getArtworkSavedAt(String artworkId) =>
      getSavedTimestamp(artworkId, type: SavedItemType.artwork);
  DateTime? getEventSavedAt(String eventId) =>
      getSavedTimestamp(eventId, type: SavedItemType.event);
  DateTime? getCollectionSavedAt(String collectionId) =>
      getSavedTimestamp(collectionId, type: SavedItemType.collection);
  DateTime? getExhibitionSavedAt(String exhibitionId) =>
      getSavedTimestamp(exhibitionId, type: SavedItemType.exhibition);
  DateTime? getPostSavedAt(String postId) =>
      getSavedTimestamp(postId, type: SavedItemType.communityPost);
  DateTime? getArtistSavedAt(String artistId) =>
      getSavedTimestamp(artistId, type: SavedItemType.artist);
  DateTime? getInstitutionSavedAt(String institutionId) =>
      getSavedTimestamp(institutionId, type: SavedItemType.institution);
  DateTime? getGroupSavedAt(String groupId) =>
      getSavedTimestamp(groupId, type: SavedItemType.group);
  DateTime? getMarkerSavedAt(String markerId) =>
      getSavedTimestamp(markerId, type: SavedItemType.marker);

  Future<void> removeArtwork(String artworkId) =>
      setArtworkSaved(artworkId, false);
  Future<void> removeEvent(String eventId) => setEventSaved(eventId, false);
  Future<void> removeCollection(String collectionId) =>
      setCollectionSaved(collectionId, false);
  Future<void> removeExhibition(String exhibitionId) =>
      setExhibitionSaved(exhibitionId, false);
  Future<void> removePost(String postId) => setPostSaved(postId, false);
  Future<void> removeArtist(String artistId) => setArtistSaved(artistId, false);
  Future<void> removeInstitution(String institutionId) =>
      setInstitutionSaved(institutionId, false);
  Future<void> removeGroup(String groupId) => setGroupSaved(groupId, false);
  Future<void> removeMarker(String markerId) => setMarkerSaved(markerId, false);
  Future<void> removeItem(SavedItemType type, String id) =>
      _setSaved(type, id, false);

  Future<bool> removeInstitutionItemWithResult(String institutionId) {
    final normalizedId = institutionId.trim();
    if (normalizedId.isEmpty) return Future<bool>.value(false);
    return _requestInstitutionSaved(normalizedId, false);
  }

  Future<void> clearAllArtworks() => _clearType(SavedItemType.artwork);
  Future<void> clearAllEvents() => _clearType(SavedItemType.event);
  Future<void> clearAllCollections() => _clearType(SavedItemType.collection);
  Future<void> clearAllExhibitions() => _clearType(SavedItemType.exhibition);
  Future<void> clearAllPosts() => _clearType(SavedItemType.communityPost);

  Future<void> clearAll() async {
    if (_disposed) throw const SavedItemsOperationCancelled();
    final generation = _identityGeneration;
    final mutationBoundary = _itemMutationSequence;
    await _identityCleanup;
    _throwIfIdentityChanged(generation);
    try {
      await _removeAll(
        _sortedRecords(),
        generation,
        preserveSavesAfter: mutationBoundary,
      );
      // A guest has no list on the server.
      if (!await _repository.hasBackendSession()) return;
      for (final type in SavedItemType.values) {
        final tried = <String>{};
        final visitedCursors = <String>{};
        String? cursor;
        while (true) {
          final page = await _repository.loadBackendItems(
            type: type,
            limit: 100,
            cursor: cursor,
          );
          _throwIfIdentityChanged(generation);
          final fresh = page.items.where((record) {
            if (_isSavedAfterBoundary(record, mutationBoundary)) return false;
            return tried.add(record.id);
          }).toList(growable: false);
          if (fresh.isNotEmpty) {
            await _removeAll(
              fresh,
              generation,
              preserveSavesAfter: mutationBoundary,
            );
          }
          final nextCursor = _usableCursor(page.nextCursor);
          if (nextCursor == null) {
            final onlyLaterSaves = page.items.isNotEmpty &&
                page.items.every(
                  (record) => _isSavedAfterBoundary(record, mutationBoundary),
                );
            if (fresh.isEmpty && page.items.isNotEmpty && !onlyLaterSaves) {
              throw StateError('Saved items clear made no paging progress');
            }
            break;
          }
          if (nextCursor == cursor || !visitedCursors.add(nextCursor)) {
            throw StateError('Saved items clear cursor did not advance');
          }
          cursor = nextCursor;
        }
      }
    } finally {
      // What was removed stays removed when a later page cannot be read.
      await _persistCurrentItems(generation);
      if (_isCurrentIdentity(generation)) notifyListeners();
    }
    _throwIfIdentityChanged(generation);
  }

  bool _isSavedAfterBoundary(SavedItemRecord record, int mutationBoundary) {
    final key = _itemKey(record);
    return (_itemMutationSequences[key] ?? 0) > mutationBoundary &&
        _itemsByType[record.type]!.containsKey(record.id);
  }

  Future<void> _removeAll(
    List<SavedItemRecord> records,
    int generation, {
    int? preserveSavesAfter,
  }) async {
    for (final record in records) {
      _throwIfIdentityChanged(generation);
      if (preserveSavesAfter != null &&
          _isSavedAfterBoundary(record, preserveSavesAfter)) {
        continue;
      }
      final itemKey = _itemKey(record);
      await _trackItemMutation(itemKey, () async {
        _itemsByType[record.type]!.remove(record.id);
        _markChanged(itemKey);
        final mutationSequence = _itemMutationSequences[itemKey];
        await _serializePersistence<void>(() async {
          if (_isCurrentIdentity(generation)) {
            await _repository.unsave(record.type, record.id);
          }
        });
        _throwIfIdentityChanged(generation);
        if (_itemMutationSequences[itemKey] == mutationSequence) {
          _markChanged(itemKey);
          if (record.type == SavedItemType.communityPost) {
            onCommunityPostSaved?.call(record.id, false);
          }
        }
      });
    }
  }

  Future<void> resetForLogout() async {
    // Unguarded: a sign-out always clears, even before the key has changed.
    _resetForIdentityChange();
    await _identityCleanup;
  }

  Future<void> _clearType(SavedItemType type) async {
    if (_disposed) throw const SavedItemsOperationCancelled();
    final generation = _identityGeneration;
    await _identityCleanup;
    _throwIfIdentityChanged(generation);
    final records = _sortedItemsForType(type);
    final mutationSequences = <String, int>{};
    for (final record in records) {
      final itemKey = _itemKey(record);
      _markChanged(itemKey);
      mutationSequences[itemKey] = _itemMutationSequences[itemKey]!;
      _beginItemMutation(itemKey);
    }
    try {
      _itemsByType[type]!.clear();
      notifyListeners();
      for (final record in records) {
        _throwIfIdentityChanged(generation);
        await _serializePersistence<void>(() async {
          if (_isCurrentIdentity(generation)) {
            await _repository.unsave(type, record.id);
          }
        });
        final itemKey = _itemKey(record);
        if (_isCurrentIdentity(generation) &&
            _itemMutationSequences[itemKey] == mutationSequences[itemKey]) {
          _markChanged(itemKey);
          if (type == SavedItemType.communityPost) {
            onCommunityPostSaved?.call(record.id, false);
          }
        }
      }
      _throwIfIdentityChanged(generation);
      await _persistCurrentItems(generation);
      _throwIfIdentityChanged(generation);
      _throwIfIdentityChanged(generation);
    } finally {
      for (final record in records) {
        _endItemMutation(_itemKey(record));
      }
    }
  }

  List<String> getSortedSavedIds({String? type}) {
    final resolvedType = SavedItemTypeX.fromStorageKey(type);
    if (resolvedType != null) {
      return _sortedItemsForType(
        resolvedType,
      ).map((item) => item.id).toList(growable: false);
    }
    return _sortedRecords().map((record) => record.id).toList(growable: false);
  }

  List<SavedItemRecord> getSavedItems({SavedItemType? type}) {
    if (type != null) return _sortedItemsForType(type);
    return _sortedRecords();
  }

  Future<void> reloadFromDisk() => refreshFromBackend();

  Future<void> reconcileVisibleItems(Iterable<SavedItemRecord> items) async {
    if (_disposed) return;
    final generation = _identityGeneration;
    final mutationSequence = _itemMutationSequence;
    final visibleItems = items
        .where((item) => item.id.trim().isNotEmpty)
        .toList(growable: false);
    if (visibleItems.isEmpty) return;
    // Saved state is per account: a signed-out visitor (e.g. on a public post) has none, and the
    // endpoint would only answer 401.
    if (!await _repository.hasBackendSession() ||
        !_isCurrentIdentity(generation)) {
      return;
    }

    final pendingSaves = await _repository.loadPendingSaves();
    if (!_isCurrentIdentity(generation)) return;
    final pendingDeleteKeys = await _repository.loadPendingDeleteKeys();
    if (!_isCurrentIdentity(generation)) return;
    final pendingKeys = <String>{
      ...pendingSaves.map(_itemKey),
      ...pendingDeleteKeys,
    };
    final statusMap = await _repository.getSavedBatchStatus(visibleItems);
    if (statusMap.isEmpty || !_isCurrentIdentity(generation)) return;

    var changed = false;
    for (final item in visibleItems) {
      final key = '${item.type.storageKey}:${item.id}';
      if (pendingKeys.contains(key) ||
          (_itemMutationSequences[key] ?? 0) > mutationSequence ||
          _isItemMutationInFlight(key)) {
        continue;
      }
      final isSaved = statusMap[key];
      if (isSaved == null) continue;
      final bucket = _itemsByType[item.type]!;
      final existing = bucket[item.id];
      if (isSaved) {
        if (existing == null) {
          bucket[item.id] = item;
          changed = true;
        }
      } else {
        changed = bucket.remove(item.id) != null || changed;
      }
    }

    if (!changed) return;
    notifyListeners();
    await _persistCurrentItems(generation);
    if (!_isCurrentIdentity(generation)) return;
  }

  void _replaceAll(List<SavedItemRecord> records) {
    for (final type in SavedItemType.values) {
      _pageSessions[type]!.start();
      _loadMoreRequests.remove(type);
      _itemsByType[type]!.clear();
      _typePageLoaded[type] = false;
      _pageProgressByType[type] = const PageProgress();
      _nextCursorByType[type] = null;
    }
    _upsertAll(records);
  }

  void _upsertAll(Iterable<SavedItemRecord> records) {
    for (final record in records) {
      _upsert(record);
    }
  }

  int _countNewServerItems(
    SavedItemType type,
    Iterable<SavedItemRecord> items, {
    Set<String> existingIds = const <String>{},
    required Set<String> pendingDeleteKeys,
  }) {
    final seenIds = Set<String>.from(existingIds);
    var count = 0;
    for (final item in items) {
      if (item.type != type ||
          item.id.trim().isEmpty ||
          pendingDeleteKeys.contains(_itemKey(item))) {
        continue;
      }
      if (seenIds.add(item.id)) count++;
    }
    return count;
  }

  String? _usableCursor(String? cursor) {
    final normalized = cursor?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  void _replaceTypeWithBackendPage({
    required SavedItemType type,
    required List<SavedItemRecord> serverItems,
    required List<SavedItemRecord> pendingSaves,
    required Set<String> pendingDeleteKeys,
  }) {
    final bucket = _itemsByType[type]!;
    bucket.clear();
    for (final item in serverItems) {
      if (pendingDeleteKeys.contains(_itemKey(item))) continue;
      _upsert(item);
    }
    for (final item in pendingSaves.where((item) => item.type == type)) {
      _upsert(item);
    }
  }

  void _upsert(SavedItemRecord record) {
    if (record.id.trim().isEmpty) return;
    _itemsByType[record.type]![record.id] = record;
  }

  String _itemKey(SavedItemRecord item) => '${item.type.storageKey}:${item.id}';

  int _countForType(SavedItemType type) => _itemsByType[type]!.length;
  Set<String> _idsForType(SavedItemType type) =>
      _itemsByType[type]!.keys.toSet();

  List<SavedItemRecord> _sortedItemsForType(SavedItemType type) {
    final records = _itemsByType[type]!.values.toList(growable: false);
    records.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return records;
  }

  List<SavedItemRecord> _sortedRecords() {
    final records = <SavedItemRecord>[
      for (final type in SavedItemType.values) ..._sortedItemsForType(type),
    ];
    records.sort((a, b) {
      final timeCompare = b.savedAt.compareTo(a.savedAt);
      if (timeCompare != 0) return timeCompare;
      return a.type.index.compareTo(b.type.index);
    });
    return records;
  }
}

class _InstitutionMutationQueue {
  _InstitutionMutationQueue({
    required this.identityGeneration,
    required this.activeDesired,
    required this.activeResult,
  });

  final int identityGeneration;
  bool activeDesired;
  Completer<bool> activeResult;
  _QueuedInstitutionMutation? queued;
}

class _QueuedInstitutionMutation {
  _QueuedInstitutionMutation({
    required this.desired,
    required this.result,
    required this.run,
  });

  final bool desired;
  final Completer<bool> result;
  final Future<void> Function() run;
}
