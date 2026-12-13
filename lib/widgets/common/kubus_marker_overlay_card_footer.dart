part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardFooterParts on KubusMarkerOverlayCard {
  double _actionWidth(MarkerOverlayActionSpec spec, bool showClaim, bool sl) {
    // The longer Slovenian claim still has to fit beside three 48 px icons.
    if (spec.id == 'marker_like') return showClaim ? (sl ? 50 : 60) : 68;
    if (spec.id == 'marker_comments') return showClaim ? (sl ? 48 : 52) : 68;
    if (spec.id == 'marker_claim' && showClaim) return sl ? 88 : 74;
    return 48;
  }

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
        final l = AppLocalizations.of(context)!;
        final programme = _isInstitutionCard && marker.subjectId != null;
        final ordered = [...actions];
        int rank(MarkerOverlayActionSpec s) {
          final id = s.id ?? '';
          if (id.endsWith('_like')) return 0;
          if (id.endsWith('_comments')) return 1;
          if (id.endsWith('_save')) return 2;
          if (id.endsWith('_share')) return 3;
          if (id == 'marker_directions') return 4;
          return 5;
        }

        ordered.sort((a, b) => rank(a).compareTo(rank(b)));
        final showClaim = !programme &&
            constraints.maxWidth >= 330 &&
            MediaQuery.textScalerOf(context).scale(16) <= 16.8 &&
            ordered.any((s) => s.id == 'marker_claim');
        final type = KubusFamilyType.of(context);
        final sl = l.localeName.startsWith('sl');
        final nearby = onNearby == null
            ? null
            : KubusPressable(
                label: nearbyCount == null
                    ? l.mapFilterNearby
                    : l.mapCardNearbyCount(nearbyCount!),
                onPressed: onNearby,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                            nearbyCount == null
                                ? l.mapFilterNearby
                                : l.mapCardNearbyCount(nearbyCount!),
                            style: type.control.copyWith(
                                decoration: TextDecoration.underline)))));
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
            if (ordered.isNotEmpty || programme) ...[
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final (i, s) in ordered.indexed)
                  SizedBox(
                      width: _actionWidth(s, showClaim, sl),
                      child: FocusTraversalOrder(
                          order: NumericFocusOrder(2.0 + i),
                          child: _OverlayActionButton(
                              spec: s,
                              showLabel: !s.iconOnly &&
                                  (s.showLabelWhenCompact ||
                                      (s.id == 'marker_like' &&
                                          int.tryParse(s.label) != null) ||
                                      s.id == 'marker_comments' ||
                                      (s.id == 'marker_claim' && showClaim))))),
                if (programme)
                  VenueProgrammeMenu(
                      institutionId: marker.subjectId!, markerId: marker.id),
              ]),
              SizedBox(height: coverOverhang ? _boardActionGap : 8),
            ],
            if (coverOverhang && (stackCount > 1 || nearby != null))
              Row(
                children: [
                  SizedBox(
                    key: const ValueKey<String>('marker_overlay_pager'),
                    width: MarkerOverlayCardMetrics.boardPagerWidth,
                    height: MarkerOverlayCardMetrics.touchTargetHeight,
                    child: stackCount > 1
                        ? pager
                        : Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: nearby),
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
              if (stackCount <= 1 && nearby != null) nearby,
              primary,
            ],
          ],
        );
      },
    );
  }
}
