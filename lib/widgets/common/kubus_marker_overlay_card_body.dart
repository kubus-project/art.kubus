part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardBodyParts on KubusMarkerOverlayCard {
  int _badgeCount() => markerOverlayBadgeCount(
        marker: marker,
        artwork: artwork,
        // The header's kind line carries the distance.
        distanceText: null,
        canPresentExhibition: canPresentExhibition,
      );

  /// Reads through `ArtMarker.subjectCategory`, so it also resolves nested and
  /// top-level payload shapes.
  String? _subjectCategoryLabel(AppLocalizations l10n) {
    final subject = (marker.subjectCategory ?? '').trim();
    if (subject.isEmpty ||
        marker.publicWorkMedium != null ||
        ArtMarker.isGenericPublicArt(subject)) {
      return null;
    }
    return markerCategoryLabel(l10n, marker, subject);
  }

  String? get _makerName {
    final name = (marker.artistName ?? '').trim();
    return name.isEmpty || name.toLowerCase() == 'unknown' ? null : name;
  }

  Widget? _buildMetadataTier({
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

    // The work's kind and the distance stand in the card's kind line. A second
    // kind, when a work's own category stands there, is a badge.
    final category = _workCategory(marker, artwork, l10n) ?? '';
    final subjectLabel = _subjectCategoryLabel(l10n);
    final inKindLine = category == subjectLabel ||
        ((category.isEmpty || category == 'General') &&
            (linkedSubjectTypeLabel?.trim().isEmpty ?? true));
    if (subjectLabel != null && !inKindLine) {
      badges.add(_OverlayMetaBadge(label: subjectLabel));
    }

    if (canPresentExhibition) {
      badges.add(
        _OverlayMetaBadge(
          label: l10n.markerBadgeAttendanceRecord,
          accent: scheme.onSurface,
        ),
      );
    }

    if (badges.isEmpty) return null;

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
