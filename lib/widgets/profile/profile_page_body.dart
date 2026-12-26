import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../screens/community/profile_section_order.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_showcase_normalizer.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_square_button.dart';
import '../common/kubus_square_title.dart';
import '../common/programme_cover_fallback.dart';
import '../common/programme_load_failure.dart';
import '../common/programme_relation_row.dart';
import '../home/home_parts.dart';
import '../navigation/kubus_island.dart';
import '../states/kubus_product_states.dart';
import '../community/community_post_card.dart';
import 'profile_section_heading.dart';
import 'profile_posts_preview_section.dart';
import 'family_page_measure.dart';
import 'profile_facts.dart';
import 'profile_identity_hero.dart';

@immutable
class ProfileHeadAction {
  const ProfileHeadAction({
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.key,
  });

  final KubusGlyph glyph;
  final String tooltip;
  final VoidCallback onPressed;
  final Key? key;
}

/// Shared visitor-profile composition for phone, desktop and direct public
/// entry. Hosts keep identity state and callbacks; this widget owns the reading
/// measure, section order, gaps and painting.
class ProfilePageBody extends StatelessWidget {
  const ProfilePageBody({
    super.key,
    required this.facts,
    required this.sectionOrder,
    required this.sectionWidgets,
    required this.scrollController,
    required this.onRefresh,
    required this.refreshColor,
    required this.desktopSurface,
    required this.railOwnsBack,
    required this.viewerIsSubject,
    required this.isFollowing,
    required this.isFollowLoading,
    required this.isFollowPending,
    required this.showFollow,
    required this.showMessage,
    required this.onFollow,
    required this.onMessage,
    required this.toolbarActions,
    this.onBack,
    this.heroTag,
  });

  final ProfileFacts facts;
  final List<ProfileSection> sectionOrder;
  final Map<ProfileSection, List<Widget>> sectionWidgets;
  final ScrollController scrollController;
  final Future<void> Function() onRefresh;
  final Color refreshColor;
  final bool desktopSurface;
  final bool railOwnsBack;
  final bool viewerIsSubject;
  final bool isFollowing;
  final bool isFollowLoading;
  final bool isFollowPending;
  final bool showFollow;
  final bool showMessage;
  final VoidCallback onFollow;
  final VoidCallback onMessage;
  final List<ProfileHeadAction> toolbarActions;
  final VoidCallback? onBack;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final relationshipActions = viewerIsSubject || (!showFollow && !showMessage)
        ? null
        : _ProfileRelationshipButtons(
            isFollowing: isFollowing,
            isFollowLoading: isFollowLoading,
            isFollowPending: isFollowPending,
            onFollow: onFollow,
            onMessage: onMessage,
            followLabel: l10n.userProfileFollowButton,
            followingLabel: l10n.userProfileFollowingButton,
            messageLabel: l10n.userProfileMessageButtonLabel,
            showFollow: showFollow,
            showMessage: showMessage,
            stack: desktopSurface ||
                MediaQuery.textScalerOf(context).scale(1) >= 1.5,
          );
    final cover = facts.showCover
        ? ProfileCoverMedia(
            cover: facts.cover,
            semanticLabel: facts.user.name,
            imageAspectRatio: 1.55,
            unobstructed: true,
          )
        : null;
    final toolbar = _toolbar(context, l10n);

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final grid = KubusGrid.forWidth(width);
        final wide = desktopSurface && width >= 1200;
        final content = _orderedSections(
          context,
          facts: facts,
          order: sectionOrder,
          sectionWidgets: sectionWidgets,
          relationshipActions: relationshipActions,
          toolbar: toolbar,
          cover: cover,
          wide: wide,
          titleWidth: grid.titleWidth - grid.gap,
          readingGap: grid.gap,
          wideContentInset: grid.readingX - grid.titleX,
        );

        final horizontal = wide
            ? EdgeInsets.only(left: grid.titleX, right: grid.gutter)
            : desktopSurface
                ? EdgeInsets.only(left: grid.readingX, right: grid.gutter)
                : EdgeInsets.symmetric(horizontal: grid.gutter);
        // A post's action row reaches past the column's edge, so its icons
        // stand on it; every other block is set back by the same distance.
        const reach = CommunityPostCard.flatActionReach;
        final page = SingleChildScrollView(
          key: PageStorageKey<String>('profile:${facts.user.id}'),
          controller: scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            horizontal.left - (wide ? 0 : reach),
            desktopSurface ? KubusSpace.s34 : KubusSpace.s21,
            horizontal.right,
            math
                .max(
                  KubusSpace.s89,
                  KubusIslandMetrics.contentClearance(context),
                )
                .toDouble(),
          ),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: wide ? 1440 : 900 + reach,
              ),
              child: content,
            ),
          ),
        );
        final risen = ContentRise(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            color: refreshColor,
            child: page,
          ),
        );
        return risen;
      },
    );
    return desktopSurface ? FamilyPageMeasure(child: body) : body;
  }

  Widget? _toolbar(BuildContext context, AppLocalizations l10n) {
    if (!desktopSurface) return null;
    final actions = <ProfileHeadAction>[
      if (!railOwnsBack && onBack != null)
        ProfileHeadAction(
          glyph: KubusGlyph.back,
          tooltip: l10n.commonBack,
          onPressed: onBack!,
          key: const Key('page_back'),
        ),
      ...toolbarActions,
    ];
    if (actions.isEmpty) return null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < actions.length; index++) ...[
          if (index > 0) const SizedBox(width: KubusSpace.s8),
          HomeSquare(
            actions[index].glyph,
            actions[index].tooltip,
            actions[index].onPressed,
            key: actions[index].key,
          ),
        ],
      ],
    );
  }

  Widget _orderedSections(
    BuildContext context, {
    required ProfileFacts facts,
    required List<ProfileSection> order,
    required Map<ProfileSection, List<Widget>> sectionWidgets,
    required Widget? relationshipActions,
    required Widget? toolbar,
    required Widget? cover,
    required bool wide,
    required double titleWidth,
    required double readingGap,
    required double wideContentInset,
  }) {
    final publicArtIndex = order.indexOf(ProfileSection.publicArt);
    final activityIndex = order.indexOf(ProfileSection.activity);
    final pairPublicArtAndPosts = wide &&
        publicArtIndex >= 0 &&
        activityIndex == publicArtIndex + 1 &&
        (sectionWidgets[ProfileSection.publicArt]?.isNotEmpty ?? false) &&
        (sectionWidgets[ProfileSection.activity]?.isNotEmpty ?? false);
    final blocks = <Widget>[];
    ProfileSection? previous;

    for (var index = 0; index < order.length; index++) {
      final section = order[index];
      if (pairPublicArtAndPosts && section == ProfileSection.activity) {
        continue;
      }

      late final List<Widget> items;
      if (section == ProfileSection.identity) {
        items = [
          ProfileFactsIdentity(
            facts: facts,
            relationshipActions: relationshipActions,
            toolbar: toolbar,
            desktopCover: wide ? cover : null,
            wide: wide,
            titleWidth: titleWidth,
            readingGap: readingGap,
            heroTag: heroTag,
          ),
        ];
      } else if (section == ProfileSection.stats) {
        items = wide
            ? const <Widget>[]
            : [
                ProfileFactsStatistics(facts: facts),
                if (cover != null) ...[
                  const SizedBox(height: KubusSpace.s34),
                  cover,
                ],
              ];
      } else if (pairPublicArtAndPosts && section == ProfileSection.publicArt) {
        items = [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: sectionWidgets[ProfileSection.publicArt]!,
                ),
              ),
              const SizedBox(
                width: KubusSpace.s55 - CommunityPostCard.flatActionReach,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: sectionWidgets[ProfileSection.activity]!,
                ),
              ),
            ],
          ),
        ];
      } else {
        items = sectionWidgets[section] ?? const <Widget>[];
      }

      if (items.isEmpty) continue;
      if (previous != null) {
        blocks.add(
          SizedBox(
            height: previous == ProfileSection.identity &&
                    section == ProfileSection.stats
                ? KubusSpace.s21
                : KubusSpace.s55,
          ),
        );
      }
      blocks.addAll(items);
      previous = pairPublicArtAndPosts && section == ProfileSection.publicArt
          ? ProfileSection.activity
          : section;
    }
    if (wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final block in blocks)
            block is ProfileFactsIdentity
                ? block
                : Padding(
                    padding: EdgeInsets.only(
                      left: wideContentInset -
                          (block is ProfilePostsPreviewBlock
                              ? CommunityPostCard.flatActionReach
                              : 0),
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: block,
                      ),
                    ),
                  ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (desktopSurface && toolbar != null) ...[
          Align(alignment: AlignmentDirectional.centerEnd, child: toolbar),
          const SizedBox(height: KubusSpace.s21),
        ],
        for (final block in blocks)
          block is ProfilePostsPreviewBlock
              ? block
              : Padding(
                  padding: const EdgeInsets.only(
                    left: CommunityPostCard.flatActionReach,
                  ),
                  child: block,
                ),
      ],
    );
  }
}

class _ProfileRelationshipButtons extends StatelessWidget {
  const _ProfileRelationshipButtons({
    required this.isFollowing,
    required this.isFollowLoading,
    required this.isFollowPending,
    required this.onFollow,
    required this.onMessage,
    required this.followLabel,
    required this.followingLabel,
    required this.messageLabel,
    required this.showFollow,
    required this.showMessage,
    required this.stack,
  });

  final bool isFollowing;
  final bool isFollowLoading;
  final bool isFollowPending;
  final VoidCallback onFollow;
  final VoidCallback onMessage;
  final String followLabel;
  final String followingLabel;
  final String messageLabel;
  final bool showFollow;
  final bool showMessage;
  final bool stack;

  @override
  Widget build(BuildContext context) {
    if (!showFollow && !showMessage) return const SizedBox.shrink();
    final follow = KubusSquareButton(
      key: const ValueKey<String>('profile-follow-button'),
      label: isFollowing ? followingLabel : followLabel,
      onPressed: isFollowLoading || isFollowPending ? null : onFollow,
      outlined: isFollowing,
      isLoading: isFollowLoading,
      icon: isFollowing ? KubusGlyph.check : KubusGlyph.add,
    );
    final message = KubusSquareButton(
      key: const ValueKey<String>('profile-message-button'),
      label: messageLabel,
      onPressed: isFollowLoading ? null : onMessage,
      outlined: true,
      icon: KubusGlyph.comment,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (!showMessage) return SizedBox(width: width, child: follow);
        if (!showFollow) return SizedBox(width: width, child: message);
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              follow,
              const SizedBox(height: KubusSpace.s13),
              message,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: follow),
            const SizedBox(width: KubusSpace.s13),
            Expanded(child: message),
          ],
        );
      },
    );
  }
}

/// A profile's authored or documented work, rendered through the family wall.
/// A work without a picture shows its drawing.
class ProfileArtworkWallSection extends StatelessWidget {
  const ProfileArtworkWallSection({
    super.key,
    required this.items,
    required this.onOpen,
    this.title,
    this.subtitle,
    this.countLabel,
    this.slantedTitle = true,
    this.isLoading = false,
    this.loadFailed = false,
    this.onRetry,
  });

  final List<Map<String, dynamic>> items;
  final void Function(String artworkId) onOpen;
  final String? title;
  final String? subtitle;

  /// Known number of works. A slanted heading leaves it to the figures above.
  final String? countLabel;
  final bool slantedTitle;
  final bool isLoading;
  final bool loadFailed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final wallItems = <ArtworkWallItem>[];
    for (final item in items) {
      final work = ProfileArtworkShowcaseData.fromMap(
        item,
        fallbackTitle: l10n.commonUntitled,
        fallbackSubtitle: l10n.commonDigital,
      );
      final id = work.id;
      if (id == null || id.trim().isEmpty) continue;
      wallItems.add(
        ArtworkWallItem(
          id: id,
          title: work.title,
          credit: work.maker,
          imageUrl: work.imageUrl,
          onOpen: () => onOpen(id),
        ),
      );
    }

    final heading = title ?? l10n.exhibitionCreatorWorksStep;
    if (!isLoading && !loadFailed && items.isEmpty && countLabel == null) {
      return const SizedBox.shrink();
    }

    final children = <Widget>[
      if (slantedTitle)
        KubusSquareTitle(
          title: heading,
          slant: KubusSlant.falling,
          headingLevel: 2,
        )
      else
        Text.rich(
          TextSpan(
            text: heading,
            children: [
              if (countLabel != null)
                TextSpan(
                  text: '\u00a0\u00a0$countLabel',
                  style: KubusFamilyType.of(context).small,
                ),
            ],
          ),
          style: KubusTypography.content(
            fontSize: 21,
            fontWeight: FontWeight.w600,
          ).copyWith(height: 26 / 21),
        ),
      if (subtitle != null) ...[
        const SizedBox(height: KubusSpace.s8),
        Text(subtitle!, style: KubusFamilyType.of(context).small),
      ],
      if (isLoading) ...[
        const SizedBox(height: KubusSpace.s21),
        const KubusSectionLoading(rows: 2, rowHeight: 55),
      ] else if (loadFailed) ...[
        const SizedBox(height: KubusSpace.s21),
        ProgrammeLoadFailure(
          message: l10n.commonDidNotLoad,
          onRetry: onRetry,
        ),
      ],
      if (wallItems.isNotEmpty) ...[
        const SizedBox(height: KubusSpace.s21),
        ArtworkWall(items: wallItems),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// A public collection row with a square family drawing, title and known count.
/// It has no card surface and never turns a missing count into zero.
class ProfileCollectionRelationRow extends StatelessWidget {
  const ProfileCollectionRelationRow({
    super.key,
    required this.title,
    required this.countLabel,
    this.imageUrl,
    required this.onOpen,
  });

  final String title;
  final String? countLabel;
  final String? imageUrl;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final label = [title, if (countLabel != null) countLabel!].join(', ');
    return KubusPressable(
      label: label,
      onPressed: onOpen,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 77),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: 55,
              child: _ProfileRelationPicture(
                imageUrl: imageUrl,
                fallback: (context) => ColoredBox(
                  color: KubusFamilyColors.of(context).photo,
                  child: Center(
                    child: KubusIcon(
                      KubusGlyph.folder,
                      size: 55,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title, style: type.rowTitle),
                  if (countLabel != null) ...[
                    const SizedBox(height: KubusSpace.s8),
                    Text(countLabel!, style: type.small),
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

/// A profile event uses the same relation row as a venue programme.
class ProfileEventRelationRow extends StatelessWidget {
  const ProfileEventRelationRow({
    super.key,
    required this.title,
    required this.dateLabel,
    required this.location,
    this.recordId,
    this.imageUrl,
    required this.onOpen,
  });

  final String title;
  final String? dateLabel;
  final String? location;
  final String? recordId;
  final String? imageUrl;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final lines = <String>[
      if (dateLabel != null && dateLabel!.trim().isNotEmpty) dateLabel!,
      if (location != null && location!.trim().isNotEmpty) location!,
    ];
    return ProgrammeRelationRow(
      leading: SizedBox.square(
        dimension: ProgrammeRelationRow.leadingWidth,
        child: _ProfileRelationPicture(
          imageUrl: imageUrl,
          fallback: (context) => ProgrammeCoverFallback(
            kind: ProgrammeCoverKind.event,
            recordId: recordId,
          ),
        ),
      ),
      title: title,
      kind: KubusEntityKind.event,
      lines: lines,
      onOpen: onOpen,
      spokenDate: dateLabel,
    );
  }
}

class _ProfileRelationPicture extends StatelessWidget {
  const _ProfileRelationPicture({
    required this.imageUrl,
    required this.fallback,
  });

  final String? imageUrl;
  final WidgetBuilder fallback;

  @override
  Widget build(BuildContext context) {
    if (imageUrl?.trim().isNotEmpty != true) return fallback(context);
    return KubusCachedImage(
      imageUrl: imageUrl,
      width: 55,
      height: 55,
      fit: BoxFit.cover,
      placeholderBuilder: fallback,
      errorBuilder: (context, error, stackTrace) => fallback(context),
    );
  }
}

/// A flat group of profile relationships; empty groups are absent.
class ProfileRelationSection extends StatelessWidget {
  const ProfileRelationSection({
    super.key,
    required this.title,
    required this.rows,
    this.isLoading = false,
    this.loadFailed = false,
    this.onRetry,
    this.onViewAll,
  });

  final String title;
  final List<Widget> rows;
  final bool isLoading;
  final bool loadFailed;
  final VoidCallback? onRetry;

  /// Opens the whole list, at the end of the heading's line.
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    if (!isLoading && !loadFailed && rows.isEmpty) {
      return const SizedBox.shrink();
    }
    final children = <Widget>[
      ProfileSectionHeading(
        title,
        action: AppLocalizations.of(context)!.commonViewAll,
        onAction: rows.isEmpty ? null : onViewAll,
      ),
      // A link's target already adds 9 under the words.
      SizedBox(
        height:
            rows.isEmpty || onViewAll == null ? KubusSpace.s21 : KubusSpace.s13,
      ),
      if (isLoading)
        const KubusSectionLoading(rows: 2, rowHeight: 55)
      else if (loadFailed) ...[
        ProgrammeLoadFailure(
          message: AppLocalizations.of(context)!.commonDidNotLoad,
          onRetry: onRetry,
        ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0) const SizedBox(height: KubusSpace.s21),
            rows[index],
          ],
        ],
      ] else
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) const SizedBox(height: KubusSpace.s21),
          rows[index],
        ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// A bounded, rising profile posts section. A successful empty read contributes
/// no section; an unanswered read gets one failure line and Retry.
///
/// It is given [CommunityPostCard.flatActionReach] more room on the left than
/// the column it stands in, and sets everything but the posts back by it.
class ProfilePostsPreviewBlock extends StatelessWidget {
  const ProfilePostsPreviewBlock({
    super.key,
    required this.posts,
    required this.isLoading,
    required this.error,
    required this.totalCount,
    required this.accentColor,
    required this.onRetry,
    required this.onOpenPost,
    required this.onViewAll,
    this.desktop = false,
    this.emptyText,
  });

  /// Desktop uses the board's type scale and spacing for a post.
  final bool desktop;

  /// One short line for the owner, who is told that nothing is posted yet. A
  /// visitor gets no section instead.
  final String? emptyText;
  final List<CommunityPost> posts;
  final bool isLoading;
  final String? error;
  final int? totalCount;
  final Color accentColor;
  final Future<void> Function() onRetry;
  final void Function(CommunityPost post) onOpenPost;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final empty =
        !isLoading && error == null && posts.isEmpty && (totalCount ?? 0) <= 0;
    if (empty && emptyText == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: CommunityPostCard.flatActionReach,
          ),
          child: KubusSquareTitle(
            title: l10n.userProfilePostsTitle,
            slant: KubusSlant.falling,
            headingLevel: 2,
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        if (empty)
          Padding(
            padding: const EdgeInsets.only(
              left: CommunityPostCard.flatActionReach,
            ),
            child: Text(emptyText!, style: KubusFamilyType.of(context).small),
          )
        else
          ProfilePostsPreviewSection(
            desktop: desktop,
            posts: posts,
            isLoading: isLoading,
            error: error,
            onRetry: onRetry,
            totalCount: totalCount,
            accentColor: accentColor,
            onOpenPost: onOpenPost,
            onViewAll: onViewAll,
          ),
      ],
    );
  }
}

/// The owner's post count for the preview: the server's figure where it is
/// larger than what was read. No post read is no post, whatever a count says.
int ownerPostsTotal(int read, int? known) =>
    read == 0 || known == null || known < read ? read : known;

/// The content of the shared More sheet; the screen keeps authorization and
/// the actions and supplies only callbacks.
class ProfileMoreActionsSheet extends StatelessWidget {
  const ProfileMoreActionsSheet({
    super.key,
    required this.onBlock,
    required this.onReport,
    this.onShare,
    this.onCopyLink,
  });

  final VoidCallback onBlock;
  final VoidCallback onReport;
  final VoidCallback? onShare;
  final VoidCallback? onCopyLink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onShare != null)
          HomeLink(l10n.userProfileShareTooltip, onShare!, start: true),
        if (onCopyLink != null)
          HomeLink(l10n.userProfileMoreOptionsCopyLink, onCopyLink!,
              start: true),
        HomeLink(l10n.userProfileMoreOptionsReportUser, onReport,
            start: true, destructive: true),
        HomeLink(l10n.userProfileMoreOptionsBlockUser, onBlock,
            start: true, destructive: true),
      ],
    );
  }
}
