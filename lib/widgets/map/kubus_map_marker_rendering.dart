import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../models/art_marker.dart';
import '../../features/map/shared/map_marker_lod.dart';
import '../../features/map/shared/map_marker_collision_utils.dart';
import '../map_marker_style_config.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/grid_utils.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/map_marker_icon_ids.dart';
import '../art_marker_cube.dart';
import 'map_cluster_stack.dart';
import 'marker_model.dart';

/// A grouped set of markers for pseudo-clustering.
///
/// Both mobile and desktop map screens use this to create stable marker clusters
/// without relying on MapLibre's runtime clustering.
@immutable
class KubusClusterBucket {
  const KubusClusterBucket({
    required this.cell,
    required this.markers,
    required this.centroid,
    this.sameCoordinateKey,
    this.identityKey,
  });

  final GridCell cell;
  final List<ArtMarker> markers;
  final LatLng centroid;

  /// Non-null when all markers in this bucket share the same rounded
  /// coordinate key (same-location collision group).
  final String? sameCoordinateKey;

  /// Optional stable key for proximity stacks whose members do not share a
  /// coordinate or grid cell.
  final String? identityKey;
}

/// A single marker category present inside a cluster, with how many markers of
/// that category the cluster contains.
@immutable
class KubusClusterCategory {
  const KubusClusterCategory({required this.type, required this.count});

  final ArtMarkerType type;
  final int count;
}

/// At most three coloured squares. Remaining levels are neutral.
const int kKubusClusterMaxBadgeCategories = 3;

/// Computes the marker-category composition of [markers], dominant categories
/// first (ties broken by enum order for stable icon ids).
List<KubusClusterCategory> kubusClusterCategoryBreakdown(
  List<ArtMarker> markers,
) {
  final counts = <ArtMarkerType, int>{};
  for (final marker in markers) {
    counts.update(marker.displayType, (value) => value + 1, ifAbsent: () => 1);
  }
  final entries = counts.entries.toList()
    ..sort((a, b) {
      final byCount = b.value.compareTo(a.value);
      if (byCount != 0) return byCount;
      return a.key.index.compareTo(b.key.index);
    });
  return <KubusClusterCategory>[
    for (final entry in entries)
      KubusClusterCategory(type: entry.key, count: entry.value),
  ];
}

/// Stable signature for a cluster's category composition, used to key the
/// combined cluster icon image. Only the dominant categories (capped at
/// [kKubusClusterMaxBadgeCategories]) participate, matching what is rendered.
String kubusClusterCategorySignature(
  List<KubusClusterCategory> breakdown, {
  int max = kKubusClusterMaxBadgeCategories,
}) {
  return breakdown.take(max).map((category) => category.type.name).join('-');
}

/// Bundles everything the renderer needs to draw a combined cluster badge that
/// communicates the categories contained in [markers].
///
/// [signature] keys the cached icon, [badges] are the per-category shape+colour
/// pips (dominant first, capped at [kKubusClusterMaxBadgeCategories]) and
/// [baseColor] is the dominant category colour used for the central body.
({String signature, Color baseColor, List<ClusterCategoryBadge> badges})
    kubusClusterBadgeRenderData(
  List<ArtMarker> markers, {
  required ColorScheme scheme,
  required KubusColorRoles roles,
  required IconData Function(ArtMarkerType type) resolveIcon,
}) {
  final breakdown = kubusClusterCategoryBreakdown(markers);
  final signature = kubusClusterCategorySignature(breakdown);
  final shown = breakdown.take(kKubusClusterMaxBadgeCategories);
  final badges = <ClusterCategoryBadge>[
    for (final category in shown)
      ClusterCategoryBadge(
        shape: ArtMapMarkerShape.forType(category.type),
        color: AppColorUtils.markerSubjectColor(
          markerType: category.type.name,
          metadata: null,
          scheme: scheme,
          roles: roles,
        ),
        count: category.count,
        icon: resolveIcon(category.type),
      ),
  ];
  final baseColor = badges.isNotEmpty
      ? badges.first.color
      : AppColorUtils.markerSubjectColor(
          markerType: markers.first.displayType.name,
          metadata: markers.first.type == markers.first.displayType
              ? markers.first.metadata
              : null,
          scheme: scheme,
          roles: roles,
        );
  return (signature: signature, baseColor: baseColor, badges: badges);
}

/// Helper for batched icon pre-registration.
@immutable
class KubusIconRenderTask {
  const KubusIconRenderTask({
    required this.iconId,
    required this.marker,
    required this.cluster,
    required this.isCluster,
    required this.selected,
    this.streetSize = false,
  });

  final String iconId;
  final ArtMarker? marker;
  final KubusClusterBucket? cluster;
  final bool isCluster;
  final bool selected;
  final bool streetSize;
}

/// Clusters markers by [GridCell] at [level].
///
/// If [sortBySizeDesc] is true, clusters are returned largest-first. Mobile uses
/// this ordering to improve hitbox reliability when multiple clusters overlap.
List<KubusClusterBucket> kubusClusterMarkersByGridLevel(
  List<ArtMarker> markers,
  int level, {
  bool sortBySizeDesc = false,
}) {
  if (markers.isEmpty) return const <KubusClusterBucket>[];

  final Map<String, GridCell> cellsByKey = <String, GridCell>{};
  final Map<String, List<ArtMarker>> markersByKey = <String, List<ArtMarker>>{};

  for (final marker in markers) {
    final cell = GridUtils.gridCellForLevel(marker.position, level);
    final key = cell.anchorKey;
    cellsByKey.putIfAbsent(key, () => cell);
    (markersByKey[key] ??= <ArtMarker>[]).add(marker);
  }

  final result = <KubusClusterBucket>[];
  for (final entry in markersByKey.entries) {
    final key = entry.key;
    final bucketMarkers = entry.value;
    double sumLat = 0.0;
    double sumLng = 0.0;
    for (final marker in bucketMarkers) {
      sumLat += marker.position.latitude;
      sumLng += marker.position.longitude;
    }
    final count = bucketMarkers.length;
    final centroid = LatLng(sumLat / count, sumLng / count);
    result.add(
      KubusClusterBucket(
        cell: cellsByKey[key]!,
        markers: List<ArtMarker>.unmodifiable(bucketMarkers),
        centroid: centroid,
        sameCoordinateKey: sharedCoordinateKeyIfSameLocation(bucketMarkers),
      ),
    );
  }
  if (sortBySizeDesc) {
    result.sort((a, b) => b.markers.length.compareTo(a.markers.length));
  }
  return result;
}

/// Keeps markers that would visually overlap in a counted stack, measured by
/// their rendered squares at [zoom] in Web Mercator screen space.
///
/// Every stack has one anchor and only takes markers that crowd that anchor.
/// Joining neighbour to neighbour instead would run a whole street of murals
/// into a single stack. Buildings are anchors first, so the works around a
/// museum gather at the museum; the order is fixed, so a stack does not change
/// with the order in which the records arrived.
List<KubusClusterBucket> kubusClusterMarkersByCrowding(
  List<ArtMarker> markers,
  double zoom, {
  bool sortBySizeDesc = false,
}) {
  if (markers.length < 2) {
    return <KubusClusterBucket>[
      for (final marker in markers)
        KubusClusterBucket(
          cell: GridUtils.gridCellForLevel(marker.position, 20),
          markers: List<ArtMarker>.unmodifiable(<ArtMarker>[marker]),
          centroid: marker.position,
        ),
    ];
  }

  final projected = <({double x, double y, double halfWidth})>[];
  final cellSize = (512.0 * math.pow(2.0, zoom.clamp(0.0, 24.0))).toDouble();
  (double, double) onMap(LatLng position) {
    final latitude =
        position.latitude.clamp(-85.05112878, 85.05112878).toDouble();
    final sinLatitude = math.sin(latitude * math.pi / 180.0);
    return (
      (position.longitude + 180.0) / 360.0 * cellSize,
      (0.5 - math.log((1 + sinLatitude) / (1 - sinLatitude)) / (4 * math.pi)) *
          cellSize,
    );
  }

  final bins = <(int, int), List<int>>{};
  final order = List<ArtMarker>.of(markers)
    ..sort((a, b) {
      final buildings = (b.type == ArtMarkerType.institution ? 1 : 0) -
          (a.type == ArtMarkerType.institution ? 1 : 0);
      return buildings != 0 ? buildings : a.id.compareTo(b.id);
    });
  // Bins hold the anchors only; [groups] has one entry per anchor.
  final groups = <List<ArtMarker>>[];
  for (final marker in order) {
    final (x, y) = onMap(marker.position);
    final halfWidth = MapMarkerStyleConfig.symbolSquareWidthPx(
          zoom,
          institution: marker.type == ArtMarkerType.institution,
          pitched: true,
        ) /
        2;
    const binSize = 512;
    final bin = (x ~/ binSize, y ~/ binSize);
    int? nearest;
    var nearestSquared = double.infinity;
    for (var binOffsetX = -1; binOffsetX <= 1; binOffsetX++) {
      for (var binOffsetY = -1; binOffsetY <= 1; binOffsetY++) {
        for (final other in bins[(bin.$1 + binOffsetX, bin.$2 + binOffsetY)] ??
            const <int>[]) {
          final anchor = projected[other];
          final threshold = 0.7 * (halfWidth + anchor.halfWidth);
          final distanceX = x - anchor.x;
          final distanceY = y - anchor.y;
          final squared = distanceX * distanceX + distanceY * distanceY;
          if (squared < threshold * threshold && squared < nearestSquared) {
            nearest = other;
            nearestSquared = squared;
          }
        }
      }
    }
    if (nearest != null) {
      groups[nearest].add(marker);
      continue;
    }
    (bins[bin] ??= <int>[]).add(groups.length);
    projected.add((x: x, y: y, halfWidth: halfWidth));
    groups.add(<ArtMarker>[marker]);
  }

  _joinHiddenCounts(
    groups,
    onMap,
    MapMarkerStyleConfig.symbolSquareWidthPx(zoom, pitched: true) /
        MapClusterStack.cityWidth(2),
  );

  final buckets = <KubusClusterBucket>[];
  for (final group in groups) {
    double latitude = 0;
    double longitude = 0;
    final ids = <String>[];
    for (final marker in group) {
      latitude += marker.position.latitude;
      longitude += marker.position.longitude;
      ids.add(marker.id);
    }
    ids.sort();
    final centroid = LatLng(latitude / group.length, longitude / group.length);
    buckets.add(
      KubusClusterBucket(
        cell: GridUtils.gridCellForLevel(centroid, 20),
        markers: List<ArtMarker>.unmodifiable(group),
        centroid: centroid,
        sameCoordinateKey: sharedCoordinateKeyIfSameLocation(group),
        identityKey: 'crowd:${ids.join('|')}',
      ),
    );
  }
  if (sortBySizeDesc) {
    buckets.sort((a, b) => b.markers.length.compareTo(a.markers.length));
  }
  return buckets;
}

/// A stack stands at the middle of its markers, so two stacks can stand closer
/// than their anchors do. Where one count would hide the other they become one
/// stack, which splits again on the way in.
///
/// Measured in the map's own view, north up and tilted by 54.736 degrees: the
/// tilt brings stacks that stand north of each other closer together.
void _joinHiddenCounts(
  List<List<ArtMarker>> groups,
  (double, double) Function(LatLng position) onMap,
  double unit,
) {
  (double, double) middle(List<ArtMarker> group) {
    var x = 0.0;
    var y = 0.0;
    for (final marker in group) {
      final (markerX, markerY) = onMap(marker.position);
      x += markerX;
      y += markerY;
    }
    final kinds = kubusClusterCategoryBreakdown(group).length;
    return (
      x / group.length + MapClusterStack.cityFaceShift(kinds) * unit,
      y / group.length,
    );
  }

  final middles = <(double, double)>[for (final group in groups) middle(group)];
  var joined = true;
  while (joined) {
    joined = false;
    for (var i = 0; i < groups.length; i++) {
      if (groups[i].length < 2) continue;
      for (var j = groups.length - 1; j > i; j--) {
        if (groups[j].length < 2) continue;
        final wide = (MapClusterStack.cityFaceWidth(groups[i].length) +
                MapClusterStack.cityFaceWidth(groups[j].length)) /
            2;
        final x = (middles[i].$1 - middles[j].$1).abs();
        final y = (middles[i].$2 - middles[j].$2).abs() * .577;
        if (x >= wide * unit || y >= MapClusterStack.cityFaceHeight * unit) {
          continue;
        }
        groups[i].addAll(groups.removeAt(j));
        middles.removeAt(j);
        middles[i] = middle(groups[i]);
        joined = true;
      }
    }
  }
}

/// Keeps a selected marker visible while preserving count stacks for the
/// remaining street crowd. A selected marker in an exact-location stack stays
/// in that stack, matching [kubusClusterBucketsWithPinned].
List<KubusClusterBucket> kubusCrowdingBucketsWithPinned(
  List<ArtMarker> markers,
  double zoom, {
  bool sortBySizeDesc = false,
  Set<String> pinnedMarkerIds = const <String>{},
}) {
  if (pinnedMarkerIds.isEmpty) {
    return kubusClusterMarkersByCrowding(
      markers,
      zoom,
      sortBySizeDesc: sortBySizeDesc,
    );
  }

  final byCoordinate = groupMarkersByCoordinateKey(markers);
  final pinned = <ArtMarker>[];
  final rest = <ArtMarker>[];
  for (final marker in markers) {
    final alone =
        (byCoordinate[mapMarkerCoordinateKey(marker.position)]?.length ?? 1) ==
            1;
    if (alone && pinnedMarkerIds.contains(marker.id)) {
      pinned.add(marker);
    } else {
      rest.add(marker);
    }
  }
  final buckets = kubusClusterMarkersByCrowding(
    rest,
    zoom,
    sortBySizeDesc: sortBySizeDesc,
  );
  if (pinned.isEmpty) return buckets;
  return <KubusClusterBucket>[
    ...buckets,
    for (final marker in pinned)
      KubusClusterBucket(
        cell: GridUtils.gridCellForLevel(marker.position, 20),
        markers: List<ArtMarker>.unmodifiable(<ArtMarker>[marker]),
        centroid: marker.position,
      ),
  ];
}

/// Clusters [markers] like [kubusClusterMarkersByGridLevel] but never lets a
/// pinned marker disappear into a cluster.
///
/// A pinned marker (the selected one) is returned as its own single-marker
/// bucket at its exact position, and the remaining markers are clustered
/// without it, so a selection survives any zoom change as a visible marker
/// instead of being absorbed into a count badge. A pinned marker that shares
/// its coordinate with others stays in that same-coordinate stack, whose
/// badge is its representation (and which spiderfies on selection).
List<KubusClusterBucket> kubusClusterBucketsWithPinned(
  List<ArtMarker> markers,
  int level, {
  bool sortBySizeDesc = false,
  Set<String> pinnedMarkerIds = const <String>{},
}) {
  if (pinnedMarkerIds.isEmpty) {
    return kubusClusterMarkersByGridLevel(
      markers,
      level,
      sortBySizeDesc: sortBySizeDesc,
    );
  }

  final byCoordinate = groupMarkersByCoordinateKey(markers);
  final pinned = <ArtMarker>[];
  final rest = <ArtMarker>[];
  for (final marker in markers) {
    final alone =
        (byCoordinate[mapMarkerCoordinateKey(marker.position)]?.length ?? 1) ==
            1;
    if (alone && pinnedMarkerIds.contains(marker.id)) {
      pinned.add(marker);
    } else {
      rest.add(marker);
    }
  }
  final clusters = kubusClusterMarkersByGridLevel(
    rest,
    level,
    sortBySizeDesc: sortBySizeDesc,
  );
  if (pinned.isEmpty) return clusters;
  return <KubusClusterBucket>[
    ...clusters,
    for (final marker in pinned)
      KubusClusterBucket(
        cell: GridUtils.gridCellForLevel(marker.position, level),
        markers: List<ArtMarker>.unmodifiable(<ArtMarker>[marker]),
        centroid: marker.position,
      ),
  ];
}

/// Pre-registers marker icons in parallel batches to avoid waterfall.
///
/// This is shared by both `MapScreen` and `DesktopMapScreen`.
Future<void> kubusPreregisterMarkerIcons({
  required ml.MapLibreMapController controller,
  required Set<String> registeredMapImages,
  required List<ArtMarker> markers,
  required bool isDark,
  required bool useClustering,
  bool useCrowding = false,
  required double zoom,
  required int Function(double zoom) clusterGridLevelForZoom,
  required bool sortClustersBySizeDesc,
  required ColorScheme scheme,
  required KubusColorRoles roles,
  required double pixelRatio,
  required IconData Function(ArtMarkerType type) resolveMarkerIcon,
  required Color Function(ArtMarker marker) resolveMarkerBaseColor,
  required bool Function() shouldAbort,
  Set<String> pinnedMarkerIds = const <String>{},
  Set<String> streetImageMarkerIds = const <String>{},
  // Grouping lags the camera on purpose; what is drawn does not.
  double? drawnZoom,
  KubusMarkerImageRegistrationBudget? registrationBudget,
}) async {
  if (shouldAbort()) return;
  final toRender = <KubusIconRenderTask>[];

  if (useCrowding) {
    final clusters = kubusCrowdingBucketsWithPinned(
      markers,
      zoom,
      sortBySizeDesc: sortClustersBySizeDesc,
      pinnedMarkerIds: pinnedMarkerIds,
    );
    for (final cluster in clusters) {
      if (cluster.markers.length <= 1) continue;
      final renderData = kubusClusterBadgeRenderData(
        cluster.markers,
        scheme: scheme,
        roles: roles,
        resolveIcon: resolveMarkerIcon,
      );
      final iconId = MapMarkerIconIds.cluster(
        categorySignature: renderData.signature,
        label: '${cluster.markers.length}',
        isDark: isDark,
      );
      toRender.add(
        KubusIconRenderTask(
          iconId: iconId,
          marker: null,
          cluster: cluster,
          isCluster: true,
          selected: false,
        ),
      );
    }
  } else if (useClustering) {
    final level = clusterGridLevelForZoom(zoom);
    final clusters = kubusClusterBucketsWithPinned(
      markers,
      level,
      sortBySizeDesc: sortClustersBySizeDesc,
      pinnedMarkerIds: pinnedMarkerIds,
    );

    for (final cluster in clusters) {
      if (cluster.markers.length == 1) {
        final marker = cluster.markers.first;
        final typeName = MarkerModel.forMarker(marker).key;
        final tier = marker.signalTier;
        final baseIconId = MapMarkerIconIds.markerBase(
          typeName: typeName,
          tierName: tier.name,
          isDark: isDark,
          promoted: marker.isPromoted,
          flagKey: marker.programmeFlags.key,
        );
        final selectedIconId = MapMarkerIconIds.markerSelected(
          typeName: typeName,
          tierName: tier.name,
          isDark: isDark,
          promoted: marker.isPromoted,
          flagKey: marker.programmeFlags.key,
        );

        if (!registeredMapImages.contains(baseIconId)) {
          toRender.add(
            KubusIconRenderTask(
              iconId: baseIconId,
              marker: marker,
              cluster: null,
              isCluster: false,
              selected: false,
            ),
          );
        }
        if (!registeredMapImages.contains(selectedIconId)) {
          toRender.add(
            KubusIconRenderTask(
              iconId: selectedIconId,
              marker: marker,
              cluster: null,
              isCluster: false,
              selected: true,
            ),
          );
        }
      } else {
        final signature = kubusClusterCategorySignature(
          kubusClusterCategoryBreakdown(cluster.markers),
        );
        final label = '${cluster.markers.length}';
        final iconId = MapMarkerIconIds.cluster(
          categorySignature: signature,
          label: label,
          isDark: isDark,
        );

        if (!registeredMapImages.contains(iconId)) {
          toRender.add(
            KubusIconRenderTask(
              iconId: iconId,
              marker: null,
              cluster: cluster,
              isCluster: true,
              selected: false,
            ),
          );
        }
      }
    }
  } else {
    // Even without zoom-based clustering, group markers at the exact same
    // position so cluster icons are pre-registered for them.
    final groups = _groupByExactPosition(markers);

    for (final group in groups) {
      if (group.length == 1) {
        final marker = group.first;
        final typeName = MarkerModel.forMarker(marker).key;
        final tier = marker.signalTier;
        final baseIconId = MapMarkerIconIds.markerBase(
          typeName: typeName,
          tierName: tier.name,
          isDark: isDark,
          promoted: marker.isPromoted,
          flagKey: marker.programmeFlags.key,
        );
        final selectedIconId = MapMarkerIconIds.markerSelected(
          typeName: typeName,
          tierName: tier.name,
          isDark: isDark,
          promoted: marker.isPromoted,
          flagKey: marker.programmeFlags.key,
        );

        if (!registeredMapImages.contains(baseIconId)) {
          toRender.add(
            KubusIconRenderTask(
              iconId: baseIconId,
              marker: marker,
              cluster: null,
              isCluster: false,
              selected: false,
            ),
          );
        }
        if (!registeredMapImages.contains(selectedIconId)) {
          toRender.add(
            KubusIconRenderTask(
              iconId: selectedIconId,
              marker: marker,
              cluster: null,
              isCluster: false,
              selected: true,
            ),
          );
        }
      } else {
        final first = group.first;
        final signature = kubusClusterCategorySignature(
          kubusClusterCategoryBreakdown(group),
        );
        final label = '${group.length}';
        final iconId = MapMarkerIconIds.cluster(
          categorySignature: signature,
          label: label,
          isDark: isDark,
        );

        if (!registeredMapImages.contains(iconId)) {
          final centroid = first.position;
          final bucket = KubusClusterBucket(
            cell: GridUtils.gridCellForLevel(centroid, 20),
            markers: List<ArtMarker>.unmodifiable(group),
            centroid: centroid,
            sameCoordinateKey: mapMarkerCoordinateKey(centroid),
          );
          toRender.add(
            KubusIconRenderTask(
              iconId: iconId,
              marker: null,
              cluster: bucket,
              isCluster: true,
              selected: false,
            ),
          );
        }
      }
    }
  }

  // Street-size renderings are append-only MapLibre images. Register a base
  // and selected pair only when that model is actually in the current view,
  // and only while the shared street-image/cover budget has room for both.
  final reservedStreetPairs = <(List<KubusIconRenderTask>, List<int>)>[];
  if ((drawnZoom ?? zoom) >= MapMarkerStyleConfig.streetImageMinZoom &&
      registrationBudget != null) {
    final pairs = <String, List<KubusIconRenderTask>>{};
    for (final marker in markers) {
      if (!streetImageMarkerIds.contains(marker.id)) continue;
      final typeName = MarkerModel.forMarker(marker).key;
      final tier = marker.signalTier;
      final baseId = MapMarkerIconIds.markerBase(
        typeName: typeName,
        tierName: tier.name,
        isDark: isDark,
        promoted: marker.isPromoted,
        flagKey: marker.programmeFlags.key,
        streetSize: true,
      );
      final selectedId = MapMarkerIconIds.markerSelected(
        typeName: typeName,
        tierName: tier.name,
        isDark: isDark,
        promoted: marker.isPromoted,
        flagKey: marker.programmeFlags.key,
        streetSize: true,
      );
      final missing = <KubusIconRenderTask>[
        if (!registeredMapImages.contains(baseId))
          KubusIconRenderTask(
            iconId: baseId,
            marker: marker,
            cluster: null,
            isCluster: false,
            selected: false,
            streetSize: true,
          ),
        if (!registeredMapImages.contains(selectedId))
          KubusIconRenderTask(
            iconId: selectedId,
            marker: marker,
            cluster: null,
            isCluster: false,
            selected: true,
            streetSize: true,
          ),
      ];
      if (missing.isEmpty) continue;
      pairs.putIfAbsent('$baseId|$selectedId', () => missing);
    }
    for (final pair in pairs.values) {
      final pixelBytes = <int>[
        for (final task in pair)
          ArtMarkerCubeIconRenderer.modelPngPixelBytes(
            modelKey: MarkerModel.forMarker(task.marker!).image(
              selected: task.selected,
              zoom: MapMarkerStyleConfig.streetImageMinZoom,
            ),
            marker: task.marker!,
            pixelRatio: pixelRatio,
          ),
      ];
      if (!registrationBudget.tryReserveStreetPair(pixelBytes)) continue;
      reservedStreetPairs.add((pair, pixelBytes));
      toRender.addAll(pair);
    }
  }

  if (toRender.isEmpty) return;

  // De-dupe by iconId.
  final uniqueTasks = <String, KubusIconRenderTask>{};
  for (final task in toRender) {
    uniqueTasks.putIfAbsent(task.iconId, () => task);
  }

  final batchSize = kIsWeb ? 3 : 8;
  final tasks = uniqueTasks.values.toList(growable: false);
  final registeredThisCall = <String>{};
  for (var i = 0; i < tasks.length; i += batchSize) {
    final batch = tasks.skip(i).take(batchSize).toList(growable: false);

    await Future.wait(
      batch.map((task) async {
        if (shouldAbort() || registeredMapImages.contains(task.iconId)) return;

        try {
          Uint8List bytes;
          if (task.isCluster && task.cluster != null) {
            final renderData = kubusClusterBadgeRenderData(
              task.cluster!.markers,
              scheme: scheme,
              roles: roles,
              resolveIcon: resolveMarkerIcon,
            );
            bytes = await ArtMarkerCubeIconRenderer.renderClusterPng(
              count: task.cluster!.markers.length,
              baseColor: renderData.baseColor,
              scheme: scheme,
              isDark: isDark,
              categories: renderData.badges,
              pixelRatio: pixelRatio,
            );
          } else if (task.marker != null) {
            final marker = task.marker!;
            bytes = await ArtMarkerCubeIconRenderer.renderModelPng(
              modelKey: MarkerModel.forMarker(marker).image(
                selected: task.selected,
                zoom: task.streetSize
                    ? MapMarkerStyleConfig.streetImageMinZoom
                    : 0,
              ),
              marker: marker,
              scheme: scheme,
              roles: roles,
              isDark: isDark,
              pixelRatio: pixelRatio,
            );
          } else {
            return;
          }

          if (shouldAbort()) return;
          await controller.addImage(task.iconId, bytes);
          if (shouldAbort()) return;
          registeredMapImages.add(task.iconId);
          registeredThisCall.add(task.iconId);
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
              'kubusPreregisterMarkerIcons: addImage failed (${task.iconId}): $e',
            );
          }
        }
      }),
    );
  }
  final budget = registrationBudget;
  if (budget != null) {
    for (final reservation in reservedStreetPairs) {
      final pair = reservation.$1;
      final reservedPixelBytes = reservation.$2;
      final registeredPixelBytes = <int>[
        for (var index = 0; index < pair.length; index++)
          if (registeredThisCall.contains(pair[index].iconId))
            reservedPixelBytes[index],
      ];
      budget.completeStreetPair(
        reservedPixelBytes: reservedPixelBytes,
        registeredPixelBytes: registeredPixelBytes,
      );
    }
  }
}

/// Groups markers that share the exact same latitude and longitude.
///
/// Used by icon pre-registration to render cluster icons for same-position
/// markers even when zoom-based clustering is disabled.
List<List<ArtMarker>> _groupByExactPosition(List<ArtMarker> markers) {
  return groupMarkersByCoordinateKey(markers).values.toList();
}
