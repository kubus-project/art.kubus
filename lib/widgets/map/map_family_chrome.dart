import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../features/map/shared/map_marker_read.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_whole_words.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../inline_loading.dart';
import 'map_after_delay.dart';
import '../navigation/kubus_family_header.dart';
import '../search/kubus_search_controller.dart';
import 'dialogs/kubus_map_attribution_dialog.dart';

class MapSquare extends StatelessWidget {
  const MapSquare(this.label, this.glyph, this.press,
      {super.key,
      this.color,
      this.selected,
      this.child,
      this.size = 24,
      this.alignInkToEnd = false});
  final String label;
  final KubusGlyph? glyph;
  final VoidCallback? press;
  final Color? color;
  final bool? selected;
  final Widget? child;
  final double size;
  final bool alignInkToEnd;
  @override
  Widget build(BuildContext context) => KubusPressable(
      label: label,
      tooltip: label,
      selected: selected,
      onPressed: press,
      focusGap: -2,
      child: SizedBox.square(
          dimension: 48,
          child: Align(
              alignment: alignInkToEnd
                  ? AlignmentDirectional.centerEnd
                  : Alignment.center,
              child: child ?? KubusIcon(glyph!, color: color, size: size))));
}

class MapSearchRow extends StatefulWidget {
  const MapSearchRow(
      {super.key,
      required this.controller,
      required this.focus,
      required this.filters,
      required this.toggle,
      this.filterKey,
      this.onSubmitted,
      this.open = false,
      this.desktop = false});
  final KubusSearchController controller;
  final FocusNode focus;
  final ValueChanged<String>? onSubmitted;
  final int filters;
  final Key? filterKey;
  final VoidCallback toggle;
  final bool open, desktop;
  static double height(BuildContext context) =>
      math.max(48, MediaQuery.textScalerOf(context).scale(23) + 8);
  @override
  State<MapSearchRow> createState() => _MapSearchRowState();
}

class _MapSearchRowState extends State<MapSearchRow> {
  /// Field, Clear, filter: one spoken order that does not depend on what is
  /// drawn. A field that changes its place in it loses its focus in a browser,
  /// and with it every letter typed after the results opened.
  static OrdinalSortKey _order(double at) =>
      OrdinalSortKey(at, name: 'map_search');

  final link = LayerLink();
  void sync() =>
      widget.controller.updateFieldFocus(link, widget.focus.hasFocus);
  @override
  void initState() {
    super.initState();
    widget.focus.addListener(sync);
  }

  @override
  void didUpdateWidget(MapSearchRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focus != widget.focus ||
        oldWidget.controller != widget.controller) {
      oldWidget.focus.removeListener(sync);
      oldWidget.controller.updateFieldFocus(link, false);
      widget.focus.addListener(sync);
      if (widget.focus.hasFocus) sync();
    }
  }

  @override
  void dispose() {
    widget.focus.removeListener(sync);
    widget.controller.updateFieldFocus(link, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final l = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final filterInk = widget.open ? colors.ink : colors.ground;
    return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 13,
        children: [
          if (!widget.desktop)
            const SizedBox.square(dimension: 48, child: KubusFamilySquare()),
          Expanded(
              child: KubusOffsetBlock(
                  child: CompositedTransformTarget(
                      link: link,
                      child: LayoutBuilder(builder: (context, box) {
                        controller.reportFieldWidth(link, box.maxWidth);
                        final scaler = MediaQuery.textScalerOf(context);
                        final tight = box.maxWidth < scaler.scale(202);
                        // Allow for the leading inset, search icon and gap.
                        const inset = 13.0, icon = 20.0, gap = 8.0;
                        // Measure only when layout changes, outside the query listener.
                        bool fits(TextStyle style) =>
                            TextPainter.computeWidth(
                                text: TextSpan(
                                    text: l.mapSearchFieldHint, style: style),
                                textDirection: Directionality.of(context),
                                textScaler: scaler) <=
                            box.maxWidth - (inset + icon + gap);
                        final smaller = !tight && !fits(type.body);
                        final compact = tight || (smaller && !fits(type.small));
                        return ListenableBuilder(
                            listenable: controller,
                            builder: (context, _) {
                              final clear = controller.state.query.isNotEmpty;
                              return Container(
                                  height: MapSearchRow.height(context),
                                  // The one edge every search field has while
                                  // it is written in. The box is always there:
                                  // one that came with the focus would give
                                  // the field a new place and drop its words.
                                  foregroundDecoration: BoxDecoration(
                                      border: widget.focus.hasFocus
                                          ? Border.all(
                                              color: colors.active, width: 2)
                                          : null),
                                  child: Row(children: [
                                    const SizedBox(width: inset),
                                    if (!clear || !tight) ...[
                                      KubusIcon(KubusGlyph.search,
                                          size: icon,
                                          color: widget.focus.hasFocus
                                              ? colors.active
                                              : colors.secondary),
                                      const SizedBox(width: gap)
                                    ],
                                    // The leading icon yields to Clear on narrow screens.
                                    // Keep the focused editor and its keyboard connection.
                                    Expanded(
                                        key:
                                            const ValueKey('map_search_editor'),
                                        child: Semantics(
                                            container: true,
                                            sortKey: _order(0),
                                            label: l.mapSearchFieldLabel,
                                            child: TextField(
                                                controller:
                                                    controller.textController,
                                                focusNode: widget.focus,
                                                style: type.body
                                                    .copyWith(height: 1.2),
                                                cursorColor: colors.active,
                                                textInputAction:
                                                    TextInputAction.search,
                                                onChanged: (v) => controller
                                                    .onQueryChanged(context, v),
                                                onSubmitted:
                                                    widget.onSubmitted ??
                                                        (_) => controller
                                                            .onSubmitted(),
                                                // The row is the field. Override the app theme's
                                                // state borders as well as its default outline.
                                                decoration: InputDecoration(
                                                    isCollapsed: true,
                                                    contentPadding:
                                                        EdgeInsets.zero,
                                                    filled: false,
                                                    border: InputBorder.none,
                                                    enabledBorder:
                                                        InputBorder.none,
                                                    focusedBorder:
                                                        InputBorder.none,
                                                    disabledBorder:
                                                        InputBorder.none,
                                                    errorBorder:
                                                        InputBorder.none,
                                                    focusedErrorBorder:
                                                        InputBorder.none,
                                                    hintText: compact
                                                        ? l.commonSearch
                                                        : l.mapSearchFieldHint,
                                                    hintStyle: (smaller && !compact
                                                            ? type.small
                                                            : type.body)
                                                        .copyWith(
                                                            height: 1.2,
                                                            color: colors.secondary))))),
                                    if (clear)
                                      Semantics(
                                          container: true,
                                          sortKey: _order(1),
                                          child: MapSquare(
                                              l.mapClearSearchTooltip,
                                              KubusGlyph.close,
                                              () => controller
                                                  .clearQueryWithContext(
                                                      context),
                                              size: 18)),
                                  ]));
                            });
                      })))),
          Semantics(
              container: true,
              sortKey: _order(2),
              child: KubusOffsetBlock(
                  color: widget.open ? colors.ground : colors.ink,
                  child: MapSquare(
                      widget.open
                          ? l.mapHideFiltersTooltip
                          : widget.filters == 0
                              ? l.mapShowFiltersTooltip
                              : l.mapFilterActiveCountLabel(widget.filters),
                      null,
                      widget.toggle,
                      key: widget.filterKey,
                      selected: widget.open,
                      child: widget.filters > 0 &&
                              MediaQuery.textScalerOf(context).scale(15) > 19
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                  KubusIcon(KubusGlyph.filter,
                                      size: 16, color: filterInk),
                                  Text('${widget.filters}',
                                      style: type.smallStrong.copyWith(
                                          height: 1, color: filterInk))
                                ])
                          : Stack(alignment: Alignment.center, children: [
                              SizedBox.square(
                                  dimension: 48,
                                  child: Center(
                                      child: KubusIcon(KubusGlyph.filter,
                                          color: filterInk))),
                              if (widget.filters > 0)
                                Positioned(
                                    top: 0,
                                    right: 4,
                                    child: Text('${widget.filters}',
                                        style: type.smallStrong
                                            .copyWith(color: filterInk))),
                            ]))))
        ]);
  }
}

class MapNearbyPeek extends StatelessWidget {
  const MapNearbyPeek(
      {super.key,
      required this.count,
      required this.expand,
      this.countKnown,
      this.loading,
      this.read = MapMarkerRead.done,
      this.retry,
      this.titleKey,
      this.focusNode});
  final int count;
  final bool? countKnown;
  final bool? loading;
  final MapMarkerRead read;
  final VoidCallback? retry;
  final VoidCallback expand;
  final Key? titleKey;
  final FocusNode? focusNode;

  /// What this row and the map's credits leave free at the right. On a phone
  /// held sideways the tools reach down past the row: it ends before them.
  static double endInset(BuildContext context) =>
      besideTools(context) ? 21 + 48 + 13 : 21;

  static bool besideTools(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    return window.width > window.height && window.height < 440;
  }

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final c = KubusFamilyColors.of(context);
    final l = AppLocalizations.of(context)!;
    final near = l.mapFilterNearby;
    final failed = read == MapMarkerRead.failed;
    // The map supplies a settled snapshot when records and programme reads
    // have both completed. Direct callers retain the legacy marker-only rule.
    // After a failed read the bar says so and offers the retry, never an old
    // number.
    final known = !failed &&
        (countKnown ??
            (read == MapMarkerRead.done ||
                (read == MapMarkerRead.reading && count > 0)));
    final isLoading = loading ?? read == MapMarkerRead.reading;
    final unsaid = !known;
    // With no number to stand at its right end, the control ends at its word.
    final noLocation = read == MapMarkerRead.noLocation;
    final hugs = unsaid && (read == MapMarkerRead.overview || noLocation);
    final compact = MediaQuery.textScalerOf(context).scale(145) >
        (MediaQuery.sizeOf(context).width - 55) * 2 / 3;
    return Padding(
        padding: EdgeInsets.only(left: 21, right: endInset(context)),
        child: LayoutBuilder(builder: (context, box) {
          // The smallest phones: the words need the room of the glyph.
          final narrow = box.maxWidth < 300;
          return Row(spacing: 13, children: [
            _nearbyWidth(
                failed: failed,
                row: box.maxWidth,
                child: _hugged(
                    hugs,
                    KubusOffsetBlock(
                        child: KubusPressable(
                            key: titleKey,
                            label: !unsaid
                                ? l.mapCardNearbyCount(count)
                                : failed
                                    ? '$near: ${l.mapNearbyLoadFailed} '
                                        '${l.commonRetry}'
                                    : noLocation
                                        ? '$near: ${l.mapLocationUnavailableToast}'
                                        : read == MapMarkerRead.overview
                                            ? '$near: ${l.mapGlobeOpen}'
                                            : isLoading
                                                ? '$near: ${l.mapNearbyLooking}'
                                                : near,
                            onPressed: failed ? retry : expand,
                            focusNode: focusNode,
                            child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 55),
                                child: Padding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: failed ? 8 : 0),
                                    child: Row(spacing: 13, children: [
                                      if (!compact)
                                        const KubusIcon(KubusGlyph.list),
                                      Expanded(
                                          child: failed
                                              ? Wrap(
                                                  alignment: WrapAlignment
                                                      .spaceBetween,
                                                  spacing: 13,
                                                  children: [
                                                      Text(
                                                          l.mapNearbyLoadFailed,
                                                          style: type.control),
                                                      Text(l.commonRetry,
                                                          style: type.link.copyWith(
                                                              decoration:
                                                                  TextDecoration
                                                                      .underline,
                                                              decorationColor:
                                                                  c.active)),
                                                    ])
                                              : Text(near,
                                                  style: type.control,
                                                  maxLines: 1,
                                                  softWrap: false)),
                                      // The peek count is shown only when known.
                                      if (!unsaid)
                                        if (!compact)
                                          Text('$count',
                                              style: type.control
                                                  .copyWith(color: c.secondary))
                                        else
                                          const SizedBox.shrink()
                                      else if (isLoading)
                                        const MapAfterDelay(
                                            child: InlineLoading.square()),
                                    ]))))))),
            Expanded(
                flex: failed ? 2 : 1, child: MapRowCredits(narrow: narrow)),
          ]);
        }));
  }
}

/// The names of the map's sources, at the right end of the Nearby row. They
/// stand in the same place without the row while a card has put Nearby away: a
/// map is never without them.
class MapRowCredits extends StatelessWidget {
  const MapRowCredits({super.key, required this.narrow});

  /// The smallest phones: the words need the room of the glyph.
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final c = KubusFamilyColors.of(context);
    final credits = AppLocalizations.of(context)!.mapCredits;
    final line = MediaQuery.textScalerOf(context).scale(type.small.fontSize!) *
        (type.small.height ?? 1);
    // Only the paper takes the press; the map beside it stays the map.
    return Align(
        alignment: Alignment.centerRight,
        widthFactor: 1,
        heightFactor: 1,
        child: KubusPressable(
            label: credits,
            onPressed: () => unawaited(showKubusMapAttributionDialog(context)),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 55),
                // Paper under the words, as on the desktop map: they read over
                // any marker.
                child: Align(
                    alignment: Alignment.centerRight,
                    widthFactor: 1,
                    heightFactor: 1,
                    child: ColoredBox(
                        color: c.ground,
                        child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: narrow ? 5 : 8, vertical: 3),
                            child: LayoutBuilder(builder: (context, room) {
                              // No word is cut: with large text on a small
                              // phone, or in the low strip above the island,
                              // the sign stands alone, and the name is still
                              // read out.
                              final words = line <= room.maxHeight &&
                                  kubusWidestWord(
                                              context, credits, type.small) +
                                          (narrow ? 0 : 16 + 5) <=
                                      room.maxWidth;
                              return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 5,
                                  children: [
                                    if (!narrow || !words)
                                      KubusIcon(KubusGlyph.info,
                                          size: 16, color: c.secondary),
                                    if (words)
                                      Flexible(
                                          child: Text(credits,
                                              style: type.small,
                                              textAlign: TextAlign.end)),
                                  ]);
                            })))))));
  }
}

/// Half of the row, and more only when the word and its count need it: "Nearby
/// 177" stays on one line on a 360 px phone. The retry words need the wider
/// half.
Widget _nearbyWidth(
        {required bool failed, required double row, required Widget child}) =>
    failed
        ? Expanded(flex: 3, child: child)
        : ConstrainedBox(
            constraints:
                BoxConstraints(minWidth: (row - 13) / 2, maxWidth: row * 2 / 3),
            child: IntrinsicWidth(child: child));

/// The control at its content's width, at the left of its half.
Widget _hugged(bool hugs, Widget child) => hugs
    ? Align(
        alignment: Alignment.centerLeft, child: IntrinsicWidth(child: child))
    : child;

class MapProximityNotice extends StatelessWidget {
  const MapProximityNotice(
      {super.key,
      required this.cover,
      required this.name,
      required this.meters,
      required this.view});
  final Widget cover;
  final String name;
  final int meters;
  final VoidCallback view;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final l = AppLocalizations.of(context)!;
    final large = MediaQuery.textScalerOf(context).scale(15) > 18;
    final copy = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.mapArArtworkNearbyTitle, style: type.small),
          Text('$name · ${l.commonDistanceM(meters)}', style: type.rowTitle)
        ]);
    final action = KubusPressable(
        label: l.commonView,
        onPressed: view,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 59),
            child: Center(
                widthFactor: 1,
                child: Text(l.commonView,
                    style: type.control.copyWith(
                        color: KubusFamilyColors.of(context).active,
                        decoration: TextDecoration.underline)))));
    return KubusOffsetBlock(
        child: large
            ? Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [copy, action]))
            : Row(children: [
                SizedBox.square(dimension: 64, child: cover),
                const SizedBox(width: 13),
                Expanded(child: copy),
                action,
                const SizedBox(width: 8)
              ]));
  }
}
