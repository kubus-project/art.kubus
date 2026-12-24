import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/analytics/analytics_entity_registry.dart';
import 'package:art_kubus/features/analytics/analytics_metric_registry.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/account_verification.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio_create_screen.dart';
import 'package:art_kubus/widgets/community/contextual_contribution_card.dart';
import 'package:art_kubus/widgets/map/map_world_chrome.dart';
import 'package:art_kubus/widgets/support/support_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';

/// Controls a store build (`KUBUS_WEB3_ENABLED=false`) does not offer, and the
/// web build keeps. Every expectation runs under both defines.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Home asks for donations on the web only', (tester) async {
    final errors = await pumpProductSurface(tester,
        child: const HomeScreen(), size: const Size(390, 9000));
    expect(find.byType(SupportSectionCard, skipOffstage: false),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
    expect(find.textContaining('Ko-fi', skipOffstage: false),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
    expect(errors, isEmpty);
  });

  // The server takes marker writes and claims from wallet-signed sessions only
  // (POST /api/art-markers: requireWalletSignedToken), and a store build has no
  // signer.
  test('a street art claim is offered only where it can be signed', () {
    final marker = ArtMarker(
      id: 'm1',
      name: 'Wall',
      description: '',
      position: const LatLng(46.05, 14.5),
      type: ArtMarkerType.streetArt,
      createdAt: DateTime(2026),
      createdBy: 'someone',
      isPublic: true,
    );
    expect(KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker),
        AppConfig.web3Enabled);
  });

  test('"document street art" is offered only where a place can be saved', () {
    expect(
      resolveContributionCardAction(
        signedIn: true,
        artistStatus: ArtistVerificationStatus.notApplied,
        institutionAccess: InstitutionAccessStatus.none,
        hasWallet: true,
        persona: UserPersona.lover,
        streetArtEnabled: true,
        exhibitionsEnabled: true,
      ),
      AppConfig.web3Enabled ? ContributionCardAction.document : null,
    );
  });

  test('token amounts are reported on the web only', () {
    expect(AnalyticsMetricRegistry.byId('achievementTokensTotal') != null,
        AppConfig.web3Enabled);
    expect(
        AnalyticsMetricRegistry.forEntity(AnalyticsEntityType.user)
            .any((m) => m.format == AnalyticsMetricFormat.kub8),
        AppConfig.web3Enabled);
  });

  testWidgets('the studio offers marker management on the web only',
      (tester) async {
    final errors = await pumpProductSurface(tester,
        child: Scaffold(body: ArtistStudioCreateScreen()),
        size: const Size(390, 2000),
        signedInProfile: qaOwner());
    final title = lookupAppLocalizations(const Locale('en')).manageMarkersTitle;
    expect(find.text(title, skipOffstage: false),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
    expect(errors, isEmpty);
  });

  testWidgets('the map world marker square exists only when writes are enabled',
      (tester) async {
    var createCalls = 0;
    final controller = KubusMapController(
      ids: const KubusMapControllerIds(
        layers: MapLayersIds(
          markerSourceId: 'kubus_markers',
          markerLayerId: 'kubus_marker_layer',
          markerHitboxLayerId: 'kubus_marker_hitbox_layer',
          markerHitboxImageId: 'kubus_hitbox_square_transparent',
          markerDotLayerId: 'kubus_marker_dot_layer',
          markerPulseLayerId: 'kubus_marker_pulse_layer',
          cubeLayerId: 'kubus_marker_cubes_layer',
          cubeIconLayerId: 'kubus_marker_cubes_icon_layer',
          locationSourceId: 'kubus_user_location',
          locationLayerId: 'kubus_user_location_layer',
        ),
      ),
      debugTracing: false,
      tapConfig: const KubusMapTapConfig(),
      distance: const Distance(),
    );
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MapWorldTools(
          controller: controller,
          locate: () {},
          create: () => createCalls++,
          filters: () {},
          more: () {},
        ),
      ),
    ));

    final addMarker = find.byTooltip(
      lookupAppLocalizations(const Locale('en')).mapAddMapMarkerTooltip,
    );
    expect(
      addMarker,
      AppConfig.markerWritesEnabled ? findsOneWidget : findsNothing,
    );
    if (AppConfig.markerWritesEnabled) {
      await tester.tap(addMarker);
      expect(createCalls, 1);
    } else {
      expect(createCalls, 0);
    }
  });

  testWidgets('the AR settings marker action is absent when writes are off',
      (tester) async {
    var createCalls = 0;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ArCreateArtworkLocationMarkerAction(
          onPressed: () => createCalls++,
        ),
      ),
    ));

    final createMarker = find.text(
      lookupAppLocalizations(const Locale('en'))
          .arCreateArtworkLocationMarkerTitle,
    );
    expect(
      createMarker,
      AppConfig.markerWritesEnabled ? findsOneWidget : findsNothing,
    );
    if (AppConfig.markerWritesEnabled) {
      await tester.tap(createMarker);
      expect(createCalls, 1);
    } else {
      expect(createCalls, 0);
    }
  });
}
