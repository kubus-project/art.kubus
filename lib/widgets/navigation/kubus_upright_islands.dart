import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_offset_block.dart';
import 'kubus_family_header.dart';
import 'kubus_island.dart';
import 'kubus_island_side_tooltip_mount.dart';
import 'kubus_island_entries.dart';
import 'kubus_place.dart';

/// The family square and the icon plates at the left edge of the window.
/// Short windows omit the second plate. All places remain in the open island.
class KubusUprightIslands extends StatelessWidget {
  const KubusUprightIslands({
    super.key,
    required this.selected,
    required this.onPressed,
    required this.onOpen,
    this.onBack,
    this.onPicture = false,
    this.squareKey,
  });

  final Set<KubusPlace> selected;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;

  /// Leaves a page opened over a place. Back then stands where the family
  /// square is; the open island still lists the family.
  final VoidCallback? onBack;

  /// See [KubusUprightIslandLayout.onPicture].
  final bool onPicture;
  final Key? squareKey;

  @override
  Widget build(BuildContext context) {
    return KubusUprightIslandLayout(
      entries:
          watchKubusIslandEntries(context, selected: selected, desktop: true),
      onPressed: onPressed,
      onOpen: onOpen,
      onBack: onBack,
      onPicture: onPicture,
      squareKey: squareKey,
    );
  }
}

/// Shared by the connected rail and boards with their own sample entries.
class KubusUprightIslandLayout extends StatelessWidget {
  const KubusUprightIslandLayout({
    super.key,
    required this.entries,
    required this.onPressed,
    required this.onOpen,
    this.onBack,
    this.onPicture = false,
    this.squareKey,
  });

  final List<KubusIslandEntry> entries;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;
  final VoidCallback? onBack;

  /// A photograph or the map lies under the top square, which then stands on
  /// its plate and offset block. On plain ground it is the sign alone.
  final bool onPicture;
  final Key? squareKey;

  static const double _familySquareTopThreshold = 700;

  static ({
    double pitch,
    double squareTop,
    double top,
    double contentHeight,
    double plateSpacing,
    bool showSecond,
  }) _plan({
    required double height,
    required int mainCount,
    required int besideCount,
    required double depth,
  }) {
    final joinedHeight = KubusIslandMetrics.cell +
        KubusIslandMetrics.uprightIcons(mainCount) +
        depth;
    final plateSpacing =
        KubusIslandMetrics.uprightPlateSpacing(offsetDepth: depth);
    final second = plateSpacing + KubusIslandMetrics.uprightIcons(besideCount);
    bool fitsApart(double air) => height >= joinedHeight + depth + 3 * air;
    final joined = !fitsApart(KubusSpace.s8);
    final pitch = height < joinedHeight
        ? KubusIslandMetrics.compactCell
        : KubusIslandMetrics.cell;
    final mainHeight = KubusIslandMetrics.uprightIcons(mainCount, pitch: pitch);
    // Five places cannot all fit below this height at the minimum target
    // size, so the joined square, plate and offset scroll as one.
    final contentHeight = math.max(height, pitch + mainHeight + depth);
    final margin = fitsApart(KubusSpace.s21) ? KubusSpace.s21 : KubusSpace.s8;
    final squareTop = joined
        ? ((contentHeight - pitch - mainHeight - depth) / 2).floorToDouble()
        : height >= _familySquareTopThreshold
            ? KubusFamilySquare.top
            : margin;
    final from = squareTop + pitch + (joined ? 0 : depth + margin);
    final free = contentHeight - from - (joined ? 0 : margin) - depth;
    final showSecond = mainHeight + second <= free;
    final length = mainHeight + (showSecond ? second : 0);
    final top = math.max(from, ((contentHeight - length) / 2).floorToDouble());
    return (
      pitch: pitch,
      squareTop: squareTop,
      top: top,
      contentHeight: contentHeight,
      plateSpacing: plateSpacing,
      showSecond: showSecond,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final main = [
      for (final entry in entries)
        if (KubusPlace.main.contains(entry.place)) entry,
    ];
    final beside = [
      for (final place in KubusPlace.beside)
        ...entries.where((entry) => entry.place == place),
    ];
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final depth = KubusOffsetBlock.depthOf(context);
    return Padding(
        padding: EdgeInsets.only(
          top: viewPadding.top,
          bottom: math.max(viewPadding.bottom, viewInsets.bottom),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            final plan = _plan(
              height: height,
              mainCount: main.length,
              besideCount: beside.length,
              depth: depth,
            );
            final scrolls = plan.contentHeight > height;
            final rail = Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: plan.squareTop,
                  height: plan.pitch,
                  child: KeyedSubtree(
                    key: squareKey,
                    child: onBack == null
                        ? KubusFamilySquare(block: onPicture)
                        : KubusBackSquare(
                            onPressed: onBack!,
                            block: onPicture,
                            depth: KubusOffsetBlock.desktopDepth),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: plan.top,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KubusIsland(
                        axis: Axis.vertical,
                        semanticLabel: l10n.mobileNavSemanticLabel,
                        entries: main,
                        uprightPitch: plan.pitch,
                        onPressed: onPressed,
                        onOpen: onOpen,
                      ),
                      if (plan.showSecond) ...[
                        SizedBox(height: plan.plateSpacing),
                        KubusIsland(
                          axis: Axis.vertical,
                          semanticLabel: l10n.islandGroupYours,
                          entries: beside,
                          onPressed: onPressed,
                          onOpen: onOpen,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
            // The viewport clips both axes while scrolling. Include the
            // painted right edge without widening the plate or shell slot.
            final width = scrolls ? constraints.maxWidth + depth : null;
            return KubusIslandSideTooltipHost(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: width,
                maxWidth: width,
                child: ScrollConfiguration(
                  // The wheel, a trackpad and a finger scroll the rail, as they
                  // do every list in the app. A mouse drag does not: it would
                  // take a click whose pointer moved a few pixels.
                  behavior: ScrollConfiguration.of(context).copyWith(
                    scrollbars: false,
                    overscroll: false,
                  ),
                  child: SingleChildScrollView(
                    primary: false,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(height: plan.contentHeight, child: rail),
                  ),
                ),
              ),
            );
          },
        ));
  }
}
