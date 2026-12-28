import 'dart:async';
import 'dart:io';

import 'package:art_kubus/features/map/controller/map_target_coordinator.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

ArtMarker _marker({
  required String id,
  String? artworkId,
  String? subjectId,
  String? subjectType,
  LatLng position = const LatLng(46.0569, 14.5058),
}) {
  return ArtMarker(
    id: id,
    name: id,
    description: '',
    position: position,
    artworkId: artworkId,
    type: ArtMarkerType.artwork,
    metadata: <String, dynamic>{
      if (subjectId != null) 'subjectId': subjectId,
      if (subjectType != null) 'subjectType': subjectType,
    },
    createdAt: DateTime(2024),
    createdBy: 'tester',
  );
}

class _Harness {
  _Harness({
    this.markerById,
    this.markersByArtwork = const <ArtMarker>[],
    this.markersFromTarget = const <ArtMarker>[],
    this.throwDuringFetch = false,
    this.fetchError,
    this.relationError,
    this.throwDuringMove = false,
    this.onTargetSubmitted,
  }) {
    coordinator = MapTargetCoordinator(
      loadedMarkers: () => markers,
      fetchMarkerById: (id) async {
        events.add('fetch-marker:$id');
        if (fetchError != null) throw fetchError!;
        if (throwDuringFetch) throw StateError('fetch failed');
        final pending = markerFetchCompleter;
        return pending == null ? markerById : pending.future;
      },
      fetchMarkersByArtwork: (id) async {
        events.add('fetch-artwork:$id');
        if (relationError != null) throw relationError!;
        return markersByArtwork;
      },
      loadMarkersAround: (position) async {
        events.add('load-around');
        targetLoadPosition = position;
        for (final marker in markersFromTarget) {
          markers.removeWhere((item) => item.id == marker.id);
          markers.add(marker);
        }
      },
      mergeMarkers: (items) {
        events.add('merge');
        for (final marker in items) {
          markers.removeWhere((item) => item.id == marker.id);
          markers.add(marker);
        }
      },
      moveCamera: (position, zoom) async {
        events.add('move');
        if (throwDuringMove) throw StateError('camera failed');
        final flight = moveCompleter;
        if (flight != null) await flight.future;
        movedPosition = position;
        movedZoom = zoom;
      },
      awaitCameraArrival: (position, zoom) async {
        events.add('arrive-wait');
        final pending = arrivalCompleter;
        if (pending != null) await pending.future;
        events.add('arrived');
      },
      selectMarker: (marker) {
        events.add('select:${marker.id}');
        selectedMarker = marker;
      },
      setPinnedMarker: (id) {
        events.add('pin:$id');
        pinnedMarkerId = id;
      },
      showFallback: (_, result) {
        events.add('fallback:${result.name}');
      },
      onTerminal: (_, result) {
        events.add('terminal:${result.name}');
      },
      onTargetSubmitted: onTargetSubmitted,
    );
  }

  final ArtMarker? markerById;
  final List<ArtMarker> markersByArtwork;
  final List<ArtMarker> markersFromTarget;
  final bool throwDuringFetch;
  final Object? fetchError;
  final Object? relationError;
  final bool throwDuringMove;
  final void Function()? onTargetSubmitted;
  final List<ArtMarker> markers = <ArtMarker>[];
  final List<String> events = <String>[];
  Completer<ArtMarker?>? markerFetchCompleter;
  Completer<void>? arrivalCompleter;
  Completer<void>? moveCompleter;
  late final MapTargetCoordinator coordinator;
  ArtMarker? selectedMarker;
  LatLng? targetLoadPosition;
  LatLng? movedPosition;
  double? movedZoom;
  String? pinnedMarkerId;

  Future<void> settle() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('a target asked with the map away waits for the next one', () async {
    final harness = _Harness(markerById: _marker(id: 'target'));
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true)
      ..setMapControllerReady(false);
    final future = harness.coordinator
        .submit(const MapTargetIntent(exactMarkerId: 'target'));
    await harness.settle();
    expect(harness.events, isNot(contains('move')));
    expect(harness.events, isNot(contains('select:target')));

    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);
    await harness.settle();
    expect(harness.events, containsAll(<String>['move', 'select:target']));
    harness.coordinator.acknowledgeOverlay('target');
    expect(await future, MapTargetResult.overlayOpened);
  });

  for (final overlay in const <bool>[false, true]) {
    test(
        'a map taken away ${overlay ? 'before its card opens' : 'mid flight'} '
        'is selected on again, on the next one', () async {
      final harness = _Harness(markerById: _marker(id: 'target'));
      final flight = Completer<void>();
      if (!overlay) harness.arrivalCompleter = flight;
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      harness.coordinator
          .submit(const MapTargetIntent(exactMarkerId: 'target'));
      await harness.settle();
      harness.coordinator.setMapControllerReady(false);
      // Detaching releases the flight.
      if (!overlay) flight.complete();
      await harness.settle();
      final selections = overlay ? 1 : 0;
      expect(harness.events.where((e) => e == 'select:target'),
          hasLength(selections));

      harness.arrivalCompleter = null;
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      await harness.settle();
      expect(harness.events.where((e) => e == 'select:target'),
          hasLength(selections + 1));
    });
  }

  test('coordinates only: a map taken away mid move is moved again', () async {
    final harness = _Harness();
    final flight = Completer<void>();
    harness.moveCompleter = flight;
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);
    final future = harness.coordinator.submit(const MapTargetIntent(
        exactMarkerId: 'missing',
        preferredPosition: LatLng(46.05, 14.5),
        minZoom: 15));
    await harness.settle();
    expect(harness.events.where((e) => e == 'move'), hasLength(1));
    harness.coordinator.setMapControllerReady(false);
    // The answer for the map that is gone.
    flight.complete();
    await harness.settle();
    expect(harness.events.where((e) => e.startsWith('terminal')), isEmpty);

    harness.moveCompleter = null;
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);
    expect(await future, MapTargetResult.coordinatesOnly);
    expect(harness.events.where((e) => e == 'move'), hasLength(2));
  });

  test(
      'the marker is selected only after the camera has arrived, never while '
      'the flight is still under way', () async {
    final target = _marker(id: 'target');
    final harness = _Harness(markerById: target)
      ..arrivalCompleter = Completer<void>();
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'target'),
    );
    await harness.settle();

    // The move was issued and the coordinator is waiting for arrival: nothing
    // is selected, so no camera event of the flight can dismiss a selection.
    expect(harness.events, contains('move'));
    expect(harness.events, contains('arrive-wait'));
    expect(harness.events.where((e) => e.startsWith('select:')), isEmpty);
    expect(harness.coordinator.phase, MapTargetPhase.movingCamera);

    harness.arrivalCompleter!.complete();
    await harness.settle();

    expect(harness.events.indexOf('arrived'),
        lessThan(harness.events.indexOf('select:target')));
    expect(harness.coordinator.phase, MapTargetPhase.waitingForOverlay);

    harness.coordinator.acknowledgeOverlay('target');
    expect(await future, MapTargetResult.overlayOpened);
    expect(harness.events.where((e) => e.startsWith('select:')), hasLength(1));
  });

  test('a target replaced during the flight is never selected', () async {
    final first = _marker(id: 'first', position: const LatLng(46.05, 14.5));
    final second = _marker(id: 'second', position: const LatLng(46.06, 14.51));
    var submittedTargets = 0;
    final harness = _Harness(
      markerById: first,
      onTargetSubmitted: () => submittedTargets++,
    )..arrivalCompleter = Completer<void>();
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);

    final firstResult = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'first'),
    );
    await harness.settle();
    expect(submittedTargets, 1);
    expect(harness.events.where((e) => e.startsWith('select:')), isEmpty);

    harness.markers.add(second);
    final secondResult = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'second'),
    );
    expect(submittedTargets, 2,
        reason: 'replacement is reported before the first flight unwinds');
    expect(await firstResult, MapTargetResult.superseded);

    harness.arrivalCompleter!.complete();
    await harness.settle();
    expect(harness.events.where((e) => e == 'select:first'), isEmpty);
    expect(harness.events, contains('select:second'));
    expect(harness.coordinator.phase, MapTargetPhase.waitingForOverlay);
    harness.coordinator.acknowledgeOverlay('second');
    expect(await secondResult, MapTargetResult.overlayOpened);
  });

  test('resubmitting the same target does not report a target replacement',
      () async {
    var submittedTargets = 0;
    final harness = _Harness(
      onTargetSubmitted: () => submittedTargets++,
    );
    const target = MapTargetIntent(exactMarkerId: 'same');

    final first = harness.coordinator.submit(target);
    final repeated = harness.coordinator.submit(target);

    expect(await first, MapTargetResult.superseded);
    expect(submittedTargets, 1);
    harness.coordinator.dispose();
    expect(await repeated, MapTargetResult.cancelled);
  });

  test(
      'an exact marker target that is not loaded is fetched, never replaced by '
      'an unrelated loaded marker', () async {
    final target = _marker(
      id: 'zz-target',
      position: const LatLng(45.8050, 15.9267),
    );
    final harness = _Harness(markerById: target);
    // Lower id than the target: the resolver's deterministic fallback would
    // pick it, which is how a cold /map/<id> link selected the wrong marker.
    harness.markers.add(
      _marker(id: '00-unrelated', position: const LatLng(48.5, 15.7)),
    );
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'zz-target'),
    );
    await harness.settle();

    expect(
        harness.events,
        containsAllInOrder(<String>[
          'fetch-marker:zz-target',
          'merge',
          'pin:zz-target',
          'move',
          'select:zz-target',
        ]));
    expect(harness.events, isNot(contains('select:00-unrelated')));
    expect(harness.movedPosition, const LatLng(45.8050, 15.9267));
    harness.coordinator.acknowledgeOverlay('zz-target');
    expect(await future, MapTargetResult.overlayOpened);
  });

  test(
      'an unknown exact marker with a preferred position falls back to '
      'coordinates, not to an unrelated nearby marker', () async {
    final harness = _Harness();
    harness.markers.add(
      _marker(id: '00-nearby', position: const LatLng(45.8051, 15.9268)),
    );
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);

    final result = await harness.coordinator.submit(
      const MapTargetIntent(
        exactMarkerId: 'missing',
        preferredPosition: LatLng(45.8050, 15.9267),
        preferredLabel: '00-nearby',
      ),
    );

    expect(result, MapTargetResult.coordinatesOnly);
    expect(harness.events, isNot(contains('select:00-nearby')));
    expect(harness.movedPosition, const LatLng(45.8050, 15.9267));
  });

  test('an unknown exact marker with no position reports not found', () async {
    final harness = _Harness();
    harness.markers.add(_marker(id: '00-unrelated'));
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);

    final result = await harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'missing'),
    );

    expect(result, MapTargetResult.notFound);
    expect(harness.events, isNot(contains('select:00-unrelated')));
  });

  test('waits for map and style, then completes only after overlay ack',
      () async {
    final marker = _marker(id: 'm1', artworkId: 'a1');
    final harness = _Harness(markerById: marker)
      ..markerFetchCompleter = Completer<ArtMarker?>();
    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'm1', artworkId: 'a1'),
    );
    var completed = false;
    future.then((_) => completed = true);

    await harness.settle();
    expect(harness.coordinator.phase, MapTargetPhase.waitingForMap);
    expect(harness.events, isEmpty);

    harness.coordinator.setMapControllerReady(true);
    await harness.settle();
    expect(harness.events, isEmpty);

    harness.coordinator.setStyleReady(true);
    await harness.settle();
    expect(harness.events, <String>['fetch-marker:m1']);
    expect(completed, isFalse);

    harness.markerFetchCompleter!.complete(marker);
    await harness.settle();
    expect(
      harness.events,
      containsAllInOrder(<String>[
        'merge',
        'pin:m1',
        'move',
        'select:m1',
      ]),
    );
    expect(harness.coordinator.phase, MapTargetPhase.waitingForOverlay);
    expect(completed, isFalse);

    harness.coordinator.acknowledgeOverlay('other');
    await harness.settle();
    expect(completed, isFalse);

    harness.coordinator.acknowledgeOverlay('m1');
    expect(await future, MapTargetResult.overlayOpened);
    expect(harness.pinnedMarkerId, 'm1');
  });

  test('pins before camera and uses de-cluster/spiderfy focus zoom', () async {
    final harness = _Harness()..markers.add(_marker(id: 'm1'));
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'm1', minZoom: 14),
    );
    await harness.settle();

    expect(harness.events.indexOf('pin:m1'),
        lessThan(harness.events.indexOf('move')));
    expect(harness.movedZoom, greaterThanOrEqualTo(17));
    harness.coordinator.acknowledgeOverlay('m1');
    expect(await future, MapTargetResult.overlayOpened);
  });

  for (final warmId in ['sibling', 'pin']) {
    test('a warm $warmId cannot override a moved exact artwork pin', () async {
      final moved = _marker(
        id: 'pin',
        artworkId: 'work',
        position: const LatLng(46.1, 14.6),
      );
      final harness = _Harness(markerById: moved)
        ..markers.add(_marker(id: warmId, artworkId: 'work'));
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      final future = harness.coordinator.submit(
        const MapTargetIntent(exactMarkerId: 'pin', artworkId: 'work'),
      );
      await harness.settle();
      expect(harness.selectedMarker?.id, 'pin');
      expect(harness.movedPosition, moved.position);
      expect(harness.events, isNot(contains('fetch-artwork:work')));
      harness.coordinator.acknowledgeOverlay('pin');
      expect(await future, MapTargetResult.overlayOpened);
    });
  }

  for (final hint in ['withdrawn', null]) {
    test('withdrawn artwork pin stays absent with hint $hint', () async {
      final stale = _marker(id: 'withdrawn', artworkId: 'work');
      final harness = _Harness(markersFromTarget: [stale])..markers.add(stale);
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      final future = harness.coordinator.submit(
        MapTargetIntent(
          exactMarkerId: hint,
          artworkId: 'work',
          preferredPosition: stale.position,
        ),
      );
      await harness.settle();
      expect(harness.selectedMarker, isNull);
      expect(harness.events, contains('fetch-artwork:work'));
      expect(await future, MapTargetResult.coordinatesOnly);
    });
  }

  test('a withdrawn hint cannot be restored by a stale relation', () async {
    final stale = _marker(id: 'withdrawn', artworkId: 'work');
    final linked = _marker(id: 'new', artworkId: 'work');
    final harness = _Harness(markersByArtwork: [
      stale,
      _marker(id: 'a', artworkId: 'work').copyWith(isPublic: false),
      _marker(id: 'b', artworkId: 'work').copyWith(isActive: false),
      linked,
    ]);
    harness.coordinator
      ..setMapControllerReady(true)
      ..setStyleReady(true);
    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'withdrawn', artworkId: 'work'),
    );
    await harness.settle();
    expect(harness.markers, [linked]);
    expect(harness.selectedMarker?.id, 'new');
    harness.coordinator.acknowledgeOverlay('new');
    expect(await future, MapTargetResult.overlayOpened);
  });

  for (final status in [429, 503]) {
    test('a warm unhinted artwork visit reports a $status relation outage',
        () async {
      final harness = _Harness(
        relationError: BackendApiRequestException(
          statusCode: status,
          path: '/api/art-markers/by-artwork/work',
        ),
      )..markers.add(_marker(id: 'stale', artworkId: 'work'));
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      final result = await harness.coordinator.submit(
        MapTargetIntent(
          artworkId: 'work',
          preferredPosition: status == 429 ? const LatLng(46, 14) : null,
        ),
      );
      expect(result, MapTargetResult.transientFailure);
      expect(harness.selectedMarker, isNull);
      expect(harness.events, isNot(contains('move')));
      expect(harness.events, contains('fallback:transientFailure'));
    });
  }

  test('a verified artwork marker opens without waiting for a second lookup',
      () async {
    final marker = _marker(id: 'map-pin', artworkId: 'work');
    final harness = _Harness(markerById: marker);
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'map-pin', artworkId: 'work'),
    );
    await harness.settle();

    expect(harness.events, isNot(contains('fetch-artwork:work')));
    expect(harness.selectedMarker?.id, 'map-pin');
    expect(harness.movedPosition, marker.position);
    harness.coordinator.acknowledgeOverlay('map-pin');
    expect(await future, MapTargetResult.overlayOpened);
  });

  test('a stale marker hint still requires the artwork relation', () async {
    final linked = _marker(id: 'linked', artworkId: 'work');
    final harness = _Harness(
      markerById: _marker(id: 'stale', artworkId: 'other'),
      markersByArtwork: [linked],
    );
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'stale', artworkId: 'work'),
    );
    await harness.settle();

    expect(harness.events, contains('fetch-artwork:work'));
    expect(harness.selectedMarker?.id, 'linked');
    harness.coordinator.acknowledgeOverlay('linked');
    expect(await future, MapTargetResult.overlayOpened);
  });

  test('resolves artwork through the authoritative artwork relation', () async {
    final marker = _marker(id: 'linked-marker', artworkId: 'artwork-1');
    final harness = _Harness(markersByArtwork: <ArtMarker>[marker]);
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(artworkId: 'artwork-1'),
    );
    await harness.settle();

    expect(harness.selectedMarker?.id, 'linked-marker');
    expect(harness.events, contains('fetch-artwork:artwork-1'));
    harness.coordinator.acknowledgeOverlay('linked-marker');
    expect(await future, MapTargetResult.overlayOpened);
  });

  test('rejects stale selection-token acknowledgement and completes once',
      () async {
    final harness = _Harness()..markers.add(_marker(id: 'm1'));
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'm1'),
    );
    var completions = 0;
    future.then((_) => completions += 1);
    await harness.settle();

    harness.coordinator.selectionChanged('m1', selectionToken: 12);
    harness.coordinator.acknowledgeOverlay('m1', selectionToken: 11);
    await harness.settle();
    expect(completions, 0);
    expect(harness.coordinator.phase, MapTargetPhase.waitingForOverlay);

    harness.coordinator.acknowledgeOverlay('m1', selectionToken: 12);
    expect(await future, MapTargetResult.overlayOpened);
    expect(completions, 1);

    harness.coordinator.acknowledgeOverlay('m1', selectionToken: 12);
    await harness.settle();
    expect(completions, 1);
    expect(harness.coordinator.phase, MapTargetPhase.completed);
  });

  test('missing marker centers on preferred coordinates without selection',
      () async {
    final harness = _Harness();
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);
    const position = LatLng(46.1, 14.6);

    final result = await harness.coordinator.submit(
      const MapTargetIntent(
        artworkId: 'missing-artwork',
        preferredPosition: position,
        minZoom: 16,
      ),
    );

    expect(result, MapTargetResult.coordinatesOnly);
    expect(harness.movedPosition, position);
    expect(harness.selectedMarker, isNull);
    expect(harness.events, contains('fallback:coordinatesOnly'));
  });

  test('loads and resolves an outside-viewport target around its coordinates',
      () async {
    const targetPosition = LatLng(48.8566, 2.3522);
    final targetMarker = _marker(
      id: 'target-marker',
      subjectId: 'target-subject',
      subjectType: 'place',
      position: targetPosition,
    );
    final harness = _Harness(markersFromTarget: <ArtMarker>[targetMarker]);
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);

    final future = harness.coordinator.submit(
      const MapTargetIntent(
        subjectId: 'target-subject',
        subjectType: 'place',
        preferredPosition: targetPosition,
      ),
    );
    await harness.settle();

    expect(harness.targetLoadPosition, targetPosition);
    expect(harness.selectedMarker?.id, 'target-marker');
    expect(
        harness.events,
        containsAllInOrder(<String>[
          'load-around',
          'pin:target-marker',
          'move',
          'select:target-marker',
        ]));
    harness.coordinator.acknowledgeOverlay('target-marker');
    expect(await future, MapTargetResult.overlayOpened);
  });

  test('missing target without coordinates reports not found without moving',
      () async {
    final harness = _Harness();
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);

    final result = await harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'missing-marker'),
    );

    expect(result, MapTargetResult.notFound);
    expect(harness.movedPosition, isNull);
    expect(harness.events, contains('fallback:notFound'));
  });

  test('supersession and disposal complete outstanding submit futures',
      () async {
    final harness = _Harness();
    final first = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'first'),
    );
    final second = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'second'),
    );

    expect(await first, MapTargetResult.superseded);
    harness.coordinator.dispose();
    expect(await second, MapTargetResult.cancelled);
  });

  test('thrown async callbacks fail terminally without hanging', () async {
    final fetchHarness = _Harness(throwDuringFetch: true);
    fetchHarness.coordinator.setMapControllerReady(true);
    fetchHarness.coordinator.setStyleReady(true);
    final fetchResult = await fetchHarness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'm1'),
    );
    // An unrecognised fetch failure may hide a marker that exists: it is a
    // transient failure, never a missing marker.
    expect(fetchResult, MapTargetResult.transientFailure);
    expect(fetchHarness.events, contains('fallback:transientFailure'));
    expect(fetchHarness.events, isNot(contains('fallback:notFound')));

    final moveHarness = _Harness(throwDuringMove: true)
      ..markers.add(_marker(id: 'm2'));
    moveHarness.coordinator.setMapControllerReady(true);
    moveHarness.coordinator.setStyleReady(true);
    final moveResult = await moveHarness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'm2'),
    );
    expect(moveResult, MapTargetResult.notFound);
    expect(moveHarness.pinnedMarkerId, isNull);
    expect(moveHarness.events, contains('fallback:notFound'));
  });

  test('selection dismissal clears a direct-target filter pin', () async {
    final harness = _Harness()..markers.add(_marker(id: 'm1'));
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);
    final future = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'm1'),
    );
    await harness.settle();
    harness.coordinator.acknowledgeOverlay('m1');
    await future;
    expect(harness.pinnedMarkerId, 'm1');

    harness.coordinator.selectionChanged(null);
    expect(harness.pinnedMarkerId, isNull);
    expect(harness.events.last, 'pin:null');
  });

  test('disposal does not ask the exiting map to refresh its pinned marker',
      () async {
    final harness = _Harness()..markers.add(_marker(id: 'm1'));
    harness.coordinator.setMapControllerReady(true);
    harness.coordinator.setStyleReady(true);
    final result = harness.coordinator.submit(
      const MapTargetIntent(exactMarkerId: 'm1'),
    );
    await harness.settle();
    expect(harness.pinnedMarkerId, 'm1');
    final eventsBeforeDisposal = List<String>.of(harness.events);

    harness.coordinator.dispose();

    expect(await result, MapTargetResult.cancelled);
    expect(harness.events, eventsBeforeDisposal);
  });

  group('public marker entry under a failed lookup', () {
    test('a 429 marker lookup is a transient failure, never a missing marker',
        () async {
      final harness = _Harness(
        fetchError: const BackendApiRequestException(
          statusCode: 429,
          path: '/api/art-markers/m1',
        ),
      );
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);

      final result = await harness.coordinator.submit(
        const MapTargetIntent(exactMarkerId: 'm1'),
      );

      expect(result, MapTargetResult.transientFailure);
      expect(harness.events, contains('fallback:transientFailure'));
      expect(harness.events, contains('terminal:transientFailure'));
      expect(harness.events, isNot(contains('fallback:notFound')));
      expect(harness.selectedMarker, isNull);
      expect(harness.pinnedMarkerId, isNull);
      expect(
        mapTargetEntryEffectFor(result),
        MapTargetEntryEffect.markFailed,
        reason: 'the public entry reports a failed handoff and keeps its '
            'address; it does not call entryUnresolved',
      );
    });

    for (final error in <Object>[
      Exception('Rate limit exceeded. Please retry shortly.'),
      Exception('Request failed: 500'),
      const SocketException('connection refused'),
      TimeoutException('timed out'),
    ]) {
      test('$error fails the lookup transiently', () async {
        final harness = _Harness(fetchError: error);
        harness.coordinator
          ..setMapControllerReady(true)
          ..setStyleReady(true);
        final result = await harness.coordinator.submit(
          const MapTargetIntent(exactMarkerId: 'm1'),
        );
        expect(result, MapTargetResult.transientFailure);
      });
    }

    test('a 404 marker lookup stays a missing marker', () async {
      final harness = _Harness(
        fetchError: const BackendApiRequestException(
          statusCode: 404,
          path: '/api/art-markers/m1',
        ),
      );
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      final result = await harness.coordinator.submit(
        const MapTargetIntent(exactMarkerId: 'm1'),
      );
      expect(result, MapTargetResult.notFound);
      expect(
        mapTargetEntryEffectFor(result),
        MapTargetEntryEffect.unresolved,
      );
    });

    // The exact messages BackendApiService raises when the primary read and
    // its Orbit mirror both fail (see getArtMarkerOrThrow).
    for (final error in <Object>[
      Exception(
          'Request failed: 503 (Request failed: 503 (Orbit fallback failed: 503))'),
      Exception('Request failed: 503 (Orbit fallback failed: 502)'),
    ]) {
      test('$error is an outage on both routes: transient', () async {
        final harness = _Harness(fetchError: error);
        harness.coordinator
          ..setMapControllerReady(true)
          ..setStyleReady(true);
        final result = await harness.coordinator.submit(
          const MapTargetIntent(exactMarkerId: 'm1'),
        );
        expect(result, MapTargetResult.transientFailure);
        expect(
          mapTargetEntryEffectFor(result),
          MapTargetEntryEffect.markFailed,
        );
      });
    }

    test("the mirror's 404 after a primary outage is a missing marker",
        () async {
      final harness = _Harness(
        fetchError: Exception('Request failed: 404 (Request failed: 503)'),
      );
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      final result = await harness.coordinator.submit(
        const MapTargetIntent(exactMarkerId: 'm1'),
      );
      expect(result, MapTargetResult.notFound);
      expect(
        mapTargetEntryEffectFor(result),
        MapTargetEntryEffect.unresolved,
      );
    });

    test('a 429 on the exact marker still resolves through its artwork',
        () async {
      final related = _marker(id: 'm9', artworkId: 'a1');
      final harness = _Harness(
        fetchError: const BackendApiRequestException(
          statusCode: 429,
          path: '/api/art-markers/m1',
        ),
        markersByArtwork: <ArtMarker>[related],
      );
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);

      final future = harness.coordinator.submit(
        const MapTargetIntent(exactMarkerId: 'm1', artworkId: 'a1'),
      );
      await harness.settle();
      harness.coordinator.acknowledgeOverlay('m9');

      expect(await future, MapTargetResult.overlayOpened);
      expect(harness.selectedMarker?.id, 'm9');
    });

    test(
        'a 429 with coordinates reports a transient failure, not the '
        'coordinates-only fallback', () async {
      final harness = _Harness(
        fetchError: const BackendApiRequestException(
          statusCode: 429,
          path: '/api/art-markers/m1',
        ),
      );
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);

      final result = await harness.coordinator.submit(
        const MapTargetIntent(
          exactMarkerId: 'm1',
          preferredPosition: LatLng(46.0569, 14.5058),
        ),
      );

      expect(result, MapTargetResult.transientFailure);
      expect(harness.events, isNot(contains('move')));
      expect(harness.events, isNot(contains('fallback:coordinatesOnly')));
    });

    test('an absent marker (null answer) stays notFound', () async {
      final harness = _Harness();
      harness.coordinator
        ..setMapControllerReady(true)
        ..setStyleReady(true);
      final result = await harness.coordinator.submit(
        const MapTargetIntent(exactMarkerId: 'm1'),
      );
      expect(result, MapTargetResult.notFound);
    });

    test('the effect mapping keeps the entry rules for each terminal result',
        () {
      expect(mapTargetEntryEffectFor(MapTargetResult.overlayOpened),
          MapTargetEntryEffect.markReady);
      expect(mapTargetEntryEffectFor(MapTargetResult.transientFailure),
          MapTargetEntryEffect.markFailed);
      expect(mapTargetEntryEffectFor(MapTargetResult.notFound),
          MapTargetEntryEffect.unresolved);
      expect(mapTargetEntryEffectFor(MapTargetResult.coordinatesOnly),
          MapTargetEntryEffect.unresolved);
      expect(mapTargetEntryEffectFor(MapTargetResult.cancelled),
          MapTargetEntryEffect.none);
      expect(mapTargetEntryEffectFor(MapTargetResult.superseded),
          MapTargetEntryEffect.none);
    });
  });
}
