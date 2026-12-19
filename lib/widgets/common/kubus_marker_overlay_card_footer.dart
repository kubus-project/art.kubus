part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardFooterParts on KubusMarkerOverlayCard {
  double _actionWidth(MarkerOverlayActionSpec spec, bool showClaim, bool sl) {
    // The longer Slovenian claim still has to fit beside three 48 px icons.
    if (spec.id == 'marker_like') return showClaim ? (sl ? 50 : 60) : 60;
    if (spec.id == 'marker_comments') return showClaim ? (sl ? 48 : 52) : 52;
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
        final creditValues =
            MarkerAttributionSection.rowValuesForMarkerAndArtwork(
                marker, artwork);
        final showClaim = !programme &&
            constraints.maxWidth >= 330 &&
            MediaQuery.textScalerOf(context).scale(16) <= 16.8 &&
            ordered.any((s) => s.id == 'marker_claim');
        final type = KubusFamilyType.of(context);
        final sl = l.localeName.startsWith('sl');
        final visibleActionLimit = coverOverhang
            ? MarkerOverlayCardMetrics.visibleBoardActions(
                width: constraints.maxWidth,
                actionWidths: [
                  for (final action in ordered)
                    _actionWidth(action, showClaim, sl)
                ],
                programme: programme,
                credits: creditValues.isNotEmpty,
              )
            : ordered.length;
        final overflowActions = ordered.skip(visibleActionLimit);
        final showMoreMenu =
            overflowActions.isNotEmpty || creditValues.isNotEmpty;
        final visibleActions = ordered.take(visibleActionLimit);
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
        bool showActionLabel(MarkerOverlayActionSpec action) {
          if (action.iconOnly) return false;
          if (coverOverhang) {
            return (action.id == 'marker_like' &&
                    int.tryParse(action.label) != null) ||
                action.id == 'marker_comments';
          }
          return action.showLabelWhenCompact ||
              (action.id == 'marker_like' &&
                  int.tryParse(action.label) != null) ||
              action.id == 'marker_comments' ||
              (action.id == 'marker_claim' && showClaim);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ordered.isNotEmpty || programme || showMoreMenu) ...[
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final (i, s) in visibleActions.indexed)
                  SizedBox(
                      width: _actionWidth(s, showClaim, sl),
                      child: FocusTraversalOrder(
                          order: NumericFocusOrder(2.0 + i),
                          child: _OverlayActionButton(
                              spec: s, showLabel: showActionLabel(s)))),
                if (showMoreMenu)
                  FocusTraversalOrder(
                    order: NumericFocusOrder(2.0 + visibleActionLimit),
                    child: SizedBox(
                      width: 48,
                      child: Material(
                        type: MaterialType.transparency,
                        child: PopupMenuButton<Object>(
                          key: const ValueKey<String>(
                              'marker_overlay_action_overflow'),
                          tooltip: l.commonMore,
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.more_horiz, size: 24),
                          onSelected: (entry) {
                            if (entry is MarkerOverlayActionSpec) {
                              entry.onTap?.call();
                            } else if (entry == 'marker_attribution') {
                              showDialog<void>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: Text(l.institutionDetailCreditsTitle),
                                  content: SingleChildScrollView(
                                    child: MarkerAttributionSection
                                        .fromMarkerAndArtwork(marker, artwork),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: Text(l.commonClose),
                                    ),
                                  ],
                                ),
                              );
                            }
                          },
                          itemBuilder: (context) => <PopupMenuEntry<Object>>[
                            ...overflowActions.map((action) =>
                                PopupMenuItem<Object>(
                                  value: action,
                                  child: Semantics(
                                    label: action.semanticsLabel ??
                                        action.tooltip ??
                                        action.label,
                                    button: true,
                                    child: ExcludeSemantics(
                                      child: Row(
                                        children: [
                                          Icon(action.icon, size: 20),
                                          const SizedBox(width: 12),
                                          Flexible(
                                            child: Text(
                                              action.tooltip ?? action.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                )),
                            if (creditValues.isNotEmpty)
                              PopupMenuItem<Object>(
                                value: 'marker_attribution',
                                child: Row(
                                  children: [
                                    const Icon(Icons.copyright_outlined,
                                        size: 20),
                                    const SizedBox(width: 12),
                                    Text(l.institutionDetailPhotoCreditsAction),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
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
