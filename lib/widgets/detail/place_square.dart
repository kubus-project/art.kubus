import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';

import '../../core/app_route_observer.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../providers/tile_providers.dart';
import '../../utils/kubus_family_tokens.dart';
import '../art_map_view.dart';
import '../common/kubus_tap_area.dart';
import '../map/dialogs/kubus_map_attribution_dialog.dart';
import '../map/kubus_map_chrome.dart';
import '../map/map_record_drawing.dart';
import '../map/marker_model.dart';

/// "Open on map" and the page's other written links: 15, bold, underlined, in
/// the family action colour.
TextStyle placeLinkStyle(BuildContext context) =>
    KubusFamilyType.of(context).smallStrong.copyWith(
          color: KubusFamilyColors.of(context).active,
          decoration: TextDecoration.underline,
        );

typedef PlaceSquareMapBuilder = Widget Function(
  BuildContext context, {
  required VoidCallback onStyleLoaded,
  required ValueChanged<String> onStyleFailure,
});

/// A small, static map square for an artwork record.
///
/// The caller owns opening the full map. This square only owns its short-lived
/// MapLibre view while it is visible and its route is current.
class PlaceSquare extends StatefulWidget {
  const PlaceSquare({
    super.key,
    required this.marker,
    required this.size,
    required this.onOpenMap,
    this.showOpenLink = true,
    @visibleForTesting this.mapBuilder,
    @visibleForTesting this.forceStaticFallback = false,
  });

  final ArtMarker marker;
  final double size;
  final VoidCallback onOpenMap;

  /// Off where the page writes "Open on map" beside the square.
  final bool showOpenLink;

  /// Injects a deterministic map surface for lifecycle tests.
  @visibleForTesting
  final PlaceSquareMapBuilder? mapBuilder;

  /// Draws the no-map surface for visual frame capture.
  @visibleForTesting
  final bool forceStaticFallback;

  @visibleForTesting
  static bool shouldUseStaticFallback({
    required bool isWeb,
    required TargetPlatform platform,
  }) =>
      isWeb && platform == TargetPlatform.iOS;

  @override
  State<PlaceSquare> createState() => _PlaceSquareState();
}

class _PlaceSquareState extends State<PlaceSquare> with RouteAware {
  static const double _isometricPitch = 54.736;
  static const double _isometricBearing = 18;

  final Object _leaseToken = Object();
  ml.MapLibreMapController? _controller;
  ScrollPosition? _scrollPosition;
  PageRoute<dynamic>? _route;
  bool _afterFirstFrame = false;
  bool _inViewport = false;
  bool _routeCovered = false;
  bool _mapReady = false;
  bool _mapFailed = false;
  bool _tilesAvailable = false;
  bool _visibilityCheckScheduled = false;

  bool get _staticFallback =>
      widget.forceStaticFallback ||
      PlaceSquare.shouldUseStaticFallback(
        isWeb: kIsWeb,
        platform: defaultTargetPlatform,
      );

  bool get _mayOwnMap =>
      _afterFirstFrame &&
      _inViewport &&
      !_routeCovered &&
      !_staticFallback &&
      !_mapFailed &&
      (_tilesAvailable || widget.mapBuilder != null);

  @override
  void initState() {
    super.initState();
    _PlaceSquareMapLease.owner.addListener(_onLeaseChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _afterFirstFrame = true);
      _scheduleVisibilityCheck();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tilesAvailable = context.read<TileProviders?>() != null;

    final scrollPosition = Scrollable.maybeOf(context)?.position;
    if (!identical(scrollPosition, _scrollPosition)) {
      _scrollPosition?.removeListener(_scheduleVisibilityCheck);
      _scrollPosition = scrollPosition;
      _scrollPosition?.addListener(_scheduleVisibilityCheck);
    }

    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      if (_route != null) appRouteObserver.unsubscribe(this);
      _route = route is PageRoute<dynamic> ? route : null;
      if (_route != null) appRouteObserver.subscribe(this, _route!);
    }
    _routeCovered = route?.isCurrent == false;
    _scheduleVisibilityCheck();
  }

  @override
  void didUpdateWidget(covariant PlaceSquare oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.marker.id != widget.marker.id) {
      _mapReady = false;
      _mapFailed = false;
    }
    _scheduleVisibilityCheck();
  }

  @override
  void didPushNext() {
    _routeCovered = true;
    _mapReady = false;
    _syncLease();
    if (mounted) setState(() {});
  }

  @override
  void didPopNext() {
    _routeCovered = false;
    _scheduleVisibilityCheck();
  }

  void _onLeaseChanged() {
    if (!mounted) return;
    if (_mayOwnMap && _PlaceSquareMapLease.owner.value == null) {
      _PlaceSquareMapLease.acquire(_leaseToken);
    }
    setState(() {});
  }

  void _syncLease() {
    if (_mayOwnMap) {
      _PlaceSquareMapLease.acquire(_leaseToken);
    } else {
      _PlaceSquareMapLease.release(_leaseToken);
    }
  }

  void _scheduleVisibilityCheck() {
    if (_visibilityCheckScheduled) return;
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      if (!mounted) return;
      final nextVisible = _isInsideViewport();
      if (nextVisible != _inViewport) {
        setState(() => _inViewport = nextVisible);
      }
      _syncLease();
    });
  }

  bool _isInsideViewport() {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return false;
    }
    final position = _scrollPosition;
    if (position == null) return true;

    try {
      final viewport = RenderAbstractViewport.of(renderObject);
      final leading = viewport.getOffsetToReveal(renderObject, 0).offset;
      final extent = position.axis == Axis.vertical
          ? renderObject.size.height
          : renderObject.size.width;
      return leading + extent > position.pixels &&
          leading < position.pixels + position.viewportDimension;
    } catch (_) {
      // Some nested, non-viewport scrollables do not expose a reveal target.
      // Do not start a GPU view when visibility could not be established.
      return false;
    }
  }

  void _onStyleLoaded() {
    if (!mounted || !_PlaceSquareMapLease.owns(_leaseToken)) return;
    if (!_mapReady) setState(() => _mapReady = true);
  }

  /// Streets and the river only, as drawn: names cut by a square this small
  /// say nothing, and the place stands in words beside it.
  Future<void> _showWithoutNames() async {
    final controller = _controller;
    try {
      for (final id in await controller?.getLayerIds() ?? const <dynamic>[]) {
        if (_nameLayer.hasMatch('$id')) {
          await controller!.setLayerVisibility('$id', false);
        }
      }
    } catch (_) {
      // The map is shown with its names.
    }
    _onStyleLoaded();
  }

  static final _nameLayer = RegExp('^(roadname|watername|place)_');

  void _onStyleFailure(String _) {
    if (!mounted) return;
    setState(() {
      _mapFailed = true;
      _mapReady = false;
    });
    _syncLease();
  }

  Widget _buildMap(BuildContext context) {
    final tiles = context.read<TileProviders?>();
    if (tiles == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // A picture of the place: nothing in it answers the keyboard.
    return ExcludeFocus(
      child: ArtMapView(
        initialCenter: widget.marker.position,
        initialZoom: 15,
        initialTilt: _isometricPitch,
        initialBearing: _isometricBearing,
        minZoom: 15,
        maxZoom: 15,
        isDarkMode: isDark,
        styleAsset: tiles.mapStyleAsset(isDarkMode: isDark),
        attributionButtonPosition: ml.AttributionButtonPosition.bottomLeft,
        onMapCreated: (controller) => _controller = controller,
        onStyleLoaded: () => unawaited(_showWithoutNames()),
        onStyleFailure: _onStyleFailure,
        rotateGesturesEnabled: false,
        scrollGesturesEnabled: false,
        zoomGesturesEnabled: false,
        tiltGesturesEnabled: false,
        compassEnabled: false,
      ),
    );
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _scrollPosition?.removeListener(_scheduleVisibilityCheck);
    _PlaceSquareMapLease.owner.removeListener(_onLeaseChanged);
    _PlaceSquareMapLease.release(_leaseToken);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mapMounted = _mayOwnMap && _PlaceSquareMapLease.owns(_leaseToken);
    final colors = KubusFamilyColors.of(context);

    return Semantics(
      container: true,
      explicitChildNodes: true,
      button: true,
      label: l10n.commonOpenOnMap,
      onTap: widget.onOpenMap,
      child: KubusTapArea(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpenMap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: widget.size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: colors.ground),
                  if (mapMounted)
                    ExcludeSemantics(
                      child: widget.mapBuilder?.call(
                            context,
                            onStyleLoaded: _onStyleLoaded,
                            onStyleFailure: _onStyleFailure,
                          ) ??
                          _buildMap(context),
                    ),
                  if (!mapMounted || !_mapReady)
                    CustomPaint(
                      key: const Key('place-square-ground'),
                      painter: PlaceGroundPainter(
                        ground: colors.panel,
                        line: colors.offset,
                      ),
                    ),
                  if (mapMounted)
                    Positioned.fill(
                      child: KubusTapArea(
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onOpenMap,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  if (mapMounted)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: KubusMapAttributionControl(
                        compact: true,
                        minHeight: 44,
                        semanticsLabel: l10n.mapAttributionsTitle,
                        onPressed: () => unawaited(
                          showKubusMapAttributionDialog(context),
                        ),
                      ),
                    ),
                  IgnorePointer(
                    child: ExcludeSemantics(
                      child: Center(
                        child: _PlaceSquareMarkerModel(marker: widget.marker),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.showOpenLink) const SizedBox(height: 8),
            if (widget.showOpenLink)
              ExcludeSemantics(
                child: Text(
                  l10n.commonOpenOnMap,
                  style: placeLinkStyle(context),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The ground a place stands on where no map is shown: while one loads, when
/// it fails, and in an iPhone's browser, which gets no second live map. The
/// family's own lattice, no streets nobody has surveyed.
class PlaceGroundPainter extends CustomPainter {
  const PlaceGroundPainter({required this.ground, required this.line});

  final Color ground;
  final Color line;

  /// Half a cell across; a cell is as steep as the map's own view.
  static const double _halfCell = 34;
  static const double _slope = .57735;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(area)
      ..drawRect(area, Paint()..color = ground);
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 1;
    // The foot of the marker, not its picture, stands in the middle of a cell.
    final middle = area.center.translate(0, 16);
    final rise = size.width / 2 * _slope;
    const step = 2 * _halfCell * _slope;
    final reach = ((size.height / 2 + 16 + rise) / step).ceil();
    for (var i = -reach; i <= reach; i++) {
      final y = middle.dy + (i + .5) * step;
      canvas
        ..drawLine(Offset(0, y - rise), Offset(size.width, y + rise), stroke)
        ..drawLine(Offset(0, y + rise), Offset(size.width, y - rise), stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PlaceGroundPainter oldDelegate) =>
      oldDelegate.ground != ground || oldDelegate.line != line;
}

class _PlaceSquareMapLease {
  static final ValueNotifier<Object?> owner = ValueNotifier<Object?>(null);

  static bool owns(Object token) => identical(owner.value, token);

  static void acquire(Object token) {
    if (owner.value == null || owns(token)) owner.value = token;
  }

  static void release(Object token) {
    if (owns(token)) owner.value = null;
  }
}

class _PlaceSquareMarkerModel extends StatelessWidget {
  const _PlaceSquareMarkerModel({required this.marker});

  final ArtMarker marker;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final model = MarkerModel.forMarker(marker);
    final cached = MarkerModelSheet.cached(isDark);
    return FutureBuilder<MarkerModelSheet>(
      future: MarkerModelSheet.load(isDark),
      initialData: cached,
      builder: (context, snapshot) {
        final sheet = snapshot.data ?? MarkerModelSheet.cached(isDark);
        if (sheet != null) return sheet.drawing(model.image(selected: true));
        return SizedBox.square(
          dimension: 56,
          child: MapRecordDrawing(
            type: marker.type,
            recordId: marker.artworkId ?? marker.id,
          ),
        );
      },
    );
  }
}
