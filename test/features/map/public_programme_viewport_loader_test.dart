import 'dart:async';

import 'package:art_kubus/features/map/nearby/public_programme_viewport_loader.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:art_kubus/utils/map_viewport_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bounds = GeoBounds(south: 45.9, west: 14.3, north: 46.2, east: 14.7);
  const farAway = GeoBounds(south: 47, west: 16, north: 49, east: 17);

  GeoBounds padded(GeoBounds viewport) =>
      PublicProgrammeViewportLoader.paddedViewport(viewport);

  test('failed viewport read can retry same bounds', () async {
    var attempts = 0;
    List<PublicVenueProjection>? loaded;
    final loader = PublicProgrammeViewportLoader(
      fetch: (_, __) async {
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
      fetch: (_, __) {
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
    final pending = Completer<List<PublicVenueProjection>>();
    final requests = <GeoBounds>[];
    var updates = 0;
    final loader = PublicProgrammeViewportLoader(
      fetch: (area, _) {
        requests.add(area);
        return area == padded(farAway)
            ? pending.future
            : Future.value(const <PublicVenueProjection>[]);
      },
      onLoaded: (_) => updates++,
    );
    expect(await loader.load(bounds), isTrue);
    final pan = loader.load(farAway);
    final returned = await loader.load(bounds);
    pending.complete(const <PublicVenueProjection>[]);
    expect(returned, isTrue);
    expect(await pan, isFalse);
    expect(requests, [padded(bounds), padded(farAway), padded(bounds)]);
    expect(updates, 2);
  });

  group('the read covers a margin around the viewport', () {
    test('the request is the viewport plus its margin', () async {
      GeoBounds? requested;
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) async {
          requested = area;
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      await loader.load(bounds);
      expect(requested, padded(bounds));
      expect(MapViewportUtils.containsBounds(requested!, bounds), isTrue);
      expect(
        requested!.north - requested!.south,
        closeTo((bounds.north - bounds.south) * 1.7, 1e-9),
      );
    });

    test('a small pan inside the last complete read costs no request',
        () async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
          requests += 1;
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      expect(await loader.load(bounds), isTrue);
      const nudged =
          GeoBounds(south: 45.95, west: 14.35, north: 46.25, east: 14.75);
      expect(await loader.load(nudged), isFalse);
      expect(requests, 1);
      // A pan that leaves the margin reads again.
      const beyond =
          GeoBounds(south: 46.4, west: 14.9, north: 46.7, east: 15.3);
      expect(await loader.load(beyond), isTrue);
      expect(requests, 2);
    });

    test('a read that stopped short is not taken as covering the area',
        () async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, read) async {
          requests += 1;
          read.markTruncated();
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      expect(await loader.load(bounds), isTrue);
      expect(await loader.load(bounds), isTrue,
          reason: 'a truncated read is retried, not remembered');
      expect(requests, 2);
    });

    test('the margin never takes the request past the route limits', () {
      const wide = GeoBounds(south: 40, west: 0, north: 58, east: 26);
      final area = padded(wide);
      expect(area.north - area.south,
          lessThanOrEqualTo(kPublicVenueMaxLatitudeSpan + 1e-9));
      expect(area.east - area.west,
          lessThanOrEqualTo(kPublicVenueMaxLongitudeSpan + 1e-9));
      expect(MapViewportUtils.containsBounds(area, wide), isTrue);
      const full = GeoBounds(south: 30, west: 0, north: 50, east: 30);
      expect(padded(full), full, reason: 'already at the limit: no margin');
    });

    test('latitudes and longitudes stay on the globe', () {
      const polar = GeoBounds(south: 80, west: 170, north: 89, east: 179);
      final area = padded(polar);
      expect(area.north, lessThanOrEqualTo(90));
      expect(area.east, lessThanOrEqualTo(180));
    });

    test('a dateline crossing is left as it is', () {
      const crossing = GeoBounds(south: 10, west: 170, north: 20, east: -170);
      expect(padded(crossing), crossing);
    });
  });

  group('camera idles are debounced', () {
    testWidgets('several idles in quick succession make one request',
        (tester) async {
      final requests = <GeoBounds>[];
      var measured = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) async {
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
      // The viewport of the last idle (south 45.95), with its margin.
      const last = GeoBounds(south: 45.95, west: 14.3, north: 46.2, east: 14.7);
      expect(requests.single.south, closeTo(padded(last).south, 1e-9),
          reason: 'the request is for the last idle');
      loader.dispose();
    });

    testWidgets('an immediate load replaces a waiting scheduled one',
        (tester) async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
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
        fetch: (_, __) async {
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

  group('a superseded request is told so', () {
    test('a read replaced by a read of another area stops paging', () async {
      final firstPage = Completer<void>();
      final askedAfterFirstPage = <bool>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, read) async {
          if (area == padded(bounds)) {
            await firstPage.future;
            // What the API does between pages.
            askedAfterFirstPage.add(read.isSuperseded);
          }
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      final first = loader.load(bounds);
      final second = loader.load(farAway);
      firstPage.complete();
      await Future.wait([first, second]);
      expect(askedAfterFirstPage, [true],
          reason: 'the older read learns it was replaced and stops paging');
    });

    test('A, then B, then A again: the first read A still stops', () async {
      final firstPage = Completer<void>();
      final secondPending = Completer<List<PublicVenueProjection>>();
      var fetches = 0;
      final askedAfterFirstPage = <bool>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, read) async {
          fetches += 1;
          if (fetches == 1) {
            await firstPage.future;
            askedAfterFirstPage.add(read.isSuperseded);
            return const <PublicVenueProjection>[];
          }
          if (fetches == 2) return secondPending.future;
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      final a1 = loader.load(bounds);
      final b = loader.load(farAway);
      final a2 = loader.load(bounds);
      firstPage.complete();
      secondPending.complete(const <PublicVenueProjection>[]);
      await Future.wait([a1, b, a2]);
      expect(fetches, 3);
      expect(askedAfterFirstPage, [true],
          reason: 'read A is told it was replaced although the area that '
              'replaced it equals its own');
    });

    test('the current read is not superseded, and dispose supersedes it',
        () async {
      final gate = Completer<void>();
      final seen = <bool>[];
      late ProgrammeReadControl control;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, read) async {
          control = read;
          seen.add(read.isSuperseded);
          await gate.future;
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      final pending = loader.load(bounds);
      await Future<void>.delayed(Duration.zero);
      expect(seen, [false]);
      loader.dispose();
      expect(control.isSuperseded, isTrue);
      gate.complete();
      await pending;
    });
  });
}
