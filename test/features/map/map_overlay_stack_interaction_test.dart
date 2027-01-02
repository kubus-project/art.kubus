import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/map_overlay_stack.dart';
import 'package:art_kubus/features/map/shared/map_marker_chrome_occlusion_plan.dart';
import 'package:art_kubus/features/map/shared/map_marker_overlay_viewport_planner.dart';
import 'package:art_kubus/features/map/shared/map_passive_chrome_visibility.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/utils/app_animations.dart';
import 'package:art_kubus/utils/kubus_map_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/widgets/map/controls/kubus_map_primary_controls.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_marker_layer_chips.dart';
import 'package:art_kubus/widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../support/qa_font_loader.dart';

void main() {
  testWidgets(
      'a new selection cannot reattach the departing card to its anchor',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(450, 260));
    addTearDown(anchor.dispose);
    Future<void> show(String id) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Stack(children: [
            KubusMapMarkerOverlayShell.build(
              isVisible: true,
              anchorListenable: anchor,
              contentKey: ValueKey(id),
              onDismiss: () {},
              placementStrategy: KubusMarkerOverlayPlacementStrategy.anchored,
              widthResolver: (_, __) => 240,
              maxHeightResolver: (_, __) => 180,
              heightResolver: (_, __, ___) => 180,
              cardBuilder: (_, __) => Text(id),
            )
          ])),
        ));
    await show('first');
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    anchor.value = null;
    await show('second');
    anchor.value = const Offset(310, 210);
    await tester.pump(const Duration(milliseconds: 24));
    expect(find.text('second'), findsOneWidget);
    expect(find.text('first'), findsNothing);
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (mode, size, point, panel) in [
    (
      MapMarkerOverlayAnchorPreference.phone,
      const Size(390, 844),
      const Offset(239, 320),
      // R59/2: the card is as tall as its content.
      const Rect.fromLTWH(21, 445, 348, 208),
    ),
    (
      MapMarkerOverlayAnchorPreference.desktop,
      const Size(1440, 900),
      const Offset(820, 389),
      const Rect.fromLTWH(930, 311, 348, 208),
    ),
  ]) {
    testWidgets('lifted ${mode.name} cover intercepts only its painted area',
        (tester) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final anchor = ValueNotifier<Offset?>(point);
      addTearDown(anchor.dispose);
      var mapTaps = 0;
      var coverTaps = 0;
      var detailsTaps = 0;
      final marker = ArtMarker(
        id: 'hit-area-marker',
        // The lifted composition requires a title that fits beside the cover.
        name: 'Cyanometer',
        description: 'Public artwork description.',
        position: const LatLng(46.0569, 14.5058),
        type: ArtMarkerType.artwork,
        createdAt: DateTime.utc(2024),
        createdBy: 'test-account',
      );
      final motion = KubusMapMotion.resolve(
          animationTheme: AppAnimationTheme.defaults, reduceMotion: true);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => mapTaps++,
                child: const ColoredBox(color: Colors.white),
              ),
              KubusMapMarkerOverlayShell.build(
                isVisible: true,
                anchorListenable: anchor,
                contentKey: const ValueKey<String>('selected-artwork-overlay'),
                onDismiss: () {},
                placementStrategy: KubusMarkerOverlayPlacementStrategy.anchored,
                anchorPreference: mode,
                widthResolver: (_, __) => 348,
                maxHeightResolver: (_, __) => 420,
                heightResolver: (_, __, ___) => 288,
                horizontalPadding:
                    mode == MapMarkerOverlayAnchorPreference.phone ? 21 : 16,
                animation: KubusMarkerOverlayAnimationConfig.fromMotion(
                  motion.overlayReposition,
                ),
                transitionMotion: motion.overlayEnter,
                interceptPlatformViews: false,
                cardBuilder: (_, layout) => KubusMarkerOverlayCard(
                  marker: marker,
                  baseColor: Colors.teal,
                  displayTitle: marker.name,
                  canPresentExhibition: false,
                  onClose: () {},
                  onCardTap: () => coverTaps++,
                  onPrimaryAction: () => detailsTaps++,
                  primaryActionLabel: 'View details',
                  onHorizontalDragEnd: (_) {},
                  maxHeight: layout.maxCardHeight,
                ),
              ),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();

      final card =
          find.byKey(const ValueKey<String>('marker_overlay_card_surface'));
      final cover = find.byKey(const ValueKey<String>('marker_overlay_media'));
      expect(tester.getRect(card), panel);
      expect(tester.getRect(cover),
          Rect.fromLTWH(panel.left + 13, panel.top - 34, 104, 134));
      await tester.tapAt(Offset(panel.left + 35, panel.top - 17));
      expect(coverTaps, 1,
          reason: 'The visible lifted cover opens its action.');
      expect(mapTaps, 0,
          reason: 'The cover must intercept the underlying map.');

      await tester.tapAt(Offset(panel.left + 140, panel.top - 17));
      expect(coverTaps, 1);
      expect(mapTaps, 1,
          reason: 'Transparent space next to the cover remains map.');

      await tester.tap(find.text('View details'));
      expect(detailsTaps, 1);
      expect(mapTaps, 1);
    });
  }

  testWidgets(
    'hidden marker overlay with cursor does not block Flutter buttons',
    (tester) async {
      var outsideTapCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: 24,
                  top: 24,
                  child: ElevatedButton(
                    key: const ValueKey<String>('under_marker_overlay_button'),
                    onPressed: () => outsideTapCount += 1,
                    child: const Text('Under overlay'),
                  ),
                ),
                KubusMapMarkerOverlayLayer(
                  content: null,
                  contentKey: const ValueKey<String>('hidden_marker_overlay'),
                  cursor: SystemMouseCursors.basic,
                  blockMapGestures: false,
                  dismissOnBackdropTap: false,
                  onDismiss: () {},
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('under_marker_overlay_button')),
      );
      await tester.pump();

      expect(outsideTapCount, 1);
    },
  );

  testWidgets('marker overlay layer does not block controls outside the card', (
    tester,
  ) async {
    var outsideTapCount = 0;
    var cardTapCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                left: 24,
                top: 24,
                child: ElevatedButton(
                  key: const ValueKey<String>('outside_control'),
                  onPressed: () => outsideTapCount += 1,
                  child: const Text('Outside'),
                ),
              ),
              KubusMapMarkerOverlayLayer(
                content: Center(
                  child: SizedBox(
                    width: 160,
                    height: 96,
                    child: ElevatedButton(
                      key: const ValueKey<String>('overlay_card_button'),
                      onPressed: () => cardTapCount += 1,
                      child: const Text('Card'),
                    ),
                  ),
                ),
                contentKey: const ValueKey<String>(
                  'visible_marker_overlay_content',
                ),
                cursor: SystemMouseCursors.basic,
                blockMapGestures: false,
                dismissOnBackdropTap: false,
                onDismiss: () {},
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('outside_control')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('overlay_card_button')));
    await tester.pump();

    expect(outsideTapCount, 1);
    expect(cardTapCount, 1);
  });

  testWidgets('reduced marker overlay motion uses no spatial transitions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              KubusMapMarkerOverlayLayer(
                content: const Center(child: Text('Preview')),
                contentKey: const ValueKey<String>('reduced_preview'),
                onDismiss: () {},
                transitionMotion: KubusMapMotion.resolve(
                  animationTheme: AppAnimationTheme.defaults,
                  reduceMotion: true,
                ).overlayEnter,
              ),
            ],
          ),
        ),
      ),
    );

    final overlay = find.byType(KubusMapMarkerOverlayLayer);
    expect(
      find.descendant(of: overlay, matching: find.byType(FadeTransition)),
      findsWidgets,
    );
    expect(
      find.descendant(of: overlay, matching: find.byType(SlideTransition)),
      findsNothing,
    );
    expect(
      find.descendant(of: overlay, matching: find.byType(ScaleTransition)),
      findsNothing,
    );
  });

  testWidgets(
    'filter chips and primary controls remain clickable under overlay',
    (tester) async {
      final controller = _buildMapController();
      var chipToggleCount = 0;
      var createMarkerCount = 0;
      var centerOnMeCount = 0;

      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                final l10n = AppLocalizations.of(context)!;
                return Stack(
                  children: [
                    Positioned(
                      left: 16,
                      top: 16,
                      width: 348,
                      child: KubusMapMarkerLayerChips(
                        l10n: l10n,
                        visibility: <ArtMarkerType, bool>{
                          for (final type in ArtMarkerType.values) type: true,
                        },
                        onToggle: (type, nextSelected) => chipToggleCount += 1,
                      ),
                    ),
                    Positioned(
                      right: 16,
                      bottom: 16,
                      child: KubusMapPrimaryControls(
                        controller: controller,
                        layout: KubusMapPrimaryControlsLayout.mobileRightRail,
                        onCenterOnMe: () => centerOnMeCount += 1,
                        onCreateMarker: () => createMarkerCount += 1,
                        centerOnMeActive: false,
                        centerOnMeKey: const ValueKey<String>(
                          'center_on_me_control',
                        ),
                        createMarkerKey: const ValueKey<String>(
                          'create_marker_control',
                        ),
                      ),
                    ),
                    KubusMapMarkerOverlayLayer(
                      content: Center(
                        child: Container(
                          width: 180,
                          height: 100,
                          color: Colors.black12,
                        ),
                      ),
                      contentKey: const ValueKey<String>(
                        'marker_overlay_card_content',
                      ),
                      blockMapGestures: false,
                      dismissOnBackdropTap: false,
                      onDismiss: () {},
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('map_filter_artwork')));
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('create_marker_control')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('center_on_me_control')),
      );
      await tester.pump();

      expect(chipToggleCount, 1);
      expect(createMarkerCount, 1);
      expect(centerOnMeCount, 1);
    },
  );

  testWidgets('desktop primary control optional callbacks fire', (
    tester,
  ) async {
    final controller = _buildMapController();
    var nearbyToggleCount = 0;
    var isometricToggleCount = 0;

    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: KubusMapPrimaryControls(
              controller: controller,
              layout: KubusMapPrimaryControlsLayout.desktopToolbar,
              onCenterOnMe: () {},
              onCreateMarker: () {},
              centerOnMeActive: false,
              showNearbyToggle: true,
              onToggleNearby: () => nearbyToggleCount += 1,
              nearbyKey: const ValueKey<String>('nearby_toggle_control'),
              showIsometricViewToggle: true,
              onToggleIsometricView: () => isometricToggleCount += 1,
              isometricViewTooltip: 'Isometric',
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('nearby_toggle_control')),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Isometric'));
    await tester.pump();

    expect(nearbyToggleCount, 1);
    expect(isometricToggleCount, 1);
  });

  testWidgets('primary map controls expose user-facing semantics labels', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = _buildMapController();

    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: KubusMapPrimaryControls(
              controller: controller,
              layout: KubusMapPrimaryControlsLayout.mobileRightRail,
              onCenterOnMe: () {},
              onCreateMarker: () {},
              centerOnMeActive: true,
              createMarkerHighlighted: true,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Zoom in'), findsAtLeastNWidgets(1));
    expect(find.bySemanticsLabel('Zoom out'), findsAtLeastNWidgets(1));
    expect(find.bySemanticsLabel('Centre on me'), findsAtLeastNWidgets(1));
    expect(
      find.bySemanticsLabel('Create marker here'),
      findsAtLeastNWidgets(1),
    );
    expect(find.bySemanticsLabel('map_zoom_in'), findsNothing);
    expect(find.bySemanticsLabel('map_zoom_out'), findsNothing);
    expect(find.bySemanticsLabel('map_center_on_me'), findsNothing);
    expect(find.bySemanticsLabel('map_create_marker'), findsNothing);
    semantics.dispose();
  });

  testWidgets('mobile tools control mounts beside its measured controls rail',
      (tester) async {
    final controller = _buildMapController();
    final controlsKey = GlobalKey();
    final toolsKey = GlobalKey();
    final plans = ValueNotifier<MapMarkerChromeOcclusionPlan>(
      MapMarkerChromeOcclusionPlan.visible(revision: 1),
    );
    var toolsTapCount = 0;
    addTearDown(controller.dispose);
    addTearDown(plans.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapPassiveChromeVisibility(
            planListenable: plans,
            isOccluded: (plan) => plan.controlsOccluded,
            measurementKey: controlsKey,
            duration: Duration.zero,
            curve: Curves.linear,
            child: KubusMapPrimaryControls(
              controller: controller,
              layout: KubusMapPrimaryControlsLayout.mobileRightRail,
              onCenterOnMe: () {},
              onCreateMarker: () {},
              centerOnMeActive: false,
              showSecondaryTools: true,
              onOpenSecondaryTools: () => toolsTapCount += 1,
              secondaryToolsKey: toolsKey,
              secondaryToolsTooltip: 'Map tools',
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(toolsKey));
    await tester.pump();
    expect(toolsTapCount, 1);
  });
}

KubusMapController _buildMapController() {
  return KubusMapController(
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
}
