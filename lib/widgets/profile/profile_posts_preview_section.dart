import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/community_post_navigation.dart';
import '../common/programme_load_failure.dart';
import '../community/community_post_card.dart';
import '../home/home_parts.dart';
import '../inline_loading.dart';
import 'profile_opening_geometry.dart';

/// A **bounded** preview of a profile's most recent posts.
///
/// Posts cannot be an unbounded feed above the later parts of the page: a
/// visitor who scrolls would never predictably reach the bottom. The profile
/// shows the two or three most recent posts and hands the complete history to
/// a dedicated screen, which is where paging belongs.
///
/// It is given [CommunityPostCard.flatActionReach] more room on the left than
/// the column it stands in, as every list of flat posts is.
class ProfilePostsPreviewSection extends StatelessWidget {
  const ProfilePostsPreviewSection({
    super.key,
    required this.posts,
    required this.isLoading,
    required this.accentColor,
    required this.onOpenPost,
    required this.onViewAll,
    this.error,
    this.onRetry,
    this.totalCount,
    this.desktop = false,
    this.sideBySideDesktop = false,
  });

  final List<CommunityPost> posts;
  final bool isLoading;
  final String? error;
  final Future<void> Function()? onRetry;
  final Color accentColor;
  final void Function(CommunityPost post) onOpenPost;
  final VoidCallback onViewAll;

  /// The profile's real post count where it is known, so "View all posts"
  /// appears even when the first page happens to be shorter than the preview.
  final int? totalCount;

  /// Desktop uses the board's type scale and spacing for a post.
  final bool desktop;
  final bool sideBySideDesktop;

  /// How many posts the preview shows. Two on a phone, three once there is a
  /// column wide enough to read three without the section swallowing the page.
  static int previewCountFor(double width) => width >= 600 ? 3 : 2;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // A like or a save on a row shows at once.
    context.watch<CommunityInteractionsProvider?>();
    context.watch<SavedItemsProvider?>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktopPair = desktop && sideBySideDesktop;
        // The pair sets its cards back itself; the list's host has done so.
        Widget onColumn(Widget child) => Padding(
              padding: EdgeInsets.only(
                left: desktopPair ? 0 : CommunityPostCard.flatActionReach,
              ),
              child: child,
            );
        final limit = desktopPair
            ? 2
            : desktop
                ? 3
                : previewCountFor(
                    constraints.maxWidth - CommunityPostCard.flatActionReach,
                  );
        final preview = posts.take(limit).toList(growable: false);
        final known = totalCount ?? posts.length;
        final hasMore = preview.isNotEmpty && known > preview.length;
        final failed = error != null ||
            (!isLoading && preview.isEmpty && (totalCount ?? 0) > 0);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isLoading)
              onColumn(
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: KubusSpace.s21),
                  child: SizedBox.square(
                    dimension: 24,
                    child: InlineLoading(tileSize: 4),
                  ),
                ),
              )
            else if (failed)
              onColumn(
                ProgrammeLoadFailure(
                  message: l10n.commonDidNotLoad,
                  onRetry: onRetry == null ? null : () => onRetry!(),
                ),
              ),
            if (!isLoading && preview.isNotEmpty)
              if (desktopPair)
                _desktopPair(context, preview)
              else
                for (var i = 0; i < preview.length; i++)
                  CommunityPostCard(
                    post: preview[i],
                    accentColor: accentColor,
                    onOpenPostDetail: onOpenPost,
                    onOpenPostMedia: (post, media) =>
                        CommunityPostNavigation.openPost(
                      context,
                      post,
                      media: media,
                    ),
                    onToggleLike: () =>
                        CommunityPostNavigation.like(context, preview[i]),
                    onOpenComments: () =>
                        CommunityPostNavigation.comment(context, preview[i]),
                    onRepost: () =>
                        CommunityPostNavigation.repost(context, preview[i]),
                    onShare: () =>
                        CommunityPostNavigation.share(context, preview[i]),
                    onToggleBookmark: () =>
                        CommunityPostNavigation.bookmark(context, preview[i]),
                    profileRow: true,
                  ),
            if (hasMore) ...[
              const SizedBox(height: KubusSpace.s8),
              onColumn(
                HomeLink(
                  l10n.userProfileViewAllPostsLabel,
                  onViewAll,
                  start: true,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _desktopPair(BuildContext context, List<CommunityPost> preview) {
    final geometry = ProfileOpeningGeometry.desktop(
      width:
          MediaQuery.sizeOf(context).width > ProfileOpeningGeometry.maxPageWidth
              ? ProfileOpeningGeometry.maxPageWidth
              : MediaQuery.sizeOf(context).width,
    );
    final firstWidth = geometry.coverWidth - geometry.contentLeft;
    final secondWidth = geometry.pageWidth - 40 - geometry.personLeft;
    Widget card(CommunityPost post) => CommunityPostCard(
          post: post,
          accentColor: accentColor,
          onOpenPostDetail: onOpenPost,
          onOpenPostMedia: (target, media) =>
              CommunityPostNavigation.openPost(context, target, media: media),
          onToggleLike: () => CommunityPostNavigation.like(context, post),
          onOpenComments: () => CommunityPostNavigation.comment(context, post),
          onRepost: () => CommunityPostNavigation.repost(context, post),
          onShare: () => CommunityPostNavigation.share(context, post),
          onToggleBookmark: () =>
              CommunityPostNavigation.bookmark(context, post),
          profileRow: true,
        );
    Widget onEdge(Widget child, double width) =>
        ProfilePostsReach(width: width, child: child);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        onEdge(card(preview.first), firstWidth),
        const SizedBox(width: KubusSpace.s21),
        if (preview.length > 1) onEdge(card(preview[1]), secondWidth),
      ],
    );
  }
}

/// Stands a post list [CommunityPostCard.flatActionReach] left of its column,
/// so a post's words are on the column's edge and its right end stays on the
/// column's right edge.
class ProfilePostsReach extends StatelessWidget {
  const ProfilePostsReach({
    super.key,
    required this.width,
    required this.child,
  });

  /// The column's width.
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reached = width + CommunityPostCard.flatActionReach;
    return SizedBox(
      width: width,
      child: OverflowBox(
        alignment: Alignment.topRight,
        minWidth: reached,
        maxWidth: reached,
        fit: OverflowBoxFit.deferToChild,
        child: child,
      ),
    );
  }
}
