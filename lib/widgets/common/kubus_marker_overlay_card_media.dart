part of 'kubus_marker_overlay_card.dart';

extension _KubusMarkerOverlayCardMediaParts on KubusMarkerOverlayCard {
  Widget _buildImage({
    required Color baseColor,
    required ColorScheme scheme,
    required Color placeholder,
    required String? imageUrl,
    required String? imageVersion,
    required int cacheWidth,
    required int cacheHeight,
    required double imageHeight,
  }) {
    // The height already comes from the shared composition resolver, which
    // reserves the matching space in the overlay. Re-clamping here is what
    // previously let the media collapse whenever `maxHeight` was present.
    final resolvedHeight = imageHeight
        .clamp(
          MarkerOverlayCardMetrics.mediaHeightMinimum,
          MarkerOverlayCardMetrics.mediaHeightRegular,
        )
        .toDouble();
    return ClipRect(
      key: const ValueKey<String>('marker_overlay_media'),
      child: SizedBox(
        height: resolvedHeight,
        width: double.infinity,
        child: imageUrl != null
            ? KubusCachedImage(
                imageUrl: imageUrl,
                skipRecentlyFailed: true,
                width: double.infinity,
                height: resolvedHeight,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.low,
                cacheWidth: cacheWidth,
                cacheHeight: cacheHeight,
                maxDisplayWidth: cacheWidth,
                cacheVersion: imageVersion,
                placeholderBuilder: (context) => ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: InlineLoading(
                        tileSize: 4,
                        color: baseColor.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ),
                errorBuilder: (_, __, ___) =>
                    _emptyMedia(placeholder, resolvedHeight),
              )
            : _emptyMedia(placeholder, resolvedHeight),
      ),
    );
  }

  Widget _emptyMedia(
    Color placeholder,
    double height,
  ) {
    final picture = AvatarMedia.managerPicture(marker.metadata ?? const {});
    // Without a picture of its own: the family drawing of its kind.
    if (marker.type != ArtMarkerType.institution ||
        (picture ?? '').trim().isEmpty) {
      return MapRecordDrawing(
        type: marker.type,
        exhibition: canPresentExhibition,
        recordId: marker.subjectId ?? marker.id,
      );
    }
    return ColoredBox(
      color: placeholder,
      child: Center(
        child: AvatarWidget(
          wallet: '',
          subjectId: marker.subjectId ?? marker.id,
          isInstitution: true,
          avatarUrl: picture,
          displayName: displayTitle,
          radius: (height * 0.32).clamp(28.0, 64.0),
          allowFabricatedFallback: true,
          fetchMissingAvatar: false,
          enableProfileNavigation: false,
          showStatusIndicator: false,
          speakInitials: false,
        ),
      ),
    );
  }
}
