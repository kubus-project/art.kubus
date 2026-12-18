import 'dart:async';

import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/features/map/controller/map_target_coordinator.dart';
import 'package:art_kubus/features/map/shared/map_initial_viewport.dart';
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
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _liveFixPosition = LatLng(46.0569, 14.5058);
const _stalePosition = LatLng(48.2082, 16.3738);

class _FixedLocation extends Fake implements WalkingLocationApi {
  _FixedLocation(this.result);

  final WalkingLocationAccessResult result;
  int acquireCount = 0;

  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) async {
    acquireCount += 1;
    return result;
  }

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      const Stream<WalkingLocationFix>.empty();
}

Widget _wrap(Widget child) => MultiProvider(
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
        ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
        ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
        ChangeNotifierProvider(create: (_) => PresenceProvider()),
        ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
        Provider<TileProviders>(
          create: (context) => TileProviders(context.read<ThemeProvider>()),
          dispose: (_, value) => value.dispose(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );

Future<void> _mount(
  WidgetTester tester,
  WalkingLocationApi location, {
  bool autoFollow = false,
  WalkingNavigationProvider? navigation,
}) async {
  Widget screen = MapScreen(
    walkingLocationApi: location,
    autoFollow: autoFollow,
  );
  if (navigation != null) {
    screen = ChangeNotifierProvider<WalkingNavigationProvider>.value(
      value: navigation,
      child: screen,
    );
  }
  await tester.pumpWidget(_wrap(screen));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a live phone map fix is not saved in SharedPreferences',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'last_known_lat': _stalePosition.latitude,
      'last_known_lng': _stalePosition.longitude,
    });
    final navigation = WalkingNavigationProvider();
    addTearDown(navigation.dispose);
    final location = _FixedLocation(
      WalkingLocationAccessResult(
        WalkingLocationAccessStatus.available,
        fix: WalkingLocationFix(
          position: _liveFixPosition,
          accuracyMeters: 8,
          timestamp: DateTime.utc(2026, 12, 18),
        ),
      ),
    );
    await _mount(tester, location, navigation: navigation);
    final context = tester.element(find.byType(MapScreen));
    context.read<MapDeepLinkProvider>().showOnMap(
          const MapShellRequest(
            MapTargetIntent(),
            walking: WalkingNavigationIntent(
              destinationId: 'destination',
              destinationLabel: 'Destination',
              destination: LatLng(46.0574, 14.5070),
            ),
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final prefs = await SharedPreferences.getInstance();
    expect(location.acquireCount, greaterThan(0));
    expect(prefs.getDouble('last_known_lat'), isNull);
    expect(prefs.getDouble('last_known_lng'), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Future<void> expectPromptedFailureClearsStoredCoordinates(
    WidgetTester tester,
    WalkingLocationAccessStatus status,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'last_known_lat': _stalePosition.latitude,
      'last_known_lng': _stalePosition.longitude,
    });
    final location = _FixedLocation(WalkingLocationAccessResult(status));
    await _mount(tester, location);
    final dynamic state = tester.state(find.byType(MapScreen));
    await state.debugGetLocationForTest(promptForPermission: true);
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await SharedPreferences.getInstance();
    expect(location.acquireCount, greaterThan(0));
    expect(prefs.getDouble('last_known_lat'), isNull);
    expect(prefs.getDouble('last_known_lng'), isNull);
    expect(state.debugCurrentPositionForTest, isNull);
    final map = tester.widget<ArtMapView>(find.byType(ArtMapView));
    final context = tester.element(find.byType(MapScreen));
    expect(
      map.initialCenter,
      MapInitialViewport.forLocale(Localizations.localeOf(context))
          .initialCenter,
      reason: 'a prompted location failure must not use a stored coordinate',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('a prompted request without a fix clears stored coordinates',
      (tester) async {
    await expectPromptedFailureClearsStoredCoordinates(
      tester,
      WalkingLocationAccessStatus.liveLocationUnavailable,
    );
  });

  testWidgets('a denied permission clears stored coordinates without moving',
      (tester) async {
    await expectPromptedFailureClearsStoredCoordinates(
      tester,
      WalkingLocationAccessStatus.permissionDenied,
    );
  });

  testWidgets(
      'a fresh map ignores and removes saved coordinates while keeping locale framing',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'last_known_lat': _stalePosition.latitude,
      'last_known_lng': _stalePosition.longitude,
    });
    final location = _FixedLocation(
      WalkingLocationAccessResult(
        WalkingLocationAccessStatus.permissionNotRequested,
      ),
    );
    await _mount(tester, location, autoFollow: true);
    final dynamic state = tester.state(find.byType(MapScreen));
    await state.debugGetLocationForTest();
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await SharedPreferences.getInstance();
    expect(location.acquireCount, greaterThan(0));
    expect(prefs.getDouble('last_known_lat'), isNull);
    expect(prefs.getDouble('last_known_lng'), isNull);
    expect(state.debugCurrentPositionForTest, isNull);
    final map = tester.widget<ArtMapView>(find.byType(ArtMapView));
    final context = tester.element(find.byType(MapScreen));
    final localeViewport = MapInitialViewport.forLocale(
      Localizations.localeOf(context),
    );
    expect(map.initialCenter, localeViewport.initialCenter);
    expect(
      MapInitialViewport.shouldApplyLocaleFallback(
        hasExplicitTarget: false,
        hasWalkingIntent: false,
        autoFollowHasLiveLocation: false,
      ),
      isTrue,
      reason: 'without a live fix, locale framing remains eligible',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
