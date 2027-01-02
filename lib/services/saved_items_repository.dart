import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_item.dart';
import 'account_identity.dart';
import 'backend_api_service.dart';

class SavedItemsRepository {
  SavedItemsRepository({
    BackendApiService? api,
    SharedPreferences? prefs,
  })  : _api = api ?? BackendApiService(),
        _prefs = prefs {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  static const _cacheKey = 'saved_items_v3_cache';
  static const _outboxKey = 'saved_items_v3_outbox';

  final BackendApiService _api;
  SharedPreferences? _prefs;
  int _identityGeneration = 0;
  String _observedAccountKey = AccountIdentity.accountKey.trim();

  void _handleAccountIdentityChanged() {
    final currentAccountKey = AccountIdentity.accountKey.trim();
    if (currentAccountKey == _observedAccountKey) return;
    _observedAccountKey = currentAccountKey;
    _identityGeneration += 1;
  }

  bool _isCurrentIdentity(int generation) => generation == _identityGeneration;

  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
  }

  Future<SharedPreferences> get _preferences async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<List<SavedItemRecord>> loadCachedItems() async {
    final prefs = await _preferences;
    return _decodeRecords(
      prefs.getString(_cacheKey),
      AccountIdentity.accountKey.trim(),
    );
  }

  Future<void> cacheItems(List<SavedItemRecord> items) async {
    final ownerAccountKey = AccountIdentity.accountKey.trim();
    final generation = _identityGeneration;
    final prefs = await _preferences;
    if (!_isCurrentIdentity(generation) ||
        AccountIdentity.accountKey.trim() != ownerAccountKey) {
      return;
    }
    await prefs.setString(
      _cacheKey,
      jsonEncode(<String, Object>{
        'ownerAccountKey': ownerAccountKey,
        'items': items.map((item) => item.toJson()).toList(),
      }),
    );
  }

  Future<void> clearCachedState() async {
    final prefs = await _preferences;
    Object? failure;
    for (final key in <String>[_cacheKey, _outboxKey]) {
      try {
        final removed = await prefs.remove(key);
        if (key == _outboxKey && !removed) {
          try {
            await prefs.reload();
          } catch (_) {
            // The original outbox removal failure remains the reported error.
          }
          failure ??= StateError('Saved item outbox cleanup was refused.');
        }
      } catch (error) {
        if (key == _outboxKey) {
          try {
            await prefs.reload();
          } catch (_) {
            // The original outbox removal failure remains the reported error.
          }
        }
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
  }

  /// Whether a backend account session exists.
  ///
  /// Saved items are account-scoped; without a session the per-type page
  /// requests in [loadBackendItems] can only 401, so callers skip syncing.
  Future<bool> hasBackendSession() async {
    try {
      await _api.ensureAuthLoaded();
    } catch (_) {
      // The current auth session still determines whether server state exists.
    }
    return _api.hasAuthSession;
  }

  Future<SavedItemsPage> loadBackendItems({
    SavedItemType? type,
    int limit = 50,
    String? cursor,
  }) async {
    final generation = _identityGeneration;
    await _api.ensureAuthLoaded();
    if (!_isCurrentIdentity(generation)) {
      return const SavedItemsPage(items: <SavedItemRecord>[]);
    }
    final page =
        await _api.getSavedItems(type: type, limit: limit, cursor: cursor);
    if (!_isCurrentIdentity(generation)) {
      return const SavedItemsPage(items: <SavedItemRecord>[]);
    }
    return page;
  }

  Future<SavedItemRecord> save(SavedItemRecord item) async {
    return _saveForGeneration(item, _identityGeneration);
  }

  Future<SavedItemRecord> _saveForGeneration(
    SavedItemRecord item,
    int generation,
  ) async {
    final ownerAccountKey = AccountIdentity.accountKey.trim();
    if (!_isCurrentIdentity(generation)) {
      throw StateError(
        'Saved item mutation was cancelled by an account change.',
      );
    }
    SavedItemRecord saved;
    try {
      saved = await _api.saveSavedItem(item);
    } catch (_) {
      if (!_isCurrentIdentity(generation) ||
          AccountIdentity.accountKey.trim() != ownerAccountKey) {
        throw StateError(
          'Saved item mutation was cancelled by an account change.',
        );
      }
      await _enqueue(
        _SavedMutationRecord.save(item, ownerAccountKey),
        generation,
      );
      return item;
    }
    if (!_isCurrentIdentity(generation) ||
        AccountIdentity.accountKey.trim() != ownerAccountKey) {
      throw StateError(
        'Saved item mutation was cancelled by an account change.',
      );
    }
    await _forgetQueuedAfterSuccess(
      item.type,
      item.id,
      ownerAccountKey,
      generation,
    );
    return saved;
  }

  Future<void> unsave(SavedItemType type, String id) async {
    final generation = _identityGeneration;
    final ownerAccountKey = AccountIdentity.accountKey.trim();
    if (!_isCurrentIdentity(generation)) {
      throw StateError(
        'Saved item mutation was cancelled by an account change.',
      );
    }
    try {
      await _api.deleteSavedItem(type, id);
    } catch (_) {
      if (!_isCurrentIdentity(generation) ||
          AccountIdentity.accountKey.trim() != ownerAccountKey) {
        throw StateError(
          'Saved item mutation was cancelled by an account change.',
        );
      }
      await _enqueue(
        _SavedMutationRecord.delete(type, id, ownerAccountKey),
        generation,
      );
      return;
    }
    if (!_isCurrentIdentity(generation) ||
        AccountIdentity.accountKey.trim() != ownerAccountKey) {
      throw StateError(
        'Saved item mutation was cancelled by an account change.',
      );
    }
    await _forgetQueuedAfterSuccess(type, id, ownerAccountKey, generation);
  }

  Future<void> replayPendingMutations() => _replayOutbox(_identityGeneration);

  Future<List<SavedItemRecord>> loadPendingSaves() async {
    final prefs = await _preferences;
    final owner = AccountIdentity.accountKey.trim();
    if (owner.isEmpty) return const <SavedItemRecord>[];
    return _decodeMutations(prefs.getString(_outboxKey))
        .where((mutation) =>
            mutation.ownerAccountKey == owner &&
            !mutation.deleteOnly &&
            mutation.item != null)
        .map((mutation) => mutation.item!)
        .toList(growable: false);
  }

  Future<Set<String>> loadPendingDeleteKeys() async {
    final prefs = await _preferences;
    final owner = AccountIdentity.accountKey.trim();
    if (owner.isEmpty) return <String>{};
    return _decodeMutations(prefs.getString(_outboxKey))
        .where((mutation) =>
            mutation.ownerAccountKey == owner && mutation.deleteOnly)
        .map((mutation) => mutation.itemKey)
        .toSet();
  }

  Future<Map<String, bool>> getSavedBatchStatus(
    Iterable<SavedItemRecord> items,
  ) async {
    final generation = _identityGeneration;
    try {
      if (!_isCurrentIdentity(generation)) return const <String, bool>{};
      final status = await _api.getSavedBatchStatus(items);
      if (!_isCurrentIdentity(generation)) return const <String, bool>{};
      return status;
    } catch (_) {
      return const <String, bool>{};
    }
  }

  Future<void> _enqueue(_SavedMutationRecord mutation, int generation) {
    if (mutation.ownerAccountKey.isEmpty) {
      return Future<void>.error(
        StateError('A saved item cannot be queued without an account.'),
      );
    }
    return _changeOutbox(
      generation,
      (outbox) => outbox
        ..removeWhere((entry) =>
            entry.ownerAccountKey == mutation.ownerAccountKey &&
            entry.itemKey == mutation.itemKey)
        ..add(mutation),
    );
  }

  /// The server has the item's latest state: what still waits for it is older.
  Future<void> _forgetQueued(
    SavedItemType type,
    String id,
    String ownerAccountKey,
    int generation,
  ) =>
      _changeOutbox(
        generation,
        (outbox) => outbox.removeWhere(
          (entry) =>
              entry.ownerAccountKey == ownerAccountKey &&
              entry.type == type &&
              entry.id == id,
        ),
      );

  Future<void> _forgetQueuedAfterSuccess(
    SavedItemType type,
    String id,
    String ownerAccountKey,
    int generation,
  ) async {
    for (var attempt = 0; attempt < 2; attempt += 1) {
      try {
        await _forgetQueued(type, id, ownerAccountKey, generation);
        return;
      } catch (_) {
        // The server already completed the mutation. Try this cleanup once
        // more and keep server success separate from local queue cleanup.
      }
    }
  }

  Future<void> _changeOutbox(
    int generation,
    void Function(List<_SavedMutationRecord> outbox) change,
  ) async {
    final prefs = await _preferences;
    if (!_isCurrentIdentity(generation)) return;
    // Read and written without a wait between, so a change queued by another
    // call is never overwritten.
    final stored = prefs.getString(_outboxKey) ?? '[]';
    final outbox = _decodeMutations(stored);
    change(outbox);
    final next = jsonEncode(outbox.map((entry) => entry.toJson()).toList());
    if (next == stored) return;
    try {
      final written = await prefs.setString(_outboxKey, next);
      if (!written) {
        throw StateError('Saved item mutation was not queued.');
      }
    } catch (_) {
      try {
        await prefs.reload();
      } catch (_) {
        // The original persistence failure remains the reported error.
      }
      rethrow;
    }
  }

  Future<void> _replayOutbox(int generation) async {
    final owner = AccountIdentity.accountKey.trim();
    final prefs = await _preferences;
    if (!_isCurrentIdentity(generation) ||
        AccountIdentity.accountKey.trim() != owner) {
      return;
    }
    final mutations = _decodeMutations(prefs.getString(_outboxKey));
    if (mutations.isEmpty) return;

    final eligible = mutations
        .where(
            (mutation) => owner.isNotEmpty && mutation.ownerAccountKey == owner)
        .toList(growable: false);
    final stale = mutations.toSet()..removeAll(eligible);
    if (stale.isNotEmpty) {
      await _changeOutbox(
        generation,
        (outbox) => outbox.removeWhere(
            (entry) => owner.isEmpty || entry.ownerAccountKey != owner),
      );
      if (!_isCurrentIdentity(generation) ||
          AccountIdentity.accountKey.trim() != owner) {
        return;
      }
    }

    final sent = <String>{};
    for (final mutation in eligible) {
      if (!_isCurrentIdentity(generation) ||
          AccountIdentity.accountKey.trim() != owner) {
        return;
      }
      try {
        if (mutation.deleteOnly) {
          await _api.deleteSavedItem(mutation.type, mutation.id);
        } else {
          await _api.saveSavedItem(mutation.item!);
        }
        if (!_isCurrentIdentity(generation) ||
            AccountIdentity.accountKey.trim() != owner) {
          return;
        }
        sent.add(jsonEncode(mutation.toJson()));
      } catch (_) {
        if (!_isCurrentIdentity(generation) ||
            AccountIdentity.accountKey.trim() != owner) {
          return;
        }
      }
    }

    for (var attempt = 0; attempt < 2; attempt += 1) {
      try {
        await _changeOutbox(
          generation,
          (outbox) => outbox.removeWhere((entry) =>
              entry.ownerAccountKey == owner &&
              sent.contains(jsonEncode(entry.toJson()))),
        );
        break;
      } catch (_) {
        // Sent mutations remain successful even if their cleanup is refused.
      }
    }
  }

  List<SavedItemRecord> _decodeRecords(String? source, String owner) {
    if ((source ?? '').trim().isEmpty) return const <SavedItemRecord>[];
    try {
      final decoded = jsonDecode(source!);
      if (decoded is! Map ||
          decoded['ownerAccountKey'] != owner ||
          decoded['items'] is! List) {
        return const <SavedItemRecord>[];
      }
      return (decoded['items'] as List)
          .whereType<Map>()
          .map((entry) =>
              SavedItemRecord.fromJson(Map<String, dynamic>.from(entry)))
          .where((record) => record.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <SavedItemRecord>[];
    }
  }

  List<_SavedMutationRecord> _decodeMutations(String? source) {
    if ((source ?? '').trim().isEmpty) return <_SavedMutationRecord>[];
    try {
      final decoded = jsonDecode(source!);
      if (decoded is! List) return <_SavedMutationRecord>[];
      return decoded
          .whereType<Map>()
          .map((entry) =>
              _SavedMutationRecord.fromJson(Map<String, dynamic>.from(entry)))
          .whereType<_SavedMutationRecord>()
          .toList(growable: true);
    } catch (_) {
      return <_SavedMutationRecord>[];
    }
  }
}

class _SavedMutationRecord {
  _SavedMutationRecord.save(SavedItemRecord savedItem, this.ownerAccountKey)
      : item = savedItem,
        type = savedItem.type,
        id = savedItem.id,
        deleteOnly = false;

  _SavedMutationRecord.delete(this.type, this.id, this.ownerAccountKey)
      : item = null,
        deleteOnly = true;

  final SavedItemRecord? item;
  final bool deleteOnly;
  final SavedItemType type;
  final String id;
  final String ownerAccountKey;

  String get itemKey => '${type.storageKey}:$id';

  Map<String, dynamic> toJson() => {
        'action': deleteOnly ? 'delete' : 'save',
        'type': type.storageKey,
        'id': id,
        'ownerAccountKey': ownerAccountKey,
        if (item != null) 'item': item!.toJson(),
      };

  static _SavedMutationRecord? fromJson(Map<String, dynamic> json) {
    final ownerAccountKey = json['ownerAccountKey']?.toString().trim() ?? '';
    final action = json['action']?.toString();
    final itemPayload = json['item'];
    if (action == 'save' && itemPayload is Map) {
      return _SavedMutationRecord.save(
        SavedItemRecord.fromJson(Map<String, dynamic>.from(itemPayload)),
        ownerAccountKey,
      );
    }
    if (action == 'delete') {
      final type = SavedItemTypeX.fromStorageKey(json['type']?.toString());
      final id = json['id']?.toString().trim() ?? '';
      if (type == null || id.isEmpty) return null;
      return _SavedMutationRecord.delete(type, id, ownerAccountKey);
    }
    return null;
  }
}
