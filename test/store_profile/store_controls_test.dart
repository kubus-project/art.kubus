import 'dart:math' as math;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/analytics/analytics_entity_registry.dart';
import 'package:art_kubus/features/analytics/analytics_metric_registry.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/account_verification.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/map_markers/manage_markers_screen.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/widgets/community/contextual_contribution_card.dart';
import 'package:art_kubus/widgets/support/support_section.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/widgets/map/controls/kubus_map_primary_controls.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/verification_fixtures.dart';

class _DeniedLocation extends Fake implements WalkingLocationApi {
  @override
  Future<WalkingLocationAccessResult> acquireLiveFix({
    required bool requestPermission,
  }) async =>
      const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.permissionDenied,
      );

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      const Stream<WalkingLocationFix>.empty();
}

String _renderedCopy(WidgetTester tester) {
  final values = <String>[];
  for (final widget in tester.widgetList<Text>(find.byType(Text))) {
    final value = widget.data ?? widget.textSpan?.toPlainText();
    if (value != null && value.isNotEmpty) values.add(value);
  }
  for (final widget in tester.widgetList<RichText>(find.byType(RichText))) {
    values.add(widget.text.toPlainText());
  }
  for (final widget in tester.widgetList<Tooltip>(find.byType(Tooltip))) {
    final message = widget.message;
    if (message != null && message.isNotEmpty) values.add(message);
  }
  for (final widget in tester.widgetList<Semantics>(find.byType(Semantics))) {
    final label = widget.properties.label;
    if (label != null && label.isNotEmpty) values.add(label);
  }
  return values.join('\n').toLowerCase();
}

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
        AnalyticsMetricRegistry.metrics.any((m) =>
            m.supportsEntity(AnalyticsEntityType.user) &&
            m.format == AnalyticsMetricFormat.kub8 &&
            AnalyticsMetricRegistry.byId(m.id) != null),
        AppConfig.web3Enabled);
  });

  testWidgets('the studio offers marker management only where it can be signed',
      (tester) async {
    final verification =
        await readyVerificationProvider(verificationState(artist: true));
    final reporter = FlutterError.onError;
    final errors = await pumpProductSurface(tester,
        child: const ArtistStudio(),
        size: const Size(390, 2000),
        signedInProfile: qaOwner(),
        extraProviders: [
          ChangeNotifierProvider<AccountVerificationProvider>.value(
              value: verification),
        ]);
    // A failing expect must reach the test, not the surface's error list.
    FlutterError.onError = reporter;
    final title = lookupAppLocalizations(const Locale('en')).manageMarkersTitle;
    expect(find.text(title, skipOffstage: false),
        AppConfig.markerWritesEnabled ? findsOneWidget : findsNothing);
    expect(errors, isEmpty);
  });

  for (final phone in [true, false]) {
    for (final locale in ['en', 'sl']) {
      testWidgets(
          'the ${phone ? 'phone' : 'desktop'} map $locale add-place controls '
          'follow the store signer boundary', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final reporter = FlutterError.onError;
        await pumpProductSurface(tester,
            child: phone
                ? MapScreen(
                    initialZoom: 13,
                    walkingLocationApi: _DeniedLocation(),
                  )
                : DesktopMapScreen(
                    initialZoom: 13,
                    walkingLocationApi: _DeniedLocation(),
                  ),
            locale: Locale(locale),
            size: phone ? const Size(390, 844) : const Size(1440, 900),
            extraProviders: [
              ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
              ChangeNotifierProvider(
                  create: (_) => WalkingNavigationProvider()),
              ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
              Provider<TileProviders>(
                create: (context) =>
                    TileProviders(context.read<ThemeProvider>()),
                dispose: (_, value) => value.dispose(),
              ),
            ]);
        // A failing expect must reach the test, not the surface's error list.
        FlutterError.onError = reporter;
        expect(find.byType(KubusMapPrimaryControls), findsWidgets);
        final l10n = lookupAppLocalizations(Locale(locale));
        expect(
            find.byTooltip(phone
                ? l10n.mapAddMapMarkerTooltip
                : l10n.mapCreateMarkerHereTooltip),
            AppConfig.markerWritesEnabled ? findsOneWidget : findsNothing);

        if (!AppConfig.web3Enabled) {
          final map = tester.widget<ArtMapView>(find.byType(ArtMapView).first);
          map.onMapLongClick?.call(
            const math.Point<double>(0, 0),
            const LatLng(46.0569, 14.5058),
          );
          await tester.pump();
          final copy = _renderedCopy(tester);
          expect(copy, isNot(contains('wallet')));
          expect(copy, isNot(contains('denarn')));
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 6));
      });
    }
  }

  // A store build has no signer, so a new marker could only end in wallet
  // words (small-rest D3).
  testWidgets('marker management offers a new marker only with a signer',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final reporter = FlutterError.onError;
    await pumpProductSurface(tester,
        child: const ManageMarkersScreen(),
        signedInProfile: qaOwner(),
        extraProviders: [
          ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
        ]);
    FlutterError.onError = reporter;
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.manageMarkersNewButton),
        AppConfig.markerWritesEnabled ? findsOneWidget : findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 6));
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
