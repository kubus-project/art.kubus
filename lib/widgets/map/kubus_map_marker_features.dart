import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../models/art_marker.dart';
import '../../models/map_marker_overview.dart';
import '../../features/map/controller/kubus_map_controller.dart';
import '../../features/map/shared/map_marker_collision_config.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/map_marker_icon_ids.dart';
import '../../utils/maplibre_style_utils.dart';
import '../art_marker_cube.dart';
import '../map_marker_style_config.dart';
import 'kubus_map_marker_rendering.dart';
import 'marker_model.dart';

/// Shared feature builders for marker and cluster GeoJSON.
///
/// These helpers are used by both mobile (`MapScreen`) and desktop
/// (`DesktopMapScreen`) to keep GeoJSON feature properties stable.
Future<Map<String, dynamic>> kubusMarkerFeatureFor({
  required ml.MapLibreMapController controller,
  required Set<String> registeredMapImages,
  required ArtMarker marker,
  required bool isDark,
  required ColorScheme scheme,
  required KubusColorRoles roles,
  required double pixelRatio,
  required double zoom,
  required bool Function() shouldAbort,
  required IconData Function(ArtMarkerType type) resolveMarkerIcon,
  required Color Function(ArtMarker marker) resolveMarkerBaseColor,
  LatLng? positionOverride,
  double entryScale = 1.0,
  double entryOpacity = 1.0,
  bool spiderfied = false,
  String? coordinateKey,
  int entrySerial = 0,
}) async {
  if (shouldAbort()) return const <String, dynamic>{};

  final model = MarkerModel.forMarker(marker);
  final typeName = model.key;
  final tier = marker.signalTier;
  final flags = marker.programmeFlags;
  final baseColor = resolveMarkerBaseColor(marker);
  final colorHex = MapLibreStyleUtils.hexRgb(baseColor);
  final iconId = MapMarkerIconIds.markerBase(
    typeName: typeName,
    tierName: tier.name,
    isDark: isDark,
    promoted: marker.isPromoted,
    flagKey: flags.key,
  );
  final selectedIconId = MapMarkerIconIds.markerSelected(
    typeName: typeName,
    tierName: tier.name,
    isDark: isDark,
    promoted: marker.isPromoted,
    flagKey: flags.key,
  );
  final streetIconId = MapMarkerIconIds.markerBase(
    typeName: typeName,
    tierName: tier.name,
    isDark: isDark,
    promoted: marker.isPromoted,
    flagKey: flags.key,
    streetSize: true,
  );
  final streetSelectedIconId = MapMarkerIconIds.markerSelected(
    typeName: typeName,
    tierName: tier.name,
    isDark: isDark,
    promoted: marker.isPromoted,
    flagKey: flags.key,
    streetSize: true,
  );
  final streetSize = zoom >= MapMarkerStyleConfig.streetImageMinZoom &&
      registeredMapImages.contains(streetIconId) &&
      registeredMapImages.contains(streetSelectedIconId);
  final selectedBaseId = streetSize ? streetIconId : iconId;
  final selectedSelectedId = streetSize ? streetSelectedIconId : selectedIconId;

  for (final id in [selectedBaseId, selectedSelectedId]) {
    if (registeredMapImages.contains(id)) continue;
    final bytes = await ArtMarkerCubeIconRenderer.renderModelPng(
      modelKey: model.image(
        selected: id == selectedSelectedId,
        zoom: streetSize ? zoom : 0,
      ),
      marker: marker,
      scheme: scheme,
      roles: roles,
      isDark: isDark,
      pixelRatio: pixelRatio,
    );

    if (shouldAbort()) return const <String, dynamic>{};
    try {
      await controller.addImage(id, bytes);
      if (shouldAbort()) return const <String, dynamic>{};
      registeredMapImages.add(id);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('kubusMarkerFeatureFor: addImage failed ($iconId): $e');
      }
      return const <String, dynamic>{};
    }
  }

  return _composeMarkerFeature(
    marker: marker,
    iconId: selectedBaseId,
    selectedIconId: selectedSelectedId,
    iconRasterScale: streetSize
        ? MapMarkerStyleConfig.largeImageRasterScale / pixelRatio
        : 1,
    colorHex: colorHex,
    position: positionOverride ?? marker.position,
    entryScale: entryScale,
    entryOpacity: entryOpacity,
    spiderfied: spiderfied,
    coordinateKey: coordinateKey,
    entrySerial: entrySerial,
  );
}

/// Marker feature for the far level of detail, one diamond per family.
///
/// Carries exactly the properties of [kubusMarkerFeatureFor] (so selection,
/// taps, spiderfy and the cluster topology transition behave identically) but
/// uses a shared, pre-registered image instead of per-record artwork.
Map<String, dynamic> kubusFarMarkerFeature({
  required ArtMarker marker,
  required String colorHex,
  required String blankIconId,
  LatLng? positionOverride,
  double entryScale = 1.0,
  double entryOpacity = 1.0,
  bool spiderfied = false,
  String? coordinateKey,
  int entrySerial = 0,
}) {
  return _composeMarkerFeature(
    marker: marker,
    iconId: blankIconId,
    selectedIconId: blankIconId,
    colorHex: colorHex,
    position: positionOverride ?? marker.position,
    entryScale: entryScale,
    entryOpacity: entryOpacity,
    spiderfied: spiderfied,
    coordinateKey: coordinateKey,
    entrySerial: entrySerial,
  );
}

Map<String, dynamic> _composeMarkerFeature({
  required ArtMarker marker,
  required String iconId,
  required String selectedIconId,
  required String colorHex,
  double iconRasterScale = 1,
  double coverRasterScale = 1,
  required LatLng position,
  required double entryScale,
  required double entryOpacity,
  required bool spiderfied,
  required String? coordinateKey,
  required int entrySerial,
}) {
  return <String, dynamic>{
    'type': 'Feature',
    'id': marker.id,
    'properties': <String, dynamic>{
      'id': marker.id,
      'markerId': marker.id,
      'kind': 'marker',
      'icon': iconId,
      'iconSelected': selectedIconId,
      'markerType': marker.displayType.name,
      'symbolClass':
          marker.type == ArtMarkerType.institution ? 'institution' : 'artwork',
      'iconRasterScale': iconRasterScale,
      'coverRasterScale': coverRasterScale,
      'color': colorHex,
      'entryScale': entryScale.clamp(
        MapMarkerCollisionConfig.entryStartScale,
        1.2,
      ),
      'entryOpacity': entryOpacity.clamp(0.0, 1.0),
      'isSpiderfied': spiderfied,
      'coordinateKey': coordinateKey,
      'entrySerial': entrySerial,
    },
    'geometry': <String, dynamic>{
      'type': 'Point',
      'coordinates': <double>[position.longitude, position.latitude],
    },
  };
}

@immutable
class KubusClusterEntryValues {
  const KubusClusterEntryValues({required this.scale, required this.opacity});

  final double scale;
  final double opacity;
}

/// Entry-animation values for a cluster, derived from its member markers.
///
/// Uses the MAX scale/opacity across members so a cluster that absorbs an
/// already-visible marker never blinks out, while clusters made only of
/// still-animating markers pop in alongside them. Falls back to fully visible
/// when member render state is unavailable.
KubusClusterEntryValues kubusClusterEntryValues(
  KubusClusterBucket cluster,
  Map<String, KubusRenderedMarker>? renderById,
) {
  if (renderById == null || renderById.isEmpty) {
    return const KubusClusterEntryValues(scale: 1.0, opacity: 1.0);
  }
  var scale = 0.0;
  var opacity = 0.0;
  var any = false;
  for (final marker in cluster.markers) {
    final rendered = renderById[marker.id];
    if (rendered == null) continue;
    any = true;
    if (rendered.entryScale > scale) scale = rendered.entryScale;
    if (rendered.entryOpacity > opacity) opacity = rendered.entryOpacity;
  }
  if (!any) return const KubusClusterEntryValues(scale: 1.0, opacity: 1.0);
  return KubusClusterEntryValues(scale: scale, opacity: opacity);
}

Future<Map<String, dynamic>> kubusClusterFeatureFor({
  required ml.MapLibreMapController controller,
  required Set<String> registeredMapImages,
  required KubusClusterBucket cluster,
  required bool isDark,
  required ColorScheme scheme,
  required KubusColorRoles roles,
  required double pixelRatio,
  required bool Function() shouldAbort,
  required IconData Function(ArtMarkerType type) resolveMarkerIcon,
  double entryScale = 1.0,
  double entryOpacity = 1.0,
}) async {
  if (shouldAbort()) return const <String, dynamic>{};

  final label = '${cluster.markers.length}';
  final renderData = kubusClusterBadgeRenderData(
    cluster.markers,
    scheme: scheme,
    roles: roles,
    resolveIcon: resolveMarkerIcon,
  );
  final iconId = MapMarkerIconIds.cluster(
    categorySignature: renderData.signature,
    label: label,
    isDark: isDark,
  );
  final baseColor = renderData.baseColor;
  final colorHex = MapLibreStyleUtils.hexRgb(baseColor);

  if (!registeredMapImages.contains(iconId)) {
    final bytes = await ArtMarkerCubeIconRenderer.renderClusterPng(
      count: cluster.markers.length,
      baseColor: baseColor,
      scheme: scheme,
      isDark: isDark,
      categories: renderData.badges,
      pixelRatio: pixelRatio,
    );

    if (shouldAbort()) return const <String, dynamic>{};
    try {
      await controller.addImage(iconId, bytes);
      if (shouldAbort()) return const <String, dynamic>{};
      registeredMapImages.add(iconId);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('kubusClusterFeatureFor: addImage failed ($iconId): $e');
      }
      return const <String, dynamic>{};
    }
  }

  return _composeClusterFeature(
    cluster: cluster,
    iconId: iconId,
    colorHex: colorHex,
    entryScale: entryScale,
    entryOpacity: entryOpacity,
  );
}

/// Overview counts are aggregates without member IDs. They use the same
/// stack and tap route as detailed clusters.
Map<String, dynamic> kubusOverviewNodeFeature({
  required MapMarkerOverviewNode node,
  required String colorHex,
  required String blankIconId,
  String? artworkIconId,
}) {
  // The cluster id prefix is what makes the tap and hover paths treat this as a
  // cluster: a tap activates it (it holds no loaded members, so the camera
  // simply zooms in on it).
  final id = 'cluster:${node.id}';
  return <String, dynamic>{
    'type': 'Feature',
    'id': id,
    'properties': <String, dynamic>{
      'id': id,
      'kind': 'cluster',
      'icon': artworkIconId ?? blankIconId,
      'color': colorHex,
      'lat': node.position.latitude,
      'lng': node.position.longitude,
      'renderMode': 'cluster',
      'clusterCount': node.count,
      // The same aggregate remains selectable during the detailed-data handoff.
      'overview': true,
      'overviewDominantType': node.dominantType,
      'entryScale': 1.0,
      'entryOpacity': 1.0,
    },
    'geometry': <String, dynamic>{
      'type': 'Point',
      'coordinates': <double>[node.position.longitude, node.position.latitude],
    },
  };
}

Map<String, dynamic> _composeClusterFeature({
  required KubusClusterBucket cluster,
  required String iconId,
  required String colorHex,
  required double entryScale,
  required double entryOpacity,
}) {
  final center = cluster.centroid;
  final isSameCoordinateCluster =
      cluster.sameCoordinateKey != null && cluster.markers.length > 1;
  final id = isSameCoordinateCluster
      ? 'cluster_same:${cluster.sameCoordinateKey}'
      : 'cluster:${cluster.identityKey ?? cluster.cell.anchorKey}';
  final memberIds = List<ArtMarker>.of(cluster.markers)
    ..sort((a, b) {
      final byBuilding = (b.type == ArtMarkerType.institution ? 1 : 0) -
          (a.type == ArtMarkerType.institution ? 1 : 0);
      return byBuilding != 0 ? byBuilding : a.id.compareTo(b.id);
    });
  return <String, dynamic>{
    'type': 'Feature',
    'id': id,
    'properties': <String, dynamic>{
      'id': id,
      'kind': 'cluster',
      'icon': iconId,
      'color': colorHex,
      'lat': center.latitude,
      'lng': center.longitude,
      'renderMode': 'cluster',
      'sameCoordinateKey': cluster.sameCoordinateKey,
      'clusterCount': cluster.markers.length,
      'clusterMemberIds': <String>[
        for (final marker in memberIds) marker.id,
      ],
      // Clusters take part in the shared entry animation (viewport entry and
      // soft regroup) via the same expression-driven properties as markers.
      'entryScale': entryScale.clamp(
        MapMarkerCollisionConfig.entryStartScale,
        1.2,
      ),
      'entryOpacity': entryOpacity.clamp(0.0, 1.0),
    },
    'geometry': <String, dynamic>{
      'type': 'Point',
      'coordinates': <double>[center.longitude, center.latitude],
    },
  };
}
