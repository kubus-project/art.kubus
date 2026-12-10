import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../features/map/nearby/nearby_art_controller.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';
import '../../../providers/themeprovider.dart';
import '../../../utils/design_tokens.dart';
import '../../map_overlay_blocker.dart';
import '../kubus_map_glass_surface.dart';
import 'kubus_nearby_art_panel_body.dart';
import 'kubus_nearby_art_panel_types.dart';

export 'kubus_nearby_art_panel_types.dart';

/// Shared nearby art UI used in:
/// - mobile map bottom sheet
/// - desktop map explore nearby side panel
///
/// Important constraints:
/// - must intercept pointer/scroll so map doesn't scroll/zoom underneath
/// - must not perform async work or side-effects in build
class KubusNearbyArtPanel extends StatefulWidget {
  const KubusNearbyArtPanel({
    super.key,
    required this.controller,
    required this.layout,
    required this.artworks,
    required this.markers,
    required this.basePosition,
    required this.isLoading,
    required this.viewportScope,
    required this.radiusKm,
    this.titleKey,
    this.headerMeasurementKey,
    this.discoveryProgress,
    this.onClose,
    this.onRadiusTap,
    this.onExpand,
    this.scrollController,
    this.onInteractingChanged,
    this.programmeVenues = const <PublicVenueProjection>[],
  });

  final NearbyArtController controller;
  final KubusNearbyArtPanelLayout layout;
  final List<Artwork> artworks;
  final List<ArtMarker> markers;
  final LatLng? basePosition;
  final bool isLoading;
  final bool viewportScope;
  final double radiusKm;
  final Key? titleKey;
  final Key? headerMeasurementKey;
  final double? discoveryProgress;
  final VoidCallback? onClose;
  final VoidCallback? onRadiusTap;
  final VoidCallback? onExpand;
  final ScrollController? scrollController;
  final ValueChanged<bool>? onInteractingChanged;
  final List<PublicVenueProjection> programmeVenues;

  @override
  State<KubusNearbyArtPanel> createState() => _KubusNearbyArtPanelState();
}

class _KubusNearbyArtPanelState extends State<KubusNearbyArtPanel> {
  KubusNearbyArtSort _sort = KubusNearbyArtSort.nearest;
  bool _useGrid = false;

  late final ScrollController _internalScrollController;

  ScrollController get _effectiveScrollController =>
      widget.scrollController ?? _internalScrollController;

  @override
  void initState() {
    super.initState();
    _internalScrollController = ScrollController();
  }

  @override
  void dispose() {
    _internalScrollController.dispose();
    super.dispose();
  }

  void _setInteracting(bool value) {
    widget.onInteractingChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final scheme = Theme.of(context).colorScheme;
    final isMobile =
        widget.layout == KubusNearbyArtPanelLayout.mobileBottomSheet;
    final radius = isMobile
        ? const BorderRadius.vertical(top: Radius.circular(KubusRadius.xl))
        : BorderRadius.zero;

    Widget content = KubusNearbyArtPanelBody(
      controller: widget.controller,
      layout: widget.layout,
      artworks: widget.artworks,
      markers: widget.markers,
      basePosition: widget.basePosition,
      isLoading: widget.isLoading,
      viewportScope: widget.viewportScope,
      radiusKm: widget.radiusKm,
      titleKey: widget.titleKey,
      headerMeasurementKey: widget.headerMeasurementKey,
      discoveryProgress: widget.discoveryProgress,
      sort: _sort,
      useGrid: _useGrid,
      accentColor: themeProvider.accentColor,
      onClose: widget.onClose,
      onRadiusTap: widget.onRadiusTap,
      onExpand: widget.onExpand,
      scrollController: _effectiveScrollController,
      onSortChanged: (value) => setState(() => _sort = value),
      onToggleGrid: () => setState(() => _useGrid = !_useGrid),
      programmeVenues: widget.programmeVenues,
    );

    content = buildKubusMapGlassSurface(
      context: context,
      kind: KubusMapGlassSurfaceKind.panel,
      borderRadius: radius,
      tintBase: scheme.surface,
      padding: EdgeInsets.zero,
      margin: EdgeInsets.zero,
      // Real blur required on every platform. On Android this resolves to a
      // real BackdropFilter over the Virtual-Display map texture; previously
      // mobile passed `disabled`, which is exactly the flat-panel regression.
      blurPolicy: KubusMapBlurPolicy.forceRealBlur,
      overlayName: 'nearby-art-panel',
      backdropRegionId:
          isMobile ? 'mobile-nearby-art-sheet' : 'desktop-nearby-art-panel',
      enablePlatformBackdropRegion: true,
      child: content,
    );

    return MapOverlayBlocker(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _setInteracting(true),
        onPointerUp: (_) => _setInteracting(false),
        onPointerCancel: (_) => _setInteracting(false),
        child: content,
      ),
    );
  }
}
