part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardHeaderParts on KubusMarkerOverlayCard {
  Widget _buildKindAndDistance({
    required BuildContext context,
    required Color baseColor,
    required String? kind,
    required String? distance,
    required TextStyle style,
  }) =>
      LayoutBuilder(builder: (context, constraints) {
        if (kind == null && (distance?.isEmpty ?? true)) {
          return const SizedBox.shrink();
        }
        final textWidth = math.max(0.0, constraints.maxWidth - 21);
        final scaler = MediaQuery.textScalerOf(context);
        TextPainter measure(String text) => TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: Directionality.of(context),
              textScaler: scaler,
            )..layout(maxWidth: textWidth);
        final kindMeasure = kind == null ? null : measure(kind);
        // Beside the kind the distance brings its dot with it.
        final distanceMeasure = distance == null || distance.isEmpty
            ? null
            : measure(kind == null ? distance : ' \u00b7 $distance');
        final stackDistance = kindMeasure != null &&
            distanceMeasure != null &&
            (kindMeasure.maxIntrinsicWidth.ceil() +
                        distanceMeasure.maxIntrinsicWidth.ceil() >
                    textWidth ||
                kindMeasure.computeLineMetrics().length > 1);
        kindMeasure?.dispose();
        distanceMeasure?.dispose();

        final kindRow = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(
                  top: KubusKindSquare.topBeside(context, style)),
              child: ColoredBox(
                  color: baseColor,
                  child: const SizedBox.square(dimension: 13)),
            ),
            const SizedBox(width: 8),
            if (kind != null)
              Flexible(
                child: Text(kind, style: style, softWrap: true),
              )
            else if (distanceMeasure != null && !stackDistance)
              Text(distance!, maxLines: 1, style: style),
            if (distanceMeasure != null && !stackDistance && kind != null)
              Text(' · $distance', maxLines: 1, style: style),
          ],
        );
        if (stackDistance) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              kindRow,
              Padding(
                padding: const EdgeInsets.only(left: 21, top: 1),
                child: Text(distance!, maxLines: 1, style: style),
              ),
            ],
          );
        }
        return kindRow;
      });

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
    required MarkerOverlayCardContentSpec spec,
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
    final visibleDistance = (distance?.isEmpty ?? true) ? null : distance;

    final kindStyle = KubusFamilyType.of(context)
        .smallStrong
        .copyWith(color: scheme.onSurfaceVariant);

    final titleWidget = Text(
      displayTitle,
      maxLines: coverOverhang ? spec.titleLines : 4,
      overflow: TextOverflow.ellipsis,
      style: MarkerOverlayCardMetrics.titleStyle
          .copyWith(color: KubusFamilyColors.of(context).ink),
    );

    final kindRow = _buildKindAndDistance(
      context: context,
      baseColor: baseColor,
      kind: kind,
      distance: visibleDistance,
      style: kindStyle,
    );
    final nameGroup = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (coverOverhang) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(
                minHeight: MarkerOverlayCardMetrics.kindHeight),
            child: kindRow,
          ),
          const SizedBox(height: MarkerOverlayCardMetrics.kindGap),
        ] else if (kind != null || visibleDistance != null) ...[
          kindRow,
          const SizedBox(height: KubusSpacing.xxs),
        ],
        titleWidget,
      ],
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
              if (onTitleTap != null)
                FocusTraversalOrder(
                  order: const NumericFocusOrder(0),
                  child: _OverlayKeyboardTitle(
                    focusNode: titleFocusNode,
                    onActivate: onTitleTap,
                    accent: baseColor,
                    // Kind and name open together: one line of a name alone is
                    // too low for a finger.
                    child: SizedBox(
                      key: const ValueKey<String>('marker_overlay.titleTarget'),
                      width: double.infinity,
                      child: nameGroup,
                    ),
                  ),
                )
              else
                nameGroup,
              if (showLinkedContext) ...[
                if (!coverOverhang) const SizedBox(height: 4),
                if (showLinkedTitle)
                  Text(
                    normalizedLinkedTitle,
                    maxLines: coverOverhang ? spec.linkedTitleLines : null,
                    overflow: coverOverhang ? TextOverflow.ellipsis : null,
                    style: KubusFamilyType.of(context).rowTitle,
                  ),
                if (showLinkedSubtitle) ...[
                  if (showLinkedTitle) const SizedBox(height: 2),
                  // The place, then the dates.
                  for (final part in MarkerOverlayCardMetrics.headerParts(
                      normalizedLinkedSubtitle))
                    Text(
                      part,
                      maxLines: coverOverhang
                          ? MarkerOverlayCardMetrics.headerPartLines
                          : null,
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
                    maxLines: coverOverhang ? spec.bylineLines : 2,
                    overflow: TextOverflow.ellipsis,
                    style: KubusFamilyType.of(context)
                        .body
                        .copyWith(height: 21 / 17)),
              if (artwork != null) ...[
                if (!coverOverhang) const SizedBox(height: KubusSpacing.xs),
                ArtworkCreatorByline(
                  includeByPrefix: false,
                  artwork: artwork,
                  maxLines: coverOverhang ? spec.bylineLines : 2,
                  style: KubusFamilyType.of(context)
                      .body
                      .copyWith(height: 21 / 17),
                ),
              ],
              if (normalizedPlace != null && normalizedPlace.isNotEmpty) ...[
                Text(normalizedPlace,
                    key: const ValueKey<String>('marker_overlay_place'),
                    maxLines: coverOverhang ? spec.placeLines : null,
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
