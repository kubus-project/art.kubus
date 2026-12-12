part of 'community_post_card.dart';

class _RepostInnerCard extends StatelessWidget {
  const _RepostInnerCard({
    required this.post,
    required this.accentColor,
    required this.onOpenPostDetail,
    this.onOpenProfileIdentity,
    this.flat = false,
  });

  final CommunityPost post;
  final Color accentColor;
  final ValueChanged<CommunityPost> onOpenPostDetail;
  final ValueChanged<ProfileIdentityData>? onOpenProfileIdentity;

  /// The phone Feed's quote: the same parts on the ground, set apart by its
  /// indent instead of a rule (contract 3.5), square, at the Feed's sizes.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final roles = KubusColorRoles.of(context);
    final openAuthorProfile = onOpenProfileIdentity == null
        ? () => openProfileIdentity(context, post.authorIdentityData)
        : () => onOpenProfileIdentity!(post.authorIdentityData);

    if (flat) return _buildFlat(context, roles, openAuthorProfile);

    return GestureDetector(
      onTap: () => onOpenPostDetail(post),
      child: Container(
        // A quoted reference inside the post, not a second card.
        margin: const EdgeInsets.only(top: KubusSpacing.sm),
        padding: const EdgeInsets.all(KubusSpacing.md),
        decoration: BoxDecoration(
          color: roles.ground,
          border: Border(
            left: BorderSide(color: roles.ruleStrong, width: 2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: ProfileIdentitySummary(
                    identity: post.authorIdentityData,
                    layout: ProfileIdentityLayout.row,
                    avatarRadius: 16,
                    allowFabricatedFallback: true,
                    fetchMissingAvatar: false,
                    onTap: openAuthorProfile,
                    titleStyle: KubusTextStyles.navMetaLabel.copyWith(
                      fontWeight: FontWeight.bold,
                      color: scheme.onSurface,
                    ),
                    subtitleStyle: KubusTextStyles.navMetaLabel.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                Text(
                  _timeAgo(
                      context, post.timestamp, AppLocalizations.of(context)),
                  style: KubusTextStyles.compactBadge.copyWith(
                    fontSize: KubusChromeMetrics.navBadgeLabel + 2,
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: KubusSpacing.sm),
            CommunityPostCaption(
              text: post.content,
              hasMedia: communityPostMediaUrls(post).isNotEmpty,
              style: KubusTextStyles.navMetaLabel.copyWith(
                color: scheme.onSurface,
              ),
            ),
            if (communityPostMediaUrls(post).isNotEmpty) ...[
              const SizedBox(height: KubusSpacing.sm + KubusSpacing.xxs),
              CommunityPostMediaCarousel(
                key: ValueKey<String>('quoted-media-${post.id}'),
                mediaUrls: communityPostMediaUrls(post),
                compact: true,
                onOpenMedia: () => onOpenPostDetail(post),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFlat(
    BuildContext context,
    KubusColorRoles roles,
    VoidCallback openAuthorProfile,
  ) {
    TextStyle line(Color color, {FontWeight weight = FontWeight.w400}) =>
        KubusTypography.content(
          fontSize: 15,
          fontWeight: weight,
          height: 1.25,
          color: color,
        );
    final mediaUrls = communityPostMediaUrls(post);
    return Padding(
      key: ValueKey<String>('flat_quote_${post.id}'),
      // The indent a reply has under its comment.
      padding: const EdgeInsets.only(left: 21, top: KubusSpacing.sm),
      child: InkWell(
        onTap: () => onOpenPostDetail(post),
        focusColor: roles.focus.withValues(alpha: 0.16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: ProfileIdentitySummary(
                    identity: post.authorIdentityData,
                    avatarRadius: 17,
                    allowFabricatedFallback: true,
                    fetchMissingAvatar: false,
                    // Avatars are squares (contract 12).
                    cornerRadiusFactor: 0,
                    minTapHeight: 48,
                    onTap: openAuthorProfile,
                    titleStyle: line(
                      roles.foreground,
                      weight: FontWeight.w800,
                    ),
                    subtitleStyle: line(roles.foregroundMuted),
                  ),
                ),
                const SizedBox(width: KubusSpacing.sm),
                Text(
                  _timeAgo(
                    context,
                    post.timestamp,
                    AppLocalizations.of(context),
                  ),
                  style: line(roles.foregroundMuted),
                ),
              ],
            ),
            if (post.content.trim().isNotEmpty) ...[
              const SizedBox(height: KubusSpacing.xs),
              CommunityPostCaption(
                text: post.content,
                hasMedia: mediaUrls.isNotEmpty,
                flat: true,
                style: KubusTypography.content(
                  fontSize: 15,
                  height: 1.45,
                  color: roles.foreground,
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
                onOpenMedia: () => onOpenPostDetail(post),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
