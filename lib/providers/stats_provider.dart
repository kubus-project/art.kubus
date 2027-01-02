import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../config/config.dart';
import '../models/stats/stats_models.dart';
import '../services/stats_api_service.dart';
import 'app_refresh_provider.dart';
import 'config_provider.dart';

class StatsProvider extends ChangeNotifier {
  static const Duration _snapshotTtl = Duration(seconds: 60);
  static const Duration _seriesTtl = Duration(seconds: 120);
  static const Duration _errorBackoff = Duration(seconds: 12);

  final StatsApiService _api;

  AppRefreshProvider? _refreshProvider;
  VoidCallback? _refreshListener;
  ConfigProvider? _configProvider;
  VoidCallback? _configListener;

  int _lastGlobalVersion = 0;
  int _lastProfileVersion = 0;
  int _lastCommunityVersion = 0;

  final Map<String, _Entry<StatsSnapshot>> _snapshots =
      <String, _Entry<StatsSnapshot>>{};
  final Map<String, _Entry<StatsSeries>> _series =
      <String, _Entry<StatsSeries>>{};

  final Map<String, Future<void>> _inFlightSnapshotFetches =
      <String, Future<void>>{};
  final Map<String, Future<void>> _inFlightSeriesFetches =
      <String, Future<void>>{};

  bool _initialized = false;
  bool _disposed = false;
  bool _notifyQueuedPostFrame = false;

  StatsProvider({StatsApiService? api}) : _api = api ?? StatsApiService();

  bool get initialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
  }

  void bindToRefresh(AppRefreshProvider refreshProvider) {
    if (identical(_refreshProvider, refreshProvider)) return;

    _detachRefreshListener();

    _refreshProvider = refreshProvider;
    _lastGlobalVersion = refreshProvider.globalVersion;
    _lastProfileVersion = refreshProvider.profileVersion;
    _lastCommunityVersion = refreshProvider.communityVersion;

    _refreshListener = () {
      try {
        final nextGlobal = refreshProvider.globalVersion;
        final nextProfile = refreshProvider.profileVersion;
        final nextCommunity = refreshProvider.communityVersion;
        final changed = nextGlobal != _lastGlobalVersion ||
            nextProfile != _lastProfileVersion ||
            nextCommunity != _lastCommunityVersion;
        _lastGlobalVersion = nextGlobal;
        _lastProfileVersion = nextProfile;
        _lastCommunityVersion = nextCommunity;

        if (changed) {
          _markAllStale();
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('StatsProvider: refresh listener error: $e');
        }
      }
    };
    refreshProvider.addListener(_refreshListener!);
  }

  void _detachRefreshListener() {
    final provider = _refreshProvider;
    final listener = _refreshListener;
    if (provider == null || listener == null) return;

    provider.removeListener(listener);
    _refreshProvider = null;
    _refreshListener = null;
  }

  void bindConfigProvider(ConfigProvider configProvider) {
    if (identical(_configProvider, configProvider)) return;

    if (_configProvider != null && _configListener != null) {
      try {
        _configProvider!.removeListener(_configListener!);
      } catch (_) {
        // Listener cleanup is best effort while replacing the provider.
      }
    }

    _configProvider = configProvider;
    _configListener = () {
      // Analytics preference changes may affect whether we fetch series. Keep existing cache,
      // but notify so screens can hide/show charts immediately.
      // Schedule in microtask to avoid synchronous notification during Provider rebuild.
      Future.microtask(_notifyListenersSafely);
    };
    configProvider.addListener(_configListener!);
  }

  bool get analyticsBuildAvailable => AppConfig.isFeatureEnabled('analytics');

  bool get analyticsPreferenceEnabled =>
      _configProvider?.enableAnalytics ?? true;

  bool get analyticsEnabled =>
      analyticsBuildAvailable && analyticsPreferenceEnabled;

  void _markAllStale() {
    final staleAt = DateTime.fromMillisecondsSinceEpoch(0);
    for (final entry in _snapshots.values) {
      entry.fetchedAt = staleAt;
    }
    for (final entry in _series.values) {
      entry.fetchedAt = staleAt;
    }
    _notifyListenersSafely();
  }

  void _notifyListenersSafely() {
    if (_disposed) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      if (_notifyQueuedPostFrame) return;
      _notifyQueuedPostFrame = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _notifyQueuedPostFrame = false;
        if (_disposed) return;
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  StatsSnapshot? getSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
  }) {
    final key = StatsQuery.snapshotKey(
      entityType: entityType,
      entityId: entityId,
      metrics: metrics,
      scope: scope,
      groupBy: groupBy,
    );
    return _snapshots[key]?.value;
  }

  bool isSnapshotLoading({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
  }) {
    final key = StatsQuery.snapshotKey(
      entityType: entityType,
      entityId: entityId,
      metrics: metrics,
      scope: scope,
      groupBy: groupBy,
    );
    return _snapshots[key]?.isLoading ?? false;
  }

  Object? snapshotError({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
  }) {
    final key = StatsQuery.snapshotKey(
      entityType: entityType,
      entityId: entityId,
      metrics: metrics,
      scope: scope,
      groupBy: groupBy,
    );
    return _snapshots[key]?.error;
  }

  StatsSeries? getSeries({
    required String entityType,
    required String entityId,
    required String metric,
    String bucket = 'day',
    String timeframe = '30d',
    String? from,
    String? to,
    String scope = 'public',
    String? groupBy,
  }) {
    final key = StatsQuery.seriesKey(
      entityType: entityType,
      entityId: entityId,
      metric: metric,
      bucket: bucket,
      timeframe: timeframe,
      from: from,
      to: to,
      scope: scope,
      groupBy: groupBy,
    );
    return _series[key]?.value;
  }

  bool isSeriesLoading({
    required String entityType,
    required String entityId,
    required String metric,
    String bucket = 'day',
    String timeframe = '30d',
    String? from,
    String? to,
    String scope = 'public',
    String? groupBy,
  }) {
    final key = StatsQuery.seriesKey(
      entityType: entityType,
      entityId: entityId,
      metric: metric,
      bucket: bucket,
      timeframe: timeframe,
      from: from,
      to: to,
      scope: scope,
      groupBy: groupBy,
    );
    return _series[key]?.isLoading ?? false;
  }

  Object? seriesError({
    required String entityType,
    required String entityId,
    required String metric,
    String bucket = 'day',
    String timeframe = '30d',
    String? from,
    String? to,
    String scope = 'public',
    String? groupBy,
  }) {
    final key = StatsQuery.seriesKey(
      entityType: entityType,
      entityId: entityId,
      metric: metric,
      bucket: bucket,
      timeframe: timeframe,
      from: from,
      to: to,
      scope: scope,
      groupBy: groupBy,
    );
    return _series[key]?.error;
  }

  bool _isStale(DateTime fetchedAt, Duration ttl) {
    if (fetchedAt.millisecondsSinceEpoch <= 0) return true;
    return DateTime.now().difference(fetchedAt) > ttl;
  }

  bool _shouldRetryError(DateTime? errorAt) {
    if (errorAt == null) return true;
    return DateTime.now().difference(errorAt) > _errorBackoff;
  }

  /// The cached value, or a read of it. Ordinary callers share a running read;
  /// a forced one starts its own, and only the newest read is kept.
  Future<T?> _ensure<T>({
    required _Entry<T> entry,
    required Map<String, Future<void>> inFlight,
    required String key,
    required Duration ttl,
    required bool forceRefresh,
    required Future<T> Function() read,
  }) async {
    if (!forceRefresh) {
      if (entry.value != null && !_isStale(entry.fetchedAt, ttl)) {
        return entry.value;
      }
      if (entry.errorAt != null && !_shouldRetryError(entry.errorAt)) {
        return entry.value;
      }
    }

    var future = forceRefresh ? null : inFlight[key];
    if (future == null) {
      final revision = ++entry.revision;
      entry.isLoading = true;
      entry.error = null;
      _notifyListenersSafely();

      future = () async {
        try {
          final value = await read();
          if (revision != entry.revision) return;
          entry.value = value;
          entry.fetchedAt = DateTime.now();
          entry.error = null;
          entry.errorAt = null;
        } catch (e) {
          if (revision != entry.revision) return;
          entry.error = e;
          entry.errorAt = DateTime.now();
        } finally {
          if (revision == entry.revision) {
            entry.isLoading = false;
            inFlight.remove(key);
            _notifyListenersSafely();
          }
        }
      }();
      inFlight[key] = future;
    }

    // A newer read may take over meanwhile: its answer is this caller's too.
    for (Future<void>? read = future; read != null; read = inFlight[key]) {
      await read;
    }
    return entry.value;
  }

  Future<StatsSnapshot?> ensureSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    final key = StatsQuery.snapshotKey(
      entityType: entityType,
      entityId: entityId,
      metrics: metrics,
      scope: scope,
      groupBy: groupBy,
    );

    return _ensure(
      entry: _snapshots.putIfAbsent(key, _Entry<StatsSnapshot>.new),
      inFlight: _inFlightSnapshotFetches,
      key: key,
      ttl: _snapshotTtl,
      forceRefresh: forceRefresh,
      read: () => _api.fetchSnapshot(
        entityType: entityType,
        entityId: entityId,
        metrics: metrics,
        scope: scope,
        groupBy: groupBy,
        forceRefresh: forceRefresh,
      ),
    );
  }

  Future<StatsSeries?> ensureSeries({
    required String entityType,
    required String entityId,
    required String metric,
    String bucket = 'day',
    String timeframe = '30d',
    String? from,
    String? to,
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    if (!analyticsEnabled) {
      return getSeries(
        entityType: entityType,
        entityId: entityId,
        metric: metric,
        bucket: bucket,
        timeframe: timeframe,
        from: from,
        to: to,
        scope: scope,
        groupBy: groupBy,
      );
    }

    final key = StatsQuery.seriesKey(
      entityType: entityType,
      entityId: entityId,
      metric: metric,
      bucket: bucket,
      timeframe: timeframe,
      from: from,
      to: to,
      scope: scope,
      groupBy: groupBy,
    );

    return _ensure(
      entry: _series.putIfAbsent(key, _Entry<StatsSeries>.new),
      inFlight: _inFlightSeriesFetches,
      key: key,
      ttl: _seriesTtl,
      forceRefresh: forceRefresh,
      read: () => _api.fetchSeries(
        entityType: entityType,
        entityId: entityId,
        metric: metric,
        bucket: bucket,
        timeframe: timeframe,
        from: from,
        to: to,
        groupBy: groupBy,
        scope: scope,
        forceRefresh: forceRefresh,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _detachRefreshListener();
    if (_configProvider != null && _configListener != null) {
      try {
        _configProvider!.removeListener(_configListener!);
      } catch (_) {
        // Listener cleanup is best effort during provider disposal.
      }
    }
    super.dispose();
  }
}

class _Entry<T> {
  T? value;
  DateTime fetchedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool isLoading = false;
  Object? error;
  DateTime? errorAt;
  int revision = 0;
}
