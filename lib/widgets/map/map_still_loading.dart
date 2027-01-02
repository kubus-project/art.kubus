import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_offset_block.dart';
import '../inline_loading.dart';
import 'map_after_delay.dart';

/// Where the map speaks while it has nothing to show: in its middle, and on a
/// phone beside the tools and above the card that asks about analytics.
class MapWaitingPlace extends StatelessWidget {
  const MapWaitingPlace({super.key, required this.child});

  /// The tools at the right edge: a 48 px column, its offset block, the gutter.
  static const double toolColumn =
      KubusSpace.s21 + 48 + KubusOffsetBlock.phoneDepth;

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < KubusGrid.tabletFrom;
          return Padding(
            padding: EdgeInsets.fromLTRB(KubusSpace.s21, KubusSpace.s21,
                narrow ? toolColumn + KubusSpace.s8 : KubusSpace.s21, 21),
            child: Align(
              alignment: narrow ? const Alignment(0, -0.3) : Alignment.center,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: IntrinsicWidth(child: child),
              ),
            ),
          );
        },
      );
}

/// Says that the map is on its way. Nothing for the first three seconds: a
/// good connection brings it sooner.
class MapStillLoading extends StatelessWidget {
  const MapStillLoading({super.key});

  static const Duration quietFor = Duration(seconds: 3);

  @override
  Widget build(BuildContext context) {
    final words = AppLocalizations.of(context)!.mapStillLoading;
    return IgnorePointer(
      child: MapAfterDelay(
        delay: quietFor,
        child: MapWaitingPlace(
          child: Semantics(
            container: true,
            liveRegion: true,
            label: words,
            child: ExcludeSemantics(
              child: KubusOffsetBlock(
                child: Padding(
                  padding: const EdgeInsets.all(KubusSpace.s13),
                  child: Row(
                    spacing: KubusSpace.s13,
                    children: [
                      const InlineLoading.square(),
                      Expanded(
                        child: Text(words,
                            style: KubusFamilyType.of(context).body),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
