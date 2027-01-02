import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../models/art_marker.dart';
import '../../../utils/grid_utils.dart';

/// A deterministic camera target for opening one pseudo-cluster.
@immutable
class KubusClusterActivationPlan {
  const KubusClusterActivationPlan({
    required this.center,
    required this.targetZoom,
  });

  final LatLng center;
  final double targetZoom;
}

/// Resolves the cluster members from the same grid function used by rendering,
/// then finds the first zoom at which those members occupy multiple cells.
///
/// This makes cluster activation describe the data topology instead of applying
/// one arbitrary zoom increment to every cluster. Camera travel is capped so a
/// single activation remains calm even when a cluster spans many grid levels.
KubusClusterActivationPlan? resolveKubusClusterActivationPlan({
  required List<ArtMarker> markers,
  required String clusterFeatureId,
  required String clusterIdPrefix,
  required double currentZoom,
  required double maxZoom,
  required int Function(double zoom) gridLevelForZoom,
}) {
  const searchStep = 0.25;
  const maxZoomTravel = 3.0;
  const settlePastSplit = 0.25;
  if (!clusterFeatureId.startsWith(clusterIdPrefix)) return null;
  if (!currentZoom.isFinite || !maxZoom.isFinite) {
    return null;
  }

  final anchorKey = clusterFeatureId.substring(clusterIdPrefix.length);
  if (anchorKey.isEmpty) return null;
  final currentLevel = gridLevelForZoom(currentZoom);
  final members = markers
      .where((marker) =>
          marker.hasValidPosition &&
          GridUtils.gridCellForLevel(marker.position, currentLevel).anchorKey ==
              anchorKey)
      .toList(growable: false);
  if (members.length < 2) return null;

  var sumLat = 0.0;
  var sumLng = 0.0;
  for (final marker in members) {
    sumLat += marker.position.latitude;
    sumLng += marker.position.longitude;
  }

  final searchLimit = math.min(maxZoom, currentZoom + maxZoomTravel);
  double? splitZoom;
  for (var zoom = currentZoom + searchStep;
      zoom <= searchLimit + 0.000001;
      zoom += searchStep) {
    final level = gridLevelForZoom(zoom);
    final childCells = <String>{
      for (final marker in members)
        GridUtils.gridCellForLevel(marker.position, level).anchorKey,
    };
    if (childCells.length > 1) {
      splitZoom = zoom;
      break;
    }
  }

  final fallbackZoom = math.min(currentZoom + 1.0, maxZoom);
  final targetZoom = math
      .min(
          (splitZoom ?? fallbackZoom) +
              (splitZoom == null ? 0 : settlePastSplit),
          maxZoom)
      .toDouble();
  return KubusClusterActivationPlan(
    center: LatLng(sumLat / members.length, sumLng / members.length),
    targetZoom: targetZoom,
  );
}
