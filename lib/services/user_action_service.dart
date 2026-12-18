import 'dart:convert';

import 'account_cache_store.dart';
import 'account_identity.dart';

/// Records the user's own actions (likes, follows, saves, etc.) so they appear
/// in the unified recent activity timeline alongside backend notifications.
class UserActionService {
  static const _prefsKey = 'user_action_history';
  static const _maxEntries = 120;
  static Future<void> _writeTail = Future<void>.value();

  Future<void> recordAction(
    UserActionEntry entry, {
    AccountCacheScope? scope,
  }) {
    final requestScope = scope ?? AccountCacheScope.capture();
    if (!requestScope.isCurrent) {
      return Future<void>.value();
    }
    final operation =
        _writeTail.then((_) => _recordAction(entry, requestScope));
    _writeTail =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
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
    int limit = 50,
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
      if (entries.length >= limit) break;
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
  final bool isRead;

  const UserActionEntry({
    required this.id,
    required this.type,
    required this.title,
    this.description,
    required this.timestamp,
    this.metadata,
    this.isRead = true,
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
      'isRead': isRead,
      'actorName': 'You',
      if (metadata != null && metadata!.isNotEmpty) 'metadata': metadata,
    };
  }

  factory UserActionEntry.fromJson(Map<String, dynamic> json) {
    return UserActionEntry(
      id: json['id']?.toString() ??
          'user_action_${DateTime.now().microsecondsSinceEpoch}',
      type: json['type']?.toString() ?? 'system',
      title: json['title']?.toString() ?? 'You performed an action',
      description: json['description']?.toString(),
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now(),
      metadata: json['metadata'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['metadata'] as Map<String, dynamic>)
          : null,
      isRead: json['isRead'] == true,
    );
  }
}
