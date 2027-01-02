// A 3D stage on a phone's browser takes the large canvas: the phone map takes
// its view down and mounts it again, once, where the visitor left it.
import 'package:art_kubus/features/map/controller/map_target_coordinator.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/services/large_canvas_hold.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:art_kubus/widgets/map_marker_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';

Widget _wrapWithProviders({
  required Widget child,
  required Size size,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ChangeNotifierProvider(create: (_) => ArtworkProvider()),
      ChangeNotifierProvider(create: (_) => TaskProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider()),
      ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => NavigationProvider()),
      ChangeNotifierProvider(create: (_) => ExhibitionsProvider()),
      ChangeNotifierProvider(create: (_) => EventsProvider()),
      ChangeNotifierProvider(
        create: (_) => ActivationPromptProvider(),
      ),
      ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
      ChangeNotifierProvider(create: (_) => PresenceProvider()),
      ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
      Provider<TileProviders>(
        create: (context) => TileProviders(context.read<ThemeProvider>()),
        dispose: (_, value) => value.dispose(),
      ),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

/// Just enough of a platform map to see where the camera is sent.
class _Camera implements ml.MapLibreMapController {
  final List<String> moves = <String>[];

  @override
  ml.CameraPosition? get cameraPosition => null;

  @override
  final List<ml.OnFeatureInteractionCallback> onFeatureTapped = [];

  @override
  final List<ml.OnFeatureHoverCallback> onFeatureHover = [];

  @override
  Future<bool?> animateCamera(ml.CameraUpdate cameraUpdate,
      {Duration? duration}) async {
    moves.add('${cameraUpdate.toJson()}');
    return true;
  }

  @override
  Future<bool?> moveCamera(ml.CameraUpdate cameraUpdate) =>
      animateCamera(cameraUpdate);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    seen.add('${invocation.memberName}');
    return Future<void>.value();
  }

  final Set<String> seen = <String>{};
}

void main() {
  const size = Size(420, 820);
  const center = ll.LatLng(46.0569, 14.5058);

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> pumpMap(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_wrapWithProviders(
      size: size,
      child: const MapScreen(
        initialCenter: center,
        initialZoom: 16,
        autoFollow: false,
      ),
    ));
    await settle(tester);
  }

  setUp(() => LargeCanvasHold.holders.value = 0);

  testWidgets('the map view leaves while held and returns once, in place',
      (tester) async {
    await pumpMap(tester);
    final view = find.byType(ArtMapView);
    expect(view, findsOneWidget);

    final first = LargeCanvasHold.acquire();
    final second = LargeCanvasHold.acquire();
    await settle(tester);
    expect(view, findsNothing);

    first();
    await settle(tester);
    expect(view, findsNothing, reason: 'the second stage still holds it');

    second();
    await settle(tester);
    expect(view, findsOneWidget);
    final map = tester.widget<ArtMapView>(view);
    expect(map.initialCenter, center);
    expect(map.initialZoom, 16);

    second();
    await settle(tester);
    expect(view, findsOneWidget);
    expect(LargeCanvasHold.held, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a map opened under a stage starts without its view',
      (tester) async {
    final release = LargeCanvasHold.acquire();
    await pumpMap(tester);
    expect(find.byType(ArtMapView), findsNothing);
    release();
    await settle(tester);
    expect(find.byType(ArtMapView), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('phone web marker placement hands over and restores the map',
      (tester) async {
    await pumpMap(tester);
    final view = find.byType(ArtMapView);
    expect(view, findsOneWidget);

    final release = holdLargeCanvasForMarkerPlacement(
      isWeb: true,
      shortestSide: size.shortestSide,
    );
    expect(release, isNotNull);
    await settle(tester);
    expect(view, findsNothing);

    release!();
    await settle(tester);
    expect(view, findsOneWidget);
    final map = tester.widget<ArtMapView>(view);
    expect(map.initialCenter, center);
    expect(map.initialZoom, 16);

    expect(
      holdLargeCanvasForMarkerPlacement(
        isWeb: true,
        shortestSide: 900,
      ),
      isNull,
      reason: 'desktop web can keep its existing map surface',
    );
    expect(
      holdLargeCanvasForMarkerPlacement(
        isWeb: false,
        shortestSide: size.shortestSide,
      ),
      isNull,
      reason: 'native map placement does not take the browser canvas lease',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('and with the turn and tilt the visitor chose', (tester) async {
    await pumpMap(tester);
    final view = find.byType(ArtMapView);
    final l = AppLocalizations.of(tester.element(view))!;
    // The visitor lays the map flat: not the opening view any more.
    await tester.tap(find.byTooltip(l.mapIsometricViewDisableTooltip));
    await settle(tester);
    final release = LargeCanvasHold.acquire();
    await settle(tester);
    release();
    await settle(tester);
    // Read dynamically, so a missing field fails the test and not the build.
    final map = tester.widget<ArtMapView>(view) as dynamic;
    expect(map.initialTilt, 0);
    expect(map.initialBearing, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('"Show on map" asked while the view is away is kept for it',
      (tester) async {
    await pumpMap(tester);
    final view = find.byType(ArtMapView);
    Future<_Camera> open() async {
      final camera = _Camera();
      final map = tester.widget<ArtMapView>(view);
      map.onMapCreated(camera);
      map.onStyleLoaded!();
      return camera;
    }

    // The marker icons are drawn by the engine: that takes real time.
    Future<void> untilSentTo(_Camera camera, String latitude) async {
      for (var i = 0; i < 200 && !camera.moves.join().contains(latitude); i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await settle(tester);
      }
    }

    final first = await open();
    tester
        .element(find.byType(MapScreen))
        .read<MapDeepLinkProvider>()
        .showOnMap(
          const MapShellRequest(MapTargetIntent(
            subjectId: 'place-0',
            subjectType: 'institution',
            preferredPosition: ll.LatLng(46.5, 15.5),
          )),
        );
    await untilSentTo(first, '46.5');
    // The request reaches a map that is there, so the one below can be judged.
    expect(first.moves.join(), contains('46.5'),
        reason: 'calls: ${first.seen}');
    final release = LargeCanvasHold.acquire();
    await settle(tester);
    expect(view, findsNothing);
    tester
        .element(find.byType(MapScreen))
        .read<MapDeepLinkProvider>()
        .showOnMap(
          const MapShellRequest(MapTargetIntent(
            subjectId: 'place-1',
            subjectType: 'institution',
            preferredPosition: ll.LatLng(45.5481, 13.7302),
          )),
        );
    await settle(tester);
    release();
    await settle(tester);
    final camera = await open();
    await untilSentTo(camera, '45.5481');
    expect(camera.moves.join(), contains('45.5481'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the desktop map, which a tablet gets, gives the canvas too',
      (tester) async {
    const wide = Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = wide;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_wrapWithProviders(
      size: wide,
      child: const DesktopMapScreen(
        initialCenter: center,
        initialZoom: 16,
        autoFollow: false,
      ),
    ));
    await settle(tester);
    final view = find.byType(ArtMapView);
    expect(view, findsOneWidget);
    final release = LargeCanvasHold.acquire();
    await settle(tester);
    expect(view, findsNothing);
    release();
    await settle(tester);
    expect(view, findsOneWidget);
    final map = tester.widget<ArtMapView>(view);
    expect(map.initialZoom, 16);
    expect(map.initialCenter, center);
    expect(map.initialTilt, isNotNull);
    expect(map.initialBearing, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });
}
