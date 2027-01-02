import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/features/map/nearby/nearby_art_controller.dart';
import 'package:art_kubus/features/map/shared/map_marker_read.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:art_kubus/widgets/map/map_record_drawing.dart';
import 'package:art_kubus/widgets/map/map_result_rows.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_header.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('nearby sheet snaps stay unique when the measured minimum reaches max',
      () {
    final bounds = KubusNearbyArtSheetExtentBounds(
      availableHeight: 100,
      headerHeight: 95,
    );

    expect(bounds.minExtent, 0.85);
    expect(bounds.snapSizes, <double>[0.85]);
  });

  test(
      'nearby middle stop includes the header and one and a half rows with gap',
      () {
    final bounds = KubusNearbyArtSheetExtentBounds(
      availableHeight: 541,
      headerHeight: 70,
      expandedHeaderHeight: 190,
      firstRowHeight: 72,
    );

    expect(bounds.middleExtent, closeTo((190 + 72 * 1.5 + 13) / 541, 0.0001));
    expect(bounds.snapSizes, hasLength(3));
    expect(bounds.snapSizes.last, KubusNearbyArtSheetExtentBounds.maxExtent);
    expect(bounds.middleExtent, lessThanOrEqualTo(bounds.snapSizes.last));
  });

  testWidgets('nearby middle stop on a 360 phone ends below the search row',
      (tester) async {
    const size = Size(360, 640);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final searchKey = GlobalKey();
    final sheetKey = GlobalKey();

    await tester.pumpWidget(_buildApp(LayoutBuilder(
      builder: (context, constraints) {
        const reservedBottom = 220.0;
        final searchTop = MediaQuery.paddingOf(context).top + 24;
        final searchHeight = MapSearchRow.height(context);
        final topClear = searchTop + searchHeight + 24;
        final bounds = KubusNearbyArtSheetExtentBounds(
          availableHeight: constraints.maxHeight - reservedBottom,
          headerHeight: 190,
          expandedHeaderHeight: 190,
          firstRowHeight: 100,
          topClear: topClear,
        );
        return Stack(
          children: [
            Positioned(
              top: searchTop,
              left: 21,
              right: 21,
              child: SizedBox(key: searchKey, height: searchHeight),
            ),
            Positioned.fill(
              bottom: reservedBottom,
              child: DraggableScrollableSheet(
                initialChildSize: bounds.middleExtent,
                minChildSize: bounds.minExtent,
                maxChildSize: KubusNearbyArtSheetExtentBounds.maxExtent,
                snap: true,
                snapSizes: bounds.snapSizes,
                builder: (context, scrollController) => SizedBox.expand(
                  key: sheetKey,
                  child: ListView(
                    controller: scrollController,
                    children: const [SizedBox(height: 800)],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    )));
    await tester.pump();

    final search = tester.getRect(find.byKey(searchKey));
    final sheet = tester.getRect(find.byKey(sheetKey));
    expect(sheet.top, closeTo(search.bottom + 24, 0.5));
    expect(sheet.bottom, lessThanOrEqualTo(size.height - 220 + 0.5));
  });

  testWidgets(
      '360 phone gets the compact Nearby header and its title is tappable',
      (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(360, 669);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var collapses = 0;
    const titleKey = ValueKey<String>('nearby-title');

    await tester.pumpWidget(_buildApp(SizedBox(
      width: 360,
      child: KubusNearbyArtPanelHeader(
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        titleKey: titleKey,
        measurementKey: null,
        artworkCount: 3,
        countKnown: true,
        discoveryProgress: null,
        viewportScope: false,
        radiusKm: 2,
        useGrid: false,
        sort: KubusNearbyArtSort.nearest,
        accentColor: Colors.blue,
        onClose: null,
        onRadiusTap: () {},
        onExpand: () => collapses++,
        onToggleGrid: () {},
        onSortChanged: (_) {},
      ),
    )));
    await tester.pumpAndSettle();

    final header = find.byType(KubusNearbyArtPanelHeader);
    expect(tester.getSize(header).height, 190);
    final title = tester.getRect(find.byKey(titleKey));
    for (final point in <Offset>[
      title.topLeft + const Offset(2, 2),
      // On the number in the word's corner.
      title.topLeft + const Offset(30, 20),
      title.topRight + const Offset(-2, 2),
    ]) {
      await tester.tapAt(point);
    }
    expect(collapses, 3);
    // Spoken once, and the word it stands on is still heard as the heading.
    expect(find.bySemanticsLabel(RegExp('Collapse')), findsOneWidget);
    expect(find.bySemanticsLabel('Near, Collapse'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
    'nearby programme rows stand in the one list and focus canonical marker',
    (tester) async {
      final mapDelegate = _FakeNearbyMapDelegate();
      final controller = NearbyArtController(map: mapDelegate);
      const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
      const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
      const exhibitionId = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';
      final venue = PublicVenueProjection.fromJson({
        'markerId': markerId,
        'institutionId': institutionId,
        'name': 'Venue',
        'lat': 46.05,
        'lng': 14.5,
        'items': [
          {
            'id': 'b6efce55-ed20-494a-a40f-67cbe051c8c8',
            'type': 'event',
            'title': 'Event',
            'sourceAttribution': {
              'label': 'Linz open data',
              'datasetUrl': 'https://data.example/dataset',
              'license': 'CC BY 4.0',
              'licenseUrl': 'https://data.example/terms',
              'adaptation': 'Adapted to event facts',
            },
          },
          {'id': exhibitionId, 'type': 'exhibition', 'title': 'Exhibition'},
        ],
      }, expectedInstitutionId: institutionId)!;
      await tester.pumpWidget(_buildApp(SizedBox(
        width: 420,
        height: 640,
        child: KubusNearbyArtPanel(
          controller: controller,
          layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
          artworks: <Artwork>[
            _artwork(),
            _artwork(id: 'art-2', title: 'Nearby Artwork 2'),
            _artwork(id: 'art-3', title: 'Nearby Artwork 3'),
            _artwork(id: 'art-4', title: 'Nearby Artwork 4'),
            _artwork(id: 'art-5', title: 'Nearby Artwork 5'),
          ],
          markers: <ArtMarker>[
            _venueMarker(markerId),
            _marker(artworkId: 'art-1')
          ],
          programmeVenues: <PublicVenueProjection>[venue],
          basePosition: const LatLng(46.05, 14.5),
          viewportScope: true,
          radiusKm: 2,
        ),
      )));
      await tester.pumpAndSettle();
      final nearbyScroll = find.descendant(
        of: find.byKey(const ValueKey('map.nearby.scroll')),
        matching: find.byType(Scrollable),
      );
      // map-review-2 ruling 6: one list in the chosen order, no groups. The
      // venue is nearer than the works, so its programme stands first.
      for (final (title, kind) in [
        ('Event', 'Event · Venue'),
        ('Exhibition', 'Exhibition · Venue'),
      ]) {
        await tester.scrollUntilVisible(
          find.text(kind),
          90,
          scrollable: nearbyScroll,
        );
        expect(find.text(title), findsOneWidget);
        expect(find.text(kind), findsOneWidget);
      }
      expect(find.widgetWithText(TextButton, 'Linz open data'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'CC BY 4.0'), findsOneWidget);
      expect(find.text('Data adapted to show the event.'), findsOneWidget);
      expect(find.text('Exhibitions'), findsNothing);
      expect(find.text('Events'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Nearby Artwork 4'),
        180,
        scrollable: nearbyScroll,
      );
      expect(find.text('Nearby Artwork 4'), findsOneWidget);
      expect(find.text('Public art'), findsWidgets);
      expect(find.text('public_art'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Exhibition'),
        -180,
        scrollable: nearbyScroll,
      );
      await tester.ensureVisible(find.text('Exhibition'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exhibition'));
      await tester.pumpAndSettle();
      expect(mapDelegate.selectedMarker?.id, markerId);
      expect(mapDelegate.lastAnimatedTarget, const LatLng(46.05, 14.5));
    },
  );

  testWidgets('nearby grid uses 21px sides and 13px picture gaps',
      (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    await tester.pumpWidget(_buildApp(SizedBox(
      width: 420,
      height: 640,
      child: KubusNearbyArtPanel(
        controller: controller,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        artworks: <Artwork>[
          _artwork(),
          _artwork(id: 'art-2', title: 'Nearby Artwork 2'),
        ],
        markers: const <ArtMarker>[],
        basePosition: const LatLng(46.0569, 14.5058),
        viewportScope: true,
        radiusKm: 2,
      ),
    )));
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusNearbyArtPanel)))!;
    await tester.tap(find.byTooltip(l10n.mapShowGridViewTooltip));
    await tester.pumpAndSettle();

    final first = find.byKey(const ValueKey<String>('nearby-art-art-1'));
    final second = find.byKey(const ValueKey<String>('nearby-art-art-2'));
    expect(tester.getRect(first).left, closeTo(21, 0.5));
    expect(
      tester.getRect(second).left - tester.getRect(first).right,
      closeTo(13, 0.5),
    );
  });

  for (final scale in const [1.0, 1.5, 2.0]) {
    testWidgets('a long name in the grid takes two lines at $scale',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
      const name = 'Monument to the poet of the old town';
      await tester.pumpWidget(_buildApp(SizedBox(
        width: 360,
        height: 900,
        child: KubusNearbyArtPanel(
          controller: controller,
          layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
          artworks: <Artwork>[
            _artwork(title: name),
            _artwork(id: 'art-2', title: 'Nearby Artwork 2'),
          ],
          markers: const <ArtMarker>[],
          basePosition: const LatLng(46.0569, 14.5058),
          viewportScope: true,
          radiusKm: 2,
        ),
      )));
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
          tester.element(find.byType(KubusNearbyArtPanel)))!;
      await tester.tap(find.byTooltip(l10n.mapShowGridViewTooltip));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text(name)).maxLines, 2);
      expect(tester.getSize(find.text(name)).height,
          greaterThan(1.5 * 15 * scale));
      // The five lines have their room: nothing runs out of the cell.
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('programme rows use the map result drawing and details',
      (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {
          'id': 'b6efce55-ed20-494a-a40f-67cbe051c8c8',
          'type': 'event',
          'title': 'Event row',
          'startsAt': '2026-12-13T14:00:00Z',
          'sourceAttribution': {
            'label': 'Event source',
            'sourceUrl': 'https://example.org/programme',
          },
        },
      ],
    }, expectedInstitutionId: institutionId)!;
    await tester.pumpWidget(_buildApp(SizedBox(
      width: 420,
      height: 640,
      child: KubusNearbyArtPanel(
        controller: controller,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        artworks: const <Artwork>[],
        markers: <ArtMarker>[_venueMarker(markerId)],
        programmeVenues: <PublicVenueProjection>[venue],
        basePosition: const LatLng(46.05, 14.5),
        viewportScope: true,
        radiusKm: 2,
      ),
    )));
    await tester.pumpAndSettle();
    final nearbyScroll = find.descendant(
      of: find.byKey(const ValueKey('map.nearby.scroll')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Event row'),
      180,
      scrollable: nearbyScroll,
    );
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusNearbyArtPanel)))!;
    final row = find.ancestor(
      of: find.text('Event row'),
      matching: find.byType(MapResultRow),
    );
    expect(row, findsOneWidget);
    expect(tester.widget<MapResultRow>(row).color, isNotNull);
    expect(
        find.text('${l10n.mapMarkerLayerEvent} \u00b7 Venue'), findsOneWidget);
    expect(find.text(l10n.mapDistanceHere), findsOneWidget);
    expect(
      find.text(KubusDateFormat.range(
        DateTime.utc(2026, 12, 13, 14),
        null,
        locale: l10n.localeName,
      )!),
      findsOneWidget,
    );
    final credit = find.text(l10n.eventDetailOfficialSource('Event source'));
    expect(credit, findsOneWidget);
    expect(find.descendant(of: row, matching: credit), findsNothing);
    expect(tester.getTopLeft(credit).dx,
        tester.getTopLeft(find.text('Event row')).dx);
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp(r'^Event row, .*Venue, .*2026')),
        findsOneWidget);
    expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(
            l10n.institutionDetailDataSourceLinkSemantics(
                l10n.eventDetailOfficialSource('Event source'))))),
        findsOneWidget);
    semantics.dispose();
    final drawing = find.descendant(
      of: row,
      matching: find.byType(MapRecordDrawing),
    );
    expect(tester.getSize(drawing), const Size(77, 77));
  });

  testWidgets('active content filters also remove nearby programme rows',
      (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {
          'id': 'b6efce55-ed20-4947-b047-044c5ef1e56e',
          'type': 'event',
          'title': 'Event'
        },
      ],
    }, expectedInstitutionId: institutionId)!;
    final state = KubusMapFilterState.defaults().withContentLayerVisibility(
      ArtMarkerType.institution,
      visible: false,
    );
    Widget panel(KubusMapFilterState filters) => SizedBox(
          width: 420,
          height: 640,
          child: KubusNearbyArtPanel(
            controller: controller,
            layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
            artworks: const <Artwork>[],
            markers: <ArtMarker>[_venueMarker(markerId)],
            programmeVenues: <PublicVenueProjection>[venue],
            filterState: filters,
            basePosition: const LatLng(46.05, 14.5),
            viewportScope: true,
            radiusKm: 2,
          ),
        );
    await tester.pumpWidget(_buildApp(panel(KubusMapFilterState.defaults())));
    await tester.pumpAndSettle();
    expect(find.text('Event'), findsOneWidget);
    await tester.pumpWidget(_buildApp(panel(state)));
    await tester.pumpAndSettle();
    expect(find.text('Event'), findsNothing);
  });

  testWidgets('Nearby filters programme item types and titles individually',
      (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    const itemId = 'b6efce55-ed20-4947-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {'id': itemId, 'type': 'event', 'title': 'Group show opening'},
        {
          'id': 'a6efce55-ed20-494a-a40f-67cbe051c8c8',
          'type': 'exhibition',
          'title': 'Quiet rooms'
        },
      ],
    }, expectedInstitutionId: institutionId)!;
    final eventHidden =
        KubusMapFilterState.defaults().withContentLayerVisibility(
      ArtMarkerType.event,
      visible: false,
    );
    Widget panel(KubusMapFilterState filters, String query,
            {bool withArt = false}) =>
        SizedBox(
          width: 420,
          height: 640,
          child: KubusNearbyArtPanel(
            controller: controller,
            layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
            artworks: <Artwork>[if (withArt) _artwork()],
            discoveryProgress: withArt ? 1 : null,
            markers: <ArtMarker>[_venueMarker(markerId)],
            programmeVenues: <PublicVenueProjection>[venue],
            filterState: filters,
            searchQuery: query,
            basePosition: const LatLng(46.05, 14.5),
            viewportScope: true,
            radiusKm: 2,
          ),
        );
    await tester
        .pumpWidget(_buildApp(panel(KubusMapFilterState.defaults(), '')));
    await tester.pumpAndSettle();
    expect(find.text('2 on the map'), findsOneWidget);
    await tester.pumpWidget(
        _buildApp(panel(KubusMapFilterState.defaults(), '', withArt: true)));
    await tester.pumpAndSettle();
    expect(find.text('3 on the map'), findsOneWidget);
    expect(find.textContaining('% found'), findsNothing);
    await tester.pumpWidget(_buildApp(panel(
        KubusMapFilterState.defaults(), 'Nearby Artwork',
        withArt: true)));
    await tester.pumpAndSettle();
    expect(find.text('1 on the map · 100% found'), findsOneWidget);
    await tester.pumpWidget(_buildApp(panel(eventHidden, '')));
    await tester.pumpAndSettle();
    expect(find.text('1 on the map'), findsOneWidget);
    expect(find.text('Group show opening'), findsNothing);
    expect(find.text('Quiet rooms'), findsOneWidget);

    await tester.pumpWidget(
        _buildApp(panel(KubusMapFilterState.defaults(), 'Group show')));
    await tester.pumpAndSettle();
    expect(find.text('Group show opening'), findsOneWidget);
    expect(find.text('Quiet rooms'), findsNothing);
    expect(find.text('1 on the map'), findsOneWidget);
  });

  testWidgets('nearby programme respects near-me radius', (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Far venue',
      'lat': 47.05,
      'lng': 14.5,
      'items': [
        {
          'id': 'b6efce55-ed20-4947-b047-044c5ef1e56e',
          'type': 'event',
          'title': 'Far event'
        },
      ],
    }, expectedInstitutionId: institutionId)!;
    final filters = KubusMapFilterState.defaults()
        .withScope(KubusMapScope.nearMe)
        .withNearMeRadiusKm(1);
    await tester.pumpWidget(_buildApp(SizedBox(
      width: 420,
      height: 640,
      child: KubusNearbyArtPanel(
        controller: controller,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        artworks: const <Artwork>[],
        markers: <ArtMarker>[
          _venueMarker(markerId, position: const LatLng(47.05, 14.5))
        ],
        programmeVenues: <PublicVenueProjection>[venue],
        filterState: filters,
        basePosition: const LatLng(46.05, 14.5),
        viewportScope: false,
        radiusKm: 1,
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Far event'), findsNothing);
  });

  testWidgets('pending venue bridge requires every non-geographic gate',
      (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
      'institutionId': institutionId,
      'name': 'Nearby venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {
          'id': 'b6efce55-ed20-4947-b047-044c5ef1e56e',
          'type': 'event',
          'title': 'Nearby event'
        },
      ],
    }, expectedInstitutionId: institutionId)!;
    Widget panel(KubusMapFilterState filters) => SizedBox(
          width: 420,
          height: 640,
          child: KubusNearbyArtPanel(
            controller: controller,
            layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
            artworks: const <Artwork>[],
            markers: const <ArtMarker>[],
            programmeVenues: <PublicVenueProjection>[venue],
            filterState: filters,
            basePosition: const LatLng(46.05, 14.5),
            viewportScope: false,
            radiusKm: 1,
          ),
        );
    final nearMe = KubusMapFilterState.defaults()
        .withScope(KubusMapScope.nearMe)
        .withNearMeRadiusKm(1);
    final hideStreetArt = KubusMapFilterState.defaults()
        .withContentLayerVisibility(ArtMarkerType.streetArt, visible: false);
    await tester.pumpWidget(_buildApp(panel(hideStreetArt)));
    await tester.pumpAndSettle();
    expect(find.text('Nearby event'), findsOneWidget);
    await tester.pumpWidget(_buildApp(panel(nearMe)));
    await tester.pumpAndSettle();
    expect(find.text('Nearby event'), findsOneWidget);

    await tester.pumpWidget(_buildApp(panel(nearMe.withArOnly(true))));
    await tester.pumpAndSettle();
    expect(find.text('Nearby event'), findsNothing);

    final institutionHidden = nearMe.withContentLayerVisibility(
      ArtMarkerType.institution,
      visible: false,
    );
    await tester.pumpWidget(_buildApp(panel(institutionHidden)));
    await tester.pumpAndSettle();
    expect(find.text('Nearby event'), findsNothing);
  });

  testWidgets('programme tap uses exact by-ID fallback when marker is absent',
      (tester) async {
    const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    const itemId = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';
    final venue = PublicVenueProjection.fromJson({
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {'id': itemId, 'type': 'exhibition', 'title': 'Remote pin show'},
      ],
    }, expectedInstitutionId: institutionId)!;
    String? requestedMarker;
    String? requestedSubject;
    final controller = NearbyArtController(
      map: _FakeNearbyMapDelegate(),
      onMissingProgrammeMarker: (venue, item) async {
        requestedMarker = venue.markerId;
        requestedSubject = item.id;
      },
    );
    await tester.pumpWidget(_buildApp(SizedBox(
      width: 420,
      height: 640,
      child: KubusNearbyArtPanel(
        controller: controller,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        artworks: const <Artwork>[],
        markers: const <ArtMarker>[],
        programmeVenues: <PublicVenueProjection>[venue],
        basePosition: const LatLng(46.05, 14.5),
        viewportScope: true,
        radiusKm: 2,
      ),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remote pin show'));
    await tester.pumpAndSettle();
    expect(requestedMarker, markerId);
    expect(requestedSubject, itemId);
  });

  testWidgets(
    'nearby panel radius button and artwork list item callbacks fire',
    (tester) async {
      final mapDelegate = _FakeNearbyMapDelegate();
      final controller = NearbyArtController(map: mapDelegate);
      var radiusTapCount = 0;

      final artwork = _artwork();
      final marker = _marker(artworkId: artwork.id);

      await tester.pumpWidget(
        _buildApp(
          SizedBox(
            width: 420,
            height: 640,
            child: KubusNearbyArtPanel(
              controller: controller,
              layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
              artworks: <Artwork>[artwork],
              markers: <ArtMarker>[marker],
              basePosition: const LatLng(46.0569, 14.5058),
              viewportScope: false,
              radiusKm: 2,
              onRadiusTap: () => radiusTapCount += 1,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.textContaining('KUB8'), findsNothing);

      final radius = find.byKey(const ValueKey('nearby.radius'));
      expect(tester.getSize(radius).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(radius).height, greaterThanOrEqualTo(44));
      await tester.tap(radius);
      await tester.pump();

      await tester.tap(find.text('Nearby Artwork'));
      await tester.pumpAndSettle();

      expect(radiusTapCount, 1);
      expect(mapDelegate.selectedMarker?.id, marker.id);
      expect(mapDelegate.animateCallCount, 1);
      expect(mapDelegate.lastAnimatedTarget, marker.position);
    },
  );

  testWidgets(
    'measured mobile header stays above navigation across compact resizes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
      final headerKey = GlobalKey();
      final hostKey = GlobalKey<_MeasuredNearbySheetHostState>();

      Future<void> showViewport(Size size, double textScale) async {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          _buildApp(
            MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(textScale),
              ),
              child: _MeasuredNearbySheetHost(
                key: hostKey,
                controller: controller,
                headerKey: headerKey,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await showViewport(const Size(320, 700), 1);
      final state = hostKey.currentState!;
      final firstController = state.sheetController;
      _expectHeaderFits(tester, headerKey, const Size(320, 700), 64);
      expect(state.sheetController.isAttached, isTrue);

      await tester.tap(find.byKey(const ValueKey<String>('unrelated-state')));
      await tester.pumpAndSettle();
      expect(state.sheetController, same(firstController));
      expect(state.sheetController.isAttached, isTrue);

      final expand = state.sheetController.animateTo(
        0.50,
        duration: const Duration(milliseconds: 1),
        curve: Curves.linear,
      );
      await tester.pumpAndSettle();
      await expand;
      expect(state.sheetController.size, closeTo(0.50, 0.001));

      await showViewport(const Size(852, 393), 1.5);
      _expectHeaderFits(tester, headerKey, const Size(852, 393), 64);
      expect(state.sheetController, same(firstController));
      expect(state.sheetController.isAttached, isTrue);
      if (state.minExtent <= 0.50) {
        expect(state.sheetController.size, closeTo(0.50, 0.001));
      } else {
        expect(
          state.sheetController.size,
          greaterThanOrEqualTo(state.minExtent),
        );
      }

      final collapse = state.sheetController.animateTo(
        state.minExtent,
        duration: const Duration(milliseconds: 1),
        curve: Curves.linear,
      );
      await tester.pumpAndSettle();
      await collapse;
      await showViewport(const Size(320, 700), 1);
      _expectHeaderFits(tester, headerKey, const Size(320, 700), 64);
      expect(state.sheetController.size, closeTo(state.minExtent, 0.001));
      expect(state.snapSizes, orderedEquals(state.snapSizes.toSet().toList()));
      expect(state.snapSizes.first, state.minExtent);
      expect(
          state.snapSizes,
          everyElement(inInclusiveRange(
              KubusNearbyArtSheetExtentBounds.baselineMinExtent, 0.85)));
      expect(state.sheetController.isAttached, isTrue);

      await showViewport(const Size(320, 700), 2);
      _expectHeaderFits(tester, headerKey, const Size(320, 700), 64);
      expect(state.sheetController, same(firstController));
      expect(state.sheetController.isAttached, isTrue);
      expect(
        state.sheetController.size,
        greaterThanOrEqualTo(state.minExtent),
      );
    },
  );

  testWidgets('nearby panel desktop close button callback fires', (
    tester,
  ) async {
    final mapDelegate = _FakeNearbyMapDelegate();
    final controller = NearbyArtController(map: mapDelegate);
    var closeTapCount = 0;

    await tester.pumpWidget(
      _buildApp(
        SizedBox(
          width: 420,
          height: 640,
          child: KubusNearbyArtPanel(
            controller: controller,
            layout: KubusNearbyArtPanelLayout.desktopSidePanel,
            artworks: <Artwork>[_artwork()],
            markers: const <ArtMarker>[],
            basePosition: const LatLng(46.0569, 14.5058),
            viewportScope: false,
            radiusKm: 2,
            onClose: () => closeTapCount += 1,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();

    expect(closeTapCount, 1);
  });

  testWidgets(
    'nearby artwork with a spatial archive shows the subtle 3D badge',
    (tester) async {
      final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
      final artwork = _artwork().copyWith(spatialCaptureCount: 2);
      await tester.pumpWidget(
        _buildApp(
          SizedBox(
            width: 420,
            height: 640,
            child: KubusNearbyArtPanel(
              controller: controller,
              layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
              artworks: <Artwork>[artwork],
              markers: <ArtMarker>[_marker(artworkId: artwork.id)],
              basePosition: const LatLng(46.0569, 14.5058),
              viewportScope: false,
              radiusKm: 2,
              onRadiusTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('nearby.spatial')), findsOneWidget);
    },
  );

  testWidgets('nearby panel mobile handle is decorative for semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final mapDelegate = _FakeNearbyMapDelegate();
    final controller = NearbyArtController(map: mapDelegate);

    await tester.pumpWidget(
      _buildApp(
        SizedBox(
          width: 420,
          height: 640,
          child: KubusNearbyArtPanel(
            controller: controller,
            layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
            artworks: <Artwork>[_artwork()],
            markers: const <ArtMarker>[],
            basePosition: const LatLng(46.0569, 14.5058),
            viewportScope: false,
            radiusKm: 2,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('nearby_art_handle'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('Near')),
      findsAtLeastNWidgets(1),
    );
    semantics.dispose();
  });

  testWidgets('nearby loading state announces a live region', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      _buildApp(
        const SizedBox(
          width: 420,
          height: 320,
          child: KubusNearbyArtLoadingState(),
        ),
      ),
    );

    // Ruling (coordinator item 2): the line and its words, after 300 ms.
    await tester.pump(const Duration(milliseconds: 400));
    final finder = find.bySemanticsLabel('Looking around…');
    expect(finder, findsOneWidget);
    expect(tester.getSemantics(finder).flagsCollection.isLiveRegion, isTrue);

    semantics.dispose();
  });

  testWidgets('nearby empty state announces a live region', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      _buildApp(
        const SizedBox(
          width: 420,
          height: 320,
          child: KubusNearbyArtEmptyState(viewportScope: true),
        ),
      ),
    );

    // Ruling (coordinator item 2): the new empty words.
    final finder = find.bySemanticsLabel(
      'Nothing on this part of the map. '
      'Move the map or change the filters.',
    );
    expect(finder, findsOneWidget);
    expect(tester.getSemantics(finder).flagsCollection.isLiveRegion, isTrue);

    semantics.dispose();
  });

  for (final (language, words) in const [
    (
      'en',
      'Nothing within this radius. '
          'Try a larger radius or switch to the map area.'
    ),
    (
      'sl',
      'V tem radiju ni ničesar. '
          'Poskusi z večjim radijem ali preklopi na območje zemljevida.'
    ),
  ]) {
    testWidgets(
        'an empty Near me speaks of the radius, not the map ($language)',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _buildApp(
          const SizedBox(
            width: 420,
            height: 320,
            child: KubusNearbyArtEmptyState(viewportScope: false),
          ),
          locale: Locale(language),
        ),
      );
      await tester.pump();
      expect(find.bySemanticsLabel(words), findsOneWidget);
      semantics.dispose();
    });
  }

  testWidgets('a reload keeps the rows on screen, and the same row element',
      (tester) async {
    final mapDelegate = _FakeNearbyMapDelegate();
    final controller = NearbyArtController(map: mapDelegate);
    final artwork = _artwork();
    final marker = _marker(artworkId: artwork.id);

    // Ruling (coordinator item 2): loading comes from the marker read.
    Widget panel({required MapMarkerRead read}) => _buildApp(
          SizedBox(
            width: 420,
            height: 640,
            child: KubusNearbyArtPanel(
              controller: controller,
              layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
              artworks: <Artwork>[artwork],
              markers: <ArtMarker>[marker],
              basePosition: const LatLng(46.0569, 14.5058),
              markerRead: read,
              viewportScope: false,
              radiusKm: 2,
            ),
          ),
        );

    await tester.pumpWidget(panel(read: MapMarkerRead.done));
    await tester.pumpAndSettle();
    final row = tester.element(find.text('Nearby Artwork'));

    await tester.pumpWidget(panel(read: MapMarkerRead.reading));
    await tester.pump();

    expect(find.text('Nearby Artwork'), findsOneWidget);
    expect(find.byType(KubusNearbyArtLoadingState), findsNothing);
    expect(tester.element(find.text('Nearby Artwork')), same(row));
  });

  testWidgets('Nearby withholds an intermediate count and keeps a settled one',
      (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    final artwork = _artwork();
    final marker = _marker(artworkId: artwork.id);
    Widget panel({
      required MapMarkerRead read,
      required bool countKnown,
      int? displayCount,
      required bool resultsLoading,
    }) =>
        _buildApp(SizedBox(
          width: 360,
          height: 640,
          child: KubusNearbyArtPanel(
            controller: controller,
            layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
            artworks: <Artwork>[artwork],
            markers: <ArtMarker>[marker],
            basePosition: const LatLng(46.0569, 14.5058),
            markerRead: read,
            viewportScope: false,
            radiusKm: 2,
            countKnown: countKnown,
            displayCount: displayCount,
            resultsLoading: resultsLoading,
          ),
        ));

    await tester.pumpWidget(panel(
      read: MapMarkerRead.reading,
      countKnown: false,
      resultsLoading: true,
    ));
    await tester.pump(const Duration(milliseconds: 350));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusNearbyArtPanel)))!;
    final one = l10n.mapNearRadiusCount(
      1,
      l10n.commonDistanceKm('2'),
    );
    expect(find.text(one), findsNothing);
    expect(
        find.byWidgetPredicate(
            (w) => w is KubusSquareTitle && w.title == l10n.mapNearTitle),
        findsOneWidget);

    await tester.pumpWidget(panel(
      read: MapMarkerRead.done,
      countKnown: true,
      displayCount: 1,
      resultsLoading: false,
    ));
    await tester.pump();
    expect(find.text(one), findsOneWidget);

    await tester.pumpWidget(panel(
      read: MapMarkerRead.reading,
      countKnown: true,
      displayCount: 9,
      resultsLoading: true,
    ));
    await tester.pump();
    final nine = l10n.mapNearRadiusCount(
      9,
      l10n.commonDistanceKm('2'),
    );
    expect(find.text(nine), findsOneWidget);
    expect(find.text(one), findsNothing);
  });

  testWidgets('Grid and Most viewed are absent without works', (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {
          'id': 'b6efce55-ed20-494a-a40f-67cbe051c8c8',
          'type': 'event',
          'title': 'A programme',
          'startsAt': '2026-12-13T14:00:00Z',
        },
      ],
    }, expectedInstitutionId: institutionId)!;
    await tester.pumpWidget(_buildApp(SizedBox(
      width: 360,
      height: 640,
      child: KubusNearbyArtPanel(
        controller: controller,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        artworks: const <Artwork>[],
        markers: <ArtMarker>[_venueMarker(markerId)],
        programmeVenues: <PublicVenueProjection>[venue],
        basePosition: const LatLng(46.05, 14.5),
        viewportScope: true,
        radiusKm: 2,
      ),
    )));
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusNearbyArtPanel)))!;
    expect(find.text('A programme'), findsOneWidget);
    expect(find.byTooltip(l10n.mapShowGridViewTooltip), findsNothing);
    expect(find.byTooltip(l10n.mapSortResultsTooltip), findsNothing);
    expect(find.text(l10n.mapSortMostViewed), findsNothing);
  });

  testWidgets(
      'Most viewed falls back to Nearest after the filter removes works',
      (tester) async {
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());
    final artwork = _artwork(viewsCount: 20);
    final marker = _marker(artworkId: artwork.id);
    const markerId = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {
          'id': 'b6efce55-ed20-494a-a40f-67cbe051c8c8',
          'type': 'event',
          'title': 'A programme',
          'startsAt': '2026-12-13T14:00:00Z',
        },
      ],
    }, expectedInstitutionId: institutionId)!;
    final filters = KubusMapFilterState.defaults();
    Widget panel(
            {required List<Artwork> works,
            required KubusMapFilterState state}) =>
        _buildApp(SizedBox(
          width: 360,
          height: 640,
          child: KubusNearbyArtPanel(
            controller: controller,
            layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
            artworks: works,
            markers: <ArtMarker>[marker, _venueMarker(markerId)],
            programmeVenues: <PublicVenueProjection>[venue],
            basePosition: const LatLng(46.05, 14.5),
            filterState: state,
            viewportScope: true,
            radiusKm: 2,
          ),
        ));

    await tester.pumpWidget(panel(works: <Artwork>[artwork], state: filters));
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusNearbyArtPanel)))!;
    await tester.tap(find.byTooltip(l10n.mapSortResultsTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.mapSortMostViewed));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Nearby Artwork')).dy,
        lessThan(tester.getTopLeft(find.text('A programme')).dy));

    final noWorks = filters.withContentLayerVisibility(
      ArtMarkerType.artwork,
      visible: false,
    );
    await tester.pumpWidget(panel(works: const <Artwork>[], state: noWorks));
    await tester.pumpAndSettle();
    expect(find.byTooltip(l10n.mapSortResultsTooltip), findsNothing);
    expect(find.byTooltip(l10n.mapShowGridViewTooltip), findsNothing);
    expect(find.text(l10n.mapSortMostViewed), findsNothing);
  });

  testWidgets('Newest orders programme dates around a work date',
      (tester) async {
    const nearMarkerId = '00000000-0000-4000-8000-000000000001';
    const nearInstitutionId = '00000000-0000-4000-8000-000000000002';
    const farMarkerId = '00000000-0000-4000-8000-000000000003';
    const farInstitutionId = '00000000-0000-4000-8000-000000000004';
    final olderVenue = PublicVenueProjection.fromJson({
      'markerId': nearMarkerId,
      'institutionId': nearInstitutionId,
      'name': 'Near venue',
      'lat': 46.05,
      'lng': 14.5,
      'items': [
        {
          'id': '00000000-0000-4000-8000-000000000005',
          'type': 'exhibition',
          'title': 'Older programme',
          'startsOn': '2023-01-01',
        }
      ],
    }, expectedInstitutionId: nearInstitutionId)!;
    final newerVenue = PublicVenueProjection.fromJson({
      'markerId': farMarkerId,
      'institutionId': farInstitutionId,
      'name': 'Far venue',
      'lat': 46.15,
      'lng': 14.5,
      'items': [
        {
          'id': '00000000-0000-4000-8000-000000000006',
          'type': 'event',
          'title': 'Newer programme',
          'startsAt': '2026-03-01T10:00:00Z',
        }
      ],
    }, expectedInstitutionId: farInstitutionId)!;
    final controller = NearbyArtController(map: _FakeNearbyMapDelegate());

    await tester.pumpWidget(_buildApp(SizedBox(
      width: 420,
      height: 640,
      child: KubusNearbyArtPanel(
        controller: controller,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        artworks: <Artwork>[_artwork()],
        markers: <ArtMarker>[
          _venueMarker(nearMarkerId),
          _venueMarker(farMarkerId, position: const LatLng(46.15, 14.5)),
        ],
        programmeVenues: <PublicVenueProjection>[olderVenue, newerVenue],
        basePosition: const LatLng(46.05, 14.5),
        viewportScope: true,
        radiusKm: 2,
      ),
    )));
    await tester.pumpAndSettle();

    final panel = find.byType(KubusNearbyArtPanel);
    final l10n = AppLocalizations.of(tester.element(panel))!;
    await tester.tap(find.byTooltip(l10n.mapSortResultsTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.mapSortNewest).last);
    await tester.pumpAndSettle();

    final newerY = tester.getTopLeft(find.text('Newer programme')).dy;
    final workY = tester.getTopLeft(find.text('Nearby Artwork')).dy;
    final olderY = tester.getTopLeft(find.text('Older programme')).dy;
    expect(newerY, lessThan(workY));
    expect(workY, lessThan(olderY));
  });
}

Widget _buildApp(Widget child, {Locale locale = const Locale('en')}) {
  return ChangeNotifierProvider<ThemeProvider>(
    create: (_) => ThemeProvider(),
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    ),
  );
}

class _MeasuredNearbySheetHost extends StatefulWidget {
  const _MeasuredNearbySheetHost({
    super.key,
    required this.controller,
    required this.headerKey,
  });

  final NearbyArtController controller;
  final GlobalKey headerKey;

  @override
  State<_MeasuredNearbySheetHost> createState() =>
      _MeasuredNearbySheetHostState();
}

class _MeasuredNearbySheetHostState extends State<_MeasuredNearbySheetHost> {
  static const double _reservedBottom = 64;
  final DraggableScrollableController sheetController =
      DraggableScrollableController();
  double minExtent = KubusNearbyArtSheetExtentBounds.baselineMinExtent;
  List<double> snapSizes = const [
    KubusNearbyArtSheetExtentBounds.baselineMinExtent,
    0.24,
    0.50
  ];
  bool _measurementScheduled = false;
  Size? _pendingViewport;
  int _unrelatedRevision = 0;

  @override
  void dispose() {
    sheetController.dispose();
    super.dispose();
  }

  void _scheduleMeasurement(Size viewport) {
    _pendingViewport = viewport;
    if (_measurementScheduled) return;
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted) return;
      final renderObject = widget.headerKey.currentContext?.findRenderObject();
      final latestViewport = _pendingViewport;
      if (renderObject is! RenderBox ||
          !renderObject.hasSize ||
          latestViewport == null) {
        return;
      }
      final bounds = KubusNearbyArtSheetExtentBounds(
        availableHeight: latestViewport.height - _reservedBottom,
        headerHeight: renderObject.size.height,
      );
      if ((bounds.minExtent - minExtent).abs() < 0.0001) return;
      final previousMinimum = minExtent;
      final previousExtent =
          sheetController.isAttached ? sheetController.size : minExtent;
      final wasCollapsed = previousExtent <= previousMinimum + 0.0001;
      setState(() {
        minExtent = bounds.minExtent;
        snapSizes = bounds.snapSizes;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !sheetController.isAttached) return;
        if (wasCollapsed &&
            bounds.minExtent < previousMinimum &&
            sheetController.size > bounds.minExtent + 0.0001) {
          sheetController.jumpTo(bounds.minExtent);
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _scheduleMeasurement(Size(constraints.maxWidth, constraints.maxHeight));
        return Stack(
          children: [
            Positioned.fill(
              bottom: _reservedBottom,
              child: DraggableScrollableSheet(
                key: const ValueKey<String>('stable-nearby-sheet'),
                controller: sheetController,
                initialChildSize: minExtent,
                minChildSize: minExtent,
                maxChildSize: KubusNearbyArtSheetExtentBounds.maxExtent,
                snap: true,
                snapSizes: snapSizes,
                builder: (context, scrollController) => KubusNearbyArtPanel(
                  controller: widget.controller,
                  layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
                  artworks: <Artwork>[_artwork()],
                  markers: const <ArtMarker>[],
                  basePosition: const LatLng(46.0569, 14.5058),
                  viewportScope: false,
                  radiusKm: 2,
                  headerMeasurementKey: widget.headerKey,
                  onExpand: () => sheetController.jumpTo(.5),
                  onRadiusTap: () {},
                  scrollController: scrollController,
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: TextButton(
                key: const ValueKey<String>('unrelated-state'),
                onPressed: () => setState(() => _unrelatedRevision++),
                child: Text('Refresh $_unrelatedRevision'),
              ),
            ),
          ],
        );
      },
    );
  }
}

void _expectHeaderFits(
  WidgetTester tester,
  GlobalKey headerKey,
  Size viewport,
  double reservedBottom,
) {
  final headerRect = tester.getRect(find.byKey(headerKey, skipOffstage: false));
  expect(headerRect.top, greaterThanOrEqualTo(0));
  expect(headerRect.bottom,
      lessThanOrEqualTo(viewport.height - reservedBottom + 0.5));
}

Artwork _artwork({
  String id = 'art-1',
  String title = 'Nearby Artwork',
  int? viewsCount,
}) {
  return Artwork(
    id: id,
    title: title,
    artist: 'Artist',
    description: 'Description',
    position: const LatLng(46.0569, 14.5058),
    rewards: 8,
    createdAt: DateTime(2024, 1, 1),
    category: 'public_art',
    viewsCount: viewsCount,
  );
}

ArtMarker _marker({required String artworkId}) {
  return ArtMarker(
    id: 'marker-1',
    name: 'Nearby Marker',
    description: 'Marker description',
    position: const LatLng(46.0570, 14.5059),
    artworkId: artworkId,
    type: ArtMarkerType.artwork,
    createdAt: DateTime(2024, 1, 1),
    createdBy: 'tester',
  );
}

ArtMarker _venueMarker(String id,
        {LatLng position = const LatLng(46.05, 14.5)}) =>
    ArtMarker(
      id: id,
      name: 'Venue',
      description: 'Public venue',
      position: position,
      artworkId: '',
      type: ArtMarkerType.institution,
      createdAt: DateTime(2024),
      createdBy: 'test',
    );

class _FakeNearbyMapDelegate implements NearbyArtMapDelegate {
  @override
  void selectMarkerWhenLoaded(
    ArtMarker? Function(List<ArtMarker> markers) resolve,
  ) {}

  ArtMarker? selectedMarker;
  int animateCallCount = 0;
  LatLng? lastAnimatedTarget;

  @override
  KubusMapCameraState get camera => const KubusMapCameraState(
        center: LatLng(46.0569, 14.5058),
        zoom: 14,
        bearing: 0,
        pitch: 0,
      );

  @override
  Future<void> animateTo(
    LatLng target, {
    double? zoom,
    double? rotation,
    double? tilt,
    Duration duration = const Duration(milliseconds: 360),
    double? compositionYOffsetPx,
  }) async {
    animateCallCount += 1;
    lastAnimatedTarget = target;
  }

  @override
  void selectMarker(
    ArtMarker marker, {
    List<ArtMarker>? stackedMarkers,
    int? stackIndex,
  }) {
    selectedMarker = marker;
  }
}
