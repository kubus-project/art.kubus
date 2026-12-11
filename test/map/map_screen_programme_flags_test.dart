// Runs in the plain VM suite: both map screens mount without a platform map
// view, so the screen wiring (programme tracker -> decorator -> visible
// markers) has a test that CI and a developer machine can both run.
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
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;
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

    // One failed read keeps the flags, a second in a row clears them.
    state.debugApplyProgrammeVenuesForTest(<PublicVenueProjection>[
      _venue([_event(1)]),
    ]);
    state.debugRecordProgrammeFailureForTest();
    expect(state.debugMarkerFlagKeysForTest, <String, String>{
      _venueMarkerId: 'e',
    });
    state.debugRecordProgrammeFailureForTest();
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
}
