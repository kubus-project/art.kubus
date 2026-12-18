import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/art_marker.dart';
import '../providers/artwork_provider.dart';
import '../services/map_marker_service.dart';
import 'geo_bounds.dart';

class MapMarkerLoadResult {
  const MapMarkerLoadResult({
    required this.markers,
    required this.center,
    required this.fetchedAt,
    this.bounds,
  });

  final List<ArtMarker> markers;
  final LatLng center;
  final DateTime fetchedAt;
  final GeoBounds? bounds;
}

class MapMarkerHelper {
  /// Warm one extra strip around a settled, detailed view. The allowance
  /// grows with the viewport, capped at one kilometre on its longer axis.
  /// Skip dense queries that would probably truncate their outer edges.
  static Future<void> warmAfterSettling({
    required GeoBounds bounds,
    required int zoomBucket,
    required int markerCount,
    required int limit,
    required String? filtersKey,
    required MapMarkerService service,
    required bool Function() stillCurrent,
    required void Function() onReady,
  }) async {
    if (zoomBucket < 13 || markerCount * 2 >= limit || bounds.crossesDateline) {
      return;
    }
    const distance = Distance();
    final latitude = (bounds.south + bounds.north) / 2;
    final height = distance(
        LatLng(bounds.south, bounds.west), LatLng(bounds.north, bounds.west));
    final width =
        distance(LatLng(latitude, bounds.west), LatLng(latitude, bounds.east));
    final extent = height > width ? height : width;
    if (extent <= 0 || !extent.isFinite || extent > 20000) return;
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!stillCurrent()) return;
    await service.prefetchAdjacentBounds(
      bounds: bounds,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
      limit: limit,
      paddingFraction: (1000 / extent).clamp(0, .45).toDouble(),
    );
    if (stillCurrent()) onReady();
  }

  static const Duration defaultRefreshInterval = Duration(minutes: 5);
  static const double defaultRefreshDistanceMeters = 1200;
  static const Duration defaultEmptyFallbackInterval = Duration(seconds: 30);

  /// Loads markers for a given center, filters invalid ones, and hydrates
  /// linked artworks so downstream UI can render metadata without null checks.
  static Future<MapMarkerLoadResult> loadAndHydrateMarkers({
    required ArtworkProvider artworkProvider,
    required MapMarkerService mapMarkerService,
    required LatLng center,
    required double radiusKm,
    int? limit,
    bool forceRefresh = false,
    int? zoomBucket,
    String? filtersKey,
    void Function()? onFailure,
    int maxArtworkHydration = 70,
  }) async {
    final markers = await mapMarkerService.loadMarkers(
      center: center,
      radiusKm: radiusKm,
      limit: limit,
      forceRefresh: forceRefresh,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
      onFailure: onFailure,
    );

    final filteredMarkers =
        markers.where((marker) => marker.hasValidPosition).toList();
    unawaited(
      hydrateMarkersWithArtworks(
        artworkProvider,
        filteredMarkers,
        maxPrefetch: maxArtworkHydration,
      ),
    );

    return MapMarkerLoadResult(
      markers: filteredMarkers,
      center: center,
      fetchedAt: DateTime.now(),
      bounds: null,
    );
  }

  /// Loads markers inside the given [bounds], filters invalid ones, and hydrates
  /// linked artworks.
  static Future<MapMarkerLoadResult> loadAndHydrateMarkersInBounds({
    required ArtworkProvider artworkProvider,
    required MapMarkerService mapMarkerService,
    required LatLng center,
    required GeoBounds bounds,
    int? limit,
    bool forceRefresh = false,
    int? zoomBucket,
    String? filtersKey,
    void Function()? onFailure,
    int maxArtworkHydration = 90,
  }) async {
    final markers = await mapMarkerService.loadMarkersInBounds(
      center: center,
      bounds: bounds,
      limit: limit,
      forceRefresh: forceRefresh,
      zoomBucket: zoomBucket,
      filtersKey: filtersKey,
      onFailure: onFailure,
    );

    final filteredMarkers =
        markers.where((marker) => marker.hasValidPosition).toList();
    unawaited(
      hydrateMarkersWithArtworks(
        artworkProvider,
        filteredMarkers,
        maxPrefetch: maxArtworkHydration,
      ),
    );

    return MapMarkerLoadResult(
      markers: filteredMarkers,
      center: center,
      fetchedAt: DateTime.now(),
      bounds: bounds,
    );
  }

  /// Determines whether markers should refresh based on movement and staleness.
  static bool shouldRefreshMarkers({
    required LatLng newCenter,
    LatLng? lastCenter,
    DateTime? lastFetchTime,
    required Distance distance,
    Duration refreshInterval = defaultRefreshInterval,
    double refreshDistanceMeters = defaultRefreshDistanceMeters,
    bool hasMarkers = false,
    bool force = false,
    Duration emptyFallbackInterval = defaultEmptyFallbackInterval,
  }) {
    if (force) return true;

    final now = DateTime.now();
    final timeElapsed = lastFetchTime == null ||
        now.difference(lastFetchTime) >= refreshInterval;
    final movedEnough = lastCenter == null ||
        distance.as(LengthUnit.Meter, newCenter, lastCenter) >=
            refreshDistanceMeters;
    final noMarkersYet = !hasMarkers &&
        (lastFetchTime == null ||
            now.difference(lastFetchTime) >= emptyFallbackInterval);

    return (movedEnough && timeElapsed) || noMarkersYet;
  }

  /// Ensures artworks linked to markers are present and backfilled with positions.
  static Future<void> hydrateMarkersWithArtworks(
      ArtworkProvider artworkProvider, List<ArtMarker> markers,
      {int maxPrefetch = 80}) async {
    final missingIds = <String>{};

    for (final marker in markers) {
      if (marker.isExhibitionMarker) continue;
      final artworkId = marker.artworkId;
      if (artworkId == null || artworkId.isEmpty) continue;
      if (artworkProvider.getArtworkById(artworkId) == null) {
        missingIds.add(artworkId);
        if (missingIds.length >= maxPrefetch) break;
      }
    }

    if (missingIds.isNotEmpty) {
      // One bulk request instead of a per-artwork N+1 storm; per-id fetches
      // remain only as a fallback for ids the bulk endpoint didn't return.
      final stillMissing = await artworkProvider.fetchArtworksByIds(missingIds);
      const chunkSize = 6;
      final pending = stillMissing.toList(growable: false);
      for (var i = 0; i < pending.length; i += chunkSize) {
        final chunk = pending.skip(i).take(chunkSize);
        await Future.wait(chunk.map((artworkId) async {
          try {
            await artworkProvider.fetchArtworkIfNeeded(artworkId);
          } catch (e) {
            if (kDebugMode) {
              debugPrint(
                  'MapMarkerHelper: failed to hydrate artwork $artworkId: $e');
            }
          }
        }));
      }
    }

    for (final marker in markers) {
      if (marker.isExhibitionMarker) continue;
      final artworkId = marker.artworkId;
      if (artworkId == null || artworkId.isEmpty) continue;

      final artwork = artworkProvider.getArtworkById(artworkId);
      if (artwork != null &&
          !artwork.hasValidLocation &&
          marker.hasValidPosition) {
        artworkProvider.addOrUpdateArtwork(
          artwork.copyWith(
            position: marker.position,
            arMarkerId: marker.id,
            metadata: {
              ...?artwork.metadata,
              'linkedMarkerId': marker.id,
            },
          ),
        );
      }
    }
  }
}
