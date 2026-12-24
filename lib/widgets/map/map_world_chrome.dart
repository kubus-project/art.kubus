import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import '../../config/config.dart';
import '../../features/map/capabilities/kubus_map_capabilities.dart';
import '../../features/map/controller/kubus_map_controller.dart';
import '../../features/map/shared/map_spatial_framing.dart';
import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/map_marker_overview.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../map_overlay_blocker.dart';
import 'map_family_chrome.dart';
import 'dialogs/kubus_map_attribution_dialog.dart';
import '../navigation/kubus_family_header.dart';

bool isMapWorld(double zoom) =>
    KubusMapCapabilities.current.supportsGlobe &&
    zoom < MapSpatialFraming.regionMinZoom;

/// The overview contains exact counts and positions, but no city names.
/// Offer a zoom shortcut to the closest visible group to the settled centre.
MapMarkerOverviewNode? worldFocus(MapMarkerOverview? overview, LatLng center,
    bool Function(ArtMarkerType) visible) {
  MapMarkerOverviewNode? focus;
  var best = 5000000.0;
  for (final item in overview?.nodes ?? const <MapMarkerOverviewNode>[]) {
    final node = item
        .restrictedTo((key) => visible(ArtMarker.parseMarkerType(key, null)));
    if (node == null) continue;
    final meters = const Distance().as(LengthUnit.Meter, center, node.position);
    if (meters < best) {
      best = meters;
      focus = node;
    }
  }
  return focus;
}

class MapWorldCard extends StatelessWidget {
  const MapWorldCard(
      {super.key,
      required this.count,
      required this.zoom,
      this.name,
      this.desktop = false});
  final int count;
  final String? name;
  final VoidCallback zoom;
  final bool desktop;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!,
        t = KubusFamilyType.of(context),
        c = KubusFamilyColors.of(context);
    final title =
        [if (name != null) name!, l.mapGlobeRecords(count)].join(' · ');
    final info = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: desktop
                  ? t.subheading.copyWith(fontSize: 21, height: 1.24)
                  : t.rowTitle),
          Text(l.mapGlobeOpen, style: t.small)
        ]);
    final button = KubusPressable(
        label: l.mapZoomInTooltip,
        onPressed: zoom,
        child: Container(
            color: c.ink,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              KubusIcon(KubusGlyph.add, color: c.ground, size: 21),
              const SizedBox(width: 8),
              Flexible(
                  child: Text(l.mapZoomInTooltip,
                      style: t.control.copyWith(color: c.ground)))
            ])));
    return KubusOffsetBlock(
        child: Padding(
            padding: desktop
                ? const EdgeInsets.fromLTRB(21, 13, 16, 13)
                : const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
            child: LayoutBuilder(builder: (context, box) {
              if (desktop ||
                  box.maxWidth < 300 ||
                  MediaQuery.textScalerOf(context).scale(17) > 19) {
                return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      info,
                      const SizedBox(height: 5),
                      SizedBox(width: desktop ? 150 : null, child: button)
                    ]);
              }
              return Row(children: [
                Expanded(child: info),
                SizedBox(width: 112, child: button)
              ]);
            })));
  }
}

class MapWorldTools extends StatelessWidget {
  const MapWorldTools(
      {super.key,
      required this.controller,
      required this.locate,
      required this.create,
      required this.filters,
      required this.more});
  final KubusMapController controller;
  final VoidCallback locate, create, filters, more;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    void zoom(double by) {
      final camera = controller.camera;
      controller.animateTo(camera.center,
          zoom: (camera.zoom + by)
              .clamp(
                  MapSpatialFraming.globeMinZoomFor(MediaQuery.sizeOf(context)),
                  22.0)
              .toDouble());
    }

    return KubusOffsetBlock(child: LayoutBuilder(builder: (context, box) {
      final controls = [
        MapSquare(l.mapCenterOnMeTooltip, KubusGlyph.locate, locate),
        MapSquare(l.mapZoomInTooltip, KubusGlyph.add, () => zoom(1)),
        MapSquare(l.mapEmptyZoomOutAction, KubusGlyph.minus, () => zoom(-1)),
        MapSquare(l.mapResetBearingTooltip, KubusGlyph.compass,
            controller.resetBearing),
        if (AppConfig.markerWritesEnabled)
          MapSquare(l.mapAddMapMarkerTooltip, KubusGlyph.map, create),
        MapSquare(l.mapShowFiltersTooltip, KubusGlyph.layers, filters),
        MapSquare(l.mapToolsTitle, KubusGlyph.more, more)
      ];
      if (box.maxWidth < controls.length * 48) {
        return Wrap(alignment: WrapAlignment.spaceEvenly, children: controls);
      }
      return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: controls);
    }));
  }
}

/// Project only the settled selection. Rebuilding chrome does not schedule
/// a marker refresh or register any new map sources.
class MapWorldDesktop extends StatefulWidget {
  const MapWorldDesktop(
      {super.key,
      required this.controller,
      required this.overview,
      required this.map});
  final KubusMapController controller;
  final MapMarkerOverview? overview;
  final ml.MapLibreMapController? map;
  @override
  State<MapWorldDesktop> createState() => _MapWorldDesktopState();
}

class _MapWorldDesktopState extends State<MapWorldDesktop> {
  (KubusMapCameraState, LatLng?, Size, ml.MapLibreMapController?)? _frame;
  Future<Offset?>? _point;
  Future<Offset?> _project(ml.MapLibreMapController map, LatLng p) async {
    try {
      final point =
          await map.toScreenLocation(ml.LatLng(p.latitude, p.longitude));
      return Offset(point.x.toDouble(), point.y.toDouble());
    } catch (_) {
      // The platform view can be detached while a projection is outstanding.
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final node = worldFocus(widget.overview, controller.camera.center,
        controller.isMarkerTypeVisible);
    final map = widget.map;
    final frame =
        (controller.camera, node?.position, MediaQuery.sizeOf(context), map);
    if (frame != _frame) {
      _frame = frame;
      _point =
          node == null || map == null ? null : _project(map, node.position);
    }
    return FutureBuilder<Offset?>(
        future: _point,
        builder: (context, snapshot) {
          final anchor = snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null;
          return MapWorldPanel(
              anchor: anchor,
              showNote: controller.reduceMotion,
              focus: node == null
                  ? null
                  : MapWorldCard(
                      count: node.count,
                      desktop: true,
                      zoom: () => controller.animateTo(node.position,
                          zoom: controller.camera.zoom + 2)));
        });
  }
}

class MapWorldPanel extends StatelessWidget {
  const MapWorldPanel(
      {super.key,
      this.focus,
      this.tools,
      this.nearby,
      this.showNote = false,
      this.anchor});
  final Offset? anchor;
  final MapWorldCard? focus;
  final Widget? tools;
  final VoidCallback? nearby;
  final bool showNote;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!, t = KubusFamilyType.of(context);
    final note = Text(l.mapGlobeReducedMotion, style: t.small);
    if (tools == null) {
      return LayoutBuilder(builder: (context, box) {
        final point = anchor;
        final visible = point != null &&
            point.isFinite &&
            (Offset.zero & box.biggest).contains(point);
        final rightEdge = box.maxWidth - 362;
        final cardLeft =
            visible && point.dx > rightEdge - 30 ? 135.0 : rightEdge;
        final top = visible
            ? (point.dy - 68)
                .clamp(115.0,
                    box.maxHeight * .60 < 115 ? 115 : box.maxHeight * .60)
                .toDouble()
            : box.maxHeight * .426;
        final start = cardLeft == rightEdge ? point?.dx : cardLeft + 255;
        final end = cardLeft == rightEdge ? cardLeft : point?.dx;
        return Stack(children: [
          if (focus != null &&
              visible &&
              start != null &&
              end != null &&
              end > start)
            Positioned(
                left: start,
                width: end - start,
                top: point.dy,
                height: 1.5,
                child: IgnorePointer(
                    child:
                        ColoredBox(color: KubusFamilyColors.of(context).ink))),
          if (focus != null)
            Positioned(
                left: cardLeft,
                width: 255,
                top: top,
                child: MapOverlayBlocker(
                    child: ConstrainedBox(
                        constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * .45),
                        child: SingleChildScrollView(
                            clipBehavior: Clip.none, child: focus!)))),
          if (showNote)
            Positioned(
                left: MediaQuery.sizeOf(context).width * .347,
                right: 260,
                bottom: 40,
                child: IgnorePointer(child: note))
        ]);
      });
    }
    return MapOverlayBlocker(
        child: SingleChildScrollView(
            clipBehavior: Clip.hardEdge,
            padding: const EdgeInsets.only(right: 6, bottom: 6),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showNote) ...[note, const SizedBox(height: 14)],
                  if (focus != null) ...[focus!, const SizedBox(height: 23)],
                  tools!,
                  const SizedBox(height: 14),
                  KubusOffsetBlock(
                      child: KubusPressable(
                          label: l.mapNearbyArtTitle,
                          onPressed: nearby,
                          child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Row(children: [
                                const SizedBox(width: 8),
                                const KubusIcon(KubusGlyph.list),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: Text(l.mapNearbyArtTitle,
                                        style: t.control))
                              ]))))
                ])));
  }
}

MapWorldCard? mapWorldShortcut(
    KubusMapController controller, MapMarkerOverview? overview) {
  final node = worldFocus(
      overview, controller.camera.center, controller.isMarkerTypeVisible);
  if (node == null) return null;
  return MapWorldCard(
      count: node.count,
      zoom: () => controller.animateTo(node.position,
          zoom: controller.camera.zoom + 1.5));
}

Future<void> showWorldActions(BuildContext context,
    {required bool tilted, VoidCallback? toggle}) async {
  final l = AppLocalizations.of(context)!;
  final t = KubusFamilyType.of(context);
  await showModalBottomSheet<void>(
      context: context,
      backgroundColor: KubusFamilyColors.of(context).ground,
      shape: const RoundedRectangleBorder(),
      builder: (sheet) => SafeArea(
              child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox.square(dimension: 48, child: KubusFamilySquare()),
            if (toggle != null)
              ListTile(
                  title: Text(
                      tilted
                          ? l.mapIsometricViewDisableTooltip
                          : l.mapIsometricViewEnableTooltip,
                      style: t.control),
                  onTap: () {
                    Navigator.pop(sheet);
                    toggle();
                  }),
            ListTile(
                title: Text(l.mapCredits, style: t.control),
                onTap: () {
                  Navigator.pop(sheet);
                  showKubusMapAttributionDialog(context);
                }),
          ]))));
}
