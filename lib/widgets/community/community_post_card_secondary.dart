part of 'community_post_card.dart';

class _RepostInnerCard extends StatelessWidget {
  const _RepostInnerCard({
    required this.post,
    required this.onOpenPostDetail,
    this.onOpenPostMedia,
    this.onOpenProfileIdentity,
  });

  final CommunityPost post;
  final ValueChanged<CommunityPost> onOpenPostDetail;
  final ValueChanged<CommunityPostMediaSelection>? onOpenPostMedia;
  final ValueChanged<ProfileIdentityData>? onOpenProfileIdentity;

  /// The same parts as a post on the ground, set apart by its indent instead of
  /// a rule (contract 3.5), square, at the Feed's sizes.
  @override
  Widget build(BuildContext context) {
    final openAuthorProfile = onOpenProfileIdentity == null
        ? () => openProfileIdentity(context, post.authorIdentityData)
        : () => onOpenProfileIdentity!(post.authorIdentityData);
    final mediaUrls = communityPostMediaUrls(post);
    return Padding(
      key: ValueKey<String>('flat_quote_${post.id}'),
      // The indent a reply has under its comment.
      padding: const EdgeInsets.only(left: 21, top: KubusSpacing.sm),
      child: KubusFlatTap.around(
        onTap: () => onOpenPostDetail(post),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The Feed post's own head: the name, then where and when.
            _FlatPostAuthor(post: post, onTap: openAuthorProfile),
            if (post.content.trim().isNotEmpty) ...[
              const SizedBox(height: KubusSpacing.xs),
              CommunityPostCaption(
                text: post.content,
                hasMedia: mediaUrls.isNotEmpty,
                flat: true,
                style: KubusTypography.content(
                  fontSize: 15,
                  height: 1.45,
                  color: KubusColorRoles.of(context).foreground,
                ),
              ),
            ],
            if (mediaUrls.isNotEmpty) ...[
              const SizedBox(height: KubusSpacing.sm),
              CommunityPostMediaCarousel(
                key: ValueKey<String>('quoted-media-${post.id}'),
                mediaUrls: mediaUrls,
                compact: true,
                squareCorners: true,
                onOpenMedia: onOpenPostMedia,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
