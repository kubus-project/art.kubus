import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../community/community_composer_media.dart';
import '../../community/community_upload_feedback.dart';
import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../inline_loading.dart';
import '../common/kubus_icon.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_stock_icon.dart';

/// Ordered thumbnails for the Community composer, shared by mobile and desktop.
///
/// Shows a count after the first item, then a strip of items that can be
/// dragged, nudged with the move buttons, or removed. Add actions live in the
/// shared attachment block above this tray.
class CommunityComposerMediaTray extends StatelessWidget {
  const CommunityComposerMediaTray({
    super.key,
    required this.controller,
    this.thumbnailSize = 96,
    this.showFailure = true,
  });

  final CommunityComposerMediaController controller;
  final double thumbnailSize;
  final bool showFailure;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        final items = controller.items;
        final locked = controller.isLocked;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (items.isNotEmpty || controller.publishError != null)
              const SizedBox(height: KubusSpace.s13),
            if (showFailure && controller.publishError != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  communityComposerFailureMessage(
                    l10n,
                    controller.publishError!,
                    unuploadedMediaCount: controller.hasFailedUploads
                        ? controller.unuploadedCount
                        : null,
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                ),
              ),
              const SizedBox(height: KubusSpacing.xs),
            ],
            // Offered also where the host says the failure itself: the post may
            // already be there.
            if (controller.publishError != null &&
                communityPostAlreadyCommitted(controller.publishError!))
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(AppConfig.appBaseUrl).resolve('/community'),
                  webOnlyWindowName: '_blank',
                ),
                icon: const KubusStockIcon(Icons.open_in_new, size: 18),
                label: Text(l10n.communityComposerCheckFeed),
              ),
            if (items.isNotEmpty)
              Text(
                l10n.communityComposerMediaCount(
                  controller.length,
                  controller.maxItems,
                ),
                style: KubusTypography.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            if (controller.isFull)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpacing.xs),
                child: Text(
                  l10n.communityComposerMediaLimitReached(controller.maxItems),
                  style: KubusTypography.inter(
                    fontSize: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (items.isNotEmpty)
              SizedBox(
                height: thumbnailSize + (items.length > 1 ? 44 : 0),
                child: ReorderableListView.builder(
                  scrollDirection: Axis.horizontal,
                  buildDefaultDragHandles: false,
                  padding: EdgeInsets.zero,
                  itemCount: items.length,
                  onReorderItem: (from, to) {
                    if (locked) return;
                    controller.reorder(from, to);
                  },
                  proxyDecorator: (child, index, animation) =>
                      Material(color: Colors.transparent, child: child),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Padding(
                      key: ValueKey<String>(item.id),
                      padding: const EdgeInsets.only(right: KubusSpacing.sm),
                      child: ReorderableDelayedDragStartListener(
                        index: index,
                        child: _CommunityComposerMediaThumbnail(
                          item: item,
                          position: index + 1,
                          total: items.length,
                          size: thumbnailSize,
                          locked: locked,
                          canMoveEarlier: index > 0,
                          canMoveLater: index < items.length - 1,
                          onRemove: () => controller.remove(item.id),
                          onMoveEarlier: () => controller.moveBy(item.id, -1),
                          onMoveLater: () => controller.moveBy(item.id, 1),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CommunityComposerMediaThumbnail extends StatelessWidget {
  const _CommunityComposerMediaThumbnail({
    required this.item,
    required this.position,
    required this.total,
    required this.size,
    required this.locked,
    required this.canMoveEarlier,
    required this.canMoveLater,
    required this.onRemove,
    required this.onMoveEarlier,
    required this.onMoveLater,
  });

  final CommunityComposerMediaItem item;
  final int position;
  final int total;
  final double size;
  final bool locked;
  final bool canMoveEarlier;
  final bool canMoveLater;
  final VoidCallback onRemove;
  final VoidCallback onMoveEarlier;
  final VoidCallback onMoveLater;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final failed = item.status == CommunityComposerUploadStatus.failed;
    final uploading = item.status == CommunityComposerUploadStatus.uploading;
    final typeLabel = item.isVideo ? l10n.commonVideo : l10n.commonImage;
    final positionLabel = l10n.communityMediaCarouselPosition(position, total);

    return Semantics(
      container: true,
      label: item.isVideo
          ? '$typeLabel, $positionLabel, ${item.name}'
          : '$typeLabel, $positionLabel',
      child: SizedBox(
        width: size,
        height: size + (total > 1 ? 44 : 0),
        child: Column(
          children: [
            SizedBox.square(
              dimension: size,
              child: ClipRect(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: failed ? KubusColors.error : Colors.transparent,
                      width: failed ? 2 : 0,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _buildPreview(context),
                      if (uploading)
                        ColoredBox(
                          color: scheme.surface.withValues(alpha: 0.6),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: InlineLoading(
                                tileSize: 4,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ),
                      if (failed)
                        ColoredBox(
                          color: scheme.surface.withValues(alpha: 0.6),
                          child: Center(
                            child: KubusStockIcon(
                              Icons.error_outline,
                              color: KubusColors.error,
                              size: 24,
                            ),
                          ),
                        ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: _TileIconButton(
                          tooltip: l10n.commonRemove,
                          glyph: KubusGlyph.close,
                          onPressed: locked ? null : onRemove,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (total > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _TileIconButton(
                    tooltip: l10n.communityComposerMediaMoveEarlier,
                    glyph: KubusGlyph.back,
                    onPressed: locked || !canMoveEarlier ? null : onMoveEarlier,
                  ),
                  _TileIconButton(
                    tooltip: l10n.communityComposerMediaMoveLater,
                    glyph: KubusGlyph.back,
                    reverse: true,
                    onPressed: locked || !canMoveLater ? null : onMoveLater,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final bytes = item.imageBytes;
    if (item.isImage && bytes != null) {
      return Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true);
    }
    final typed = _buildTypedTile(context);
    if (item.isVideo) {
      // The captured poster stands in for the clip. Without one (capture is
      // unavailable here, or still running) the typed tile shows. No player is
      // created for a tile, so a tray of clips never starts several decoders.
      final poster = item.posterBytes;
      if (poster != null && poster.isNotEmpty) {
        return _ComposerVideoPoster(bytes: poster);
      }
      return typed;
    }
    return typed;
  }

  Widget _buildTypedTile(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.primaryContainer.withValues(alpha: 0.4),
      child: Padding(
        padding: const EdgeInsets.all(KubusSpacing.xxs),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            KubusIcon(
              item.isVideo ? KubusGlyph.video : KubusGlyph.camera,
              size: 28,
              color: scheme.primary,
            ),
            const SizedBox(height: KubusSpacing.xxs),
            Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: KubusTypography.inter(
                fontSize: 15,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TileIconButton extends StatelessWidget {
  const _TileIconButton({
    required this.tooltip,
    required this.glyph,
    required this.onPressed,
    this.reverse = false,
  });

  final String tooltip;
  final KubusGlyph glyph;
  final VoidCallback? onPressed;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final family = KubusFamilyColors.of(context);
    return IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        maximumSize: const Size(44, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: family.ground,
        foregroundColor: family.ink,
        disabledForegroundColor: family.ink.withValues(alpha: 0.3),
        shape: const RoundedRectangleBorder(),
      ),
      onPressed: onPressed,
      icon: RotatedBox(
        quarterTurns: reverse ? 2 : 0,
        child: KubusIcon(
          glyph,
          size: 24,
          color: onPressed == null ? family.ink.withValues(alpha: 0.3) : null,
        ),
      ),
    );
  }
}

/// The captured poster of a picked video, with the play mark over it. The tile
/// is a still: it never decodes the clip itself.
class _ComposerVideoPoster extends StatelessWidget {
  const _ComposerVideoPoster({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true),
          Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: roles.surfaceOverlay,
                border: Border.all(
                  color: roles.ruleStrong,
                  width: KubusSizes.hairline,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(KubusSpacing.xs),
                child: KubusStockIcon(
                  Icons.play_arrow_rounded,
                  size: 18,
                  color: roles.active,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
