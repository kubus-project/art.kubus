import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_square_title.dart';
import '../map_family_chrome.dart';
import 'kubus_nearby_art_panel_types.dart';
import '../../../utils/kubus_distance_format.dart';

class KubusNearbyArtPanelHeader extends StatelessWidget {
  const KubusNearbyArtPanelHeader({
    super.key,
    required this.layout,
    required this.titleKey,
    required this.measurementKey,
    required this.artworkCount,
    this.countKnown = true,
    this.showTools = true,
    this.showGrid = true,
    this.availableSorts,
    required this.discoveryProgress,
    required this.viewportScope,
    required this.radiusKm,
    required this.useGrid,
    required this.sort,
    required this.accentColor,
    required this.onClose,
    required this.onRadiusTap,
    required this.onExpand,
    this.collapseFocusNode,
    required this.onToggleGrid,
    required this.onSortChanged,
  });

  final KubusNearbyArtPanelLayout layout;
  final Key? titleKey;
  final Key? measurementKey;
  final int artworkCount;

  /// Whether [artworkCount] may be said yet.
  final bool countKnown;

  /// Off with no location and after a failed read without rows: there is
  /// nothing to order or narrow, and the sentence of the state below stands
  /// under the word.
  final bool showTools;
  final bool showGrid;
  final List<KubusNearbyArtSort>? availableSorts;
  final double? discoveryProgress;
  final bool viewportScope;
  final double radiusKm;
  final bool useGrid;
  final KubusNearbyArtSort sort;
  final Color accentColor;
  final VoidCallback? onClose;
  final VoidCallback? onRadiusTap;
  final VoidCallback? onExpand;
  final FocusNode? collapseFocusNode;
  final VoidCallback onToggleGrid;
  final ValueChanged<KubusNearbyArtSort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mobile = layout == KubusNearbyArtPanelLayout.mobileBottomSheet;
    final c = KubusFamilyColors.of(context);
    final t = KubusFamilyType.of(context);
    final radius = formatRadiusNumber(l10n, radiusKm);
    final km = l10n.commonDistanceKm(radius);
    final summary = viewportScope
        ? l10n.mapNearAreaCount(artworkCount)
        : l10n.mapNearRadiusCount(artworkCount, km);
    final label = discoveryProgress == null
        ? summary
        : l10n.mapNearProgress(summary, (discoveryProgress! * 100).round());
    final count = Text(countKnown ? label : '',
        style: t.smallStrong.copyWith(color: c.secondary));
    final order = sort == KubusNearbyArtSort.nearest
        ? l10n.mapSortNearest
        : sort.label(l10n);
    final sorts = availableSorts ?? KubusNearbyArtSort.values;
    final tools = Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 9,
        children: [
          if (onRadiusTap != null)
            KubusPressable(
                key: const ValueKey('nearby.radius'),
                label: viewportScope
                    ? l10n.mapFilterScopeCurrentViewport
                    : l10n.mapNearbyRadiusTooltip(radius),
                onPressed: onRadiusTap,
                child: ColoredBox(
                    color: c.ink,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 11.5),
                        child: Text(viewportScope ? l10n.mapNearArea : km,
                            style: t.control.copyWith(color: c.ground))))),
          if (!mobile &&
              radiusKm < 10 &&
              !viewportScope &&
              MediaQuery.textScalerOf(context).scale(17) <= 17)
            const SizedBox(width: 32),
          if (showGrid)
            MapSquare(
                useGrid
                    ? l10n.mapShowListViewTooltip
                    : l10n.mapShowGridViewTooltip,
                useGrid ? KubusGlyph.layers : KubusGlyph.list,
                onToggleGrid),
          if (sorts.length > 1)
            PopupMenuButton<KubusNearbyArtSort>(
                tooltip: l10n.mapSortResultsTooltip,
                onSelected: onSortChanged,
                initialValue: sort,
                itemBuilder: (context) => [
                      for (final s in sorts)
                        PopupMenuItem(
                            value: s, child: Text(s.label(l10n), style: t.body))
                    ],
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          Flexible(child: Text(order, style: t.smallStrong)),
                          const KubusIcon(KubusGlyph.chevron, size: 14)
                        ]))),
        ]);
    final narrow = MediaQuery.sizeOf(context).width < 390;
    final large = MediaQuery.textScalerOf(context).scale(17) > 22;
    // A phone held sideways has no height for the word in squares: a small
    // word stands beside the tools, and the first row is in sight.
    final sideBySide =
        mobile && showTools && !large && MapNearbyPeek.besideTools(context);
    // A large phone on its side has the wide window's panel, as low as a
    // phone's: the small word and the count share the first line.
    final lowPanel =
        !mobile && onClose != null && MapNearbyPeek.besideTools(context);
    final plainTitle = t.rowTitle.copyWith(fontSize: 21, height: 25 / 21);
    final word = sideBySide || lowPanel
        ? Semantics(
            header: true, child: Text(l10n.mapNearTitle, style: plainTitle))
        : KubusSquareTitle(
            title: l10n.mapNearTitle,
            // The desktop header has 205 px between the title and tool origins.
            // Let the square font step down for longer translated headings.
            maxWidth: !mobile
                ? 218
                // Without the tools the word steps down on a narrow phone and with
                // large text, and once more with both, so that the actions stay
                // inside the half-open sheet.
                : showTools || !narrow && !large
                    ? null
                    : narrow && large
                        ? 160
                        : 190,
            square: mobile ? 8 : 10,
            // With nothing between them the sentence is the next thing.
            contentGap: showTools ? 0 : KubusSpace.s34);
    final title = KeyedSubtree(
        key: titleKey,
        child: onExpand == null
            ? word
            : MergeSemantics(
                child: Semantics(
                  header: true,
                  child: KubusPressable(
                    label: '${l10n.mapNearTitle}, ${l10n.commonCollapse}',
                    focusNode: collapseFocusNode,
                    onPressed: () {
                      onExpand!();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        final focusNode = collapseFocusNode;
                        if (focusNode?.context != null) {
                          focusNode!.requestFocus();
                        }
                      });
                    },
                    child: word,
                  ),
                ),
              ));
    return Padding(
        key: measurementKey,
        padding: const EdgeInsets.symmetric(horizontal: 21),
        child: LayoutBuilder(builder: (context, box) {
          if (sideBySide) {
            return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  SizedBox(width: 110, child: title),
                  const SizedBox(width: 21),
                  Expanded(child: tools),
                  const SizedBox(width: 13),
                  count,
                ]));
          }
          if (lowPanel) {
            return Padding(
                padding: const EdgeInsets.only(top: 5, bottom: 8),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        title,
                        const SizedBox(width: 13),
                        Expanded(child: count),
                        MapSquare(l10n.commonClose, KubusGlyph.close, onClose!,
                            alignInkToEnd: true)
                      ]),
                      if (showTools) tools
                    ]));
          }
          if (!mobile &&
              showTools &&
              box.maxWidth >= 280 &&
              MediaQuery.textScalerOf(context).scale(17) <= 17 &&
              radiusKm < 10 &&
              !viewportScope &&
              sort == KubusNearbyArtSort.nearest) {
            return SizedBox(
                height: 314,
                child: Stack(children: [
                  Positioned(
                      top: 6,
                      left: 0,
                      right: 0,
                      child: Row(children: [
                        Expanded(child: count),
                        if (onClose != null)
                          MapSquare(l10n.commonClose, KubusGlyph.close, onClose,
                              alignInkToEnd: true)
                      ])),
                  Positioned(top: 29, left: 0, right: 0, child: title),
                  Positioned(top: 234, left: 0, right: 0, child: tools)
                ]));
          }
          if (box.maxWidth >= 318 &&
              mobile &&
              showTools &&
              !l10n.localeName.startsWith('sl') &&
              !viewportScope &&
              radiusKm < 10 &&
              sort == KubusNearbyArtSort.nearest &&
              MediaQuery.textScalerOf(context).scale(17) <= 17) {
            return SizedBox(
                height: 190,
                child: Stack(children: [
                  Positioned(top: 3, left: 0, right: 0, child: title),
                  // The number stands in the word's corner and leaves its
                  // taps to the word.
                  Positioned(
                      top: 13, left: 0, child: IgnorePointer(child: count)),
                  Positioned(top: 92, left: 129, right: 0, child: tools)
                ]));
          }
          return Padding(
              padding: EdgeInsets.only(
                  // The sheet's handle is room enough above a lone word.
                  top: mobile && !showTools ? 0 : 13,
                  bottom: showTools ? 21 : 0),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showTools || onClose != null)
                      Row(children: [
                        Expanded(child: count),
                        if (onClose != null)
                          MapSquare(l10n.commonClose, KubusGlyph.close, onClose,
                              alignInkToEnd: !mobile)
                      ]),
                    title,
                    if (showTools) tools
                  ]));
        }));
  }
}
