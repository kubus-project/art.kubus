import 'package:flutter/material.dart';

import '../../features/map/controller/kubus_map_controller.dart';
import '../map/controls/kubus_map_primary_controls.dart';

/// Thin wrapper around [KubusMapPrimaryControls] for the desktop map toolbar.
///
class KubusMapControls extends StatelessWidget {
  const KubusMapControls({
    super.key,
    required this.controller,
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
    this.zoomInTooltip = 'Zoom in',
    this.zoomOutTooltip = 'Zoom out',
    this.resetBearingTooltip = 'Reset bearing',
    this.centerOnMeTooltip = 'Centre on me',
    this.createMarkerTooltip = 'Create marker here',
    this.createMarkerHighlighted = false,
  });

  final KubusMapController controller;
  final VoidCallback onCenterOnMe;
  final VoidCallback onCreateMarker;
  final bool centerOnMeActive;

  final bool showNearbyToggle;
  final bool nearbyActive;
  final VoidCallback? onToggleNearby;
  final Key? nearbyKey;
  final String? nearbyTooltipWhenActive;
  final String? nearbyTooltipWhenInactive;

  final bool showIsometricViewToggle;
  final bool isometricViewActive;
  final VoidCallback? onToggleIsometricView;
  final String? isometricViewTooltipWhenActive;
  final String? isometricViewTooltipWhenInactive;

  final bool showZoomControls;
  final bool showCreate;

  final String zoomInTooltip;
  final String zoomOutTooltip;
  final String resetBearingTooltip;

  final String centerOnMeTooltip;

  final String createMarkerTooltip;
  final bool createMarkerHighlighted;

  @override
  Widget build(BuildContext context) {
    return KubusMapPrimaryControls(
      controller: controller,
      layout: KubusMapPrimaryControlsLayout.desktopToolbar,
      onCenterOnMe: onCenterOnMe,
      onCreateMarker: onCreateMarker,
      centerOnMeActive: centerOnMeActive,
      showNearbyToggle: showNearbyToggle,
      nearbyActive: nearbyActive,
      onToggleNearby: onToggleNearby,
      nearbyKey: nearbyKey,
      nearbyTooltipWhenActive: nearbyTooltipWhenActive,
      nearbyTooltipWhenInactive: nearbyTooltipWhenInactive,
      showIsometricViewToggle: showIsometricViewToggle,
      isometricViewActive: isometricViewActive,
      onToggleIsometricView: onToggleIsometricView,
      isometricViewTooltipWhenActive: isometricViewTooltipWhenActive,
      isometricViewTooltipWhenInactive: isometricViewTooltipWhenInactive,
      showZoomControls: showZoomControls,
      showCreate: showCreate,
      zoomInTooltip: zoomInTooltip,
      zoomOutTooltip: zoomOutTooltip,
      resetBearingTooltip: resetBearingTooltip,
      centerOnMeTooltip: centerOnMeTooltip,
      createMarkerTooltip: createMarkerTooltip,
      createMarkerHighlighted: createMarkerHighlighted,
    );
  }
}
