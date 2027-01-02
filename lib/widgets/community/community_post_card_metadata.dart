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
  for (final subjectRef in subjectRefsFromPost(post)) {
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
        subtitle: subjectRef.subtitle,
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
