// Runs in the plain VM suite: both map screens mount without a platform map
// view, so the screen wiring (programme tracker -> decorator -> visible
// markers) has a test that CI and a developer machine can both run.
import 'dart:async';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/features/map/controller/map_target_coordinator.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/features/map/nearby/public_programme_viewport_loader.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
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
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:provider/provider.dart';

class _DelayedLocation extends Fake implements WalkingLocationApi {
  final pending = Completer<WalkingLocationAccessResult>();
  int prompts = 0;
  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) async {
    if (!requestPermission) {
      return const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionNotRequested);
    }
    prompts++;
    return pending.future;
  }

  @override
  Stream<WalkingLocationFix> liveFixes() => const Stream.empty();
}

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

const _institutionId = '0349804d-9f7c-4ed9-8089-6597d56ed972';
const _venueMarkerId = '2426988a-d8d3-46bc-a299-c5d3eeb4dab2';

String _uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

PublicVenueProjection _venue(List<Map<String, Object?>> items) {
  final venue = PublicVenueProjection.fromJson(
    <String, Object?>{
      'markerId': _venueMarkerId,
      'institutionId': _institutionId,
      'name': 'Synthetic venue',
      'lat': 46.0569,
      'lng': 14.5058,
      'items': items,
    },
    expectedInstitutionId: _institutionId,
  );
  if (venue == null) throw StateError('fixture venue was rejected');
  return venue;
}

// A flag means happening now, so the fixtures are relative to the real clock:
// an event that began a minute ago and an exhibition that opened last week.
Map<String, Object?> _event(int n) => <String, Object?>{
      'id': _uuid(n),
      'type': 'event',
      'title': 'Event $n',
      'startsAt': DateTime.now()
          .subtract(const Duration(minutes: 1))
          .toUtc()
          .toIso8601String(),
      'endsAt': DateTime.now()
          .add(const Duration(hours: 2))
          .toUtc()
          .toIso8601String(),
      'scheduleStatus': 'scheduled',
    };

Map<String, Object?> _exhibition(int n) => <String, Object?>{
      'id': _uuid(n),
      'type': 'exhibition',
      'title': 'Exhibition $n',
      'startsOn': DateTime.now()
          .subtract(const Duration(days: 7))
          .toIso8601String()
          .substring(0, 10),
      'endsOn': '2099-01-07',
      'scheduleStatus': 'scheduled',
    };

final _venueMarker = ArtMarker(
  id: _venueMarkerId,
  name: 'Synthetic venue',
  description: '',
  position: const ll.LatLng(46.0569, 14.5058),
  type: ArtMarkerType.institution,
  createdAt: DateTime.utc(2026, 12, 11),
  createdBy: 'synthetic-test',
  metadata: const <String, dynamic>{
    'subjectType': 'institution',
    'subjectId': _institutionId,
  },
);

void main() {
  // The record reads load the stored session first; without a mock the secure
  // storage plugin never answers in a widget test.
  setUp(() {
    // A store of its own: a read left in an earlier test's fake clock would
    // never finish in this one.
    BackendApiService().resetCredentialStoreForTesting();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  Future<void> verifyFlags(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    expect(state.debugMarkerSourceInputIdsForTest, <String>[_venueMarkerId]);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: '',
    });

    // A venue with programme adds no marker: its institution marker is flagged.
    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([for (var i = 1; i <= 9; i++) _event(i), _exhibition(20)]),
    ]);
    expect(state.debugMarkerSourceInputIdsForTest, <String>[_venueMarkerId]);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'xe',
    });

    // A refresh with only events leaves the exhibition flag off.
    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(1)]),
    ]);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });

    // A venue whose programme is only withdrawn gets no flag.
    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(1)..['scheduleStatus'] = 'withdrawn']),
    ]);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: '',
    });

    // A failed read keeps the flags, and so does a second one in a row (the
    // loader's own retry); only the cycle running out clears them.
    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(1)]),
    ]);
    state.debugRecordProgrammeFailureForTest();
    state.debugRecordProgrammeFailureForTest();
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    await tester.pump(const Duration(minutes: 5, seconds: 1));
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: '',
    });

    // A read without the venue removes the flag and nothing else.
    state.debugApplyProgrammeVenuesForTest(const <PublicVenueProjection>[]);
    expect(state.debugMarkerSourceInputIdsForTest, <String>[_venueMarkerId]);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: '',
    });

    await tester.pumpWidget(const SizedBox.shrink());
  }

  const viewport = GeoBounds(south: 45.9, west: 14.3, north: 46.2, east: 14.7);
  const elsewhere = GeoBounds(south: 47, west: 16, north: 47.3, east: 16.4);
  const farther = GeoBounds(south: 48, west: 17, north: 48.3, east: 17.4);

  // The real path: the camera settles, the screen schedules its read, the
  // read reaches the flags; and the screen leaves nothing running behind it.
  Future<void> verifyReadPath(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    final requested = <GeoBounds>[];
    var failing = false;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      requested.add(bounds);
      if (failing) throw StateError('offline');
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    state.debugVisibleBoundsForTest = viewport;

    // One idle makes exactly one read, after the debounce, and it flags.
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 300));
    expect(requested, isEmpty, reason: 'still inside the debounce window');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(requested, hasLength(1));
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });

    // A burst of idles is one read; one inside the area read already is none.
    state.debugVisibleBoundsForTest = elsewhere;
    for (var i = 0; i < 4; i++) {
      state.debugHandleCameraIdleForTest();
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(requested, hasLength(2));
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    expect(requested, hasLength(2), reason: 'the area is already covered');

    // Failed reads keep the flags for one cycle after the first, however many
    // follow; then they go.
    failing = true;
    state.debugVisibleBoundsForTest = farther;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    expect(requested, hasLength(3));
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    expect(requested, hasLength(4));
    expect(
        state.debugMarkerFlagKeysForTest,
        <String, String>{
          _venueMarkerId: 'e',
        },
        reason: 'a second failure does not blank the map');
    await tester.pump(const Duration(minutes: 5));
    expect(
        state.debugMarkerFlagKeysForTest,
        <String, String>{
          _venueMarkerId: '',
        },
        reason: 'one cycle after the first failure');

    // A good read flags again, and a read still waiting when the screen goes
    // leaves no timer behind (the framework fails the test on one).
    failing = false;
    state.debugVisibleBoundsForTest = elsewhere;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    state.debugVisibleBoundsForTest = farther;
    state.debugHandleCameraIdleForTest();
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // A read that failed is tried again by itself, with no camera move.
  Future<void> verifyRetry(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    var reads = 0;
    var failing = true;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      reads += 1;
      if (failing) throw StateError('offline');
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    expect(reads, 1);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: '',
    });
    failing = false;
    await tester.pump(const Duration(seconds: 14));
    expect(reads, 1, reason: 'not before 15 s');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(reads, 2, reason: 'the camera never moved, the read came back');
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // Zooming in from a view the read refuses (wider than its limits) must still
  // read the place zoomed in to.
  Future<void> verifyWideThenCity(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    final requested = <GeoBounds>[];
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      requested.add(bounds);
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };

    state.debugVisibleBoundsForTest =
        const GeoBounds(south: 35, west: -10, north: 60, east: 30);
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(requested, isEmpty, reason: 'the read would be refused: no request');
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: '',
    });

    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(requested, hasLength(1),
        reason: 'the city inside the wide view is read');
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // The programme venues only matter to the nearby panel, so a settled read
  // rebuilds the screen only while that panel is up.
  Future<void> verifyRebuilds(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    await tester.pumpWidget(_wrapWithProviders(
      child: ValueListenableBuilder<bool>(
        valueListenable: visible,
        child: mapScreen,
        builder: (_, active, child) =>
            TickerMode(enabled: active, child: child!),
      ),
      size: size,
    ));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    // The test font is wider than the real one, so the panel's header row
    // overflows here (a layout detail of the panel, not what this test is
    // about). Only that report is let through; anything else still fails.
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      onError?.call(details);
    };
    addTearDown(() => FlutterError.onError = onError);
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async =>
            <PublicVenueProjection>[
              _venue([_event(1)]),
            ];

    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(state.debugProgrammeVenuesForTest, hasLength(1),
        reason: 'the read arrived');
    expect(state.debugProgrammeVenuesRebuildsForTest, 0,
        reason: 'no panel is up: nothing to rebuild');

    state.debugOpenNearbyPanelForTest();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final before = state.debugProgrammeVenuesRebuildsForTest as int;
    state.debugVisibleBoundsForTest = elsewhere;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(state.debugProgrammeVenuesForTest, hasLength(1));
    expect(state.debugProgrammeVenuesRebuildsForTest, greaterThan(before),
        reason: 'the panel is up: it shows the read');
    if (screenType == DesktopMapScreen) {
      final route = ModalRoute.of(tester.element(find.byType(screenType)))!;
      expect(route.popDisposition, RoutePopDisposition.doNotPop,
          reason: 'the visible map handles Back for its active panel');
      visible.value = false;
      await tester.pump();
      expect(route.popDisposition, isNot(RoutePopDisposition.doNotPop),
          reason: 'the hidden map must yield Back to the foreground page');
    }
    FlutterError.onError = onError;
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // Timers do not run while an app is suspended; on resume the flags catch up
  // with the clock. The event below ends two seconds after it is read, the
  // test lets that pass on the real clock while the fake timers stand still.
  Future<void> verifyResume(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    // Real time passes in this test, so the compass stream the screen opens
    // gets its (empty) answer instead of a missing plugin.
    const compass = MethodChannel('hemanthraj/flutter_compass');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(compass, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(compass, null));
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    final shortEvent = _event(1)
      ..['endsAt'] = DateTime.now()
          .add(const Duration(seconds: 2))
          .toUtc()
          .toIso8601String();
    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([shortEvent]),
    ]);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2500)),
    );
    expect(
        state.debugMarkerFlagKeysForTest,
        <String, String>{
          _venueMarkerId: 'e',
        },
        reason: 'no timer has run: the app was suspended');
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump();
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: '',
    });
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // The reads ran out and the flags went: the screen reads again by itself,
  // with no camera move and no resume.
  Future<void> verifyExpiryReads(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    var reads = 0;
    var failing = false;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      reads += 1;
      if (failing) throw StateError('offline');
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });

    // The camera moves out of the read area while offline, then rests.
    failing = true;
    state.debugVisibleBoundsForTest = farther;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    expect(reads, 2);
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 60));
    expect(reads, 4, reason: 'the two retries ran and failed');
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });

    // Back online. Nothing touches the map; the cycle runs out and the read
    // that follows brings the flag back.
    failing = false;
    await tester.pump(const Duration(minutes: 3, seconds: 45));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 5, reason: 'one read when the flags were cleared');
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // Coming back to an app that never completed a read reads the viewport.
  Future<void> verifyResumeReads(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    var reads = 0;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      reads += 1;
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1, reason: 'no read had been made: resume makes one');
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1, reason: 'a fresh read is not read again');
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // An area already read is read again on resume only when that read is older
  // than the tracker's interval: a programme published meanwhile must show.
  Future<void> verifyResumeRereads(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    var reads = 0;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      reads += 1;
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    // The timers stand still in a widget test; the clock the flags read does
    // not, so the time the app spent suspended is put on it.
    var suspended = Duration.zero;
    state.debugProgrammeClockForTest = () => DateTime.now().add(suspended);
    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1);

    suspended = const Duration(minutes: 1);
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1, reason: 'a read one minute old is not read again');

    suspended = const Duration(minutes: 6);
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 2,
        reason: 'the area was read, but long ago: it is read once more');
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // A programme that is flagged on its institution has no marker of its own.
  Future<void> verifyProgrammeMarkerHidden(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    final eventMarker = ArtMarker(
      id: 'event-marker',
      name: 'Event marker',
      description: '',
      position: const ll.LatLng(46.0569, 14.5058),
      type: ArtMarkerType.event,
      createdAt: DateTime.utc(2026, 12, 11),
      createdBy: 'synthetic-test',
      metadata: <String, dynamic>{'subjectId': _uuid(1)},
    );
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker, eventMarker]);
    expect(state.debugMarkerSourceInputIdsForTest, contains('event-marker'));

    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(1)]),
    ]);
    expect(state.debugMarkerSourceInputIdsForTest, <String>[_venueMarkerId],
        reason: 'the event shows as a flag on its institution');

    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(2)]),
    ]);
    expect(state.debugMarkerSourceInputIdsForTest, contains('event-marker'),
        reason: 'a programme that is not the one at the institution stays');
    await tester.pumpWidget(const SizedBox.shrink());
  }

  ArtMarker programmeEventMarker() => ArtMarker(
        id: 'event-marker',
        name: 'Event marker',
        description: '',
        position: const ll.LatLng(46.0569, 14.5058),
        type: ArtMarkerType.event,
        createdAt: DateTime.utc(2026, 12, 11),
        createdBy: 'synthetic-test',
        metadata: <String, dynamic>{'subjectId': _uuid(1)},
      );

  // The marker the user has open is never taken off the map for a flag: the
  // screen passes the selection to the decorator (keepIds).
  Future<void> verifySelectedProgrammeMarkerStays(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    final eventMarker = programmeEventMarker();
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker, eventMarker]);
    state.kubusMapController.selectMarker(eventMarker);
    expect(state.kubusMapController.selectedMarkerId, 'event-marker');

    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(1)]),
    ]);
    expect(state.debugMarkerSourceInputIdsForTest, contains('event-marker'),
        reason: 'the selected programme marker is not taken from under the '
            'open card');
    expect(state.debugMarkerSourceInputIdsForTest, contains(_venueMarkerId));
    // The selection's pressed-feedback timer runs out before teardown.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // A programme marker is left out for a flag only when the flag is drawn: with
  // the institutions layer off the host marker is filtered away, so the event
  // marker has to stay.
  Future<void> verifyProgrammeMarkerStaysWhenHostFiltered(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(
        <ArtMarker>[_venueMarker, programmeEventMarker()]);
    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(1)]),
    ]);
    expect(state.debugMarkerSourceInputIdsForTest, <String>[_venueMarkerId],
        reason: 'host drawn: the programme shows as its flag');

    state.debugSetFilterStateForTest(KubusMapFilterState(
      visibleContentLayers: <ArtMarkerType>{ArtMarkerType.event},
    ));
    expect(state.debugMarkerSourceInputIdsForTest, <String>['event-marker'],
        reason: 'the host marker is filtered away, so no flag can be seen: '
            'the programme keeps its own marker');

    state.debugSetFilterStateForTest(KubusMapFilterState.defaults());
    expect(state.debugMarkerSourceInputIdsForTest, <String>[_venueMarkerId],
        reason: 'with the host drawn again the flag replaces the marker');
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // A hidden map (app in the background, or a route over it) does no
  // programme work: an idle schedules nothing, a failed read is not retried,
  // and the flags tracker does not tick. Visible again, the viewport is read
  // once and the flags are recomputed.
  Future<void> verifyHiddenMapIsQuiet(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    var reads = 0;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      reads += 1;
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    var ahead = Duration.zero;
    state.debugProgrammeClockForTest = () => DateTime.now().add(ahead);
    state.debugVisibleBoundsForTest = viewport;

    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1);
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });

    // An idle that is waiting when the map is hidden never reads.
    state.debugVisibleBoundsForTest = elsewhere;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 100));
    state.debugHandleLifecycleForTest(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1, reason: 'the waiting idle was cancelled');

    // An idle that arrives while it is hidden reads nothing either.
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1, reason: 'a hidden map schedules no read');

    // The clock moves on and the tracker's own timers would run out: nothing
    // is recomputed or redrawn while hidden.
    ahead = const Duration(hours: 3);
    await tester.pump(const Duration(minutes: 6));
    expect(reads, 1);
    expect(
        state.debugMarkerFlagKeysForTest,
        <String, String>{
          _venueMarkerId: 'e',
        },
        reason: 'the tracker does not tick while hidden');

    // Visible again: the flags catch up at once, and the viewport is read
    // once (the resume refresh and the resume itself are one read).
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    expect(
        state.debugMarkerFlagKeysForTest,
        <String, String>{
          _venueMarkerId: '',
        },
        reason: 'the flags are recomputed on return');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 2, reason: 'exactly one read on return');
    await tester.pump(const Duration(seconds: 90));
    expect(reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  }

  // The retries of a failed read do not run behind another screen.
  Future<void> verifyHiddenMapDoesNotRetry(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    var reads = 0;
    var failing = true;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      reads += 1;
      if (failing) throw StateError('offline');
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    state.debugVisibleBoundsForTest = viewport;

    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1, reason: 'the first read failed; a retry is waiting');

    state.debugHandleLifecycleForTest(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 60));
    await tester.pump(const Duration(minutes: 5));
    expect(reads, 1, reason: 'no retry while hidden');

    failing = false;
    state.debugHandleLifecycleForTest(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 2, reason: 'one read on return');
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('a late walking fix cannot reach a newer phone map destination',
      (tester) async {
    const size = Size(420, 820);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final location = _DelayedLocation();
    final navigation = WalkingNavigationProvider();
    addTearDown(navigation.dispose);
    await tester.pumpWidget(_wrapWithProviders(
      size: size,
      child: ChangeNotifierProvider.value(
        value: navigation,
        child: MapScreen(
          initialCenter: const ll.LatLng(46.0569, 14.5058),
          autoFollow: false,
          walkingLocationApi: location,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    final context = tester.element(find.byType(MapScreen));
    final requests = context.read<MapDeepLinkProvider>();
    requests.showOnMap(MapShellRequest(const MapTargetIntent(),
        walking: WalkingNavigationIntent(
          destinationId: 'first',
          destinationLabel: 'Museum',
          destination: const ll.LatLng(48.2, 16.35),
        )));
    await tester.pump();
    await tester.pump();
    expect(location.prompts, 1);
    expect(navigation.isVisible, isTrue);
    requests.showOnMap(const MapShellRequest(
      MapTargetIntent(preferredPosition: ll.LatLng(48.21, 16.36)),
    ));
    await tester.pump();
    await tester.pump();
    expect(navigation.isVisible, isFalse);
    location.pending.complete(WalkingLocationAccessResult(
      WalkingLocationAccessStatus.available,
      fix: WalkingLocationFix(
        position: const ll.LatLng(48.22, 16.38),
        accuracyMeters: 12,
        timestamp: DateTime.now(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('last_known_lat'), isNull);
    expect(navigation.isVisible, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  const mobileScreen = MapScreen(
    initialCenter: ll.LatLng(46.0569, 14.5058),
    initialZoom: 16,
    autoFollow: false,
  );
  const desktopScreen = DesktopMapScreen(
    initialCenter: ll.LatLng(46.0569, 14.5058),
    initialZoom: 16,
    autoFollow: false,
  );

  testWidgets('mobile: a settled camera reads, flags, and cleans up',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyReadPath(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: a settled camera reads, flags, and cleans up',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyReadPath(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: zooming in from a view too wide to read reads',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyWideThenCity(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: zooming in from a view too wide to read reads',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyWideThenCity(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: a read rebuilds the screen only with the panel up',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyRebuilds(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: a read rebuilds the screen only with the panel up',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyRebuilds(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: a failed read comes back by itself', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyRetry(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: a failed read comes back by itself', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyRetry(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: resuming the app recomputes the flags', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyResume(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: resuming the app recomputes the flags', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyResume(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile map flags the institution marker, adds no marker',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyFlags(
      tester,
      mapScreen: const MapScreen(
        initialCenter: ll.LatLng(46.0569, 14.5058),
        initialZoom: 16,
        autoFollow: false,
      ),
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop map flags the institution marker, adds no marker',
      (tester) async {
    await verifyFlags(
      tester,
      mapScreen: const DesktopMapScreen(
        initialCenter: ll.LatLng(46.0569, 14.5058),
        initialZoom: 16,
        autoFollow: false,
      ),
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets(
      'mobile: when the flags are cleared after failed reads the screen reads again',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyExpiryReads(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets(
      'desktop: when the flags are cleared after failed reads the screen reads again',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyExpiryReads(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: resuming with no read made reads the viewport',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyResumeReads(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: resuming with no read made reads the viewport',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyResumeReads(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: resuming after a long time rereads an area already read',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyResumeRereads(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets(
      'desktop: resuming after a long time rereads an area already read',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyResumeRereads(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets(
      'mobile: a programme flagged on its institution has no marker of its own',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyProgrammeMarkerHidden(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets(
      'desktop: a programme flagged on its institution has no marker of its own',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyProgrammeMarkerHidden(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: a selected programme marker stays on the map',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifySelectedProgrammeMarkerStays(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: a selected programme marker stays on the map',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifySelectedProgrammeMarkerStays(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets(
      'mobile: a programme marker stays when its institution is filtered away',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyProgrammeMarkerStaysWhenHostFiltered(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets(
      'desktop: a programme marker stays when its institution is filtered away',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyProgrammeMarkerStaysWhenHostFiltered(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: a hidden map reads and ticks nothing', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyHiddenMapIsQuiet(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: a hidden map reads and ticks nothing', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyHiddenMapIsQuiet(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  testWidgets('mobile: a hidden map does not retry a failed read',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 820);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyHiddenMapDoesNotRetry(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: const Size(420, 820),
    );
  });

  testWidgets('desktop: a hidden map does not retry a failed read',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    await verifyHiddenMapDoesNotRetry(
      tester,
      mapScreen: desktopScreen,
      screenType: DesktopMapScreen,
      size: const Size(1280, 900),
    );
  });

  // The map stays mounted while hidden by a pushed route, another tab or a
  // hidden browser tab. Only the screens' own resume schedules the read on
  // return here (no lifecycle `resumed` is involved for route and tab).
  Future<void> verifyReturn(
    WidgetTester tester, {
    required Widget mapScreen,
    required Type screenType,
    required Size size,
    required void Function(dynamic state) hide,
    required void Function(dynamic state) show,
  }) async {
    await tester.pumpWidget(_wrapWithProviders(child: mapScreen, size: size));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final dynamic state = tester.state(find.byType(screenType));
    state.debugSetLoadedMarkersForTest(<ArtMarker>[_venueMarker]);
    var reads = 0;
    state.debugProgrammeFetchForTest =
        (GeoBounds bounds, ProgrammeReadControl read) async {
      reads += 1;
      return <PublicVenueProjection>[
        _venue([_event(1)]),
      ];
    };
    var ahead = Duration.zero;
    state.debugProgrammeClockForTest = () => DateTime.now().add(ahead);
    state.debugVisibleBoundsForTest = viewport;
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 1);

    // An idle is waiting when the map is hidden: it never reads.
    state.debugHandleCameraIdleForTest();
    await tester.pump(const Duration(milliseconds: 100));
    hide(state);
    await tester.pump(const Duration(milliseconds: 500));
    ahead = const Duration(hours: 3);
    await tester.pump(const Duration(minutes: 6));
    expect(reads, 1, reason: 'hidden: nothing is read');
    expect(
        state.debugMarkerFlagKeysForTest,
        <String, String>{
          _venueMarkerId: 'e',
        },
        reason: 'hidden: the tracker does not tick');

    show(state);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(reads, 2, reason: 'exactly one read on return');
    expect(
        state.debugMarkerFlagKeysForTest,
        <String, String>{
          _venueMarkerId: '',
        },
        reason: 'the flags are recomputed on return');
    await tester.pump(const Duration(seconds: 90));
    expect(reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  }

  for (final isDesktop in <bool>[false, true]) {
    final name = isDesktop ? 'desktop' : 'mobile';
    final size = isDesktop ? const Size(1280, 900) : const Size(420, 820);
    final screen = isDesktop ? desktopScreen : mobileScreen;
    final type = isDesktop ? DesktopMapScreen : MapScreen;

    testWidgets('$name: a route over the map pauses and resumes programme work',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      await verifyReturn(
        tester,
        mapScreen: screen,
        screenType: type,
        size: size,
        hide: (dynamic state) => state.didPushNext(),
        show: (dynamic state) => state.didPopNext(),
      );
    });

    testWidgets('$name: a hidden browser tab pauses and resumes programme work',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      await verifyReturn(
        tester,
        mapScreen: screen,
        screenType: type,
        size: size,
        hide: (dynamic state) =>
            state.debugHandleLifecycleForTest(AppLifecycleState.hidden),
        show: (dynamic state) =>
            state.debugHandleLifecycleForTest(AppLifecycleState.resumed),
      );
    });
  }

  testWidgets('mobile: another tab pauses and resumes programme work',
      (tester) async {
    const size = Size(420, 820);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    void switchTab(int index) => Provider.of<MainTabProvider>(
          tester.element(find.byType(MapScreen)),
          listen: false,
        ).setIndex(index);
    await verifyReturn(
      tester,
      mapScreen: mobileScreen,
      screenType: MapScreen,
      size: size,
      hide: (dynamic state) => switchTab(1),
      show: (dynamic state) => switchTab(0),
    );
  });
}
