import 'package:art_kubus/widgets/tutorial/tutorial_overlay_scope.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_controller.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'dart:async';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/features/map/shared/map_marker_read.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/map/map_compass_needle.dart';
import 'package:art_kubus/widgets/map/map_desktop_chrome.dart';
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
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
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:art_kubus/features/map/capabilities/kubus_map_capabilities.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:art_kubus/widgets/map/controls/kubus_map_primary_controls.dart';
import 'package:art_kubus/widgets/map/map_world_chrome.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Widget _wrapWithProviders({
  required Widget child,
  required Size size,
  required Brightness brightness,
  required String locale,
}) {
  final themes = ThemeProvider();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => themes),
      ChangeNotifierProvider(
          create: (_) => ArtworkProvider()
            ..debugSetArtworkReadStateForTesting(hasLoaded: true)),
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
      data: MediaQueryData(size: size, disableAnimations: true),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark
            ? themes.darkTheme
            : themes.lightTheme,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(const EventChannel('hemanthraj/flutter_compass'),
            MockStreamHandler.inline(onListen: (arguments, events) {}));
  });

  test('marker reads accept only the newest scope, radius and viewport', () {
    final view = KubusMapFilterState.defaults();
    final near = view.withScope(KubusMapScope.nearMe);
    final wider = near.withNearMeRadiusKm(10);
    final gate = MapMarkerReadGate();
    final nearTicket = gate.waitFor(near);

    expect(
        resolveMapMarkerRead(
            loading: false,
            pending: gate.isWaiting,
            readingNear: false,
            scope: KubusMapScope.nearMe,
            failed: false,
            hasRead: true),
        MapMarkerRead.reading);
    expect(gate.complete(nearTicket, view), isFalse);
    expect(gate.complete(nearTicket, wider), isFalse);
    expect(gate.isWaiting, isTrue);
    final currentNear = gate.begin(near);
    expect(gate.complete(currentNear, near), isTrue);
    expect(gate.isWaiting, isFalse);

    final olderView = gate.begin(view);
    gate.waitFor(wider);
    expect(gate.complete(olderView, view), isFalse);
    final currentRadius = gate.begin(wider);
    expect(gate.complete(currentRadius, wider), isTrue);

    const areaA = GeoBounds(south: 46, west: 14, north: 46.1, east: 14.1);
    const smallPan =
        GeoBounds(south: 46.01, west: 14.01, north: 46.09, east: 14.09);
    const areaB = GeoBounds(south: 47, west: 15, north: 47.1, east: 15.1);
    final firstArea = gate.begin(view, viewportBounds: areaA, zoomBucket: 13);
    expect(
        gate.complete(firstArea, view,
            currentViewportBounds: smallPan, currentZoomBucket: 13),
        isTrue,
        reason: 'a pan inside the asked bounds needs no new read');

    final oldDensity = gate.begin(view, viewportBounds: areaA, zoomBucket: 13);
    expect(
        gate.complete(oldDensity, view,
            currentViewportBounds: smallPan, currentZoomBucket: 15),
        isFalse,
        reason: 'a read at another density does not answer this zoom');

    final earlierArea = gate.begin(view, viewportBounds: areaA, zoomBucket: 13);
    expect(
        gate.complete(earlierArea, view,
            currentViewportBounds: areaB, currentZoomBucket: 13),
        isFalse);
    expect(gate.isWaiting, isTrue);
    final latestArea = gate.begin(view, viewportBounds: areaB, zoomBucket: 13);
    expect(
        gate.complete(earlierArea, view,
            currentViewportBounds: areaB, currentZoomBucket: 13),
        isFalse,
        reason: 'a late completion cannot clear the latest request');
    expect(
        gate.complete(latestArea, view,
            currentViewportBounds: areaB, currentZoomBucket: 13),
        isTrue);
  });

  Future<dynamic> mount(WidgetTester tester,
      {required bool phone,
      double? initialZoom,
      TutorialOverlayController? tour}) async {
    final size = phone ? const Size(390, 844) : const Size(1440, 900);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Widget map = phone
        ? MapScreen(initialZoom: initialZoom)
        : DesktopMapScreen(initialZoom: initialZoom);
    await tester.pumpWidget(_wrapWithProviders(
        child: tour == null
            ? map
            : TutorialOverlayScope(controller: tour, child: map),
        size: size,
        brightness: Brightness.light,
        locale: 'en'));
    await tester.pump(const Duration(milliseconds: 500));
    return tester.state(find.byType(phone ? MapScreen : DesktopMapScreen));
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 6));
  }

  Finder inPeek(Finder what) =>
      find.descendant(of: find.byType(MapNearbyPeek), matching: what);

  void expectLooking(WidgetTester tester, bool phone) {
    if (phone) {
      expect(inPeek(find.byType(InlineLoading)), findsOneWidget);
      expect(inPeek(find.text('Retry')), findsNothing);
      expect(inPeek(find.text('0')), findsNothing);
    } else {
      expect(find.textContaining('Looking around'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Nothing on this part of the map.'), findsNothing);
    }
  }

  testWidgets('the phone never says 0 before a read found nothing',
      (tester) async {
    final state = await mount(tester, phone: true);
    state.debugSetMarkerReadForTest(loading: true);
    await tester.pump(const Duration(milliseconds: 400));
    expect(inPeek(find.text('0')), findsNothing);
    expect(inPeek(find.byType(InlineLoading)), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Looking around')), findsWidgets);

    state.debugSetMarkerReadForTest(failed: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(inPeek(find.text('0')), findsNothing);
    expect(inPeek(find.text('Retry')), findsOneWidget);
    expect(
        inPeek(find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.list)),
        findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('places did not load')), findsWidgets);

    state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
    state.debugSetMarkerReadForTest();
    // The count is taken after the frame that shows the read.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(inPeek(find.text('0')), findsOneWidget);
    await done(tester);
  });

  testWidgets('the count waits for the works, not for ever', (tester) async {
    final state = await mount(tester, phone: true);
    final works = (state.context as BuildContext).read<ArtworkProvider>();
    final answer = Completer<http.Response>();
    var asked = 0;
    BackendApiService().setHttpClient(MockClient((request) {
      if (request.url.path == '/api/artworks') asked++;
      return answer.future;
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    works.debugSetArtworkReadStateForTesting(hasLoaded: false);
    state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(inPeek(find.text('0')), findsNothing);
    // Nobody else reads the list after a sign-out, so the count asks for it.
    expect(asked, 1);
    // The list of works did not load: the places read are counted without it.
    answer.complete(http.Response('', 400));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(works.artworksReadFailed, isTrue);
    expect(inPeek(find.text('0')), findsOneWidget);
    await done(tester);
  });

  testWidgets('the desktop panel says what the marker read says',
      (tester) async {
    final state = await mount(tester, phone: false);
    state.debugSetMarkerReadForTest(loading: true);
    state.debugOpenNearbyPanelForTest();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Looking around…'), findsNothing);
    expect(find.textContaining('on the map'), findsNothing);
    expect(find.textContaining('No nearby'), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Looking around…'), findsOneWidget);

    state.debugSetMarkerReadForTest(failed: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('The places did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Looking around…'), findsNothing);

    state.debugSetMarkerReadForTest();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Nothing on this part of the map.'), findsOneWidget);
    expect(find.text('Move the map or change the filters.'), findsOneWidget);
    await done(tester);
  });

  testWidgets('a desktop map says that its places did not load, once',
      (tester) async {
    final state = await mount(tester, phone: false);
    final notice = find.byType(MapDesktopReadFailed);
    expect(notice, findsNothing);
    state.debugSetMarkerReadForTest(failed: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(notice, findsOneWidget);
    expect(find.text('The places did not load.'), findsOneWidget);
    expect(find.text('Retry').hitTestable(), findsOneWidget);
    final view = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(tester.getRect(notice).bottom, view.height - MapDesktopFrame.edge);

    // The open list says it itself.
    state.debugOpenNearbyPanelForTest();
    await tester.pump(const Duration(milliseconds: 400));
    expect(notice, findsNothing);
    expect(find.text('The places did not load.'), findsOneWidget);
    await done(tester);
  });

  for (final phone in [true, false]) {
    testWidgets(
        'a target read says how it went (${phone ? 'phone' : 'desktop'})',
        (tester) async {
      var status = 200;
      BackendApiService().setHttpClient(MockClient((request) async =>
          http.Response('{"success":true,"data":[]}', status,
              headers: const {'content-type': 'application/json'})));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final state = await mount(tester, phone: phone);
      if (!phone) state.debugOpenNearbyPanelForTest();
      final failedWords = phone ? 'Retry' : 'The places did not load.';

      state.debugSetMarkerReadForTest(failed: true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(failedWords), findsOneWidget);
      await state.debugLoadMarkersAroundTargetForTest(const LatLng(46, 14));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(failedWords), findsNothing);

      status = 500;
      await state.debugLoadMarkersAroundTargetForTest(const LatLng(47, 15));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(failedWords), findsOneWidget);
      await done(tester);
    });
  }

  for (final phone in [true, false]) {
    for (final staleResult in ['failed', 'empty', 'full']) {
      testWidgets(
          'a late $staleResult viewport read is ignored (${phone ? 'phone' : 'desktop'})',
          (tester) async {
        MapMarkerService().clearCache();
        final replies = <Completer<http.Response>>[];
        var holdMarkerReads = false;
        BackendApiService().setHttpClient(MockClient((request) {
          // A failed read asks the second source; it is away as well.
          if (request.url.queryParameters['source'] == 'orbit') {
            return Future.value(_markerReadResponse('[]', status: 500));
          }
          if (holdMarkerReads && request.url.path == '/api/art-markers') {
            final reply = Completer<http.Response>();
            replies.add(reply);
            return reply.future;
          }
          return Future.value(_markerReadResponse('[]'));
        }));
        addTearDown(() =>
            BackendApiService().setHttpClient(createPlatformHttpClient()));

        final state = await mount(tester, phone: phone, initialZoom: 13);
        if (!phone) {
          state.debugOpenNearbyPanelForTest();
          await tester.pump(const Duration(milliseconds: 100));
        }

        const areaA = GeoBounds(south: 46, west: 14, north: 46.1, east: 14.1);
        const areaB = GeoBounds(south: 47, west: 15, north: 47.1, east: 15.1);
        const centerA = LatLng(46.05, 14.05);
        const centerB = LatLng(47.05, 15.05);
        holdMarkerReads = true;
        final oldRead = state.debugReadViewForTest(areaA, centerA);
        await tester.pump();
        await tester.pump();
        expect(replies, hasLength(1));

        // The camera has moved outside area A while its response is pending.
        state.debugVisibleBoundsForTest = areaB;
        final oldPayload = switch (staleResult) {
          'failed' => _markerReadResponse('[]', status: 500),
          'empty' => _markerReadResponse('[]'),
          _ => _markerReadResponse(
              '[{"id":"old-area-marker","name":"Old area record",'
              '"markerType":"institution","latitude":46.05,'
              '"longitude":14.05}]'),
        };
        replies.single.complete(oldPayload);
        await oldRead;
        await tester.pump();
        // The line itself appears only after a short wait.
        await tester.pump(const Duration(milliseconds: 400));
        expectLooking(tester, phone);
        expect(state.debugNearMarkerIdsForTest,
            isNot(contains('old-area-marker')));

        final currentRead = state.debugReadViewForTest(areaB, centerB);
        await tester.pump();
        expect(replies, hasLength(2));
        expectLooking(tester, phone);

        final currentPayload = switch (staleResult) {
          'failed' => _markerReadResponse(
              '[{"id":"current-area-marker","name":"Current area record",'
              '"markerType":"institution","latitude":47.05,'
              '"longitude":15.05}]'),
          'empty' => _markerReadResponse('[]', status: 500),
          _ => _markerReadResponse('[]'),
        };
        replies[1].complete(currentPayload);
        await currentRead;
        await tester.pump();
        await tester.pump();

        switch (staleResult) {
          case 'failed':
            expect(state.debugNearMarkerIdsForTest,
                contains('current-area-marker'));
            if (phone) {
              expect(inPeek(find.text('1')), findsOneWidget);
            } else {
              expect(find.text('Current area record'), findsOneWidget);
              expect(find.text('The places did not load.'), findsNothing);
            }
            break;
          case 'empty':
            if (phone) {
              expect(inPeek(find.text('Retry')), findsOneWidget);
              expect(inPeek(find.text('0')), findsNothing);
            } else {
              expect(find.text('The places did not load.'), findsOneWidget);
              expect(
                  find.text('Nothing on this part of the map.'), findsNothing);
            }
            break;
          case 'full':
            expect(state.debugNearMarkerIdsForTest, isEmpty);
            if (phone) {
              expect(inPeek(find.text('0')), findsOneWidget);
            } else {
              expect(find.text('Nothing on this part of the map.'),
                  findsOneWidget);
            }
            break;
        }
        await done(tester);
      });
    }
  }

  for (final phone in [true, false]) {
    testWidgets(
        'a failed read takes nothing off the map (${phone ? 'phone' : 'desktop'})',
        (tester) async {
      MapMarkerService().clearCache();
      addTearDown(MapMarkerService().clearCache);
      const area = GeoBounds(south: 46, west: 14, north: 46.1, east: 14.1);
      const elsewhere = GeoBounds(south: 47, west: 15, north: 47.1, east: 15.1);
      var away = false;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/art-markers') {
          return _markerReadResponse('[]');
        }
        return away
            ? _markerReadResponse('[]', status: 500)
            : _markerReadResponse('[{"id":"shown","name":"Shown record",'
                '"markerType":"institution","latitude":46.05,'
                '"longitude":14.05}]');
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final state = await mount(tester, phone: phone, initialZoom: 13);
      if (!phone) state.debugOpenNearbyPanelForTest();
      await state.debugReadViewForTest(area, const LatLng(46.05, 14.05));
      await tester.pump();
      expect(state.debugNearMarkerIdsForTest, contains('shown'));

      // Another reader asks for another place: that is the last answer now.
      await MapMarkerService().loadMarkersInBounds(
          center: const LatLng(47.05, 15.05),
          bounds: elsewhere,
          forceRefresh: true);
      away = true;
      await state.debugReadViewForTest(area, const LatLng(46.05, 14.05));
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.debugNearMarkerIdsForTest, contains('shown'));
      expect(find.text(phone ? 'Retry' : 'The places did not load.'),
          findsOneWidget);

      // In another view it still stands where it is, but is not listed there.
      await state.debugReadViewForTest(elsewhere, const LatLng(47.05, 15.05));
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.debugNearMarkerIdsForTest, isEmpty);
      expect(find.text(phone ? 'Retry' : 'The places did not load.'),
          findsOneWidget);
      await done(tester);
    });
  }

  for (final phone in [true, false]) {
    testWidgets(
        'a failed Near me read lists nothing of the view before it (${phone ? 'phone' : 'desktop'})',
        (tester) async {
      MapMarkerService().clearCache();
      addTearDown(MapMarkerService().clearCache);
      const area = GeoBounds(south: 46, west: 14, north: 46.1, east: 14.1);
      const here = LatLng(46.05, 14.05);
      var away = false;
      BackendApiService().setHttpClient(
          MockClient((request) async => request.url.path != '/api/art-markers'
              ? _markerReadResponse('[]')
              : away
                  ? _markerReadResponse('[]', status: 500)
                  : _markerReadResponse('[{"id":"shown","name":"Shown record",'
                      '"markerType":"institution","latitude":46.05,'
                      '"longitude":14.05}]')));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final state = await mount(tester, phone: phone, initialZoom: 13);
      if (!phone) state.debugOpenNearbyPanelForTest();
      await state.debugReadViewForTest(area, here);
      await tester.pump();
      expect(state.debugNearMarkerIdsForTest, contains('shown'));

      state.debugSetFilterStateForTest(
          KubusMapFilterState(scope: KubusMapScope.nearMe));
      away = true;
      await state.debugReadNearForTest(here);
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.debugNearMarkerIdsForTest, isEmpty);

      away = false;
      await state.debugReadNearForTest(here);
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.debugNearMarkerIdsForTest, contains('shown'));

      // Once read around the visitor, a failed repeat keeps the list.
      away = true;
      await state.debugReadNearForTest(here);
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.debugNearMarkerIdsForTest, contains('shown'));
      await done(tester);
    });
  }

  for (final phone in [true, false]) {
    testWidgets(
        'failed Near me survives target (${phone ? 'phone' : 'desktop'})',
        (tester) async {
      final response = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((_) => response.future));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final state = await mount(tester, phone: phone);
      if (!phone) state.debugOpenNearbyPanelForTest();
      state.debugSetFilterStateForTest(
          KubusMapFilterState(scope: KubusMapScope.nearMe));
      state.debugSetMarkerReadForTest(failed: true);
      await tester.pump(const Duration(milliseconds: 100));

      final targetRead =
          state.debugLoadMarkersAroundTargetForTest(const LatLng(46, 14));
      await tester.pump(const Duration(milliseconds: 400));
      if (phone) {
        expect(find.text('Retry'), findsOneWidget);
        expect(
            find.bySemanticsLabel(RegExp('places did not load')), findsWidgets);
      } else {
        expect(find.text('The places did not load.'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
      }
      expect(find.text('Looking around…'), findsNothing);

      response.complete(http.Response('{"success":true,"data":[]}', 200,
          headers: const {'content-type': 'application/json'}));
      await targetRead;
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Retry'), findsOneWidget);
      if (!phone) expect(find.text('The places did not load.'), findsOneWidget);
      await done(tester);
    });
  }

  /// Where the Close square stands: both panels open at the same place.
  double closeInset(WidgetTester tester) {
    final close =
        find.byWidgetPredicate((w) => w is MapSquare && w.label == 'Close');
    expect(close, findsOneWidget);
    return tester.getTopLeft(close).dy;
  }

  testWidgets('desktop Filters closes as Near does, and says nothing of 0',
      (tester) async {
    final state = await mount(tester, phone: false);
    state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
    state.debugOpenNearbyPanelForTest();
    await tester.pump(const Duration(milliseconds: 400));
    final near = closeInset(tester);

    state.debugSetMarkerReadForTest(failed: true);
    await tester.tap(find
        .byWidgetPredicate(
            (w) => w is KubusPressable && w.label == 'Show filters')
        .first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Active filters: 0'), findsNothing);
    expect(closeInset(tester), near);
    await tester.tap(
        find.byWidgetPredicate((w) => w is MapSquare && w.label == 'Close'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('What to show'), findsNothing);
    await done(tester);
  });

  for (final phone in [true, false]) {
    testWidgets(
        'taking the ${phone ? 'phone' : 'desktop'} map down with its tour open '
        'throws nothing', (tester) async {
      final tour = TutorialOverlayController();
      addTearDown(tour.dispose);
      final state = await mount(tester, phone: phone, tour: tour);
      // The lower bar has been measured: nothing rebuilds under the tour.
      await tester.pump(const Duration(milliseconds: 500));
      await state.debugRequestAutomaticTutorialForTest();
      await tester.pump();
      expect(state.debugTutorialShownForTest, isTrue);
      final size = tester.view.physicalSize;
      await tester.pumpWidget(_wrapWithProviders(
          child: const SizedBox.shrink(),
          size: size,
          brightness: Brightness.light,
          locale: 'en'));
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  }

  testWidgets('the phone map stands on a flat ground', (tester) async {
    await mount(tester, phone: true);
    expect(find.byType(AnimatedGradientBackground), findsNothing);
    expect(
        find.byWidgetPredicate((w) =>
            w is ColoredBox &&
            w.color == ArtMapView.loadingGround(isDarkMode: false)),
        findsWidgets);
    await done(tester);
  });

  Widget host(Widget child, {String locale = 'en'}) => _wrapWithProviders(
      child: Scaffold(body: Center(child: child)),
      size: const Size(390, 844),
      brightness: Brightness.light,
      locale: locale);

  // Coordinator, 22 December (from the web walk): one phone layout at every
  // zoom, and nothing open that nobody pressed.
  for (final locale in ['en', 'sl']) {
    testWidgets('the world view keeps the approved phone layout ($locale)',
        (tester) async {
      KubusMapCapabilities.debugOverride(KubusMapCapabilities.globe);
      addTearDown(() => KubusMapCapabilities.debugOverride(null));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrapWithProviders(
          child: const MapScreen(initialZoom: 2),
          size: const Size(390, 844),
          brightness: Brightness.light,
          locale: locale));
      await tester.pump(const Duration(milliseconds: 500));
      expect(isMapWorld(2), isTrue);
      expect(find.byType(KubusFamilySquare), findsOneWidget);
      expect(find.byType(KubusMapPrimaryControls), findsOneWidget);
      expect(find.byType(MapNearbyPeek), findsOneWidget);
      expect(inPeek(find.text('0')), findsNothing);
      expect(find.textContaining('Zoom in to open'), findsNothing);
      final state = tester.state(find.byType(MapScreen)) as dynamic;
      expect(state.debugSelectedMarkerIdForTest, isNull);
      await done(tester);
    });
  }

  testWidgets('a view too wide to list places says so, not 0', (tester) async {
    await tester.pumpWidget(host(
        MapNearbyPeek(count: 0, read: MapMarkerRead.overview, expand: () {})));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('0'), findsNothing);
    expect(find.byType(InlineLoading), findsNothing);
    // No empty slot where the number would stand.
    final block = tester.getRect(find.byType(KubusOffsetBlock));
    expect(block.right - tester.getRect(find.text('Nearby')).right,
        closeTo(13, 7));
  });

  testWidgets('a failed Nearby control repeats the read on a tap',
      (tester) async {
    var retried = 0, expanded = 0;
    await tester.pumpWidget(host(
        MapNearbyPeek(
            count: 0,
            read: MapMarkerRead.failed,
            retry: () => retried++,
            expand: () => expanded++),
        locale: 'sl'));
    await tester.tap(find.text('Poskusi znova'));
    expect(retried, 1);
    expect(expanded, 0);
  });

  testWidgets('older places keep their count while a new read runs',
      (tester) async {
    await tester.pumpWidget(host(
        MapNearbyPeek(count: 3, read: MapMarkerRead.reading, expand: () {})));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3'), findsOneWidget);
    expect(find.byType(InlineLoading), findsNothing);
  });

  test('the compass needle is solid north and outlined south at any bearing',
      () {
    const n = MapCompassNeedle.cells;
    for (final bearing in [0.0, 45.0, 90.0, 135.0, 225.0]) {
      final cells = MapCompassNeedle.cellsFor(bearing);
      // North on screen is turned by -bearing from straight up.
      final rad = bearing * 3.141592653589793 / 180;
      final ux = -math.sin(rad), uy = -math.cos(rad);
      var north = 0, south = 0;
      for (var i = 0; i < cells.length; i++) {
        if (!cells[i]) continue;
        final along = (i % n + 0.5 - n / 2) * ux + (i ~/ n + 0.5 - n / 2) * uy;
        along > 0 ? north++ : south++;
      }
      expect(north, greaterThan(south), reason: 'bearing $bearing');
      expect(south, greaterThan(3), reason: 'bearing $bearing');
    }
  });
}

http.Response _markerReadResponse(String data, {int status = 200}) {
  final success = status >= 200 && status < 300;
  return http.Response(
    '{"success":$success,"data":$data}',
    status,
    headers: const {'content-type': 'application/json'},
  );
}
