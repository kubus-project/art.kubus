import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../../features/map/filters/map_filter_state.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../features/map/navigation/walking_navigation_models.dart';
import '../../services/backend_api_service.dart';
import '../../services/walking_location_service.dart';

/// One fix per Home visit, independent of turn-by-turn navigation. Never
/// persist a location or request permission as a side effect of opening Home.
class HomeNearbyLocation {
  HomeNearbyLocation({Future<LatLng?> Function(bool)? read}) {
    _read = read ?? _devicePosition;
  }

  late final Future<LatLng?> Function(bool) _read;
  LatLng? position;

  /// Why the device gave no position the last time it was asked.
  WalkingLocationAccessStatus? refusal;
  bool loading = false;
  bool attempted = false;
  int _epoch = 0;

  Future<LatLng?> _devicePosition(bool prompt) async {
    final service = GeolocatorWalkingLocationService.shared;
    final result = await (prompt
        ? service.acquireLiveFix(requestPermission: true)
        : service.nearbyPosition());
    refusal = result.isAvailable ? null : result.status;
    return result.isAvailable ? result.fix!.position : null;
  }

  Future<void> resolve(void Function() settled, {bool prompt = false}) async {
    if (loading || (attempted && !prompt)) return;
    final epoch = _epoch;
    loading = attempted = true;
    try {
      final fix = await _read(prompt);
      if (epoch == _epoch) position = fix;
    } catch (_) {
      if (epoch == _epoch) position = null;
    } finally {
      if (epoch == _epoch) {
        loading = false;
        settled();
      }
    }
  }

  void clear() {
    _epoch++;
    position = null;
    loading = attempted = false;
  }
}

typedef NearbyPublicMarkers = Future<List<ArtMarker>> Function(LatLng center);
typedef NearbyArtworkHydrator = Future<Set<String>> Function(
  Iterable<String> ids, {
  void Function()? onReadFailure,
});

/// The catalogue's first page is global. Fill a sparse Home section from
/// nearby public marker IDs without replacing the active map's viewport.
/// This owns no artwork data. Hydrated works stay in ArtworkProvider.
class HomeNearbyDemand {
  HomeNearbyDemand({NearbyPublicMarkers? read})
      : _read = read ?? _publicMarkers;

  static const radiusMeters = KubusMapFilterState.defaultNearMeRadiusKm * 1000;
  static const _distance = Distance();
  final NearbyPublicMarkers _read;
  final _placements = <String, LatLng>{};
  final _retryPositions = <String, LatLng>{};
  final _retryIds = <String>[];

  /// An exhibition may display a work far from its catalogue coordinates.
  /// Keep one entry per accessible work, using the nearest public placement.
  List<({Artwork work, double meters})> ranked(
      LatLng origin, Iterable<Artwork> local, Artwork? Function(String) byId) {
    final rows = <String, ({Artwork work, double meters})>{};
    void add(Artwork work, LatLng point) {
      if (!work.canUsePublicMedia) return;
      final meters = _distance(origin, point);
      if (meters <= radiusMeters &&
          meters < (rows[work.id]?.meters ?? double.infinity)) {
        rows[work.id] = (work: work, meters: meters);
      }
    }

    for (final work in local) {
      add(work, work.position);
    }
    for (final placement in _placements.entries) {
      final work = byId(placement.key);
      if (work != null) add(work, placement.value);
    }
    return rows.values.toList()..sort((a, b) => a.meters.compareTo(b.meters));
  }

  LatLng? _center;
  DateTime? _requested;
  int _epoch = 0;
  Timer? _timer;
  bool loading = false;
  bool failed = false;

  /// What the last read threw, to tell no connection from a failed answer.
  Object? error;

  static Future<List<ArtMarker>> _publicMarkers(LatLng center) =>
      BackendApiService().getNearbyArtMarkers(
        latitude: center.latitude,
        longitude: center.longitude,
        radiusKm: radiusMeters / 1000,
        limit: 80,
        allowSnapshot: false,
      );

  void ensure(
      LatLng center, NearbyArtworkHydrator hydrate, void Function() settled) {
    final last = _requested;
    if (last != null &&
        _center != null &&
        _distance(_center!, center) < 100 &&
        (loading ||
            DateTime.now().difference(last) < const Duration(minutes: 3))) {
      return;
    }
    // Re-rank known placements against the new center while refreshing.
    // Replace them atomically only after the new public batch is hydrated.
    _timer?.cancel();
    _retryIds.clear();
    _retryPositions.clear();
    failed = false;
    error = null;
    final epoch = ++_epoch;
    _center = center;
    _requested = DateTime.now();
    loading = true;
    _timer = Timer(const Duration(milliseconds: 180), () async {
      var hydrationFailed = false;
      try {
        final markers = await _read(center);
        if (epoch != _epoch) return;
        final nearest = <String, double>{};
        final positions = <String, LatLng>{};
        for (final m in markers) {
          if (!m.isActive ||
              !m.isPublic ||
              (m.type != ArtMarkerType.artwork &&
                  m.type != ArtMarkerType.streetArt)) {
            continue;
          }
          final id = m.artworkId?.trim();
          if (id == null || id.isEmpty) continue;
          final distance = _distance(center, m.position);
          if (distance <= radiusMeters &&
              distance < (nearest[id] ?? double.infinity)) {
            nearest[id] = distance;
            positions[id] = m.position;
          }
        }
        final ids = nearest.keys.toList()
          ..sort((a, b) => nearest[a]!.compareTo(nearest[b]!));
        final requested = ids.take(8).toList();
        _retryIds.addAll(requested);
        _retryPositions.addEntries(
            positions.entries.where((entry) => requested.contains(entry.key)));
        if (requested.isNotEmpty) {
          final missing = await hydrate(
            requested,
            onReadFailure: () => hydrationFailed = true,
          );
          if (epoch != _epoch) return;
          failed = hydrationFailed;
          for (final id in missing) {
            positions.remove(id);
          }
        }
        if (!hydrationFailed) {
          _retryIds.clear();
          _retryPositions.clear();
        }
        _placements
          ..clear()
          ..addEntries(
              positions.entries.where((e) => requested.contains(e.key)));
      } catch (thrown) {
        if (epoch == _epoch) {
          _placements.clear();
          failed = true;
          error = thrown;
        }
      } finally {
        if (epoch == _epoch) {
          loading = false;
          settled();
        }
      }
    });
  }

  /// Retries the failed artwork batch without re-reading its public markers.
  /// If the marker request itself failed, there is no saved batch to retry.
  void retry(
    LatLng center,
    NearbyArtworkHydrator hydrate,
    void Function() settled,
  ) {
    if (loading) return;
    if (!failed || _retryIds.isEmpty) {
      clear();
      ensure(center, hydrate, settled);
      return;
    }

    _timer?.cancel();
    failed = false;
    error = null;
    final epoch = ++_epoch;
    _center = center;
    _requested = DateTime.now();
    loading = true;
    final ids = List<String>.of(_retryIds);
    final positions = Map<String, LatLng>.of(_retryPositions);
    _timer = Timer(const Duration(milliseconds: 180), () async {
      var hydrationFailed = false;
      try {
        final missing = await hydrate(
          ids,
          onReadFailure: () => hydrationFailed = true,
        );
        if (epoch != _epoch) return;
        failed = hydrationFailed;
        _placements
          ..clear()
          ..addEntries(positions.entries.where((entry) =>
              ids.contains(entry.key) && !missing.contains(entry.key)));
        if (!hydrationFailed) {
          _retryIds.clear();
          _retryPositions.clear();
        }
      } catch (thrown) {
        if (epoch == _epoch) {
          failed = true;
          error = thrown;
        }
      } finally {
        if (epoch == _epoch) {
          loading = false;
          settled();
        }
      }
    });
  }

  void clear() {
    _placements.clear();
    _retryPositions.clear();
    _retryIds.clear();
    _epoch++;
    _timer?.cancel();
    _center = null;
    _requested = null;
    loading = false;
    failed = false;
    error = null;
  }

  void dispose() => clear();
}
