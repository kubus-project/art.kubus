import 'package:flutter/foundation.dart';

import '../models/collection_record.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/profile_package_mutation_tracker.dart';
import '../services/public_entity_load_outcome.dart';
import '../utils/wallet_utils.dart';

class CollectionsProvider extends ChangeNotifier {
  final BackendApiService _api;

  CollectionsProvider({BackendApiService? api})
      : _api = api ?? BackendApiService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  // Bumped on every identity change, so a list load that started under an
  // earlier account is discarded when it lands.
  int _accountEpoch = 0;

  /// Rises each time the held records are dropped for another account.
  int get accountEpoch => _accountEpoch;

  void _handleAccountIdentityChanged() => clearAccountScopedState();

  /// Drops the collections held for the account that just signed out. Without
  /// a wallet, [loadCollections] returns the signed-in account's own
  /// collections, so the lists are cleared and the next load starts from
  /// nothing.
  void clearAccountScopedState() {
    _accountEpoch += 1;
    _collections.clear();
    _byId.clear();
    _publicBootstrapSeededIds.clear();
    _loadingIds.clear();
    _errorsById.clear();
    _goneIds.clear();
    _listInitialized = false;
    _listLoading = false;
    _listError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  final List<CollectionRecord> _collections = <CollectionRecord>[];
  bool _listLoading = false;
  bool _listInitialized = false;
  String? _listError;

  final Map<String, CollectionRecord> _byId = <String, CollectionRecord>{};
  final Set<String> _publicBootstrapSeededIds = <String>{};
  final Set<String> _loadingIds = <String>{};
  // The error object, not its text: the text of a 404 can be the API's body,
  // which no longer says "404", so the status is read from the object.
  final Map<String, Object> _errorsById = <String, Object>{};
  // Ids whose read was answered "gone" or "not for you". Only reads set this:
  // a refused change says nothing about the collection itself.
  final Set<String> _goneIds = <String>{};

  List<CollectionRecord> get collections => List.unmodifiable(_collections);
  bool get listLoading => _listLoading;
  bool get listInitialized => _listInitialized;
  String? get listError => _listError;

  CollectionRecord? getCollectionById(String id) => _byId[id.trim()];

  /// Seeds the regular collection cache from public SSR data. The next detail
  /// request revalidates this seed while the current screen can paint it.
  void seedPublicPresentation(Map<String, dynamic> presentation) {
    final media = presentation['primaryMedia'];
    final mediaMap = media is Map
        ? Map<String, dynamic>.from(media)
        : const <String, dynamic>{};
    final count = presentation['itemCount'];
    final record = CollectionRecord.fromMap(<String, dynamic>{
      'id': presentation['id']?.toString() ?? '',
      'name': presentation['title']?.toString() ?? '',
      'description': presentation['description']?.toString() ?? '',
      'thumbnailUrl': mediaMap['url'],
      'artwork_count': count is num ? count.toInt() : 0,
      'is_public': true,
      'artworks': const <dynamic>[],
    });
    if (record.id.trim().isEmpty || record.name.trim().isEmpty) return;
    _upsertCollection(record);
    _publicBootstrapSeededIds.add(record.id.trim());
    notifyListeners();
  }

  CollectionRecord? findLikelyCollectionByNameAndWallet({
    required String name,
    String? walletAddress,
    DateTime? createdAfter,
  }) {
    return _findLikelyCreatedCollection(
      name: name,
      walletAddress: walletAddress,
      createdAfter: createdAfter,
    );
  }

  bool isLoading(String id) => _loadingIds.contains(id.trim());

  String? errorFor(String id) => _errorsById[id.trim()]?.toString();

  /// Whether the last read of [id] was answered 403, 404 or 410: the collection
  /// is gone or no longer visible. Other failures are not this answer.
  bool isNotFound(String id) => _goneIds.contains(id.trim());

  Future<void> loadCollections({
    bool refresh = false,
    String? walletAddress,
    int page = 1,
    int limit = 50,
  }) async {
    if (_listLoading) return;
    if (_listInitialized && !refresh) return;
    final epoch = _accountEpoch;
    _listLoading = true;
    _listError = null;
    notifyListeners();

    try {
      final raw = await _api.getCollections(
        walletAddress: walletAddress,
        page: page,
        limit: limit,
      );
      // The response belongs to an account that has since signed out.
      if (epoch != _accountEpoch) return;
      final records = raw.map(CollectionRecord.fromMap).toList(growable: false);
      _collections
        ..clear()
        ..addAll(records);
      for (final record in records) {
        _byId[record.id] = record;
      }
      _listInitialized = true;
    } catch (e) {
      if (epoch == _accountEpoch) _listError = e.toString();
    } finally {
      // A stale load must not clear the flag a newer load has set.
      if (epoch == _accountEpoch) {
        _listLoading = false;
        notifyListeners();
      }
    }
  }

  Future<CollectionRecord?> fetchCollection(
    String id, {
    bool force = false,
  }) async {
    final collectionId = id.trim();
    if (collectionId.isEmpty) return null;
    if (!force &&
        _byId.containsKey(collectionId) &&
        !_publicBootstrapSeededIds.remove(collectionId)) {
      return _byId[collectionId];
    }

    final epoch = _accountEpoch;
    _setLoading(collectionId, true);
    _errorsById.remove(collectionId);
    _goneIds.remove(collectionId);

    try {
      final record = await _loadCollection(collectionId);
      if (record == null) return null;
      _publicBootstrapSeededIds.remove(collectionId);
      notifyListeners();
      return record;
    } catch (e) {
      // A failure of the previous account's read says nothing to this one.
      if (epoch != _accountEpoch) return null;
      _errorsById[collectionId] = e;
      if (isEntityNotFoundError(e) || isEntityForbiddenError(e)) {
        _goneIds.add(collectionId);
      }
      notifyListeners();
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setLoading(collectionId, false);
    }
  }

  Future<CollectionRecord?> updateCollection({
    required String id,
    String? name,
    String? description,
    bool? isPublic,
    String? thumbnailUrl,
  }) async {
    final collectionId = id.trim();
    if (collectionId.isEmpty) return null;

    final epoch = _accountEpoch;
    final previous = _byId[collectionId];
    _setLoading(collectionId, true);
    _errorsById.remove(collectionId);
    try {
      final response = await _api.updateCollection(
        collectionId: collectionId,
        name: name,
        description: description,
        isPublic: isPublic,
        thumbnailUrl: thumbnailUrl,
      );
      if (epoch != _accountEpoch) return null;
      final record = _mergeCollectionResponse(
        collectionId: collectionId,
        response: response,
        previous: previous,
        name: name,
        description: description,
        isPublic: isPublic,
        thumbnailUrl: thumbnailUrl,
      );
      _upsertCollection(record);
      if (record.walletAddress.trim().isNotEmpty) {
        ProfilePackageMutationTracker.collectionChanged(record);
      }
      notifyListeners();
      return record;
    } catch (e) {
      if (epoch != _accountEpoch) return null;
      _errorsById[collectionId] = e;
      notifyListeners();
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setLoading(collectionId, false);
    }
  }

  Future<String?> uploadCollectionThumbnail({
    required Uint8List bytes,
    required String fileName,
  }) async {
    // CollectionsProvider is per-collection loading, but uploads are a single request.
    // We don't have a collectionId yet (creator flow) so we do not mark an id as loading.
    try {
      final result = await _api.uploadFile(
        fileBytes: bytes,
        fileName: fileName,
        fileType: 'collection_cover',
        metadata: const <String, String>{'folder': 'collections/covers'},
      );
      return _extractUploadedUrl(result);
    } catch (e) {
      rethrow;
    }
  }

  /// Extract uploaded URL from common backend response shapes.
  /// Supports: uploadedUrl, url, fileUrl, mediaUrl at various nesting levels.
  String? _extractUploadedUrl(Map<String, dynamic> response) {
    if (response.isEmpty) return null;

    // Direct keys first
    for (final key in const <String>[
      'uploadedUrl',
      'url',
      'fileUrl',
      'mediaUrl',
    ]) {
      final value = response[key]?.toString().trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }

    // Nested under 'data'
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      for (final key in const <String>[
        'uploadedUrl',
        'url',
        'fileUrl',
        'mediaUrl',
      ]) {
        final value = data[key]?.toString().trim();
        if (value != null && value.isNotEmpty) {
          return value;
        }
      }
    }

    // Nested under 'result'
    final result = response['result'];
    if (result is Map<String, dynamic>) {
      for (final key in const <String>[
        'uploadedUrl',
        'url',
        'fileUrl',
        'mediaUrl',
      ]) {
        final value = result[key]?.toString().trim();
        if (value != null && value.isNotEmpty) {
          return value;
        }
      }
    }

    return null;
  }

  /// Create a collection with false-failure fallback handling.
  ///
  /// If backend returns success but no ID is in the response, this method
  /// will refresh the collection list and attempt to match the new collection
  /// by name and wallet address + recent timestamp.
  Future<
      ({
        bool success,
        String? collectionId,
        CollectionRecord? record,
        bool refreshRequired,
      })> createCollection({
    required String name,
    String? description,
    bool isPublic = true,
    String? thumbnailUrl,
    String? walletAddress,
  }) async {
    final epoch = _accountEpoch;
    ({
      bool success,
      String? collectionId,
      CollectionRecord? record,
      bool refreshRequired,
    }) cancelled() => (
          success: false,
          collectionId: null,
          record: null,
          refreshRequired: false,
        );
    final collectionName = name.trim();
    if (collectionName.isEmpty) {
      return (
        success: false,
        collectionId: null,
        record: null,
        refreshRequired: false,
      );
    }

    try {
      // Call backend API to create collection
      final requestStartedAt = DateTime.now().toUtc();
      final response = await _api.createCollection(
        name: collectionName,
        description: description,
        isPublic: isPublic,
        thumbnailUrl: thumbnailUrl,
      );
      if (epoch != _accountEpoch) return cancelled();

      // Try to extract ID directly from response
      String? extractedId = _extractCollectionIdFromResponse(response);

      // If we got an ID, try to fetch the full record
      if (extractedId != null && extractedId.isNotEmpty) {
        try {
          final record = await _loadCollection(extractedId);
          if (epoch != _accountEpoch) return cancelled();
          if (record == null) {
            return (
              success: false,
              collectionId: null,
              record: null,
              refreshRequired: false,
            );
          }
          _upsertCollection(record);
          if (record.walletAddress.trim().isNotEmpty) {
            ProfilePackageMutationTracker.collectionChanged(
              record,
              kind: ProfilePackageMutationKind.collectionCreated,
            );
          }
          notifyListeners();
          return (
            success: true,
            collectionId: extractedId,
            record: record,
            refreshRequired: false,
          );
        } catch (_) {
          if (epoch != _accountEpoch) return cancelled();
          // Backend returned ID but fetching failed, return what we have
          return (
            success: true,
            collectionId: extractedId,
            record: null,
            refreshRequired: true,
          );
        }
      }

      // No ID in response - refresh collections and try to match by name
      try {
        await loadCollections(refresh: true, walletAddress: walletAddress);
        if (epoch != _accountEpoch) return cancelled();

        final matching = _findLikelyCreatedCollection(
          name: collectionName,
          walletAddress: walletAddress,
          createdAfter: requestStartedAt.subtract(const Duration(seconds: 5)),
        );
        if (matching == null) {
          return (
            success: true,
            collectionId: null,
            record: null,
            refreshRequired: true,
          );
        }

        _upsertCollection(matching);
        if (matching.walletAddress.trim().isNotEmpty) {
          ProfilePackageMutationTracker.collectionChanged(matching);
        }
        notifyListeners();
        return (
          success: true,
          collectionId: matching.id,
          record: matching,
          refreshRequired: true,
        );
      } catch (_) {
        if (epoch != _accountEpoch) return cancelled();
        // Refresh attempt failed or no match found
        // But backend likely succeeded (HTTP 200/201), so return partial success
        return (
          success: true,
          collectionId: null,
          record: null,
          refreshRequired: true,
        );
      }
    } catch (e) {
      if (epoch != _accountEpoch) return cancelled();
      _listError = e.toString();
      notifyListeners();
      return (
        success: false,
        collectionId: null,
        record: null,
        refreshRequired: false,
      );
    }
  }

  CollectionRecord? _findLikelyCreatedCollection({
    required String name,
    String? walletAddress,
    DateTime? createdAfter,
  }) {
    final normalizedName = _normalizeCollectionName(name);
    if (normalizedName.isEmpty) return null;
    final normalizedWallet = WalletUtils.canonical(walletAddress ?? '');

    final candidates = _collections.where((collection) {
      if (_normalizeCollectionName(collection.name) != normalizedName) {
        return false;
      }
      if (normalizedWallet.isEmpty) return true;
      return WalletUtils.equals(collection.walletAddress, normalizedWallet);
    }).toList(growable: false);
    if (candidates.isEmpty) return null;

    DateTime? realTimestamp(CollectionRecord collection) {
      final updated = collection.updatedAt;
      final created = collection.createdAt;
      if (updated == null) return created;
      if (created == null) return updated;
      return updated.isAfter(created) ? updated : created;
    }

    final threshold = createdAfter?.toUtc();
    final timestamped = candidates
        .map(
      (collection) => (
        collection: collection,
        timestamp: realTimestamp(collection),
      ),
    )
        .where((entry) {
      final timestamp = entry.timestamp;
      if (timestamp == null) return false;
      return threshold == null || !timestamp.toUtc().isBefore(threshold);
    }).toList(growable: false)
      ..sort((a, b) => b.timestamp!.compareTo(a.timestamp!));

    if (timestamped.isNotEmpty) return timestamped.first.collection;

    final everyCandidateHasNoTimestamp = candidates.every(
      (collection) => realTimestamp(collection) == null,
    );
    if (normalizedWallet.isNotEmpty && everyCandidateHasNoTimestamp) {
      return candidates.first;
    }

    return null;
  }

  String _normalizeCollectionName(String value) {
    return value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }

  /// Extract collection ID from common backend response shapes.
  String? _extractCollectionIdFromResponse(dynamic payload) {
    if (payload is Map<String, dynamic>) {
      // Try direct keys first
      for (final key in const <String>['id', 'collectionId', 'collection_id']) {
        final raw = payload[key]?.toString();
        final value = raw?.trim();
        if (value != null && value.isNotEmpty) {
          return value;
        }
      }

      // Try nested under 'collection'
      final collection = payload['collection'];
      if (collection is Map<String, dynamic>) {
        final id = collection['id']?.toString().trim();
        if (id != null && id.isNotEmpty) {
          return id;
        }
      }

      // Try nested under 'data'
      final data = payload['data'];
      if (data is Map<String, dynamic>) {
        for (final key in const <String>[
          'id',
          'collectionId',
          'collection_id',
        ]) {
          final raw = data[key]?.toString();
          final value = raw?.trim();
          if (value != null && value.isNotEmpty) {
            return value;
          }
        }
        final nestedCollection = data['collection'];
        if (nestedCollection is Map<String, dynamic>) {
          final id = nestedCollection['id']?.toString().trim();
          if (id != null && id.isNotEmpty) {
            return id;
          }
        }
      }

      // Try nested under 'result'
      final result = payload['result'];
      if (result is Map<String, dynamic>) {
        for (final key in const <String>[
          'id',
          'collectionId',
          'collection_id',
        ]) {
          final raw = result[key]?.toString();
          final value = raw?.trim();
          if (value != null && value.isNotEmpty) {
            return value;
          }
        }
      }

      // Recursive fallback for deeply nested structures
      for (final nested in payload.values) {
        final nestedId = _extractCollectionIdFromResponse(nested);
        if (nestedId != null && nestedId.isNotEmpty) {
          return nestedId;
        }
      }
    } else if (payload is Map) {
      return _extractCollectionIdFromResponse(
        Map<String, dynamic>.from(payload),
      );
    } else if (payload is List) {
      for (final item in payload) {
        final nestedId = _extractCollectionIdFromResponse(item);
        if (nestedId != null && nestedId.isNotEmpty) {
          return nestedId;
        }
      }
    }

    return null;
  }

  Future<CollectionRecord?> addArtwork({
    required String collectionId,
    required String artworkId,
    String? notes,
  }) async {
    final id = collectionId.trim();
    if (id.isEmpty || artworkId.trim().isEmpty) return null;

    final epoch = _accountEpoch;
    _setLoading(id, true);
    _errorsById.remove(id);
    try {
      await _api.addArtworkToCollection(
        collectionId: id,
        artworkId: artworkId,
        notes: notes,
      );
      if (epoch != _accountEpoch) return null;
      final record = await _loadCollection(id);
      if (epoch != _accountEpoch || record == null) return null;
      notifyListeners();
      return record;
    } catch (e) {
      if (epoch != _accountEpoch) return null;
      _errorsById[id] = e;
      notifyListeners();
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setLoading(id, false);
    }
  }

  Future<CollectionRecord?> addArtworks({
    required String collectionId,
    required List<String> artworkIds,
  }) async {
    final id = collectionId.trim();
    final unique = artworkIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    if (id.isEmpty || unique.isEmpty) return null;

    final epoch = _accountEpoch;
    final previous = _byId[id];
    _setLoading(id, true);
    _errorsById.remove(id);
    try {
      for (final artworkId in unique) {
        if (epoch != _accountEpoch) return null;
        await _api.addArtworkToCollection(
          collectionId: id,
          artworkId: artworkId,
        );
        if (epoch != _accountEpoch) return null;
      }
      CollectionRecord? record;
      try {
        if (epoch != _accountEpoch) return null;
        final loaded = await _loadCollection(id);
        if (epoch != _accountEpoch || loaded == null) return null;
        record = loaded;
      } catch (_) {
        if (epoch != _accountEpoch) return null;
        record = _bumpArtworkCount(previous, unique.length);
      }
      if (epoch != _accountEpoch) return null;
      _upsertCollection(record);
      if (record.walletAddress.trim().isNotEmpty) {
        ProfilePackageMutationTracker.collectionChanged(
          record,
          kind: ProfilePackageMutationKind.collectionMembershipChanged,
        );
      }
      notifyListeners();
      return record;
    } catch (e) {
      if (epoch != _accountEpoch) return null;
      _errorsById[id] = e;
      notifyListeners();
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setLoading(id, false);
    }
  }

  Future<CollectionRecord?> removeArtwork({
    required String collectionId,
    required String artworkId,
  }) async {
    final id = collectionId.trim();
    if (id.isEmpty || artworkId.trim().isEmpty) return null;

    final epoch = _accountEpoch;
    final previous = _byId[id];
    _setLoading(id, true);
    _errorsById.remove(id);
    try {
      await _api.removeArtworkFromCollection(
        collectionId: id,
        artworkId: artworkId,
      );
      if (epoch != _accountEpoch) return null;
      CollectionRecord? record;
      try {
        if (epoch != _accountEpoch) return null;
        final loaded = await _loadCollection(id);
        if (epoch != _accountEpoch || loaded == null) return null;
        record = loaded;
      } catch (_) {
        if (epoch != _accountEpoch) return null;
        record = _removeArtworkLocally(previous, artworkId);
      }
      if (epoch != _accountEpoch) return null;
      _upsertCollection(record);
      if (record.walletAddress.trim().isNotEmpty) {
        ProfilePackageMutationTracker.collectionChanged(
          record,
          kind: ProfilePackageMutationKind.collectionMembershipChanged,
        );
      }
      notifyListeners();
      return record;
    } catch (e) {
      if (epoch != _accountEpoch) return null;
      _errorsById[id] = e;
      notifyListeners();
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setLoading(id, false);
    }
  }

  Future<void> deleteCollection(String collectionId) async {
    final id = collectionId.trim();
    if (id.isEmpty) return;

    final epoch = _accountEpoch;
    _setLoading(id, true);
    _errorsById.remove(id);
    try {
      await _api.deleteCollection(id);
      if (epoch != _accountEpoch) return;
      final previous = _byId[id];
      _collections.removeWhere((item) => item.id == id);
      _byId.remove(id);
      if (previous != null && previous.walletAddress.trim().isNotEmpty) {
        ProfilePackageMutationTracker.collectionChanged(
          previous,
          kind: ProfilePackageMutationKind.collectionDeleted,
        );
      }
      notifyListeners();
    } catch (e) {
      if (epoch != _accountEpoch) rethrow;
      _errorsById[id] = e;
      notifyListeners();
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setLoading(id, false);
    }
  }

  Future<CollectionRecord?> _loadCollection(String collectionId) async {
    final epoch = _accountEpoch;
    final data = await _api.getCollection(collectionId);
    // The answer was given to an account that has since signed out.
    if (epoch != _accountEpoch) return null;
    final record = CollectionRecord.fromMap(data);
    _upsertCollection(record);
    return record;
  }

  CollectionRecord _mergeCollectionResponse({
    required String collectionId,
    required Map<String, dynamic> response,
    required CollectionRecord? previous,
    String? name,
    String? description,
    bool? isPublic,
    String? thumbnailUrl,
  }) {
    final parsed = CollectionRecord.fromMap(response);
    final resolvedId = parsed.id.isNotEmpty ? parsed.id : collectionId;
    final base = previous ??
        CollectionRecord(
          id: resolvedId,
          walletAddress: '',
          name: '',
          description: null,
          isPublic: isPublic ?? true,
          artworkCount: 0,
          thumbnailUrl: thumbnailUrl,
        );

    return base.copyWith(
      name: parsed.name.isNotEmpty ? parsed.name : (name ?? base.name),
      description: parsed.description ?? description ?? base.description,
      isPublic:
          parsed.id.isNotEmpty ? parsed.isPublic : (isPublic ?? base.isPublic),
      artworkCount:
          parsed.artworkCount != 0 ? parsed.artworkCount : base.artworkCount,
      thumbnailUrl: parsed.thumbnailUrl ?? thumbnailUrl ?? base.thumbnailUrl,
      artworks: parsed.artworks.isNotEmpty ? parsed.artworks : base.artworks,
      updatedAt: parsed.updatedAt ?? DateTime.now(),
    );
  }

  CollectionRecord _bumpArtworkCount(CollectionRecord? previous, int delta) {
    final base = previous ??
        const CollectionRecord(
          id: '',
          walletAddress: '',
          name: '',
          isPublic: true,
          artworkCount: 0,
        );
    return base.copyWith(
      artworkCount: base.artworkCount + delta,
      updatedAt: DateTime.now(),
    );
  }

  CollectionRecord _removeArtworkLocally(
    CollectionRecord? previous,
    String artworkId,
  ) {
    final base = previous ??
        const CollectionRecord(
          id: '',
          walletAddress: '',
          name: '',
          isPublic: true,
          artworkCount: 0,
        );
    final nextArtworks = base.artworks
        .where((item) => item.id.trim() != artworkId.trim())
        .toList(growable: false);
    return base.copyWith(
      artworks: nextArtworks,
      artworkCount: base.artworkCount > 0 ? base.artworkCount - 1 : 0,
      updatedAt: DateTime.now(),
    );
  }

  void _upsertCollection(CollectionRecord record) {
    final id = record.id.trim();
    if (id.isEmpty) return;
    _byId[id] = record;
    final index = _collections.indexWhere((item) => item.id == id);
    if (index >= 0) {
      _collections[index] = record;
    } else {
      _collections.insert(0, record);
    }
  }

  void _setLoading(String id, bool value) {
    if (value) {
      _loadingIds.add(id);
    } else {
      _loadingIds.remove(id);
    }
    notifyListeners();
  }
}
