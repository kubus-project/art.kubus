import 'account_cache_store.dart';

/// Persists local notification read IDs under the owning account's preference
/// key. Account identity cleanup removes these keys when the session changes.
class RecentActivityReadStateStore {
  static const String _cacheKey = 'recent_activity_local_notification_read_v1';
  static const int _maximumStoredReadIds = 500;

  Future<Set<String>> readLocalNotificationIds(String accountId) async {
    final scope = AccountCacheScope.capture();
    if (scope.account != accountId || !scope.isCurrent) return <String>{};
    final value = await AccountCacheStore.read(_cacheKey);
    if (!scope.isCurrent || value is! List) return <String>{};
    // The stored list has no guaranteed recency order, so keep its first 500
    // unique, nonempty IDs as the deterministic read bound.
    final ids = <String>{};
    for (final item in value) {
      if (item is String && item.isNotEmpty) {
        ids.add(item);
        if (ids.length >= _maximumStoredReadIds) break;
      }
    }
    return ids;
  }

  Future<void> persistLocalNotificationIds(
    String accountId,
    Set<String> readIds,
  ) async {
    final scope = AccountCacheScope.capture();
    if (scope.account != accountId || !scope.isCurrent) return;
    final existing = await readLocalNotificationIds(accountId);
    if (!scope.isCurrent) return;
    final ids = <String>{
      ...readIds,
      ...existing,
    }
        .where((id) => id.isNotEmpty)
        .take(_maximumStoredReadIds)
        .toList(growable: false);
    await AccountCacheStore.write(
      _cacheKey,
      ids,
      account: accountId,
      generation: scope.generation,
      ttl: const Duration(days: 7),
    );
  }
}
