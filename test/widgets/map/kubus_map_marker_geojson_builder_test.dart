import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/map/kubus_map_marker_geojson_builder.dart';
import 'package:art_kubus/widgets/map/kubus_map_marker_rendering.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';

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

  test('count squares that would hide each other become one stack', () {
    const zoom = 17.0;
    final symbolWidth =
        MapMarkerStyleConfig.symbolSquareWidthPx(zoom, pitched: true);
    final crowdingRadius = symbolWidth * 0.7;
    final worldSize = (512.0 * math.pow(2.0, zoom)).toDouble();
    const latitude = 46.0524;
    const longitude = 14.4973;

    LatLng atMapPixel(double x, [double y = 0]) => LatLng(
          latitude + y * 360 / worldSize * math.cos(latitude * math.pi / 180),
          longitude + x * 360 / worldSize,
        );

    List<ArtMarker> twoStacks(double anchorGap) => <ArtMarker>[
          _marker('a-anchor', atMapPixel(0)),
          _marker('b-inner-a', atMapPixel(crowdingRadius * 0.49)),
          _marker('c-anchor', atMapPixel(anchorGap)),
          _marker('d-inner-b', atMapPixel(anchorGap - crowdingRadius * 0.49)),
        ];

    final hidden = kubusClusterMarkersByCrowding(
      twoStacks(crowdingRadius * 1.01),
      zoom,
    );
    expect(hidden, hasLength(1));
    expect(hidden.single.markers, hasLength(4));

    final clear = kubusClusterMarkersByCrowding(
      twoStacks(crowdingRadius * 3),
      zoom,
    );
    expect(clear.map((stack) => stack.markers.length), <int>[2, 2]);

    // The tilted map brings stacks that stand north of each other closer.
    List<ArtMarker> pairs(LatLng other) => <ArtMarker>[
          for (final name in ['a', 'b']) ...[
            _marker('here-$name', atMapPixel(0)),
            _marker('there-$name', other),
          ],
        ];
    final apart = symbolWidth * .8;
    expect(
        kubusClusterMarkersByCrowding(pairs(atMapPixel(apart)), zoom)
            .map((stack) => stack.markers.length),
        <int>[2, 2]);
    for (final x in [0.0, symbolWidth * .5]) {
      expect(kubusClusterMarkersByCrowding(pairs(atMapPixel(x, apart)), zoom),
          hasLength(1),
          reason: 'also when they stand beside and behind each other');
    }

    // A count of four digits is as wide as the whole drawing.
    List<ArtMarker> crowds(int count, double gap) => <ArtMarker>[
          for (var index = 0; index < count; index++) ...[
            _marker('a-$index', atMapPixel(0)),
            _marker('b-$index', atMapPixel(gap)),
          ],
        ];
    final gap = symbolWidth * .9;
    expect(kubusClusterMarkersByCrowding(crowds(40, gap), zoom), hasLength(2));
    expect(
        kubusClusterMarkersByCrowding(crowds(1000, gap), zoom), hasLength(1));

    // The more colours lie beneath a count, the further right it stands.
    List<ArtMarker> mixed(double other) => <ArtMarker>[
          for (var index = 0; index < 1000; index++)
            _marker('many-$index', atMapPixel(0),
                type: const <ArtMarkerType>[
                  ArtMarkerType.artwork,
                  ArtMarkerType.streetArt,
                  ArtMarkerType.event,
                ][index % 3]),
          for (final name in ['a', 'b'])
            _marker('few-$name', atMapPixel(other)),
        ];
    expect(kubusClusterMarkersByCrowding(mixed(symbolWidth * .8), zoom),
        hasLength(1));
    expect(kubusClusterMarkersByCrowding(mixed(-symbolWidth * .8), zoom),
        hasLength(2));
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
