import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/art_marker.dart';
import '../models/map_marker_overview.dart';
import '../providers/storage_provider.dart';
import 'account_cache_store.dart';
import '../utils/geo_bounds.dart';
import '../utils/map_viewport_utils.dart';
import 'backend_api_service.dart';
import 'achievement_service.dart';
import 'public_fallback_service.dart';
import 'storage_config.dart';
import 'socket_service.dart';
import 'telemetry/contribution_type.dart';
import 'telemetry/telemetry_service.dart';
import 'telemetry/telemetry_uuid.dart';

@immutable
class _MarkerCacheEntry {
  const _MarkerCacheEntry({
    required this.markers,
    required this.fetchedAt,
  });

  final List<ArtMarker> markers;
  final DateTime fetchedAt;
}

@immutable
class _BoundsCoverageEntry {
  const _BoundsCoverageEntry({
    required this.bounds,
    required this.signature,
    required this.markers,
    required this.fetchedAt,
    required this.requestSequence,
  });

  final GeoBounds bounds;
  final String signature;
  final List<ArtMarker> markers;
  final DateTime fetchedAt;
  final int requestSequence;
}

// Failure travels with the result, including for callers sharing a request.
typedef _MarkerResponse = ({List<ArtMarker> markers, bool failed});

/// Service responsible for fetching and managing map-visible art markers.
class MapMarkerService {
  MapMarkerService._internal({
    BackendApiService? backendApiService,
    SocketService? socketService,
    TelemetryService? telemetryService,
    bool enableSocketBridge = true,
  })  : _backendApi = backendApiService ?? BackendApiService(),
        _socket = socketService ?? SocketService(),
        _telemetry = telemetryService ?? TelemetryService(),
        _enableSocketBridge = enableSocketBridge;

  static final MapMarkerService _instance = MapMarkerService._internal();
  factory MapMarkerService() => _instance;

  @visibleForTesting
  static MapMarkerService createForTest({
    BackendApiService? backendApiService,
    TelemetryService? telemetryService,
  }) {
    return MapMarkerService._internal(
      backendApiService: backendApiService,
      telemetryService: telemetryService,
      enableSocketBridge: false,
    );
  }

  final BackendApiService _backendApi;
  final TelemetryService _telemetry;
  final List<ArtMarker> _cachedMarkers = [];
  String _activeAccountScope = _scopeKey(AccountCacheScope.capture());

  static String _scopeKey(AccountCacheScope scope) =>
      '${scope.account.length}:${scope.account}:${scope.generation}';

  void _syncAccountCacheScope() {
    final next = _scopeKey(AccountCacheScope.capture());
    if (next == _activeAccountScope) return;
    _activeAccountScope = next;
    clearCache();
  }

  /// Markers already fetched in this session.
  ///
  /// Read-only, and never a substitute for a fetch: surfaces that need a
  /// specific marker resolve it here first so an offline device can still
  /// label a link, then fall back to showing the reference as unavailable
  /// rather than guessing.
  List<ArtMarker> get cachedMarkers {
    _syncAccountCacheScope();
    return PublicFallbackService().isIpfsFallbackMode
        ? const <ArtMarker>[]
        : List<ArtMarker>.unmodifiable(_cachedMarkers);
  }

  final StreamController<ArtMarker> _markerStreamController =
      StreamController<ArtMarker>.broadcast();
  final StreamController<String> _markerDeletedController =
      StreamController<String>.broadcast();
  final SocketService _socket;
  final bool _enableSocketBridge;
  bool _socketRegistered = false;
  LatLng? _lastQueryCenter;
  double _lastQueryRadiusKm = 5.0;
  GeoBounds? _lastQueryBounds;
  bool _lastQueryWasBounds = false;

  // Query cache (LRU) to keep Travel Mode panning smooth.
  // - Bounds queries: short TTL to avoid staleness while moving quickly.
  // - Radius queries: longer TTL since they are used when exploring a fixed area.
  static const Duration _boundsCacheTtl = Duration(seconds: 90);
  static const Duration _radiusCacheTtl = Duration(minutes: 10);
  static const int _maxQueryCacheEntries = 24;
  // A separate, small coverage index lets a settled viewport satisfy a nearby
  // pan without making the normal query cache unbounded. The marker lists are
  // shared by value (not copied on every read) and are invalidated with the
  // same short TTL as bounds queries.
  static const int _maxBoundsCoverageEntries = 8;
  final LinkedHashMap<String, _MarkerCacheEntry> _queryCache =
      LinkedHashMap<String, _MarkerCacheEntry>();
  final LinkedHashMap<String, _BoundsCoverageEntry> _boundsCoverageCache =
      LinkedHashMap<String, _BoundsCoverageEntry>();
  final _inFlightByKey = <String, Future<_MarkerResponse>>{};
  int _mutationGeneration = 0;
  int _lastClearGeneration = 0;
  int _boundsRequestSequence = 0;
  final Set<String> _deletedMarkerIds = <String>{};
  final LinkedHashMap<String, DateTime> _deletedMarkerTimes =
      LinkedHashMap<String, DateTime>();
  final LinkedHashMap<String, ArtMarker> _markerUpdates =
      LinkedHashMap<String, ArtMarker>();
  final LinkedHashMap<String, DateTime> _markerUpdateTimes =
      LinkedHashMap<String, DateTime>();
  static const Duration _markerUpdateTtl = Duration(minutes: 2);

  static const Duration _rateLimitBackoff =
      Duration(minutes: 30); // Increased from 15 to 30 minutes
  DateTime? _rateLimitUntil;
  final Distance _distance = const Distance();

  int _debugLoadCalls = 0;
  int _debugCacheHits = 0;
  int _debugInFlightDedupes = 0;

  @visibleForTesting
  MapMarkerServiceStats get debugStats => MapMarkerServiceStats(
        loadCalls: _debugLoadCalls,
        cacheHits: _debugCacheHits,
        inFlightDedupes: _debugInFlightDedupes,
      );

  @visibleForTesting
  void resetDebugStats() {
    _debugLoadCalls = 0;
    _debugCacheHits = 0;
    _debugInFlightDedupes = 0;
  }

  void _log(String message) {
    if (!kDebugMode) return;
    debugPrint(message);
  }

  static int _decimalsForZoomBucket(int? zoomBucket) {
    final bucket = zoomBucket ?? 13;
    if (bucket <= 9) return 1; // ~11km
    if (bucket <= 11) return 2; // ~1.1km
    return 3; // ~110m
  }

  static String _q(double value, int decimals) =>
      value.toStringAsFixed(decimals);

  static String _filtersKeyOrEmpty(String? filtersKey) {
    final key = (filtersKey ?? '').trim();
    return key.isEmpty ? '-' : key;
  }

  @visibleForTesting
  static String buildRadiusQueryKey({
    required LatLng center,
    required double radiusKm,
    required int limit,
    int? zoomBucket,
    String? filtersKey,
  }) {
    final decimals = _decimalsForZoomBucket(zoomBucket);
    final fKey = _filtersKeyOrEmpty(filtersKey);
    final radiusKey = radiusKm.toStringAsFixed(2);
    return [
      'r',
      'zb=${zoomBucket ?? '-'}',
      'lim=$limit',
      'f=$fKey',
      'lat=${_q(center.latitude, decimals)}',
      'lng=${_q(center.longitude, decimals)}',
      'rad=$radiusKey',
    ].join('|');
  }

  @visibleForTesting
  static String buildBoundsQueryKey({
    required GeoBounds bounds,
    required int limit,
    int? zoomBucket,
    String? filtersKey,
  }) {
    final decimals = _decimalsForZoomBucket(zoomBucket);
    final fKey = _filtersKeyOrEmpty(filtersKey);
    final crossesDateline = bounds.crossesDateline;
    return [
      'b',
      'zb=${zoomBucket ?? '-'}',
      'lim=$limit',
      'f=$fKey',
      'xdl=${crossesDateline ? '1' : '0'}',
      's=${_q(bounds.south, decimals)}',
      'n=${_q(bounds.north, decimals)}',
      'w=${_q(bounds.west, decimals)}',
      'e=${_q(bounds.east, decimals)}',
    ].join('|');
  }

  static String _buildBoundsCoverageSignature({
    required int limit,
    int? zoomBucket,
    String? filtersKey,
  }) {
    // The detail endpoint receives a rectangle and a limit, never a zoom.
    // Only complete responses enter this cache. Standard detail viewports
    // can therefore reuse a containing area even when the camera crosses a
    // zoom boundary. Keep overview, custom limits and filters separate.
    if (zoomBucket != null &&
        zoomBucket >= 13 &&
        limit == MapViewportUtils.markerLimitForZoomBucket(zoomBucket)) {
      return 'detail-coverage|f=${_filtersKeyOrEmpty(filtersKey)}';
    }
    return [
      'b-coverage',
      'zb=${zoomBucket ?? '-'}',
      'lim=$limit',
      'f=${_filtersKeyOrEmpty(filtersKey)}',
    ].join('|');
  }

  _MarkerCacheEntry? _touchCacheEntry(String key) {
    final entry = _queryCache.remove(key);
    if (entry == null) return null;
    _queryCache[key] = entry;
    return entry;
  }

  List<ArtMarker>? _getFreshCachedMarkers(String key, Duration ttl) {
    final entry = _touchCacheEntry(key);
    if (entry == null) return null;
    if (DateTime.now().difference(entry.fetchedAt) > ttl) {
      _queryCache.remove(key);
      return null;
    }
    return entry.markers;
  }

  List<ArtMarker>? _peekCachedMarkers(String key) => _queryCache[key]?.markers;

  void _putCacheEntry(String key, List<ArtMarker> markers) {
    _queryCache.remove(key);
    _queryCache[key] = _MarkerCacheEntry(
      markers: List<ArtMarker>.unmodifiable(markers),
      fetchedAt: DateTime.now(),
    );
    while (_queryCache.length > _maxQueryCacheEntries) {
      _queryCache.remove(_queryCache.keys.first);
    }
  }

  bool _overlap(GeoBounds a, GeoBounds b) {
    if (a.north < b.south || b.north < a.south) return false;
    if (a.crossesDateline || b.crossesDateline) return true;
    return a.west <= b.east && b.west <= a.east;
  }

  /// Replace only the intersection of two complete public responses. An
  /// omission inside the newer rectangle is authoritative, even on a later
  /// pan to a wider view. The outer rectangle keeps its original expiry.
  List<ArtMarker> _replaceIntersection(
    GeoBounds area,
    List<ArtMarker> previous,
    _BoundsCoverageEntry newer,
  ) {
    final ids = newer.markers.map((m) => m.id).toSet();
    return List<ArtMarker>.unmodifiable([
      for (final m in previous)
        if (!ids.contains(m.id) && !_boundsContains(newer.bounds, m.position))
          m,
      for (final m in newer.markers)
        if (_boundsContains(area, m.position)) m,
    ]);
  }

  // A capped response cannot prove which pins still exist. Ignore any
  // older in-flight writes, including a warm request that finishes later.
  int _lastIncompleteSequence = 0;

  void _discardIncompleteOverlap(GeoBounds bounds, int sequence) {
    if (sequence > _lastIncompleteSequence) _lastIncompleteSequence = sequence;
    _boundsCoverageCache.removeWhere((_, entry) =>
        entry.requestSequence < sequence && _overlap(entry.bounds, bounds));
  }

  void _putBoundsCoverageEntry({
    required GeoBounds bounds,
    required String signature,
    required List<ArtMarker> markers,
    required int requestSequence,
    DateTime? fetchedAt,
  }) {
    if (requestSequence < _lastIncompleteSequence) return;
    final key = _boundsCoverageKey(bounds, signature);
    final existing = _boundsCoverageCache[key];
    if (existing != null && existing.requestSequence > requestSequence) return;
    _boundsCoverageCache.remove(key);
    // Warm-up and foreground reads can complete out of order.
    final later = _boundsCoverageCache.values
        .where((entry) =>
            entry.requestSequence > requestSequence &&
            _overlap(entry.bounds, bounds))
        .toList()
      ..sort((a, b) => a.requestSequence.compareTo(b.requestSequence));
    for (final entry in later) {
      markers = _replaceIntersection(bounds, markers, entry);
    }
    final fresh = _BoundsCoverageEntry(
      bounds: bounds,
      signature: signature,
      markers: List<ArtMarker>.unmodifiable(markers),
      fetchedAt: fetchedAt ?? DateTime.now(),
      requestSequence: requestSequence,
    );
    _boundsCoverageCache.updateAll((_, entry) {
      if (entry.requestSequence >= requestSequence ||
          !_overlap(entry.bounds, bounds)) {
        return entry;
      }
      return _BoundsCoverageEntry(
        bounds: entry.bounds,
        signature: entry.signature,
        markers: _replaceIntersection(entry.bounds, entry.markers, fresh),
        fetchedAt: entry.fetchedAt,
        requestSequence: entry.requestSequence,
      );
    });
    _boundsCoverageCache[key] = fresh;
    while (_boundsCoverageCache.length > _maxBoundsCoverageEntries) {
      _boundsCoverageCache.remove(_boundsCoverageCache.keys.first);
    }
  }

  static String _boundsCoverageKey(GeoBounds bounds, String signature) {
    return '$signature|s=${bounds.south}|n=${bounds.north}|w=${bounds.west}|e=${bounds.east}';
  }

  bool _boundsContainsBounds(GeoBounds outer, GeoBounds inner) {
    if (inner.south < outer.south || inner.north > outer.north) return false;
    if (!outer.crossesDateline && inner.crossesDateline) return false;
    if (outer.crossesDateline && !inner.crossesDateline) {
      return inner.west >= outer.west || inner.east <= outer.east;
    }
    return inner.west >= outer.west && inner.east <= outer.east;
  }

  /// Give MapLibre a small return margin without changing the query or the
  /// list shown in Nearby. Filters run over this list before drawing. Never
  /// fill an absence inside the latest viewport with an older observation.
  List<ArtMarker> forViewportPaint(
    List<ArtMarker> active, {
    ArtMarker? selected,
    required GeoBounds? bounds,
    required int? zoomBucket,
    required int? limit,
    required String? filtersKey,
  }) {
    if (PublicFallbackService().isIpfsFallbackMode ||
        _boundsCoverageCache.isEmpty ||
        (bounds == null && selected == null)) {
      return active;
    }
    final now = DateTime.now();
    final entries = _boundsCoverageCache.values
        .where((entry) => now.difference(entry.fetchedAt) <= _boundsCacheTtl)
        .toList()
      ..sort((a, b) => b.requestSequence.compareTo(a.requestSequence));
    if (entries.isEmpty) return active;
    final seen = active.map((marker) => marker.id).toSet();
    final buffered = <ArtMarker>[];

    // A pin tapped in the margin can be selected before the foreground
    // request completes. Only that pin may cross filter signatures. Consult
    // the latest complete read, never the controller's potentially stale copy.
    if (selected != null &&
        !seen.contains(selected.id) &&
        !_deletedMarkerIds.contains(selected.id)) {
      for (final entry in entries) {
        if (!_boundsContains(entry.bounds, selected.position)) continue;
        final pin = entry.markers.where((m) => m.id == selected.id).firstOrNull;
        if (pin != null && pin.isPublic && pin.isActive) {
          seen.add(pin.id);
          buffered.add(pin);
        }
        break;
      }
    }

    // Switching to Near me clears viewport bounds before the new request.
    // Keep only the explicit selection, never bring the old area with it.
    if (bounds == null ||
        zoomBucket == null ||
        zoomBucket < 13 ||
        limit == null ||
        bounds.crossesDateline) {
      return buffered.isEmpty ? active : [...active, ...buffered];
    }
    final signature = _buildBoundsCoverageSignature(
      limit: limit,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
    );
    final margin = MapViewportUtils.expandBounds(bounds, .6);
    final covered = <GeoBounds>[bounds];
    for (final entry in entries) {
      if (entry.signature != signature) continue;
      for (final marker in entry.markers) {
        if (!seen.add(marker.id) ||
            !marker.isPublic ||
            !marker.isActive ||
            !_boundsContains(margin, marker.position) ||
            covered.any((area) => _boundsContains(area, marker.position))) {
          continue;
        }
        buffered.add(marker);
        if (buffered.length >= 256) return [...active, ...buffered];
      }
      covered.add(entry.bounds);
    }
    return buffered.isEmpty ? active : [...active, ...buffered];
  }

  List<ArtMarker> _markersInBounds(
    List<ArtMarker> markers,
    GeoBounds bounds,
  ) {
    return markers
        .where((marker) => _boundsContains(bounds, marker.position))
        .toList(growable: false);
  }

  _BoundsCoverageEntry? _freshCoverageEntry({
    required GeoBounds bounds,
    required String signature,
    required int limit,
  }) {
    final now = DateTime.now();
    _BoundsCoverageEntry? best;
    String? bestKey;
    for (final key in _boundsCoverageCache.keys.toList()) {
      final entry = _boundsCoverageCache[key];
      if (entry == null || entry.signature != signature) continue;
      if (now.difference(entry.fetchedAt) > _boundsCacheTtl) {
        _boundsCoverageCache.remove(key);
        continue;
      }
      if (!_boundsContainsBounds(entry.bounds, bounds)) continue;
      // A dense result from a higher zoom may exceed this view's budget.
      if (entry.markers.length >= limit &&
          entry.markers
                  .where((m) => _boundsContains(bounds, m.position))
                  .take(limit)
                  .length >=
              limit) {
        continue;
      }
      if (best == null || entry.requestSequence > best.requestSequence) {
        best = entry;
        bestKey = key;
      }
    }
    if (best != null && bestKey != null) {
      _boundsCoverageCache.remove(bestKey);
      _boundsCoverageCache[bestKey] = best;
    }
    return best;
  }

  Future<_MarkerResponse> _dedupeInFlight(
    String key,
    Future<_MarkerResponse> Function() task,
  ) {
    final existing = _inFlightByKey[key];
    if (existing != null) {
      _debugInFlightDedupes += 1;
      return existing;
    }

    late final Future<_MarkerResponse> future;
    future = task().whenComplete(() {
      if (identical(_inFlightByKey[key], future)) _inFlightByKey.remove(key);
    });
    _inFlightByKey[key] = future;
    return future;
  }

  bool _boundsContains(GeoBounds bounds, LatLng point) {
    final south = bounds.south;
    final north = bounds.north;
    final west = bounds.west;
    final east = bounds.east;

    if (point.latitude < south || point.latitude > north) return false;

    // Dateline-crossing support: when west > east, the bounds wrap around.
    if (west <= east) {
      return point.longitude >= west && point.longitude <= east;
    }
    return point.longitude >= west || point.longitude <= east;
  }

  static int _effectiveServerLimit(int requestedLimit) =>
      requestedLimit.clamp(1, 5000).toInt();

  List<ArtMarker> _reconcileFetchedMarkers(
    List<ArtMarker> markers, {
    GeoBounds? bounds,
    LatLng? center,
    double? radiusKm,
  }) {
    final now = DateTime.now();
    for (final id in _markerUpdateTimes.keys.toList(growable: false)) {
      final updatedAt = _markerUpdateTimes[id];
      if (updatedAt == null || now.difference(updatedAt) > _markerUpdateTtl) {
        _markerUpdateTimes.remove(id);
        _markerUpdates.remove(id);
      }
    }
    for (final id in _deletedMarkerTimes.keys.toList(growable: false)) {
      final deletedAt = _deletedMarkerTimes[id];
      if (deletedAt == null || now.difference(deletedAt) > _markerUpdateTtl) {
        _deletedMarkerTimes.remove(id);
        _deletedMarkerIds.remove(id);
      }
    }
    final seen = <String>{};
    final reconciled = <ArtMarker>[];
    for (final raw in markers) {
      if (_deletedMarkerIds.contains(raw.id)) continue;
      final marker = _markerUpdates[raw.id] ?? raw;
      if (!marker.isPublic ||
          !marker.isActive ||
          !_isValidPosition(marker.position)) {
        continue;
      }
      if (bounds != null && !_boundsContains(bounds, marker.position)) continue;
      if (center != null &&
          radiusKm != null &&
          _distance.as(LengthUnit.Kilometer, center, marker.position) >
              radiusKm) {
        continue;
      }
      if (seen.add(marker.id)) reconciled.add(marker);
    }
    return reconciled;
  }

  Future<List<ArtMarker>> _loadMarkersInternal({
    required String key,
    required Duration ttl,
    required bool forceRefresh,
    required Future<List<ArtMarker>> Function() fetcher,
    required VoidCallback? onFailure,
    required void Function(List<ArtMarker> markers) onCacheHit,
    required void Function(List<ArtMarker> markers) onSuccess,
    List<ArtMarker> Function(List<ArtMarker> markers)? reconcile,
    bool Function(int rawCount)? isComplete,
    VoidCallback? onIncomplete,
  }) async {
    _syncAccountCacheScope();
    final scope = AccountCacheScope.capture();
    final cacheKey = '${_scopeKey(scope)}:$key';

    // Marker snapshots are intentionally empty in this mode, so bypass live
    // radius/bounds caches as well.
    if (PublicFallbackService().isIpfsFallbackMode) {
      return const <ArtMarker>[];
    }

    if (_rateLimitUntil != null && DateTime.now().isBefore(_rateLimitUntil!)) {
      onFailure?.call();
      final cached = _peekCachedMarkers(cacheKey) ?? _cachedMarkers;
      return _filterValidMarkers(cached);
    }

    if (!forceRefresh) {
      final cached = _getFreshCachedMarkers(cacheKey, ttl);
      if (cached != null) {
        _debugCacheHits += 1;
        _cachedMarkers
          ..clear()
          ..addAll(cached);
        onCacheHit(cached);
        return _filterValidMarkers(cached);
      }
    }

    final requestMutationGeneration = _mutationGeneration;
    final result = await _dedupeInFlight(cacheKey, () async {
      try {
        final markers = await fetcher();
        if (!scope.isCurrent) {
          return (markers: const <ArtMarker>[], failed: false);
        }
        if (PublicFallbackService().isIpfsFallbackMode) {
          return (markers: const <ArtMarker>[], failed: false);
        }

        _rateLimitUntil = null;
        final filtered =
            reconcile?.call(markers) ?? _filterValidMarkers(markers);
        final complete = isComplete?.call(markers.length) ?? true;
        final currentGeneration =
            requestMutationGeneration == _mutationGeneration;
        if (currentGeneration) {
          _cachedMarkers
            ..clear()
            ..addAll(filtered);
          if (complete) {
            // Bounds have one spatial cache. Keeping a second, quantised
            // copy here could resurrect an omission in a newer rectangle.
            if (isComplete == null) _putCacheEntry(cacheKey, filtered);
            onSuccess(filtered);
          } else {
            onIncomplete?.call();
            onCacheHit(filtered);
          }
        }
        return (markers: filtered, failed: false);
      } catch (e) {
        if (!scope.isCurrent) {
          return (markers: const <ArtMarker>[], failed: false);
        }
        if (PublicFallbackService().isIpfsFallbackMode) {
          return (markers: const <ArtMarker>[], failed: true);
        }
        final message = e.toString().toLowerCase();
        if (message.contains('rate limit') ||
            message.contains('429') ||
            message.contains('too many')) {
          _rateLimitUntil = DateTime.now().add(_rateLimitBackoff);
        }
        final cached = _peekCachedMarkers(cacheKey) ?? _cachedMarkers;
        return (markers: _filterValidMarkers(cached), failed: true);
      }
    });
    if (!scope.isCurrent) return const <ArtMarker>[];
    if (requestMutationGeneration != _mutationGeneration) {
      if (requestMutationGeneration < _lastClearGeneration) {
        return const <ArtMarker>[];
      }
      return reconcile?.call(result.markers) ??
          _filterValidMarkers(result.markers);
    }
    if (result.failed) onFailure?.call();
    return result.markers;
  }

  Future<List<ArtMarker>> loadMarkers({
    required LatLng center,
    double radiusKm = 5.0,
    int? limit,
    bool forceRefresh = false,
    int? zoomBucket,
    String? filtersKey,
    VoidCallback? onFailure,
  }) async {
    _syncAccountCacheScope();
    _debugLoadCalls += 1;
    _ensureSocketBridge();

    final requestedLimit = limit ?? 100;
    final key = buildRadiusQueryKey(
      center: center,
      radiusKm: radiusKm,
      limit: requestedLimit,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
    );

    return _loadMarkersInternal(
      key: key,
      ttl: _radiusCacheTtl,
      onFailure: onFailure,
      forceRefresh: forceRefresh,
      fetcher: () => _backendApi.getNearbyArtMarkers(
        latitude: center.latitude,
        longitude: center.longitude,
        radiusKm: radiusKm,
        limit: requestedLimit,
        // The snapshot holds no markers: its empty answer is not a read.
        allowSnapshot: false,
      ),
      reconcile: (markers) => _reconcileFetchedMarkers(
        markers,
        center: center,
        radiusKm: radiusKm,
      ),
      onCacheHit: (_) {
        _lastQueryCenter = center;
        _lastQueryRadiusKm = radiusKm;
        _lastQueryBounds = null;
        _lastQueryWasBounds = false;
      },
      onSuccess: (_) {
        _lastQueryCenter = center;
        _lastQueryRadiusKm = radiusKm;
        _lastQueryBounds = null;
        _lastQueryWasBounds = false;
      },
    );
  }

  Future<List<ArtMarker>> loadMarkersInBounds({
    required LatLng center,
    required GeoBounds bounds,
    int? limit,
    bool forceRefresh = false,
    int? zoomBucket,
    String? filtersKey,
    VoidCallback? onFailure,
  }) async {
    _syncAccountCacheScope();
    _debugLoadCalls += 1;
    _ensureSocketBridge();

    final requestedLimit = limit ?? 100;
    final effectiveLimit = _effectiveServerLimit(requestedLimit);
    final key = buildBoundsQueryKey(
      bounds: bounds,
      limit: requestedLimit,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
    );
    final coverageSignature = _buildBoundsCoverageSignature(
      limit: requestedLimit,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
    );
    final requestSequence = ++_boundsRequestSequence;

    // A prior viewport may cover this one even when the rounded query key is
    // different. Return only the requested area so filters and renderer
    // semantics stay identical to a backend bounds response.
    if (!forceRefresh && !PublicFallbackService().isIpfsFallbackMode) {
      final coverage = _freshCoverageEntry(
        bounds: bounds,
        signature: coverageSignature,
        limit: effectiveLimit,
      );
      if (coverage != null) {
        final visible = _markersInBounds(coverage.markers, bounds);
        _debugCacheHits += 1;
        _cachedMarkers
          ..clear()
          ..addAll(visible);
        _lastQueryCenter = center;
        _lastQueryBounds = bounds;
        _lastQueryWasBounds = true;
        return visible;
      }
    }

    return _loadMarkersInternal(
      key: key,
      ttl: _boundsCacheTtl,
      onFailure: onFailure,
      forceRefresh: forceRefresh,
      reconcile: (markers) => _reconcileFetchedMarkers(
        markers,
        bounds: bounds,
      ),
      isComplete: (rawCount) => rawCount < effectiveLimit,
      onIncomplete: () => _discardIncompleteOverlap(bounds, requestSequence),
      fetcher: () => _backendApi.getArtMarkersInBounds(
        latitude: center.latitude,
        longitude: center.longitude,
        minLat: bounds.south,
        maxLat: bounds.north,
        minLng: bounds.west,
        maxLng: bounds.east,
        limit: requestedLimit,
        allowSnapshot: false,
      ),
      onCacheHit: (_) {
        _lastQueryCenter = center;
        _lastQueryBounds = bounds;
        _lastQueryWasBounds = true;
      },
      onSuccess: (markers) {
        _putBoundsCoverageEntry(
          bounds: bounds,
          signature: coverageSignature,
          markers: markers,
          requestSequence: requestSequence,
        );
        _lastQueryCenter = center;
        _lastQueryBounds = bounds;
        _lastQueryWasBounds = true;
      },
    );
  }

  /// Warms one bounded ring around a settled viewport without changing the
  /// active query state. Screens may call this after the first visible read;
  /// it is intentionally explicit so boot performs no additional request.
  ///
  /// The ring is capped by [MapViewportUtils.expandBounds] and shares the
  /// visible request's coverage policy. A later pan inside it
  /// is served from the coverage cache and returns only that viewport's
  /// markers.
  Future<void> prefetchAdjacentBounds({
    required GeoBounds bounds,
    int? limit,
    int? zoomBucket,
    String? filtersKey,
    double paddingFraction = 0.30,
  }) async {
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (_rateLimitUntil != null && DateTime.now().isBefore(_rateLimitUntil!)) {
      return;
    }
    final requestedLimit = limit ?? 100;
    final effectiveLimit = _effectiveServerLimit(requestedLimit);
    final expanded = MapViewportUtils.expandBounds(
      bounds,
      paddingFraction.clamp(0.0, 0.45).toDouble(),
    );
    if (expanded == bounds) return;
    final signature = _buildBoundsCoverageSignature(
      limit: requestedLimit,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
    );
    final requestMutationGeneration = _mutationGeneration;
    final requestSequence = ++_boundsRequestSequence;
    if (_freshCoverageEntry(
            bounds: expanded, signature: signature, limit: effectiveLimit) !=
        null) {
      return;
    }
    final key = buildBoundsQueryKey(
      bounds: expanded,
      limit: requestedLimit,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
    );
    await _dedupeInFlight('warm|$key', () async {
      try {
        final markers = await _backendApi.getArtMarkersInBounds(
          latitude: (expanded.south + expanded.north) / 2,
          longitude: expanded.crossesDateline
              ? expanded.west
              : (expanded.west + expanded.east) / 2,
          minLat: expanded.south,
          maxLat: expanded.north,
          minLng: expanded.west,
          maxLng: expanded.east,
          limit: requestedLimit,
          allowSnapshot: false,
        );
        if (PublicFallbackService().isIpfsFallbackMode) {
          return (markers: const <ArtMarker>[], failed: false);
        }
        _rateLimitUntil = null;
        final filtered = _reconcileFetchedMarkers(
          markers,
          bounds: expanded,
        );
        if (requestMutationGeneration == _mutationGeneration &&
            markers.length < effectiveLimit) {
          _putBoundsCoverageEntry(
            bounds: expanded,
            signature: signature,
            markers: filtered,
            requestSequence: requestSequence,
          );
        } else if (requestMutationGeneration == _mutationGeneration) {
          _discardIncompleteOverlap(expanded, requestSequence);
        }
        return (markers: filtered, failed: false);
      } catch (error) {
        final message = error.toString().toLowerCase();
        if (message.contains('rate limit') ||
            message.contains('429') ||
            message.contains('too many')) {
          _rateLimitUntil = DateTime.now().add(_rateLimitBackoff);
        }
        return (markers: const <ArtMarker>[], failed: true);
      }
    });
  }

  /// The low-zoom overview of [bounds] at [zoom]: exact aggregate nodes instead
  /// of nearest-first detailed markers. Throws when the endpoint is unavailable;
  /// the caller falls back to [loadMarkersInBounds].
  Future<MapMarkerOverview> loadMarkerOverview({
    required GeoBounds bounds,
    required double zoom,
  }) {
    return _backendApi.getMarkerOverview(
      minLat: bounds.south,
      maxLat: bounds.north,
      minLng: bounds.west,
      maxLng: bounds.east,
      zoom: zoom,
    );
  }

  double get lastQueryRadiusKm => _lastQueryRadiusKm;

  void clearCache() {
    _mutationGeneration += 1;
    _lastClearGeneration = _mutationGeneration;
    _cachedMarkers.clear();
    _queryCache.clear();
    _boundsCoverageCache.clear();
    _inFlightByKey.clear();
    _lastQueryCenter = null;
    _lastQueryBounds = null;
    _lastQueryWasBounds = false;
    _deletedMarkerIds.clear();
    _deletedMarkerTimes.clear();
    _markerUpdates.clear();
    _markerUpdateTimes.clear();
  }

  /// Fetch markers from the backend using geospatial filters.
  Future<List<ArtMarker>> fetchMarkers({
    double? latitude,
    double? longitude,
    double? radiusKm,
  }) async {
    try {
      if (latitude == null || longitude == null) return const <ArtMarker>[];
      final scope = AccountCacheScope.capture();
      final markers = await _backendApi.getNearbyArtMarkers(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm ?? 5,
      );
      return scope.isCurrent ? markers : const <ArtMarker>[];
    } catch (e) {
      _log('MapMarkerService: fetchMarkers failed: $e');
    }
    return const <ArtMarker>[];
  }

  /// Create or update an art marker record in the backend.
  Future<ArtMarker?> saveMarker(ArtMarker marker) async {
    try {
      String? normalizeModelCid(String? cid) {
        final raw = (cid ?? '').trim();
        if (raw.isEmpty) return null;
        final lower = raw.toLowerCase();
        final isCidV0 = lower.startsWith('qm') && raw.length >= 46;
        if (isCidV0) return raw;
        return null;
      }

      String? resolveModelUrl(String? url) {
        final raw = (url ?? '').trim();
        if (raw.isEmpty) return null;
        return StorageConfig.resolveUrl(raw) ?? raw;
      }

      final normalizedCid = normalizeModelCid(marker.modelCID);
      final resolvedUrl = resolveModelUrl(marker.modelURL);
      final hasCid = (normalizedCid ?? '').trim().isNotEmpty;
      final hasUrl = (resolvedUrl ?? '').trim().isNotEmpty;
      final storageProvider = hasCid && hasUrl
          ? StorageProvider.hybrid
          : hasCid
              ? StorageProvider.ipfs
              : StorageProvider.http;

      final payload = <String, dynamic>{
        'name': marker.name,
        'description': marker.description,
        'category': marker.category,
        'markerType': marker.type.name,
        // Backend DB constraint expects marker_type in {geolocation,image,qr,nfc}.
        'type': 'geolocation',
        'latitude': marker.position.latitude,
        'longitude': marker.position.longitude,
        if ((marker.artworkId ?? '').trim().isNotEmpty)
          'artworkId': marker.artworkId,
        if (normalizedCid != null) 'modelCID': normalizedCid,
        if (resolvedUrl != null) 'modelURL': resolvedUrl,
        'storageProvider': storageProvider.name,
        'scale': marker.scale,
        'rotation': marker.rotation,
        'enableAnimation': marker.enableAnimation,
        'enableInteraction': marker.enableInteraction,
        'metadata': marker.metadata ?? {},
        'tags': marker.tags,
        'activationRadius': marker.activationRadius,
        'requiresProximity': marker.requiresProximity,
        'isPublic': marker.isPublic,
        'isActive': marker.isActive,
      };

      final hasId = marker.id.toString().trim().isNotEmpty;
      final isTemporaryId = marker.id.startsWith('marker_');
      if (!hasId || isTemporaryId) {
        final created = await _backendApi.createArtMarkerRecord(payload);
        return created;
      }

      final saved = await _backendApi.updateArtMarkerRecord(marker.id, payload);
      return saved ?? marker;
    } catch (e) {
      _log('MapMarkerService: saveMarker failed: $e');
    }
    return null;
  }

  void notifyMarkerDeleted(String markerId) {
    _syncAccountCacheScope();
    final id = markerId.trim();
    if (id.isEmpty) return;
    _mutationGeneration += 1;
    _deletedMarkerIds.add(id);
    _deletedMarkerTimes[id] = DateTime.now();
    while (_deletedMarkerTimes.length > 256) {
      final oldest = _deletedMarkerTimes.keys.first;
      _deletedMarkerTimes.remove(oldest);
      _deletedMarkerIds.remove(oldest);
    }
    _markerUpdates.remove(id);
    _markerUpdateTimes.remove(id);
    _cachedMarkers.removeWhere((m) => m.id == id);
    for (final key in _queryCache.keys.toList(growable: false)) {
      final entry = _queryCache[key];
      if (entry == null) continue;
      if (entry.markers.any((m) => m.id == id)) _queryCache.remove(key);
    }
    for (final key in _boundsCoverageCache.keys.toList(growable: false)) {
      final entry = _boundsCoverageCache[key];
      if (entry == null) continue;
      if (entry.markers.any((m) => m.id == id)) {
        _boundsCoverageCache.remove(key);
      }
    }
    _markerDeletedController.add(id);
  }

  void notifyMarkerUpserted(ArtMarker marker) {
    _syncAccountCacheScope();
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!marker.isPublic ||
        !marker.isActive ||
        !_isValidPosition(marker.position)) {
      notifyMarkerDeleted(marker.id);
      return;
    }
    _mutationGeneration += 1;
    _deletedMarkerIds.remove(marker.id);
    _deletedMarkerTimes.remove(marker.id);
    _markerUpdates[marker.id] = marker;
    _markerUpdateTimes[marker.id] = DateTime.now();
    while (_markerUpdates.length > 256) {
      final oldest = _markerUpdates.keys.first;
      _markerUpdates.remove(oldest);
      _markerUpdateTimes.remove(oldest);
    }

    final shouldKeep = (_lastQueryWasBounds
        ? (_lastQueryBounds != null &&
            _boundsContains(_lastQueryBounds!, marker.position))
        : (_lastQueryCenter != null &&
            _distance.as(
                    LengthUnit.Kilometer, _lastQueryCenter!, marker.position) <=
                _lastQueryRadiusKm + 0.5));

    final existingIndex = _cachedMarkers.indexWhere((m) => m.id == marker.id);
    if (shouldKeep && existingIndex >= 0) {
      _cachedMarkers[existingIndex] = marker;
    } else if (!shouldKeep && existingIndex >= 0) {
      _cachedMarkers.removeAt(existingIndex);
    }

    // Radius keys lack geometry. A new or moved pin can also invalidate
    // a previously empty destination. Requery instead of injecting socket
    // data into an unverified result.
    _queryCache.clear();
    _boundsCoverageCache.removeWhere((_, entry) =>
        _boundsContains(entry.bounds, marker.position) ||
        entry.markers.any((m) => m.id == marker.id));

    _markerStreamController.add(marker);
  }

  /// Stream for real-time marker creations broadcast by the backend via sockets.
  Stream<ArtMarker> get onMarkerCreated => _markerStreamController.stream;

  Stream<String> get onMarkerDeleted => _markerDeletedController.stream;

  /// Submissions sent without a marker coming back.
  final Set<String> _unansweredNonces = <String>{};

  Future<ArtMarker?> createMarker({
    required LatLng location,
    required String title,
    required String description,
    required ArtMarkerType type,
    String category = 'User Created',
    String? artworkId,
    Map<String, dynamic>? metadata,
    List<String> tags = const [],
    bool isPublic = true,
    double scale = 1.0,
    bool? isActive,
    bool? requiresProximity,
    double? activationRadius,
    String? modelCID,
    String? modelURL,
  }) async {
    _noteContributionStarted();
    // Known before the duplicate check: a second try finds its own marker.
    String? clientNonce = metadata?['clientNonce']?.toString().trim();
    Map<String, dynamic>? payload;
    var repeated = false;

    // A repeated submission is answered with the marker its first try wrote.
    // Options changed in between are saved before it counts as created.
    Future<ArtMarker> publish(ArtMarker marker) async {
      var created = marker;
      final sent = payload;
      if (repeated && sent != null) {
        final wanted = marker.copyWith(
          type: type,
          artworkId: (artworkId ?? '').trim().isEmpty ? null : artworkId,
          isPublic: isPublic,
          isActive: isActive,
          requiresProximity: requiresProximity,
          activationRadius: activationRadius,
        );
        if (wanted.type != marker.type ||
            wanted.artworkId != marker.artworkId ||
            wanted.isPublic != marker.isPublic ||
            wanted.isActive != marker.isActive ||
            wanted.requiresProximity != marker.requiresProximity ||
            wanted.activationRadius != marker.activationRadius) {
          // Title and text are the same as before and may have been tidied.
          created = await _backendApi.updateArtMarkerRecord(marker.id, {
                for (final key in const [
                  'type',
                  'markerType',
                  'artworkId',
                  'metadata',
                  'isPublic',
                  'isActive',
                  'requiresProximity',
                  'activationRadius',
                ])
                  if (sent.containsKey(key)) key: sent[key],
              }) ??
              (throw StateError('Changed options were not confirmed'));
        }
      }
      _unansweredNonces.remove(clientNonce);
      _cachedMarkers.removeWhere((m) => m.id == created.id);
      _cachedMarkers.add(created);
      notifyMarkerUpserted(created);
      unawaited(_trackStreetArtAchievements(created));
      _noteContributionPublished();
      return created;
    }

    Future<ArtMarker?> recover(String nonce) async {
      for (final marker in await _backendApi.getMyArtMarkers()) {
        if ((marker.metadata?['clientNonce'] ?? '').toString() == nonce) {
          _log('MapMarkerService: recovered created marker ${marker.id}');
          return publish(marker);
        }
      }
      return null;
    }

    try {
      String? normalizeModelCid(String? cid) {
        final raw = (cid ?? '').trim();
        if (raw.isEmpty) return null;
        final lower = raw.toLowerCase();
        final isCidV0 = lower.startsWith('qm') && raw.length >= 46;
        if (isCidV0) return raw;
        return null;
      }

      final normalizedCid = normalizeModelCid(modelCID);
      final resolvedUrl = (modelURL ?? '').trim().isEmpty
          ? null
          : (StorageConfig.resolveUrl(modelURL) ?? modelURL);
      final hasCid = (normalizedCid ?? '').trim().isNotEmpty;
      final hasUrl = (resolvedUrl ?? '').trim().isNotEmpty;
      final storageProvider = hasCid && hasUrl
          ? StorageProvider.hybrid
          : hasCid
              ? StorageProvider.ipfs
              : StorageProvider.http;

      final mergedMetadata = <String, dynamic>{
        'source': 'user_created',
        'createdFrom': 'map_marker_service',
        'visibility': isPublic ? 'public' : 'private',
        if (metadata != null) ...metadata,
      };
      clientNonce = mergedMetadata['clientNonce']?.toString().trim();
      if (clientNonce != null && clientNonce.isEmpty) clientNonce = null;
      clientNonce ??= TelemetryUuid.v4();
      mergedMetadata['clientNonce'] = clientNonce;
      mergedMetadata.putIfAbsent(
        'clientCreatedAtMs',
        () => DateTime.now().millisecondsSinceEpoch,
      );

      final body = <String, dynamic>{
        'name': title,
        'description': description,
        'category': category,
        'markerType': type.name,
        'type': 'geolocation',
        'latitude': location.latitude,
        'longitude': location.longitude,
        if ((artworkId ?? '').trim().isNotEmpty) 'artworkId': artworkId,
        if (normalizedCid != null) 'modelCID': normalizedCid,
        if (resolvedUrl != null) 'modelURL': resolvedUrl,
        'storageProvider': storageProvider.name,
        'scale': scale,
        'metadata': mergedMetadata,
        if (tags.isNotEmpty) 'tags': tags,
        'isPublic': isPublic,
        if (isActive != null) 'isActive': isActive,
        if (requiresProximity != null) 'requiresProximity': requiresProximity,
        if (activationRadius != null) 'activationRadius': activationRadius,
      };

      payload = body;
      repeated = !_unansweredNonces.add(clientNonce);

      final normalizedArtworkId = artworkId?.trim() ?? '';
      if (normalizedArtworkId.isNotEmpty) {
        final alreadyHasMarker = _cachedMarkers.any(
          (marker) => (marker.artworkId ?? '').trim() == normalizedArtworkId,
        );
        if (alreadyHasMarker) {
          throw StateError(
            'Marker already exists for artwork $normalizedArtworkId',
          );
        }

        final nearby = await fetchMarkers(
          latitude: location.latitude,
          longitude: location.longitude,
          radiusKm: 25,
        );
        final remoteHasMarker = nearby.any(
          (marker) => (marker.artworkId ?? '').trim() == normalizedArtworkId,
        );
        if (remoteHasMarker) {
          throw StateError(
            'Marker already exists for artwork $normalizedArtworkId',
          );
        }
      }

      final created = await _backendApi.createArtMarkerRecord(body);
      if (created != null) return await publish(created);

      try {
        final recovered = await recover(clientNonce);
        if (recovered != null) return recovered;
      } catch (e) {
        _log('MapMarkerService: nonce recovery failed: $e');
      }
    } catch (e) {
      _log('MapMarkerService: Error creating marker - $e');
      final nonce = clientNonce;
      if (nonce != null && nonce.isNotEmpty) {
        try {
          final recovered = await recover(nonce);
          if (recovered != null) return recovered;
        } catch (e) {
          _log('MapMarkerService: nonce recovery after error failed: $e');
        }
      }
    }
    return null;
  }

  /// Marker contribution telemetry for the map-screen creation path.
  ///
  /// This service is the second of the two independent production entry points
  /// for marker creation: the map screens reach it through
  /// `KubusMapMarkerCreationCoordinator`, while the marker editor uses
  /// [MarkerManagementProvider] instead. Neither delegates to the other — each
  /// calls `BackendApiService.createArtMarkerRecord` itself — so both owning
  /// their telemetry yields exactly one event per created marker. If one is
  /// ever changed to wrap the other, the wrapper must stop emitting.
  ///
  /// The three published branches below (direct success, nonce recovery after a
  /// null response, nonce recovery after an error) are mutually exclusive
  /// returns, so a submission that the backend committed but that appeared to
  /// fail emits one submitted event, not zero and not two.
  void _noteContributionStarted() {
    unawaited(
      _telemetry
          .trackContributionStarted(type: ContributionType.marker)
          .catchError((_) {}),
    );
  }

  void _noteContributionPublished() {
    unawaited(
      _telemetry
          .trackSuccessfulContribution(ContributionType.marker)
          .catchError((_) {}),
    );
  }

  /// Map markers are metadata containers on the map; AR uploads are handled by
  /// [ARMarkerService]. This method is intentionally removed to prevent
  /// accidental model uploads through the map layer.

  void _ensureSocketBridge() {
    if (_socketRegistered) return;
    if (!_enableSocketBridge) return;
    _socketRegistered = true;
    // Connect is idempotent; if chat/notifications already connected this will be a no-op.
    unawaited(_socket.connect());
    _socket.addMarkerListener(_handleSocketMarker);
  }

  void _handleSocketMarker(Map<String, dynamic> payload) {
    try {
      if (PublicFallbackService().isIpfsFallbackMode) return;

      final event = payload['event']?.toString() ?? '';
      final deleted =
          payload['deleted'] == true || event == 'art-marker:deleted';
      if (deleted) {
        final id = (payload['id'] ?? payload['_id'] ?? '').toString();
        if (id.isEmpty) return;
        notifyMarkerDeleted(id);
        return;
      }

      final marker = _markerFromSocketPayload(payload);
      if (marker == null) return;
      notifyMarkerUpserted(marker);
    } catch (e) {
      _log('MapMarkerService: failed to handle socket marker: $e');
    }
  }

  @visibleForTesting
  void debugHandleSocketMarker(Map<String, dynamic> payload) =>
      _handleSocketMarker(payload);

  double _asDouble(dynamic value, [double fallback = 0]) {
    if (value is num) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null) return parsed;
    }
    return fallback;
  }

  List<ArtMarker> _filterValidMarkers(List<ArtMarker> markers) {
    return markers.where((m) => _isValidPosition(m.position)).toList();
  }

  bool _isValidPosition(LatLng position) {
    return position.latitude.abs() > 0.0001 ||
        position.longitude.abs() > 0.0001;
  }

  ArtMarker? _markerFromSocketPayload(Map<String, dynamic> json) {
    try {
      final metadata = _mergeSocketMarkerMetadata(json);
      final normalized = <String, dynamic>{
        'id': json['id'] ?? json['_id'] ?? '',
        'name': json['name'] ?? json['title'] ?? json['label'] ?? '',
        'description': json['description'] ?? json['summary'] ?? '',
        'latitude': _asDouble(
            json['latitude'] ?? json['lat'] ?? json['position']?['lat']),
        'longitude': _asDouble(
            json['longitude'] ?? json['lng'] ?? json['position']?['lng']),
        'artworkId': json['artworkId'] ?? json['artwork_id'],
        'modelCID': json['modelCID'] ?? json['model_cid'],
        'modelURL': json['modelURL'] ?? json['model_url'],
        'storageProvider':
            json['storageProvider'] ?? json['storage_provider'] ?? 'hybrid',
        'scale': _asDouble(json['scale'] ?? json['ar_scale'], 1.0),
        'rotation': json['rotation'] ??
            {
              'x': _asDouble(json['rotation_x'] ?? json['ar_rotation_x']),
              'y': _asDouble(json['rotation_y'] ?? json['ar_rotation_y']),
              'z': _asDouble(json['rotation_z'] ?? json['ar_rotation_z']),
            },
        'enableAnimation':
            json['enableAnimation'] ?? json['enable_animation'] ?? false,
        'animationName': json['animationName'] ?? json['animation_name'],
        'enablePhysics': json['enablePhysics'] ?? false,
        'enableInteraction':
            json['enableInteraction'] ?? json['enable_interaction'] ?? true,
        'metadata': metadata,
        'tags': json['tags'],
        'category':
            json['category'] ?? json['markerType'] ?? json['type'] ?? 'General',
        'createdAt': json['createdAt'] ??
            json['created_at'] ??
            DateTime.now().toIso8601String(),
        'createdBy': json['createdBy'] ??
            json['created_by'] ??
            json['ownerWalletAddress'] ??
            json['owner_wallet_address'] ??
            metadata?['ownerWalletAddress'] ??
            metadata?['owner_wallet_address'] ??
            'system',
        'ownerWalletAddress': json['ownerWalletAddress'] ??
            json['owner_wallet_address'] ??
            metadata?['ownerWalletAddress'] ??
            metadata?['owner_wallet_address'],
        'viewCount':
            json['viewCount'] ?? json['views'] ?? json['activation_count'] ?? 0,
        'interactionCount':
            json['interactionCount'] ?? json['interactions'] ?? 0,
        'activationRadius':
            json['activationRadius'] ?? json['activation_radius'] ?? 50.0,
        'requiresProximity':
            json['requiresProximity'] ?? json['requires_proximity'] ?? true,
        'isPublic': json['isPublic'] ?? json['is_public'] ?? true,
        'isActive': json['isActive'] ?? json['is_active'] ?? true,
        'markerType': json['markerType'] ?? json['type'],
      };
      return ArtMarker.fromMap(normalized);
    } catch (e) {
      _log('MapMarkerService: _markerFromSocketPayload failed: $e');
      return null;
    }
  }

  Map<String, dynamic>? _mergeSocketMarkerMetadata(Map<String, dynamic> json) {
    Map<String, dynamic>? metadata;

    void merge(dynamic source) {
      if (source is Map<String, dynamic>) {
        metadata ??= <String, dynamic>{};
        metadata!.addAll(source);
      } else if (source is Map) {
        metadata ??= <String, dynamic>{};
        metadata!.addAll(Map<String, dynamic>.from(source));
      }
    }

    merge(json['metadata']);
    merge(json['marker_data'] ?? json['markerData']);
    merge(json['meta']);

    final subjectType = json['subjectType'] ?? json['subject_type'];
    final subjectId = json['subjectId'] ?? json['subject_id'];
    final subjectTitle = json['subjectTitle'] ?? json['subject_title'];
    final subjectLabel = json['subjectLabel'] ?? json['subject_label'];
    final subjectCategory = json['subjectCategory'] ?? json['subject_category'];
    if (subjectType != null &&
        (metadata?['subjectType'] ?? metadata?['subject_type']) == null) {
      merge({'subjectType': subjectType});
    }
    if (subjectId != null &&
        (metadata?['subjectId'] ?? metadata?['subject_id']) == null) {
      merge({'subjectId': subjectId});
    }
    if (subjectTitle != null &&
        (metadata?['subjectTitle'] ?? metadata?['subject_title']) == null) {
      merge({'subjectTitle': subjectTitle});
    }
    if (subjectLabel != null &&
        (metadata?['subjectLabel'] ?? metadata?['subject_label']) == null) {
      merge({'subjectLabel': subjectLabel});
    }
    if (subjectCategory != null &&
        (metadata?['subjectCategory'] ?? metadata?['subject_category']) ==
            null) {
      merge({'subjectCategory': subjectCategory});
    }

    return metadata;
  }

  Future<void> _trackStreetArtAchievements(ArtMarker marker) async {
    try {
      await AchievementService().trackPublicStreetArtMarkerAdded(
        marker: marker,
        loadMyMarkers: _backendApi.getMyArtMarkers,
        userId: _backendApi.getCurrentAuthWalletAddress() ?? marker.createdBy,
      );
    } catch (e) {
      _log('MapMarkerService: street-art achievement tracking failed: $e');
    }
  }
}

@immutable
class MapMarkerServiceStats {
  const MapMarkerServiceStats({
    required this.loadCalls,
    required this.cacheHits,
    required this.inFlightDedupes,
  });

  final int loadCalls;
  final int cacheHits;
  final int inFlightDedupes;
}
