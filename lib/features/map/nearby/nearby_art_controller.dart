import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';
import '../controller/kubus_map_controller.dart';
import '../shared/map_marker_selection_resolver.dart';

/// Adapter interface so Nearby UI can integrate with [KubusMapController]
/// without hard-coding it (helps testing + future map implementations).
abstract interface class NearbyArtMapDelegate {
  KubusMapCameraState get camera;

  Future<void> animateTo(
    LatLng target, {
    double? zoom,
    double? rotation,
    double? tilt,
    Duration duration,
    double? compositionYOffsetPx,
  });

  void selectMarker(
    ArtMarker marker, {
    List<ArtMarker>? stackedMarkers,
    int? stackIndex,
  });

  /// Selects the marker [resolve] finds once it is loaded (see
  /// [KubusMapController.selectMarkerWhenLoaded]).
  void selectMarkerWhenLoaded(
    ArtMarker? Function(List<ArtMarker> markers) resolve,
  );
}

class KubusNearbyArtMapDelegate implements NearbyArtMapDelegate {
  KubusNearbyArtMapDelegate(this.controller);

  final KubusMapController controller;

  @override
  KubusMapCameraState get camera => controller.camera;

  @override
  Future<void> animateTo(
    LatLng target, {
    double? zoom,
    double? rotation,
    double? tilt,
    Duration duration = const Duration(milliseconds: 360),
    double? compositionYOffsetPx,
  }) {
    return controller.animateTo(
      target,
      zoom: zoom,
      rotation: rotation,
      tilt: tilt,
      duration: duration,
      compositionYOffsetPx: compositionYOffsetPx,
    );
  }

  @override
  void selectMarkerWhenLoaded(
    ArtMarker? Function(List<ArtMarker> markers) resolve,
  ) {
    controller.selectMarkerWhenLoaded(resolve);
  }

  @override
  void selectMarker(
    ArtMarker marker, {
    List<ArtMarker>? stackedMarkers,
    int? stackIndex,
  }) {
    controller.selectMarker(
      marker,
      stackedMarkers: stackedMarkers,
      stackIndex: stackIndex,
    );
  }
}

/// Controller for the shared Nearby Art panel.
///
/// Scope:
/// - Maps an [Artwork] tap to marker selection + camera focus.
/// - Provides helper methods for distance and marker lookup.
///
/// Non-scope (intentionally):
/// - fetching markers/artworks
/// - widget layout
/// - provider initialization
class NearbyArtController {
  NearbyArtController({
    required NearbyArtMapDelegate map,
    this.onMissingProgrammeMarker,
    Distance? distance,
  })  : _map = map,
        _distance = distance ?? const Distance();

  final NearbyArtMapDelegate _map;
  final Future<void> Function(
    PublicVenueProjection venue,
    PublicVenueItemProjection item,
  )? onMissingProgrammeMarker;
  final Distance _distance;

  /// A tapped row never shows its place from further away than this.
  static const double _minTapZoom = 15.0;

  /// Finds the most relevant marker for [artwork] from the current in-memory
  /// marker list.
  ///
  /// Preference:
  /// 1) explicit `artwork.arMarkerId` match
  /// 2) closest linked marker for the artwork's position
  ArtMarker? findMarkerForArtwork(
    Artwork artwork,
    List<ArtMarker> markers,
  ) {
    final byId = artwork.arMarkerId;
    if (byId != null && byId.trim().isNotEmpty) {
      for (final m in markers) {
        if (m.id == byId) return m;
      }
    }

    return resolveBestMarkerCandidate(
      markers,
      artworkId: artwork.id,
      preferredPosition: artwork.hasValidLocation ? artwork.position : null,
    );
  }

  double distanceMeters({required LatLng from, required LatLng to}) {
    return _distance.as(LengthUnit.Meter, from, to);
  }

  /// Primary interaction: tapping a card in the Nearby panel.
  ///
  /// Behavior:
  /// - selects the corresponding marker (if found)
  /// - animates camera to marker position
  ///
  /// Note: If no marker exists, we still animate to the artwork position.
  /// This avoids opening side info panels (desktop) while still "centering".
  Future<void> handleArtworkTap({
    required Artwork artwork,
    required List<ArtMarker> markers,
    required LatLng fallbackPosition,
    double? compositionYOffsetPx,
  }) async {
    final marker = findMarkerForArtwork(artwork, markers);

    final target = marker?.position ?? fallbackPosition;
    final desiredZoom = math.max(_map.camera.zoom, _minTapZoom);

    // Selecting first ensures overlays open immediately. A row whose marker is
    // not loaded yet waits for it: the camera moves first, then the card opens
    // when the marker arrives (or the wait expires and the row only recentres).
    if (marker != null) {
      _map.selectMarker(marker);
    } else {
      _map.selectMarkerWhenLoaded(
        (markers) => findMarkerForArtwork(artwork, markers),
      );
    }

    await _map.animateTo(
      target,
      zoom: desiredZoom,
      rotation: _map.camera.bearing,
      tilt: _map.camera.pitch,
      compositionYOffsetPx: compositionYOffsetPx,
    );
  }

  /// Opens a place listed with no work or programme of its own.
  Future<void> handlePlaceTap(
    ArtMarker marker, {
    double? compositionYOffsetPx,
  }) async {
    _map.selectMarker(marker);
    await _map.animateTo(
      marker.position,
      zoom: math.max(_map.camera.zoom, _minTapZoom),
      rotation: _map.camera.bearing,
      tilt: _map.camera.pitch,
      compositionYOffsetPx: compositionYOffsetPx,
    );
  }

  /// Focuses the canonical venue marker represented by a public programme row.
  /// If the viewport marker roster is still arriving, selection is deferred to
  /// the exact marker ID; the venue coordinates provide the immediate focus.
  Future<void> handleProgrammeTap({
    required PublicVenueProjection venue,
    required List<ArtMarker> markers,
    required PublicVenueItemProjection item,
    double? compositionYOffsetPx,
  }) async {
    if (venue.itemForTarget(item.id, item.type) == null) return;
    ArtMarker? marker;
    for (final candidate in markers) {
      if (candidate.id == venue.markerId) {
        marker = candidate;
        break;
      }
    }
    if (marker == null) {
      final resolveById = onMissingProgrammeMarker;
      if (resolveById != null) {
        await resolveById(venue, item);
        return;
      }
      _map.selectMarkerWhenLoaded((loaded) {
        for (final candidate in loaded) {
          if (candidate.id == venue.markerId) return candidate;
        }
        return null;
      });
    } else {
      _map.selectMarker(marker);
    }
    await _map.animateTo(
      LatLng(venue.latitude, venue.longitude),
      zoom: math.max(_map.camera.zoom, _minTapZoom),
      rotation: _map.camera.bearing,
      tilt: _map.camera.pitch,
      compositionYOffsetPx: compositionYOffsetPx,
    );
  }
}
