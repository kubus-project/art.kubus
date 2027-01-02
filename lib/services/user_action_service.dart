import 'dart:convert';

import 'account_cache_store.dart';
import 'account_identity.dart';

/// Records the user's own actions (likes, follows, saves, etc.) so they appear
/// in the unified recent activity timeline alongside backend notifications.
class UserActionService {
  static const _prefsKey = 'user_action_history';
  static const _maxEntries = 120;
  static Future<void>? _writeTail;

  Future<void> recordAction(
    UserActionEntry entry, {
    AccountCacheScope? scope,
  }) {
    final requestScope = scope ?? AccountCacheScope.capture();
    if (!requestScope.isCurrent) {
      return Future<void>.value();
    }
    final operation = (_writeTail ?? Future<void>.value())
        .then((_) => _recordAction(entry, requestScope));
    late final Future<void> tail;
    void done() {
      if (identical(_writeTail, tail)) _writeTail = null;
    }

    _writeTail = tail = operation.then((_) => done(), onError: (_) => done());
    return operation;
  }

  Future<void> _recordAction(
      UserActionEntry entry, AccountCacheScope scope) async {
    final stored = await AccountCacheStore.read(_prefsKey);
    if (!scope.isCurrent) return;
    final raw =
        stored is List ? stored.whereType<String>().toList() : <String>[];
    final payload = entry.toJson();
    raw.insert(0, jsonEncode(payload));
    if (raw.length > _maxEntries) {
      raw.removeRange(_maxEntries, raw.length);
    }
    await AccountCacheStore.write(
      _prefsKey,
      raw,
      account: scope.account,
      generation: scope.generation,
    );
  }

  /// [accountId], when given, names the account the caller is reading for:
  /// another account's actions are never returned.
  Future<List<Map<String, dynamic>>> getRecentActions({
    String? accountId,
  }) async {
    if (accountId != null &&
        accountId.trim() != AccountIdentity.accountKey.trim()) {
      return <Map<String, dynamic>>[];
    }
    final scope = AccountCacheScope.capture();
    final stored = await AccountCacheStore.read(_prefsKey);
    if (!scope.isCurrent || stored is! List) return <Map<String, dynamic>>[];
    final raw = stored.whereType<String>().toList(growable: false);
    final entries = <Map<String, dynamic>>[];
    for (final item in raw) {
      try {
        final decoded = jsonDecode(item);
        if (decoded is Map<String, dynamic>) {
          entries.add(decoded);
        }
      } catch (_) {
        continue;
      }
      if (entries.length >= 30) break;
    }
    return entries;
  }
}

class UserActionEntry {
  final String id;
  final String type;
  final String title;
  final String? description;
  final DateTime timestamp;
  final Map<String, dynamic>? metadata;

  const UserActionEntry({
    required this.id,
    required this.type,
    required this.title,
    this.description,
    required this.timestamp,
    this.metadata,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      // Explicitly tag these entries so UI surfaces can distinguish the user's
      // own actions from backend/local notifications.
      'source': 'user_action',
      'type': type,
      'title': title,
      if (description != null) 'description': description,
      'timestamp': timestamp.toIso8601String(),
      'isRead': true,
      'actorName': 'You',
      if (metadata != null && metadata!.isNotEmpty) 'metadata': metadata,
    };
  }
}
