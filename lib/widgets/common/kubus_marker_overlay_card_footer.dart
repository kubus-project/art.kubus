part of 'kubus_marker_overlay_card.dart';

/// The stacked card pins its primary action under the part that scrolls.
enum _FooterPart { all, upper, primary }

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
    required String primaryActionLabel,
    required bool coverOverhang,
    _FooterPart part = _FooterPart.all,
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
        // Where only one of the two has room, directions stand and Share goes
        // into the menu.
        final share =
            ordered.indexWhere((s) => (s.id ?? '').endsWith('_share'));
        final directions =
            ordered.indexWhere((s) => s.id == 'marker_directions');
        if (share >= 0 &&
            share < visibleActionLimit &&
            directions >= visibleActionLimit) {
          ordered.insert(share, ordered.removeAt(directions));
        }
        final overflowActions = ordered.skip(visibleActionLimit);
        final showMoreMenu =
            overflowActions.isNotEmpty || creditValues.isNotEmpty;
        final visibleActions = ordered.take(visibleActionLimit);
        // No others, no link: "0 nearby" leads nowhere.
        final nearby = onNearby == null || nearbyCount == 0
            ? null
            : KubusPressable(
                label: nearbyCount == null
                    ? l.mapFilterNearby
                    : l.mapCardOthersNearby(nearbyCount!),
                onPressed: onNearby,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                            nearbyCount == null
                                ? l.mapFilterNearby
                                : l.mapCardOthersNearby(nearbyCount!),
                            style: type.control.copyWith(
                                decoration: TextDecoration.underline)))));
        // The footer starts at the pager's own inset; what leads a row
        // makes up the rest, so its ink stands on the content edge.
        final lead = coverOverhang
            ? MarkerOverlayCardMetrics.boardInset -
                MarkerOverlayCardMetrics.pagerStart
            : 0.0;
        final hasActionRow = visibleActions.isNotEmpty;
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
            lead: lead,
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
              label: primaryActionLabel,
            ),
          ),
        );
        Widget moreMenu({required bool first}) => FocusTraversalOrder(
              order: NumericFocusOrder(2.0 + visibleActionLimit),
              child: SizedBox(
                width: 48,
                child: Material(
                  type: MaterialType.transparency,
                  // With a child instead of an icon the menu button has no
                  // button role of its own.
                  child: Semantics(
                      button: true,
                      child: PopupMenuButton<Object>(
                        key: const ValueKey<String>(
                            'marker_overlay_action_overflow'),
                        tooltip: l.commonMore,
                        padding: EdgeInsets.zero,
                        child: SizedBox(
                          width: 48,
                          height: MarkerOverlayCardMetrics.touchTargetHeight,
                          child: Align(
                            alignment:
                                first ? Alignment.centerLeft : Alignment.center,
                            child: Transform.translate(
                              offset: Offset(
                                  first
                                      ? lead -
                                          _glyphInkInset(
                                              KubusGlyph.more,
                                              24,
                                              MediaQuery.devicePixelRatioOf(
                                                  context))
                                      : 0,
                                  0),
                              child: const KubusIcon(KubusGlyph.more, size: 24),
                            ),
                          ),
                        ),
                        onSelected: (entry) {
                          if (entry is MarkerOverlayActionSpec) {
                            entry.onTap?.call();
                          } else if (entry == 'marker_attribution') {
                            showKubusDialog<void>(
                              context: context,
                              builder: (context) => KubusAlertDialog(
                                title: Text(l.institutionDetailCreditsTitle),
                                content: MarkerAttributionSection
                                    .fromMarkerAndArtwork(marker, artwork),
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
                                        if (_actionGlyph(action)
                                            case final glyph?)
                                          KubusIcon(glyph, size: 20)
                                        else
                                          KubusStockIcon(action.icon, size: 20),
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
                                  const KubusIcon(KubusGlyph.info, size: 20),
                                  const SizedBox(width: 12),
                                  Text(l.institutionDetailPhotoCreditsAction),
                                ],
                              ),
                            ),
                        ],
                      )),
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

        // With no other action, what is left (the venue's programme, "…")
        // shares the button's row (R59/2). The programme control takes no
        // room until it has something to open.
        final lone = !hasActionRow && (showMoreMenu || programme);
        List<Widget> more({required bool first}) => [
              if (showMoreMenu) ...[
                moreMenu(first: first),
                const SizedBox(width: KubusSpacing.sm),
              ],
            ];
        // Leading a row, whichever of the two is drawn first puts its ink on
        // the content edge.
        List<Widget> beside({required bool first}) => programme
            ? [
                VenueProgrammeMenu(
                  institutionId: marker.subjectId!,
                  markerId: marker.id,
                  lead: first ? lead : null,
                  after: (shown) => first && !shown && !showMoreMenu
                      ? SizedBox(width: lead)
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: more(first: first && !shown)),
                ),
              ]
            : more(first: first);
        final paged = stackCount > 1 || nearby != null;
        final primaryRow = lone
            ? Row(children: [...beside(first: true), Expanded(child: primary)])
            : Padding(padding: EdgeInsets.only(left: lead), child: primary);
        if (part == _FooterPart.primary) return primaryRow;
        final pagerSlot = SizedBox(
          key: const ValueKey<String>('marker_overlay_pager'),
          width: MarkerOverlayCardMetrics.boardPagerWidth,
          height: MarkerOverlayCardMetrics.touchTargetHeight,
          child: stackCount > 1
              ? pager
              : Padding(padding: EdgeInsets.only(left: lead), child: nearby),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasActionRow) ...[
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final (i, s) in visibleActions.indexed)
                  SizedBox(
                      // In the stacked layout a count keeps its room at large
                      // text.
                      width: _actionWidth(s, showClaim, sl) +
                          (!coverOverhang && showActionLabel(s)
                              ? MediaQuery.textScalerOf(context).scale(17) - 17
                              : 0),
                      child: FocusTraversalOrder(
                          order: NumericFocusOrder(2.0 + i),
                          child: _OverlayActionButton(
                              spec: s,
                              showLabel: showActionLabel(s),
                              lead: i == 0 ? lead : null))),
                if (showMoreMenu) moreMenu(first: false),
                if (programme)
                  VenueProgrammeMenu(
                      institutionId: marker.subjectId!, markerId: marker.id),
              ]),
              SizedBox(height: coverOverhang ? _boardActionGap : 8),
            ],
            if (coverOverhang && paged)
              Row(
                children: [
                  pagerSlot,
                  if (lone)
                    ...beside(first: false)
                  else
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
              if (part == _FooterPart.all) primaryRow,
            ],
          ],
        );
      },
    );
  }
}
