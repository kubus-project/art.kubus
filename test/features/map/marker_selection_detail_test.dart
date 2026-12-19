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

  test('detail scale tracks the symbol interpolation and clamps at both ends',
      () {
    final stops = MapMarkerStyleConfig.iconSizeExpression();
    for (var i = 3; i < stops.length; i += 2) {
      expect(
          MapMarkerStyleConfig.symbolScale(stops[i] as double), stops[i + 1]);
    }
    expect(MapMarkerStyleConfig.symbolScale(3), stops[4]);
    expect(MapMarkerStyleConfig.symbolScale(9), closeTo(.65, .001));
    expect(MapMarkerStyleConfig.symbolScale(14), closeTo(.88, .001));
    expect(MapMarkerStyleConfig.symbolScale(15), closeTo(1.14, .001));
    expect(MapMarkerStyleConfig.symbolScale(18), closeTo(1.84, .001));
    expect(MapMarkerStyleConfig.symbolScale(22), stops.last);
    expect(
        MapMarkerStyleConfig.symbolScale(19, pitched: true),
        closeTo(
            MapMarkerStyleConfig.stableCloseScale *
                MapMarkerStyleConfig.pitchedSymbolScale,
            .0001));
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
