import 'dart:async';

import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/features/map/controller/map_target_coordinator.dart';
import 'package:art_kubus/features/map/shared/map_initial_viewport.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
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
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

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

/// Answers [result] until the person has given the permission in the
/// settings, then a live fix.
class _GrantedLaterLocation extends Fake implements WalkingLocationApi {
  _GrantedLaterLocation(this.result);

  final WalkingLocationAccessResult result;
  bool granted = false;
  bool askedWhenNotGranted = false;

  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) async {
    if (!granted) {
      askedWhenNotGranted = true;
      return result;
    }
    return WalkingLocationAccessResult(
      WalkingLocationAccessStatus.available,
      fix: WalkingLocationFix(
        position: _liveFixPosition,
        accuracyMeters: 8,
        timestamp: DateTime.utc(2026, 12, 22),
      ),
    );
  }

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      const Stream<WalkingLocationFix>.empty();
}

/// Holds the fix until the test lets it go and counts the streams it fed.
class _HeldLocation extends Fake implements WalkingLocationApi {
  final fix = Completer<WalkingLocationAccessResult>();
  final stream = StreamController<WalkingLocationFix>();

  void answer() => fix.complete(
        WalkingLocationAccessResult(
          WalkingLocationAccessStatus.available,
          fix: WalkingLocationFix(
            position: _liveFixPosition,
            accuracyMeters: 8,
            timestamp: DateTime.now(),
          ),
        ),
      );

  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) =>
      fix.future;

  @override
  Stream<WalkingLocationFix> liveFixes() => stream.stream;
}

class _FailingPreferencesStore extends SharedPreferencesStorePlatform {
  _FailingPreferencesStore({
    Map<String, Object> initialValues = const <String, Object>{},
    Set<String> failRemoveKeys = const <String>{},
    Set<String> returnFalseOnRemoveKeys = const <String>{},
    this.getAllFailuresRemaining = 0,
  })  : values = Map<String, Object>.from(initialValues),
        failRemoveKeysRemaining = Set<String>.from(failRemoveKeys),
        returnFalseOnRemoveKeysRemaining =
            Set<String>.from(returnFalseOnRemoveKeys);

  final Map<String, Object> values;
  final Set<String> failRemoveKeysRemaining;
  final Set<String> returnFalseOnRemoveKeysRemaining;
  final List<String> removeAttempts = <String>[];
  int getAllFailuresRemaining;

  @override
  Future<Map<String, Object>> getAll() async {
    if (getAllFailuresRemaining > 0) {
      getAllFailuresRemaining -= 1;
      throw StateError('simulated preferences read failure');
    }
    return Map<String, Object>.from(values);
  }

  @override
  Future<bool> remove(String key) async {
    removeAttempts.add(key);
    if (failRemoveKeysRemaining.remove(key)) {
      throw StateError('simulated preference removal failure');
    }
    if (returnFalseOnRemoveKeysRemaining.remove(key)) return false;
    values.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    values[key] = value;
    return true;
  }

  @override
  Future<bool> clear() async {
    values.clear();
    return true;
  }
}

_FailingPreferencesStore _installFailingPreferencesStore({
  Set<String> failRemoveKeys = const <String>{},
  Set<String> returnFalseOnRemoveKeys = const <String>{},
  int getAllFailuresRemaining = 0,
}) {
  SharedPreferences.resetStatic();
  final store = _FailingPreferencesStore(
    initialValues: <String, Object>{
      'flutter.last_known_lat': _stalePosition.latitude,
      'flutter.last_known_lng': _stalePosition.longitude,
    },
    failRemoveKeys: failRemoveKeys,
    returnFalseOnRemoveKeys: returnFalseOnRemoveKeys,
    getAllFailuresRemaining: getAllFailuresRemaining,
  );
  SharedPreferencesStorePlatform.instance = store;
  return store;
}

({List<String> messages, void Function() restore}) _captureDebugMessages() {
  final messages = <String>[];
  final previousDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    messages.add(message ?? '');
  };
  return (
    messages: messages,
    restore: () => debugPrint = previousDebugPrint,
  );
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
        ChangeNotifierProvider(create: (_) => AttendanceProvider()),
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

  testWidgets(
      'the AR timer waits for a shown map and is not left behind by a '
      'closed one', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    const permissions =
        MethodChannel('flutter.baseflow.com/permissions/methods');
    final messenger = tester.binding.defaultBinaryMessenger;
    final held = Completer<void>();
    var notices = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'initialize') await held.future;
      if (call.method == 'show') notices += 1;
      return call.method == 'getNotificationAppLaunchDetails' ? null : true;
    });
    // The permission plugin's answer for "granted" is 1.
    messenger.setMockMethodCallHandler(permissions, (_) async => 1);
    final push = PushNotificationService()
      ..permissionGrantedForTesting = true
      ..deviceNotificationEnabledForTesting = () async => true;
    addTearDown(() {
      push
        ..permissionGrantedForTesting = false
        ..deviceNotificationEnabledForTesting = null;
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(permissions, null);
    });
    final marker = ArtMarker(
      id: 'near-marker',
      name: 'Invented mosaic',
      description: '',
      position: _liveFixPosition,
      type: ArtMarkerType.artwork,
      createdAt: DateTime.utc(2026),
      createdBy: 'invented',
    );

    Future<dynamic> mapWithAWorkAtHand() async {
      final location = _FixedLocation(
        WalkingLocationAccessResult(
          WalkingLocationAccessStatus.available,
          fix: WalkingLocationFix(
            position: _liveFixPosition,
            accuracyMeters: 8,
            timestamp: DateTime.now(),
          ),
        ),
      );
      await _mount(tester, location);
      final dynamic state = tester.state(find.byType(MapScreen));
      await state.debugGetLocationForTest();
      state.debugSetLoadedMarkersForTest(<ArtMarker>[marker]);
      await tester.pump();
      return state;
    }

    // Left while the second initializer still waits.
    var state = await mapWithAWorkAtHand();
    final Future<void> late = state.debugInitializeArForTest();
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    held.complete();
    await late;
    await tester.pump(const Duration(seconds: 20));
    state.debugCheckProximityForTest();
    expect(tester.takeException(), isNull);
    expect(notices, 0);

    // Hidden while it starts: nothing runs until the map is back.
    state = await mapWithAWorkAtHand();
    state.debugHandleLifecycleForTest(AppLifecycleState.hidden);
    await state.debugInitializeArForTest();
    await tester.pump(const Duration(seconds: 20));
    expect(notices, 0);
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 11));
    expect(notices, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  Future<void> expectStreamFollowsTheApp(
    WidgetTester tester,
    Widget screen,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final location = _HeldLocation();
    final navigation = WalkingNavigationProvider();
    addTearDown(navigation.dispose);
    // Nobody awaits a close: the stream may never have been listened to.
    addTearDown(() => unawaited(location.stream.close()));
    await tester.pumpWidget(_wrap(
      ChangeNotifierProvider<WalkingNavigationProvider>.value(
        value: navigation,
        child: screen is MapScreen
            ? MapScreen(walkingLocationApi: location, autoFollow: false)
            : DesktopMapScreen(
                walkingLocationApi: location,
                walkingNavigationIntent: const WalkingNavigationIntent(
                  destinationId: 'destination',
                  destinationLabel: 'Destination',
                  destination: LatLng(46.0574, 14.5070),
                ),
              ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    final dynamic state = tester.state(find.byType(screen.runtimeType));
    if (screen is MapScreen) unawaited(state.debugGetLocationForTest());
    await tester.pump();

    state.debugHandleLifecycleForTest(AppLifecycleState.hidden);
    location.answer();
    await tester.pump(const Duration(milliseconds: 100));
    expect(location.stream.hasListener, isTrue);
    expect(location.stream.isPaused, isTrue);

    // The way back, then the whole way there and back: every step pauses, one
    // resume must be enough.
    for (final steps in [
      [AppLifecycleState.inactive, AppLifecycleState.resumed],
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ],
    ]) {
      for (final step in steps) {
        state.debugHandleLifecycleForTest(step);
        await tester.pump(const Duration(milliseconds: 100));
        expect(location.stream.isPaused, step != AppLifecycleState.resumed,
            reason: '$step');
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a phone location stream waits for the shown map and then runs',
      (tester) async {
    await expectStreamFollowsTheApp(tester, const MapScreen());
  });

  testWidgets('a wide walking stream waits for the shown map and then runs',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    await expectStreamFollowsTheApp(tester, const DesktopMapScreen());
  });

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

  testWidgets('a permission denied for good clears stored coordinates',
      (tester) async {
    await expectPromptedFailureClearsStoredCoordinates(
      tester,
      WalkingLocationAccessStatus.permissionDeniedPermanently,
    );
  });

  testWidgets('a location service that is off clears stored coordinates',
      (tester) async {
    await expectPromptedFailureClearsStoredCoordinates(
      tester,
      WalkingLocationAccessStatus.serviceDisabled,
    );
  });

  testWidgets('a permission given after coming back is picked up unasked',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final location = _GrantedLaterLocation(
      const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.permissionDeniedPermanently,
      ),
    );
    await _mount(tester, location);
    final dynamic state = tester.state(find.byType(MapScreen));
    await state.debugGetLocationForTest(promptForPermission: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(location.askedWhenNotGranted, isTrue);
    expect(state.debugCurrentPositionForTest, isNull);

    // To the system settings and back again.
    state.debugHandleLifecycleForTest(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 100));
    location.granted = true;
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 11));

    expect(state.debugCurrentPositionForTest, _liveFixPosition);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'longitude cleanup runs and failure is logged when latitude removal throws',
      (tester) async {
    final capture = _captureDebugMessages();
    try {
      final store = _installFailingPreferencesStore(
        failRemoveKeys: const <String>{'flutter.last_known_lat'},
      );
      final location = _FixedLocation(
        const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionNotRequested,
        ),
      );
      await _mount(tester, location);
      final dynamic state = tester.state(find.byType(MapScreen));
      await state.debugGetLocationForTest();

      expect(location.acquireCount, 1);
      expect(
        store.removeAttempts,
        containsAll(
          <String>['flutter.last_known_lat', 'flutter.last_known_lng'],
        ),
      );
      expect(store.values, contains('flutter.last_known_lat'));
      expect(store.values, isNot(contains('flutter.last_known_lng')));
      final cleanupMessages = capture.messages
          .where((message) => message.contains('legacy location'));
      expect(cleanupMessages, isNotEmpty);
      expect(
        capture.messages.every(
          (message) =>
              !message.contains('48.2082') && !message.contains('16.3738'),
        ),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      capture.restore();
    }
  });

  testWidgets(
      'false removal is logged, tries the other key, and retries on next start',
      (tester) async {
    final capture = _captureDebugMessages();
    try {
      final store = _installFailingPreferencesStore(
        returnFalseOnRemoveKeys: const <String>{'flutter.last_known_lat'},
      );
      final location = _FixedLocation(
        const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionNotRequested,
        ),
      );

      await _mount(tester, location);
      dynamic state = tester.state(find.byType(MapScreen));
      await state.debugGetLocationForTest();

      expect(
        store.removeAttempts,
        containsAll(
          <String>['flutter.last_known_lat', 'flutter.last_known_lng'],
        ),
      );
      expect(store.values, contains('flutter.last_known_lat'));
      expect(store.values, isNot(contains('flutter.last_known_lng')));
      final cleanupMessages = capture.messages
          .where((message) => message.contains('legacy location'));
      expect(cleanupMessages, isNotEmpty);
      expect(
        capture.messages.every(
          (message) =>
              !message.contains('48.2082') && !message.contains('16.3738'),
        ),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox.shrink());

      await _mount(tester, location);
      state = tester.state(find.byType(MapScreen));
      await state.debugGetLocationForTest();

      expect(store.values, isNot(contains('flutter.last_known_lat')));
      expect(store.values, isNot(contains('flutter.last_known_lng')));
      expect(
        store.removeAttempts.where((key) => key == 'flutter.last_known_lat'),
        hasLength(2),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      capture.restore();
    }
  });

  testWidgets('a preferences load failure is logged and location still runs',
      (tester) async {
    final capture = _captureDebugMessages();
    try {
      final store = _installFailingPreferencesStore(getAllFailuresRemaining: 1);
      final location = _FixedLocation(
        const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionNotRequested,
        ),
      );
      await _mount(tester, location);
      final dynamic state = tester.state(find.byType(MapScreen));
      await state.debugGetLocationForTest();

      expect(location.acquireCount, 1);
      expect(store.getAllFailuresRemaining, 0);
      expect(
        capture.messages
            .where((message) => message.contains('legacy location')),
        isNotEmpty,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      capture.restore();
    }
  });

  testWidgets(
      'a later map start retries legacy-key cleanup after a failed removal',
      (tester) async {
    final capture = _captureDebugMessages();
    try {
      final store = _installFailingPreferencesStore(
        failRemoveKeys: const <String>{'flutter.last_known_lat'},
      );
      final location = _FixedLocation(
        const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionNotRequested,
        ),
      );

      await _mount(tester, location);
      dynamic state = tester.state(find.byType(MapScreen));
      await state.debugGetLocationForTest();
      expect(store.values, contains('flutter.last_known_lat'));
      await tester.pumpWidget(const SizedBox.shrink());

      await _mount(tester, location);
      state = tester.state(find.byType(MapScreen));
      await state.debugGetLocationForTest();

      expect(store.values, isNot(contains('flutter.last_known_lat')));
      expect(store.values, isNot(contains('flutter.last_known_lng')));
      expect(
        capture.messages
            .where((message) => message.contains('legacy location')),
        isNotEmpty,
        reason: 'the first failure must be reported before a later retry',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      capture.restore();
    }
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

  testWidgets(
      'at a work the phone map says so when it is chosen, and keeps saying so',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final location = _FixedLocation(
      WalkingLocationAccessResult(
        WalkingLocationAccessStatus.available,
        fix: WalkingLocationFix(
          position: _liveFixPosition,
          accuracyMeters: 8,
          timestamp: DateTime.now(),
        ),
      ),
    );
    await _mount(tester, location);
    final dynamic state = tester.state(find.byType(MapScreen));
    await state.debugGetLocationForTest();
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.debugCurrentPositionForTest, _liveFixPosition);

    final marker = ArtMarker(
      id: 'near-marker',
      name: 'Invented mosaic',
      description: '',
      position: _liveFixPosition,
      type: ArtMarkerType.artwork,
      createdAt: DateTime.utc(2026),
      createdBy: 'invented',
    );
    state.debugSetLoadedMarkersForTest(<ArtMarker>[marker]);
    await tester.pump();
    final attendance =
        tester.element(find.byType(MapScreen)).read<AttendanceProvider>();
    expect(attendance.stateFor(marker.id).canAttemptConfirm, isFalse);

    state.debugSelectMarkerForTest(marker);
    await tester.pump();
    expect(attendance.stateFor(marker.id).canAttemptConfirm, isTrue,
        reason: 'the page opened from the card offers the visit at once');
    expect(attendance.proximityFor(marker.id)?.markerPosition, marker.position);

    state.debugCheckProximityForTest();
    final first = attendance.proximityFor(marker.id);
    state.debugCheckProximityForTest();
    expect(attendance.proximityFor(marker.id), isNot(same(first)),
        reason: 'the notice comes once, nearness is refreshed every time');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
