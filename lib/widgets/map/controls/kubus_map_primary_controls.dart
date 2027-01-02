import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../features/map/controller/kubus_map_controller.dart';

import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_offset_block.dart';
import '../map_family_chrome.dart';

import '../map_compass_needle.dart';

/// Layout variants for [KubusMapPrimaryControls].
///
/// - [mobileRightRail] matches the vertical control stack used in `MapScreen`.
/// - [desktopToolbar] places zoom above creation on desktop.
enum KubusMapPrimaryControlsLayout { mobileRightRail, desktopToolbar }

/// Unified primary map controls used by both mobile + desktop map screens.
///
/// This widget is deliberately UI-only:
/// - It does not read providers or perform any side effects in `build()`.
/// - It integrates with [KubusMapController] for camera actions (zoom and
///   reset bearing), while leaving screen-owned flows (create marker and
///   center-on-me) as callbacks.
///
/// Screens remain responsible for:
/// - feature flags (`AppConfig.isFeatureEnabled(...)`)
/// - gating actions based on permissions / location availability
/// - positioning via `Positioned` + `MapOverlayBlocker` where appropriate
class KubusMapPrimaryControls extends StatelessWidget {
  const KubusMapPrimaryControls({
    super.key,
    required this.controller,
    required this.layout,
    required this.onCenterOnMe,
    required this.onCreateMarker,
    required this.centerOnMeActive,
    this.showNearbyToggle = false,
    this.nearbyActive = false,
    this.onToggleNearby,
    this.nearbyKey,
    this.nearbyTooltipWhenActive,
    this.nearbyTooltipWhenInactive,
    this.showIsometricViewToggle = false,
    this.isometricViewActive = false,
    this.onToggleIsometricView,
    this.isometricViewTooltipWhenActive,
    this.isometricViewTooltipWhenInactive,
    this.showZoomControls = true,
    this.showCreate = true,
    this.zoomInTooltip,
    this.zoomOutTooltip,
    this.resetBearingTooltip,
    this.centerOnMeKey,
    this.centerOnMeTooltip,
    this.createMarkerKey,
    this.createMarkerTooltip,
    this.createMarkerHighlighted = false,
  });

  final KubusMapController controller;
  final KubusMapPrimaryControlsLayout layout;

  /// Called when the user taps the center-on-me button.
  ///
  /// Screen should decide whether to enable auto-follow and whether to animate
  /// to the user's current location.
  final VoidCallback onCenterOnMe;

  /// Called when the user taps the create-marker button.
  ///
  /// Screen owns the full creation flow (dialogs, permissions, AR upload, etc.).
  final VoidCallback onCreateMarker;

  /// Whether the center-on-me button should show an "active" state.
  ///
  /// (Maps to `_autoFollow` on mobile/desktop screens.)
  final bool centerOnMeActive;

  // --- Nearby list (desktop only today) ---

  /// Whether to show the "nearby" toggle button.
  ///
  /// Desktop map uses this to open/close the functions sidebar panel.
  final bool showNearbyToggle;
  final bool nearbyActive;
  final VoidCallback? onToggleNearby;
  final Key? nearbyKey;
  final String? nearbyTooltipWhenActive;
  final String? nearbyTooltipWhenInactive;

  // --- Isometric view ---

  final bool showIsometricViewToggle;
  final bool isometricViewActive;
  final VoidCallback? onToggleIsometricView;
  final String? isometricViewTooltipWhenActive;
  final String? isometricViewTooltipWhenInactive;

  /// Touch layouts can hide dedicated zoom controls in favour of pinch zoom
  /// while retaining them inside a progressively disclosed tools surface.
  final bool showZoomControls, showCreate;

  // --- Zoom ---

  final String? zoomInTooltip;
  final String? zoomOutTooltip;

  // --- Compass / bearing reset ---

  final String? resetBearingTooltip;

  // --- Center on me ---

  final Key? centerOnMeKey;
  final String? centerOnMeTooltip;

  // --- Create marker ---

  final Key? createMarkerKey;
  final String? createMarkerTooltip;
  final bool createMarkerHighlighted;

  /// The whole column on a phone: three view controls, the add square, the two
  /// zoom squares and the gaps between them. A map too short for it leaves the
  /// zoom to the fingers.
  static const double phoneHeight = 6 * 48 + 2 * 24;

  /// The column as far as the add square, with its offset block.
  static const double createHeight = 4 * 48 + 24 + 8;

  @override
  Widget build(BuildContext context) {
    final desktop = layout == KubusMapPrimaryControlsLayout.desktopToolbar;
    final colors = KubusFamilyColors.of(context);
    final l10n = AppLocalizations.of(context) ??
        lookupAppLocalizations(Localizations.localeOf(context));
    final create = KubusOffsetBlock(
        color: colors.artMember,
        child: MapSquare(createMarkerTooltip ?? l10n.mapCreateMarkerHereTooltip,
            KubusGlyph.add, onCreateMarker,
            key: createMarkerKey,
            selected: createMarkerHighlighted,
            color: colors.ground));
    return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: desktop ? 21 : 24,
        children: [
          KubusOffsetBlock(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (showIsometricViewToggle && onToggleIsometricView != null)
              MapSquare(
                  (isometricViewActive
                          ? isometricViewTooltipWhenActive
                          : isometricViewTooltipWhenInactive) ??
                      '',
                  null,
                  onToggleIsometricView,
                  selected: isometricViewActive,
                  child: Text(
                      isometricViewActive
                          ? l10n.mapViewModeTilted
                          : l10n.mapViewModeFlat,
                      style: KubusFamilyType.of(context).smallStrong)),
            ValueListenableBuilder<double>(
                valueListenable: controller.bearingDegrees,
                builder: (context, bearing, _) => MapSquare(
                    resetBearingTooltip ?? l10n.mapResetBearingTooltip,
                    null,
                    () => unawaited(controller.resetBearing()),
                    child: MapCompassNeedle(bearing: bearing))),
            MapSquare(centerOnMeTooltip ?? l10n.mapCenterOnMeTooltip,
                KubusGlyph.locate, onCenterOnMe,
                key: centerOnMeKey,
                selected: centerOnMeActive,
                color: centerOnMeActive ? colors.active : colors.ink),
          ])),
          if (showCreate && !desktop) create,
          if (showZoomControls)
            KubusOffsetBlock(
                child: ListenableBuilder(
                    listenable: Listenable.merge(
                        [controller.zoomLevel, controller.zoomLimits]),
                    builder: (context, _) {
                      final zoom = controller.zoomLevel.value;
                      final limits = controller.zoomLimits.value;
                      final canIn = zoom < limits.max - 0.01;
                      final canOut = zoom > limits.min + 0.01;
                      return Column(mainAxisSize: MainAxisSize.min, children: [
                        MapSquare(
                            zoomInTooltip ?? l10n.mapZoomInTooltip,
                            KubusGlyph.add,
                            canIn ? () => unawaited(_zoomBy(delta: 1.0)) : null,
                            color: canIn ? null : colors.secondary),
                        MapSquare(
                            zoomOutTooltip ?? l10n.mapEmptyZoomOutAction,
                            KubusGlyph.minus,
                            canOut
                                ? () => unawaited(_zoomBy(delta: -1.0))
                                : null,
                            color: canOut ? null : colors.secondary),
                      ]);
                    })),
          if (showCreate && desktop) create,
          if (showNearbyToggle && onToggleNearby != null)
            KubusOffsetBlock(
                child: MapSquare(
                    (nearbyActive
                            ? nearbyTooltipWhenActive
                            : nearbyTooltipWhenInactive) ??
                        '',
                    KubusGlyph.list,
                    onToggleNearby,
                    key: nearbyKey,
                    selected: nearbyActive)),
        ]);
  }

  Future<void> _zoomBy({required double delta}) async {
    final camera = controller.camera;
    final limits = controller.zoomLimits.value;
    final zoom = camera.zoom;
    // The limits are the map's own, and a press never goes the other way, also
    // from a camera that stands outside them.
    final nextZoom = delta > 0
        ? math.max(zoom, math.min(zoom + delta, limits.max))
        : math.min(zoom, math.max(zoom + delta, limits.min));
    if (nextZoom == zoom) return;
    await controller.animateTo(camera.center, zoom: nextZoom);
  }
}
