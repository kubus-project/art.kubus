part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardBodyParts on KubusMarkerOverlayCard {
  int _badgeCount() => markerOverlayBadgeCount(
        marker: marker,
        artwork: artwork,
        distanceText: distanceText,
        canPresentExhibition: canPresentExhibition,
      );

  Widget _buildMetadataTier({
    required BuildContext context,
    required ColorScheme scheme,
    required Color baseColor,
    required Artwork? artwork,
    required ArtMarker marker,
    required bool canPresentExhibition,
    required bool isPromoted,
    required String? distanceText,
    required bool coverOverhang,
    required bool compact,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final badges = <Widget>[];

    if (distanceText != null && distanceText.trim().isNotEmpty) {
      badges.add(
        _OverlayMetaBadge(
          label: distanceText.trim(),
          accent: baseColor,
        ),
      );
    }

    if (artwork?.arEnabled ?? false) {
      badges.add(_OverlayMetaBadge(
          label: l10n.mapFilterArEnabled,
          accent: KubusFamilyColors.of(context).active));
    }
    if (isPromoted) {
      badges.add(
        _OverlayMetaBadge(
          label: l10n.markerBadgePromoted,
          accent: KubusColorRoles.of(context).achievementGold,
        ),
      );
    }

    final category = _workCategory(marker, artwork, l10n) ?? '';
    if (!coverOverhang && category.isNotEmpty && category != 'General') {
      badges.add(
        _OverlayMetaBadge(
          label: category,
          accent: baseColor,
        ),
      );
    }

    // Event/exhibition type badge. Reads through `ArtMarker.subjectCategory`, so
    // it also resolves nested and top-level payload shapes.
    final subjectCategory = (marker.subjectCategory ?? '').trim();
    if (subjectCategory.isNotEmpty &&
        marker.publicWorkMedium == null &&
        !ArtMarker.isGenericPublicArt(subjectCategory)) {
      badges.add(
        _OverlayMetaBadge(
          label: mapCategoryLabel(l10n, subjectCategory),
          accent: scheme.onSurfaceVariant,
        ),
      );
    }

    if (canPresentExhibition) {
      badges.add(
        _OverlayMetaBadge(
          label: l10n.markerBadgeAttendanceRecord,
          accent: scheme.onSurface,
        ),
      );
    }

    if (badges.isEmpty) return const SizedBox.shrink();

    return Wrap(
        spacing: 8,
        runSpacing: MarkerOverlayCardMetrics.badgeRunSpacing,
        children: badges);
  }

  Widget _buildBody({
    required BuildContext context,
    required ColorScheme scheme,
    required String visibleDescription,
    required int maxLines,
  }) {
    if (visibleDescription.isEmpty || maxLines <= 0) {
      return const SizedBox.shrink();
    }

    return Semantics(
      label: AppLocalizations.of(context)!.markerDescriptionSemanticLabel,
      child: Tooltip(
        message: visibleDescription,
        waitDuration: const Duration(milliseconds: 500),
        child: Text(
          visibleDescription,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: KubusFamilyType.of(context).small.copyWith(
                color: scheme.onSurface,
                height: MarkerOverlayCardMetrics.descriptionLineHeightFactor,
                fontSize: MarkerOverlayCardMetrics.descriptionFontSize,
                fontWeight: FontWeight.w400,
              ),
        ),
      ),
    );
  }
}
