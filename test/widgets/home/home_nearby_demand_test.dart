import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/widgets/home/home_nearby_demand.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _center = LatLng(46.05, 14.5);

Artwork _artwork(String id, String title) => Artwork(
      id: id,
      title: title,
      artist: 'Artist',
      description: '',
      position: _center,
      rewards: 0,
      createdAt: DateTime.utc(2026, 6, 10),
    );

ArtMarker _marker(String id, LatLng position) => ArtMarker(
      id: 'marker-$id',
      name: id,
      description: '',
      position: position,
      artworkId: id,
      type: ArtMarkerType.artwork,
      createdAt: DateTime.utc(2026, 6, 10),
      createdBy: 'fixture',
    );

List<HomeEntry> _entries(
  HomeNearbyDemand demand,
  Map<String, Artwork> artworks,
) =>
    [
      for (final row in demand.ranked(
        _center,
        artworks.values,
        (id) => artworks[id],
      ))
        HomeEntry(row.work.title, () {}, id: row.work.id),
    ];

Widget _surface(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  testWidgets(
      'partial hydration keeps the cached row and retries only the missing artwork',
      (tester) async {
    final markers = [
      _marker('cached', _center),
      _marker('missing', _center),
    ];
    final artworks = <String, Artwork>{
      'cached': _artwork('cached', 'Cached artwork'),
    };
    final fetches = <List<String>>[];
    var markerReads = 0;
    var failNextRead = true;
    final demand = HomeNearbyDemand(read: (_) async {
      markerReads++;
      return markers;
    });
    addTearDown(demand.dispose);

    Future<Set<String>> hydrate(
      Iterable<String> ids, {
      void Function()? onReadFailure,
    }) async {
      final missing = ids.where((id) => !artworks.containsKey(id)).toList();
      fetches.add(missing);
      if (failNextRead) {
        failNextRead = false;
        onReadFailure?.call();
        return missing.toSet();
      }
      for (final id in missing) {
        artworks[id] = _artwork(id, 'Hydrated artwork');
      }
      return const <String>{};
    }

    Future<void> read() {
      final settled = Completer<void>();
      demand.retry(_center, hydrate, settled.complete);
      return settled.future;
    }

    final firstSettled = Completer<void>();
    demand.ensure(_center, hydrate, firstSettled.complete);
    final firstRead = firstSettled.future;
    await tester.pump(const Duration(milliseconds: 181));
    await firstRead;
    expect(demand.failed, isTrue);
    expect(markerReads, 1);
    expect(
        _entries(demand, artworks).map((row) => row.title), ['Cached artwork']);
    expect(fetches, [
      <String>['missing']
    ]);

    Future<void>? retryRead;
    await tester.pumpWidget(_surface(HomeNearbyResults(
      items: _entries(demand, artworks),
      failed: demand.failed,
      retry: () {
        retryRead = read();
      },
    )));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeNearbyResults)))!;
    expect(find.text('Cached artwork', findRichText: true), findsOneWidget);
    expect(
        find.text(l10n.commonDidNotLoad, findRichText: true), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump(const Duration(milliseconds: 181));
    await retryRead!;
    await tester.pumpWidget(_surface(HomeNearbyResults(
      items: _entries(demand, artworks),
      failed: demand.failed,
      retry: () {},
    )));

    expect(_entries(demand, artworks).map((row) => row.title),
        ['Cached artwork', 'Hydrated artwork']);
    expect(find.text('Cached artwork', findRichText: true), findsOneWidget);
    expect(find.text('Hydrated artwork', findRichText: true), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad, findRichText: true), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
    expect(fetches, [
      <String>['missing'],
      <String>['missing']
    ]);
    expect(markerReads, 1, reason: 'Retry reuses the known marker batch');
  });

  testWidgets('a successful gone answer does not offer Retry', (tester) async {
    final markers = [
      _marker('cached', _center),
      _marker('gone', _center),
    ];
    final artworks = <String, Artwork>{
      'cached': _artwork('cached', 'Cached artwork'),
    };
    final demand = HomeNearbyDemand(read: (_) async => markers);
    addTearDown(demand.dispose);
    var asked = <String>{};
    final settled = Completer<void>();
    demand.ensure(
      _center,
      (ids, {void Function()? onReadFailure}) async {
        asked = ids.toSet();
        return {'gone'};
      },
      settled.complete,
    );
    final read = settled.future;
    await tester.pump(const Duration(milliseconds: 181));
    await read;

    expect(asked, {'cached', 'gone'});
    expect(demand.failed, isFalse, reason: '${demand.error}');
    await tester.pumpWidget(_surface(HomeNearbyResults(
      items: _entries(demand, artworks),
      failed: demand.failed,
      retry: () {},
    )));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeNearbyResults)))!;
    expect(find.text('Cached artwork', findRichText: true), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad, findRichText: true), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
  });
}
