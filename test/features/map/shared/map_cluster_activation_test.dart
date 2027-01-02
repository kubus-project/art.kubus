import 'package:art_kubus/features/map/shared/map_cluster_activation.dart';
import 'package:art_kubus/features/map/shared/map_marker_regroup_gate.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/utils/grid_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

ArtMarker _marker(String id, double latitude, double longitude) {
  return ArtMarker(
    id: id,
    name: id,
    description: '',
    position: LatLng(latitude, longitude),
    type: ArtMarkerType.artwork,
    createdBy: 'test',
    createdAt: DateTime.utc(2025),
  );
}

void main() {
  test('resolves members and targets the first child split', () {
    final markers = <ArtMarker>[
      _marker('a', 46.0500, 14.5000),
      _marker('b', 46.0508, 14.5008),
      _marker('outside', -33.8688, 151.2093),
    ];
    int level(double zoom) => zoom < 11 ? 2 : 20;
    final anchor = GridUtils.gridCellForLevel(markers.first.position, 2);

    final plan = resolveKubusClusterActivationPlan(
      markers: markers,
      clusterFeatureId: 'cluster:${anchor.anchorKey}',
      clusterIdPrefix: 'cluster:',
      currentZoom: 10,
      maxZoom: 18,
      gridLevelForZoom: level,
    );

    expect(plan, isNotNull);
    expect(plan!.targetZoom, 11.25);
    // The middle of the two members; the far marker is not one.
    expect(plan.center.latitude, closeTo(46.0504, 0.000001));
    expect(plan.center.longitude, closeTo(14.5004, 0.000001));
  });

  test('caps travel when children do not split within the search window', () {
    final markers = <ArtMarker>[
      _marker('a', 46.05, 14.5),
      _marker('b', 46.05, 14.5),
    ];
    int level(double zoom) => 8;
    final anchor = GridUtils.gridCellForLevel(markers.first.position, 8);

    final plan = resolveKubusClusterActivationPlan(
      markers: markers,
      clusterFeatureId: 'cluster:${anchor.anchorKey}',
      clusterIdPrefix: 'cluster:',
      currentZoom: 17.5,
      maxZoom: 18,
      gridLevelForZoom: level,
    );

    expect(plan, isNotNull);
    expect(plan!.targetZoom, 18);
  });

  test('rejects unrelated or singleton features', () {
    final marker = _marker('a', 46.05, 14.5);
    int level(double zoom) => 8;
    final anchor = GridUtils.gridCellForLevel(marker.position, 8);

    expect(
      resolveKubusClusterActivationPlan(
        markers: <ArtMarker>[marker],
        clusterFeatureId: 'cluster:${anchor.anchorKey}',
        clusterIdPrefix: 'cluster:',
        currentZoom: 10,
        maxZoom: 18,
        gridLevelForZoom: level,
      ),
      isNull,
    );
  });

  test('a cluster rendered within the regroup slack resolves at its zoom', () {
    final markers = <ArtMarker>[
      _marker('a', 46.0500, 14.5000),
      _marker('b', 46.0508, 14.5008),
    ];
    int level(double zoom) => zoom.floor();
    final gate = KubusMarkerRegroupGate();
    gate.update(zoom: 9.05, clusterMaxZoom: 12, gridLevelForZoom: level);
    // The camera eased back below 9, but within the slack the source still
    // shows the level-9 grouping, so the tapped id carries level 9.
    const cameraZoom = 8.95;
    final topologyZoom = gate.topologyZoomFor(cameraZoom);
    expect(level(topologyZoom), 9);
    final anchor = GridUtils.gridCellForLevel(markers.first.position, 9);

    KubusClusterActivationPlan? resolveAt(double zoom) =>
        resolveKubusClusterActivationPlan(
          markers: markers,
          clusterFeatureId: 'cluster:${anchor.anchorKey}',
          clusterIdPrefix: 'cluster:',
          currentZoom: zoom,
          maxZoom: 18,
          gridLevelForZoom: level,
        );

    expect(resolveAt(cameraZoom), isNull,
        reason: 'the camera zoom names a different grid level');
    final plan = resolveAt(topologyZoom);
    expect(plan, isNotNull);
    expect(plan!.center.latitude, closeTo(46.0504, 0.000001));
  });
}
