import 'dart:async';

import 'package:art_kubus/features/map/navigation/walking_navigation_map_coordinator.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  late _LocationApi api;
  late bool shown;
  late List<WalkingLocationFix> received;
  late int errors, ends;
  late WalkingNavigationLocationCoordinator position;

  setUp(() {
    api = _LocationApi();
    shown = true;
    received = <WalkingLocationFix>[];
    errors = ends = 0;
    position = WalkingNavigationLocationCoordinator(
      api,
      isShown: () => shown,
      onFix: received.add,
      onError: (_) => errors += 1,
      onEnded: () => ends += 1,
    );
  });
  tearDown(() => position.stop());

  test('showing the map follows nobody who did not ask', () async {
    position.resume();
    expect(api.starts, 0);

    position.start();
    await position.stop();
    position.resume();
    expect(api.starts, 1);
  });

  test('hidden, it pauses once and delivers what waited', () async {
    position.start();
    shown = false;
    position
      ..pause()
      ..pause();
    expect(position.isRunning, isFalse);
    final fix = _fix(46.05);
    api.controllers.single.add(fix);
    await Future<void>.delayed(Duration.zero);
    expect(received, isEmpty);

    shown = true;
    position.resume();
    await Future<void>.delayed(Duration.zero);
    expect(position.isRunning, isTrue);
    expect(received, <WalkingLocationFix>[fix]);
    expect(api.starts, 1);
  });

  test('asked for while hidden, it starts when the map is shown', () {
    shown = false;
    position.start();
    expect(api.starts, 0);

    shown = true;
    position
      ..resume()
      ..resume();
    expect(api.starts, 1);
  });

  test('an end says so once and the next start listens again', () async {
    position.start();
    await api.controllers.last.close();
    await Future<void>.delayed(Duration.zero);
    expect((position.isRunning, errors, ends), (false, 0, 1));

    position.start();
    expect(api.starts, 2);
    api.controllers.last.addError(StateError('no position'));
    await Future<void>.delayed(Duration.zero);
    expect((position.isRunning, errors, ends), (false, 1, 2));
  });
}

WalkingLocationFix _fix(double latitude) => WalkingLocationFix(
      position: LatLng(latitude, 14.5),
      accuracyMeters: 3,
      timestamp: DateTime.utc(2026, 12, 24),
    );

class _LocationApi implements WalkingLocationApi {
  final List<StreamController<WalkingLocationFix>> controllers = [];
  int starts = 0;

  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) =>
      throw UnimplementedError();

  @override
  Stream<WalkingLocationFix> liveFixes() {
    starts += 1;
    final controller = StreamController<WalkingLocationFix>();
    controllers.add(controller);
    return controller.stream;
  }

  @override
  Future<bool> openAppSettings() => throw UnimplementedError();

  @override
  Future<bool> openLocationSettings() => throw UnimplementedError();
}
