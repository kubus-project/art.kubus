import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../models/art_marker.dart';
import 'account_cache_store.dart';
import 'backend_api_service.dart';
import 'public_fallback_service.dart';

@immutable
class MapDataControllerStats {
  const MapDataControllerStats({
    required this.markerByIdCacheHits,
  });

  final int markerByIdCacheHits;
}

@immutable
class _MarkerByIdCacheEntry {
  const _MarkerByIdCacheEntry({
    required this.marker,
    required this.fetchedAt,
  });

  final ArtMarker? marker;
  final DateTime fetchedAt;
}

/// Map-focused data coordinator that dedupes in-flight requests and caches
/// low-churn reads used by both mobile and desktop map screens.
class MapDataController {
  MapDataController._internal();

  static final MapDataController _instance = MapDataController._internal();
  factory MapDataController() => _instance;

  final BackendApiService _backendApiService = BackendApiService();

  static const Duration _markerByIdTtl = Duration(minutes: 5);
  final Map<String, _MarkerByIdCacheEntry> _markerByIdCache =
      <String, _MarkerByIdCacheEntry>{};
  final Map<String, Future<ArtMarker?>> _inFlightMarkerById =
      <String, Future<ArtMarker?>>{};
  final Map<String, Future<List<ArtMarker>>> _inFlightMarkersByArtwork =
      <String, Future<List<ArtMarker>>>{};

  int _debugMarkerByIdCacheHits = 0;

  @visibleForTesting
  MapDataControllerStats get debugStats => MapDataControllerStats(
        markerByIdCacheHits: _debugMarkerByIdCacheHits,
      );

  /// Null when the marker is absent or its lookup failed. Public-entry direct
  /// targets use [getArtMarkerForDirectTarget] so a failure is not mistaken for
  /// a missing marker.
  Future<ArtMarker?> getArtMarkerById(String markerId) {
    return _loadArtMarkerById(markerId).catchError((Object e, StackTrace st) {
      // Best-effort: keep failures local and avoid poisoning caches.
      if (kDebugMode) {
        AppConfig.debugPrint(
            'MapDataController: getArtMarkerById($markerId) failed: $e');
        AppConfig.debugPrint('MapDataController: getArtMarkerById stack: $st');
      }
      return null;
    });
  }

  /// Throws when the lookup fails (rate limit, outage, transport), so the map
  /// target coordinator can report a transient failure instead of "not found".
  /// Resolves to null only when the marker does not exist.
  Future<ArtMarker?> getArtMarkerForDirectTarget(String markerId) =>
      _loadArtMarkerById(markerId, refresh: true);

  Future<ArtMarker?> _loadArtMarkerById(String markerId,
      {bool refresh = false}) {
    final id = markerId.trim();
    if (id.isEmpty) return Future<ArtMarker?>.value(null);
    final scope = AccountCacheScope.capture();
    final cacheKey =
        '${scope.account.length}:${scope.account}:${scope.generation}:$id';

    // Do not let an in-memory live result bypass the public fallback contract.
    if (PublicFallbackService().isIpfsFallbackMode) {
      return Future<ArtMarker?>.value(null);
    }

    if (refresh) _markerByIdCache.remove(cacheKey);
    final cached = _markerByIdCache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt) <= _markerByIdTtl) {
      _debugMarkerByIdCacheHits += 1;
      return Future<ArtMarker?>.value(cached.marker);
    }

    final inFlight = _inFlightMarkerById[cacheKey];
    if (inFlight != null) return inFlight;

    // A failed lookup throws and caches nothing (the cache is written only on
    // an answer).
    final future = _backendApiService.getArtMarkerOrThrow(id).then((marker) {
      if (!scope.isCurrent) {
        throw StateError('Authentication session changed');
      }
      if (PublicFallbackService().isIpfsFallbackMode) return null;
      _markerByIdCache[cacheKey] = _MarkerByIdCacheEntry(
        marker: marker,
        fetchedAt: DateTime.now(),
      );
      return marker;
    }).whenComplete(() {
      _inFlightMarkerById.remove(cacheKey);
    });

    _inFlightMarkerById[cacheKey] = future;
    return future;
  }

  /// Never resolve a deliberate artwork visit from an earlier location or
  /// publication state. Concurrent requests share the live read; a failed
  /// lookup throws.
  Future<List<ArtMarker>> getArtMarkersForDirectTarget(String artworkId) {
    final id = artworkId.trim();
    if (id.isEmpty) return Future<List<ArtMarker>>.value(const <ArtMarker>[]);
    final scope = AccountCacheScope.capture();
    final cacheKey =
        '${scope.account.length}:${scope.account}:${scope.generation}:$id';

    if (PublicFallbackService().isIpfsFallbackMode) {
      return Future.error(StateError('Live artwork markers unavailable'));
    }

    final inFlight = _inFlightMarkersByArtwork[cacheKey];
    if (inFlight != null) return inFlight;

    final future =
        _backendApiService.getArtMarkersByArtworkOrThrow(id).then((items) {
      if (!scope.isCurrent) {
        throw StateError('Authentication session changed');
      }
      if (PublicFallbackService().isIpfsFallbackMode) {
        throw StateError('Live artwork markers unavailable');
      }
      return List<ArtMarker>.unmodifiable(items);
    }).whenComplete(() {
      _inFlightMarkersByArtwork.remove(cacheKey);
    });

    _inFlightMarkersByArtwork[cacheKey] = future;
    return future;
  }

  @visibleForTesting
  void clearMarkerByIdCache() {
    _markerByIdCache.clear();
    _inFlightMarkerById.clear();
    _inFlightMarkersByArtwork.clear();
  }
}
