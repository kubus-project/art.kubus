import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/map/kubus_map_marker_geojson_builder.dart';
import 'package:art_kubus/widgets/map/kubus_map_marker_rendering.dart';

ArtMarker _marker(
  String id,
  LatLng pos, {
  ArtMarkerType type = ArtMarkerType.artwork,
  String? category,
}) {
  return ArtMarker(
    id: id,
    name: 'm$id',
    description: '',
    position: pos,
    type: type,
    category: category ?? '',
    createdAt: DateTime(2024, 1, 1),
    createdBy: 'tester',
  );
}

void main() {
  test('kubusBuildMarkerFeatureList calls builders based on clustering',
      () async {
    final a = _marker('a', const LatLng(52.0, 13.0));
    final b = _marker('b', const LatLng(52.0, 13.0));

    var markerCalls = 0;
    var clusterCalls = 0;

    final features = await kubusBuildMarkerFeatureList(
      markers: [a, b],
      useClustering: true,
      zoom: 10,
      clusterGridLevelForZoom: (_) => 20,
      sortClustersBySizeDesc: true,
      shouldAbort: () => false,
      buildMarkerFeature: (marker) async {
        markerCalls += 1;
        return <String, dynamic>{'type': 'Feature', 'id': marker.id};
      },
      buildClusterFeature: (cluster) async {
        clusterCalls += 1;
        return <String, dynamic>{
          'type': 'Feature',
          'id': 'cluster',
          'count': cluster.markers.length,
        };
      },
    );

    expect(markerCalls, 0);
    expect(clusterCalls, 1);
    expect(features, hasLength(1));
    expect(features.single['count'], 2);
  });

  test('kubusBuildMarkerFeatureList aborts early when requested', () async {
    final a = _marker('a', const LatLng(52.0, 13.0));

    final features = await kubusBuildMarkerFeatureList(
      markers: [a],
      useClustering: false,
      zoom: 10,
      clusterGridLevelForZoom: (_) => 20,
      sortClustersBySizeDesc: false,
      shouldAbort: () => true,
      buildMarkerFeature: (_) async => <String, dynamic>{'id': 'x'},
      buildClusterFeature: (_) async => <String, dynamic>{'id': 'y'},
    );

    expect(features, isEmpty);
  });

  test('a street of murals becomes several stacks, never one long chain', () {
    // Twenty works, eleven metres apart in a row: each touches the next.
    const start = LatLng(46.0524, 14.4973);
    final measured = Distance();
    final street = <ArtMarker>[
      for (var index = 0; index < 20; index++)
        _marker('mural-${index.toString().padLeft(2, '0')}',
            measured.offset(start, 11.0 * index, 90),
            type: ArtMarkerType.artwork),
    ];
    final stacks = kubusClusterMarkersByCrowding(street, 17);
    expect(stacks.length, greaterThan(3));
    expect(stacks.expand((stack) => stack.markers).toSet(), hasLength(20));
    for (final stack in stacks) {
      for (final marker in stack.markers) {
        expect(
            measured.as(LengthUnit.Meter, stack.markers.first.position,
                marker.position),
            lessThan(30));
      }
    }
    final again = kubusClusterMarkersByCrowding(street.reversed.toList(), 17);
    expect(again.map((stack) => stack.identityKey).toSet(),
        stacks.map((stack) => stack.identityKey).toSet(),
        reason: 'the order in which records arrive changes nothing');
  });

  test('MGLC street crowd stays in the counted stack with all pager records',
      () async {
    // Invented names; the distances reproduce the packet's MGLC case.
    const building = LatLng(46.0524, 14.4973);
    const distances = <double>[3, 6, 9, 12, 15, 18, 21, 24];
    final markers = <ArtMarker>[
      _marker('mglc-building', building, type: ArtMarkerType.institution),
      for (var index = 0; index < distances.length; index++)
        _mglcMosaic(building, index, distances[index]),
    ];
    final measured = Distance();
    for (var index = 1; index < markers.length; index++) {
      expect(
        measured.as(LengthUnit.Meter, building, markers[index].position),
        closeTo(distances[index - 1], .05),
        reason: markers[index].name,
      );
    }

    var markerCalls = 0;
    var clusterCalls = 0;
    final features = await kubusBuildMarkerFeatureList(
      markers: markers,
      useClustering: false,
      useCrowding: true,
      zoom: 18,
      clusterGridLevelForZoom: (_) => 20,
      sortClustersBySizeDesc: true,
      shouldAbort: () => false,
      buildMarkerFeature: (marker) async {
        markerCalls += 1;
        return <String, dynamic>{'type': 'Feature', 'id': marker.id};
      },
      buildClusterFeature: (cluster) async {
        clusterCalls += 1;
        return <String, dynamic>{
          'type': 'Feature',
          'id': 'stack',
          'clusterCount': cluster.markers.length,
          'clusterMemberIds': cluster.markers.map((item) => item.id).toList(),
        };
      },
    );

    expect(markerCalls, 0);
    expect(clusterCalls, 1);
    expect(features, hasLength(1));
    expect(features.single['clusterCount'], 9);
    expect(
      features.single['clusterMemberIds'],
      containsAll(<String>[
        'mglc-building',
        for (var index = 0; index < distances.length; index++)
          'mglc-mosaic-$index',
      ]),
      reason: 'the existing stack count and pager receive all nine records',
    );
  });
}

ArtMarker _mglcMosaic(LatLng building, int index, double metres) {
  final latitudeRadians = building.latitude * math.pi / 180;
  final bearing = index * math.pi / 4;
  final northMeters = math.cos(bearing) * metres;
  final eastMeters = math.sin(bearing) * metres;
  final position = LatLng(
    building.latitude + northMeters / 111320,
    building.longitude + eastMeters / (111320 * math.cos(latitudeRadians)),
  );
  return _marker(
    'mglc-mosaic-$index',
    position,
    category: 'mosaic',
  ).copyWith(name: 'MGLC Mosaic ${index + 1}');
}
