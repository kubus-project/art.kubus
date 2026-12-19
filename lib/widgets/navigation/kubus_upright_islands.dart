import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_offset_block.dart';
import 'kubus_family_header.dart';
import 'kubus_island.dart';
import 'kubus_island_entries.dart';
import 'kubus_place.dart';

/// Desktop: the family square top left, the island upright on the left edge
/// with the current place written along it, and a second island under it.
///
/// A low window first drops the written name, then the second island; every
/// place stays in the open island.
class KubusUprightIslands extends StatelessWidget {
  const KubusUprightIslands({
    super.key,
    required this.selected,
    required this.onPressed,
    required this.onOpen,
    this.onBack,
  });

  final Set<KubusPlace> selected;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;

  /// Leaves a page opened over a place. Back then stands where the family
  /// square is; the open island still lists the family.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return KubusUprightIslandLayout(
      entries:
          watchKubusIslandEntries(context, selected: selected, desktop: true),
      onPressed: onPressed,
      onOpen: onOpen,
      onBack: onBack,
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
  });

  final List<KubusIslandEntry> entries;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;
  final VoidCallback? onBack;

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
    final media = MediaQuery.of(context);
    final name = KubusIsland.measureUprightName(context, main);
    final second = KubusIslandMetrics.uprightGap +
        KubusIslandMetrics.uprightIcons(beside.length);
    return Padding(
        padding: EdgeInsets.only(
          top: media.viewPadding.top,
          bottom: math.max(media.viewPadding.bottom, media.viewInsets.bottom),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            const depth = KubusOffsetBlock.desktopDepth;
            // At the shortest heights join the two faces on one continuous
            // offset. Only reduce the target pitch if even that won't fit.
            final joinedHeight = KubusIslandMetrics.cell +
                KubusIslandMetrics.uprightIcons(main.length) +
                depth;
            // Separate blocks need the second offset plus air above,
            // between and below them.
            bool fitsApart(double air) =>
                height >= joinedHeight + depth + 3 * air;
            final joined = !fitsApart(KubusSpace.s8);
            final pitch = height < joinedHeight
                ? KubusIslandMetrics.compactCell
                : KubusIslandMetrics.cell;
            final bare =
                KubusIslandMetrics.uprightIcons(main.length, pitch: pitch);
            final margin =
                fitsApart(KubusSpace.s21) ? KubusSpace.s21 : KubusSpace.s8;
            final squareTop = joined
                ? math.max(
                    0.0, ((height - pitch - bare - depth) / 2).floorToDouble())
                : height >= 700
                    ? KubusFamilySquare.top
                    : margin;
            final from = squareTop + pitch + (joined ? 0 : depth + margin);
            final free = height - from - (joined ? 0 : margin) - depth;
            final named = bare + name;
            final (showName, showSecond) = switch (free) {
              _ when named + second <= free => (true, true),
              _ when bare + second <= free => (false, true),
              _ when named <= free => (true, false),
              _ => (false, false),
            };
            final length =
                (showName ? named : bare) + (showSecond ? second : 0);
            final rail = Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: squareTop,
                  height: pitch,
                  child: onBack == null
                      ? const KubusFamilySquare()
                      : KubusBackSquare(onPressed: onBack!),
                ),
                Positioned(
                  left: 0,
                  top: math.max(from, ((height - length) / 2).floorToDouble()),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KubusIsland(
                        axis: Axis.vertical,
                        semanticLabel: l10n.mobileNavSemanticLabel,
                        entries: main,
                        uprightPitch: pitch,
                        uprightNameHeight: showName ? name : 0,
                        onPressed: onPressed,
                        onOpen: onOpen,
                      ),
                      if (showSecond) ...[
                        const SizedBox(height: KubusIslandMetrics.uprightGap),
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
            return SingleChildScrollView(
              primary: false,
              child: SizedBox(
                height: height + math.max(0.0, bare - free),
                child: rail,
              ),
            );
          },
        ));
  }
}
