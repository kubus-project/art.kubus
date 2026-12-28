import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/map/marker_selection_detail.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets(
      'a settled structure moves on its own and immediately clears on pan',
      (tester) async {
    final target = ValueNotifier<RestingModel?>(null);
    addTearDown(target.dispose);
    var projections = 0;
    Widget map(bool reduced) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: SizedBox.expand(
                child: RestingMarkerDetail(
              target: target,
              project: (model) async {
                projections++;
                return const Offset(300, 220);
              },
              scale: () => .9,
            ))));
    await tester.pumpWidget(map(true));
    target.value = (id: 'show', model: 'event-1', lat: 46.0, lng: 14.0);
    await tester.pump(const Duration(seconds: 3));
    expect(projections, 0);
    await tester.pumpWidget(map(false));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(projections, 1);
    final ink = find.byKey(const ValueKey('marker-structure-ink'));
    expect(ink, findsOneWidget);
    expect(find.byKey(const ValueKey('marker-selection-ink')), findsNothing);
    final anchor = tester.getCenter(ink);
    await tester.pump(const Duration(milliseconds: 540));
    expect(tester.getCenter(ink), anchor);
    target.value = null;
    await tester.pump();
    expect(ink, findsNothing);
    await tester.pump(const Duration(seconds: 15));
    expect(projections, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('only Android native projections need conversion to logical pixels', () {
    const raw = Offset(600, 900);
    for (final platform in TargetPlatform.values) {
      expect(
          KubusMapController.overlayPoint(raw,
              devicePixelRatio: 3, platform: platform, web: false),
          platform == TargetPlatform.android ? const Offset(200, 300) : raw);
      expect(
          KubusMapController.overlayPoint(raw,
              devicePixelRatio: 3, platform: platform, web: true),
          raw);
    }
  });

  test('two marker curves follow the table and measure the R46 cases', () {
    const table = <(double, double, double, double, double)>[
      (14, .88, .88, 45, 45),
      (16, 1.7, 1.4, 88, 72),
      (17, 3.0, 1.62, 155, 83),
      (18, 5.0, 2.25, 258, 116),
      (19, 7.0, 3.15, 361, 162),
      (21, 7.5, 3.375, 386, 174),
    ];
    for (final (zoom, buildingScale, artworkScale, buildingWidth, artworkWidth)
        in table) {
      expect(
        MapMarkerStyleConfig.symbolScale(zoom, institution: true),
        buildingScale,
        reason: 'building scale at z$zoom',
      );
      expect(
        MapMarkerStyleConfig.symbolScale(zoom),
        artworkScale,
        reason: 'artwork scale at z$zoom',
      );
      expect(
        MapMarkerStyleConfig.symbolSquareWidthPx(
          zoom,
          institution: true,
          pitched: true,
        ),
        closeTo(buildingWidth, .5),
        reason: 'building square width at z$zoom',
      );
      expect(
        MapMarkerStyleConfig.symbolSquareWidthPx(zoom, pitched: true),
        closeTo(artworkWidth, .5),
        reason: 'artwork square width at z$zoom',
      );
    }

    expect(MapMarkerStyleConfig.symbolScale(10), closeTo(.685, .0001));
    expect(
      MapMarkerStyleConfig.symbolSquareWidthPx(10, pitched: true),
      closeTo(35.3, .1),
      reason: 'selected artwork width at zoom 10 (R46)',
    );
    expect(
      MapMarkerStyleConfig.symbolSquareWidthPx(
        21,
        institution: true,
        pitched: true,
      ),
      closeTo(386.4, .1),
      reason: 'maximum marker width at zoom 21 (R46)',
    );
    expect(MapMarkerStyleConfig.maxInstitutionSymbolScale, 7.5);
    expect(MapMarkerStyleConfig.maxArtworkSymbolScale, 3.4);
    for (final (zoom, scale) in <(double, double)>[
      (7, .58),
      (9, .65),
      (11, .72),
      (14, .88),
    ]) {
      expect(MapMarkerStyleConfig.symbolScale(zoom), closeTo(scale, 1e-12),
          reason: 'artwork unchanged through z$zoom');
      expect(MapMarkerStyleConfig.symbolScale(zoom, institution: true),
          closeTo(scale, 1e-12),
          reason: 'building unchanged through z$zoom');
    }
    expect(MapMarkerStyleConfig.symbolScale(14), .88,
        reason: 'the approved curves are unchanged through zoom 14');
  });

  testWidgets(
      'one grounded detail follows the projected anchor and stops on dismissal or reduced motion',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(null);
    addTearDown(anchor.dispose);
    final marker = ArtMarker(
        id: 'show',
        name: 'Show',
        description: '',
        type: ArtMarkerType.event,
        position: const LatLng(46, 14),
        createdBy: 'test',
        createdAt: DateTime.utc(2026));
    Widget subject(bool reduced) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Stack(fit: StackFit.expand, children: [
              MarkerSelectionDetail(
                  marker: marker,
                  anchor: anchor,
                  color: Colors.red,
                  zoom: () => 15),
            ])));
    final ink = find.byKey(const ValueKey('marker-selection-ink'));
    await tester.pumpWidget(subject(false));
    expect(ink, findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    anchor.value = const Offset(211, 300);
    await tester.pump();
    expect(ink, findsOneWidget);
    final first = tester.getCenter(ink);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 330));
    expect(tester.getCenter(ink), first);
    anchor.value = const Offset(236, 294);
    await tester.pump();
    expect(tester.getCenter(ink), first + const Offset(25, -6));
    await tester.pumpWidget(subject(true));
    expect(ink, findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(subject(false));
    anchor.value = null;
    await tester.pump();
    expect(ink, findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
