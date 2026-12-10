part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardFooterParts on KubusMarkerOverlayCard {
  Widget _buildFooter({
    required ColorScheme scheme,
    required int stackCount,
    required int stackIndex,
    required List<MarkerOverlayActionSpec> actions,
    required VoidCallback onPrimaryAction,
    required VoidCallback? onNextStacked,
    required VoidCallback? onPreviousStacked,
    required ValueChanged<int>? onSelectStackIndex,
    required IconData primaryActionIcon,
    required String primaryActionLabel,
    required bool coverOverhang,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final iconOnlyActions =
            constraints.maxWidth.isFinite && constraints.maxWidth < 300 ||
                actions.length > 2;
        final actionRows = <List<MarkerOverlayActionSpec>>[];
        final rowSize = iconOnlyActions ? actions.length : 2;
        for (var i = 0; i < actions.length; i += rowSize) {
          actionRows.add(actions.skip(i).take(rowSize).toList(growable: false));
        }

        final pager = FocusTraversalOrder(
          order: NumericFocusOrder(2.0 + actions.length),
          child: _OverlayPager(
            count: stackCount,
            index: stackIndex,
            accent: scheme.onSurface,
            inactiveColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
            arrowColor: scheme.onSurfaceVariant,
            onPrevious: onPreviousStacked,
            onNext: onNextStacked,
            onSelectIndex: onSelectStackIndex,
            numbered: coverOverhang,
          ),
        );
        final primary = FocusTraversalOrder(
          order: NumericFocusOrder(3.0 + actions.length),
          child: Semantics(
            label: primaryActionLabel,
            button: true,
            child: _OverlayPrimaryButton(
              accent: scheme.onSurface,
              foregroundColor: scheme.surface,
              onPressed: onPrimaryAction,
              icon: primaryActionIcon,
              label: primaryActionLabel,
            ),
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (actionRows.isNotEmpty) ...[
              for (var rowIndex = 0;
                  rowIndex < actionRows.length;
                  rowIndex++) ...[
                Row(
                  children: [
                    for (var i = 0; i < actionRows[rowIndex].length; i++) ...[
                      if (i > 0) const SizedBox(width: KubusSpacing.xs),
                      Expanded(
                        flex: actionRows[rowIndex][i].flex,
                        child: FocusTraversalOrder(
                          // Rows are filled in list order, so the flat index
                          // is the visual reading order.
                          order: NumericFocusOrder(
                            2.0 + rowIndex * rowSize + i,
                          ),
                          child: _OverlayActionButton(
                            spec: actionRows[rowIndex][i],
                            showLabel: !actionRows[rowIndex][i].iconOnly &&
                                (!iconOnlyActions ||
                                    actionRows[rowIndex][i]
                                        .showLabelWhenCompact),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (rowIndex < actionRows.length - 1)
                  const SizedBox(height: KubusSpacing.xs),
              ],
              if (!coverOverhang) const SizedBox(height: KubusSpacing.sm),
            ],
            if (coverOverhang && stackCount > 1)
              Row(
                children: [
                  SizedBox(
                    key: const ValueKey<String>('marker_overlay_pager'),
                    width: MarkerOverlayCardMetrics.boardPagerWidth,
                    height: MarkerOverlayCardMetrics.touchTargetHeight,
                    child: pager,
                  ),
                  const SizedBox(
                    width: MarkerOverlayCardMetrics.titleStart -
                        MarkerOverlayCardMetrics.pagerStart -
                        MarkerOverlayCardMetrics.boardPagerWidth,
                  ),
                  Expanded(child: primary),
                ],
              )
            else ...[
              if (stackCount > 1) ...[
                Center(child: pager),
                const SizedBox(height: KubusSpacing.sm),
              ],
              primary,
            ],
          ],
        );
      },
    );
  }
}
