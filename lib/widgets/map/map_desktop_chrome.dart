import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../map_overlay_blocker.dart';
import '../search/kubus_search_controller.dart';
import 'map_family_chrome.dart';

class MapDesktopFrame {
  MapDesktopFrame(double width, double islandInset)
      : left = math.max(islandInset,
            width >= 1200 ? 40 + ((width - 59) / 12).floorToDouble() : 117),
        panelWidth = math.min(324, math.max(210, width - 252));
  final double left, panelWidth;
  // Keep the 348 px card, marker and leader out of both fixed columns.
  bool fitsSelection(double viewport) =>
      viewport - (left + panelWidth + 21) - 109 >= 348 + 120;
  static const double top = 122, edge = 40;
}

class MapDesktopHeader extends StatelessWidget {
  const MapDesktopHeader(
      {super.key,
      required this.frame,
      required this.controller,
      required this.focus,
      required this.filters,
      required this.toggle,
      required this.open,
      this.fieldKey,
      this.filterKey,
      this.onSubmitted,
      this.strip});
  final MapDesktopFrame frame;
  final KubusSearchController controller;
  final FocusNode focus;
  final ValueChanged<String>? onSubmitted;
  final int filters;
  final Key? fieldKey, filterKey;
  final VoidCallback toggle;
  final bool open;
  final Widget? strip;
  @override
  Widget build(BuildContext context) => Positioned(
      top: MapDesktopFrame.edge + MediaQuery.viewPaddingOf(context).top,
      left: frame.left,
      right: 109,
      child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 21,
          children: [
            SizedBox(
                width: frame.panelWidth,
                child: MapOverlayBlocker(
                    child: MapSearchRow(
                        key: fieldKey,
                        controller: controller,
                        focus: focus,
                        filters: filters,
                        toggle: toggle,
                        open: open,
                        filterKey: filterKey,
                        onSubmitted: onSubmitted,
                        desktop: true))),
            if (strip != null)
              Expanded(
                  child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.hardEdge,
                      child: MapOverlayBlocker(child: strip!)))
          ]));
}

/// The places in view did not load: said on the map itself, since the list
/// that also says it may be closed.
class MapDesktopReadFailed extends StatelessWidget {
  const MapDesktopReadFailed({super.key, required this.retry});
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return MapOverlayBlocker(
        child: KubusOffsetBlock(
            child: Semantics(
                liveRegion: true,
                child: KubusPressable(
                    label: '${l.mapNearbyLoadFailed} ${l.commonRetry}',
                    onPressed: retry,
                    child: Container(
                        constraints:
                            const BoxConstraints(minHeight: 48, maxWidth: 360),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 8),
                        child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 13,
                            children: [
                              const KubusIcon(KubusGlyph.list),
                              Flexible(
                                  child: Wrap(spacing: 13, children: [
                                Text(l.mapNearbyLoadFailed,
                                    style: type.control),
                                Text(l.commonRetry,
                                    style: type.link.copyWith(
                                        decoration: TextDecoration.underline))
                              ]))
                            ]))))));
  }
}

class MapDesktopCredit extends StatelessWidget {
  const MapDesktopCredit({super.key, required this.open});
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context)!.mapCredits;
    final colors = KubusFamilyColors.of(context);
    return MapOverlayBlocker(
        child: KubusPressable(
            label: label,
            onPressed: open,
            // Paper under the words, so they read over any geography. No
            // offset block: it would be louder than a credit this small.
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Align(
                    alignment: Alignment.bottomRight,
                    widthFactor: 1,
                    heightFactor: 1,
                    child: ColoredBox(
                        color: colors.ground,
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 5,
                                children: [
                                  KubusIcon(KubusGlyph.info,
                                      size: 16, color: colors.secondary),
                                  Text(label,
                                      style: KubusFamilyType.of(context)
                                          .small
                                          .copyWith(color: colors.secondary))
                                ])))))));
  }
}
