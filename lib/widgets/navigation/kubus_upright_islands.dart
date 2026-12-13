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
    final l10n = AppLocalizations.of(context)!;
    final entries =
        watchKubusIslandEntries(context, selected: selected, desktop: true);
    final main = [
      for (final entry in entries)
        if (KubusPlace.main.contains(entry.place)) entry,
    ];
    final beside = [
      for (final place in KubusPlace.beside)
        ...entries.where((entry) => entry.place == place),
    ];
    final media = MediaQuery.of(context);
    return Padding(
        padding: EdgeInsets.only(
          top: media.viewPadding.top,
          bottom: math.max(media.viewPadding.bottom, media.viewInsets.bottom),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            final squareTop =
                height >= 700 ? KubusFamilySquare.top : KubusSpace.s21;
            final from = squareTop +
                KubusFamilySquare.size.height +
                KubusOffsetBlock.desktopDepth +
                KubusSpace.s21;
            final free =
                height - from - KubusSpace.s21 - KubusOffsetBlock.desktopDepth;
            final second = KubusSpace.s21 +
                2 * KubusIslandMetrics.edge +
                beside.length * KubusIslandMetrics.cell;
            final named = KubusIsland.uprightLength(context, main);
            final bare =
                KubusIsland.uprightLength(context, main, showName: false);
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
                  child: onBack == null
                      ? const KubusFamilySquare()
                      : KubusBackSquare(onPressed: onBack!),
                ),
                Positioned(
                  left: 0,
                  top: math.max(from, (height - length) / 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KubusIsland(
                        axis: Axis.vertical,
                        semanticLabel: l10n.mobileNavSemanticLabel,
                        entries: main,
                        showName: showName,
                        onPressed: onPressed,
                        onOpen: onOpen,
                      ),
                      if (showSecond) ...[
                        const SizedBox(height: KubusSpace.s21),
                        KubusIsland(
                          axis: Axis.vertical,
                          semanticLabel: l10n.islandGroupYours,
                          entries: beside,
                          showName: false,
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
