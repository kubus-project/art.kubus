import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/map/panels/kubus_detail_panel.dart';
import 'package:art_kubus/widgets/detail/poap_detail_card.dart';
import 'package:art_kubus/widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:art_kubus/widgets/common/kubus_arrival.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/widgets/map/navigation/kubus_walking_navigation_panel.dart';
import 'package:art_kubus/widgets/map/navigation/map_route_sheet.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/map/capabilities/kubus_map_capabilities.dart';
import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/features/map/nearby/nearby_art_controller.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_filter_content.dart';
import 'package:art_kubus/widgets/map/map_result_rows.dart';
import 'package:art_kubus/widgets/map/discovery/kubus_discovery_path_card.dart';
import 'package:art_kubus/services/walking_directions_service.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/features/map/shared/map_spatial_framing.dart';
import 'package:art_kubus/features/map/controller/map_target_coordinator.dart';
import 'package:art_kubus/features/map/navigation/map_shell_request.dart'
    show MapShellReceiver;
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/street_art_claims_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/map_core/map_ui_state_coordinator.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_controller.dart';
import 'package:art_kubus/widgets/tutorial/tutorial_overlay_scope.dart';
import 'package:art_kubus/features/map/shared/map_recenter_feedback.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/map/controls/kubus_map_primary_controls.dart';
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:art_kubus/widgets/map_overlay_blocker.dart';
import 'package:art_kubus/widgets/map/map_desktop_chrome.dart';
import 'package:art_kubus/widgets/common/kubus_map_controls.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_header.dart';
import 'package:art_kubus/widgets/map/panels/kubus_create_marker_panel.dart';
import 'package:art_kubus/widgets/map_marker_dialog.dart';
import 'package:art_kubus/widgets/map/dialogs/street_art_claims_dialog.dart';
import 'package:art_kubus/core/app_route_observer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';
import '../support/account_session_fixture.dart';

/// The second review of the map chapter (map-review-2) and R63.

class _NoMap extends Fake implements NearbyArtMapDelegate {}

class _Camera extends Fake implements ml.MapLibreMapController {
  _Camera(this.zoom);

  final double zoom;
  final List<double> requested = <double>[];

  @override
  ml.CameraPosition get cameraPosition =>
      ml.CameraPosition(target: const ml.LatLng(46, 14), zoom: zoom);

  @override
  final onFeatureTapped = <ml.OnFeatureInteractionCallback>[];

  void _note(ml.CameraUpdate update) => requested
      .add((((update.toJson() as List)[1] as Map)['zoom'] as num).toDouble());

  @override
  Future<bool?> moveCamera(ml.CameraUpdate cameraUpdate) async {
    _note(cameraUpdate);
    return true;
  }

  @override
  Future<bool?> animateCamera(ml.CameraUpdate cameraUpdate,
      {Duration? duration}) async {
    _note(cameraUpdate);
    return true;
  }
}

class _SlowCamera extends _Camera {
  _SlowCamera(super.zoom);

  bool hold = false;
  final Completer<ml.LatLngBounds> _bounds = Completer();

  static final ml.LatLngBounds _here = ml.LatLngBounds(
      southwest: const ml.LatLng(46.0, 14.4),
      northeast: const ml.LatLng(46.1, 14.6));

  void release() => _bounds.complete(_here);

  @override
  Future<ml.LatLngBounds> getVisibleRegion() =>
      hold ? _bounds.future : Future.value(_here);
}

class _Location extends Fake implements WalkingLocationApi {
  _Location(this.result);

  WalkingLocationAccessResult result;
  int prompted = 0;

  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) async {
    if (requestPermission) prompted++;
    return result;
  }

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      const Stream<WalkingLocationFix>.empty();
}

class _CountingWalkingDirectionsApi implements WalkingDirectionsApi {
  _CountingWalkingDirectionsApi({required this.hold});

  final bool hold;
  final List<LatLng> destinations = <LatLng>[];
  Completer<WalkingRoute>? heldAnswer;

  @override
  Future<WalkingRoute> route({
    required LatLng origin,
    required LatLng destination,
  }) {
    destinations.add(destination);
    if (!hold) {
      return Future<WalkingRoute>.value(_walkingRoute(origin, destination));
    }
    final answer = Completer<WalkingRoute>();
    heldAnswer = answer;
    return answer.future;
  }

  @override
  void dispose() {}
}

WalkingRoute _walkingRoute(LatLng origin, LatLng destination) => WalkingRoute(
      points: <LatLng>[origin, destination],
      steps: <WalkingRouteStep>[
        WalkingRouteStep(
          type: 'depart',
          modifier: 'straight',
          roadName: 'Test street',
          location: origin,
          distanceMeters: 120,
          durationSeconds: 90,
          geometryIndex: 0,
        ),
        WalkingRouteStep(
          type: 'arrive',
          modifier: 'straight',
          roadName: '',
          location: destination,
          distanceMeters: 0,
          durationSeconds: 0,
          geometryIndex: 1,
        ),
      ],
      distanceMeters: 120,
      durationSeconds: 90,
    );

/// A position the person allows only when the test says so.
class _LateLocation extends Fake implements WalkingLocationApi {
  final Completer<WalkingLocationAccessResult> answer = Completer();
  final StreamController<WalkingLocationFix> stream =
      StreamController<WalkingLocationFix>.broadcast();

  static WalkingLocationFix fix(LatLng at) => WalkingLocationFix(
      position: at, accuracyMeters: 8, timestamp: DateTime(2026, 12, 23));

  void grant(LatLng at) => answer.complete(WalkingLocationAccessResult(
      WalkingLocationAccessStatus.available,
      fix: fix(at)));

  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) =>
      requestPermission
          ? answer.future
          : Future.value(const WalkingLocationAccessResult(
              WalkingLocationAccessStatus.permissionNotRequested));

  @override
  Stream<WalkingLocationFix> liveFixes() => stream.stream;
}

class _MapSignerWallet extends WalletProvider {
  _MapSignerWallet(this.address) : super(deferInit: true);

  final String address;
  int ensureCalls = 0;
  bool acceptSignatures = true;

  @override
  String? get currentWalletAddress => address;

  @override
  bool get hasWalletIdentity => address.isNotEmpty;

  @override
  bool get canTransact => true;

  /// The account's own wallet, as its server profile names it.
  @override
  Future<String?> readAccountWallet() async => address;

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    ensureCalls += 1;
    return acceptSignatures && walletAddress == address;
  }
}

class _EntryRestoredMapExecutor implements PendingActionExecutor {
  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) async =>
      const PendingActionExecutionResult(PendingActionOutcome.entryRestored);
}

ProfileProvider _signedInMapProfile(String accountId) {
  final profile = ProfileProvider();
  profile.setCurrentUser(UserProfile(
    id: 'profile-$accountId',
    userId: accountId,
    walletAddress: 'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar',
    username: 'map_$accountId',
    displayName: 'Map Account',
    bio: '',
    avatar: '',
    createdAt: DateTime(2026, 12, 24),
    updatedAt: DateTime(2026, 12, 24),
  ));
  return profile;
}

Future<PendingActionProvider> _completedAddMarkerEntry(
  ProfileProvider profile, {
  PendingActionProvider? pendingActions,
}) async {
  final pending = pendingActions ??
      (PendingActionProvider(executor: _EntryRestoredMapExecutor())
        ..bindIdentityOwner(profile));
  await pending.capture(PendingActionIntent.create(
    actionType: PendingActionType.addMarker,
    targetType: PendingActionTargetType.marker,
    targetId: 'new-marker-46.0569-14.5058',
    returnRoute: '/map',
    sourceScreen: 'map_add_marker',
    returnArguments: const <String, String>{
      'lat': '46.0569',
      'lng': '14.5058',
    },
  )!);
  final result = await pending.confirm(
    artworkProvider: ArtworkProvider(),
    savedItemsProvider: SavedItemsProvider(),
  );
  if (result.outcome != PendingActionOutcome.entryRestored) {
    throw StateError('The map entry fixture did not settle as entryRestored.');
  }
  return pending;
}

Future<PendingActionProvider> _completedClaimMarkerEntry(
  ProfileProvider profile, {
  required String markerId,
  PendingActionProvider? pendingActions,
}) async {
  final pending = pendingActions ??
      (PendingActionProvider(executor: _EntryRestoredMapExecutor())
        ..bindIdentityOwner(profile));
  await pending.capture(PendingActionIntent.create(
    actionType: PendingActionType.claimMarker,
    targetType: PendingActionTargetType.marker,
    targetId: markerId,
    markerId: markerId,
    targetLabel: 'Claimable wall',
    returnRoute: '/map',
    sourceScreen: 'map_marker_claim',
  )!);
  final result = await pending.confirm(
    artworkProvider: ArtworkProvider(),
    savedItemsProvider: SavedItemsProvider(),
  );
  if (result.outcome != PendingActionOutcome.entryRestored) {
    throw StateError(
        'The marker claim fixture did not settle as entryRestored.');
  }
  return pending;
}

Future<void> _pumpUntilMapForm(
  WidgetTester tester,
  Finder finder,
) async {
  // The form waits for the lists it offers, which are decoded in real time.
  for (var i = 0; i < 36; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    if (finder.evaluate().isNotEmpty) return;
  }
}

/// Takes the page down and lets the reads of an opened form run out.
Future<void> _closeMapWithForm(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 150));
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 25));
}

Widget _wrapWithProviders({
  required Widget child,
  required Size size,
  required Brightness brightness,
  required String locale,
  Map<String, WidgetBuilder> routes = const <String, WidgetBuilder>{},
  double textScale = 1,
  bool still = true,
  ProfileProvider? profileProvider,
  PendingActionProvider? pendingActionProvider,
  WalkingNavigationProvider? walkingProvider,
  WalletProvider? walletProvider,
  EdgeInsets viewPadding = EdgeInsets.zero,
}) {
  final themes = ThemeProvider();
  final profile = profileProvider ?? ProfileProvider();
  final wallet = walletProvider ?? WalletProvider();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => themes),
      ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      if (pendingActionProvider != null)
        ChangeNotifierProvider<PendingActionProvider>.value(
          value: pendingActionProvider,
        ),
      if (walkingProvider != null)
        ChangeNotifierProvider<WalkingNavigationProvider>.value(
          value: walkingProvider,
        )
      else
        ChangeNotifierProvider(create: (_) => WalkingNavigationProvider()),
      ChangeNotifierProvider(
          create: (_) => ArtworkProvider()
            ..debugSetArtworkReadStateForTesting(hasLoaded: true)),
      ChangeNotifierProvider(create: (_) => TaskProvider()),
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ChangeNotifierProvider(create: (_) => StreetArtClaimsProvider()),
      ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => NavigationProvider()),
      ChangeNotifierProvider(create: (_) => ExhibitionsProvider()),
      ChangeNotifierProvider(create: (_) => EventsProvider()),
      ChangeNotifierProvider(create: (_) => InstitutionProvider()),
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
      data: MediaQueryData(
          padding: viewPadding,
          viewPadding: viewPadding,
          size: size,
          disableAnimations: still,
          textScaler: TextScaler.linear(textScale)),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorObservers: <NavigatorObserver>[appRouteObserver],
        routes: routes,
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
  setUpAll(() => QaFontLoader.ensureLoaded());

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(const EventChannel('hemanthraj/flutter_compass'),
            MockStreamHandler.inline(onListen: (arguments, events) {}));
  });

  Future<dynamic> mount(WidgetTester tester,
      {required bool phone,
      WalkingLocationApi? location,
      String locale = 'en',
      Size phoneSize = const Size(390, 844),
      Size desktopSize = const Size(1440, 900),
      double textScale = 1,
      bool still = true,
      double? initialZoom,
      WalkingNavigationIntent? walking,
      Map<String, WidgetBuilder> routes = const <String, WidgetBuilder>{},
      ProfileProvider? profileProvider,
      PendingActionProvider? pendingActionProvider,
      WalkingNavigationProvider? walkingProvider,
      WalletProvider? walletProvider,
      TutorialOverlayController? tour,
      EdgeInsets viewPadding = EdgeInsets.zero}) async {
    final size = phone ? phoneSize : desktopSize;
    final map = phone
        ? MapScreen(
            initialZoom: initialZoom,
            walkingLocationApi: location,
            walkingNavigationIntent: walking)
        : DesktopMapScreen(
            initialZoom: initialZoom,
            walkingLocationApi: location,
            walkingNavigationIntent: walking);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrapWithProviders(
        child: tour == null
            ? map
            : TutorialOverlayScope(controller: tour, child: map),
        size: size,
        brightness: Brightness.light,
        locale: locale,
        textScale: textScale,
        still: still,
        routes: routes,
        profileProvider: profileProvider,
        pendingActionProvider: pendingActionProvider,
        walkingProvider: walkingProvider,
        walletProvider: walletProvider,
        viewPadding: viewPadding));
    await tester.pump(const Duration(milliseconds: 500));
    return tester.state(find.byType(phone ? MapScreen : DesktopMapScreen));
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 6));
  }

  const city = LatLng(46.0569, 14.5058);
  const walkingDestination = LatLng(46.0574, 14.5070);
  const walkingIntent = WalkingNavigationIntent(
    destinationId: 'retry-destination',
    destinationLabel: 'Retry destination',
    destination: walkingDestination,
  );

  Widget host(Widget child) => _wrapWithProviders(
      child: Scaffold(body: Center(child: child)),
      size: const Size(390, 844),
      brightness: Brightness.light,
      locale: 'en');

  ArtMarker marker(String id,
          {String? artworkId,
          double lat = 46.0569,
          ArtMarkerType type = ArtMarkerType.artwork,
          String? name,
          DateTime? createdAt}) =>
      ArtMarker(
        id: id,
        name: name ?? 'Marker $id',
        description: 'A painted wall.',
        position: LatLng(lat, 14.5058),
        type: type,
        artworkId: artworkId,
        createdAt: createdAt ?? DateTime(2024),
        createdBy: 'tester',
      );

  Artwork work(String id,
          {double lat = 46.0569,
          String? markerId,
          bool discovered = false,
          int? views,
          DateTime? createdAt}) =>
      Artwork(
        id: id,
        title: 'Work $id',
        artist: 'Ana',
        description: '',
        position: LatLng(lat, 14.5058),
        rewards: 0,
        createdAt: createdAt ?? DateTime(2024),
        arMarkerId: markerId ?? 'marker-$id',
        status:
            discovered ? ArtworkStatus.discovered : ArtworkStatus.undiscovered,
        viewsCount: views,
      );

  String peekCount(WidgetTester tester) =>
      tester.widget<MapNearbyPeek>(find.byType(MapNearbyPeek)).count.toString();

  Future<dynamic> withRecords(WidgetTester tester,
      {required bool phone,
      bool still = true,
      required List<Artwork> works,
      required List<ArtMarker> markers}) async {
    final state =
        await mount(tester, phone: phone, still: still, initialZoom: 13);
    final provider = (state.context as BuildContext).read<ArtworkProvider>();
    for (final w in works) {
      provider.addOrUpdateArtwork(w);
    }
    state.debugSetLoadedMarkersForTest(markers);
    if (!phone) state.debugOpenNearbyPanelForTest();
    await tester.pump(const Duration(milliseconds: 500));
    return state;
  }

  for (final size in const [Size(390, 844), Size(360, 640), Size(320, 568)]) {
    testWidgets(
        'phone: an open card puts Nearby away, the map keeps its credits '
        '(${size.width.toInt()}x${size.height.toInt()})', (tester) async {
      final only = marker('marker-a', artworkId: 'a');
      final state = await mount(tester,
          phone: true, phoneSize: size, still: false, initialZoom: 13);
      (state.context as BuildContext)
          .read<ArtworkProvider>()
          .addOrUpdateArtwork(work('a'));
      state.debugSetLoadedMarkersForTest([only]);
      await tester.pump(const Duration(milliseconds: 500));
      final credits = find.text('Map credits').hitTestable();
      expect(credits, findsOneWidget);
      final row = tester.getRect(find.byType(MapNearbyPeek));
      final island = size.height -
          KubusIslandMetrics.top(tester.element(find.byType(MapNearbyPeek)));

      state.debugSelectMarkerForTest(only);
      await tester.pump(const Duration(milliseconds: 800));
      final anchor = tester
          .widget<KubusMarkerOverlayCardWrapper>(
              find.byType(KubusMarkerOverlayCardWrapper))
          .anchorListenable as ValueNotifier<Offset?>;
      // A work low on the map: its card stands as low as a card may.
      anchor.value = Offset(size.width / 2, size.height);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      final card = tester.getRect(find.byType(KubusMarkerOverlayCard));
      expect(card.bottom, closeTo(row.bottom, 1));
      expect(find.byType(MapNearbyPeek).hitTestable(), findsNothing);
      expect(credits, findsOneWidget);
      final words = tester.getRect(credits);
      expect(words.top, greaterThan(card.bottom));
      expect(words.bottom, lessThan(island));
      await tester.tap(credits);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('OpenStreetMap'), findsOneWidget);
      await done(tester);
    });
  }

  testWidgets('desktop: under a clock row the controls start below it',
      (tester) async {
    Future<List<double>> tops(EdgeInsets padding) async {
      final state =
          await mount(tester, phone: false, viewPadding: padding) as dynamic;
      expect(state, isNotNull);
      final found = [
        tester.getTopLeft(find.byType(KubusMapControls)).dy,
        tester
            .getTopLeft(find
                .descendant(
                    of: find.byType(MapDesktopHeader),
                    matching: find.byType(MapOverlayBlocker))
                .first)
            .dy,
      ];
      await done(tester);
      return found;
    }

    expect(await tops(EdgeInsets.zero), [40, 40]);
    expect(await tops(const EdgeInsets.only(top: 24)), [64, 64]);
  });

  testWidgets('desktop: the drawing flies into the panel of a loaded work',
      (tester) async {
    await tester.runAsync(() => MarkerModelSheet.load(false));
    final only = marker('marker-a', artworkId: 'a');
    final state = await withRecords(tester,
        phone: false, still: false, works: [work('a')], markers: [only]);
    state.debugSelectMarkerForTest(only);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));
    final anchor = tester
        .widget<KubusMarkerOverlayCardWrapper>(
            find.byType(KubusMarkerOverlayCardWrapper))
        .anchorListenable as ValueNotifier<Offset?>;
    anchor.value = const Offset(700, 500);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('View details').last);
    var seen = false;
    for (var i = 0; i < 20 && !seen; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      seen = tester.any(find.byKey(KubusArrival.overlayKey));
    }
    expect(seen, isTrue, reason: 'the panel was opened by the flight itself');
    final drawing = find.descendant(
        of: find.byKey(KubusArrival.overlayKey),
        matching: find.byType(CustomPaint));
    var last = Offset.zero;
    for (var i = 0; i < 80 && tester.any(drawing); i++) {
      last = tester.getCenter(drawing.first);
      await tester.pump(const Duration(milliseconds: 8));
    }
    final picture = tester.getCenter(find.byType(DetailHeader));
    expect((last - picture).distance, lessThan(8),
        reason: 'it lands on the picture of the panel, not on the map');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
    await done(tester);
  });

  testWidgets("N435: the wide map's panel names an artwork's visit, no show",
      (tester) async {
    final only = marker('marker-a', artworkId: 'a');
    final state = await withRecords(tester,
        phone: false,
        works: [work('a').copyWith(poapEnabled: true)],
        markers: [only]);
    state.debugSelectMarkerForTest(only);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.tap(find.text('View details').last);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final l10n = lookupAppLocalizations(const Locale('en'));
    final card = find.byType(PoapDetailCard);
    expect(card, findsOneWidget);
    expect(
        find.descendant(
            of: card,
            matching: find.textContaining(
                l10n.exhibitionDetailPoapEligibilityVisitRequired)),
        findsOneWidget);
    expect(find.text(l10n.exhibitionDetailPoapAttendanceHint), findsNothing,
        reason: 'N435: an artwork has no exhibition place to visit');
    await done(tester);
  });

  testWidgets('the desktop card never counts a record the map has dropped',
      (tester) async {
    final first = marker('marker-a', artworkId: 'a');
    final gone = marker('marker-b', artworkId: 'b', lat: 46.0571);
    final state = await withRecords(tester,
        phone: false,
        works: <Artwork>[work('a'), work('b')],
        markers: <ArtMarker>[first]);

    state.debugSelectMarkerStackForTest(<ArtMarker>[first, gone]);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));

    final card = tester.widget<KubusMarkerOverlayCard>(
      find.byType(KubusMarkerOverlayCard),
    );
    expect(card.displayTitle, 'Work a');
    expect(card.stackCount, 1);
    await done(tester);
  });

  void installMapReadFixture({Completer<void>? holdRecords}) {
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      // The claimed place, and the lists the add form offers.
      if (holdRecords != null &&
          (path.startsWith('/api/art-markers/map-entry-claim-') ||
              path.startsWith('/api/exhibitions') ||
              path.startsWith('/api/institutions'))) {
        await holdRecords.future;
      }
      if (path.startsWith('/api/art-markers/map-entry-claim-')) {
        final markerId = path.substring('/api/art-markers/'.length);
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'id': markerId,
              'name': 'Claimable wall',
              'description': 'A public wall.',
              'latitude': 46.0569,
              'longitude': 14.5058,
              'type': 'geolocation',
              'markerType': 'street_art',
              'isPublic': true,
              'isActive': true,
              'createdAt': '2026-12-24T00:00:00.000Z',
              'createdBy': 'artist-account',
            },
          }),
          200,
          headers: const <String, String>{
            'content-type': 'application/json',
          },
        );
      }
      return http.Response(
        '{"success":true,"data":[]}',
        200,
        headers: const <String, String>{
          'content-type': 'application/json',
        },
      );
    }));
  }

  Future<(ProfileProvider, PendingActionProvider, _MapSignerWallet)>
      signedInMapFixture(String accountId) async {
    AccountSessionFixture.start(
      accountId: accountId,
      wallet: 'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar',
    );
    final profile = _signedInMapProfile(accountId);
    final pending = PendingActionProvider(executor: _EntryRestoredMapExecutor())
      ..bindIdentityOwner(profile);
    final wallet = _MapSignerWallet(
      'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar',
    );
    return (profile, pending, wallet);
  }

  testWidgets('a request for the desktop map asks before a place is dropped',
      (tester) async {
    installMapReadFixture();
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    addTearDown(AccountSessionFixture.end);
    final (profile, pending, wallet) =
        await signedInMapFixture('map-request-form');
    addTearDown(pending.dispose);
    addTearDown(wallet.dispose);
    await _completedAddMarkerEntry(profile, pendingActions: pending);
    await mount(
      tester,
      phone: false,
      profileProvider: profile,
      pendingActionProvider: pending,
      walletProvider: wallet,
      viewPadding: const EdgeInsets.only(top: 24),
    );
    final form = find.byType(KubusCreateMarkerPanel);
    await _pumpUntilMapForm(tester, form);
    // The form stands under the clock row of an installed app (N214).
    expect(tester.getTopLeft(form).dy, 24);
    final words =
        find.descendant(of: form, matching: find.byType(TextFormField)).first;
    await tester.enterText(words, 'My own words');
    await tester.pump(const Duration(milliseconds: 100));
    final l10n = AppLocalizations.of(tester.element(form))!;
    void request() =>
        (tester.state(find.byType(DesktopMapScreen)) as MapShellReceiver)
            .receiveMapRequest(const MapShellRequest(
                MapTargetIntent(preferredPosition: LatLng(46.06, 14.51))));

    request();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);
    await tester.tap(find.text(l10n.creatorKeepEditing));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(form, findsOneWidget);
    expect(find.text('My own words'), findsWidgets);

    request();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(l10n.creatorLeave));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(form, findsNothing);
    expect(find.text(l10n.creatorLeaveTitle), findsNothing);
    expect(tester.takeException(), isNull);
    await _closeMapWithForm(tester);
  });

  for (final phone in <bool>[true, false]) {
    final mapName = phone ? 'phone' : 'desktop';

    testWidgets(
        'fresh $mapName mount takes the marker entry once across a second mount',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-fresh-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      await _completedAddMarkerEntry(profile, pendingActions: pending);

      await mount(
        tester,
        phone: phone,
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      );
      final form = find.byType(
        phone ? MapMarkerDialog : KubusCreateMarkerPanel,
      );
      await _pumpUntilMapForm(tester, form);
      expect(form, findsOneWidget);
      expect(wallet.ensureCalls, 1);
      expect(pending.pending, isNull);

      if (phone) {
        Navigator.of(tester.element(form)).pop();
      } else {
        tester.widget<KubusCreateMarkerPanel>(form).onCancel();
      }
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpWidget(_wrapWithProviders(
        child: phone ? const MapScreen() : const DesktopMapScreen(),
        size: phone ? const Size(390, 844) : const Size(1440, 900),
        brightness: Brightness.light,
        locale: 'en',
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      ));
      await _pumpUntilMapForm(tester, form);
      expect(form, findsNothing);
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });

    testWidgets('$mapName map takes a stored entry after returning from a page',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-return-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      await mount(
        tester,
        phone: phone,
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      );
      final map = find.byType(phone ? MapScreen : DesktopMapScreen);
      Navigator.of(tester.element(map)).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Covering page')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await _completedAddMarkerEntry(profile, pendingActions: pending);
      final form = find.byType(
        phone ? MapMarkerDialog : KubusCreateMarkerPanel,
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(form, findsNothing);
      Navigator.of(tester.element(find.text('Covering page'))).pop();
      await tester.pump(const Duration(milliseconds: 250));

      await _pumpUntilMapForm(tester, form);
      expect(form, findsOneWidget);
      expect(wallet.ensureCalls, 1);
      expect(pending.pending, isNull);
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });

    testWidgets(
        '$mapName map sends a walletless account to wallet setup with the request kept',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-no-wallet-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      final empty = WalletProvider(deferInit: true);
      addTearDown(empty.dispose);
      await _completedAddMarkerEntry(profile, pendingActions: pending);
      Object? onboardingArguments;

      await mount(
        tester,
        phone: phone,
        routes: <String, WidgetBuilder>{
          '/onboarding': (context) {
            onboardingArguments = ModalRoute.of(context)?.settings.arguments;
            return const Scaffold(body: Text('Place wallet setup'));
          },
        },
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: empty,
      );
      final form = find.byType(
        phone ? MapMarkerDialog : KubusCreateMarkerPanel,
      );
      final walletStep = find.text('Place wallet setup');
      await _pumpUntilMapForm(tester, walletStep);
      expect(walletStep, findsOneWidget);
      expect(form, findsNothing);
      expect(
        (onboardingArguments as Map?)?['initialStepId'],
        'walletConnect',
      );
      expect(
        (onboardingArguments as Map?)?['requirements'],
        'account,profile,wallet',
      );
      expect(pending.pending?.actionType, PendingActionType.addMarker);

      Navigator.of(tester.element(walletStep)).pop();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(walletStep, findsNothing);
      expect(form, findsNothing);
      expect(pending.pending?.actionType, PendingActionType.addMarker);
      expect(tester.takeException(), isNull);
      await done(tester);
    });

    testWidgets('$mapName map opens the restored street-art claim form once',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-claim-fresh-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      final markerId = 'map-entry-claim-fresh-$mapName';
      await _completedClaimMarkerEntry(
        profile,
        markerId: markerId,
        pendingActions: pending,
      );

      await mount(
        tester,
        phone: phone,
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      );
      final form = find.byType(StreetArtClaimsDialog);
      await _pumpUntilMapForm(tester, form);
      expect(form, findsOneWidget);
      expect(wallet.ensureCalls, 1);
      expect(pending.pending, isNull);
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });

    testWidgets('$mapName map retries a refused add at the saved position',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-add-signature-retry-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      wallet.acceptSignatures = false;
      await _completedAddMarkerEntry(profile, pendingActions: pending);

      await mount(
        tester,
        phone: phone,
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      );
      final form = find.byType(
        phone ? MapMarkerDialog : KubusCreateMarkerPanel,
      );
      final map = find.byType(phone ? MapScreen : DesktopMapScreen);
      final l10n = AppLocalizations.of(tester.element(map))!;
      final retry = find.text(l10n.commonRetry);
      for (var attempt = 0;
          attempt < 8 && retry.evaluate().isEmpty;
          attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text(l10n.mapMarkerSignNotConfirmed), findsOneWidget);
      expect(retry, findsOneWidget);
      expect(form, findsNothing);
      expect(pending.pending?.actionType, PendingActionType.addMarker);
      expect(wallet.ensureCalls, 1);

      wallet.acceptSignatures = true;
      await tester.tap(retry);
      await _pumpUntilMapForm(tester, form);

      expect(form, findsOneWidget);
      expect(wallet.ensureCalls, 2);
      expect(pending.pending, isNull);
      final position = phone
          ? tester.widget<MapMarkerDialog>(form).initialPosition
          : tester.widget<KubusCreateMarkerPanel>(form).initialPosition;
      expect(position.latitude, closeTo(46.0569, 0.000001));
      expect(position.longitude, closeTo(14.5058, 0.000001));
      await tester.pump(const Duration(milliseconds: 400));
      expect(form, findsOneWidget, reason: 'one accepted retry opens one form');
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });

    testWidgets('$mapName map retries a refused claim for the same place',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-claim-signature-retry-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      wallet.acceptSignatures = false;
      const markerId = 'map-entry-claim-signature-retry';
      await _completedClaimMarkerEntry(
        profile,
        markerId: markerId,
        pendingActions: pending,
      );

      await mount(
        tester,
        phone: phone,
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      );
      final form = find.byType(StreetArtClaimsDialog);
      final map = find.byType(phone ? MapScreen : DesktopMapScreen);
      final l10n = AppLocalizations.of(tester.element(map))!;
      final retry = find.text(l10n.commonRetry);
      for (var attempt = 0;
          attempt < 8 && retry.evaluate().isEmpty;
          attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text(l10n.mapMarkerSignNotConfirmed), findsOneWidget);
      expect(retry, findsOneWidget);
      expect(form, findsNothing);
      expect(pending.pending?.actionType, PendingActionType.claimMarker);
      expect(wallet.ensureCalls, 1);

      wallet.acceptSignatures = true;
      await tester.tap(retry);
      await _pumpUntilMapForm(tester, form);

      expect(form, findsOneWidget);
      expect(tester.widget<StreetArtClaimsDialog>(form).marker.id, markerId);
      expect(wallet.ensureCalls, 2);
      expect(pending.pending, isNull);
      await tester.pump(const Duration(milliseconds: 400));
      expect(form, findsOneWidget, reason: 'one accepted retry opens one form');
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });

    testWidgets('$mapName map forgets a refused entry when the map is left',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-add-signature-leave-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      wallet.acceptSignatures = false;
      await _completedAddMarkerEntry(profile, pendingActions: pending);

      await mount(
        tester,
        phone: phone,
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      );
      final map = find.byType(phone ? MapScreen : DesktopMapScreen);
      final l10n = AppLocalizations.of(tester.element(map))!;
      final retry = find.text(l10n.commonRetry);
      for (var attempt = 0;
          attempt < 8 && retry.evaluate().isEmpty;
          attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(pending.pending?.actionType, PendingActionType.addMarker);
      expect(retry, findsOneWidget);

      Navigator.of(tester.element(map)).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Away from map')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(pending.pending, isNull);
      expect(await const PendingActionService().read(), isNull);
      Navigator.of(tester.element(find.text('Away from map'))).pop();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.byType(phone ? MapMarkerDialog : KubusCreateMarkerPanel),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });

    testWidgets('$mapName map opens a street-art claim after returning',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (profile, pending, wallet) =
          await signedInMapFixture('map-claim-return-$mapName');
      addTearDown(pending.dispose);
      addTearDown(wallet.dispose);
      await mount(
        tester,
        phone: phone,
        profileProvider: profile,
        pendingActionProvider: pending,
        walletProvider: wallet,
      );
      final map = find.byType(phone ? MapScreen : DesktopMapScreen);
      Navigator.of(tester.element(map)).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Claim map cover')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await _completedClaimMarkerEntry(
        profile,
        markerId: 'map-entry-claim-return-$mapName',
        pendingActions: pending,
      );
      final form = find.byType(StreetArtClaimsDialog);
      await tester.pump(const Duration(milliseconds: 250));
      expect(form, findsNothing);
      Navigator.of(tester.element(find.text('Claim map cover'))).pop();
      await _pumpUntilMapForm(tester, form);
      expect(form, findsOneWidget);
      expect(wallet.ensureCalls, 1);
      expect(pending.pending, isNull);
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });

    for (final claim in <bool>[false, true]) {
      testWidgets(
          '$mapName map asks no signature over another page '
          '(${claim ? 'claim' : 'add'})', (tester) async {
        final records = Completer<void>();
        installMapReadFixture(holdRecords: records);
        addTearDown(() =>
            BackendApiService().setHttpClient(createPlatformHttpClient()));
        addTearDown(AccountSessionFixture.end);
        final (profile, pending, wallet) =
            await signedInMapFixture('map-covered-$claim-$mapName');
        addTearDown(pending.dispose);
        addTearDown(wallet.dispose);
        if (claim) {
          await _completedClaimMarkerEntry(
            profile,
            markerId: 'map-entry-claim-covered-$mapName',
            pendingActions: pending,
          );
        } else {
          await _completedAddMarkerEntry(profile, pendingActions: pending);
        }
        await mount(
          tester,
          phone: phone,
          profileProvider: profile,
          pendingActionProvider: pending,
          walletProvider: wallet,
        );
        final map = find.byType(phone ? MapScreen : DesktopMapScreen);
        final form = claim
            ? find.byType(StreetArtClaimsDialog)
            : find.byType(phone ? MapMarkerDialog : KubusCreateMarkerPanel);
        await tester.pump(const Duration(milliseconds: 250));
        expect(wallet.ensureCalls, 0, reason: 'the records are still read');

        Navigator.of(tester.element(map)).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Page over the map')),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        records.complete();
        await _pumpUntilMapForm(tester, form);
        expect(form, findsNothing);
        expect(wallet.ensureCalls, 0,
            reason: 'the wallet never asks over another page');
        expect(pending.pending, isNotNull, reason: 'the entry waits');

        Navigator.of(tester.element(find.text('Page over the map'))).pop();
        await _pumpUntilMapForm(tester, form);
        expect(form, findsOneWidget);
        expect(wallet.ensureCalls, 1);
        expect(pending.pending, isNull);
        expect(tester.takeException(), isNull);
        await _closeMapWithForm(tester);
      });
    }

    testWidgets('$mapName map keeps another account\'s marker entry closed',
        (tester) async {
      installMapReadFixture();
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      addTearDown(AccountSessionFixture.end);
      final (ownerProfile, pending, ownerWallet) =
          await signedInMapFixture('map-entry-owner-$mapName');
      await _completedAddMarkerEntry(ownerProfile, pendingActions: pending);
      final otherId = 'map-entry-other-$mapName';
      AccountSessionFixture.start(
        accountId: otherId,
        wallet: 'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar',
      );
      final otherProfile = _signedInMapProfile(otherId);
      final otherWallet = WalletProvider(deferInit: true)
        ..setCurrentWalletAddressForTesting(
          'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar',
        );
      pending.bindIdentityOwner(otherProfile);
      addTearDown(pending.dispose);
      addTearDown(ownerWallet.dispose);
      addTearDown(otherWallet.dispose);

      await mount(
        tester,
        phone: phone,
        profileProvider: otherProfile,
        pendingActionProvider: pending,
        walletProvider: otherWallet,
      );
      final form = find.byType(
        phone ? MapMarkerDialog : KubusCreateMarkerPanel,
      );
      await _pumpUntilMapForm(tester, form);
      expect(form, findsNothing);
      expect(await const PendingActionService().read(), isNull,
          reason: 'an account change forgets this map entry');
      expect(tester.takeException(), isNull);
      await _closeMapWithForm(tester);
    });
  }

  for (final phone in [true, false]) {
    final name = phone ? 'phone' : 'desktop';

    testWidgets('a crowd stack pager opens, pages and closes ($name)',
        (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final first = marker('marker-a', artworkId: 'a');
        final second = marker('marker-b', artworkId: 'b', lat: 46.0571);
        final state = await withRecords(tester,
            phone: phone,
            works: <Artwork>[work('a'), work('b')],
            markers: <ArtMarker>[first, second]);

        state.debugSelectCrowdPagerForTest(<ArtMarker>[first, second]);
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 800));

        final card = find.byType(KubusMarkerOverlayCard);
        expect(card, findsOneWidget);
        expect(
            tester.widget<KubusMarkerOverlayCard>(card).displayTitle, 'Work a');
        expect(tester.widget<KubusMarkerOverlayCard>(card).stackCount, 2);
        expect(find.bySemanticsLabel(RegExp(r'1.*2')), findsWidgets,
            reason: 'the spoken pager label includes the stack count');
        await tester.tap(
            find.descendant(of: card, matching: find.byTooltip('Next page')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(
            tester.widget<KubusMarkerOverlayCard>(card).displayTitle, 'Work b');
        expect(find.bySemanticsLabel(RegExp(r'2.*2')), findsWidgets);

        await tester.tap(find.descendant(
            of: card, matching: find.byTooltip('Previous page')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(
            tester.widget<KubusMarkerOverlayCard>(card).displayTitle, 'Work a');

        await tester
            .tap(find.descendant(of: card, matching: find.byTooltip('Close')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(card, findsNothing,
            reason: 'closing the card leaves the map stack available again');
        await done(tester);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('a viewport refresh keeps an offscreen pager member ($name)',
        (tester) async {
      final first = marker('marker-a', artworkId: 'a');
      final second = marker('marker-b', artworkId: 'b', lat: 46.0571);
      final state = await withRecords(tester,
          phone: phone,
          works: <Artwork>[work('a'), work('b')],
          markers: <ArtMarker>[first, second]);

      state.debugSelectCrowdPagerForTest(<ArtMarker>[first, second]);
      state.debugSetLoadedMarkersForTest(<ArtMarker>[first]);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        tester
            .widget<KubusMarkerOverlayCard>(
              find.byType(KubusMarkerOverlayCard),
            )
            .stackCount,
        2,
      );
      await done(tester);
    });

    testWidgets('a filtered crowd member leaves the pager ($name)',
        (tester) async {
      final first = marker('marker-a', artworkId: 'a');
      final second = marker('marker-b', artworkId: 'b', lat: 46.0571);
      final state = await withRecords(tester,
          phone: phone,
          works: <Artwork>[work('a', discovered: true), work('b')],
          markers: <ArtMarker>[first, second]);

      state.debugSelectCrowdPagerForTest(<ArtMarker>[first, second]);
      state.debugSetFilterStateForTest(
        KubusMapFilterState.defaults()
            .withDiscoveryStatus(KubusMapDiscoveryStatus.undiscovered),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      final card = tester.widget<KubusMarkerOverlayCard>(
        find.byType(KubusMarkerOverlayCard),
      );
      expect(card.displayTitle, 'Work b');
      expect(card.stackCount, 1);
      await done(tester);
    });

    testWidgets('a deleted crowd member leaves the pager ($name)',
        (tester) async {
      final first = marker('marker-a', artworkId: 'a');
      final second = marker('marker-b', artworkId: 'b', lat: 46.0571);
      final state = await withRecords(tester,
          phone: phone,
          works: <Artwork>[work('a'), work('b')],
          markers: <ArtMarker>[first, second]);

      state.debugSelectCrowdPagerForTest(<ArtMarker>[first, second]);
      state.debugDeleteMarkerForTest(second.id);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      final card = tester.widget<KubusMarkerOverlayCard>(
        find.byType(KubusMarkerOverlayCard),
      );
      expect(card.displayTitle, 'Work a');
      expect(card.stackCount, 1);
      await done(tester);
    });

    testWidgets('an account change closes the crowd pager ($name)',
        (tester) async {
      final previousAccount = AccountIdentity.accountKey;
      addTearDown(() => AccountIdentity.setAccountKey(previousAccount));
      final first = marker('marker-a', artworkId: 'a');
      final second = marker('marker-b', artworkId: 'b', lat: 46.0571);
      final state = await withRecords(tester,
          phone: phone,
          works: <Artwork>[work('a'), work('b')],
          markers: <ArtMarker>[first, second]);

      state.debugSelectCrowdPagerForTest(<ArtMarker>[first, second]);
      AccountIdentity.setAccountKey(
        previousAccount == 'pager-owner-test'
            ? 'pager-owner-test-next'
            : 'pager-owner-test',
      );
      AccountIdentity.notifyListenersChanged();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(KubusMarkerOverlayCard), findsNothing);
      await done(tester);
    });

    testWidgets('2: "Not yet found" lists no discovered work ($name)',
        (tester) async {
      final state = await withRecords(tester,
          phone: phone,
          works: [work('a', discovered: true)],
          markers: [marker('marker-a', artworkId: 'a', name: 'Found wall')]);
      state.debugSetFilterStateForTest(KubusMapFilterState.defaults()
          .withDiscoveryStatus(KubusMapDiscoveryStatus.undiscovered));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(find.text('Found wall'), findsNothing);
      if (phone) {
        expect(peekCount(tester), '0');
      } else {
        expect(find.text('Nothing on this part of the map.'), findsOneWidget);
      }
      await done(tester);
    });

    testWidgets('4: an empty read lists none of the loaded works ($name)',
        (tester) async {
      final state = await withRecords(tester,
          phone: phone, works: [work('a')], markers: <ArtMarker>[]);
      expect(find.text('Work a'), findsNothing);
      if (phone) {
        expect(peekCount(tester), '0');
      } else {
        expect(find.text('Nothing on this part of the map.'), findsOneWidget);
      }
      state.debugSetMarkerReadForTest(loading: true);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Work a'), findsNothing);
      if (!phone) expect(find.text('Looking around…'), findsOneWidget);
      state.debugSetMarkerReadForTest(failed: true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Work a'), findsNothing);
      expect(find.text(phone ? 'Retry' : 'The places did not load.'),
          findsOneWidget);
      await done(tester);
    });

    testWidgets('3: the world view lists nothing, then only the city ($name)',
        (tester) async {
      BackendApiService()
          .setHttpClient(MockClient((request) async => http.Response(
              '{"success":true,"zoom":4,"level":8,"data":[{"id":"n1",'
              '"lat":48.2,"lng":16.3,"count":400,"dominantType":"artwork"}]}',
              200,
              headers: const {'content-type': 'application/json'})));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final state = await withRecords(tester,
          phone: phone,
          works: [work('a'), work('b')],
          markers: [marker('marker-a', artworkId: 'a')]);
      const bounds = GeoBounds(south: 33, west: -38, north: 68, east: 66);
      await state.debugLoadOverviewForTest(bounds: bounds, zoom: 4.0);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Work a'), findsNothing);
      expect(find.textContaining('on the map'), findsNothing);
      if (phone) expect(peekCount(tester), '0');
      if (!phone) {
        expect(find.text('Zoom in to see what is near.'), findsOneWidget);
      }

      // Back to a city: the overview is gone, the city's read is not in yet.
      await state.debugLoadOverviewForTest(bounds: bounds, zoom: 12.0);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Work a'), findsNothing);
      if (phone) expect(peekCount(tester), '0');

      state.debugSetLoadedMarkersForTest(
          <ArtMarker>[marker('marker-b', artworkId: 'b')]);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Work a'), findsNothing);
      if (phone) {
        expect(peekCount(tester), '1');
      } else {
        expect(find.text('Work b'), findsOneWidget);
      }
      await done(tester);
    });

    testWidgets('R63.3: with nothing else near the card has no link ($name)',
        (tester) async {
      final only = marker('marker-a', artworkId: 'a');
      final state = await withRecords(tester,
          phone: phone, works: [work('a')], markers: [only]);
      state.debugSelectMarkerForTest(only);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('View details'), findsWidgets);
      expect(find.textContaining('nearby'), findsNothing);
      await done(tester);
    });

    testWidgets('R63.3: the card counts the others, not itself ($name)',
        (tester) async {
      final only = marker('marker-a', artworkId: 'a');
      final state = await withRecords(tester,
          phone: phone,
          works: [work('a'), work('b')],
          markers: [only, marker('marker-b', artworkId: 'b', lat: 46.06)]);
      state.debugSelectMarkerForTest(only);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('1 more nearby'), findsOneWidget);
      await done(tester);
    });

    testWidgets('1: the screen hands the buttons the map\'s own limits ($name)',
        (tester) async {
      KubusMapCapabilities.debugOverride(KubusMapCapabilities.globe);
      addTearDown(() => KubusMapCapabilities.debugOverride(null));
      await mount(tester, phone: phone);
      await tester.pump(const Duration(milliseconds: 100));
      final controller = tester
          .widget<KubusMapPrimaryControls>(find.byType(KubusMapPrimaryControls))
          .controller as dynamic;
      final size = tester.getSize(find.byType(ArtMapView));
      expect(controller.zoomLimits.value.min,
          closeTo(MapSpatialFraming.globeMinZoomFor(size), 0.026));
      expect(controller.zoomLimits.value.max, 24.0);
      await done(tester);
    });

    testWidgets('1: a flat map keeps its own minimum zoom ($name)',
        (tester) async {
      await mount(tester, phone: phone);
      await tester.pump(const Duration(milliseconds: 100));
      final controller = tester
          .widget<KubusMapPrimaryControls>(find.byType(KubusMapPrimaryControls))
          .controller as dynamic;
      expect(controller.zoomLimits.value.min, MapSpatialFraming.flatMinZoom);
      await done(tester);
    });
  }

  void world() {
    BackendApiService().setHttpClient(MockClient((request) async => http.Response(
        request.url.path.contains('overview')
            ? '{"success":true,"zoom":4,"level":8,"data":[{"id":"n1",'
                '"lat":48.2,"lng":16.3,"count":400,"dominantType":"artwork"}]}'
            : '{"success":true,"data":[]}',
        200,
        headers: const {'content-type': 'application/json'})));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
  }

  const wide = GeoBounds(south: 33, west: -38, north: 68, east: 66);

  AppLocalizations words(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find
          .byWidgetPredicate((w) => w is MapScreen || w is DesktopMapScreen)))!;

  Future<KubusMapFilterContent> openFilters(WidgetTester tester) async {
    // With a filter on, the button names how many are.
    final labels = [
      words(tester).mapShowFiltersTooltip,
      words(tester).mapFilterActiveCountLabel(1),
    ];
    await tester.tap(find
        .byWidgetPredicate((w) =>
            w is KubusPressable && labels.contains(w.label) ||
            w is MapSquare && labels.contains(w.label))
        .first);
    await tester.pump(const Duration(milliseconds: 500));
    return tester
        .widget<KubusMapFilterContent>(find.byType(KubusMapFilterContent));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  for (final phone in <bool>[true, false]) {
    for (final holdDirections in <bool>[false, true]) {
      testWidgets(
          '${phone ? 'phone' : 'wide'} Retry starts one route after the fix '
          '(${holdDirections ? 'held' : 'fast'} answer)', (tester) async {
        const origin = LatLng(46.0569, 14.5057);
        final directions = _CountingWalkingDirectionsApi(
          hold: holdDirections,
        );
        final navigation = WalkingNavigationProvider(
          directionsApi: directions,
        );
        addTearDown(navigation.dispose);
        final location = _Location(const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.timedOut,
        ));
        await mount(
          tester,
          phone: phone,
          location: location,
          walking: walkingIntent,
          walkingProvider: navigation,
          initialZoom: 13,
        );
        await settle(tester);
        expect(navigation.failureKind,
            WalkingNavigationFailureKind.locationTimedOut);

        location.result = WalkingLocationAccessResult(
          WalkingLocationAccessStatus.available,
          fix: WalkingLocationFix(
            position: origin,
            accuracyMeters: 8,
            timestamp: DateTime(2026, 12, 23),
          ),
        );
        final l10n = words(tester);
        final retry = find.text(l10n.walkingNavigationRetry).hitTestable();
        expect(retry, findsOneWidget);
        await tester.tap(retry);
        await settle(tester);

        expect(directions.destinations, <LatLng>[walkingDestination]);
        if (holdDirections) {
          expect(navigation.status, WalkingNavigationStatus.calculating);
          directions.heldAnswer!.complete(
            _walkingRoute(origin, walkingDestination),
          );
          await settle(tester);
        }
        expect(navigation.status, WalkingNavigationStatus.active);
        expect(directions.destinations, <LatLng>[walkingDestination]);
        expect(tester.takeException(), isNull);
        await done(tester);
      });
    }
  }

  testWidgets('phone compass changes the sign while the overview owns camera',
      (tester) async {
    final directions = _CountingWalkingDirectionsApi(hold: false);
    final navigation = WalkingNavigationProvider(directionsApi: directions);
    addTearDown(navigation.dispose);
    final location = _Location(WalkingLocationAccessResult(
      WalkingLocationAccessStatus.available,
      fix: WalkingLocationFix(
        position: city,
        accuracyMeters: 8,
        timestamp: DateTime(2026, 12, 23),
      ),
    ));
    final state = await mount(
      tester,
      phone: true,
      location: location,
      walking: walkingIntent,
      walkingProvider: navigation,
      initialZoom: 13,
    );
    final camera = _Camera(13);
    final map = tester.widget<ArtMapView>(find.byType(ArtMapView));
    map.onMapCreated(camera);
    map.onStyleLoaded?.call();
    await settle(tester);
    expect(navigation.status, WalkingNavigationStatus.active);
    camera.requested.clear();
    // The compass is taken at most ten times a second, by the real clock.
    Future<void> compassPause() => tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)));

    state.debugUpdateDirectionForTest(32.0);
    await compassPause();
    state.debugUpdateDirectionForTest(76.0);
    await settle(tester);
    expect(state.debugDirectionForTest, 76);
    expect(camera.requested, isEmpty);

    final l10n = words(tester);
    final start = find.text(l10n.mapRouteStart).hitTestable();
    expect(start, findsOneWidget);
    await tester.tap(start);
    await settle(tester);
    expect(find.text(l10n.mapCenterOnMeTooltip), findsOneWidget);

    camera.requested.clear();
    await compassPause();
    state.debugUpdateDirectionForTest(111.0);
    await settle(tester);
    expect(camera.requested, isNotEmpty);
    await done(tester);
  });

  for (final size in const [
    Size(844, 390),
    Size(667, 375),
    Size(640, 320),
  ]) {
    testWidgets(
        'phone held sideways: every tool stands free of the credits '
        '(${size.width.toInt()}x${size.height.toInt()})', (tester) async {
      await mount(tester, phone: true, phoneSize: size, initialZoom: 13);
      await settle(tester);
      final l10n = words(tester);
      final credits = tester.getRect(find
          .ancestor(
            of: find.text(l10n.mapCredits).hitTestable(),
            matching: find.byType(KubusPressable),
          )
          .first);
      for (final tool in [
        l10n.mapCenterOnMeTooltip,
        l10n.mapResetBearingTooltip,
      ]) {
        final button = find.byTooltip(tool).hitTestable();
        expect(button, findsOneWidget, reason: tool);
        final rect = tester.getRect(button);
        expect(rect.overlaps(credits), isFalse, reason: tool);
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      await done(tester);
    });
  }

  for (final size in const [
    Size(568, 320),
    Size(640, 340),
    Size(667, 375),
    Size(844, 390),
  ]) {
    for (final locale in const ['en', 'sl']) {
      testWidgets(
          'phone held sideways: the filters open on their whole word and the '
          'first choices (${size.width.toInt()}x${size.height.toInt()}, '
          '$locale)', (tester) async {
        await mount(tester,
            phone: true, phoneSize: size, initialZoom: 13, locale: locale);
        await settle(tester);
        await openFilters(tester);
        await settle(tester);
        final l10n = words(tester);
        final content = find.byType(KubusMapFilterContent);
        final panel = tester.getRect(find
            .ancestor(of: content, matching: find.byType(KubusOffsetBlock))
            .first);
        final drawn = find.descendant(
            of: content, matching: find.byType(KubusSquareTitle));
        // The drawn word where the panel shows all of it, the small one on the
        // lowest windows, in both languages alike.
        if (size.height >= 375) {
          expect(drawn, findsOneWidget);
          final box = tester.renderObject<RenderKubusSquareTitle>(find
              .descendant(
                  of: drawn,
                  matching: find.byWidgetPredicate(
                      (w) => w.runtimeType.toString() == '_TitleLayout'))
              .first);
          final foot =
              box.localToGlobal(Offset(0, box.wordTop + box.ramp!.lowest)).dy;
          expect(foot, lessThanOrEqualTo(panel.bottom));
          // Never in the small squares a narrow column would give.
          expect(box.ramp!.square, greaterThanOrEqualTo(7));
        } else {
          expect(drawn, findsNothing);
          final word = find.descendant(
              of: content, matching: find.text(l10n.mapFiltersTitle));
          final rect = tester.getRect(word);
          expect(rect.top, greaterThanOrEqualTo(panel.top));
          expect(rect.bottom, lessThanOrEqualTo(panel.bottom));
          expect(tester.getSemantics(word),
              matchesSemantics(label: l10n.mapFiltersTitle, isHeader: true));
        }
        final choice = tester.getRect(find
            .ancestor(
                of: find.text(l10n.mapFilterAreaChoice),
                matching: find.byType(KubusPressable))
            .first);
        expect(choice.top, greaterThanOrEqualTo(panel.top));
        expect(choice.bottom, lessThanOrEqualTo(panel.bottom));
        await done(tester);
      });
    }
  }

  for (final (locale, letters, insets) in const [
    ('en', 1.5, EdgeInsets.only(top: 13)),
    ('sl', 1.5, EdgeInsets.only(top: 13)),
    ('en', 2.0, EdgeInsets.symmetric(vertical: 24)),
    ('sl', 2.0, EdgeInsets.symmetric(vertical: 24)),
  ]) {
    testWidgets(
        'phone held sideways with larger letters: the filters open on their '
        'whole heading, and Reset and the choices are reached '
        '($locale, $letters)', (tester) async {
      await mount(tester,
          phone: true,
          phoneSize: const Size(568, 320),
          viewPadding: insets,
          textScale: letters,
          initialZoom: 13,
          locale: locale);
      await settle(tester);
      (await openFilters(tester))
          .onChanged(KubusMapFilterState.defaults().withArOnly(true));
      await settle(tester);
      final l10n = words(tester);
      final content = find.byType(KubusMapFilterContent);
      final panel = tester.getRect(find
          .ancestor(of: content, matching: find.byType(KubusOffsetBlock))
          .first);
      expect(
          find.descendant(of: content, matching: find.byType(KubusSquareTitle)),
          findsNothing);
      final word = tester.getRect(find.descendant(
          of: content, matching: find.text(l10n.mapFiltersTitle)));
      expect(word.top, greaterThanOrEqualTo(panel.top));
      expect(word.bottom, lessThanOrEqualTo(panel.bottom));
      for (final text in [
        l10n.commonReset,
        l10n.mapFilterAreaChoice,
        l10n.mapFilterScopeNearMe,
      ]) {
        final target =
            find.descendant(of: content, matching: find.text(text)).first;
        await tester.ensureVisible(target);
        await tester.pump();
        expect(target.hitTestable(), findsOneWidget, reason: text);
      }
      await done(tester);
    });
  }

  for (final size in const [Size(932, 430), Size(915, 332)]) {
    testWidgets(
        'large phone held sideways: every tool stands whole and free of the '
        'credits (${size.width.toInt()}x${size.height.toInt()})',
        (tester) async {
      await mount(tester, phone: false, desktopSize: size, initialZoom: 13);
      await settle(tester);
      final l10n = words(tester);
      final credits = tester.getRect(find.byType(MapDesktopCredit));
      for (final tool in [
        l10n.mapResetBearingTooltip,
        l10n.mapCenterOnMeTooltip,
        l10n.mapCreateMarkerHereTooltip,
        l10n.arNearbyArtworksTitle,
      ]) {
        final button = find.byTooltip(tool).hitTestable();
        expect(button, findsOneWidget, reason: tool);
        final rect = tester.getRect(button);
        expect(rect.overlaps(credits), isFalse, reason: tool);
        expect(rect.bottom, lessThanOrEqualTo(size.height), reason: tool);
      }
      await done(tester);
    });

    for (final locale in const ['en', 'sl']) {
      testWidgets(
          'large phone held sideways: both panels open on their first choices '
          '(${size.width.toInt()}x${size.height.toInt()}, $locale)',
          (tester) async {
        world();
        await mount(tester,
            phone: false, desktopSize: size, initialZoom: 13, locale: locale);
        await settle(tester);
        final l10n = words(tester);
        await tester.tap(find.byTooltip(l10n.arNearbyArtworksTitle));
        await settle(tester);
        await settle(tester);
        final header = find.byType(KubusNearbyArtPanelHeader);
        // The first picture (72 px) stands whole under the panel's tools.
        expect(tester.getRect(header).bottom + 72,
            lessThanOrEqualTo(size.height - 21));
        expect(find.text(l10n.mapNearTitle).hitTestable(), findsOneWidget);
        await tester.tap(find
            .descendant(of: header, matching: find.byTooltip(l10n.commonClose))
            .hitTestable());
        await settle(tester);
        await openFilters(tester);
        await settle(tester);
        expect(find.text(l10n.mapFiltersTitle).hitTestable(), findsOneWidget);
        expect(
            find.text(l10n.mapFilterAreaChoice).hitTestable(), findsOneWidget);
        // The lowest window holds the first question, a real phone two.
        if (size.height == 430) {
          expect(find.text(l10n.mapFilterFoundByYou).hitTestable(),
              findsOneWidget);
        }
        await done(tester);
      });
    }
  }

  for (final locale in const ['en', 'sl']) {
    for (final size in const [
      Size(844, 390),
      Size(740, 310),
      Size(640, 280),
    ]) {
      testWidgets(
          'phone held sideways: the row Nearby is never covered and opens on '
          'its first picture '
          '(${size.width.toInt()}x${size.height.toInt()}, $locale)',
          (tester) async {
        world();
        await mount(tester,
            phone: true, phoneSize: size, initialZoom: 13, locale: locale);
        Provider.of<TaskProvider>(tester.element(find.byType(MapScreen)),
                listen: false)
            .initializeProgress();
        await settle(tester);
        final row = find
            .descendant(
              of: find.byType(MapNearbyPeek),
              matching: find.text(words(tester).mapFilterNearby),
            )
            .hitTestable();
        expect(row, findsOneWidget);
        final strip = find.byType(KubusDiscoveryPathCard);
        expect(strip, size.height == 390 ? findsOneWidget : findsNothing);
        if (size.height == 390) {
          expect(tester.getRect(strip).bottom,
              lessThanOrEqualTo(tester.getRect(row).top));
        }
        await tester.tap(row);
        await settle(tester);
        await settle(tester);
        final header = tester.getRect(find.byType(KubusNearbyArtPanelHeader));
        final sheet =
            tester.getRect(find.byKey(const ValueKey('map.nearby.scroll')));
        // A whole row fits under the word and its tools.
        expect(sheet.bottom - header.bottom, greaterThanOrEqualTo(55));
        expect(find.byType(EditableText).hitTestable(),
            size.height == 390 ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull);
        await done(tester);
      });
    }
  }

  for (final (surface, sheet) in const [
    (MapContextSurface.filters, KubusMapFilterContent),
    (MapContextSurface.searchResults, MapSearchSheet),
  ]) {
    for (final size in const [Size(390, 844), Size(320, 568), Size(844, 390)]) {
      testWidgets(
          'phone: under ${surface.name} the map keeps its credits '
          '(${size.width.toInt()}x${size.height.toInt()})', (tester) async {
        await mount(tester, phone: true, phoneSize: size, initialZoom: 13);
        final credits = find.text('Map credits').hitTestable();
        expect(credits, findsOneWidget);
        final island = size.height -
            KubusIslandMetrics.top(tester.element(find.byType(MapNearbyPeek)));

        if (surface == MapContextSurface.filters) {
          await openFilters(tester);
        } else {
          await tester.enterText(find.byType(EditableText).first, 'Ljubljana');
        }
        await settle(tester);
        expect(find.byType(sheet), findsOneWidget);
        expect(find.byType(MapNearbyPeek), findsNothing);
        expect(credits, findsOneWidget);
        // The filters scroll inside their sheet.
        final frame = surface == MapContextSurface.filters
            ? find.ancestor(
                of: find.byType(sheet), matching: find.byType(KubusOffsetBlock))
            : find.byType(sheet);
        final words = tester.getRect(credits);
        expect(words.top,
            greaterThanOrEqualTo(tester.getRect(frame.first).bottom));
        expect(words.bottom, lessThan(island));
        final creditControl = find
            .ancestor(
              of: credits,
              matching: find.byType(KubusPressable),
            )
            .first;
        // Only the paper under the words takes the press. It is as high as the
        // strip between the sheet and the island.
        final control = tester.getRect(creditControl);
        expect(control.height, closeTo(34, 0.5));
        expect(control.right,
            closeTo(size.width - (size.height < 440 ? 21 + 48 + 13 : 21), 1));
        expect(control.left, greaterThan(words.left - 34));
        final bareMap = Offset(
          tester.getRect(frame.first).left + 8,
          control.center.dy,
        );
        await tester.tapAt(bareMap);
        await settle(tester);
        expect(find.text('OpenStreetMap'), findsNothing);
        await tester.tap(credits);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('OpenStreetMap'), findsOneWidget);
        await done(tester);
      });
    }
  }

  for (final (surface, sheet) in const [
    (MapContextSurface.filters, KubusMapFilterContent),
    (MapContextSurface.searchResults, MapSearchSheet),
  ]) {
    testWidgets(
        'phone: with large text the sign of the credits stands alone under '
        '${surface.name}', (tester) async {
      const size = Size(320, 568);
      await mount(
        tester,
        phone: true,
        phoneSize: size,
        textScale: 2,
        viewPadding: const EdgeInsets.only(bottom: 24),
        initialZoom: 13,
      );
      if (surface == MapContextSurface.filters) {
        await openFilters(tester);
      } else {
        await tester.enterText(find.byType(EditableText).first, 'Ljubljana');
      }
      await settle(tester);
      expect(find.byType(sheet), findsOneWidget);

      final l10n = words(tester);
      final credits = find.bySemanticsLabel(l10n.mapCredits).hitTestable();
      expect(credits, findsOneWidget);
      final control = find
          .ancestor(
            of: credits,
            matching: find.byType(KubusPressable),
          )
          .first;
      final target = tester.getRect(control);
      expect(target.width, greaterThanOrEqualTo(44));
      expect(target.height, closeTo(34, 0.5));
      // The words would be cut in the low strip: the sign stands alone.
      expect(find.text(l10n.mapCredits).hitTestable(), findsNothing);
      expect(find.descendant(of: control, matching: find.byType(KubusIcon)),
          findsOneWidget);
      await tester.tap(control);
      await settle(tester);
      expect(find.text('OpenStreetMap'), findsOneWidget);
      await done(tester);
    });
  }

  /// The whole Near panel: on the phone it is the bar pulled up.
  Future<void> openNear(WidgetTester tester, dynamic state,
      {required bool phone}) async {
    state.debugOpenNearbyPanelForTest();
    await tester.pump(const Duration(milliseconds: 50));
    if (phone) {
      await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
          warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final phone in [true, false]) {
    final name = phone ? 'phone' : 'desktop';
    final denied = WalkingLocationAccessResult(
        WalkingLocationAccessStatus.permissionDenied);

    testWidgets('r3.1: Filters counts nothing before the first read ($name)',
        (tester) async {
      await mount(tester, phone: phone);
      await openFilters(tester);
      expect(find.textContaining('on the map'), findsNothing);
      expect(find.textContaining(RegExp(r'^Show \d+ place')), findsNothing);
      await done(tester);
    });

    testWidgets('r3.1: Filters counts nothing over the world ($name)',
        (tester) async {
      world();
      final state = await withRecords(tester,
          phone: phone,
          works: [work('a')],
          markers: [marker('marker-a', artworkId: 'a')]);
      await openFilters(tester);
      expect(find.text('1 on the map'), findsOneWidget);
      // The panel is open while the camera goes out to the world.
      await state.debugLoadOverviewForTest(bounds: wide, zoom: 4.0);
      await settle(tester);
      expect(find.textContaining('on the map'), findsNothing);
      expect(find.textContaining(RegExp(r'^Show \d+ place')), findsNothing);
      // Back in a city, before its read: the old number is not said either.
      await state.debugLoadOverviewForTest(bounds: wide, zoom: 12.0);
      await settle(tester);
      expect(find.textContaining('on the map'), findsNothing);
      await done(tester);
    });

    testWidgets('r3.2: "Near me" leaves the world view ($name)',
        (tester) async {
      world();
      final location = _Location(WalkingLocationAccessResult(
          WalkingLocationAccessStatus.available,
          fix: WalkingLocationFix(
              position: city,
              accuracyMeters: 8,
              timestamp: DateTime(2026, 12, 23))));
      final state = await mount(tester, phone: phone, location: location);
      await state.debugLoadOverviewForTest(bounds: wide, zoom: 4.0);
      await settle(tester);
      expect(state.debugHasDrawableOverviewForTest, isTrue);
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      await settle(tester);
      expect(state.debugHasDrawableOverviewForTest, isFalse);
      if (!phone) {
        state.debugOpenNearbyPanelForTest();
        await settle(tester);
      }
      expect(find.text(words(tester).mapGlobeOpen), findsNothing);
      await done(tester);
    });

    testWidgets('r3.3: "Near me" without a location says so ($name)',
        (tester) async {
      world();
      final location = _Location(denied);
      final state = await mount(tester, phone: phone, location: location);
      // A record of an earlier read is not near anybody.
      (state.context as BuildContext)
          .read<ArtworkProvider>()
          .addOrUpdateArtwork(work('a'));
      state.debugSetLoadedMarkersForTest(
          <ArtMarker>[marker('marker-a', artworkId: 'a')]);
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      await settle(tester);
      expect(location.prompted, 1);
      expect(find.textContaining('on the map'), findsNothing);
      if (phone) {
        filters.onShow!();
        await settle(tester);
        await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
            warnIfMissed: false);
      } else {
        state.debugOpenNearbyPanelForTest();
      }
      await settle(tester);
      final l10n = words(tester);
      expect(find.text(l10n.mapLocationUnavailableToast), findsOneWidget);
      expect(find.text(l10n.mapNearbyLooking), findsNothing);
      expect(find.text('Work a'), findsNothing);
      await tester.tap(find.text(l10n.walkingNavigationAllowLocation));
      await settle(tester);
      expect(location.prompted, 2);
      // Or look around the map instead.
      await tester.tap(find.text(l10n.mapFilterScopeCurrentViewport).last);
      await settle(tester);
      expect(find.text(l10n.mapLocationUnavailableToast), findsNothing);
      await done(tester);
    });

    testWidgets('r3.4: tilting keeps the zoom ($name)', (tester) async {
      KubusMapCapabilities.debugOverride(KubusMapCapabilities.globe);
      addTearDown(() => KubusMapCapabilities.debugOverride(null));
      await mount(tester, phone: phone);
      final camera = _Camera(1.5);
      final map = tester.widget<ArtMapView>(find.byType(ArtMapView));
      map.onMapCreated(camera);
      map.onStyleLoaded?.call();
      await settle(tester);
      map.onCameraMove!(camera.cameraPosition);
      await settle(tester);
      tester.takeException();
      camera.requested.clear();
      final rail = tester.widget<KubusMapPrimaryControls>(
          find.byType(KubusMapPrimaryControls));
      rail.onToggleIsometricView!();
      await settle(tester);
      expect(camera.requested, isNotEmpty);
      expect(camera.requested, everyElement(1.5));
      tester.takeException();
      await done(tester);
    });
  }

  for (final phone in [true, false]) {
    final name = phone ? 'phone' : 'desktop';

    for (final locale in ['en', 'sl']) {
      testWidgets(
          'r4.1: web, location blocked: how to allow it ($name $locale)',
          (tester) async {
        MapRecenterFeedback.debugIsWeb = true;
        addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
        world();
        final location = _Location(WalkingLocationAccessResult(
            WalkingLocationAccessStatus.permissionDeniedPermanently));
        final state = await mount(tester,
            phone: phone, location: location, locale: locale);
        state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
        final filters = await openFilters(tester);
        filters.onChanged(
            KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
        await settle(tester);
        if (phone) {
          filters.onShow!();
          await settle(tester);
          await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
              warnIfMissed: false);
        } else {
          state.debugOpenNearbyPanelForTest();
        }
        await settle(tester);
        final l10n = words(tester);
        expect(
            find.text(locale == 'en'
                ? 'Location is blocked in this browser. You can allow it in the site settings.'
                : 'Lokacija je v brskalniku blokirana; dovoliš jo v nastavitvah strani.'),
            findsOneWidget);
        expect(find.text(l10n.walkingNavigationOpenAppSettings), findsNothing);
        expect(find.text(l10n.mapFilterScopeCurrentViewport), findsWidgets);
        // In the open sheet, as in r3.5.
        if (phone) {
          final sheet =
              tester.getRect(find.byKey(const ValueKey('map.nearby.scroll')));
          final retry = tester.getRect(find.text(l10n.walkingNavigationRetry));
          expect(retry.bottom, lessThanOrEqualTo(sheet.bottom - 8));
        }
        await tester.ensureVisible(find.text(l10n.walkingNavigationRetry));
        await settle(tester);
        final before = location.prompted;
        await tester.tap(find.text(l10n.walkingNavigationRetry));
        await settle(tester);
        expect(location.prompted, before + 1);
        await done(tester);
      });
    }

    testWidgets('r4.2: "Near me" while the world is still loading ($name)',
        (tester) async {
      final reply = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((request) =>
          request.url.path.contains('overview')
              ? reply.future
              : Future.value(http.Response('{"success":true,"data":[]}', 200,
                  headers: const {'content-type': 'application/json'}))));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      // No fix, so no detailed read follows that would drop the world one.
      final location = _Location(WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionDenied));
      final state = await mount(tester, phone: phone, location: location);
      final Future<void> loading =
          state.debugLoadOverviewForTest(bounds: wide, zoom: 4.0);
      await tester.pump(const Duration(milliseconds: 100));
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      await settle(tester);
      reply.complete(http.Response(
          '{"success":true,"zoom":4,"level":8,"data":[{"id":"n1",'
          '"lat":48.2,"lng":16.3,"count":400,"dominantType":"artwork"}]}',
          200,
          headers: const {'content-type': 'application/json'}));
      await settle(tester);
      await loading;
      await settle(tester);
      expect(state.debugHasDrawableOverviewForTest, isFalse);
      if (!phone) {
        state.debugOpenNearbyPanelForTest();
        await settle(tester);
      }
      expect(find.text(words(tester).mapGlobeOpen), findsNothing);
      await done(tester);
    });

    for (final back in [true, false]) {
      testWidgets(
          'r4.3: one Retry checks an unreachable server '
          '${back ? 'until it is back' : 'and keeps the failure'} ($name)',
          (tester) async {
        final service = PublicFallbackService();
        await service.resetForTesting();
        final checks = <Completer<http.Response>>[];
        service.bindHttpClient(MockClient((request) {
          if (!request.url.path.endsWith('/health/writable')) {
            return Future.value(http.Response('', 404));
          }
          checks.add(Completer<http.Response>());
          return checks.last.future;
        }));
        world();
        final state = await mount(tester, phone: phone);
        // The server goes away while the map is open.
        for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
          service.recordBackendFailure();
        }
        if (phone) {
          await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
              warnIfMissed: false);
        } else {
          state.debugOpenNearbyPanelForTest();
        }
        await settle(tester);
        final l10n = words(tester);
        expect(find.text(l10n.mapNearbyLoadFailed), findsOneWidget);
        await tester.tap(find.text(l10n.commonRetry));
        await settle(tester);
        expect(checks, hasLength(1));
        expect(find.text(l10n.mapNearbyLooking), findsOneWidget);
        expect(find.text(l10n.mapNearbyLoadFailed), findsNothing);
        final answer = back
            ? http.Response('{"writable":true}', 200)
            : http.Response('', 500);
        checks[0].complete(answer);
        await settle(tester);
        if (back) {
          expect(checks, hasLength(2));
          expect(find.text(l10n.mapNearbyLooking), findsOneWidget);
          checks[1].complete(answer);
          await settle(tester);
          expect(service.isIpfsFallbackMode, isFalse);
          expect(find.text(l10n.mapNearbyLoadFailed), findsNothing);
        } else {
          expect(checks, hasLength(1));
          expect(service.isIpfsFallbackMode, isTrue);
          expect(find.text(l10n.mapNearbyLoadFailed), findsOneWidget);
        }
        await service.resetForTesting();
        await done(tester);
      });
    }
  }

  for (final phone in [true, false]) {
    final name = phone ? 'phone' : 'desktop';
    const vienna = LatLng(48.2082, 16.3738);

    /// The radius reads asked of the server, as "lat,lng".
    Future<({dynamic state, _LateLocation location, List<String> near})>
        cityRead(WidgetTester tester) async {
      MapMarkerService().clearCache();
      final near = <String>[];
      world();
      BackendApiService().setHttpClient(MockClient((request) async {
        final query = request.url.queryParameters;
        if (request.url.path == '/api/art-markers' &&
            query.containsKey('radius')) {
          near.add('${query['lat']},${query['lng']}');
        }
        return http.Response(
            request.url.path == '/api/art-markers'
                ? '{"success":true,"data":[{"id":"v1","name":"Vienna wall",'
                    '"markerType":"artwork","latitude":48.2082,'
                    '"longitude":16.3738}]}'
                : '{"success":true,"data":[]}',
            200,
            headers: const {'content-type': 'application/json'});
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final location = _LateLocation();
      final state = await mount(tester, phone: phone, location: location);
      final map = tester.widget<ArtMapView>(find.byType(ArtMapView));
      map.onMapCreated(_Camera(13));
      await settle(tester);
      await state.debugReadViewForTest(
          GeoBounds.fromVisibleCorners(
              const LatLng(48.1, 16.2), const LatLng(48.3, 16.5)),
          vienna);
      await settle(tester);
      tester.takeException();
      expect(state.debugMarkerSourceInputIdsForTest, contains('v1'),
          reason: 'the city view was read');
      expect(near, isEmpty);
      return (state: state, location: location, near: near);
    }

    Future<KubusMapFilterContent> nearMe(WidgetTester tester) async {
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      return filters;
    }

    void centredOnLjubljana(List<String> near) {
      expect(near, hasLength(1));
      final at = near.single.split(',').map(double.parse).toList();
      expect(at[0], closeTo(city.latitude, 0.001));
      expect(at[1], closeTo(city.longitude, 0.001));
    }

    testWidgets(
        'r13.1: the view moved on during a read and stands still: '
        'the map asks for the view it shows ($name)', (tester) async {
      final city = await cityRead(tester);
      var askedAgain = 0;
      city.state.debugOnAskedAgainForTest = () => askedAgain += 1;
      final held = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((request) => request
                  .url.path ==
              '/api/art-markers'
          ? held.future
          : Future.value(http.Response('{"success":true,"data":[]}', 200))));

      final read = city.state.debugReadViewForTest(
          const GeoBounds(south: 46, west: 14, north: 46.1, east: 14.1),
          const LatLng(46.05, 14.05));
      await tester.pump();
      city.state.debugVisibleBoundsForTest =
          const GeoBounds(south: 47, west: 15, north: 47.1, east: 15.1);
      held.complete(http.Response(
          '{"success":true,"data":[{"id":"left","name":"Left",'
          '"markerType":"artwork","latitude":46.05,"longitude":14.05}]}',
          200,
          headers: const {'content-type': 'application/json'}));
      await read;
      await settle(tester);

      expect(askedAgain, 1);
      expect(city.state.debugNearMarkerIdsForTest, isNot(contains('left')));
      await done(tester);
    });

    for (final late in [true, false]) {
      testWidgets(
          'r5.1: a city read, "Near me", then the first fix '
          '${late ? 'late' : 'at once'}: one read around it ($name)',
          (tester) async {
        final map = await cityRead(tester);
        await nearMe(tester);
        if (late) {
          await settle(tester);
          expect(map.near, isEmpty);
          // The records of the other city are not near anybody.
          expect(map.state.debugNearMarkerIdsForTest, isEmpty);
        }
        map.location.grant(city);
        await tester.pump();
        // The position stream speaks again right after.
        if (phone) map.location.stream.add(_LateLocation.fix(city));
        await settle(tester);
        await settle(tester);
        centredOnLjubljana(map.near);
        await done(tester);
      });
    }

    testWidgets(
        'r11.1: another radius while the server is away says so, and Retry '
        'checks it ($name)', (tester) async {
      final service = PublicFallbackService();
      await service.resetForTesting();
      final checks = <Completer<http.Response>>[];
      service.bindHttpClient(MockClient((request) {
        if (!request.url.path.endsWith('/health/writable')) {
          return Future.value(http.Response('', 404));
        }
        checks.add(Completer<http.Response>());
        return checks.last.future;
      }));
      final map = await cityRead(tester);
      final filters = await nearMe(tester);
      map.location.grant(city);
      await settle(tester);
      expect(map.near, hasLength(1));
      for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
        service.recordBackendFailure();
      }
      expect(service.isIpfsFallbackMode, isTrue);
      final nearMeNow =
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe);
      filters.onChanged(nearMeNow.copyWith(
          nearMeRadiusKm: nearMeNow.nearMeRadiusKm == 25 ? 10 : 25));
      await settle(tester);
      final l10n = words(tester);
      expect(map.near, hasLength(1), reason: 'nothing is read while away');
      await tester.binding.handlePopRoute();
      await settle(tester);
      await openNear(tester, map.state, phone: phone);
      await settle(tester);
      expect(find.text(l10n.mapNearbyLoadFailed), findsOneWidget);
      await tester.tap(find.text(l10n.commonRetry));
      await settle(tester);
      expect(checks, hasLength(1));
      expect(find.text(l10n.mapNearbyLooking), findsOneWidget);
      checks[0].complete(http.Response('', 500));
      await settle(tester);
      expect(find.text(l10n.mapNearbyLoadFailed), findsOneWidget);
      await service.resetForTesting();
      await done(tester);
    });

    testWidgets('r5.1: "Near me" left before the fix: nothing forced ($name)',
        (tester) async {
      final map = await cityRead(tester);
      final filters = await nearMe(tester);
      await settle(tester);
      filters.onChanged(KubusMapFilterState.defaults());
      await settle(tester);
      map.location.grant(city);
      await settle(tester);
      expect(map.near, isEmpty);
      await done(tester);
    });

    testWidgets(
        'r5.1: "Near me" while the world is loading, then the fix ($name)',
        (tester) async {
      final map = await cityRead(tester);
      final reply = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((request) {
        final query = request.url.queryParameters;
        if (request.url.path.contains('overview')) return reply.future;
        if (query.containsKey('radius')) {
          map.near.add('${query['lat']},${query['lng']}');
        }
        return Future.value(http.Response('{"success":true,"data":[]}', 200,
            headers: const {'content-type': 'application/json'}));
      }));
      final Future<void> loading =
          map.state.debugLoadOverviewForTest(bounds: wide, zoom: 4.0);
      await tester.pump(const Duration(milliseconds: 100));
      await nearMe(tester);
      await settle(tester);
      reply.complete(http.Response(
          '{"success":true,"zoom":4,"level":8,"data":[]}', 200,
          headers: const {'content-type': 'application/json'}));
      await settle(tester);
      await loading;
      expect(map.state.debugNearMarkerIdsForTest, isEmpty);
      map.location.grant(city);
      await settle(tester);
      await settle(tester);
      centredOnLjubljana(map.near);
      await done(tester);
    });
  }

  for (final (size, scale) in const [
    (Size(390, 844), 1.0),
    (Size(360, 740), 1.0),
    (Size(320, 700), 2.0),
  ]) {
    for (final locale in ['en', 'sl']) {
      testWidgets(
          'r5.3: location blocked in a browser: Retry and Map area are above '
          'the edge at the half stop (${size.width.toInt()}x'
          '${size.height.toInt()} text $scale $locale)', (tester) async {
        MapRecenterFeedback.debugIsWeb = true;
        addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
        world();
        final location = _Location(const WalkingLocationAccessResult(
            WalkingLocationAccessStatus.permissionDeniedPermanently));
        final state = await mount(tester,
            phone: true,
            location: location,
            locale: locale,
            phoneSize: size,
            textScale: scale);
        state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
        state.debugSetFilterStateForTest(
            KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
        await state.debugGetLocationForTest(promptForPermission: true);
        await settle(tester);
        final sheetWidget = tester.widget<DraggableScrollableSheet>(
            find.byType(DraggableScrollableSheet));
        sheetWidget.controller!.jumpTo(0.5);
        await settle(tester);
        tester.takeException();
        final l10n = words(tester);
        final sheet =
            tester.getRect(find.byKey(const ValueKey('map.nearby.scroll')));
        for (final label in [
          l10n.walkingNavigationRetry,
          l10n.mapFilterScopeCurrentViewport,
        ]) {
          expect(find.text(label), findsOneWidget);
          expect(tester.getRect(find.text(label)).bottom,
              lessThanOrEqualTo(sheet.bottom - 8),
              reason: '$label below the edge of $sheet');
        }
        await done(tester);
      });
    }
  }

  // map-review-6: a read belongs to what was asked for.
  for (final phone in [true, false]) {
    final name = phone ? 'phone' : 'desktop';

    testWidgets(
        'r6.1: a city reply that lands after "Near me" lists nothing ($name)',
        (tester) async {
      MapMarkerService().clearCache();
      final near = <String>[];
      final held = <Completer<http.Response>>[];
      var hold = false;
      http.Response vienna() => http.Response(
          '{"success":true,"data":[{"id":"v1","name":"Vienna wall",'
          '"markerType":"artwork","latitude":48.2082,"longitude":16.3738}]}',
          200,
          headers: const {'content-type': 'application/json'});
      BackendApiService().setHttpClient(MockClient((request) {
        final query = request.url.queryParameters;
        if (request.url.path != '/api/art-markers') {
          return Future.value(http.Response('{"success":true,"data":[]}', 200,
              headers: const {'content-type': 'application/json'}));
        }
        if (query.containsKey('radius')) {
          near.add('${query['lat']},${query['lng']}');
        }
        if (hold && !query.containsKey('radius')) {
          held.add(Completer<http.Response>());
          return held.last.future;
        }
        return Future.value(vienna());
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final location = _LateLocation();
      final state = await mount(tester, phone: phone, location: location);
      tester
          .widget<ArtMapView>(find.byType(ArtMapView))
          .onMapCreated(_Camera(13));
      await settle(tester);
      final bounds = GeoBounds.fromVisibleCorners(
          const LatLng(48.1, 16.2), const LatLng(48.3, 16.5));
      const centre = LatLng(48.2082, 16.3738);
      await state.debugReadViewForTest(bounds, centre);
      await settle(tester);
      // A second read of the city, after a pan, is still on its way.
      hold = true;
      final Future<void> loading = state.debugReadViewForTest(bounds, centre);
      await settle(tester);
      expect(held, isNotEmpty, reason: 'the city read is held');
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      await settle(tester);
      for (final reply in held) {
        reply.complete(vienna());
      }
      await loading;
      await settle(tester);
      tester.takeException();
      expect(state.debugNearMarkerIdsForTest, isEmpty,
          reason: 'the city was asked for, not the surroundings');
      expect(near, isEmpty);
      location.grant(city);
      await settle(tester);
      await settle(tester);
      expect(near, hasLength(1));
      await done(tester);
    });
  }

  for (final phone in [true, false]) {
    testWidgets(
        'r6.1: a target read that fails after "Near me" says nothing there '
        '(${phone ? 'phone' : 'desktop'})', (tester) async {
      MapMarkerService().clearCache();
      final reply = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((request) =>
          request.url.queryParameters.containsKey('radius')
              ? reply.future
              : Future.value(http.Response('{"success":true,"data":[]}', 200,
                  headers: const {'content-type': 'application/json'}))));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final state =
          await mount(tester, phone: phone, location: _LateLocation());
      final Future<void> loading =
          state.debugLoadMarkersAroundTargetForTest(city);
      await settle(tester);
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      filters.onShow?.call();
      await settle(tester);
      reply.complete(http.Response('{"success":false}', 400,
          headers: const {'content-type': 'application/json'}));
      await loading;
      await settle(tester);
      if (phone) {
        await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
            warnIfMissed: false);
      } else {
        state.debugOpenNearbyPanelForTest();
      }
      await settle(tester);
      tester.takeException();
      expect(find.text(words(tester).mapNearbyLoadFailed), findsNothing);
      await done(tester);
    });
  }

  testWidgets(
      'r6.2: after a failed "Near me" read position updates do not read again',
      (tester) async {
    MapMarkerService().clearCache();
    var reads = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      final near = request.url.path == '/api/art-markers' &&
          request.url.queryParameters.containsKey('radius');
      if (near) reads++;
      return http.Response(
          near ? '{"success":false}' : '{"success":true,"data":[]}',
          near ? 400 : 200,
          headers: const {'content-type': 'application/json'});
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final location = _LateLocation();
    await mount(tester, phone: true, location: location);
    tester
        .widget<ArtMapView>(find.byType(ArtMapView))
        .onMapCreated(_Camera(13));
    await settle(tester);
    final filters = await openFilters(tester);
    filters.onChanged(
        KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
    await settle(tester);
    filters.onShow?.call();
    await settle(tester);
    location.grant(city);
    await settle(tester);
    await settle(tester);
    expect(reads, 1, reason: 'the first read around the person');
    for (var i = 1; i <= 4; i++) {
      location.stream.add(_LateLocation.fix(
          LatLng(city.latitude + i * 0.0001, city.longitude)));
      await settle(tester);
    }
    expect(reads, 1, reason: 'a step is not a reason to try again');
    // A useful distance walked is.
    location.stream
        .add(_LateLocation.fix(LatLng(city.latitude + 0.02, city.longitude)));
    await settle(tester);
    expect(reads, 2);
    // And so is Retry, however little was walked.
    await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
        warnIfMissed: false);
    await settle(tester);
    await tester.tap(find.text(words(tester).commonRetry));
    await settle(tester);
    tester.takeException();
    expect(reads, 3);
    await done(tester);
  });

  // The sentence under the word starts where the next thing does on every page.
  for (final phone in [true, false]) {
    for (final locale in ['en', 'sl']) {
      testWidgets(
          'r6.3: the sentence stands 34 px below the lowest square of the word '
          '(${phone ? 'phone' : 'desktop'}, $locale)', (tester) async {
        MapRecenterFeedback.debugIsWeb = true;
        addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
        world();
        final location = _Location(const WalkingLocationAccessResult(
            WalkingLocationAccessStatus.permissionDeniedPermanently));
        final state = await mount(tester,
            phone: phone, location: location, locale: locale);
        state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
        state.debugSetFilterStateForTest(
            KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
        if (phone) {
          await state.debugGetLocationForTest(promptForPermission: true);
          await settle(tester);
          tester
              .widget<DraggableScrollableSheet>(
                  find.byType(DraggableScrollableSheet))
              .controller!
              .jumpTo(0.5);
        } else {
          state.debugOpenNearbyPanelForTest();
          await settle(tester);
          tester
              .widget<KubusMapPrimaryControls>(
                  find.byType(KubusMapPrimaryControls))
              .onCenterOnMe();
        }
        await settle(tester);
        tester.takeException();
        final word = find.descendant(
            of: find.byType(KubusNearbyArtPanel),
            matching: find.byType(KubusSquareTitle));
        final box = tester.renderObject<RenderKubusSquareTitle>(word);
        final lowest =
            tester.getTopLeft(word).dy + box.wordTop + box.ramp!.lowest;
        final sentence = tester.getRect(find.descendant(
            of: find.byType(KubusNearbyArtPanel),
            matching: find
                .text(words(tester).mapCenterOnMePermissionBlockedBrowser)));
        expect(sentence.top - lowest, closeTo(34, 0.5));
        await done(tester);
      });
    }
  }

  testWidgets('r3.5: phone, Slovene: Retry is in view in the open sheet',
      (tester) async {
    final state = await mount(tester, phone: true, locale: 'sl');
    state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
    state.debugSetMarkerReadForTest(failed: true);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
        warnIfMissed: false);
    await settle(tester);
    final sheet =
        tester.getRect(find.byKey(const ValueKey('map.nearby.scroll')));
    final retry = tester.getRect(find.text(words(tester).commonRetry));
    expect(retry.bottom, lessThanOrEqualTo(sheet.bottom - 8));
    await done(tester);
  });

  testWidgets('phone: the open Nearby sheet cuts no map button in two',
      (tester) async {
    final state = await mount(tester, phone: true);
    state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
    await settle(tester);
    final zoomIn = find.byTooltip(words(tester).mapZoomInTooltip);
    expect(zoomIn, findsOneWidget);
    tester
        .widget<DraggableScrollableSheet>(find.byType(DraggableScrollableSheet))
        .controller!
        .jumpTo(0.5);
    await settle(tester);
    expect(zoomIn, findsNothing);
    final add = find.byTooltip(words(tester).mapAddMapMarkerTooltip);
    final sheet =
        tester.getRect(find.byKey(const ValueKey('map.nearby.scroll')));
    expect(tester.getRect(add).bottom, lessThan(sheet.top));
    await done(tester);
  });

  testWidgets('r3.6: the discovery card opens without motion', (tester) async {
    Widget card(bool expanded) => host(KubusDiscoveryPathCard(
        overallProgress: 0.5,
        expanded: expanded,
        taskRows: const [SizedBox(height: 40)],
        toggleButton: const SizedBox.square(dimension: 44),
        titleStyle: null,
        percentStyle: null));
    await tester.pumpWidget(card(false));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(card(true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  // map-review-7: a target read says nothing about what is near the person.
  for (final phone in [true, false]) {
    for (final scope in const [KubusMapScope.nearMe]) {
      testWidgets(
          'r7.1: a target read that succeeds leaves the failed ${scope.name} '
          'read said (${phone ? 'phone' : 'desktop'})', (tester) async {
        MapMarkerService().clearCache();
        var fail = true;
        var targets = 0;
        BackendApiService().setHttpClient(MockClient((request) async {
          final read = request.url.path == '/api/art-markers';
          if (read && !fail) targets++;
          return http.Response(
              read && fail ? '{"success":false}' : '{"success":true,"data":[]}',
              read && fail ? 400 : 200,
              headers: const {'content-type': 'application/json'});
        }));
        addTearDown(() =>
            BackendApiService().setHttpClient(createPlatformHttpClient()));
        final location = _LateLocation();
        final state = await mount(tester, phone: phone, location: location);
        tester
            .widget<ArtMapView>(find.byType(ArtMapView))
            .onMapCreated(_Camera(13));
        await settle(tester);
        if (scope == KubusMapScope.nearMe) {
          final filters = await openFilters(tester);
          filters.onChanged(KubusMapFilterState.defaults().withScope(scope));
          await settle(tester);
          filters.onShow?.call();
          await settle(tester);
          location.grant(city);
        } else {
          await state.debugReadViewForTest(
              GeoBounds.fromVisibleCorners(
                  const LatLng(46.0, 14.4), const LatLng(46.1, 14.6)),
              city);
        }
        await settle(tester);
        await settle(tester);
        fail = false;
        await state
            .debugLoadMarkersAroundTargetForTest(const LatLng(48.2, 16.3));
        await settle(tester);
        expect(targets, 1, reason: 'the target read succeeded');
        if (phone) {
          await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
              warnIfMissed: false);
        } else {
          state.debugOpenNearbyPanelForTest();
        }
        await settle(tester);
        tester.takeException();
        final failed = find.text(words(tester).mapNearbyLoadFailed);
        final retry = find.text(words(tester).commonRetry);
        final said = (failed.evaluate().length, retry.evaluate().length);
        await done(tester);
        expect(said, (1, 1));
      });
    }

    for (final staleAnswer in ['marker', 'failure']) {
      testWidgets(
          'r14: a replaced target $staleAnswer cannot change Nearby or read status '
          '(${phone ? 'phone' : 'desktop'})', (tester) async {
        MapMarkerService().clearCache();
        Completer<http.Response>? firstRead;
        Completer<http.Response>? secondRead;
        var secondReads = 0;
        var includeTargetsInView = false;

        http.Response responseFor(
          String id,
          double latitude,
          double longitude,
        ) =>
            http.Response(
              '{"success":true,"data":[{"id":"$id","name":"$id",'
              '"markerType":"artwork","artworkId":"$id",'
              '"latitude":$latitude,'
              '"longitude":$longitude}]}',
              200,
              headers: const {'content-type': 'application/json'},
            );

        BackendApiService().setHttpClient(MockClient((request) {
          if (request.url.path != '/api/art-markers') {
            return Future.value(http.Response('{"success":true,"data":[]}', 200,
                headers: const {'content-type': 'application/json'}));
          }
          final query = request.url.queryParameters;
          if (query.containsKey('radius')) {
            final latitude = double.tryParse(query['lat'] ?? '');
            if (latitude == 40) {
              firstRead ??= Completer<http.Response>();
              return firstRead!.future;
            }
            if (latitude == 41) {
              secondReads++;
              secondRead ??= Completer<http.Response>();
              return secondRead!.future;
            }
          }
          if (includeTargetsInView) {
            return Future.value(http.Response(
              '{"success":true,"data":[{"id":"seed","name":"Seed",'
              '"markerType":"artwork","latitude":46.0569,'
              '"longitude":14.5058},{"id":"wanted-target",'
              '"name":"Wanted target","markerType":"artwork",'
              '"artworkId":"wanted-target",'
              '"latitude":41.0,"longitude":11.0}]}',
              200,
              headers: const {'content-type': 'application/json'},
            ));
          }
          return Future.value(http.Response('{"success":true,"data":[]}', 200,
              headers: const {'content-type': 'application/json'}));
        }));
        addTearDown(() =>
            BackendApiService().setHttpClient(createPlatformHttpClient()));

        final state = await mount(tester, phone: phone, initialZoom: 13);
        state.debugSetLoadedMarkersForTest(<ArtMarker>[
          marker('seed', name: 'Seed'),
        ]);
        state.debugSetMarkerReadForTest(failed: staleAnswer == 'marker');
        await openNear(tester, state, phone: phone);

        final firstTarget =
            state.debugLoadMarkersAroundTargetForTest(const LatLng(40, 10));
        await settle(tester);
        expect(firstRead, isNotNull);
        final secondTarget =
            state.debugLoadMarkersAroundTargetForTest(const LatLng(41, 11));
        await settle(tester);
        expect(secondReads, 0, reason: 'the second target is queued');

        firstRead!.complete(staleAnswer == 'marker'
            ? responseFor('superseded-target', 40, 10)
            : http.Response('{"success":false}', 500,
                headers: const {'content-type': 'application/json'}));
        await firstTarget;
        await settle(tester);
        if (staleAnswer == 'marker') {
          (state.context as BuildContext)
              .read<ArtworkProvider>()
              .addOrUpdateArtwork(
                work('superseded-target',
                    lat: 40, markerId: 'superseded-target'),
              );
          await settle(tester);
        }

        expect(secondReads, 1, reason: 'the latest target starts next');
        expect(state.debugLoadedMarkerIdsForTest, ['seed']);
        expect(state.debugNearMarkerIdsForTest, ['seed']);
        expect(state.debugFilterRequestFailedForTest, staleAnswer == 'marker');
        expect(state.debugHasReadMarkersForTest, staleAnswer == 'failure');
        expect(
            tester
                .widget<KubusNearbyArtPanelHeader>(
                    find.byType(KubusNearbyArtPanelHeader).first)
                .artworkCount,
            1);

        secondRead!.complete(responseFor('wanted-target', 41, 11));
        await secondTarget;
        (state.context as BuildContext)
            .read<ArtworkProvider>()
            .addOrUpdateArtwork(
              work('wanted-target', lat: 41, markerId: 'wanted-target'),
            );
        await settle(tester);
        expect(state.debugLoadedMarkerIdsForTest,
            containsAll(<String>['seed', 'wanted-target']));
        expect(state.debugNearMarkerIdsForTest, ['seed']);
        expect(state.debugFilterRequestFailedForTest, isFalse);
        expect(state.debugHasReadMarkersForTest, isTrue);
        expect(
            tester
                .widget<KubusNearbyArtPanelHeader>(
                    find.byType(KubusNearbyArtPanelHeader).first)
                .artworkCount,
            1);

        includeTargetsInView = true;
        await state.debugReadViewForTest(
          GeoBounds.fromVisibleCorners(
            const LatLng(39, 9),
            const LatLng(47, 15),
          ),
          const LatLng(43, 12),
        );
        await settle(tester);
        expect(state.debugNearMarkerIdsForTest,
            containsAll(<String>['seed', 'wanted-target']));
        expect(
            tester
                .widget<KubusNearbyArtPanelHeader>(
                    find.byType(KubusNearbyArtPanelHeader).first)
                .artworkCount,
            2);
        await done(tester);
      });
    }

    // A view read that is still asking the map for its bounds when "Near me"
    // is chosen is not sent: its reply would pass for the near one.
    testWidgets(
        'r7.2: "Near me" chosen while the view is measured sends no view read '
        '(${phone ? 'phone' : 'desktop'})', (tester) async {
      for (final zoom in const [13.0, 4.0]) {
        MapMarkerService().clearCache();
        final asked = <String>[];
        BackendApiService().setHttpClient(MockClient((request) async {
          if (request.url.path.startsWith('/api/art-markers')) {
            asked.add(request.url.path);
          }
          return http.Response('{"success":true,"data":[]}', 200,
              headers: const {'content-type': 'application/json'});
        }));
        final camera = _SlowCamera(zoom);
        final state = await mount(tester,
            phone: phone, location: _LateLocation(), initialZoom: zoom);
        tester.widget<ArtMapView>(find.byType(ArtMapView)).onMapCreated(camera);
        await settle(tester);
        final filters = await openFilters(tester);
        camera.hold = true;
        asked.clear();
        final Future<void> loading = state.debugReadCurrentViewForTest();
        await tester.pump();
        filters.onChanged(
            KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
        await tester.pump();
        camera.release();
        await loading;
        await settle(tester);
        tester.takeException();
        final sent = List<String>.of(asked);
        await done(tester);
        expect(sent, isEmpty, reason: 'zoom $zoom');
      }
      BackendApiService().setHttpClient(createPlatformHttpClient());
    });

    // The bounds were measured for the view; under "Near me" they would be
    // asked as a read around the camera, and pass for the near one.
    testWidgets(
        'r7.3: a view read that arrives at the loader under "Near me" sends '
        'nothing (${phone ? 'phone' : 'desktop'})', (tester) async {
      MapMarkerService().clearCache();
      final asked = <String>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path.startsWith('/api/art-markers')) {
          asked.add(request.url.toString());
        }
        return http.Response('{"success":true,"data":[]}', 200,
            headers: const {'content-type': 'application/json'});
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final location = _LateLocation();
      final state = await mount(tester, phone: phone, location: location);
      tester
          .widget<ArtMapView>(find.byType(ArtMapView))
          .onMapCreated(_Camera(13));
      await settle(tester);
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      await settle(tester);
      location.grant(city);
      await settle(tester);
      await settle(tester);
      expect(asked, isNotEmpty, reason: 'the read around the person');
      asked.clear();
      await state.debugReadViewForTest(
          GeoBounds.fromVisibleCorners(
              const LatLng(48.1, 16.2), const LatLng(48.3, 16.5)),
          const LatLng(48.2, 16.3));
      await settle(tester);
      tester.takeException();
      final sent = List<String>.of(asked);
      await done(tester);
      expect(sent, isEmpty);
    });
  }

  for (final phone in [true, false]) {
    final name = phone ? 'phone' : 'desktop';

    testWidgets('r10.1: scope change waits for its own empty read ($name)',
        (tester) async {
      MapMarkerService().clearCache();
      Completer<http.Response>? heldRead;
      var holdNextRead = false;
      var heldReads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/art-markers' && holdNextRead) {
          holdNextRead = false;
          heldReads++;
          heldRead = Completer<http.Response>();
          return heldRead!.future;
        }
        return http.Response('{"success":true,"data":[]}', 200,
            headers: const {'content-type': 'application/json'});
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));

      final location = _Location(WalkingLocationAccessResult(
          WalkingLocationAccessStatus.available,
          fix: _LateLocation.fix(city)));
      final state = await mount(tester, phone: phone, location: location);
      tester
          .widget<ArtMapView>(find.byType(ArtMapView))
          .onMapCreated(_Camera(13));
      await settle(tester);
      state.debugSetLoadedMarkersForTest(const <ArtMarker>[]);
      state.debugSetMarkerReadForTest();
      await openNear(tester, state, phone: phone);
      await settle(tester);
      expect(find.text(words(tester).mapNearbyNothingTitle), findsOneWidget);

      holdNextRead = true;
      final filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      await openNear(tester, state, phone: phone);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(words(tester).mapNearbyNothingTitle), findsNothing);
      expect(
          find.text(words(tester).mapNearbyNothingNearMeTitle), findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
      expect(heldReads, 1);
      expect(find.bySemanticsLabel(RegExp(words(tester).mapNearbyLooking)),
          findsWidgets);
      expect(find.text(words(tester).mapNearbyNothingTitle), findsNothing);
      expect(
          find.text(words(tester).mapNearbyNothingNearMeTitle), findsNothing);

      heldRead!.complete(http.Response('{"success":true,"data":[]}', 200,
          headers: const {'content-type': 'application/json'}));
      await tester.pump();
      await settle(tester);
      expect(
          find.text(words(tester).mapNearbyNothingNearMeTitle), findsOneWidget);
      await done(tester);
    });

    testWidgets('r10.1: radius change waits for its own empty read ($name)',
        (tester) async {
      MapMarkerService().clearCache();
      Completer<http.Response>? heldRead;
      var holdNextRead = false;
      var heldReads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/art-markers' && holdNextRead) {
          holdNextRead = false;
          heldReads++;
          heldRead = Completer<http.Response>();
          return heldRead!.future;
        }
        return http.Response('{"success":true,"data":[]}', 200,
            headers: const {'content-type': 'application/json'});
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));

      final location = _Location(WalkingLocationAccessResult(
          WalkingLocationAccessStatus.available,
          fix: _LateLocation.fix(city)));
      final state = await mount(tester, phone: phone, location: location);
      tester
          .widget<ArtMapView>(find.byType(ArtMapView))
          .onMapCreated(_Camera(13));
      await settle(tester);
      state.debugSetLoadedMarkersForTest(const <ArtMarker>[]);
      state.debugSetMarkerReadForTest();

      var filters = await openFilters(tester);
      filters.onChanged(
          KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
      filters.onShow?.call();
      await settle(tester);
      await openNear(tester, state, phone: phone);
      await settle(tester);
      expect(
          find.text(words(tester).mapNearbyNothingNearMeTitle), findsOneWidget);

      holdNextRead = true;
      filters = await openFilters(tester);
      filters.onChanged(KubusMapFilterState.defaults().withNearMeRadiusKm(10));
      await openNear(tester, state, phone: phone);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(words(tester).mapNearbyNothingTitle), findsNothing);
      expect(
          find.text(words(tester).mapNearbyNothingNearMeTitle), findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
      expect(heldReads, 1);
      expect(find.bySemanticsLabel(RegExp(words(tester).mapNearbyLooking)),
          findsWidgets);
      expect(find.text(words(tester).mapNearbyNothingTitle), findsNothing);
      expect(
          find.text(words(tester).mapNearbyNothingNearMeTitle), findsNothing);

      heldRead!.complete(http.Response('{"success":true,"data":[]}', 200,
          headers: const {'content-type': 'application/json'}));
      await tester.pump();
      await settle(tester);
      expect(
          find.text(words(tester).mapNearbyNothingNearMeTitle), findsOneWidget);
      await done(tester);
    });
  }

  for (final locale in ['en', 'sl']) {
    testWidgets(
        'N437: Nearby collapse is one heading button at 320px and after rotation ($locale)',
        (tester) async {
      final state = await mount(tester,
          phone: true,
          locale: locale,
          phoneSize: const Size(320, 844),
          textScale: 2);
      // Past the middle stop, down to the bar.
      Future<void> lower() async {
        for (var i = 0;
            i < 3 && find.byType(MapNearbyPeek).evaluate().isEmpty;
            i++) {
          await tester.drag(find.byKey(const ValueKey('map.nearby.scroll')),
              const Offset(0, 420),
              warnIfMissed: false);
          await settle(tester);
        }
        expect(find.byType(MapNearbyPeek), findsOneWidget);
      }

      state.debugSetLoadedMarkersForTest(<ArtMarker>[
        marker('nearby-keyboard', type: ArtMarkerType.artwork),
      ]);
      state.debugSetMarkerReadForTest();
      await settle(tester);

      await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
          warnIfMissed: false);
      await settle(tester);
      expect(find.byType(KubusNearbyArtPanelHeader), findsOneWidget);
      await lower();

      state.debugSetLoadedMarkersForTest(const <ArtMarker>[]);
      state.debugSetMarkerReadForTest();
      await settle(tester);
      await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
          warnIfMissed: false);
      await settle(tester);
      expect(find.text(words(tester).mapNearbyNothingTitle), findsOneWidget);
      await lower();

      state.debugSetMarkerReadForTest(failed: true);
      await settle(tester);
      final retry = find.text(words(tester).commonRetry);
      final peek = find.byType(MapNearbyPeek).first;
      final sheet = find.byKey(const ValueKey('map.nearby.scroll'));
      expect(retry, findsOneWidget);
      expect(tester.getRect(retry).bottom,
          lessThanOrEqualTo(tester.getRect(sheet).bottom));

      await tester.drag(peek, const Offset(0, -180), warnIfMissed: false);
      await settle(tester);
      expect(find.text(words(tester).mapNearbyLoadFailed), findsOneWidget);
      await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
          warnIfMissed: false);
      await settle(tester);
      expect(find.byType(KubusNearbyArtPanelHeader), findsOneWidget);
      expect(find.text(words(tester).commonRetry), findsWidgets);

      Finder collapseControl() => find.descendant(
            of: find.byType(KubusNearbyArtPanelHeader),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is KubusPressable &&
                  widget.label ==
                      '${words(tester).mapNearTitle}, ${words(tester).commonCollapse}',
            ),
          );

      String collapseLabel() =>
          '${words(tester).mapNearTitle}, ${words(tester).commonCollapse}';

      void expectCombinedCollapseSemantics() {
        expect(find.bySemanticsLabel(collapseLabel()), findsOneWidget,
            reason: 'N437: the heading and button share one semantics node');
        final data = tester.getSemantics(collapseControl()).getSemanticsData();
        expect(data.flagsCollection.isHeader, isTrue,
            reason: 'N437: the combined node remains a heading');
        expect(data.flagsCollection.isButton, isTrue,
            reason: 'N437: the combined node remains a button');
      }

      Future<FocusNode> focusCollapseAndCheckHiddenCopy() async {
        final collapse = tester.widget<KubusPressable>(collapseControl());
        final focusNode = collapse.focusNode!;
        focusNode.requestFocus();
        await tester.pump();
        expect(FocusManager.instance.primaryFocus, same(focusNode));
        expect(focusNode.hasFocus, isTrue);
        for (var index = 0; index < 6; index += 1) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          var hidden = false;
          FocusManager.instance.primaryFocus?.context
              ?.visitAncestorElements((element) {
            final widget = element.widget;
            hidden = widget is Offstage && widget.offstage;
            return !hidden;
          });
          expect(
            hidden,
            isFalse,
            reason: 'the measurement copy must not enter the focus order',
          );
        }
        return focusNode;
      }

      final uprightCollapseFocus = await focusCollapseAndCheckHiddenCopy();
      expectCombinedCollapseSemantics();
      uprightCollapseFocus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(find.byType(MapNearbyPeek), findsOneWidget);
      expect(
        tester
            .widget<KubusPressable>(find
                .descendant(
                  of: find.byType(MapNearbyPeek),
                  matching: find.byType(KubusPressable),
                )
                .first)
            .focusNode,
        same(uprightCollapseFocus),
      );
      expect(FocusManager.instance.primaryFocus, same(uprightCollapseFocus));

      final screen = tester.widget<MapScreen>(find.byType(MapScreen));
      tester.view.physicalSize = const Size(844, 320);
      await tester.pumpWidget(_wrapWithProviders(
          child: screen,
          size: const Size(844, 320),
          brightness: Brightness.light,
          locale: locale,
          textScale: 2));
      await settle(tester);
      final rotatedRetry = find.text(words(tester).commonRetry);
      final rotatedSheet = find.byKey(const ValueKey('map.nearby.scroll'));
      expect(rotatedRetry, findsOneWidget);
      expect(tester.getRect(rotatedRetry).bottom,
          lessThanOrEqualTo(tester.getRect(rotatedSheet).bottom));

      await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
          warnIfMissed: false);
      await settle(tester);
      expectCombinedCollapseSemantics();
      final sidewaysCollapseFocus = await focusCollapseAndCheckHiddenCopy();
      sidewaysCollapseFocus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(tester);
      expect(find.byType(MapNearbyPeek), findsOneWidget);
      expect(FocusManager.instance.primaryFocus, same(sidewaysCollapseFocus));
      await done(tester);
    });
  }

  testWidgets(
      'N438: automatic map tutorial waits for raised Nearby and starts after it closes',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      PreferenceKeys.mapOnboardingMobileSeenV2: true,
    });
    installMapReadFixture();
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    addTearDown(AccountSessionFixture.end);
    final (profile, pending, wallet) =
        await signedInMapFixture('map-tutorial-raised-nearby');
    addTearDown(pending.dispose);
    addTearDown(wallet.dispose);
    final tour = TutorialOverlayController();
    addTearDown(tour.dispose);
    final state = await mount(
      tester,
      phone: true,
      profileProvider: profile,
      pendingActionProvider: pending,
      walletProvider: wallet,
      tour: tour,
    );
    final preferences = await SharedPreferences.getInstance();

    state.debugSetLoadedMarkersForTest(const <ArtMarker>[]);
    state.debugSetMarkerReadForTest();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
        warnIfMissed: false);
    await settle(tester);
    expect(find.byType(KubusNearbyArtPanelHeader), findsOneWidget);

    await preferences.setBool(PreferenceKeys.mapOnboardingMobileSeenV2, false);
    await state.debugRequestAutomaticTutorialForTest();
    await tester.pump(const Duration(seconds: 4));
    expect(state.debugTutorialShownForTest, isFalse);

    await tester.drag(
      find.byKey(const ValueKey('map.nearby.scroll')),
      const Offset(0, 420),
      warnIfMissed: false,
    );
    await settle(tester);
    expect(state.debugTutorialShownForTest, isTrue);
  });

  testWidgets(
      'N438: automatic map tutorial rechecks a surface opened during its preference wait',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      PreferenceKeys.mapOnboardingMobileSeenV2: true,
    });
    installMapReadFixture();
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    addTearDown(AccountSessionFixture.end);
    final (profile, pending, wallet) =
        await signedInMapFixture('map-tutorial-wait-surface');
    addTearDown(pending.dispose);
    addTearDown(wallet.dispose);
    final tour = TutorialOverlayController();
    addTearDown(tour.dispose);
    final state = await mount(
      tester,
      phone: true,
      profileProvider: profile,
      pendingActionProvider: pending,
      walletProvider: wallet,
      tour: tour,
    );
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(PreferenceKeys.mapOnboardingMobileSeenV2, false);

    final pendingStart = state.debugRequestAutomaticTutorialForTest();
    state.debugOpenNearbyPanelForTest();
    await pendingStart;
    await tester.pump(const Duration(seconds: 1));
    expect(state.debugTutorialShownForTest, isFalse);

    state.debugCloseNearbyPanelForTest();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.debugTutorialShownForTest, isTrue);
  });

  for (final (size, scale) in const [
    (Size(390, 844), 1.0),
    (Size(390, 669), 1.0),
    (Size(320, 568), 1.0),
    (Size(320, 568), 2.0),
    (Size(844, 390), 1.0),
    (Size(568, 320), 1.0),
  ]) {
    testWidgets(
        'ar28: the walking panel stands between the destination and the menu '
        'at ${size.width.toInt()}x${size.height.toInt()}, text $scale',
        (tester) async {
      MapRecenterFeedback.debugIsWeb = true;
      addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
      world();
      await mount(tester,
          phone: true,
          phoneSize: size,
          textScale: scale,
          location: _Location(const WalkingLocationAccessResult(
              WalkingLocationAccessStatus.permissionDeniedPermanently)),
          walking: const WalkingNavigationIntent(
              destinationId: 'artwork-1',
              destinationLabel: 'Morning on the embankment wall',
              destination: city));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final panel = tester.getRect(find.byType(KubusWalkingNavigationPanel));
      final credit = tester.getRect(find.byType(MapDesktopCredit));
      final header = tester.getRect(find.byType(MapRouteHeader));
      final buttons = tester.getRect(find.byType(KubusMapPrimaryControls));
      final menu = KubusIslandMetrics.slot(
          tester.element(find.byType(KubusWalkingNavigationPanel)));
      final end = find.text(words(tester).walkingNavigationEnd);
      await tester.ensureVisible(end);
      await tester.pump();
      final last = tester.getRect(end);
      await done(tester);
      expect(panel.bottom, lessThanOrEqualTo(size.height - menu));
      expect(panel.height, greaterThanOrEqualTo(72));
      expect(last.bottom, lessThanOrEqualTo(panel.bottom));
      expect(credit.bottom, lessThanOrEqualTo(panel.top));
      // The paper of the credit is the lower part of its 48 px.
      expect(credit.bottom - 34, greaterThanOrEqualTo(header.bottom - 1));
      // No room under the buttons on a phone on its side: the panel stands
      // beside them.
      if (size.width > size.height) {
        expect(panel.right, lessThanOrEqualTo(buttons.left - 13));
        expect(credit.right, lessThanOrEqualTo(buttons.left - 13));
      } else {
        expect(credit.top, greaterThanOrEqualTo(buttons.bottom));
      }
    });
  }

  testWidgets('r8: phone, location blocked: the walking panel shows End',
      (tester) async {
    MapRecenterFeedback.debugIsWeb = true;
    addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
    world();
    await mount(tester,
        phone: true,
        location: _Location(const WalkingLocationAccessResult(
            WalkingLocationAccessStatus.permissionDeniedPermanently)),
        walking: const WalkingNavigationIntent(
            destinationId: 'artwork-1',
            destinationLabel: 'Morning on the embankment wall',
            destination: city));
    await settle(tester);
    tester.takeException();
    final panel = tester.getRect(find.byType(KubusWalkingNavigationPanel));
    final end = tester.getRect(find.text(words(tester).walkingNavigationEnd));
    await done(tester);
    expect(panel.bottom - end.bottom, greaterThanOrEqualTo(21));
  });

  group('1: zoom buttons', () {
    Future<(KubusMapController, _Camera)> buttons(WidgetTester tester,
        {required double zoom, double? min}) async {
      final controller = KubusMapController(
        ids: const KubusMapControllerIds(
          layers: MapLayersIds(
            markerSourceId: 'markers',
            markerLayerId: 'marker-layer',
            markerHitboxLayerId: 'marker-hitbox',
            markerHitboxImageId: 'marker-hitbox-image',
            markerDotLayerId: 'marker-dot',
            markerPulseLayerId: 'marker-pulse',
            cubeLayerId: 'cube-layer',
            cubeIconLayerId: 'cube-icon-layer',
            locationSourceId: 'location',
            locationLayerId: 'location-layer',
          ),
        ),
        debugTracing: false,
        tapConfig: const KubusMapTapConfig(),
        distance: const Distance(),
        dismissSelectionOnUserGesture: false,
      );
      addTearDown(controller.dispose);
      final camera = _Camera(zoom);
      controller.attachMapController(camera);
      controller.handleCameraMove(camera.cameraPosition);
      if (min != null) {
        (controller as dynamic).zoomLimits.value = (min: min, max: 24.0);
      }
      await tester.pumpWidget(_wrapWithProviders(
          child: Scaffold(
              body: Center(
                  child: KubusMapPrimaryControls(
                      controller: controller,
                      layout: KubusMapPrimaryControlsLayout.mobileRightRail,
                      onCenterOnMe: () {},
                      onCreateMarker: () {},
                      centerOnMeActive: false))),
          size: const Size(390, 844),
          brightness: Brightness.light,
          locale: 'en'));
      return (controller, camera);
    }

    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(
          find.byWidgetPredicate((w) => w is MapSquare && w.label == label));
      await tester.pump();
    }

    bool enabled(WidgetTester tester, String label) =>
        tester
            .widget<MapSquare>(find
                .byWidgetPredicate((w) => w is MapSquare && w.label == label))
            .press !=
        null;

    // Camera zoom, lowest zoom of the map, expected after minus and plus
    // (null: that button is disabled).
    for (final (zoom, min, out, into) in <(double, double, double?, double?)>[
      (1.0, 1.0, null, 2.0),
      (1.5, 1.0, 1.0, 2.5),
      (1.5, 1.5, null, 2.5),
      (3.0, 3.0, null, 4.0),
      (3.0, 1.0, 2.0, 4.0),
      (24.0, 1.0, 23.0, null),
    ]) {
      testWidgets('at $zoom with the floor at $min', (tester) async {
        final (_, camera) = await buttons(tester, zoom: zoom, min: min);
        for (final (label, expected) in [
          ('Zoom out', out),
          ('Zoom in', into)
        ]) {
          camera.requested.clear();
          expect(enabled(tester, label), expected != null, reason: label);
          await press(tester, label);
          expect(camera.requested, expected == null ? isEmpty : [expected],
              reason: label);
        }
      });
    }

    testWidgets('a press never moves the camera the other way', (tester) async {
      final (_, low) = await buttons(tester, zoom: 1.5);
      await press(tester, 'Zoom out');
      expect(low.requested.where((z) => z > 1.5), isEmpty);
    });
  });

  group('6: one order for works, places and programme', () {
    const venueMarker = 'a8de5833-288e-4d5a-8d0a-328b54aa218d';
    const institution = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    final venue = PublicVenueProjection.fromJson({
      'markerId': venueMarker,
      'institutionId': institution,
      'name': 'House',
      'lat': 46.10,
      'lng': 14.5058,
      'items': [
        {
          'id': 'b6efce55-ed20-494a-a40f-67cbe051c8c8',
          'type': 'exhibition',
          'title': 'Show'
        },
      ],
    }, expectedInstitutionId: institution)!;

    Future<List<String>> order(WidgetTester tester, String? sort) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(SizedBox(
          width: 360,
          height: 1500,
          child: KubusNearbyArtPanel(
            controller: NearbyArtController(map: _NoMap()),
            layout: KubusNearbyArtPanelLayout.desktopSidePanel,
            artworks: [
              work('far', lat: 46.20, views: 5, createdAt: DateTime(2025)),
              work('mid', lat: 46.08, createdAt: DateTime(2023)),
            ],
            markers: [
              marker('p1',
                  name: 'Old gallery',
                  lat: 46.0570,
                  type: ArtMarkerType.institution,
                  createdAt: DateTime(2020)),
              marker('p2',
                  name: 'New gallery',
                  lat: 46.30,
                  type: ArtMarkerType.institution,
                  createdAt: DateTime(2026)),
            ],
            programmeVenues: [venue],
            basePosition: city,
            viewportScope: true,
            radiusKm: 2,
          ))));
      await tester.pumpAndSettle();
      if (sort != null) {
        await tester.tap(find.text('Nearest'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(sort).last);
        await tester.pumpAndSettle();
      }
      final titles = [
        'Work far',
        'Work mid',
        'Old gallery',
        'New gallery',
        'Show'
      ];
      titles.sort((a, b) => tester
          .getTopLeft(find.text(a))
          .dy
          .compareTo(tester.getTopLeft(find.text(b)).dy));
      return titles;
    }

    testWidgets('nearest', (tester) async {
      expect(await order(tester, null),
          ['Old gallery', 'Work mid', 'Show', 'Work far', 'New gallery']);
    });

    testWidgets('newest: a programme has no date, so it follows by distance',
        (tester) async {
      expect(await order(tester, 'Newest'),
          ['New gallery', 'Work far', 'Work mid', 'Old gallery', 'Show']);
    });

    testWidgets('most viewed: places follow the works, by distance',
        (tester) async {
      expect(await order(tester, 'Most viewed'),
          ['Work far', 'Work mid', 'Old gallery', 'Show', 'New gallery']);
    });
  });
}
