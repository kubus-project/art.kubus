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

  test('returning to the previous viewport supersedes a pending pan', () async {
    const other = GeoBounds(south: 47, west: 16, north: 49, east: 17);
    final pending = Completer<List<PublicVenueProjection>>();
    final requests = <GeoBounds>[];
    var updates = 0;
    final loader = PublicProgrammeViewportLoader(
      fetch: (area) {
        requests.add(area);
        return area == other ? pending.future : Future.value(const []);
      },
      onLoaded: (_) => updates++,
    );
    expect(await loader.load(bounds), isTrue);
    final pan = loader.load(other);
    final returned = await loader.load(bounds);
    pending.complete(const []);
    expect(returned, isTrue);
    expect(await pan, isFalse);
    expect(requests, [bounds, other, bounds]);
    expect(updates, 2);
  });

  group('camera idles are debounced', () {
    testWidgets('several idles in quick succession make one request',
        (tester) async {
      final requests = <GeoBounds>[];
      var measured = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (area) async {
          requests.add(area);
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      for (var i = 0; i < 6; i++) {
        loader.scheduleLoad(() async {
          measured += 1;
          return GeoBounds(
            south: 45.9 + i / 100,
            west: 14.3,
            north: 46.2,
            east: 14.7,
          );
        });
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(requests, isEmpty, reason: 'still inside the debounce window');
      await tester.pump(const Duration(milliseconds: 400));
      expect(measured, 1, reason: 'only the last idle measures the viewport');
      expect(requests, hasLength(1));
      expect(requests.single.south, closeTo(45.95, 1e-9),
          reason: 'the request is for the last idle');
      loader.dispose();
    });

    testWidgets('an immediate load replaces a waiting scheduled one',
        (tester) async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_) async {
          requests += 1;
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      await tester.runAsync(() => loader.load(bounds));
      await tester.pump(const Duration(seconds: 1));
      expect(requests, 1);
      loader.dispose();
    });

    testWidgets('dispose drops a scheduled load before it is sent',
        (tester) async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_) async {
          requests += 1;
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      loader.dispose();
      await tester.pump(const Duration(seconds: 1));
      expect(requests, 0);
    });
  });

  test('a superseded request is reported as such to a paged fetch', () async {
    const other = GeoBounds(south: 47, west: 16, north: 49, east: 17);
    final firstPage = Completer<void>();
    late PublicProgrammeViewportLoader loader;
    final askedAfterFirstPage = <bool>[];
    loader = PublicProgrammeViewportLoader(
      fetch: (area) async {
        if (area == bounds) {
          await firstPage.future;
          // What the API does between pages.
          askedAfterFirstPage.add(loader.isSuperseded(area));
        }
        return const <PublicVenueProjection>[];
      },
      onLoaded: (_) {},
    );
    final first = loader.load(bounds);
    expect(loader.isSuperseded(bounds), isFalse);
    final second = loader.load(other);
    firstPage.complete();
    await Future.wait([first, second]);
    expect(askedAfterFirstPage, [true],
        reason: 'the older read learns it was replaced and stops paging');
  });
}
