import 'dart:math' as math;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/controller/map_view_preferences_controller.dart';
import 'package:art_kubus/features/map/detail/marker_info_detail_presentation.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/shared/map_marker_overlay_presentation.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_marker_layer_chips.dart';
import 'package:art_kubus/features/map/shared/map_marker_chrome_occlusion_plan.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/features/map/tutorial/map_tutorial_coordinator.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/utils/map_marker_helper.dart';
import 'package:art_kubus/widgets/detail/record_when.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_items.dart';
import 'package:art_kubus/widgets/map/panels/marker_composer.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:art_kubus/widgets/tutorial/interactive_tutorial_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('map tutorial provider keeps progression and owner exit state',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final coordinator = MapTutorialCoordinator(
      seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
    );
    coordinator.configure(
      bindings: <MapTutorialStepBinding>[
        _binding('map'),
        _binding('nearby'),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<MapTutorialCoordinator>.value(
        value: coordinator,
        child: MaterialApp(
          home: Scaffold(
            body: Consumer<MapTutorialCoordinator>(
              builder: (context, tutorial, _) => Text(
                '${tutorial.visible}:${tutorial.currentIndex}:'
                '${tutorial.steps.length}',
              ),
            ),
          ),
        ),
      ),
    );

    await coordinator.maybeStart();
    await tester.pump();
    expect(find.text('true:0:2'), findsOneWidget);

    coordinator.next();
    await tester.pump();
    expect(find.text('true:1:2'), findsOneWidget);

    coordinator.deactivateForOwnerExit(reason: 'test-owner-exit');
    await tester.pump();
    expect(find.text('false:1:2'), findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
      isNot(isTrue),
    );

    coordinator.dispose();
  });

  testWidgets('map controller owns finite points, bounds and viewport size',
      (tester) async {
    final viewportKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(key: viewportKey, width: 300, height: 200),
        ),
      ),
    );
    final controller = _mapController(
      measureViewport: () => KubusMapLifecycleHelpers.viewportSize(viewportKey),
    );
    addTearDown(controller.dispose);

    expect(
      KubusMapController.screenPoint(const math.Point<double>(3, 4)),
      const math.Point<double>(3, 4),
    );
    expect(
      KubusMapController.screenPoint(<String, Object>{'x': 1.5, 'y': 2}),
      const math.Point<double>(1.5, 2),
    );
    expect(
      KubusMapController.screenPoint(<String, Object>{'x': double.nan, 'y': 2}),
      isNull,
    );
    expect(usableRect(const Rect.fromLTWH(1, 2, 30, 40)), isTrue);
    expect(usableRect(Rect.zero), isFalse);

    const bounds = GeoBounds(south: 45, west: 13, north: 46, east: 14);
    expect(await controller.visibleBounds(), isNull);
    expect(await controller.visibleBounds(override: bounds), bounds);
    expect(controller.viewportSize(), const Size(300, 200));

    final detachedKey = GlobalKey();
    final detachedController = _mapController(
      measureViewport: () => KubusMapLifecycleHelpers.viewportSize(detachedKey),
    );
    addTearDown(detachedController.dispose);
    expect(detachedController.viewportSize(), isNull);
  });

  testWidgets('view preference owner preserves repaint and camera order',
      (tester) async {
    final events = <String>[];
    var walking = true;
    final controller = MapViewPreferencesController(
      ownerActive: () => true,
      walking: () => walking,
      repaint: (enabled) => events.add('repaint:$enabled'),
      applyCamera: (enabled) async => events.add('camera:$enabled'),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MapViewPreferencesController>.value(
        value: controller,
        child: const MaterialApp(home: SizedBox()),
      ),
    );

    await controller.restore();
    walking = false;
    await controller.setIsometricViewEnabled(false);

    expect(
      events,
      <String>['repaint:true', 'repaint:false', 'camera:false'],
    );
  });

  test('panel visibility resumes every closed observation before notifying',
      () {
    final events = <String>[];
    var previous = false;
    void observe(bool open) {
      KubusMapSurfaceTransitionHelpers.panelVisibility(
        open,
        previous,
        () => events.add('resume'),
        (value) {
          previous = value;
          events.add('changed:$value');
        },
      );
    }

    observe(false);
    observe(false);
    observe(true);
    observe(true);
    observe(false);

    expect(
      events,
      <String>[
        'resume',
        'resume',
        'changed:true',
        'resume',
        'changed:false',
      ],
    );
  });

  testWidgets('nearby activation resets its per-row focus retention timer',
      (tester) async {
    final firstNode = FocusNode();
    final secondNode = FocusNode();
    final first = NearbyItemActivation(node: firstNode);
    final second = NearbyItemActivation(node: secondNode);
    var firstKeptAlive = false;
    var secondKeptAlive = false;
    var secondUpdates = 0;
    void activateFirst() => first.markActivated(
          keepAlive: (value) => firstKeptAlive = value,
          mounted: () => true,
        );
    void activateSecond() => second.markActivated(
          keepAlive: (value) {
            secondKeptAlive = value;
            secondUpdates += 1;
          },
          mounted: () => true,
        );
    addTearDown(() {
      first.dispose();
      second.dispose();
      firstNode.dispose();
      secondNode.dispose();
    });

    activateFirst();
    activateSecond();
    expect(firstKeptAlive, isTrue);
    expect(secondKeptAlive, isTrue);
    await tester.pump(const Duration(minutes: 1));
    second.dispose();
    activateFirst();
    await tester.pump(const Duration(minutes: 1));
    expect(firstKeptAlive, isTrue);
    expect(secondKeptAlive, isTrue);
    await tester.pump(const Duration(minutes: 1));
    expect(firstKeptAlive, isFalse);
    expect(secondKeptAlive, isTrue);
    expect(secondUpdates, 1);
  });

  test('marker cover helpers retain MIME and subject visibility rules', () {
    expect(MarkerCover.mime(' Cover.WEBP '), 'image/webp');
    expect(MarkerCover.mime('cover.svg'), 'image/svg+xml');
    expect(MarkerCover.mime('cover.unknown'), 'image/jpeg');
    expect(MarkerCoverSelection.clear().bytes, isNull);
    expect(showOptionalArAsset(MarkerSubjectType.artwork), isFalse);
    expect(showOptionalArAsset(MarkerSubjectType.misc), isFalse);
    expect(showOptionalArAsset(MarkerSubjectType.streetArt), isFalse);
    expect(showOptionalArAsset(MarkerSubjectType.event), isTrue);
  });

  testWidgets('a profile row names a marker kind with its own word',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(),
    ));
    final context = tester.element(find.byType(Scaffold));
    final l10n = AppLocalizations.of(context)!;
    final row = buildProfilePublicArtworkRelationRow(
      context,
      <String, dynamic>{'id': 'w-1', 'markerType': 'residency'},
      onOpen: (_) {},
    );
    expect(row!.kind, l10n.mapMarkerLayerResidency);
  });

  test('marker labels and programme status use the shared locale rules',
      () async {
    for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final layerLabels = <ArtMarkerType, String>{
        ArtMarkerType.artwork: l10n.mapMarkerLayerArtwork,
        ArtMarkerType.streetArt: l10n.analyticsMetricPublicStreetArtAddedLabel,
        ArtMarkerType.institution: l10n.mapFilterInstitution,
        ArtMarkerType.event: l10n.mapMarkerLayerEvent,
        ArtMarkerType.exhibition: l10n.commonExhibition,
        ArtMarkerType.residency: l10n.mapMarkerLayerResidency,
        ArtMarkerType.drop: l10n.mapFilterDrop,
        ArtMarkerType.experience: l10n.mapFilterArExperience,
        ArtMarkerType.other: l10n.mapMarkerLayerOther,
      };
      for (final entry in layerLabels.entries) {
        expect(mapMarkerKindLabel(l10n, entry.key), entry.value);
      }

      final subjectLabels = <MapMarkerOverlayLinkedSubjectKind, String?>{
        MapMarkerOverlayLinkedSubjectKind.none: null,
        MapMarkerOverlayLinkedSubjectKind.artwork: l10n.commonArtwork,
        MapMarkerOverlayLinkedSubjectKind.exhibition: l10n.commonExhibition,
        MapMarkerOverlayLinkedSubjectKind.event: l10n.mapMarkerSubjectTypeEvent,
        MapMarkerOverlayLinkedSubjectKind.institution: l10n.commonInstitution,
        MapMarkerOverlayLinkedSubjectKind.group: l10n.mapMarkerSubjectTypeGroup,
        MapMarkerOverlayLinkedSubjectKind.misc: null,
      };
      for (final entry in subjectLabels.entries) {
        expect(markerInfoSubjectTypeLabel(l10n, entry.key), entry.value);
      }

      expect(programmeStatusLabel(l10n, ' Published '), l10n.commonPublished);
      expect(programmeStatusLabel(l10n, 'DRAFT'), l10n.commonDraft);
      expect(programmeStatusLabel(l10n, 'unknown-state'), 'unknown-state');
      expect(programmeStatusLabel(l10n, ' '), l10n.commonUnknown);
    }
  });

  test('marker load finishing filters invalid positions and keeps its center',
      () async {
    final provider = ArtworkProvider();
    addTearDown(provider.dispose);
    const center = LatLng(46, 14);
    // Zero and zero stands for "no place", as everywhere in the map.
    final invalid = _marker('invalid', const LatLng(0, 0));
    final valid = _marker('valid', const LatLng(46.1, 14.1));

    final result = MapMarkerHelper.finishLoad(
      <ArtMarker>[invalid, valid],
      provider,
      center,
      maxPrefetch: 70,
    );

    expect(result.markers.map((marker) => marker.id), <String>['valid']);
    expect(result.center, center);
    expect(result.fetchedAt, isA<DateTime>());
  });
}

MapTutorialStepBinding _binding(String id) {
  return MapTutorialStepBinding(
    id: id,
    step: TutorialStepDefinition(
      targetKey: GlobalKey(debugLabel: id),
      title: id,
      body: 'Details for $id',
    ),
  );
}

KubusMapController _mapController({Size? Function()? measureViewport}) {
  return KubusMapController(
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
    measureViewport: measureViewport,
  );
}

ArtMarker _marker(String id, LatLng position) {
  return ArtMarker(
    id: id,
    name: id,
    description: '',
    position: position,
    type: ArtMarkerType.artwork,
    createdAt: DateTime(2026, 1, 1),
    createdBy: 'test',
  );
}
