import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/map_marker_overview.dart';
import 'package:art_kubus/widgets/map/map_world_chrome.dart';
import 'package:art_kubus/widgets/map/map_cluster_stack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('world shortcut counts only enabled types near the centre', () {
    const overview = MapMarkerOverview(zoom: 1, level: 2, total: 54, nodes: [
      MapMarkerOverviewNode(
          id: 'far',
          position: LatLng(-35, 130),
          count: 6,
          dominantType: 'event'),
      MapMarkerOverviewNode(
          id: 'near',
          position: LatLng(46, 14),
          count: 48,
          dominantType: 'artwork',
          types: {'event': 3, 'artwork': 45})
    ]);
    const center = LatLng(46, 15);
    expect(worldFocus(overview, center, (t) => t == ArtMarkerType.event)?.count,
        3);
    expect(worldFocus(overview, center, (_) => false), isNull);
    expect(worldFocus(null, center, (_) => true), isNull);
    expect(
        MapClusterStack.height(340), greaterThan(MapClusterStack.height(48)));
  });
  testWidgets('a large world count remains exact and zoom is accessible at 2x',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
            data: const MediaQueryData(
                textScaler: TextScaler.linear(2), disableAnimations: true),
            child: Scaffold(
                body: Center(
                    child: SizedBox(
                        width: 278,
                        child:
                            MapWorldCard(count: 340, zoom: () => taps++)))))));
    expect(find.text('340 records'), findsOneWidget);
    await tester.tap(find.text('Zoom in'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the world card clears the stack and right controls',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final point in [const Offset(765, 452), const Offset(1140, 452)]) {
      await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
              body: MapWorldPanel(
                  anchor: point,
                  focus:
                      MapWorldCard(count: 48, desktop: true, zoom: () {})))));
      final card = tester.getRect(find.byType(MapWorldCard));
      expect(card.left, point.dx < 1000 ? 1078 : 135);
      expect(card.top, 384);
      expect(card.contains(point), isFalse);
      expect(card.right, lessThan(1352));
    }
  });
}
