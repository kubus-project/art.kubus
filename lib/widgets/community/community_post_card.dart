import 'dart:math' as math;

import 'package:art_kubus/models/community_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../models/community_subject.dart';
import '../../providers/community_subject_provider.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_distance_format.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/profile_package_prefetcher.dart';
import '../../utils/community_post_navigation.dart';
import '../identity/kubus_identity_avatar.dart';
import '../profile_identity_summary.dart';
import 'community_post_caption.dart';
import 'community_post_token_chip.dart';
import 'community_post_media_carousel.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_square_title.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_focus_ring.dart';
import '../../models/pending_action_intent.dart';
import '../../providers/pending_action_provider.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import 'post_like_settlement.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_stock_icon.dart';
import '../common/kubus_whole_words.dart';

part 'community_post_card_flat.dart';
part 'community_post_card_interactions.dart';
part 'community_post_card_metadata.dart';
part 'community_post_card_secondary.dart';

class CommunityPostCard extends StatelessWidget {
  const CommunityPostCard({
    super.key,
    required this.post,
    required this.accentColor,
    required this.onOpenPostDetail,
    this.onOpenAuthorProfile,
    this.onOpenProfileIdentity,
    this.onOpenPostMedia,
    this.initialMediaIndex = 0,
    this.initialMediaUrl,
    this.onToggleLike,
    this.onOpenComments,
    this.onRepost,
    this.onShare,
    this.onToggleBookmark,
    this.onMoreOptions,
    this.onShowLikes,
    this.onShowReposts,
    this.onTagTap,
    this.onMentionTap,
    this.onOpenLocation,
    this.onOpenGroup,
    this.onOpenSubject,
    this.commentsExpanded = false,
    this.expandCaption = false,
    this.mediaBeforeCaption = false,
    this.groupFeed = false,
    this.homePanel = false,
    this.flatFeed = false,
    this.desktopFeed = false,
    this.profileRow = false,
    this.headOpensAuthor = false,
    this.desktopPostDetail = false,
    this.externalPostRail = false,
    this.desktopPostOpening = false,
    this.flatPostDetail = false,
    this.leadingAuthorAction,
    this.inlineComments,
    this.pinnedSurfaceName,
    this.replyCount,
  }) : assert(
          !homePanel || onMoreOptions == null,
          'The flat Home card has no more-options control; '
          'homePanel: true cannot carry onMoreOptions.',
        );

  final CommunityPost post;
  final Color accentColor;

  /// The number of replies the page already knows, when it is newer than the
  /// one the post was read with. The post itself is never copied for it: likes
  /// and saves arrive on that one object.
  final int? replyCount;

  int get shownReplyCount => replyCount ?? post.commentCount;

  /// Entry previews use the same age and localized counts as a full card.
  static String age(BuildContext context, CommunityPost post) =>
      _timeAgo(context, post.timestamp, AppLocalizations.of(context));

  static Widget counts(CommunityPost post) =>
      _PostStatsLine(homePanel: true, post: post);

  final ValueChanged<CommunityPost> onOpenPostDetail;
  final VoidCallback? onOpenAuthorProfile;
  final ValueChanged<ProfileIdentityData>? onOpenProfileIdentity;
  final void Function(CommunityPost, CommunityPostMediaSelection)?
      onOpenPostMedia;
  final int initialMediaIndex;
  final String? initialMediaUrl;

  ValueChanged<CommunityPostMediaSelection>? mediaOpeningFor(
    BuildContext context,
    CommunityPost target,
  ) {
    if (flatPostDetail || desktopPostOpening) return null;
    return (selection) {
      final openSelectedMedia = onOpenPostMedia;
      if (openSelectedMedia != null) {
        openSelectedMedia(target, selection);
      } else {
        onOpenPostDetail(target);
      }
    };
  }

  ValueChanged<CommunityPostMediaSelection>? quotedMediaOpeningFor(
    BuildContext context,
    CommunityPost target,
  ) =>
      (selection) {
        final openSelectedMedia = onOpenPostMedia;
        if (openSelectedMedia != null) {
          openSelectedMedia(target, selection);
        } else {
          onOpenPostDetail(target);
        }
      };

  final VoidCallback? onToggleLike;
  final VoidCallback? onOpenComments;
  final VoidCallback? onRepost;
  final VoidCallback? onShare;
  final VoidCallback? onToggleBookmark;

  final VoidCallback? onMoreOptions;

  final VoidCallback? onShowLikes;
  final VoidCallback? onShowReposts;

  final ValueChanged<String>? onTagTap;
  final ValueChanged<String>? onMentionTap;
  final ValueChanged<CommunityLocation>? onOpenLocation;
  final ValueChanged<CommunityGroupReference>? onOpenGroup;
  final ValueChanged<CommunitySubjectPreview>? onOpenSubject;
  final bool commentsExpanded;

  /// Shows the complete caption by default. The post detail screen sets this so
  /// feed truncation never applies to the full post.
  final bool expandCaption;
  final bool mediaBeforeCaption;

  /// The wide group timeline uses a portrait stage even with its caption first.
  final bool groupFeed;

  /// Home keeps the caption-first card interactions and media framing on its
  /// own reading grid, without card chrome or the Feed's profile prefetch.
  final bool homePanel;

  /// The phone Feed's flat post (no card, full-width media, counts beside the
  /// action icons). Other surfaces keep the card.
  final bool flatFeed;

  /// Desktop uses the board crop, type scale and spacing for the flat post.
  final bool desktopFeed;

  /// Desktop post detail places the title in a left rail beside the
  /// reading column. Feed cards keep their ordinary single-column layout.
  final bool desktopPostDetail;
  final bool externalPostRail;
  final bool desktopPostOpening;
  final bool flatPostDetail;

  /// Optional control at the author row's leading edge, used by phone detail
  /// to keep Back beside the author as shown on the Post board.
  final Widget? leadingAuthorAction;

  /// How far the flat post's action row starts left of its column: each icon
  /// stands this far into its 48 px target. The caller gives the flat post this
  /// much more room on the left, so the column itself stays on the gutter.
  /// A post in the list on its author's own page: a thin line above, the name
  /// and the time on one line, no portrait, the counts in a line of their own
  /// and the five actions spread over the column. A quoted post keeps its
  /// author's portrait.
  final bool profileRow;

  /// A [profileRow] in a list of several people: its head opens the author, as
  /// in every feed. On the author's own page it opens the post.
  final bool headOpensAuthor;

  static const double flatActionReach = 20;

  /// A flat post is no wider than this; what stands under it on its own page
  /// keeps the same column.
  static const double flatColumnWidth = 560 + flatActionReach;

  /// The same reach on the post's own page, where no count target takes part
  /// of the space before the next icon.
  static const double detailActionReach = 21;

  // The detail card, replies and pinned composer share this reading column.
  static const double detailTitleWidth = 320;
  static const double detailGutter = 25;
  static const double detailContentStart = detailTitleWidth + detailGutter;
  static const double detailMaxWidth = detailContentStart + 785;

  final Widget? inlineComments;

  /// The name the caller's screen gives the feed a post is pinned to, by the
  /// backend's surface id (`discover`, `following`, `art`); null for an id it
  /// has no section for. The two Feeds use the same section labels. Other
  /// desktop surfaces may use their own labels.
  final String? Function(String surfaceId)? pinnedSurfaceName;

  @override
  Widget build(BuildContext context) {
    if (flatFeed ||
        desktopFeed ||
        desktopPostDetail ||
        desktopPostOpening ||
        profileRow) {
      return _FlatPostCard(card: this);
    }
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmallScreen = constraints.maxWidth < 375;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final roles = KubusColorRoles.of(context);
        final radius = BorderRadius.circular(KubusRadius.surface);
        final openAuthorProfile = onOpenProfileIdentity == null
            ? (onOpenAuthorProfile ??
                () => openProfileIdentity(context, post.authorIdentityData))
            : () => onOpenProfileIdentity!(post.authorIdentityData);
        Widget caption({bool hasMedia = false}) {
          final text = CommunityPostCaption(
            text: post.content,
            initiallyExpanded: expandCaption,
            hasMedia: hasMedia,
            flat: homePanel,
            style: homePanel
                ? KubusFamilyType.of(context).body
                : KubusTextStyles.detailBody.copyWith(
                    fontSize: isSmallScreen ? 13 : 15,
                    height: 1.5,
                    color: scheme.onSurface,
                  ),
          );
          return _OpenPostSurface(
            onTap: () => onOpenPostDetail(post),
            flat: homePanel,
            child: homePanel
                ? ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Align(alignment: Alignment.centerLeft, child: text),
                  )
                : text,
          );
        }

        Widget postStats() => _PostStatsLine(
              homePanel: homePanel,
              post: post,
              onShowLikes: onShowLikes,
              onShowReposts: onShowReposts,
            );
        Widget postActions() => Row(
              children: [
                Expanded(
                  child: _InteractionButton(
                    square: homePanel,
                    glyph: homePanel ? KubusGlyph.heart(post.isLiked) : null,
                    icon: post.isLiked ? Icons.favorite : Icons.favorite_border,
                    semanticLabel: _actionLabel([
                      l10n?.communityPostActionLike,
                      l10n?.communityPostLikesCount(post.likeCount),
                      post.isLiked
                          ? l10n?.communityPostStateLiked
                          : l10n?.communityPostStateNotLiked,
                    ]),
                    toggled: post.isLiked,
                    focusReturnKey: 'like:${post.id}',
                    onTap: onToggleLike,
                    isActive: post.isLiked,
                    color:
                        post.isLiked ? roles.likeAction : roles.foregroundMuted,
                    accentColor: accentColor,
                  ),
                ),
                Expanded(
                  child: _InteractionButton(
                    square: homePanel,
                    glyph: homePanel ? KubusGlyph.comment : null,
                    icon: Icons.comment_outlined,
                    semanticLabel: _actionLabel([
                      l10n?.communityPostActionComment,
                      l10n?.commonCommentsCount(shownReplyCount),
                    ]),
                    onTap: onOpenComments,
                    isActive: commentsExpanded,
                    accentColor: accentColor,
                  ),
                ),
                Expanded(
                  child: _InteractionButton(
                    square: homePanel,
                    glyph: homePanel ? KubusGlyph.repost : null,
                    icon: Icons.repeat,
                    semanticLabel: l10n?.communityRepostButtonLabel ?? '',
                    onTap: onRepost,
                    accentColor: accentColor,
                  ),
                ),
                Expanded(
                  child: _InteractionButton(
                    square: homePanel,
                    glyph: homePanel ? KubusGlyph.share : null,
                    icon: Icons.share_outlined,
                    semanticLabel: l10n?.commonShare ?? '',
                    onTap: onShare,
                    accentColor: accentColor,
                  ),
                ),
                Expanded(
                  child: _InteractionButton(
                    square: homePanel,
                    glyph: homePanel
                        ? KubusGlyph.bookmark(post.isBookmarked)
                        : null,
                    icon: post.isBookmarked
                        ? Icons.bookmark
                        : Icons.bookmark_border,
                    semanticLabel: _actionLabel([
                      l10n?.commonSave,
                      post.isBookmarked
                          ? l10n?.communityPostStateSaved
                          : l10n?.communityPostStateNotSaved,
                    ]),
                    tooltipLabel: post.isBookmarked
                        ? l10n?.commonSavedToast
                        : l10n?.commonSave,
                    toggled: post.isBookmarked,
                    onTap: onToggleBookmark,
                    isActive: post.isBookmarked,
                    color: post.isBookmarked
                        ? roles.active
                        : roles.foregroundMuted,
                    accentColor: accentColor,
                  ),
                ),
              ],
            );

        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Container(
              margin: homePanel
                  ? null
                  : const EdgeInsets.only(
                      bottom: KubusChromeMetrics.cardPadding,
                    ),
              child: Container(
                // Flat reading surface: posts are content, not glass overlays.
                padding: homePanel
                    ? null
                    : mediaBeforeCaption
                        ? const EdgeInsets.symmetric(
                            vertical: KubusChromeMetrics.cardPadding,
                          )
                        : const EdgeInsets.all(KubusChromeMetrics.cardPadding),
                decoration: homePanel
                    ? null
                    : BoxDecoration(
                        color: roles.surface,
                        borderRadius: radius,
                        border: Border.all(
                            color: roles.rule, width: KubusSizes.hairline),
                      ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (homePanel)
                      _FlatPostAuthor(
                          post: post, onTap: openAuthorProfile, desktop: true)
                    else
                      Row(
                        children: [
                          Expanded(
                            child: ProfileIdentitySummary(
                              identity: post.authorIdentityData,
                              layout: ProfileIdentityLayout.row,
                              avatarRadius: 20,
                              allowFabricatedFallback: true,
                              fetchMissingAvatar: false,
                              onTap: openAuthorProfile,
                              titleStyle: KubusTextStyles.sectionTitle.copyWith(
                                fontSize: isSmallScreen
                                    ? KubusChromeMetrics.navLabel
                                    : KubusHeaderMetrics.sectionTitle,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                              subtitleStyle:
                                  KubusTextStyles.sectionSubtitle.copyWith(
                                fontSize: isSmallScreen
                                    ? KubusChromeMetrics.navMetaLabel
                                    : KubusHeaderMetrics.screenSubtitle,
                                color: scheme.onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                          Text(
                            _timeAgo(context, post.timestamp, l10n),
                            style: KubusTextStyles.navMetaLabel.copyWith(
                              fontSize: isSmallScreen
                                  ? KubusChromeMetrics.navBadgeLabel
                                  : KubusChromeMetrics.navMetaLabel,
                              color: scheme.onSurface.withValues(alpha: 0.5),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (onMoreOptions != null) ...[
                            const SizedBox(width: 6),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: onMoreOptions,
                              icon: KubusStockIcon(
                                Icons.more_vert,
                                size: 18,
                                color: scheme.onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ],
                      ),
                    if (homePanel &&
                        (post.feedPin.isPinned || post.promotion.isPromoted))
                      _FlatPostNotes(post: post, surfaceName: pinnedSurfaceName)
                    else if (post.feedPin.isPinned ||
                        post.promotion.isPromoted) ...[
                      const SizedBox(
                          height: KubusSpacing.sm + KubusSpacing.xxs),
                      Wrap(
                        spacing: KubusSpacing.sm,
                        runSpacing: KubusSpacing.sm,
                        children: [
                          if (post.feedPin.isPinned)
                            _buildMetaBadge(
                              context,
                              icon: Icons.push_pin_outlined,
                              label: _pinnedNoteLabel(
                                context,
                                l10n,
                                post.feedPin.surface,
                                surfaceName: pinnedSurfaceName,
                              ),
                              color: scheme.tertiary,
                            ),
                          if (post.promotion.isPromoted)
                            _buildMetaBadge(
                              context,
                              icon: Icons.auto_awesome,
                              label:
                                  l10n?.communityPostPromotedNote ?? 'Promoted',
                              color: accentColor,
                            ),
                        ],
                      ),
                    ],
                    SizedBox(
                        height: homePanel ? KubusSpace.s8 : KubusSpacing.md),
                    if (mediaBeforeCaption &&
                        post.postType != 'repost' &&
                        communityPostMediaUrls(post).isNotEmpty) ...[
                      CommunityPostMediaCarousel(
                        key: ValueKey<String>('media-${post.id}'),
                        mediaUrls: communityPostMediaUrls(post),
                        stageAspectRatio: 4 / 5,
                        onOpenMedia: mediaOpeningFor(context, post),
                        initialIndex: initialMediaIndex,
                      ),
                    ],
                    if (post.postType == 'repost' &&
                        post.content.isNotEmpty) ...[
                      if (!homePanel)
                        const SizedBox(
                            height: KubusSpacing.xs + KubusSpacing.xxs),
                      caption(),
                      if (!homePanel) ...[
                        const SizedBox(height: KubusSpacing.sm),
                        Divider(color: scheme.outline.withValues(alpha: 0.5)),
                      ],
                      const SizedBox(height: KubusSpacing.sm),
                    ],
                    if (communityPostCategoryLabel(l10n, post.category)
                        case final categoryLabel?) ...[
                      if (homePanel)
                        _FlatPostCategory(
                            category: post.category, label: categoryLabel)
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KubusSpacing.sm + KubusSpacing.xxs,
                            vertical: KubusSpacing.xs,
                          ),
                          margin:
                              const EdgeInsets.only(bottom: KubusSpacing.sm),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(KubusRadius.sm),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              KubusStockIcon(
                                _getCategoryIcon(post.category),
                                size: 14,
                                color: accentColor,
                              ),
                              const SizedBox(
                                  width: KubusSpacing.xs + KubusSpacing.xxs),
                              Text(
                                categoryLabel,
                                style: KubusTextStyles.navMetaLabel.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: accentColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    if (post.postType == 'repost' &&
                        post.originalPost != null) ...[
                      _RepostInnerCard(
                        post: post.originalPost!,
                        flat: homePanel,
                        accentColor: accentColor,
                        onOpenPostDetail: onOpenPostDetail,
                        onOpenPostMedia: quotedMediaOpeningFor(
                          context,
                          post.originalPost!,
                        ),
                        onOpenProfileIdentity: onOpenProfileIdentity,
                      ),
                    ] else ...[
                      caption(
                          hasMedia: communityPostMediaUrls(post).isNotEmpty),
                    ],
                    if (post.postType != 'repost' &&
                        !mediaBeforeCaption &&
                        communityPostMediaUrls(post).isNotEmpty) ...[
                      SizedBox(
                          height: homePanel ? KubusSpace.s13 : KubusSpacing.md),
                      CommunityPostMediaCarousel(
                        squareCorners: homePanel,
                        key: ValueKey<String>('media-${post.id}'),
                        mediaUrls: communityPostMediaUrls(post),
                        stageAspectRatio:
                            groupFeed && constraints.maxWidth > 600
                                ? 4 / 5
                                : kCommunityMediaStageAspect,
                        onOpenMedia: mediaOpeningFor(context, post),
                        initialIndex: initialMediaIndex,
                      ),
                    ],
                    if (post.postType != 'repost') ...[
                      _PostMetadataSection(
                        post: post,
                        flat: homePanel,
                        accentColor: accentColor,
                        onTagTap: onTagTap ??
                            (tag) =>
                                CommunityPostNavigation.openTag(context, tag),
                        onMentionTap: onMentionTap ??
                            (mention) => CommunityPostNavigation.openMention(
                                context, mention),
                        onOpenLocation: onOpenLocation ??
                            (location) => CommunityPostNavigation.openLocation(
                                context, location),
                        onOpenGroup: onOpenGroup ??
                            (group) => CommunityPostNavigation.openGroup(
                                context, group),
                        onOpenSubject: onOpenSubject ??
                            (preview) => CommunityPostNavigation.openSubject(
                                context, preview),
                      ),
                    ],
                    const SizedBox(height: KubusSpacing.sm),
                    postStats(),
                    postActions(),
                    if (inlineComments != null) ...[
                      const SizedBox(height: KubusSpacing.sm),
                      inlineComments!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMetaBadge(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.zero,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusStockIcon(icon, size: 13, color: color),
          const SizedBox(width: KubusSpacing.xs + KubusSpacing.xxs),
          Text(
            label,
            style: KubusTextStyles.compactBadge.copyWith(
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _OpenPostSurface extends StatelessWidget {
  const _OpenPostSurface({
    required this.child,
    required this.onTap,
    this.flat = false,
  });

  final Widget child;
  final VoidCallback onTap;

  /// The phone Feed's: a button a keyboard reaches, with the square ink.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    if (flat) {
      // The tint keeps a margin around the words; the words do not move.
      return KubusTintBleed(
        extent: KubusSpace.s8,
        child: KubusFlatTap.around(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// The desktop Community section a post is pinned to, by the backend's
/// surface id, in the desktop tabs' own words ("Discover", "Following",
/// "Art"); null for an id without a desktop section.
String? desktopCommunityPinnedSurfaceName(
  AppLocalizations l10n,
  String surfaceId,
) =>
    switch (surfaceId) {
      'discover' => l10n.desktopCommunityTabDiscover,
      'following' => l10n.desktopCommunityTabFollowing,
      'art' => l10n.desktopCommunityTabArt,
      _ => null,
    };

/// The pinned note of a post. The backend names the feed a post is pinned to
/// by an id (`discover`, `following`, `art`); a reader sees that feed's own
/// section name on the screen they are on ("Pinned: For you" on the phone,
/// "Pinned: Discover" on desktop), never the raw id. A screen can pass its own
/// words through [surfaceName]; without them, a card inside the desktop shell
/// (profile, post detail, any desktop surface) uses the desktop section names
/// and a phone card the phone's. An id the screen has no section for reads as
/// plain "Pinned".
String _pinnedNoteLabel(
  BuildContext context,
  AppLocalizations? l10n,
  String? surface, {
  String? Function(String surfaceId)? surfaceName,
}) {
  final id = (surface ?? '').trim().toLowerCase();
  final onDesktop =
      context.getInheritedWidgetOfExactType<DesktopShellScope>() != null;
  final names = surfaceName ??
      (onDesktop && l10n != null
          ? (String surfaceId) =>
              desktopCommunityPinnedSurfaceName(l10n, surfaceId)
          : null);
  final name = names != null
      ? (id.isEmpty ? null : names(id))
      : switch (id) {
          'discover' => l10n?.communityForYouTab ?? 'For you',
          'following' => l10n?.communityFollowingTab ?? 'Following',
          'art' => l10n?.communityArtTab ?? 'Art',
          _ => null,
        };
  if (name == null) return l10n?.communityPostPinnedNote ?? 'Pinned';
  return l10n?.communityPostPinnedOnSurface(name) ?? 'Pinned: $name';
}

String _timeAgo(
    BuildContext context, DateTime timestamp, AppLocalizations? l10n) {
  // Prefer localizations when available (tests or minimal wrappers may omit).
  final localizations = l10n ?? AppLocalizations.of(context);
  final now = DateTime.now();
  final difference = now.difference(timestamp);

  if (localizations != null) {
    if (difference.inDays > 7) {
      return localizations.commonTimeAgoWeeks((difference.inDays / 7).floor());
    }
    if (difference.inDays > 0) {
      return localizations.commonTimeAgoDays(difference.inDays);
    }
    if (difference.inHours > 0) {
      return localizations.commonTimeAgoHours(difference.inHours);
    }
    if (difference.inMinutes > 0) {
      return localizations.commonTimeAgoMinutes(difference.inMinutes);
    }
    return localizations.commonTimeAgoJustNow;
  }

  // Fallback: English relative time.
  if (difference.inDays > 7) return '${(difference.inDays / 7).floor()}w ago';
  if (difference.inDays > 0) return '${difference.inDays}d ago';
  if (difference.inHours > 0) return '${difference.inHours}h ago';
  if (difference.inMinutes > 0) return '${difference.inMinutes}m ago';
  return 'Just now';
}

IconData _getCategoryIcon(String category) {
  switch (category.toLowerCase()) {
    case 'ar_drop':
    case 'art_drop':
      return Icons.place_outlined;
    case 'art_review':
      return Icons.rate_review_outlined;
    case 'event':
      return Icons.event_outlined;
    case 'poll':
      return Icons.poll_outlined;
    case 'question':
      return Icons.help_outline;
    case 'announcement':
      return Icons.campaign_outlined;
    case 'review':
      return Icons.rate_review_outlined;
    default:
      return Icons.article_outlined;
  }
}

/// What names a post's place: the place's own name, or its coordinates when it
/// has none (a machine value, contract 4.2). Null when there is neither, so no
/// caller draws a pin with nothing beside it.
({String text, bool isCoordinates})? communityPostPlace(
  CommunityLocation? location,
) {
  final name = (location?.name ?? '').trim();
  if (name.isNotEmpty) return (text: name, isCoordinates: false);
  final lat = location?.lat;
  final lng = location?.lng;
  if (lat == null || lng == null) return null;
  return (
    text: '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
    isCoordinates: true,
  );
}

/// A place or a linked work with what stands after it (a distance, an artist):
/// "Cukrarna \u00b7 1.2 km". Only coordinates are a machine value (contract
/// 4.2); the words after them stay content type.
TextSpan communityPostLineSpan(
  String text, {
  required TextStyle style,
  bool isCoordinates = false,
  String? suffix,
}) =>
    TextSpan(
      style: style,
      children: [
        TextSpan(
          text: text,
          style: isCoordinates
              ? KubusTypography.structural(fontWeight: FontWeight.w400)
              : null,
        ),
        if (suffix != null) TextSpan(text: ' \u00b7 $suffix'),
      ],
    );

/// The kind of a post (its backend category id) as a localised noun in
/// sentence case: "Art review" / "Ocena umetnine". A plain post and an id the
/// app does not know have no label (null): the raw id is never shown.
String? communityPostCategoryLabel(AppLocalizations? l10n, String category) {
  if (l10n == null) return null;
  return switch (category.trim().toLowerCase()) {
    'art_drop' => l10n.communityPostCategoryArtDrop,
    'ar_drop' => l10n.communityPostCategoryArDrop,
    'art_review' => l10n.communityComposerCategoryArtReviewLabel,
    // The Art section's review button sets `review`, the composer
    // `art_review`: both are a review of art and read as the same noun.
    'review' => l10n.communityComposerCategoryArtReviewLabel,
    'event' => l10n.commonEvent,
    'question' => l10n.communityComposerCategoryQuestionLabel,
    'announcement' => l10n.communityPostCategoryAnnouncement,
    'suggestion' => l10n.communityPostCategorySuggestion,
    'poll' => l10n.communityPostCategoryPoll,
    _ => null,
  };
}

List<CommunitySubjectRef> _resolveSubjectRefs(CommunityPost post) {
  if (post.subjects.isNotEmpty) {
    return post.subjects
        .where((ref) => ref.normalizedType.isNotEmpty && ref.id.isNotEmpty)
        .toList(growable: false);
  }
  final type = (post.subjectType ?? '').trim();
  final id = (post.subjectId ?? '').trim();
  if (type.isNotEmpty && id.isNotEmpty) {
    return <CommunitySubjectRef>[CommunitySubjectRef(type: type, id: id)];
  }
  if (post.artwork != null) {
    return <CommunitySubjectRef>[
      CommunitySubjectRef(type: 'artwork', id: post.artwork!.id),
    ];
  }
  return const <CommunitySubjectRef>[];
}

String _subjectTypeLabel(
    BuildContext context, String type, AppLocalizations? l10n) {
  final localized = l10n ?? AppLocalizations.of(context);
  if (localized == null) return type;
  switch (type.toLowerCase()) {
    case 'artwork':
      return localized.commonArtwork;
    case 'exhibition':
      return localized.commonExhibition;
    case 'collection':
      return localized.commonCollection;
    case 'institution':
      return localized.commonInstitution;
    case 'event':
      return localized.commonEvent;
    default:
      return localized.commonDetails;
  }
}

IconData _subjectTypeIcon(String type) {
  switch (type.toLowerCase()) {
    case 'artwork':
      return Icons.view_in_ar;
    case 'exhibition':
      return AppColorUtils.exhibitionIcon;
    case 'collection':
      return Icons.collections_bookmark_outlined;
    case 'institution':
      return Icons.apartment_outlined;
    case 'artist':
      return Icons.palette_outlined;
    case 'group':
      return Icons.groups_2_outlined;
    case 'event':
      return Icons.event_outlined;
    case 'marker':
      return Icons.place_outlined;
    default:
      return Icons.info_outline;
  }
}
