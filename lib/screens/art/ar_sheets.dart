import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/artwork_cover_fallback.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/home/home_parts.dart' show HomeLink;
import '../../widgets/inline_loading.dart';

Future<T?> showAccountKubusSheet<T>({
  required BuildContext context,
  required String title,
  Widget? titleContent,
  required WidgetBuilder builder,
}) =>
    showKubusSheet<T>(
      context: context,
      title: title,
      titleContent: titleContent,
      builder: (sheetContext) => KubusAccountBound(
        enabled: true,
        child: Builder(builder: builder),
      ),
    );

class ArSheetActionRow extends StatelessWidget {
  const ArSheetActionRow({
    super.key,
    required this.label,
    required this.glyph,
    required this.onPressed,
    this.destructive = false,
    this.selected = false,
    this.subtitle,
  });

  final String label;
  final KubusGlyph glyph;
  final VoidCallback? onPressed;
  final bool destructive;
  final bool selected;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final color = destructive
        ? KubusColorRoles.of(context).destructive
        : selected
            ? colors.active
            : colors.ink;
    return KubusPressable(
      label: label,
      onPressed: onPressed,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 48),
        color: colors.ground,
        padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
        child: Row(
          children: [
            KubusIcon(glyph, size: 24, color: color),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style:
                        KubusFamilyType.of(context).body.copyWith(color: color),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: KubusSpace.s8),
                    Text(
                      subtitle!,
                      style: KubusFamilyType.of(context)
                          .body
                          .copyWith(color: colors.secondary),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ArSettingsSheet extends StatelessWidget {
  const ArSettingsSheet({
    super.key,
    this.flashLabel,
    this.flashEnabled = false,
    this.onToggleFlash,
    this.markerAction,
    required this.clearAllLabel,
    required this.onClearAll,
    required this.resetLabel,
    required this.onReset,
  });

  final String? flashLabel;
  final bool flashEnabled;
  final VoidCallback? onToggleFlash;
  final Widget? markerAction;
  final String clearAllLabel;
  final VoidCallback onClearAll;
  final String resetLabel;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (flashLabel != null && onToggleFlash != null)
          _FlashRow(
            label: flashLabel!,
            enabled: flashEnabled,
            onPressed: onToggleFlash!,
          ),
        if (markerAction != null) markerAction!,
        ArSheetActionRow(
          label: clearAllLabel,
          glyph: KubusGlyph.trash,
          onPressed: onClearAll,
          destructive: true,
        ),
        ArSheetActionRow(
          label: resetLabel,
          glyph: KubusGlyph.refresh,
          onPressed: onReset,
        ),
      ],
    );
  }
}

class _FlashRow extends StatelessWidget {
  const _FlashRow({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return Semantics(
      label: label,
      checked: enabled,
      button: true,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: KubusPressable(
          label: label,
          onPressed: onPressed,
          selected: enabled,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 48),
            color: colors.ground,
            padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: enabled ? colors.ink : colors.ground,
                    border: Border.all(color: colors.ink, width: 2),
                  ),
                  child: enabled
                      ? KubusIcon(KubusGlyph.flash,
                          size: 16, color: colors.ground)
                      : null,
                ),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Text(
                    label,
                    style: KubusFamilyType.of(context)
                        .body
                        .copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ArMoreActionsSheet extends StatelessWidget {
  const ArMoreActionsSheet({
    super.key,
    required this.libraryLabel,
    required this.onOpenLibrary,
    required this.settingsLabel,
    required this.onOpenSettings,
  });

  final String libraryLabel;
  final VoidCallback onOpenLibrary;
  final String settingsLabel;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ArSheetActionRow(
            label: libraryLabel,
            glyph: KubusGlyph.folder,
            onPressed: onOpenLibrary,
          ),
          ArSheetActionRow(
            label: settingsLabel,
            glyph: KubusGlyph.settings,
            onPressed: onOpenSettings,
          ),
        ],
      );
}

class ArArtworkChoice {
  const ArArtworkChoice({
    required this.id,
    required this.title,
    required this.artist,
    required this.coverUrl,
    required this.onPressed,
  });

  final String id;
  final String title;
  final String artist;
  final String? coverUrl;
  final VoidCallback onPressed;
}

class ArArtworkChoiceSheet extends StatelessWidget {
  const ArArtworkChoiceSheet({
    super.key,
    required this.works,
    this.emptyLabel,
    this.isLoading = false,
    this.didNotLoad = false,
    this.retryLabel,
    this.onRetry,
    required this.byArtist,
  });

  final List<ArArtworkChoice> works;
  final String? emptyLabel;
  final bool isLoading;
  final bool didNotLoad;
  final String? retryLabel;
  final VoidCallback? onRetry;
  final String Function(String artist) byArtist;

  @override
  Widget build(BuildContext context) {
    if (works.isEmpty) {
      if (didNotLoad && retryLabel != null && onRetry != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              emptyLabel ?? '',
              style: KubusFamilyType.of(context).body,
            ),
            HomeLink(retryLabel!, onRetry!, start: true),
          ],
        );
      }
      if (isLoading) {
        return InlineLoading(
          height: 8,
          progress: null,
          color: KubusFamilyColors.of(context).ink,
          animate: true,
        );
      }
      if (emptyLabel == null) return const SizedBox.shrink();
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
          child: Text(
            emptyLabel!,
            style: KubusFamilyType.of(context).body,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final work in works) ...[
          _ArtworkRow(
            key: ValueKey<String>(work.id),
            title: work.title,
            recordId: work.id,
            artist: byArtist(work.artist),
            coverUrl: work.coverUrl,
            onOpen: work.onPressed,
          ),
          const SizedBox(height: KubusSpace.s8),
        ],
      ],
    );
  }
}

class ArPlacedArtworkRow extends StatelessWidget {
  const ArPlacedArtworkRow({
    super.key,
    required this.title,
    this.recordId,
    required this.artist,
    required this.coverUrl,
    required this.onOpen,
    required this.onRemove,
    required this.removeLabel,
  });

  final String title;
  final String? recordId;
  final String artist;
  final String? coverUrl;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final String removeLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ArtworkRow(
            title: title,
            recordId: recordId,
            artist: artist,
            coverUrl: coverUrl,
            onOpen: onOpen,
          ),
        ),
        KubusPressable(
          label: removeLabel,
          tooltip: removeLabel,
          onPressed: onRemove,
          child: SizedBox(
            width: 44,
            height: 44,
            child: KubusIcon(
              KubusGlyph.trash,
              color: KubusColorRoles.of(context).destructive,
            ),
          ),
        ),
      ],
    );
  }
}

class _ArtworkRow extends StatelessWidget {
  const _ArtworkRow({
    super.key,
    required this.title,
    required this.recordId,
    required this.artist,
    required this.coverUrl,
    required this.onOpen,
  });

  final String title;
  final String? recordId;
  final String artist;
  final String? coverUrl;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return KubusPressable(
      label: title,
      onPressed: onOpen,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _ArtworkPicture(
              title: title,
              recordId: recordId,
              imageUrl: coverUrl,
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: type.body.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  Text(
                    artist,
                    style: type.body.copyWith(color: colors.secondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ArArtworkDetailsSheet extends StatelessWidget {
  const ArArtworkDetailsSheet({
    super.key,
    required this.artist,
    this.modelLabel,
    this.model,
    required this.scaleLabel,
    required this.placedLabel,
    required this.scale,
    required this.placed,
    required this.shareLabel,
    required this.likeLabel,
    required this.saveLabel,
    required this.liked,
    required this.saved,
    required this.onShare,
    required this.onLike,
    required this.onSave,
  });

  final String artist;
  final String? modelLabel;
  final String? model;
  final String scaleLabel;
  final String placedLabel;
  final String scale;
  final String placed;
  final String shareLabel;
  final String likeLabel;
  final String saveLabel;
  final bool liked;
  final bool saved;
  final VoidCallback? onShare;
  final VoidCallback? onLike;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(artist, style: KubusFamilyType.of(context).body),
          const SizedBox(height: KubusSpace.s13),
          if (modelLabel != null && model != null && model!.trim().isNotEmpty)
            _detail(context, modelLabel!, model!),
          _detail(context, scaleLabel, scale),
          _detail(context, placedLabel, placed),
          const SizedBox(height: KubusSpace.s13),
          ArSheetActionRow(
            label: shareLabel,
            glyph: KubusGlyph.share,
            onPressed: onShare,
          ),
          ArSheetActionRow(
            label: likeLabel,
            glyph: KubusGlyph.heart(liked),
            onPressed: onLike,
            selected: liked,
          ),
          ArSheetActionRow(
            label: saveLabel,
            glyph: KubusGlyph.bookmark(saved),
            onPressed: onSave,
            selected: saved,
          ),
        ],
      );

  Widget _detail(BuildContext context, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: KubusSpace.s8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(label, style: KubusFamilyType.of(context).body),
            ),
            const SizedBox(width: KubusSpace.s13),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: KubusFamilyType.of(context).body,
              ),
            ),
          ],
        ),
      );
}

class ArCountedSheetTitle extends StatelessWidget {
  const ArCountedSheetTitle({
    super.key,
    required this.title,
    required this.count,
  });

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final titleStyle = type.heading.copyWith(
      fontSize: 24,
      height: 29 / 24,
      fontWeight: FontWeight.w800,
    );
    return Row(
      children: [
        Flexible(
          child: Text(
            title,
            style: titleStyle,
          ),
        ),
        const SizedBox(width: KubusSpace.s8),
        Text(
          '($count)',
          style: titleStyle.copyWith(fontWeight: FontWeight.w400),
        ),
      ],
    );
  }
}

class ArSheetTitle extends StatelessWidget {
  const ArSheetTitle({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Text(
        title,
        style: KubusFamilyType.of(context).heading.copyWith(
              fontSize: 24,
              height: 29 / 24,
              fontWeight: FontWeight.w800,
            ),
      );
}

class _ArtworkPicture extends StatelessWidget {
  const _ArtworkPicture({
    required this.title,
    required this.recordId,
    required this.imageUrl,
  });

  final String title;
  final String? recordId;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return KubusCachedImage(
      imageUrl: imageUrl,
      width: 55,
      height: 55,
      semanticLabel: title,
      placeholderBuilder: (_) => SizedBox(
        width: 55,
        height: 55,
        child: ArtworkCoverFallback(recordId: recordId, small: true),
      ),
      errorBuilder: (_, __, ___) => SizedBox(
        width: 55,
        height: 55,
        child: ArtworkCoverFallback(recordId: recordId, small: true),
      ),
    );
  }
}
