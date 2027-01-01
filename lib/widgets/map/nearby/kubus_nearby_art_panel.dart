import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../features/map/nearby/nearby_art_controller.dart';
import '../../../features/map/filters/map_filter_state.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';
import '../../../providers/themeprovider.dart';

import '../../map_overlay_blocker.dart';

import '../../../features/map/shared/map_marker_read.dart';
import 'kubus_nearby_art_panel_states.dart';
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
    this.allArtworks,
    required this.markers,
    required this.basePosition,
    this.markerRead = MapMarkerRead.done,
    this.countKnown,
    this.displayCount,
    this.resultsLoading,
    this.onRetry,
    this.location,
    required this.viewportScope,
    required this.radiusKm,
    this.titleKey,
    this.headerMeasurementKey,
    this.expandedHeaderKey,
    this.firstRowKey,
    this.collapsedHeight,
    this.discoveryProgress,
    this.onClose,
    this.onRadiusTap,
    this.onExpand,
    this.scrollController,
    this.onInteractingChanged,
    this.programmeVenues = const <PublicVenueProjection>[],
    this.filterState,
    this.searchQuery = '',
  });

  final NearbyArtController controller;
  final KubusNearbyArtPanelLayout layout;
  final List<Artwork> artworks;

  /// The unfiltered works; [artworks] when not given.
  final List<Artwork>? allArtworks;
  final List<ArtMarker> markers;
  final LatLng? basePosition;

  /// The state of the marker read the list is drawn from.
  final MapMarkerRead markerRead;
  final bool? countKnown;
  final int? displayCount;
  final bool? resultsLoading;

  /// Repeats a failed marker read.
  final VoidCallback? onRetry;
  final MapLocationProblem? location;
  final bool viewportScope;
  final double radiusKm;
  final Key? titleKey;
  final Key? headerMeasurementKey;
  final Key? expandedHeaderKey;
  final Key? firstRowKey;

  /// How tall the lowered sheet stands: its bar grows with what it says, and
  /// it stays the bar at that height.
  final double? collapsedHeight;
  final double? discoveryProgress;
  final VoidCallback? onClose;
  final VoidCallback? onRadiusTap;
  final VoidCallback? onExpand;
  final ScrollController? scrollController;
  final ValueChanged<bool>? onInteractingChanged;
  final List<PublicVenueProjection> programmeVenues;
  final KubusMapFilterState? filterState;
  final String searchQuery;

  @override
  State<KubusNearbyArtPanel> createState() => _KubusNearbyArtPanelState();
}

class _KubusNearbyArtPanelState extends State<KubusNearbyArtPanel> {
  KubusNearbyArtSort _sort = KubusNearbyArtSort.nearest;
  bool _useGrid = false;
  late final FocusNode _nearbyPeekFocusNode =
      FocusNode(debugLabel: 'Nearby sheet title');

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
    _nearbyPeekFocusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant KubusNearbyArtPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filterState != widget.filterState ||
        oldWidget.searchQuery != widget.searchQuery) {
      _sort = KubusNearbyArtSort.nearest;
    }
    if (widget.artworks.length < 2) _useGrid = false;
  }

  void _setInteracting(bool value) {
    widget.onInteractingChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final content = KubusNearbyArtPanelBody(
      controller: widget.controller,
      layout: widget.layout,
      artworks: widget.artworks,
      allArtworks: widget.allArtworks,
      markers: widget.markers,
      basePosition: widget.basePosition,
      markerRead: widget.markerRead,
      countKnown: widget.countKnown,
      displayCount: widget.displayCount,
      resultsLoading: widget.resultsLoading,
      onRetry: widget.onRetry,
      location: widget.location,
      viewportScope: widget.viewportScope,
      radiusKm: widget.radiusKm,
      titleKey: widget.titleKey,
      headerMeasurementKey: widget.headerMeasurementKey,
      expandedHeaderKey: widget.expandedHeaderKey,
      firstRowKey: widget.firstRowKey,
      collapsedHeight: widget.collapsedHeight,
      discoveryProgress: widget.discoveryProgress,
      sort: _sort,
      useGrid: _useGrid,
      accentColor: themeProvider.accentColor,
      onClose: widget.onClose,
      onRadiusTap: widget.onRadiusTap,
      onExpand: widget.onExpand,
      nearbyPeekFocusNode: _nearbyPeekFocusNode,
      scrollController: _effectiveScrollController,
      onSortChanged: (value) => setState(() => _sort = value),
      onToggleGrid: () => setState(() => _useGrid = !_useGrid),
      programmeVenues: widget.programmeVenues,
      filterState: widget.filterState ?? KubusMapFilterState.defaults(),
      searchQuery: widget.searchQuery,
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
