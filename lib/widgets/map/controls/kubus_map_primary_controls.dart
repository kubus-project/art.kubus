import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../features/map/controller/kubus_map_controller.dart';

import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_offset_block.dart';
import '../map_family_chrome.dart';

import 'map_view_mode_controls.dart';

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
    this.accentColor,
    this.showNearbyToggle = false,
    this.nearbyActive = false,
    this.onToggleNearby,
    this.nearbyKey,
    this.nearbyTooltip,
    this.nearbyTooltipWhenActive,
    this.nearbyTooltipWhenInactive,
    this.nearbyIcon = Icons.view_list,
    this.showIsometricViewToggle = false,
    this.isometricViewActive = false,
    this.onToggleIsometricView,
    this.isometricViewTooltip,
    this.isometricViewTooltipWhenActive,
    this.isometricViewTooltipWhenInactive,
    this.showZoomControls = true,
    this.showCreate = true,
    this.showSecondaryTools = false,
    this.onOpenSecondaryTools,
    this.secondaryToolsKey,
    this.secondaryToolsTooltip,
    this.zoomMin = 3.0,
    this.zoomMax = 18.0,
    this.zoomStep = 1.0,
    this.zoomInTooltip,
    this.zoomOutTooltip,
    this.resetBearingTooltip,
    this.resetBearingSemanticLabel,
    this.bearingVisibleThresholdDegrees = 1.0,
    this.centerOnMeKey,
    this.centerOnMeTooltip,
    this.createMarkerKey,
    this.createMarkerTooltip,
    this.createMarkerHighlighted = false,
    this.createMarkerIcon,
    this.createMarkerActiveTint,
    this.createMarkerActiveIconColor,
    this.gap,
    this.buttonSize,
    this.desktopToolbarPadding,
    this.desktopToolbarRadius,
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

  /// Accent used for active states on desktop (defaults to theme primary).
  ///
  /// Desktop map uses `ThemeProvider.accentColor` to match the selected accent.
  final Color? accentColor;

  // --- Nearby list (desktop only today) ---

  /// Whether to show the "nearby" toggle button.
  ///
  /// Desktop map uses this to open/close the functions sidebar panel.
  final bool showNearbyToggle;
  final bool nearbyActive;
  final VoidCallback? onToggleNearby;
  final Key? nearbyKey;
  final String? nearbyTooltip;
  final String? nearbyTooltipWhenActive;
  final String? nearbyTooltipWhenInactive;
  final IconData nearbyIcon;

  // --- Isometric view ---

  final bool showIsometricViewToggle;
  final bool isometricViewActive;
  final VoidCallback? onToggleIsometricView;
  final String? isometricViewTooltip;
  final String? isometricViewTooltipWhenActive;
  final String? isometricViewTooltipWhenInactive;

  /// Touch layouts can hide dedicated zoom controls in favour of pinch zoom
  /// while retaining them inside a progressively disclosed tools surface.
  final bool showZoomControls, showCreate;

  /// Compact entry point for secondary controls on touch layouts.
  final bool showSecondaryTools;
  final VoidCallback? onOpenSecondaryTools;
  final Key? secondaryToolsKey;
  final String? secondaryToolsTooltip;

  // --- Zoom ---

  final double zoomMin;
  final double zoomMax;
  final double zoomStep;
  final String? zoomInTooltip;
  final String? zoomOutTooltip;

  // --- Compass / bearing reset ---

  final String? resetBearingTooltip;
  final String? resetBearingSemanticLabel;
  final double bearingVisibleThresholdDegrees;

  // --- Center on me ---

  final Key? centerOnMeKey;
  final String? centerOnMeTooltip;

  // --- Create marker ---

  final Key? createMarkerKey;
  final String? createMarkerTooltip;
  final bool createMarkerHighlighted;
  final IconData? createMarkerIcon;
  final Color? createMarkerActiveTint;
  final Color? createMarkerActiveIconColor;

  // --- Layout tokens ---

  /// Gap between buttons (mobile) or between groups (desktop).
  ///
  /// If null, uses the screen-matching defaults.
  final double? gap;

  /// Square button size.
  ///
  /// If null, uses the 48px map chrome target on every platform.
  final double? buttonSize;

  /// Outer padding used by [KubusMapPrimaryControlsLayout.desktopToolbar] around the control row.
  final EdgeInsets? desktopToolbarPadding;

  /// Outer radius used by [KubusMapPrimaryControlsLayout.desktopToolbar].
  final double? desktopToolbarRadius;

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
              MapViewModeControls(
                  density: MapViewModeControlsDensity.mobileRail,
                  showIsometricViewToggle: true,
                  isometricViewActive: isometricViewActive,
                  onToggleIsometricView: onToggleIsometricView,
                  isometricViewIcon: Icons.filter_tilt_shift,
                  isometricViewTooltip: _resolveTooltip(
                      active: isometricViewActive,
                      fallback: isometricViewTooltip,
                      whenActive: isometricViewTooltipWhenActive,
                      whenInactive: isometricViewTooltipWhenInactive),
                  buttonBuilder: (context, spec) => MapSquare(
                      spec.tooltip, null, spec.onPressed,
                      selected: spec.active,
                      child: Text(
                          spec.active
                              ? l10n.mapViewModeTilted
                              : l10n.mapViewModeFlat,
                          style: KubusFamilyType.of(context).smallStrong))),
            ValueListenableBuilder<double>(
                valueListenable: controller.bearingDegrees,
                builder: (context, bearing, _) => MapSquare(
                    resetBearingTooltip ?? l10n.mapResetBearingTooltip,
                    null,
                    () => unawaited(controller.resetBearing()),
                    child: Transform.rotate(
                        angle: -bearing * math.pi / 180,
                        child: const KubusIcon(KubusGlyph.compass, size: 20)))),
            MapSquare(centerOnMeTooltip ?? l10n.mapCenterOnMeTooltip,
                KubusGlyph.locate, onCenterOnMe,
                key: centerOnMeKey,
                selected: centerOnMeActive,
                color: centerOnMeActive ? colors.active : colors.ink),
          ])),
          if (showCreate && !desktop) create,
          if (showZoomControls)
            KubusOffsetBlock(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              MapSquare(zoomInTooltip ?? l10n.mapZoomInTooltip, KubusGlyph.add,
                  () => unawaited(_zoomBy(delta: zoomStep))),
              MapSquare(zoomOutTooltip ?? l10n.mapEmptyZoomOutAction,
                  KubusGlyph.minus, () => unawaited(_zoomBy(delta: -zoomStep))),
            ])),
          if (showCreate && desktop) create,
          if (showNearbyToggle && onToggleNearby != null)
            KubusOffsetBlock(
                child: MapSquare(
                    _resolveTooltip(
                        active: nearbyActive,
                        fallback: nearbyTooltip,
                        whenActive: nearbyTooltipWhenActive,
                        whenInactive: nearbyTooltipWhenInactive),
                    KubusGlyph.list,
                    onToggleNearby,
                    key: nearbyKey,
                    selected: nearbyActive)),
          if (showSecondaryTools)
            KubusOffsetBlock(
                child: MapSquare(secondaryToolsTooltip ?? l10n.mapToolsTitle,
                    KubusGlyph.more, onOpenSecondaryTools,
                    key: secondaryToolsKey)),
        ]);
  }

  Future<void> _zoomBy({required double delta}) async {
    final camera = controller.camera;
    final nextZoom = (camera.zoom + delta).clamp(zoomMin, zoomMax).toDouble();
    await controller.animateTo(camera.center, zoom: nextZoom);
  }

  String _resolveTooltip({
    required bool active,
    required String? fallback,
    required String? whenActive,
    required String? whenInactive,
  }) {
    final resolved = active ? whenActive : whenInactive;
    return resolved ?? fallback ?? '';
  }
}
