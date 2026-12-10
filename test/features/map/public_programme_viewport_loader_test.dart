import 'dart:async';

import 'package:art_kubus/features/map/nearby/public_programme_viewport_loader.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bounds = GeoBounds(south: 45.9, west: 14.3, north: 46.2, east: 14.7);

  test('failed viewport read can retry same bounds', () async {
    var attempts = 0;
    List<PublicVenueProjection>? loaded;
    final loader = PublicProgrammeViewportLoader(
      fetch: (_) async {
        attempts += 1;
        if (attempts == 1) throw StateError('temporary failure');
        return const <PublicVenueProjection>[];
      },
      onLoaded: (venues) => loaded = venues,
    );

    expect(await loader.load(bounds), isFalse);
    expect(attempts, 1);
    expect(await loader.load(bounds), isTrue);
    expect(attempts, 2);
    expect(loaded, isEmpty);
  });

  test('same in-flight viewport is coalesced', () async {
    final response = Completer<List<PublicVenueProjection>>();
    var attempts = 0;
    final loader = PublicProgrammeViewportLoader(
      fetch: (_) {
        attempts += 1;
        return response.future;
      },
      onLoaded: (_) {},
    );

    final first = loader.load(bounds);
    expect(await loader.load(bounds), isFalse);
    expect(attempts, 1);
    response.complete(const <PublicVenueProjection>[]);
    expect(await first, isTrue);
    expect(await loader.load(bounds), isFalse);
    expect(attempts, 1);
  });
}
