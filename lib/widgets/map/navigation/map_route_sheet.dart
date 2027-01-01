import 'package:flutter/material.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_offset_block.dart';
import '../../map_overlay_blocker.dart';
import '../map_family_chrome.dart';

class MapRouteHeader extends StatelessWidget {
  const MapRouteHeader(
      {super.key,
      required this.destination,
      required this.close,
      this.desktop = false});
  final String destination;
  final VoidCallback close;
  final bool desktop;
  @override
  Widget build(BuildContext context) {
    final t = KubusFamilyType.of(context);
    final button = MapSquare(
        AppLocalizations.of(context)!.commonClose, KubusGlyph.close, close);
    final row = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Row(children: [
          if (!desktop) button,
          SizedBox(width: desktop ? 21 : 8),
          Expanded(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(AppLocalizations.of(context)!.mapRouteFrom,
                    style: t.small),
                // Two lines at most: the route's panel begins under this
                // plate. A reader hears the whole name.
                Text(destination,
                    maxLines: desktop ? null : 2,
                    overflow: desktop ? null : TextOverflow.ellipsis,
                    style: t.rowTitle)
              ])),
          if (desktop) button else const SizedBox(width: 13)
        ]));
    return desktop
        ? row
        : MapOverlayBlocker(child: KubusOffsetBlock(child: row));
  }
}

class MapRouteSheet extends StatefulWidget {
  const MapRouteSheet(
      {super.key,
      required this.duration,
      required this.distance,
      required this.walkAction,
      required this.onWalk,
      required this.onExternal,
      required this.arrival,
      this.desktop = false,
      this.details,
      this.header});
  final String duration, distance, arrival, walkAction;
  final VoidCallback onWalk;
  final ValueChanged<String>? onExternal;
  final bool desktop;
  final Widget? details, header;
  @override
  State<MapRouteSheet> createState() => _MapRouteSheetState();
}

class _MapRouteSheetState extends State<MapRouteSheet> {
  int index = 0;
  bool following = false;
  final _instructions = GlobalKey();

  void _startFollowing() {
    widget.onWalk();
    if (!mounted) return;
    setState(() => following = true);
    final target = _instructions.currentContext;
    if (!widget.desktop && target != null) {
      Scrollable.ensureVisible(target, alignment: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final c = KubusFamilyColors.of(context);
    final modes = [l.mapRouteWalk, l.mapRouteBike, l.mapRouteCar];
    final active = widget.onExternal == null ? 0 : index;
    final walk = active == 0;
    final action = walk
        ? (following ? widget.walkAction : l.mapRouteStart)
        : l.mapRouteOpenGoogleMaps;
    final desktop = widget.desktop;
    final button = KubusPressable(
        label: action,
        onPressed: walk
            ? _startFollowing
            : () => widget.onExternal!(active == 1 ? 'bicycling' : 'driving'),
        child: Container(
            color: c.ink,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  KubusIcon(walk ? KubusGlyph.directions : KubusGlyph.external,
                      size: 16, color: c.ground),
                  Flexible(
                      child: Text(action,
                          style: t.control.copyWith(color: c.ground)))
                ])));
    final time =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.duration, style: desktop ? t.numeralLarge : t.numeral),
      Text(l.mapRouteArrival(widget.distance, widget.arrival), style: t.small)
    ]);
    return MapOverlayBlocker(child: LayoutBuilder(builder: (context, place) {
      // A phone on its side: Start stands beside the time, or it would be out
      // of sight under it.
      final low =
          !desktop && walk && place.maxHeight < 200 && place.maxWidth >= 270;
      return KubusOffsetBlock(
          child: SingleChildScrollView(
              primary: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (widget.header != null) widget.header!,
                Padding(
                    padding: EdgeInsets.fromLTRB(21, desktop ? 25 : 21, 21, 21),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (low)
                            // At the top, so that larger text under the time
                            // never pushes Start out of sight.
                            Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: time),
                                  const SizedBox(width: 13),
                                  SizedBox(width: 128, child: button)
                                ])
                          else if (walk)
                            time
                          else
                            Text(l.mapRouteExternalNotice, style: t.body),
                          SizedBox(height: desktop ? 17 : 9),
                          Wrap(spacing: 8, children: [
                            for (var i = 0;
                                i < (widget.onExternal == null ? 1 : 3);
                                i++)
                              KubusPressable(
                                  label: i == 0
                                      ? modes[i]
                                      : '${modes[i]} · ${l.artDetailNavigationGoogleMaps}',
                                  selected: active == i,
                                  onPressed: () => setState(() => index = i),
                                  child: Container(
                                      color: active == i ? c.ink : null,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 13, vertical: 11.5),
                                      child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          spacing: 4,
                                          children: [
                                            Flexible(
                                                child: Text(modes[i],
                                                    style: active == i
                                                        ? t.control.copyWith(
                                                            color: c.ground)
                                                        : t.body.copyWith(
                                                            height: 21 / 17,
                                                            color:
                                                                c.secondary))),
                                            if (i != 0)
                                              KubusIcon(KubusGlyph.external,
                                                  size: 14,
                                                  color: active == i
                                                      ? c.ground
                                                      : c.secondary)
                                          ])))
                          ]),
                          ConstrainedBox(
                              constraints: BoxConstraints(
                                  minHeight: desktop && !walk ? 25 : 38),
                              child: widget.onExternal != null && walk
                                  ? Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(l.mapRouteExternalModes,
                                          style: t.small
                                              .copyWith(color: c.secondary)))
                                  : null),
                          if (!low) button,
                          // The 21 above belong to the first instruction:
                          // it is scrolled to the panel's edge with them.
                          if (walk && widget.details != null)
                            Padding(
                                key: _instructions,
                                padding: const EdgeInsets.only(top: 21),
                                child: widget.details!)
                        ]))
              ])));
    }));
  }
}
