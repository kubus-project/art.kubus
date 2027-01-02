part of 'community_post_card.dart';

/// A post of the phone Feed, drawn as the approved Feed board: no card, no
/// border, no rounded corners. The person and their context sit above the art,
/// the media runs the full width of the column, the action row is flat with
/// its counts beside the icons, and the caption and the linked work follow.
///
/// Every function of [CommunityPostCard] is kept: profile, overflow menu,
/// like, comments, repost, share, save, who liked and who reposted (the
/// counts), tags, mentions, location, group and linked subjects, the
/// quoted post of a repost, and the inline comments.
///
/// The card is given [CommunityPostCard.flatActionReach] more room on the left
/// than its column: the action row starts there, so its first icon stands on
/// the column's edge, and every other part is inset by it.
class _FlatPostCard extends StatelessWidget {
  const _FlatPostCard({required this.card});

  final CommunityPostCard card;

  static const double _postGap = 55;

  /// The widest a post grows. Above this (a tablet-width phone Feed) the post
  /// stays a column in the middle (on desktop, at the start) instead of stretching its media.
  static const double maxWidth = CommunityPostCard.flatColumnWidth;

  /// Up to this column width the stage is the board's 4:5 portrait; a wider
  /// column uses a square stage so the art never grows taller than it is wide.
  static const double _portraitStageMaxWidth = 480;

  @override
  Widget build(BuildContext context) {
    final post = card.post;
    final roles = KubusColorRoles.of(context);
    final desktop =
        card.desktopFeed || card.desktopPostDetail || card.desktopPostOpening;
    final isRepost = post.postType == 'repost';
    // An event post (a linked event that carries its start) is drawn as the
    // board's event: a big date numeral, the title, time and venue, the cover
    // and an "Open event" link.
    final previews =
        isRepost ? null : _resolvePostSubjectPreviews(context, post);
    final event =
        previews?.where((preview) => preview.isDatedEvent).firstOrNull;
    var mediaUrls = communityPostMediaUrls(post);
    if (event != null &&
        mediaUrls.isEmpty &&
        (event.imageUrl ?? '').trim().isNotEmpty) {
      mediaUrls = [event.imageUrl!.trim()];
    }
    final hasMedia = !isRepost && mediaUrls.isNotEmpty;
    final hasCaption = post.content.trim().isNotEmpty;
    final categoryLabel =
        communityPostCategoryLabel(AppLocalizations.of(context), post.category);
    // A post with media leads with the art; a post of words leads with them.
    final captionStyle = KubusTypography.content(
      fontSize: card.desktopPostOpening || card.desktopPostDetail
          ? 21
          : !desktop && (hasMedia || isRepost)
              ? 15
              : 17,
      fontWeight: FontWeight.w400,
      height: desktop ? 24 / 17 : 1.45,
      color: roles.foreground,
    );

    if (card.profileRow) {
      return _ProfilePostRow(
        card: card,
        event: event,
        previews: previews,
        categoryLabel: categoryLabel,
        mediaUrls: hasMedia ? mediaUrls : const <String>[],
        captionStyle: KubusTypography.content(
          fontSize: 17,
          fontWeight: FontWeight.w400,
          height: 24 / 17,
          color: roles.foreground,
        ),
      );
    }

    final actionRow = _FlatActionRow(card: card);
    // Detail keeps the row's save edge on the reading column and lets its
    // first 21 px of reach extend past the left edge.
    final actions = card.flatPostDetail
        ? LayoutBuilder(
            builder: (context, constraints) {
              final width =
                  constraints.maxWidth + CommunityPostCard.detailActionReach;
              return OverflowBox(
                alignment: AlignmentDirectional.centerEnd,
                minWidth: width,
                maxWidth: width,
                // As tall as the row: the post stands in a scroll view.
                fit: OverflowBoxFit.deferToChild,
                child: SizedBox(width: width, child: actionRow),
              );
            },
          )
        : actionRow;
    final caption = hasCaption
        ? Padding(
            padding: EdgeInsets.only(
              top: desktop
                  ? 0
                  : hasMedia
                      ? KubusSpacing.xs
                      : KubusSpacing.sm,
            ),
            child: card.flatPostDetail
                ? Container(
                    padding: desktop ? const EdgeInsets.only(top: 8) : null,
                    constraints:
                        desktop ? const BoxConstraints(minHeight: 48) : null,
                    alignment: desktop ? AlignmentDirectional.topStart : null,
                    child: CommunityPostCaption(
                      text: post.content,
                      hasMedia: hasMedia,
                      initiallyExpanded: card.expandCaption,
                      style: captionStyle,
                      flat: true,
                    ),
                  )
                : _OpenPostSurface(
                    flat: true,
                    onTap: () => card.onOpenPostDetail(post),
                    child: Container(
                      padding: desktop ? const EdgeInsets.only(top: 8) : null,
                      constraints: BoxConstraints(minHeight: desktop ? 48 : 44),
                      alignment: desktop
                          ? AlignmentDirectional.topStart
                          : AlignmentDirectional.centerStart,
                      child: CommunityPostCaption(
                        text: post.content,
                        hasMedia: hasMedia,
                        initiallyExpanded: card.expandCaption,
                        style: captionStyle,
                        flat: true,
                      ),
                    ),
                  ),
          )
        : const SizedBox.shrink();

    final parts = <Widget>[
      _FlatPostHeader(card: card),
      if (post.feedPin.isPinned || post.promotion.isPromoted)
        _FlatPostNotes(
          post: post,
          surfaceName: card.pinnedSurfaceName,
        ),
      if (event != null)
        _FlatEventBlock(event: event, desktop: desktop)
      else if (categoryLabel != null)
        _FlatPostCategory(
          category: post.category,
          label: categoryLabel,
        ),
      if (hasMedia && !card.desktopPostOpening) ...[
        SizedBox(
          height: card.desktopPostDetail
              ? 0
              : desktop
                  ? KubusSpace.s13
                  : event != null
                      ? KubusSpacing.lg
                      : KubusSpacing.sm,
        ),
        LayoutBuilder(
          builder: (context, constraints) => CommunityPostMediaCarousel(
            key: ValueKey<String>('media-${post.id}'),
            mediaUrls: mediaUrls,
            initialIndex: card.initialMediaIndex,
            stageAspectRatio: card.groupFeed
                ? (desktop ? 4 / 5 : kCommunityMediaStageAspect)
                : card.desktopPostDetail
                    ? constraints.maxWidth / 380
                    : desktop
                        ? 554 / 380
                        : event != null
                            ? 16 / 9
                            : constraints.maxWidth <= _portraitStageMaxWidth
                                ? 4 / 5
                                : 1,
            squareCorners: true,
            onOpenMedia: card.mediaOpeningFor(context, post),
          ),
        ),
        if (desktop) ...[actions, caption],
        if (event != null)
          _FlatOpenEventLink(
            onTap: card.onOpenSubject == null
                ? null
                : () => card.onOpenSubject!(event),
          ),
        if (!desktop) ...[actions, caption],
      ] else if (hasMedia) ...[
        // Beside the picture: who, what they wrote, then what can be done.
        caption,
        actions,
        if (event != null)
          _FlatOpenEventLink(
            onTap: card.onOpenSubject == null
                ? null
                : () => card.onOpenSubject!(event),
          ),
      ] else if (event != null) ...[
        const SizedBox(height: KubusSpacing.sm),
        _FlatOpenEventLink(
          onTap: card.onOpenSubject == null
              ? null
              : () => card.onOpenSubject!(event),
        ),
        if (!desktop) actions,
        caption,
      ] else if (isRepost) ...[
        caption,
        if (post.originalPost != null)
          _RepostInnerCard(
            post: post.originalPost!,
            accentColor: card.accentColor,
            onOpenPostDetail: card.onOpenPostDetail,
            onOpenPostMedia:
                card.quotedMediaOpeningFor(context, post.originalPost!),
            onOpenProfileIdentity: card.onOpenProfileIdentity,
            flat: true,
          ),
        actions,
      ] else ...[
        caption,
      ],
      if (!isRepost)
        _PostMetadataSection(
          post: post,
          accentColor: card.accentColor,
          flat: true,
          excludeSubjectKey: event?.ref.key,
          resolvedPreviews: previews,
          onTagTap: card.onTagTap ??
              (tag) => CommunityPostNavigation.openTag(context, tag),
          onMentionTap: card.onMentionTap ??
              (mention) =>
                  CommunityPostNavigation.openMention(context, mention),
          onOpenLocation: card.onOpenLocation ??
              (location) =>
                  CommunityPostNavigation.openLocation(context, location),
          onOpenGroup: card.onOpenGroup ??
              (group) => CommunityPostNavigation.openGroup(context, group),
          onOpenSubject: card.onOpenSubject ??
              (preview) =>
                  CommunityPostNavigation.openSubject(context, preview),
        ),
      if (!isRepost && !hasMedia && (desktop || event == null)) actions,
      if (card.inlineComments != null) ...[
        const SizedBox(height: KubusSpacing.sm),
        card.inlineComments!,
      ],
    ];
    final detailRail = card.desktopPostDetail &&
        !card.desktopPostOpening &&
        !card.externalPostRail;
    final body = detailRail
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: CommunityPostCard.detailTitleWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KubusSquareTitle(
                      title: AppLocalizations.of(context)!.commonPost,
                      slant: KubusSlant.rising,
                      square: 13,
                      contentGap: 0,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: CommunityPostCard.detailGutter),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 70),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      parts.first,
                      Padding(
                        padding: const EdgeInsets.only(top: KubusSpace.s89),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final part in parts.skip(1)) part,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final part in parts)
                card.flatPostDetail || identical(part, actions)
                    ? part
                    : Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: CommunityPostCard.flatActionReach,
                        ),
                        child: part,
                      ),
            ],
          );
    return Align(
      // On desktop a post stands under its heading, on the column's edge.
      alignment:
          card.desktopFeed || card.desktopPostOpening || card.externalPostRail
              ? AlignmentDirectional.topStart
              : Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: detailRail ||
                  card.desktopPostOpening ||
                  card.externalPostRail ||
                  (card.groupFeed && desktop)
              ? double.infinity
              : maxWidth,
        ),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: card.flatPostDetail ? 0 : _postGap,
          ),
          child: body,
        ),
      ),
    );
  }
}

/// The profile list's form of the post ([CommunityPostCard.profileRow]).
class _ProfilePostRow extends StatelessWidget {
  const _ProfilePostRow({
    required this.card,
    required this.event,
    required this.previews,
    required this.categoryLabel,
    required this.mediaUrls,
    required this.captionStyle,
  });

  final CommunityPostCard card;
  final CommunitySubjectPreview? event;
  final List<CommunitySubjectPreview>? previews;
  final String? categoryLabel;
  final List<String> mediaUrls;
  final TextStyle captionStyle;

  @override
  Widget build(BuildContext context) {
    final post = card.post;
    final colors = KubusFamilyColors.of(context);
    final isRepost = post.postType == 'repost';
    final event = this.event;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: CommunityPostCard.flatActionReach,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.offset, width: 2)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(
            top: KubusSpace.s13,
            bottom: KubusSpace.s8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FlatPostHeader(card: card),
              if (post.feedPin.isPinned || post.promotion.isPromoted)
                _FlatPostNotes(
                  post: post,
                  surfaceName: card.pinnedSurfaceName,
                ),
              if (event != null)
                _FlatEventBlock(event: event, desktop: false)
              else if (categoryLabel != null)
                _FlatPostCategory(
                  category: post.category,
                  label: categoryLabel!,
                ),
              if (post.content.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s8),
                  child: _OpenPostSurface(
                    flat: true,
                    onTap: () => card.onOpenPostDetail(post),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: AlignmentDirectional.centerStart,
                      child: CommunityPostCaption(
                        text: post.content,
                        hasMedia: mediaUrls.isNotEmpty,
                        initiallyExpanded: card.expandCaption,
                        style: captionStyle,
                        flat: true,
                      ),
                    ),
                  ),
                ),
              if (mediaUrls.isNotEmpty) ...[
                const SizedBox(height: KubusSpace.s13),
                CommunityPostMediaCarousel(
                  key: ValueKey<String>('media-${post.id}'),
                  mediaUrls: mediaUrls,
                  stageAspectRatio: 554 / 380,
                  squareCorners: true,
                  initialIndex: card.initialMediaIndex,
                  onOpenMedia: card.mediaOpeningFor(context, post),
                ),
              ],
              if (event != null)
                _FlatOpenEventLink(
                  onTap: () => (card.onOpenSubject ??
                      (preview) => CommunityPostNavigation.openSubject(
                          context, preview))(event),
                ),
              if (isRepost && post.originalPost != null)
                _RepostInnerCard(
                  post: post.originalPost!,
                  accentColor: card.accentColor,
                  onOpenPostDetail: card.onOpenPostDetail,
                  onOpenPostMedia:
                      card.quotedMediaOpeningFor(context, post.originalPost!),
                  onOpenProfileIdentity: card.onOpenProfileIdentity,
                  flat: true,
                ),
              if (!isRepost)
                _PostMetadataSection(
                  post: post,
                  accentColor: card.accentColor,
                  flat: true,
                  excludeSubjectKey: event?.ref.key,
                  resolvedPreviews: previews,
                  onTagTap: card.onTagTap ??
                      (tag) => CommunityPostNavigation.openTag(context, tag),
                  onMentionTap: card.onMentionTap ??
                      (mention) =>
                          CommunityPostNavigation.openMention(context, mention),
                  onOpenLocation: card.onOpenLocation ??
                      (location) => CommunityPostNavigation.openLocation(
                          context, location),
                  onOpenGroup: card.onOpenGroup ??
                      (group) =>
                          CommunityPostNavigation.openGroup(context, group),
                  onOpenSubject: card.onOpenSubject ??
                      (preview) =>
                          CommunityPostNavigation.openSubject(context, preview),
                ),
              if (post.likeCount > 0 ||
                  post.commentCount > 0 ||
                  post.shareCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s8),
                  child: _PostStatsLine(
                    homePanel: true,
                    post: post,
                    onShowLikes: card.onShowLikes,
                    onShowReposts: card.onShowReposts,
                  ),
                ),
              _ProfileActionRow(card: card),
              if (card.inlineComments != null) card.inlineComments!,
            ],
          ),
        ),
      ),
    );
  }
}

/// Like, comment, repost, share and save, evenly over the column: the first
/// drawing on its left edge and the last on its right one.
class _ProfileActionRow extends StatelessWidget {
  const _ProfileActionRow({required this.card});

  final CommunityPostCard card;

  @override
  Widget build(BuildContext context) {
    final post = card.post;
    final l10n = AppLocalizations.of(context);
    final colors = KubusFamilyColors.of(context);
    final roles = KubusColorRoles.of(context);

    // A 20 px drawing in a 48 px target: 0, 7 ... 28 keeps them evenly apart.
    Widget action(
      int place,
      KubusGlyph glyph,
      IconData icon,
      String label,
      VoidCallback? onTap, {
      bool? toggled,
      Color? color,
      String? tooltip,
      String? focusReturnKey,
    }) =>
        _InteractionButton(
          square: true,
          glyph: glyph,
          icon: icon,
          iconStart: place * 7,
          semanticLabel: label,
          tooltipLabel: tooltip,
          accentColor: card.accentColor,
          onTap: onTap,
          toggled: toggled,
          isActive: toggled ?? false,
          color: color ?? colors.secondary,
          focusReturnKey: focusReturnKey,
        );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        action(
          0,
          KubusGlyph.heart(post.isLiked),
          Icons.favorite_border,
          _actionLabel([
            l10n?.communityPostActionLike,
            l10n?.communityPostLikesCount(post.likeCount),
            post.isLiked
                ? l10n?.communityPostStateLiked
                : l10n?.communityPostStateNotLiked,
          ]),
          card.onToggleLike,
          toggled: post.isLiked,
          color: post.isLiked ? roles.likeAction : null,
          focusReturnKey: 'like:${post.id}',
        ),
        action(
          1,
          KubusGlyph.comment,
          Icons.comment_outlined,
          _actionLabel([
            l10n?.communityPostActionComment,
            l10n?.commonCommentsCount(card.shownReplyCount),
          ]),
          card.onOpenComments,
        ),
        action(
          2,
          KubusGlyph.repost,
          Icons.repeat,
          l10n?.communityRepostButtonLabel ?? '',
          card.onRepost,
        ),
        action(
          3,
          KubusGlyph.share,
          Icons.share_outlined,
          l10n?.commonShare ?? '',
          card.onShare,
        ),
        action(
          4,
          KubusGlyph.bookmark(post.isBookmarked),
          Icons.bookmark_border,
          _actionLabel([
            l10n?.commonSave,
            post.isBookmarked
                ? l10n?.communityPostStateSaved
                : l10n?.communityPostStateNotSaved,
          ]),
          card.onToggleBookmark,
          toggled: post.isBookmarked,
          tooltip:
              post.isBookmarked ? l10n?.commonSavedToast : l10n?.commonSave,
          color: post.isBookmarked ? roles.active : null,
        ),
      ],
    );
  }
}

class _FlatPostHeader extends StatelessWidget {
  const _FlatPostHeader({required this.card});

  final CommunityPostCard card;

  @override
  Widget build(BuildContext context) {
    final post = card.post;
    final identity = post.authorIdentityData;
    final roles = KubusColorRoles.of(context);
    final familyGlyphs = card.flatFeed ||
        card.desktopFeed ||
        card.desktopPostDetail ||
        card.desktopPostOpening ||
        card.flatPostDetail;
    final openProfile = card.onOpenProfileIdentity == null
        ? (card.onOpenAuthorProfile ??
            () => openProfileIdentity(context, identity))
        : () => card.onOpenProfileIdentity!(identity);
    // The same warm-up the old author row did: a visible author's profile is
    // fetched in the background, and a tap asks for the fuller package first.
    final prefetchId = (identity.userId ?? '').trim();
    if (prefetchId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ProfilePackagePrefetcher.prefetchVisible(
          prefetchId,
          username: identity.username,
        );
      });
    }
    void openAuthorProfile() {
      if (prefetchId.isNotEmpty) {
        ProfilePackagePrefetcher.prefetchHighIntent(
          prefetchId,
          username: identity.username,
        );
      }
      openProfile();
    }

    return Row(
      key: ValueKey<String>('community-post-author-${post.id}'),
      children: [
        if (card.leadingAuthorAction != null) card.leadingAuthorAction!,
        Expanded(
          child: _FlatPostAuthor(
              post: post,
              // On their own profile the head of a post opens the post.
              onTap: card.profileRow && !card.headOpensAuthor
                  ? () => card.onOpenPostDetail(post)
                  : openAuthorProfile,
              desktop: card.desktopFeed ||
                  card.desktopPostDetail ||
                  card.desktopPostOpening,
              large: card.desktopPostOpening),
        ),
        if (card.onMoreOptions != null && !card.desktopPostOpening)
          IconButton(
            onPressed: card.onMoreOptions,
            tooltip: MaterialLocalizations.of(context).showMenuTooltip,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            // The icon ends on the column's edge, as the board's does.
            padding: EdgeInsets.zero,
            alignment: AlignmentDirectional.centerEnd,
            // Controls are square (contract 12).
            style: const ButtonStyle(
              shape: WidgetStatePropertyAll(RoundedRectangleBorder()),
            ),
            icon: familyGlyphs
                ? KubusIcon(KubusGlyph.more, color: roles.foreground)
                : KubusStockIcon(Icons.more_horiz,
                    color: roles.foreground, size: 24),
          ),
      ],
    );
  }
}

/// Who wrote a post and where and when, as one 48 px button that opens their
/// profile: the head of a Feed post and of a quoted one. The context stands
/// under the name, with the time on its own line when space is tight.
class _FlatPostAuthor extends StatelessWidget {
  const _FlatPostAuthor(
      {required this.post,
      required this.onTap,
      this.desktop = false,
      this.large = false});

  final bool desktop;
  final bool large;

  final CommunityPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final identity = post.authorIdentityData;
    final l10n = AppLocalizations.of(context);
    final roles = KubusColorRoles.of(context);
    // The board's context line: where the post was made ("at Cukrarna"),
    // then when. A post without a named place keeps the handle there, which
    // tells two people with the same display name apart. The place line under
    // the caption stays: it is the control that opens the map.
    final place = (post.location?.name ?? '').trim();
    final handle = (identity.handle ?? '').trim();
    final when = _timeAgo(context, post.timestamp, l10n);
    final prefix = place.isEmpty
        ? handle
        : l10n?.communityPostContextPlace(place) ?? 'at $place';
    final contextLine = prefix.isEmpty ? when : '$prefix \u00b7 $when';
    final contextSemantics = place.isEmpty
        ? contextLine
        : [l10n?.communityPostContextPlaceLabel(place) ?? 'Place: $place', when]
            .join(', ');
    final contextStyle = KubusTypography.content(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 1.25,
      color: roles.foregroundMuted,
    );
    final contextText = LayoutBuilder(
      builder: (context, constraints) {
        final split = prefix.isNotEmpty &&
            TextPainter.computeWidth(
                  text: TextSpan(
                    text: contextLine,
                    style:
                        DefaultTextStyle.of(context).style.merge(contextStyle),
                  ),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  locale: Localizations.localeOf(context),
                ) >
                constraints.maxWidth;
        // Large text is drawn a little smaller, down to its plain size, before
        // a handle is cut in two.
        final whole = kubusWholeWordsStyle(
            context,
            contextLine,
            DefaultTextStyle.of(context).style.merge(contextStyle),
            constraints.maxWidth - 2);
        final plain = contextStyle.fontSize! *
            contextStyle.fontSize! /
            MediaQuery.textScalerOf(context).scale(contextStyle.fontSize!);
        return Text(
          split ? '$prefix\n$when' : contextLine,
          key: const ValueKey<String>('flat_post_context'),
          semanticsLabel: contextSemantics,
          style: whole.copyWith(
              fontSize: math.max(
                  whole.fontSize!, math.min(plain, contextStyle.fontSize!))),
        );
      },
    );
    final avatar = KubusIdentityAvatar.fromIdentity(
      identity,
      radius: large ? 27.5 : 17,
      allowFabricatedFallback: true,
      fetchMissingAvatar: false,
      // Avatars are squares (contract 12).
      cornerRadiusFactor: 0,
      speakInitials: false,
    );
    final label = Text(
      identity.label,
      maxLines: desktop ? null : (kubusLargeText(context) ? 2 : 1),
      overflow: desktop ? TextOverflow.visible : TextOverflow.ellipsis,
      style: KubusTypography.content(
        fontSize: desktop ? 17 : 15,
        fontWeight: FontWeight.w800,
        height: 1.25,
        color: roles.foreground,
      ),
    );

    return KubusFlatTap(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: large ? 55 : 48),
        child: Row(
          children: [
            avatar,
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [label, contextText],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pinned / promoted notes: plain words with an icon, no tinted pill.
class _FlatPostNotes extends StatelessWidget {
  const _FlatPostNotes({required this.post, this.surfaceName});

  final CommunityPost post;
  final String? Function(String surfaceId)? surfaceName;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final l10n = AppLocalizations.of(context);
    final style = KubusTypography.content(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: roles.foregroundMuted,
    );
    Widget note(IconData icon, String label) => Semantics(
          container: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              KubusStockIcon(icon, size: 16, color: roles.foregroundMuted),
              const SizedBox(width: KubusSpacing.xs),
              Flexible(child: Text(label, style: style)),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpacing.xs),
      child: Wrap(
        spacing: KubusSpacing.md,
        runSpacing: KubusSpacing.xs,
        children: [
          if (post.feedPin.isPinned)
            note(
              Icons.push_pin_outlined,
              _pinnedNoteLabel(
                context,
                l10n,
                post.feedPin.surface,
                surfaceName: surfaceName,
              ),
            ),
          if (post.promotion.isPromoted)
            note(
              Icons.auto_awesome,
              l10n?.communityPostPromotedNote ?? 'Promoted',
            ),
        ],
      ),
    );
  }
}

/// The post's kind (AR drop, review, event...) as a plain line, in the
/// reader's language ([communityPostCategoryLabel]).
class _FlatPostCategory extends StatelessWidget {
  const _FlatPostCategory({required this.category, required this.label});

  final String category;
  final String label;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpacing.xs),
      child: Semantics(
        container: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KubusStockIcon(_getCategoryIcon(category),
                size: 16, color: roles.active),
            const SizedBox(width: KubusSpacing.xs),
            Flexible(
              child: Text(
                label,
                style: KubusTypography.content(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: roles.active,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The flat action row: like, comment, repost and share on the left with
/// their counts beside the icons, save on the right. An icon stands 21 px into
/// its 48 px target and 8 px before its count, so the row starts 21 px left of
/// the post's column and its first icon on it, on every line it wraps to.
class _FlatActionRow extends StatelessWidget {
  const _FlatActionRow({required this.card});

  final CommunityPostCard card;

  @override
  Widget build(BuildContext context) {
    final post = card.post;
    final l10n = AppLocalizations.of(context);
    final roles = KubusColorRoles.of(context);
    final accent = card.accentColor;
    final detail = card.desktopPostDetail ||
        card.desktopPostOpening ||
        card.flatPostDetail;
    final familyGlyphs = card.flatFeed || card.desktopFeed || detail;

    // Take the wider count targets out of the whitespace before the next
    // glyph. The reply icon and number both open the same thread.
    final reach = detail ? 0.0 : CommunityPostCard.flatActionReach;
    const extra = kMinInteractiveDimension - 44;
    final likeSpace =
        card.desktopFeed && post.likeCount > 0 && card.onShowLikes != null
            ? extra
            : 0.0;
    final repostSpace =
        card.desktopFeed && post.shareCount > 0 && card.onShowReposts != null
            ? extra
            : 0.0;
    final replyCount = card.desktopFeed && card.shownReplyCount > 0;
    final afterReply = replyCount ? 0.0 : likeSpace;

    Widget counted({
      required Widget button,
      required int count,
      String? countLabel,
      VoidCallback? onCount,
    }) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button,
          if (count > 0)
            _FlatCount(
                count: count,
                label: countLabel,
                onTap: onCount,
                desktop: card.desktopFeed),
        ],
      );
    }

    return Row(
      // Save stays on the first line when a narrow screen wraps share.
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              counted(
                button: _InteractionButton(
                  square: true,
                  glyph: familyGlyphs ? KubusGlyph.heart(post.isLiked) : null,
                  iconStart:
                      detail ? CommunityPostCard.detailActionReach : reach,
                  countAfter: detail && post.likeCount > 0,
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
                  onTap: card.onToggleLike,
                  isActive: post.isLiked,
                  color: post.isLiked
                      ? (card.desktopFeed ? roles.active : roles.likeAction)
                      : roles.foreground,
                  accentColor: accent,
                ),
                count: post.likeCount,
                countLabel: l10n?.communityPostLikesCount(post.likeCount),
                onCount: card.onShowLikes,
              ),
              counted(
                button: _InteractionButton(
                  square: true,
                  glyph: familyGlyphs ? KubusGlyph.comment : null,
                  iconStart: detail
                      ? CommunityPostCard.detailActionReach
                      : reach - likeSpace,
                  trailing: replyCount
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 44),
                          child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              widthFactor: 1,
                              child: _FlatCount(
                                count: card.shownReplyCount,
                                desktop: true,
                              )))
                      : null,
                  countAfter: detail && card.shownReplyCount > 0,
                  icon: Icons.comment_outlined,
                  semanticLabel: _actionLabel([
                    l10n?.communityPostActionComment,
                    l10n?.commonCommentsCount(card.shownReplyCount),
                  ]),
                  onTap: card.onOpenComments,
                  isActive: card.commentsExpanded,
                  color: roles.foreground,
                  accentColor: accent,
                ),
                count: card.desktopFeed ? 0 : card.shownReplyCount,
              ),
              counted(
                button: _InteractionButton(
                  square: true,
                  glyph: familyGlyphs ? KubusGlyph.repost : null,
                  iconStart: detail
                      ? CommunityPostCard.detailActionReach
                      : reach - afterReply,
                  countAfter: detail && post.shareCount > 0,
                  icon: Icons.repeat,
                  semanticLabel: _actionLabel([
                    l10n?.communityRepostButtonLabel,
                    if (post.shareCount > 0)
                      l10n?.communityPostRepostsCount(post.shareCount),
                  ]),
                  onTap: card.onRepost,
                  color: roles.foreground,
                  accentColor: accent,
                ),
                count: post.shareCount,
                countLabel: l10n?.communityPostRepostsCount(post.shareCount),
                onCount: card.onShowReposts,
              ),
              // Share has no count. Its icon stands where the others' do, so
              // it lines up under the first one when a narrow row wraps it.
              _InteractionButton(
                square: true,
                glyph: familyGlyphs ? KubusGlyph.share : null,
                iconStart: detail
                    ? CommunityPostCard.detailActionReach
                    : reach - repostSpace - afterReply,
                icon: Icons.share_outlined,
                semanticLabel: l10n?.commonShare ?? '',
                onTap: card.onShare,
                color: roles.foreground,
                accentColor: accent,
              ),
            ],
          ),
        ),
        // The icon ends on the column's edge, level with the media.
        if (!card.desktopPostOpening)
          _InteractionButton(
            square: true,
            glyph: familyGlyphs ? KubusGlyph.bookmark(post.isBookmarked) : null,
            iconStart: 28,
            icon: post.isBookmarked ? Icons.bookmark : Icons.bookmark_border,
            semanticLabel: _actionLabel([
              l10n?.commonSave,
              post.isBookmarked
                  ? l10n?.communityPostStateSaved
                  : l10n?.communityPostStateNotSaved,
            ]),
            tooltipLabel:
                post.isBookmarked ? l10n?.commonSavedToast : l10n?.commonSave,
            toggled: post.isBookmarked,
            onTap: card.onToggleBookmark,
            isActive: post.isBookmarked,
            color: post.isBookmarked ? roles.active : roles.foreground,
            accentColor: accent,
          ),
      ],
    );
  }
}

/// A count beside an action icon. When the count opens a list (who liked, who
/// reposted) it has its own 48 px square target on desktop and a 44 by 48 px
/// target on the phone, separate from the toggle beside it;
/// otherwise it is plain text the action's own label already speaks.
class _FlatCount extends StatelessWidget {
  const _FlatCount({
    required this.count,
    required this.desktop,
    this.label,
    this.onTap,
  });

  final bool desktop;

  final int count;
  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final text = Text(
      '$count',
      style: KubusTypography.content(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: roles.foreground,
      ),
    );
    // A plain count needs no space of its own: the next icon stands
    // 21 px into its button, more than twice the 8 px to this count's icon.
    // That keeps the row on one line at 390 px beside the two 44 px targets.
    if (onTap == null) return ExcludeSemantics(child: text);
    return KubusFlatTap(
      onTap: onTap!,
      semanticLabel: label ?? '$count',
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 48, minWidth: desktop ? 48 : 44),
        // The digits stay beside their icon, at the start of the target.
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: KubusSpace.s8),
            child: text,
          ),
        ),
      ),
    );
  }
}

/// Tags, mentions, place, group and linked work as plain lines: the linked
/// artwork reads as the board's blue line with its icon, never a bordered tile.
class _FlatPostMetadata extends StatelessWidget {
  const _FlatPostMetadata({
    required this.post,
    required this.subjectPreviews,
    this.onTagTap,
    this.onMentionTap,
    this.onOpenLocation,
    this.onOpenGroup,
    this.onOpenSubject,
  });

  final CommunityPost post;
  final List<CommunitySubjectPreview> subjectPreviews;
  final ValueChanged<String>? onTagTap;
  final ValueChanged<String>? onMentionTap;
  final ValueChanged<CommunityLocation>? onOpenLocation;
  final ValueChanged<CommunityGroupReference>? onOpenGroup;
  final ValueChanged<CommunitySubjectPreview>? onOpenSubject;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    TextStyle line(Color color, {FontWeight weight = FontWeight.w600}) =>
        KubusTypography.content(
          fontSize: 15,
          fontWeight: weight,
          height: 1.3,
          color: color,
        );

    Widget linkLine({
      required IconData icon,
      required String text,
      required Color color,
      VoidCallback? onTap,
      // Shown after a " \u00b7 ", and spoken after a comma.
      String? suffix,
      String? semanticLabel,
      bool isMachineValue = false,
    }) {
      final spoken = [
        semanticLabel ?? text,
        if (suffix != null) suffix,
      ].join(', ');
      final row = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            KubusStockIcon(icon, size: 20, color: color),
            const SizedBox(width: KubusSpacing.sm),
            Flexible(
              child: Text.rich(
                communityPostLineSpan(
                  text,
                  isCoordinates: isMachineValue,
                  suffix: suffix,
                  style: line(color),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
      if (onTap == null) {
        return Semantics(
          container: true,
          label: spoken,
          child: ExcludeSemantics(child: row),
        );
      }
      return KubusFlatTap(onTap: onTap, semanticLabel: spoken, child: row);
    }

    final location = post.location;
    final place = communityPostPlace(location);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (post.tags.isNotEmpty || post.mentions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: KubusSpacing.xs),
            // The full line, so the last tag keeps its press room.
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: KubusSpacing.sm,
                runSpacing: KubusSpacing.xs,
                children: [
                  for (final tag in post.tags)
                    CommunityPostTokenChip(
                      flat: true,
                      label: '#$tag',
                      onTap: onTagTap == null ? null : () => onTagTap!(tag),
                    ),
                  for (final mention in post.mentions)
                    CommunityPostTokenChip(
                      flat: true,
                      label: '@$mention',
                      onTap: onMentionTap == null
                          ? null
                          : () => onMentionTap!(mention),
                    ),
                ],
              ),
            ),
          ),
        for (final preview in subjectPreviews)
          linkLine(
            icon: _subjectTypeIcon(preview.ref.normalizedType),
            text: preview.title,
            // What kind of thing it opens is spoken with its name.
            semanticLabel:
                '${_subjectTypeLabel(context, preview.ref.normalizedType, AppLocalizations.of(context))}: ${preview.title}',
            suffix: (preview.subtitle ?? '').trim().isEmpty
                ? null
                : preview.subtitle!.trim(),
            color: roles.active,
            onTap: onOpenSubject == null ? null : () => onOpenSubject!(preview),
          ),
        if (location != null && place != null)
          linkLine(
            icon: Icons.location_on_outlined,
            text: place.text,
            isMachineValue: place.isCoordinates,
            suffix: formatOptionalDistanceKm(
              AppLocalizations.of(context)!,
              post.distanceKm,
            ),
            color: roles.foregroundMuted,
            onTap: onOpenLocation == null ||
                    location.lat == null ||
                    location.lng == null
                ? null
                : () => onOpenLocation!(location),
          ),
        if (post.group != null)
          linkLine(
            icon: Icons.groups_2_outlined,
            text: post.group!.name,
            color: roles.foregroundMuted,
            onTap: onOpenGroup == null ? null : () => onOpenGroup!(post.group!),
          ),
      ],
    );
  }
}

/// The board's event block: the day as a big numeral, then the weekday and
/// month, the title, and the time with the venue.
class _FlatEventBlock extends StatelessWidget {
  const _FlatEventBlock({required this.event, required this.desktop});
  final bool desktop;

  final CommunitySubjectPreview event;

  static const double _numeralColumn = 116;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final l10n = AppLocalizations.of(context);
    final localeName = l10n?.localeName ??
        Localizations.maybeLocaleOf(context)?.toLanguageTag() ??
        'en';
    // Already the wall-clock value to show (a calendar date is not shifted).
    final start = event.startsAt!;
    String weekdayMonth;
    try {
      weekdayMonth = DateFormat('EEEE, MMMM', localeName).format(start);
    } catch (_) {
      weekdayMonth = DateFormat('EEEE, MMMM').format(start);
    }
    final hasTime = event.startsAtHasTime;
    final timeAndVenue = [
      if (hasTime) KubusDateFormat.wallClock(context, start),
      if ((event.venue ?? '').trim().isNotEmpty) event.venue!.trim(),
    ].join(' \u00b7 ');
    TextStyle muted() => KubusTypography.content(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.4,
          color: roles.foregroundMuted,
        );
    final spoken = [
      KubusDateFormat.eeeeDMMMM(localeName).format(start),
      event.title,
      if (timeAndVenue.isNotEmpty) timeAndVenue,
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpacing.lg),
      child: Semantics(
        container: true,
        label: spoken,
        excludeSemantics: true,
        child: Row(
          key: const ValueKey<String>('flat_event_block'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: desktop ? 110 : _numeralColumn,
              // A display numeral: it keeps its size with the reader's text
              // scale so the 116 px column of the board holds it.
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  '${start.day}',
                  maxLines: 1,
                  softWrap: false,
                  style: KubusTypography.content(
                    fontSize: 89,
                    fontWeight: FontWeight.w800,
                    height: 76 / 89,
                    color: roles.foreground,
                  ).copyWith(letterSpacing: -1.8),
                ),
              ),
            ),
            SizedBox(width: desktop ? 21 : 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(weekdayMonth, style: muted()),
                  const SizedBox(height: KubusSpacing.xs),
                  KubusFamilyBrandText(
                    event.title,
                    style: KubusTypography.content(
                      fontSize: desktop ? 24 : 21,
                      fontWeight: FontWeight.w800,
                      height: desktop ? 29 / 24 : 25 / 21,
                      color: roles.foreground,
                    ),
                  ),
                  if (timeAndVenue.isNotEmpty) ...[
                    const SizedBox(height: KubusSpacing.xs),
                    Text(timeAndVenue, style: muted()),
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

/// The "Open event" link of an event post: a calendar icon and the label
/// in the active blue, 48 px tall.
class _FlatOpenEventLink extends StatelessWidget {
  const _FlatOpenEventLink({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final label =
        AppLocalizations.of(context)?.communityOpenEventAction ?? 'Open event';
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusStockIcon(Icons.event_outlined, size: 24, color: roles.active),
          const SizedBox(width: KubusSpacing.sm),
          Flexible(
            child: Text(
              label,
              style: KubusTypography.content(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                height: 1.25,
                color: roles.active,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return Semantics(container: true, child: row);
    return Align(
      alignment: Alignment.centerLeft,
      child: KubusFlatTap(
        inkKey: const ValueKey<String>('flat_open_event'),
        onTap: onTap!,
        semanticLabel: label,
        child: row,
      ),
    );
  }
}
