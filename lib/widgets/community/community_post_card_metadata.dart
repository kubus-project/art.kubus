part of 'community_post_card.dart';

/// The previews of the subjects a post links, from the subject provider, the
/// reference's own fields or the post's artwork, with a type label as the last
/// resort. Watches the provider, so call it from a build method.
List<CommunitySubjectPreview> _resolvePostSubjectPreviews(
  BuildContext context,
  CommunityPost post,
) {
  final l10n = AppLocalizations.of(context);
  final subjectProvider = context.watch<CommunitySubjectProvider>();
  final subjectPreviews = <CommunitySubjectPreview>[];
  for (final subjectRef in _resolveSubjectRefs(post)) {
    var preview = subjectProvider.previewFor(subjectRef);
    if (preview != null &&
        preview.startsAt == null &&
        subjectRef.startsAt != null) {
      // The reference carried the start before the provider resolved it.
      preview = CommunitySubjectPreview(
        ref: preview.ref,
        title: preview.title,
        subtitle: preview.subtitle,
        imageUrl: preview.imageUrl,
        startsAt: subjectRef.startsAt,
        startsAtHasTime: subjectRef.startsAtHasTime,
        venue: preview.venue ?? subjectRef.venue,
      );
    }
    if (preview == null && (subjectRef.title ?? '').trim().isNotEmpty) {
      preview = CommunitySubjectPreview(
        ref: subjectRef,
        title: subjectRef.title!.trim(),
        subtitle: subjectRef.subtitle ?? subjectRef.ownerName,
        imageUrl: MediaUrlResolver.resolveDisplayUrl(subjectRef.imageUrl),
        startsAt: subjectRef.startsAt,
        startsAtHasTime: subjectRef.startsAtHasTime,
        venue: subjectRef.venue,
      );
    }
    if (preview == null &&
        subjectRef.normalizedType == 'artwork' &&
        post.artwork != null) {
      preview = CommunitySubjectPreview(
        ref: subjectRef,
        title: post.artwork!.title,
        imageUrl: MediaUrlResolver.resolveDisplayUrl(post.artwork!.imageUrl),
      );
    }
    subjectPreviews.add(
      preview ??
          CommunitySubjectPreview(
            ref: subjectRef,
            title: _subjectTypeLabel(context, subjectRef.normalizedType, l10n),
          ),
    );
  }
  return subjectPreviews;
}

class _PostMetadataSection extends StatelessWidget {
  const _PostMetadataSection({
    required this.post,
    required this.accentColor,
    this.flat = false,
    this.onTagTap,
    this.onMentionTap,
    this.onOpenLocation,
    this.onOpenGroup,
    this.onOpenSubject,
    this.excludeSubjectKey,
    this.resolvedPreviews,
  });

  final CommunityPost post;
  final Color accentColor;

  /// A linked subject the caller already draws itself (the Feed's event post
  /// draws its own event and its "Open event" link).
  final String? excludeSubjectKey;

  /// The post's subject previews when the caller has already resolved them in
  /// this build; unset, the section resolves them itself.
  final List<CommunitySubjectPreview>? resolvedPreviews;

  /// The flat phone Feed's plain lines instead of tinted boxes.
  final bool flat;
  final ValueChanged<String>? onTagTap;
  final ValueChanged<String>? onMentionTap;
  final ValueChanged<CommunityLocation>? onOpenLocation;
  final ValueChanged<CommunityGroupReference>? onOpenGroup;
  final ValueChanged<CommunitySubjectPreview>? onOpenSubject;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subjectPreviews =
        (resolvedPreviews ?? _resolvePostSubjectPreviews(context, post))
            .where((preview) => preview.ref.key != excludeSubjectKey)
            .toList();
    final hasMetadata = post.tags.isNotEmpty ||
        post.mentions.isNotEmpty ||
        post.location != null ||
        subjectPreviews.isNotEmpty ||
        post.group != null;
    final place = communityPostPlace(post.location);
    final canOpenLocation = onOpenLocation != null &&
        post.location?.lat != null &&
        post.location?.lng != null;
    final canOpenGroup = onOpenGroup != null && post.group != null;
    if (!hasMetadata) return const SizedBox.shrink();
    if (flat) {
      return _FlatPostMetadata(
        post: post,
        subjectPreviews: subjectPreviews,
        onTagTap: onTagTap,
        onMentionTap: onMentionTap,
        onOpenLocation: onOpenLocation,
        onOpenGroup: onOpenGroup,
        onOpenSubject: onOpenSubject,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (post.tags.isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.md - KubusSpacing.xxs),
          Wrap(
            spacing: KubusSpacing.sm,
            runSpacing: KubusSpacing.xs + KubusSpacing.xxs,
            children: post.tags
                .map(
                  (tag) => CommunityPostTokenChip(
                    label: '#$tag',
                    onTap: onTagTap == null ? null : () => onTagTap!(tag),
                  ),
                )
                .toList(),
          ),
        ],
        if (post.mentions.isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.sm + KubusSpacing.xxs),
          Wrap(
            spacing: KubusSpacing.sm,
            runSpacing: KubusSpacing.xs + KubusSpacing.xxs,
            children: post.mentions
                .map(
                  (mention) => CommunityPostTokenChip(
                    label: '@$mention',
                    onTap: onMentionTap == null
                        ? null
                        : () => onMentionTap!(mention),
                  ),
                )
                .toList(),
          ),
        ],
        if (place != null) ...[
          const SizedBox(height: KubusSpacing.md),
          MouseRegion(
            cursor:
                canOpenLocation ? SystemMouseCursors.click : MouseCursor.defer,
            child: GestureDetector(
              onTap: canOpenLocation
                  ? () => onOpenLocation!(post.location!)
                  : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.md,
                  vertical: KubusSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(KubusRadius.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.location_on,
                      size: 16,
                      color: scheme.tertiary,
                    ),
                    const SizedBox(width: KubusSpacing.xs + KubusSpacing.xxs),
                    Flexible(
                      child: Text(
                        place.text,
                        style: KubusTextStyles.navMetaLabel.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (post.distanceKm != null) ...[
                      const SizedBox(width: KubusSpacing.sm),
                      Text(
                        '· ${post.distanceKm!.toStringAsFixed(1)} km',
                        style: KubusTextStyles.compactBadge.copyWith(
                          color:
                              scheme.onTertiaryContainer.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
        if (subjectPreviews.isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.md),
          Wrap(
            spacing: KubusSpacing.sm,
            runSpacing: KubusSpacing.sm,
            children: subjectPreviews
                .map((preview) => _SubjectPreviewChip(
                      preview: preview,
                      accentColor: accentColor,
                      onTap: onOpenSubject == null
                          ? null
                          : () => onOpenSubject!(preview),
                    ))
                .toList(growable: false),
          ),
        ],
        if (post.group != null) ...[
          const SizedBox(height: KubusSpacing.md),
          MouseRegion(
            cursor: canOpenGroup ? SystemMouseCursors.click : MouseCursor.defer,
            child: GestureDetector(
              onTap: canOpenGroup ? () => onOpenGroup!(post.group!) : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpacing.md,
                  vertical: KubusSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(KubusRadius.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.groups_2,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: KubusSpacing.sm),
                    Flexible(
                      child: Text(
                        post.group!.name,
                        style: KubusTextStyles.navMetaLabel.copyWith(
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SubjectPreviewChip extends StatelessWidget {
  const _SubjectPreviewChip({
    required this.preview,
    required this.accentColor,
    this.onTap,
  });

  final CommunitySubjectPreview preview;
  final Color accentColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final subjectTypeLabel =
        _subjectTypeLabel(context, preview.ref.normalizedType, l10n);
    final imageUrl = preview.imageUrl;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(KubusSpacing.sm),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(KubusRadius.md),
              border: Border.all(color: scheme.outline.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(KubusRadius.sm),
                  ),
                  child: MediaUrlResolver.resolveDisplayUrl(imageUrl) != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(KubusRadius.sm),
                          child: Image.network(
                            MediaUrlResolver.resolveDisplayUrl(imageUrl)!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              _subjectTypeIcon(preview.ref.normalizedType),
                              color: accentColor,
                              size: 18,
                            ),
                          ),
                        )
                      : Icon(
                          _subjectTypeIcon(preview.ref.normalizedType),
                          color: accentColor,
                          size: 18,
                        ),
                ),
                const SizedBox(width: KubusSpacing.sm),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preview.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KubusTextStyles.navMetaLabel.copyWith(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        l10n?.communitySubjectLinkedLabel(subjectTypeLabel) ??
                            subjectTypeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KubusTextStyles.compactBadge.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: KubusSpacing.xs),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: scheme.onSurface.withValues(alpha: 0.4),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Neutral tag/mention token: flat surface, hairline rule, readable muted
/// text in both themes. Interactive only when a handler exists.
