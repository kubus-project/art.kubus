import 'dart:async';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/services/profile_package_mutation_tracker.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/widgets/home/home_nearby_demand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('the rail keeps its window position and stays tappable',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1920, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var taps = 0;
    const rail = ValueKey('test-rail');
    const page = ValueKey('test-page');
    Widget frame(bool map, {bool reduced = false}) => Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: DesktopShellFrame(
              fullWidth: map,
              island: GestureDetector(
                  key: rail,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++),
              child: const SizedBox.expand(key: page),
            ),
          ),
        );
    double x() => tester.getTopLeft(find.byKey(rail)).dx;
    await tester.pumpWidget(frame(false));
    expect(x(), 40);
    await tester.pumpWidget(frame(true));
    expect(tester.getSize(find.byKey(page)).width, 1920);
    await tester.pump(const Duration(milliseconds: 100));
    expect(x(), 40);
    await tester.tap(find.byKey(rail));
    expect(taps, 1);
    await tester.pumpAndSettle();
    expect(x(), 40);
    await tester.pumpWidget(frame(false, reduced: true));
    await tester.pump();
    expect(x(), 40);
    expect(tester.getSize(find.byKey(page)).width, 1440);
  });

  test('only a confirmed follow state invalidates Home following', () {
    final revision = ProfilePackageMutationTracker.followingRevision;
    final initial = revision.value;
    ProfilePackageMutationTracker.followStateChanged(
        targetWallet: '', targetAccountId: 'fixture', followersCount: 3);
    expect(revision.value, initial);
    ProfilePackageMutationTracker.followStateChanged(
        targetWallet: '', targetAccountId: 'fixture', isFollowing: false);
    expect(revision.value, initial + 1);
  });
  testWidgets(
      'a direct entry is lazy and Back restores the same Home scroll state',
      (tester) async {
    Widget board({required bool covered}) => MaterialApp(
          home: Scaffold(
              body: DesktopHomeSlot(
            current: covered ? const Text('Profile') : null,
            home: ListView.builder(
                itemExtent: 100,
                itemCount: 30,
                itemBuilder: (_, i) => Text('Artist $i')),
          )),
        );
    await tester.pumpWidget(board(covered: true));
    expect(find.byType(ListView, skipOffstage: false), findsNothing);
    await tester.pumpWidget(board(covered: false));
    await tester.drag(find.byType(ListView), const Offset(0, -660));
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(find.byType(Scrollable));
    final offset = list.position.pixels;
    expect(offset, greaterThan(0));
    await tester.pumpWidget(board(covered: true));
    expect(find.byType(ListView), findsNothing);
    expect(list.mounted, isTrue);
    expect(TickerMode.valuesOf(list.context).enabled, isFalse);
    await tester.pumpWidget(board(covered: false));
    expect(tester.state<ScrollableState>(find.byType(Scrollable)), same(list));
    expect(list.position.pixels, offset);
    expect(TickerMode.valuesOf(list.context).enabled, isTrue);
  });

  testWidgets('the web map is lazy, inactive under a page and reused on return',
      (tester) async {
    Widget show(String page) => MaterialApp(
          home: Material(
              child: DesktopHomeSlot(
            home: const Text('Home'),
            showingMap: page == 'Map',
            current: switch (page) {
              'Home' => null,
              'Map' => const TextField(key: Key('map-probe')),
              _ => Text(page),
            },
          )),
        );
    final probe = find.byKey(const Key('map-probe'), skipOffstage: false);
    await tester.pumpWidget(show('Profile'));
    expect(probe, findsNothing);
    await tester.pumpWidget(show('Map'));
    final state = tester.state(probe);
    for (final page in ['Home', 'Venue']) {
      await tester.pumpWidget(show(page));
      expect(find.text(page), findsOneWidget);
      expect(TickerMode.valuesOf(state.context).enabled, isFalse);
      expect(find.byKey(const Key('map-probe')), findsNothing);
      await tester.pumpWidget(show('Map'));
      expect(tester.state(probe), same(state));
      expect(TickerMode.valuesOf(state.context).enabled, isTrue);
    }
  });

  const center = LatLng(48.2082, 16.3738);
  testWidgets('Near uses an existing grant once without prompting or walking',
      (tester) async {
    final prompts = <bool>[];
    final location = HomeNearbyLocation(read: (prompt) async {
      prompts.add(prompt);
      return center;
    });
    var updates = 0;
    for (var i = 0; i < 3; i++) {
      location.resolve(() => updates++);
    }
    expect(location.loading, isTrue);
    await tester.pump();
    expect(location.position, center);
    expect(prompts, [false]);
    expect(updates, 1);
    location.resolve(() => updates++);
    await tester.pump();
    expect(prompts, [false]);
  });

  testWidgets('Near only prompts on tap and ignores stale permission results',
      (tester) async {
    final prompts = <bool>[];
    final delayed = Completer<LatLng?>();
    final location = HomeNearbyLocation(read: (prompt) async {
      prompts.add(prompt);
      if (prompt) return delayed.future;
      return null;
    });
    var updates = 0;
    location.resolve(() => updates++);
    await tester.pump();
    expect(location.loading, isFalse);
    expect(location.position, isNull);
    location.resolve(() => updates++);
    location.resolve(() => updates++, prompt: true);
    expect(prompts, [false, true]);
    location.clear();
    delayed.complete(center);
    await tester.pump();
    expect(updates, 1);
    expect(location.position, isNull);
  });
  ArtMarker marker(String id, double delta,
          {bool active = true, bool public = true}) =>
      ArtMarker(
        id: 'marker-$id',
        artworkId: id,
        name: 'Test work',
        description: '',
        type: ArtMarkerType.artwork,
        createdAt: DateTime.utc(2026),
        createdBy: 'fixture',
        isPublic: public,
        isActive: active,
        position: LatLng(center.latitude + delta, center.longitude),
      );
  testWidgets('a nearby placement works even without catalogue coordinates',
      (tester) async {
    final demand = HomeNearbyDemand(
        read: (_) async => [
              marker('a', .003),
              marker('a', .001),
              marker('b', .002),
            ]);
    addTearDown(demand.dispose);
    Artwork work(String id) => Artwork(
        id: id,
        title: id,
        artist: 'fixture',
        description: '',
        position: const LatLng(0, 0),
        createdAt: DateTime.utc(2026),
        rewards: 0,
        isPublic: id != 'b');
    demand.ensure(center, (ids, {onReadFailure}) async => <String>{}, () {});
    await tester.pump(const Duration(milliseconds: 220));
    final rows = demand.ranked(center, [work('a')], work);
    expect(rows.single.work.id, 'a');
    expect(rows.single.meters, inInclusiveRange(105, 115));
    expect(demand.ranked(const LatLng(46, 15), [], work), isEmpty);
    demand.clear();
    expect(demand.ranked(center, [], work), isEmpty);
  });
  testWidgets(
      'sparse Home requests one nearby batch in order, excluding hidden and far pins',
      (tester) async {
    var count = 0;
    final demand = HomeNearbyDemand(read: (_) async {
      count++;
      return [
        marker('draft', 0, active: false),
        marker('members', 0, public: false),
        marker('far', 1),
        marker('second', .002),
        marker('first', .001),
        marker('second', .003),
      ];
    });
    addTearDown(demand.dispose);
    final batches = <List<String>>[];
    void request(LatLng where) =>
        demand.ensure(where, (ids, {onReadFailure}) async {
          batches.add(ids.toList());
          return <String>{};
        }, () {});
    request(center);
    request(center);
    await tester.pump(const Duration(milliseconds: 250));
    expect(demand.loading, isFalse);
    expect(demand.failed, isFalse);
    request(const LatLng(48.2083, 16.3738));
    await tester.pump(const Duration(milliseconds: 250));
    expect(count, 1);
    expect(batches, [
      ['first', 'second']
    ]);
  });
  testWidgets(
      'refresh retains nearby placements in range until a new batch arrives',
      (tester) async {
    final next = Completer<List<ArtMarker>>();
    final demand = HomeNearbyDemand(
        read: (p) async => p == center
            ? [marker('a', .021), marker('far', .06)]
            : next.future);
    addTearDown(demand.dispose);
    final ids = <String>[];
    void load(LatLng p) => demand.ensure(p, (batch, {onReadFailure}) async {
          ids.addAll(batch);
          return <String>{};
        }, () {});
    load(center);
    await tester.pump(const Duration(milliseconds: 250));
    expect(ids, ['a']);
    const moved = LatLng(48.21, 16.3738);
    final seen = <String>[];
    void rank() {
      demand.ranked(moved, [], (id) {
        seen.add(id);
        return null;
      });
    }

    load(moved);
    await tester.pump(const Duration(milliseconds: 250));
    rank();
    expect(seen, ['a']);
    next.complete([marker('b', .02)]);
    await tester.pump();
    rank();
    expect(seen, ['a', 'b']);
  });

  testWidgets(
      'failed refresh discards marker placements and reports the failure',
      (tester) async {
    final demand = HomeNearbyDemand(read: (p) async {
      if (p == center) return [marker('a', .003)];
      throw StateError('unavailable');
    });
    addTearDown(demand.dispose);
    for (final p in [center, const LatLng(48.21, 16.3738)]) {
      demand.ensure(p, (_, {onReadFailure}) async => <String>{}, () {});
      await tester.pump(const Duration(milliseconds: 250));
      expect(demand.failed, p != center);
    }
    final local = Artwork(
        id: 'local',
        title: 'Local',
        artist: 'fixture',
        description: '',
        position: center,
        createdAt: DateTime.utc(2026),
        rewards: 0,
        isPublic: true);
    final rows =
        demand.ranked(center, [local], (id) => fail('stale placement $id'));
    expect(rows.single.work, local);
    expect(demand.ranked(center, [], (_) => null), isEmpty);
  });

  testWidgets(
      'leaving the account invalidates an outstanding location response',
      (tester) async {
    final result = Completer<List<ArtMarker>>();
    final demand = HomeNearbyDemand(read: (_) => result.future);
    var observed = false;
    demand.ensure(center, (ids, {onReadFailure}) async {
      observed = true;
      return <String>{};
    }, () {
      observed = true;
    });
    await tester.pump(const Duration(milliseconds: 250));
    demand.clear();
    result.complete([marker('previous', 0)]);
    await tester.pump();
    expect(observed, isFalse);
    expect(demand.loading, isFalse);
    demand.dispose();
  });
}
