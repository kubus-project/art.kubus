import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/features/map/nearby/nearby_art_controller.dart';
import 'package:art_kubus/features/map/shared/map_marker_read.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final (source, filters) in <(String, KubusMapFilterState)>[
    (
      'radius read',
      KubusMapFilterState.defaults()
          .withScope(KubusMapScope.nearMe)
          .withNearMeRadiusKm(1),
    ),
    ('view read', KubusMapFilterState.defaults()),
  ]) {
    testWidgets(
        '$source failure keeps an old in-range marker in the collapsed peek and retries',
        (tester) async {
      await _exerciseFailureRetry(
        tester,
        filters: filters,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        height: 72,
        collapsed: true,
        showRow: false,
      );
    });

    testWidgets(
        '$source failure keeps its old row under the retry line in the phone panel',
        (tester) async {
      await _exerciseFailureRetry(
        tester,
        filters: filters,
        layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
        height: 640,
        collapsed: false,
        showRow: true,
      );
    });

    testWidgets(
        '$source failure keeps its old row under the retry line on desktop',
        (tester) async {
      await _exerciseFailureRetry(
        tester,
        filters: filters,
        layout: KubusNearbyArtPanelLayout.desktopSidePanel,
        height: 640,
        collapsed: false,
        showRow: true,
      );
    });
  }

  for (final locale in const ['en', 'sl']) {
    for (final viewportScope in const [true, false]) {
      final scopeName = viewportScope ? 'map area' : 'Near me';
      testWidgets('empty nearby hint names a real action ($locale, $scopeName)',
          (tester) async {
        final filters = KubusMapFilterState.defaults().withScope(viewportScope
            ? KubusMapScope.currentViewport
            : KubusMapScope.nearMe);
        await tester.pumpWidget(ChangeNotifierProvider<ThemeProvider>(
          create: (_) => ThemeProvider(),
          child: MaterialApp(
            locale: Locale(locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: KubusNearbyArtPanel(
                controller: NearbyArtController(map: _FakeNearbyMapDelegate()),
                layout: KubusNearbyArtPanelLayout.desktopSidePanel,
                artworks: const <Artwork>[],
                markers: const <ArtMarker>[],
                basePosition: null,
                markerRead: MapMarkerRead.done,
                onRetry: null,
                viewportScope: viewportScope,
                radiusKm: 2,
                filterState: filters,
                searchQuery: '',
              ),
            ),
          ),
        ));
        await tester.pump();

        final l10n = AppLocalizations.of(
            tester.element(find.byType(KubusNearbyArtEmptyState)))!;
        final expectedHint = viewportScope
            ? l10n.mapNearbyNothingHint
            : l10n.mapNearbyNothingNearMeHint;
        final expectedTitle = viewportScope
            ? l10n.mapNearbyNothingTitle
            : l10n.mapNearbyNothingNearMeTitle;
        expect(find.text(expectedTitle), findsOneWidget);
        expect(find.text(expectedHint), findsOneWidget);
        if (!viewportScope) {
          expect(find.text(l10n.mapNearbyNothingHint), findsNothing);
        }
      });
    }
  }
}

Future<void> _exerciseFailureRetry(
  WidgetTester tester, {
  required KubusMapFilterState filters,
  required KubusNearbyArtPanelLayout layout,
  required double height,
  required bool collapsed,
  required bool showRow,
}) async {
  var read = MapMarkerRead.failed;
  var retries = 0;
  late StateSetter rebuild;
  final marker = _oldMarker();
  final controller = NearbyArtController(map: _FakeNearbyMapDelegate());

  Widget app() => ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: StatefulBuilder(builder: (context, setState) {
              rebuild = setState;
              return SizedBox(
                width: 390,
                height: height,
                child: KubusNearbyArtPanel(
                  controller: controller,
                  layout: layout,
                  artworks: const <Artwork>[],
                  markers: <ArtMarker>[marker],
                  basePosition: marker.position,
                  markerRead: read,
                  onRetry: () => setState(() {
                    retries++;
                    read = MapMarkerRead.reading;
                  }),
                  filterState: filters,
                  viewportScope: filters.scope == KubusMapScope.currentViewport,
                  radiusKm: 1,
                  onExpand: collapsed ? () {} : null,
                ),
              );
            }),
          ),
        ),
      );

  await tester.pumpWidget(app());
  await tester.pump();
  final l10n =
      AppLocalizations.of(tester.element(find.byType(KubusNearbyArtPanel)))!;

  if (collapsed) {
    final peek = find.byType(MapNearbyPeek);
    expect(peek, findsOneWidget);
    expect(find.descendant(of: peek, matching: find.text('1')), findsNothing);
    expect(
        find.descendant(
            of: peek, matching: find.text(l10n.mapNearbyLoadFailed)),
        findsOneWidget);
    expect(find.descendant(of: peek, matching: find.text(l10n.commonRetry)),
        findsOneWidget);
  } else {
    expect(find.byType(KubusNearbyArtFailedState), findsOneWidget);
    expect(find.text(l10n.mapNearbyLoadFailed), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text('Old nearby place'), findsOneWidget);
  }

  if (showRow) expect(find.text('Old nearby place'), findsOneWidget);

  final retryControl = find.ancestor(
      of: find.text(l10n.commonRetry), matching: find.byType(KubusPressable));
  expect(retryControl, findsOneWidget);
  tester.widget<KubusPressable>(retryControl).onPressed!();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(retries, 1);
  expect(find.text(l10n.mapNearbyLoadFailed), findsNothing);
  if (collapsed) {
    // The kept place still counts while the new read runs.
    expect(
        find.descendant(
            of: find.byType(MapNearbyPeek), matching: find.text('1')),
        findsOneWidget);
  } else {
    expect(find.byType(KubusNearbyArtLoadingState), findsOneWidget);
    expect(find.text('Old nearby place'), findsOneWidget);
  }

  rebuild(() => read = MapMarkerRead.done);
  await tester.pump();
  expect(find.text(l10n.mapNearbyLoadFailed), findsNothing);
  if (collapsed) {
    final peek = find.byType(MapNearbyPeek);
    expect(find.descendant(of: peek, matching: find.text('1')), findsOneWidget);
  } else {
    expect(find.text('Old nearby place'), findsOneWidget);
  }
}

ArtMarker _oldMarker() => ArtMarker(
      id: 'old-nearby-place',
      name: 'Old nearby place',
      description: 'Previously loaded public place',
      position: const LatLng(46.0569, 14.5058),
      type: ArtMarkerType.institution,
      createdAt: DateTime(2024),
      createdBy: 'test',
    );

class _FakeNearbyMapDelegate implements NearbyArtMapDelegate {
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
  }) async {}

  @override
  void selectMarker(
    ArtMarker marker, {
    List<ArtMarker>? stackedMarkers,
    int? stackIndex,
  }) {}

  @override
  void selectMarkerWhenLoaded(
    ArtMarker? Function(List<ArtMarker> markers) resolve,
  ) {}
}
