import 'dart:async';

import 'package:art_kubus/features/map/nearby/public_programme_viewport_loader.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:art_kubus/utils/map_viewport_utils.dart';
import 'package:fake_async/fake_async.dart';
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
        truncatedMemory: Duration.zero,
      );
      expect(await loader.load(bounds), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(await loader.load(bounds), isTrue,
          reason: 'once the short memory is over, a truncated read is retried');
      expect(requests, 2);
      loader.dispose();
    });

    testWidgets('a truncated read is remembered for a minute for its own area',
        (tester) async {
      var requests = 0;
      var loaded = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, read) async {
          requests += 1;
          read.markTruncated();
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) => loaded += 1,
      );
      expect(await loader.load(bounds), isTrue);
      const nudged =
          GeoBounds(south: 45.95, west: 14.35, north: 46.25, east: 14.75);
      expect(await loader.load(nudged), isFalse,
          reason: 'a pan inside a truncated read costs no request');
      expect(requests, 1);
      expect(loaded, 1);
      await tester.pump(const Duration(seconds: 59));
      expect(await loader.load(nudged), isFalse);
      expect(requests, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(await loader.load(nudged), isTrue,
          reason: 'after the minute it reads again');
      expect(requests, 2);
      // An area it does not cover reads at once.
      expect(await loader.load(farAway), isTrue);
      expect(requests, 3);
      loader.dispose();
    });

    test('the margin never takes the request past the route limits', () {
      const wide = GeoBounds(south: 40, west: 0, north: 58, east: 26);
      final area = padded(wide);
      expect(area.north - area.south,
          lessThanOrEqualTo(kPublicVenueMaxLatitudeSpan));
      expect(area.east - area.west,
          lessThanOrEqualTo(kPublicVenueMaxLongitudeSpan));
      expect(MapViewportUtils.containsBounds(area, wide), isTrue);
      const full = GeoBounds(south: 30, west: 0, north: 50, east: 30);
      expect(padded(full), full, reason: 'already at the limit: no margin');
    });

    test('rounding never takes a padded span over the limit', () {
      // Known offenders: the pad is exactly (limit - span) / 2 per side on
      // paper, and the sum came out a few ulps over in floating point.
      for (final (south, north) in const [(-33.37, -21.595), (51.5, 66.4)]) {
        final area = padded(
          GeoBounds(south: south, west: 0, north: north, east: 10),
        );
        expect(area.north - area.south,
            lessThanOrEqualTo(kPublicVenueMaxLatitudeSpan),
            reason: 'south $south north $north');
      }
      var checked = 0;
      for (var span = 14.0; span <= 20.0; span += 0.0173) {
        for (var south = -60.0; south <= 60.0; south += 7.3171) {
          final area = padded(
            GeoBounds(south: south, west: 0, north: south + span, east: 10),
          );
          expect(area.north - area.south,
              lessThanOrEqualTo(kPublicVenueMaxLatitudeSpan),
              reason: 'south $south span $span');
          checked += 1;
        }
      }
      for (var span = 21.0; span <= 30.0; span += 0.0191) {
        for (var west = -120.0; west <= 120.0; west += 9.1337) {
          final area = padded(
            GeoBounds(south: 10, west: west, north: 15, east: west + span),
          );
          expect(area.east - area.west,
              lessThanOrEqualTo(kPublicVenueMaxLongitudeSpan),
              reason: 'west $west span $span');
          checked += 1;
        }
      }
      expect(checked, greaterThan(5000));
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

  group('a failed read is retried without waiting for the camera', () {
    testWidgets('after 15 s, then 60 s, then it stops', (tester) async {
      var requests = 0;
      var failures = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
          requests += 1;
          throw StateError('offline');
        },
        onLoaded: (_) {},
        onFailure: (_) => failures += 1,
      );
      var measured = 0;
      loader.scheduleLoad(() async {
        measured += 1;
        return bounds;
      });
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 1);
      await tester.pump(const Duration(seconds: 14));
      expect(requests, 1, reason: 'not before 15 s');
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 2, reason: 'first retry');
      await tester.pump(const Duration(seconds: 59));
      expect(requests, 2);
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 3, reason: 'second retry');
      await tester.pump(const Duration(minutes: 10));
      expect(requests, 3, reason: 'then it waits for the next idle');
      expect(failures, 3);
      expect(measured, 3, reason: 'each retry measures the viewport anew');
      loader.dispose();
    });

    testWidgets('a retry that succeeds ends the cycle and counts anew',
        (tester) async {
      var requests = 0;
      var failing = true;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
          requests += 1;
          if (failing) throw StateError('offline');
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 1);
      failing = false;
      await tester.pump(const Duration(seconds: 15));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 2);
      await tester.pump(const Duration(minutes: 5));
      expect(requests, 2, reason: 'a read that succeeded schedules nothing');
      loader.dispose();
    });

    testWidgets('a new idle replaces a waiting retry and starts the count over',
        (tester) async {
      final areas = <GeoBounds>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, __) async {
          areas.add(area);
          throw StateError('offline');
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(areas, hasLength(1));
      await tester.pump(const Duration(seconds: 10));
      loader.scheduleLoad(() async => farAway);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(areas, [padded(bounds), padded(farAway)],
          reason: 'the idle read the new place; the old retry is gone');
      await tester.pump(const Duration(seconds: 15));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(areas, hasLength(3), reason: 'the new read has its own retries');
      expect(areas.last, padded(farAway));
      loader.dispose();
    });

    testWidgets('dispose drops a waiting retry', (tester) async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
          requests += 1;
          throw StateError('offline');
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      loader.dispose();
      await tester.pump(const Duration(minutes: 5));
      expect(requests, 1);
    });

    testWidgets('a failure does not push a newer waiting idle back',
        (tester) async {
      final first = Completer<List<PublicVenueProjection>>();
      final areas = <GeoBounds>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) {
          areas.add(area);
          return area == padded(bounds)
              ? first.future
              : Future.value(const <PublicVenueProjection>[]);
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(areas, [padded(bounds)]);
      await tester.pump(const Duration(milliseconds: 100));
      loader.scheduleLoad(() async => farAway);
      first.completeError(StateError('offline'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(areas, [padded(bounds), padded(farAway)],
          reason: 'the newer idle read 400 ms later, not 15 s');
      loader.dispose();
    });

    testWidgets('a failure still retries when the newer idle loaded nothing',
        (tester) async {
      final first = Completer<List<PublicVenueProjection>>();
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) {
          requests += 1;
          return requests == 1
              ? first.future
              : Future.value(const <PublicVenueProjection>[]);
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      // An idle inside the area already on its way: it reads nothing.
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 1);
      first.completeError(StateError('offline'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(seconds: 15));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 2, reason: 'the retry is not lost');
      loader.dispose();
    });

    testWidgets('a failure still retries when a newer idle had no viewport',
        (tester) async {
      final first = Completer<List<PublicVenueProjection>>();
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) {
          requests += 1;
          return requests == 1
              ? first.future
              : Future.value(const <PublicVenueProjection>[]);
        },
        onLoaded: (_) {},
      );
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      // The next idle cannot measure the viewport (the map gave none).
      loader.scheduleLoad(() async => null);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      first.completeError(StateError('offline'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(seconds: 15));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 2, reason: 'that idle is done with, so the retry runs');
      loader.dispose();
    });

    testWidgets('a failure of a superseded read schedules no retry',
        (tester) async {
      final first = Completer<List<PublicVenueProjection>>();
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) {
          requests += 1;
          return area == padded(bounds)
              ? first.future
              : Future.value(const <PublicVenueProjection>[]);
        },
        onLoaded: (_) {},
      );
      final stale = loader.load(bounds);
      await tester.runAsync(() => loader.load(farAway));
      first.completeError(StateError('late failure'));
      await tester.runAsync(() => stale);
      await tester.pump(const Duration(minutes: 5));
      expect(requests, 2);
      loader.dispose();
    });
  });

  group('a view the read refuses is never taken as read', () {
    const wide = GeoBounds(south: 35, west: -10, north: 60, east: 30);

    test('isReadable follows the route limits, dateline included', () {
      expect(PublicProgrammeViewportLoader.isReadable(bounds), isTrue);
      expect(PublicProgrammeViewportLoader.isReadable(wide), isFalse);
      expect(
        PublicProgrammeViewportLoader.isReadable(
          const GeoBounds(south: 0, west: 0, north: 20, east: 30),
        ),
        isTrue,
        reason: 'exactly the limits',
      );
      expect(
        PublicProgrammeViewportLoader.isReadable(
          const GeoBounds(south: 0, west: 0, north: 20.1, east: 30),
        ),
        isFalse,
      );
      expect(
        PublicProgrammeViewportLoader.isReadable(
          const GeoBounds(south: 0, west: 170, north: 5, east: -170),
        ),
        isTrue,
        reason: 'a crossing 20 degrees wide',
      );
      expect(
        PublicProgrammeViewportLoader.isReadable(
          const GeoBounds(south: 0, west: 100, north: 5, east: -100),
        ),
        isFalse,
        reason: 'a crossing 160 degrees wide',
      );
    });

    test('a view inside a too wide one is read, not skipped as covered',
        () async {
      final requests = <GeoBounds>[];
      final loads = <int>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) async {
          requests.add(area);
          return const <PublicVenueProjection>[];
        },
        onLoaded: (venues) => loads.add(venues.length),
      );
      expect(await loader.load(wide), isFalse);
      expect(requests, isEmpty, reason: 'a refused box costs no request');
      expect(loads, [0], reason: 'the flags are cleared, as at world scale');
      expect(await loader.load(bounds), isTrue);
      expect(requests, [padded(bounds)]);
    });

    test('a wide view after a read clears it, and the place is read again',
        () async {
      final requests = <GeoBounds>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) async {
          requests.add(area);
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      expect(await loader.load(bounds), isTrue);
      expect(await loader.load(wide), isFalse);
      expect(await loader.load(bounds), isTrue);
      expect(requests, hasLength(2));
    });

    test('a wide view drops the read on its way', () async {
      final pending = Completer<List<PublicVenueProjection>>();
      var loads = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) => pending.future,
        onLoaded: (_) => loads += 1,
      );
      final first = loader.load(bounds);
      expect(await loader.load(wide), isFalse);
      expect(loads, 1, reason: 'the wide view cleared the flags');
      pending.complete(const <PublicVenueProjection>[]);
      expect(await first, isFalse);
      expect(loads, 1, reason: 'the late answer is ignored');
    });
  });

  group('what the receiver does is not the read', () {
    testWidgets('a throw in onLoaded is no failed read and starts no retry',
        (tester) async {
      var requests = 0;
      var failures = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
          requests += 1;
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) => throw StateError('rebuild failed'),
        onFailure: (_) => failures += 1,
      );
      expect(await tester.runAsync(() => loader.load(bounds)), isTrue);
      expect(failures, 0);
      await tester.pump(const Duration(minutes: 5));
      expect(requests, 1);
      expect(await tester.runAsync(() => loader.load(bounds)), isFalse,
          reason: 'the read was taken as made');
      loader.dispose();
    });
  });

  group('every receiver is guarded, not only onLoaded', () {
    testWidgets('a throw in onLoading leaves the area readable',
        (tester) async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
          requests += 1;
          return const <PublicVenueProjection>[];
        },
        onLoading: () => throw StateError('rebuild failed'),
        onLoaded: (_) {},
      );
      expect(await tester.runAsync(() => loader.load(bounds)), isTrue);
      expect(requests, 1, reason: 'the read went ahead and was taken');
      loader.dispose();
    });

    testWidgets('a throw in onLoading does not leave the area in flight',
        (tester) async {
      final response = Completer<List<PublicVenueProjection>>();
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) {
          requests += 1;
          return requests == 1
              ? response.future
              : Future.value(const <PublicVenueProjection>[]);
        },
        onLoading: () => throw StateError('rebuild failed'),
        onLoaded: (_) {},
      );
      final first = loader.load(bounds);
      response.completeError(StateError('offline'));
      expect(await tester.runAsync(() => first), isFalse);
      expect(await tester.runAsync(() => loader.load(bounds)), isTrue,
          reason:
              'the failed read did not leave its area marked as on the way');
      expect(requests, 2);
      loader.dispose();
    });

    testWidgets('a throw in onFailure still schedules the retry',
        (tester) async {
      var requests = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) async {
          requests += 1;
          if (requests == 1) throw StateError('offline');
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
        onFailure: (_) => throw StateError('report failed'),
      );
      loader.scheduleLoad(() async => bounds);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 1);
      await tester.pump(const Duration(seconds: 15));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(requests, 2, reason: 'the retry is not lost to the throw');
      expect(tester.takeException(), isNull);
      loader.dispose();
    });
  });

  group('invalidate makes the next load read again', () {
    test('a covered area is read again, the flags are left to the caller',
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
      expect(await loader.load(bounds), isFalse);
      loader.invalidate();
      expect(await loader.load(bounds), isTrue);
      expect(requests, 2);
      loader.dispose();
    });
  });

  group('a scheduled load whose viewport is still being measured', () {
    testWidgets('does not read when a newer idle arrived meanwhile',
        (tester) async {
      final areas = <GeoBounds>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) async {
          areas.add(area);
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      final measuring = Completer<GeoBounds?>();
      loader.scheduleLoad(() => measuring.future);
      await tester.pump(const Duration(milliseconds: 400));
      loader.scheduleLoad(() async => farAway);
      measuring.complete(bounds);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(areas, [padded(farAway)],
          reason:
              'the stale measurement is dropped, only the newer idle reads');
      loader.dispose();
    });

    testWidgets('does not read when an immediate load came meanwhile',
        (tester) async {
      final areas = <GeoBounds>[];
      final loader = PublicProgrammeViewportLoader(
        fetch: (area, _) async {
          areas.add(area);
          return const <PublicVenueProjection>[];
        },
        onLoaded: (_) {},
      );
      final measuring = Completer<GeoBounds?>();
      loader.scheduleLoad(() => measuring.future);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => loader.load(farAway));
      measuring.complete(bounds);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(areas, [padded(farAway)],
          reason: 'the immediate load made the measured one stale');
      loader.dispose();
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

  group('suspended while the map is hidden', () {
    test('schedules, sends and retries nothing, then reads once on resume', () {
      fakeAsync((async) {
        var attempts = 0;
        var failing = true;
        var failures = 0;
        final loader = PublicProgrammeViewportLoader(
          fetch: (_, __) async {
            attempts += 1;
            if (failing) throw StateError('offline');
            return const <PublicVenueProjection>[];
          },
          onLoaded: (_) {},
          onFailure: (_) => failures += 1,
        );
        Future<GeoBounds?> viewport() async => bounds;

        // A failed read has a retry waiting; hiding the map cancels it.
        loader.scheduleLoad(viewport);
        async.elapse(const Duration(seconds: 1));
        expect(attempts, 1);
        expect(failures, 1);
        loader.suspend();
        expect(loader.isSuspended, isTrue);
        async.elapse(const Duration(minutes: 5));
        expect(attempts, 1, reason: 'no retry while suspended');

        // Nothing is scheduled or loaded while suspended.
        loader.scheduleLoad(viewport);
        async.elapse(const Duration(minutes: 1));
        unawaited(loader.load(bounds));
        async.flushMicrotasks();
        expect(attempts, 1);

        // Back: one read of the viewport, however often it was asked for.
        failing = false;
        expect(loader.resume(), isTrue);
        expect(loader.resume(), isFalse);
        loader.scheduleLoad(viewport);
        loader.scheduleLoad(viewport);
        async.elapse(const Duration(seconds: 1));
        expect(attempts, 2);
        loader.dispose();
      });
    });

    test('a debounce wait or a measurement under way is cancelled', () {
      fakeAsync((async) {
        var attempts = 0;
        final measuring = Completer<GeoBounds?>();
        final loader = PublicProgrammeViewportLoader(
          fetch: (_, __) async {
            attempts += 1;
            return const <PublicVenueProjection>[];
          },
          onLoaded: (_) {},
        );
        loader.scheduleLoad(() => measuring.future);
        async.elapse(const Duration(seconds: 1));
        loader.suspend();
        measuring.complete(bounds);
        async.flushMicrotasks();
        expect(attempts, 0);
        loader.dispose();
      });
    });

    test('a debounce wait that has not fired yet is cancelled', () {
      fakeAsync((async) {
        var measured = 0;
        var attempts = 0;
        final loader = PublicProgrammeViewportLoader(
          fetch: (_, __) async {
            attempts += 1;
            return const <PublicVenueProjection>[];
          },
          onLoaded: (_) {},
        );
        loader.scheduleLoad(() async {
          measured += 1;
          return bounds;
        });
        async.elapse(const Duration(milliseconds: 100));
        loader.suspend();
        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();
        expect(measured, 0, reason: 'the hidden map is not measured');
        expect(attempts, 0);
        loader.dispose();
      });
    });

    test('a read on the wire is dropped and what was read is forgotten',
        () async {
      final response = Completer<List<PublicVenueProjection>>();
      var attempts = 0;
      var loaded = 0;
      final loader = PublicProgrammeViewportLoader(
        fetch: (_, __) {
          attempts += 1;
          return attempts == 1
              ? response.future
              : Future.value(const <PublicVenueProjection>[]);
        },
        onLoaded: (_) => loaded += 1,
      );
      final first = loader.load(bounds);
      loader.suspend();
      response.complete(const <PublicVenueProjection>[]);
      expect(await first, isFalse);
      expect(loaded, 0, reason: 'a hidden map takes no result');
      loader.resume();
      expect(await loader.load(bounds), isTrue,
          reason: 'the area is read again, not taken as covered');
      expect(attempts, 2);
    });
  });
}
