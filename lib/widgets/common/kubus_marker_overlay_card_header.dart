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
        : 2;
    final category = artwork?.category.trim();
    final kind = coverOverhang &&
            category != null &&
            category.isNotEmpty &&
            category != 'General'
        ? category
        : (normalizedLinkedTypeLabel?.isNotEmpty ?? false)
            ? normalizedLinkedTypeLabel
            : canPresentExhibition
                ? l10n.commonExhibition
                : null;
    final distance = coverOverhang ? distanceText?.trim() : null;
    final kindLine = [
      if (kind != null) kind,
      if (distance?.isNotEmpty ?? false) distance!
    ].join(' · ');

    final titleWidget = Text(
      displayTitle,
      maxLines: titleLines,
      overflow: TextOverflow.ellipsis,
      style: KubusTypography.textTheme.titleLarge?.copyWith(
            fontSize: coverOverhang ? 22 : KubusHeaderMetrics.sectionTitle - 1,
            fontWeight: FontWeight.w700,
            height:
                coverOverhang ? MarkerOverlayCardMetrics.titleHeight / 22 : 1.2,
            color: scheme.onSurface,
          ) ??
          KubusTextStyles.sectionTitle.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.2,
            color: scheme.onSurface,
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
                              Expanded(
                                child: Text(
                                  kindLine,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: KubusTypography.content(
                                    fontSize: 14,
                                    height: 1.5,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                )
              else if (kindLine.isNotEmpty) ...[
                Text(
                  kindLine,
                  style: KubusTypography.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: baseColor,
                    height: 1.0,
                  ),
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
                const SizedBox(height: KubusSpacing.xs),
                if (showLinkedTitle)
                  Text(
                    normalizedLinkedTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KubusTypography.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: KubusHeaderMetrics.sectionSubtitle - 1,
                      height: 1.15,
                    ),
                  ),
                if (showLinkedSubtitle) ...[
                  if (showLinkedTitle) const SizedBox(height: 2),
                  Text(
                    normalizedLinkedSubtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: KubusTypography.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.9),
                      fontWeight: FontWeight.w500,
                      fontSize: KubusHeaderMetrics.sectionSubtitle - 2,
                      height: 1.15,
                    ),
                  ),
                ],
              ],
              if (artwork != null) ...[
                if (!coverOverhang) const SizedBox(height: KubusSpacing.xs),
                ArtworkCreatorByline(
                  artwork: artwork,
                  maxLines: 1,
                  style: KubusTypography.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                    fontSize: coverOverhang
                        ? 16
                        : KubusHeaderMetrics.sectionSubtitle - 2,
                    height: coverOverhang ? 21 / 16 : 1.15,
                  ),
                ),
              ],
              if (normalizedPlace != null && normalizedPlace.isNotEmpty) ...[
                SizedBox(height: artwork != null ? 2 : KubusSpacing.xs),
                Row(
                  key: const ValueKey<String>('marker_overlay_place'),
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: KubusSpacing.xxs),
                    Expanded(
                      child: Text(
                        normalizedPlace,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KubusTypography.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                          fontSize: KubusHeaderMetrics.sectionSubtitle - 2,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (marker.type == ArtMarkerType.institution &&
            marker.subjectId != null)
          VenueProgrammeMenu(
              institutionId: marker.subjectId!, markerId: marker.id),
        if (!coverOverhang) ...[
          const SizedBox(width: KubusSpacing.sm),
          _buildClose(l10n),
        ],
      ],
    );
  }
}
