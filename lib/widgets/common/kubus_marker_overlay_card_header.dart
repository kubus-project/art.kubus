part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardHeaderParts on KubusMarkerOverlayCard {
  Widget _buildClose(AppLocalizations l10n) => FocusTraversalOrder(
        order: const NumericFocusOrder(1),
        child: _OverlayIconButton(
          icon: Icons.close,
          tooltip: l10n.commonClose,
          onTap: onClose,
        ),
      );

  Widget _buildHeader({
    required BuildContext context,
    required AppLocalizations l10n,
    required ColorScheme scheme,
    required Color baseColor,
    required String displayTitle,
    required Artwork? artwork,
    required bool canPresentExhibition,
    required VoidCallback? onTitleTap,
    required FocusNode titleFocusNode,
    required String? linkedSubjectTypeLabel,
    required String? linkedSubjectTitle,
    required String? linkedSubjectSubtitle,
    String? placeText,
    required bool coverOverhang,
  }) {
    final normalizedPlace = placeText?.trim();
    final normalizedLinkedTypeLabel = linkedSubjectTypeLabel?.trim();
    final normalizedLinkedTitle = linkedSubjectTitle?.trim();
    final normalizedLinkedSubtitle = linkedSubjectSubtitle?.trim();
    final displayTitleNormalized = displayTitle.trim();
    final showLinkedTitle = normalizedLinkedTitle != null &&
        normalizedLinkedTitle.isNotEmpty &&
        normalizedLinkedTitle != displayTitleNormalized;
    final showLinkedSubtitle =
        normalizedLinkedSubtitle != null && normalizedLinkedSubtitle.isNotEmpty;
    final showLinkedContext = showLinkedTitle || showLinkedSubtitle;
    final titleLines = coverOverhang
        ? MarkerOverlayCardMetrics.titleLinesFor(displayTitle,
            isCompactWidth: false)
        : 4;
    final category = _workCategory(marker, artwork, l10n);
    final longKind =
        category != null && category.isNotEmpty && category != 'General'
            ? category
            : (normalizedLinkedTypeLabel?.isNotEmpty ?? false)
                ? normalizedLinkedTypeLabel
                : _subjectCategoryLabel(l10n) ??
                    (canPresentExhibition ? l10n.commonExhibition : null);
    // The card's kind line is narrow: a long name has a short word here.
    final kind = longKind == null ? null : shortMapKind(l10n, longKind);
    final distance = distanceText?.trim();
    final kindLine = [
      if (kind != null) kind,
      if (distance?.isNotEmpty ?? false) distance!
    ].join(' · ');

    final kindStyle = KubusFamilyType.of(context)
        .smallStrong
        .copyWith(color: scheme.onSurfaceVariant);

    final titleWidget = Text(
      displayTitle,
      maxLines: titleLines,
      overflow: TextOverflow.ellipsis,
      style: KubusFamilyType.of(context).rowTitle.copyWith(
            fontSize: 21,
            height: 25 / 21,
          ),
    );

    return Row(
      key: coverOverhang
          ? const ValueKey<String>('marker_overlay_title_group')
          : null,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (coverOverhang)
                SizedBox(
                  height: MarkerOverlayCardMetrics.kindHeight +
                      MarkerOverlayCardMetrics.kindGap,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: kindLine.isEmpty
                        ? null
                        : Row(
                            children: [
                              ColoredBox(
                                  color: baseColor,
                                  child: const SizedBox.square(dimension: 13)),
                              const SizedBox(width: 8),
                              // A long kind gives way, the distance stays
                              // whole.
                              if (kind != null)
                                Flexible(
                                  child: Text(
                                    kind,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: kindStyle,
                                  ),
                                ),
                              if (distance?.isNotEmpty ?? false)
                                Text(
                                  kind == null ? distance! : ' · $distance',
                                  maxLines: 1,
                                  style: kindStyle,
                                ),
                            ],
                          ),
                  ),
                )
              else if (kindLine.isNotEmpty) ...[
                // Large text: the line wraps, nothing is cut.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                          top: (MediaQuery.textScalerOf(context).scale(21) -
                                  13) /
                              2),
                      child: ColoredBox(
                          color: baseColor,
                          child: const SizedBox.square(dimension: 13)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(kindLine, style: kindStyle)),
                  ],
                ),
                const SizedBox(height: KubusSpacing.xxs),
              ],
              if (onTitleTap != null)
                FocusTraversalOrder(
                  order: const NumericFocusOrder(0),
                  child: _OverlayKeyboardTitle(
                    focusNode: titleFocusNode,
                    onActivate: onTitleTap,
                    accent: baseColor,
                    child: titleWidget,
                  ),
                )
              else
                titleWidget,
              if (showLinkedContext) ...[
                if (!coverOverhang) const SizedBox(height: 4),
                if (showLinkedTitle)
                  Text(
                    normalizedLinkedTitle,
                    maxLines: coverOverhang ? 1 : null,
                    overflow: coverOverhang ? TextOverflow.ellipsis : null,
                    style: KubusFamilyType.of(context).rowTitle,
                  ),
                if (showLinkedSubtitle) ...[
                  if (showLinkedTitle) const SizedBox(height: 2),
                  Text(
                    normalizedLinkedSubtitle,
                    maxLines: coverOverhang ? 1 : null,
                    overflow: coverOverhang ? TextOverflow.ellipsis : null,
                    style: KubusFamilyType.of(context)
                        .body
                        .copyWith(height: 21 / 17),
                  ),
                ],
              ],
              // The maker stands under the name; a linked work brings its own
              // byline below.
              if (artwork == null && _makerName != null)
                Text(_makerName!,
                    key: const ValueKey<String>('marker_overlay_maker'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KubusFamilyType.of(context)
                        .body
                        .copyWith(height: 21 / 17)),
              if (artwork != null) ...[
                if (!coverOverhang) const SizedBox(height: KubusSpacing.xs),
                ArtworkCreatorByline(
                  includeByPrefix: false,
                  artwork: artwork,
                  maxLines: coverOverhang ? 1 : 2,
                  style: KubusFamilyType.of(context)
                      .body
                      .copyWith(height: 21 / 17),
                ),
              ],
              if (normalizedPlace != null && normalizedPlace.isNotEmpty) ...[
                Text(normalizedPlace,
                    key: const ValueKey<String>('marker_overlay_place'),
                    maxLines: coverOverhang ? 1 : null,
                    overflow: coverOverhang ? TextOverflow.ellipsis : null,
                    style: KubusFamilyType.of(context)
                        .body
                        .copyWith(height: 21 / 17)),
              ],
            ],
          ),
        ),
        if (!coverOverhang) ...[
          const SizedBox(width: KubusSpacing.sm),
          _buildClose(l10n),
        ],
      ],
    );
  }
}
