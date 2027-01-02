import 'dart:async';
import '../map_result_rows.dart';
import '../../common/kubus_icon.dart';
import '../../../utils/kubus_family_tokens.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../features/map/detail/work_category_label.dart';
import '../../../l10n/app_localizations.dart';
import '../../inline_loading.dart';

import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../utils/artwork_media_resolver.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/media_url_resolver.dart';
import '../../artwork_creator_byline.dart';
import '../../common/kubus_cached_image.dart';
import '../../common/kubus_pressable.dart';
import '../map_record_drawing.dart';
import '../../../utils/keyboard_activation_tracker.dart';

String _categoryLabel(BuildContext context, Artwork artwork) {
  final l = AppLocalizations.of(context)!;
  final category = artwork.category.trim();
  return category.isEmpty || category.toLowerCase() == 'general'
      ? l.commonArtwork
      : mapCategoryLabel(l, category);
}

class NearbyItemActivation {
  NearbyItemActivation({required FocusNode node}) : _node = node;

  final FocusNode _node;
  Timer? _timer;

  void markActivated({
    required ValueChanged<bool> keepAlive,
    required bool Function() mounted,
  }) {
    KeyboardActivationTracker.noteInvoker(_node);
    _timer?.cancel();
    keepAlive(true);
    _timer = Timer(const Duration(minutes: 2), () {
      if (!mounted()) return;
      keepAlive(false);
    });
  }

  void dispose() {
    _timer?.cancel();
  }
}

class _SpatialArchiveBadge extends StatelessWidget {
  const _SpatialArchiveBadge({
    required this.accentColor,
    required this.iconColor,
  });

  final Color accentColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: accentColor,
        ),
        child: KubusIcon(KubusGlyph.rotate, size: 16, color: iconColor),
      );
}

class KubusNearbyArtArtworkListItem extends StatefulWidget {
  const KubusNearbyArtArtworkListItem({
    super.key,
    required this.artwork,
    required this.distanceText,
    required this.accentColor,
    required this.onTap,
  });

  final Artwork artwork;
  final String distanceText;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  State<KubusNearbyArtArtworkListItem> createState() =>
      _KubusNearbyArtArtworkListItemState();
}

class _KubusNearbyArtArtworkListItemState
    extends State<KubusNearbyArtArtworkListItem>
    with AutomaticKeepAliveClientMixin<KubusNearbyArtArtworkListItem> {
  // Owned by the row, not by its InkWell: the glass surface around the row can
  // be rebuilt while a card is open, which replaces the InkWell's focus node.
  // This node stays valid across that, so closing the card can return focus.
  final FocusNode _focusNode = FocusNode(debugLabel: 'nearby-art-row');

  // A row that opened a card is kept built while the card is open (bounded), so
  // closing the card can return focus to it. A lazy list would otherwise release
  // it once the sheet or the list re-sorts and the row scrolls out of view.
  bool _keepAlive = false;
  late final NearbyItemActivation _activation =
      NearbyItemActivation(node: _focusNode);

  @override
  bool get wantKeepAlive => _keepAlive;

  @override
  void dispose() {
    _activation.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final row = widget;
    return _nearbyListRow(
      context,
      artwork: row.artwork,
      distanceText: row.distanceText,
      accentColor: row.accentColor,
      onTap: () {
        _activation.markActivated(
          keepAlive: (value) {
            _keepAlive = value;
            updateKeepAlive();
          },
          mounted: () => mounted,
        );
        row.onTap();
      },
      focusNode: _focusNode,
    );
  }
}

/// One nearby row body; [focusNode] is the row's keyboard target.
Widget _nearbyListRow(
  BuildContext context, {
  required Artwork artwork,
  required String distanceText,
  required Color accentColor,
  required VoidCallback onTap,
  required FocusNode focusNode,
}) {
  final c = KubusFamilyColors.of(context);
  final type = KubusFamilyType.of(context);
  return MapResultRow(
      title: artwork.title,
      detail: artwork.artist,
      byline: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_categoryLabel(context, artwork),
              style: type.small, maxLines: 1, overflow: TextOverflow.ellipsis),
          ArtworkCreatorByline(
              artwork: artwork,
              includeByPrefix: false,
              showUsername: true,
              linkToProfile: false,
              maxLines: 2,
              style: type.small),
        ],
      ),
      cover: ArtworkMediaResolver.resolveCover(artwork: artwork),
      placeholder:
          MapRecordDrawing(type: ArtMarkerType.artwork, recordId: artwork.id),
      distance: distanceText.isEmpty ? null : distanceText,
      color: accentColor,
      onTap: onTap,
      focus: focusNode,
      extra: artwork.spatialCaptureCount > 0
          ? Semantics(
              key: const ValueKey('nearby.spatial'),
              label: AppLocalizations.of(context)!.mapSpatialAvailable,
              child:
                  _SpatialArchiveBadge(accentColor: c.ink, iconColor: c.ground))
          : null);
}

class KubusNearbyArtArtworkGridItem extends StatefulWidget {
  const KubusNearbyArtArtworkGridItem({
    super.key,
    required this.artwork,
    required this.distanceText,
    required this.accentColor,
    required this.onTap,
  });

  final Artwork artwork;
  final String distanceText;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  State<KubusNearbyArtArtworkGridItem> createState() =>
      _KubusNearbyArtArtworkGridItemState();
}

class _KubusNearbyArtArtworkGridItemState
    extends State<KubusNearbyArtArtworkGridItem>
    with AutomaticKeepAliveClientMixin<KubusNearbyArtArtworkGridItem> {
  // Owned by the row, not by its InkWell: the glass surface around the row can
  // be rebuilt while a card is open, which replaces the InkWell's focus node.
  // This node stays valid across that, so closing the card can return focus.
  final FocusNode _focusNode = FocusNode(debugLabel: 'nearby-art-row');

  // A row that opened a card is kept built while the card is open (bounded), so
  // closing the card can return focus to it. A lazy list would otherwise release
  // it once the sheet or the list re-sorts and the row scrolls out of view.
  bool _keepAlive = false;
  late final NearbyItemActivation _activation =
      NearbyItemActivation(node: _focusNode);

  @override
  bool get wantKeepAlive => _keepAlive;

  @override
  void dispose() {
    _activation.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final row = widget;
    return _nearbyGridRow(
      context,
      artwork: row.artwork,
      distanceText: row.distanceText,
      accentColor: row.accentColor,
      onTap: () {
        _activation.markActivated(
          keepAlive: (value) {
            _keepAlive = value;
            updateKeepAlive();
          },
          mounted: () => mounted,
        );
        row.onTap();
      },
      focusNode: _focusNode,
    );
  }
}

/// One nearby row body; [focusNode] is the row's keyboard target.
Widget _nearbyGridRow(
  BuildContext context, {
  required Artwork artwork,
  required String distanceText,
  required Color accentColor,
  required VoidCallback onTap,
  required FocusNode focusNode,
}) {
  final scheme = Theme.of(context).colorScheme;
  final textOnAccent =
      ThemeData.estimateBrightnessForColor(accentColor) == Brightness.dark
          ? KubusColors.textPrimaryDark
          : KubusColors.textPrimaryLight;

  return KubusPressable(
    label: artwork.title,
    onPressed: onTap,
    focusNode: focusNode,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            _ArtworkThumbnail(
              recordId: artwork.id,
              url: ArtworkMediaResolver.resolveCover(artwork: artwork),
              cacheVersion: KubusCachedImage.versionTokenFromDate(
                artwork.mediaVersionDate,
              ),
              width: double.infinity,
              height: 120,
              borderRadius: 0,
              iconSize: 28,
            ),
            if (artwork.spatialCaptureCount > 0)
              Positioned(
                top: 8,
                right: 8,
                child: _SpatialArchiveBadge(
                  accentColor: accentColor,
                  iconColor: textOnAccent,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _categoryLabel(context, artwork),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KubusFamilyType.of(context).small,
        ),
        const SizedBox(height: 2),
        Text(
          artwork.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: KubusHeaderMetrics.sectionSubtitle,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
        ),
        const SizedBox(height: 2),
        ArtworkCreatorByline(
          artwork: artwork,
          includeByPrefix: false,
          showUsername: false,
          linkToProfile: false,
          maxLines: 1,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: KubusTextStyles.sectionSubtitle.fontSize,
                color: scheme.onSurfaceVariant,
              ),
        ),
        const Spacer(),
        Text(distanceText, style: KubusFamilyType.of(context).small),
      ],
    ),
  );
}

class _ArtworkThumbnail extends StatelessWidget {
  const _ArtworkThumbnail({
    required this.recordId,
    required this.url,
    this.cacheVersion,
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.iconSize,
  });

  final String recordId;
  final String? url;
  final String? cacheVersion;
  final double width;
  final double height;
  final double borderRadius;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1.0;
    final cacheWidth = width.isFinite && width > 0
        ? (width * dpr).clamp(64.0, 1024.0).round()
        : null;
    final cacheHeight = height.isFinite && height > 0
        ? (height * dpr).clamp(64.0, 1024.0).round()
        : null;
    final resolved =
        MediaUrlResolver.resolveDisplayUrl(url, maxWidth: cacheWidth);

    // No picture: the work's default drawing, as in the card (R59/5).
    final drawing =
        MapRecordDrawing(type: ArtMarkerType.artwork, recordId: recordId);
    Widget child;
    if (resolved == null || resolved.isEmpty) {
      child = drawing;
    } else {
      child = KubusCachedImage(
        imageUrl: resolved,
        width: width,
        height: height,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        maxDisplayWidth: cacheWidth,
        cacheVersion: cacheVersion,
        placeholderBuilder: (context) => ColoredBox(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
          child: Center(
            child: SizedBox(
              width: math.max(16.0, iconSize - 8),
              height: math.max(16.0, iconSize - 8),
              child: const InlineLoading(tileSize: 4),
            ),
          ),
        ),
        errorBuilder: (_, __, ___) => drawing,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(width: width, height: height, child: child),
    );
  }
}
