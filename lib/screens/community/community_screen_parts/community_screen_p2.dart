part of '../community_screen.dart';

// Extracted from community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.

/// Controls are square (contract 12): an icon button's hover, focus and press
/// ink is a square, not Material's circle.
const WidgetStatePropertyAll<OutlinedBorder> _squareButtonShape =
    WidgetStatePropertyAll<OutlinedBorder>(RoundedRectangleBorder());

/// The style of every icon button beside the Feed's flat controls.
const ButtonStyle _squareIconButtonStyle =
    ButtonStyle(shape: _squareButtonShape);

/// An icon button that closes a line: its icon ends on the column's edge and
/// the 48 px target reaches inwards (contract 4.3).
const AlignmentGeometry _iconOnRightEdge = AlignmentDirectional.centerEnd;

extension _CommunityScreenStatePart2 on _CommunityScreenState {
  Widget _buildGroupDirectoryHeader() {
    final roles = KubusColorRoles.of(context);
    final l10n = AppLocalizations.of(context)!;

    // Plain lines on the ground: no tile, fill, border or radius.
    return Padding(
      key: const ValueKey<String>('group_directory_header'),
      // No space above: the list's own top puts the first line of every section
      // 34 px under the head (contract 7.6).
      padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusIcon(
            KubusGlyph.community,
            color: roles.foreground,
            size: KubusHeaderMetrics.actionIcon,
          ),
          const SizedBox(width: KubusSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    l10n.communityGroupsDirectoryTitle,
                    style: KubusTextStyles.flatSectionHead.copyWith(
                      color: roles.foreground,
                    ),
                  ),
                ),
                const SizedBox(height: KubusSpacing.xs),
                // No text below 15 px (contract 4.2), in the muted role.
                Semantics(
                  container: true,
                  child: Text(
                    l10n.communityGroupsDirectoryDescription,
                    style: KubusTypography.content(
                      fontSize: 15,
                      height: 1.45,
                      color: roles.foregroundMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupSearchField() {
    final l10n = AppLocalizations.of(context)!;
    final query = _groupSearchController.text;

    return KubusFlatFieldNode(
      controller: _groupSearchController,
      name: l10n.communityGroupsSearchHint,
      child: TextField(
        key: const ValueKey<String>('community-group-search-field'),
        controller: _groupSearchController,
        onChanged: _onGroupSearchChanged,
        style: kubusFlatFieldTextStyle(context),
        cursorColor: KubusColorRoles.of(context).focus,
        // The family's flat field, the same as the Feed's search: square, one
        // ink edge, no fill.
        decoration: kubusFlatFieldDecoration(
          context,
          hintText: l10n.communityGroupsSearchHint,
          prefixIcon: const Center(
            widthFactor: 1,
            heightFactor: 1,
            child: KubusIcon(KubusGlyph.search, size: 20),
          ),
          suffixIcon: query.isNotEmpty
              ? IconButton(
                  tooltip: l10n.communityClearSearchTooltip,
                  style: _squareIconButtonStyle,
                  onPressed: () {
                    _groupSearchController.clear();
                    _onGroupSearchChanged('');
                  },
                  icon: const KubusIcon(KubusGlyph.close),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildGroupErrorBanner(String message) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Container(
      key: const ValueKey<String>('group_error_banner'),
      padding: const EdgeInsets.all(KubusSpacing.md),
      margin: const EdgeInsets.only(bottom: KubusSpacing.sm + 4),
      // A square block: no radius.
      color: scheme.errorContainer,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  // Contract 4.2: no text below 15 px.
                  style: KubusTypography.content(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: scheme.onErrorContainer,
                  ),
                ),
                // Under the message, so neither squeezes the other at a large
                // text size, and in the block's own ink: the active colour
                // cannot be read on the error fill (contract 4.3).
                KubusFlatLink(
                  onPressed: () =>
                      context.read<CommunityHubProvider>().retryGroups(),
                  label: l10n.commonRetry,
                  color: scheme.onErrorContainer,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupCard(CommunityGroupSummary group) {
    return CommunityGroupCard(
      group: group,
      accentColor:
          Provider.of<ThemeProvider>(context, listen: false).accentColor,
      variant: CommunityGroupCardVariant.mobile,
      onOpenGroupFeed: () => _openGroupFeed(group),
      onToggleMembership:
          group.isOwner ? null : () => _handleGroupMembershipToggle(group),
      isMembershipActionInFlight: _groupActionsInFlight.contains(group.id),
      timeAgoBuilder: _getTimeAgo,
    );
  }

  Widget _buildArtTab() {
    final query = _communitySearchQuery.toLowerCase();
    return CommunityArtDiscoveryFeed(
      // The Feed's own gutter, so Art lines up with the head and the other
      // sections.
      padding: EdgeInsets.fromLTRB(
        _feedHorizontalInset,
        KubusSpacing.lg,
        _feedHorizontalInset,
        KubusIslandMetrics.contentClearance(context),
      ),
      flat: true,
      postBuilder: (context, post) => _buildArtPostCard(post),
      onRefresh: () => _ensureArtFeedLoaded(force: true),
      onUseMyLocation: () =>
          _ensureArtFeedLoaded(force: true, promptForLocation: true),
      matches:
          query.isEmpty ? null : (item) => _artDiscoveryMatches(item, query),
    );
  }

  /// The tab's search field applies to every kind of discovery entry.
  bool _artDiscoveryMatches(ArtDiscoveryItem item, String query) {
    switch (item.kind) {
      case ArtDiscoveryKind.post:
        return _filterPostsForQuery([item.post!]).isNotEmpty;
      case ArtDiscoveryKind.artwork:
        final art = item.artwork!;
        return art.title.toLowerCase().contains(query) ||
            art.artist.toLowerCase().contains(query) ||
            art.tags.any((tag) => tag.toLowerCase().contains(query));
      case ArtDiscoveryKind.exhibition:
        final show = item.exhibition!;
        return show.title.toLowerCase().contains(query) ||
            (show.locationName ?? '').toLowerCase().contains(query);
    }
  }

  List<CommunityPost> _filterPostsForQuery(List<CommunityPost> posts) {
    final rawQuery = _communitySearchQuery.toLowerCase();
    if (rawQuery.isEmpty) return posts;
    final normalizedTagQuery = _normalizedCommunityFeedQuery;
    final terms = rawQuery
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
    final tagTerms = normalizedTagQuery
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList(growable: false);

    bool matchesTerms(String value, List<String> queryTerms) {
      final candidate = value.toLowerCase();
      return queryTerms.every((term) => candidate.contains(term));
    }

    return posts.where((post) {
      final contentMatch = matchesTerms(post.content, terms);
      final authorMatch = matchesTerms(post.authorName, terms) ||
          matchesTerms(post.authorUsername ?? '', terms);
      final tagMatch = tagTerms.isNotEmpty &&
          post.tags.any((tag) => matchesTerms(tag, tagTerms));
      final mentionMatch =
          post.mentions.any((mention) => matchesTerms(mention, terms));
      final groupMatch = matchesTerms(post.group?.name ?? '', terms);
      return contentMatch ||
          authorMatch ||
          tagMatch ||
          mentionMatch ||
          groupMatch;
    }).toList(growable: false);
  }

  /// A post in the Art section, drawn like the Feed's own posts: plain lines
  /// on the ground, full-width square media, no tile, border, radius or fill.
  /// The same functions as before: author, share, media and View post open the
  /// post, the group line opens the group, tags filter.
  Widget _buildArtPostCard(CommunityPost post) {
    final roles = KubusColorRoles.of(context);
    final l10n = AppLocalizations.of(context)!;
    final media = communityPostMediaUrls(post);
    // The post's kind in the reader's language; none for a plain post or an
    // unknown id. Joined like the flat post's lines.
    final categoryLabel = communityPostCategoryLabel(l10n, post.category);
    final place = communityPostPlace(post.location);
    final distance = formatOptionalDistanceKm(
      l10n,
      post.distanceKm,
      away: true,
    );
    final hasWords = post.content.trim().isNotEmpty;
    // The flat post's styles: no text below 15 px (contract 4.2).
    final muted = KubusTypography.content(
      fontSize: 15,
      height: 1.45,
      color: roles.foregroundMuted,
    );

    return Padding(
      key: ValueKey<String>('art_post_${post.id}'),
      padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A plain row: a ListTile keeps a margin beside its trailing control,
          // which cuts the author's name first at a large text size.
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  // The two lines are sorted against each other alone: Share
                  // stands between them in height, and by position all three
                  // are one row with the time first.
                  child: Semantics(
                    container: true,
                    explicitChildNodes: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ProfileIdentitySummary(
                          identity: post.authorIdentityData,
                          avatarRadius: 22,
                          allowFabricatedFallback: true,
                          fetchMissingAvatar: false,
                          // Avatars are squares (contract 12).
                          cornerRadiusFactor: 0,
                          minTapHeight: 48,
                          onTap: () => openProfileIdentity(
                              context, post.authorIdentityData),
                          titleStyle: KubusTypography.content(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: roles.foreground,
                          ),
                          subtitleStyle: muted,
                        ),
                        Semantics(
                          container: true,
                          child: Text(
                            [
                              _getTimeAgo(post.timestamp),
                              if (categoryLabel != null) categoryLabel,
                            ].join(' \u00b7 '),
                            key: const ValueKey<String>('art_post_subtitle'),
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.commonShare,
                  style: _squareIconButtonStyle,
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  padding: EdgeInsets.zero,
                  alignment: _iconOnRightEdge,
                  onPressed: () {
                    ShareService().showShareSheet(
                      context,
                      target: share_types.ShareTarget.post(
                        postId: post.id,
                        title: post.content,
                      ),
                      sourceScreen: 'community_art_feed',
                    );
                  },
                  icon: const KubusIcon(KubusGlyph.share, size: 24),
                ),
              ],
            ),
          ),
          if (media.isNotEmpty)
            CommunityPostMediaCarousel(
              mediaUrls: media,
              squareCorners: true,
              onOpenMedia: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => PostDetailScreen(post: post)),
              ),
            ),
          if (hasWords)
            Padding(
              padding: const EdgeInsets.only(top: KubusSpacing.md),
              child: Semantics(
                container: true,
                child: Text(
                  post.content,
                  // 15 under media, 17 for a post of words, as the flat post.
                  style: KubusTypography.content(
                    fontSize: media.isNotEmpty ? 15 : 17,
                    height: 1.45,
                    color: roles.foreground,
                  ),
                ),
              ),
            ),
          if (place != null || distance != null)
            Padding(
              key: const ValueKey<String>('art_post_place'),
              padding: const EdgeInsets.only(top: KubusSpacing.sm),
              child: Semantics(
                container: true,
                child: Row(
                  children: [
                    Icon(Icons.place, size: 18, color: roles.foregroundMuted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        communityPostLineSpan(
                          place?.text ?? distance!,
                          isCoordinates: place?.isCoordinates ?? false,
                          suffix: place == null ? null : distance,
                          style: muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (post.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: KubusSpacing.xs),
              child: Wrap(
                spacing: KubusSpacing.sm,
                runSpacing: KubusSpacing.xs,
                children: [
                  for (final tag in post.tags)
                    CommunityPostTokenChip(
                      flat: true,
                      label: '#$tag',
                      onTap: () => _filterByTag(tag),
                    ),
                ],
              ),
            ),
          // The post's text links (View post, and Group for a post in a
          // group) in a Wrap: together they are wider than a phone column at
          // large text sizes.
          Wrap(
            runSpacing: KubusSpacing.xs,
            children: [
              KubusFlatLink(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PostDetailScreen(post: post),
                  ),
                ),
                icon: Icons.open_in_new,
                label: l10n.communityViewPostButton,
              ),
              // Only a post in a group has a group to open: no dead link.
              if (post.group != null)
                KubusFlatLink(
                  // A post's author is not the group owner, so the summary
                  // carries no owner (see the helper).
                  onPressed: () => _openGroupFeed(
                    communityGroupSummaryFromReference(post.group!),
                  ),
                  glyph: KubusGlyph.community,
                  label: l10n.commonGroup,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPostCardForPost(CommunityPost post) {
    final sourceIndex =
        _communityPosts.indexWhere((item) => item.id == post.id);
    if (sourceIndex == -1) {
      return const SizedBox.shrink();
    }
    return _buildPostCard(sourceIndex);
  }

  Widget _buildPostCard(int index) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    Provider.of<CommunityInteractionsProvider>(context);
    final commentsProvider = Provider.of<CommunityCommentsProvider>(context);
    if (index >= _communityPosts.length) {
      return const SizedBox.shrink();
    }
    final post = _communityPosts[index];
    post.commentCount = commentsProvider.displayCountForPost(post.id,
        knownCount: post.commentCount);
    final commentsExpanded = _expandedCommentPostIds.contains(post.id);
    return CommunityPostCard(
      post: post,
      accentColor: themeProvider.accentColor,
      onOpenPostDetail: (target) {
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (context) => PostDetailScreen(post: target)),
        );
      },
      onOpenProfileIdentity: (identity) =>
          openProfileIdentity(context, identity),
      onToggleLike: () => _toggleLike(index),
      onOpenComments: () => _toggleInlineComments(index),
      onRepost: () {
        if (post.postType == 'repost' &&
            Provider.of<ProfileProvider>(context, listen: false)
                .isCurrentAccountActor(
              accountId: post.authorUserId,
              wallet: post.authorWallet,
            )) {
          _showRepostOptions(post);
        } else {
          _showRepostModal(post);
        }
      },
      onShare: () => _sharePost(index),
      onToggleBookmark: () => _toggleBookmark(index),
      onMoreOptions: () => _showPostOptionsForPost(post),
      onShowLikes: () => _showPostLikes(post.id),
      onShowReposts: () => _viewRepostsList(post),
      onTagTap: _filterByTag,
      onMentionTap: _searchMention,
      onOpenLocation: _openLocationOnMap,
      onOpenGroup: _openGroupFromPost,
      onOpenSubject: (preview) => CommunitySubjectNavigation.open(
        context,
        subject: preview.ref,
        titleOverride: preview.title,
      ),
      commentsExpanded: commentsExpanded,
      flatFeed: true,
      inlineComments: commentsExpanded ? _buildInlineComments(post) : null,
    );
  }

  void _toggleInlineComments(int index) {
    if (index >= _communityPosts.length) return;
    final post = _communityPosts[index];
    final willExpand = !_expandedCommentPostIds.contains(post.id);
    _applyState(() {
      if (willExpand) {
        _expandedCommentPostIds.add(post.id);
      } else {
        _expandedCommentPostIds.remove(post.id);
      }
    });
    if (willExpand) {
      unawaited(
          context.read<CommunityCommentsProvider>().loadComments(post.id));
    }
  }

  Widget _buildInlineComments(CommunityPost post) {
    final l10n = AppLocalizations.of(context)!;
    final controller = _inlineCommentControllers.putIfAbsent(
      post.id,
      () => TextEditingController(),
    );

    Future<void> submitInlineComment() async {
      final commentsProvider = context.read<CommunityCommentsProvider>();
      final session = commentsProvider.session;
      final text = controller.text.trim();
      if (text.isEmpty) return;
      final parentId = _inlineReplyToCommentIds[post.id];
      final parent = parentId == null
          ? null
          : commentsProvider.commentById(post.id, parentId);
      final hub = context.read<CommunityHubProvider>();
      // Guests meet the account gate before a comment is sent. The text stays
      // in the field, so it is still there when they come back from sign-in.
      final authenticated =
          await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.commonComments.toLowerCase(),
        returnRoute: '/p/${Uri.encodeComponent(post.id)}',
        actionType: PendingActionType.comment,
        targetType: PendingActionTargetType.post,
        targetId: post.id,
        draftText: text,
        replyToCommentId: parentId,
        replyToAuthorName: parent?.authorName,
        sourceScreen: 'community_feed',
        onAuthJourneyStarted: () => hub.rememberCommentDraftForAuth(
          post.id,
          controller.text,
          replyToCommentId: parentId,
          replyToAuthorName: parent?.authorName,
        ),
      );
      if (!authenticated || !mounted || commentsProvider.session != session) {
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      try {
        await commentsProvider.addComment(
          postId: post.id,
          content: text,
          parentCommentId:
              parentId != null && parentId.isNotEmpty ? parentId : null,
        );
        if (!mounted ||
            commentsProvider.session != session ||
            _inlineCommentControllers[post.id] != controller) {
          return;
        }
        post.commentCount = commentsProvider.displayCountForPost(post.id,
            knownCount: post.commentCount);
        ProfilePackageMutationTracker.postUpdated(post: post);
        context.read<CommunityHubProvider>().takeCommentDraftForAuth(post.id);
        if (controller.text.trim() != text ||
            _inlineReplyToCommentIds[post.id] != parentId) {
          return;
        }
        controller.clear();
        _applyState(() {
          _inlineReplyToCommentIds.remove(post.id);
        });
      } on CommentWriteCancelled {
        return;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('CommunityScreen: inline comment failed: $e');
        }
        if (!mounted || commentsProvider.session != session) return;
        messenger.showKubusSnackBar(
          SnackBar(
              content: Text(e is CommentSendUnconfirmed
                  ? l10n.postDetailCommentSendUnconfirmed
                  : l10n.postDetailAddCommentFailedToast)),
        );
      }
    }

    // The comments open inside a flat post, so they are drawn like it: plain
    // rows on the ground, square avatars, no glass, box, radius or rule, and
    // every control a 48 px target.
    final roles = KubusColorRoles.of(context);
    TextStyle lineStyle(Color color, {FontWeight weight = FontWeight.w400}) =>
        KubusTypography.content(
          fontSize: 15,
          fontWeight: weight,
          height: 1.4,
          color: color,
        );
    Widget buildComment(Comment comment, {required int depth}) {
      final isReply = depth > 0;
      final leftInset = (depth * 21.0).clamp(0.0, 42.0);
      return Padding(
        key: ValueKey<String>('inline_comment_${comment.id}'),
        padding: EdgeInsets.only(left: leftInset, bottom: KubusSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileIdentitySummary(
              identity: comment.authorIdentityData,
              avatarRadius: isReply ? 12 : 14,
              allowFabricatedFallback: true,
              fetchMissingAvatar: false,
              // Avatars are squares (contract 12).
              cornerRadiusFactor: 0,
              minTapHeight: 48,
              onTap: () => openProfileIdentity(
                context,
                comment.authorIdentityData,
              ),
              titleStyle: lineStyle(roles.foreground, weight: FontWeight.w800),
              subtitleStyle: lineStyle(roles.foregroundMuted),
            ),
            const SizedBox(height: KubusSpacing.xxs),
            // Its own node, so the words follow their author.
            Semantics(
              container: true,
              child: Text(comment.content, style: lineStyle(roles.foreground)),
            ),
            Row(
              children: [
                Tooltip(
                  message: comment.isLiked
                      ? l10n.commentUnlikeTooltip
                      : l10n.commentLikeTooltip,
                  // The button below says what it is, its count and its state.
                  excludeFromSemantics: true,
                  child: KubusFlatTap(
                    inkKey:
                        ValueKey<String>('inline_comment_like_${comment.id}'),
                    semanticLabel: [
                      l10n.communityPostActionLike,
                      if (comment.likeCount > 0)
                        l10n.communityPostLikesCount(comment.likeCount),
                    ].join(', '),
                    toggled: comment.isLiked,
                    onTap: () async {
                      final interactions =
                          context.read<CommunityInteractionsProvider>();
                      final fence = CommunitySessionFence(interactions);
                      try {
                        await interactions.toggleCommentLike(
                          postId: post.id,
                          comment: comment,
                        );
                        if (mounted && fence.isCurrent) _applyState(() {});
                      } catch (_) {
                        if (!mounted || !fence.isCurrent) return;
                        ScaffoldMessenger.of(context).showKubusSnackBar(
                          SnackBar(
                            content: Text(
                                l10n.postDetailUpdateCommentLikeFailedToast),
                          ),
                        );
                      }
                    },
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.only(right: KubusSpacing.sm),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // On the comment's own left edge.
                            KubusIcon(
                              KubusGlyph.like,
                              size: 20,
                              color: comment.isLiked
                                  ? roles.likeAction
                                  : roles.foreground,
                            ),
                            const SizedBox(width: KubusSpacing.sm),
                            Text(
                              '${comment.likeCount}',
                              style: lineStyle(
                                roles.foreground,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                KubusFlatLink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpacing.sm,
                  ),
                  onPressed: () {
                    _applyState(() {
                      _inlineReplyToCommentIds[post.id] = comment.id;
                      controller.text = '@${comment.authorName} ';
                      controller.selection = TextSelection.collapsed(
                        offset: controller.text.length,
                      );
                    });
                  },
                  label: l10n.commonReply,
                ),
              ],
            ),
          ],
        ),
      );
    }

    List<Widget> buildTree(Comment comment, {required int depth}) {
      return <Widget>[
        buildComment(comment, depth: depth),
        for (final reply in comment.replies)
          ...buildTree(reply, depth: depth + 1),
      ];
    }

    return Consumer<CommunityCommentsProvider>(
      builder: (context, commentsProvider, _) {
        final comments = commentsProvider.visibleThread(post.id);
        final loading = commentsProvider.isLoading(post.id);
        final error = commentsProvider.errorForPost(post.id);
        final replyTarget = _inlineReplyToCommentIds[post.id];

        return Column(
          key: ValueKey<String>('inline_comments_${post.id}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Space, not a rule, sets the comments apart from the post.
            const SizedBox(height: KubusSpacing.sm),
            if (comments.isEmpty &&
                (loading ||
                    (error == null &&
                        !commentsProvider.hasLoadedComments(post.id))))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.md),
                child: Center(
                  child: InlineLoading.square(
                    key: const ValueKey<String>('inline_comments_loading'),
                    size: 40,
                    tileSize: 6,
                    color: roles.active,
                    semanticLabel: l10n.commonLoading,
                  ),
                ),
              )
            else if (error != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    l10n.commonDidNotLoad,
                    style: lineStyle(roles.foreground),
                  ),
                ),
              ),
              KubusFlatLink(
                label: l10n.commonRetry,
                onPressed: () =>
                    commentsProvider.loadComments(post.id, force: true),
              ),
            ] else if (comments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                child: Semantics(
                  container: true,
                  child: Text(
                    l10n.postDetailNoCommentsDescription,
                    style: lineStyle(roles.foregroundMuted),
                  ),
                ),
              ),
            if (comments.isNotEmpty)
              ...comments.expand((comment) => buildTree(comment, depth: 0)),
            if (replyTarget != null) ...[
              const SizedBox(height: KubusSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      container: true,
                      child: Text(
                        l10n.communityReplyingToCommentLabel,
                        style: lineStyle(roles.foregroundMuted),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.commonCancel,
                    padding: EdgeInsets.zero,
                    alignment: _iconOnRightEdge,
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    style: _squareIconButtonStyle,
                    onPressed: () {
                      _applyState(() {
                        _inlineReplyToCommentIds.remove(post.id);
                        controller.clear();
                      });
                    },
                    icon: KubusIcon(
                      KubusGlyph.close,
                      size: 20,
                      color: roles.foreground,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: KubusSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: KubusFlatFieldNode(
                    controller: controller,
                    name: l10n.postDetailWriteCommentHint,
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => submitInlineComment(),
                      style: kubusFlatFieldTextStyle(context),
                      cursorColor: roles.focus,
                      // The family's flat field, as the Feed's search.
                      decoration: kubusFlatFieldDecoration(
                        context,
                        hintText: l10n.postDetailWriteCommentHint,
                      ),
                    ),
                  ),
                ),
                // No gap: the icon stands at the far end of its target.
                IconButton(
                  tooltip: l10n.commonSend,
                  onPressed: submitInlineComment,
                  padding: EdgeInsets.zero,
                  alignment: _iconOnRightEdge,
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  style: _squareIconButtonStyle,
                  icon: KubusIcon(KubusGlyph.send, color: roles.active),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// The "+" in the Feed head and the composer entry under the title. On the
  /// two feeds it writes a post; on Groups and Art it offers what that place
  /// can add, as the floating button used to.
  Future<void> _handleAddPressed() async {
    final tabIndex = _tabController.index;
    final l10n = AppLocalizations.of(context)!;
    final List<({KubusGlyph glyph, String label, VoidCallback onTap})> options;
    if (tabIndex == _tabGroups) {
      options = [
        (
          glyph: KubusGlyph.community,
          label: l10n.communityFabCreateGroup,
          onTap: () => unawaited(_handleCreateGroupPressed()),
        ),
        (
          glyph: KubusGlyph.send,
          label: l10n.communityFabGroupPost,
          onTap: () => unawaited(_handleGroupFabPressed()),
        ),
      ];
    } else if (tabIndex == _tabArt) {
      options = [
        (
          glyph: KubusGlyph.drop,
          label: l10n.communityFabArtDrop,
          onTap: () => unawaited(_handleArtFabPressed()),
        ),
        (
          glyph: KubusGlyph.edit,
          label: l10n.communityFabPostReview,
          onTap: () => unawaited(_handleReviewFabPressed()),
        ),
      ];
    } else {
      return _handleFeedFabPressed();
    }
    final roles = KubusColorRoles.of(context);
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final chosen = await showAccountModalBottomSheet<
        ({KubusGlyph glyph, String label, VoidCallback onTap})>(
      context: context,
      backgroundColor: roles.ground,
      shape: const RoundedRectangleBorder(),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in options)
              KubusFlatTap(
                key: ValueKey<String>('feed_add_${option.label}'),
                semanticLabel: option.label,
                onTap: () => Navigator.of(sheetContext).pop(option),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 55),
                  padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpacing.md,
                    vertical: KubusSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      KubusIcon(
                        option.glyph,
                        color: roles.foreground,
                        size: 24,
                      ),
                      const SizedBox(width: KubusSpacing.md),
                      Expanded(
                        child: Text(
                          option.label,
                          style: KubusTypography.content(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: roles.foreground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && mounted && fence.isCurrent) chosen.onTap();
  }
}
