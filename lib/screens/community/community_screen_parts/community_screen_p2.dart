part of '../community_screen.dart';

// Extracted from community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.

/// Controls are square (contract 12): an icon button's hover, focus and press
/// ink is a square, not Material's circle.
const WidgetStatePropertyAll<OutlinedBorder> _squareButtonShape =
    WidgetStatePropertyAll<OutlinedBorder>(RoundedRectangleBorder());

/// The style of every icon button beside the Feed's flat controls.
const ButtonStyle _squareIconButtonStyle = ButtonStyle(
  shape: _squareButtonShape,
);

/// An icon button that closes a line: its icon ends on the column's edge and
/// the 48 px target reaches inwards (contract 4.3).
const AlignmentGeometry _iconOnRightEdge = AlignmentDirectional.centerEnd;

extension _CommunityScreenStatePart2 on _CommunityScreenState {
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

  Widget _buildGroupErrorBanner() {
    final l10n = AppLocalizations.of(context)!;
    return HomeMessage(
      l10n.commonDidNotLoad,
      retry: () => context.read<CommunityHubProvider>().retryGroups(),
    );
  }

  Widget _buildGroupCard(CommunityGroupSummary group) {
    return CommunityGroupCard(
      group: group,
      onOpenGroupFeed: () => _openGroupFeed(group),
      onToggleMembership:
          group.isOwner ? null : () => _handleGroupMembershipToggle(group),
      isMembershipActionInFlight: _groupActionsInFlight.contains(group.id),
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
    final visiblePosts = context
        .watch<CommunityInteractionsProvider>()
        .withoutDeletedPosts(posts);
    final rawQuery = _communitySearchQuery.toLowerCase();
    if (rawQuery.isEmpty) return visiblePosts;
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

    return visiblePosts.where((post) {
      final contentMatch = matchesTerms(post.content, terms);
      final authorMatch = matchesTerms(post.authorName, terms) ||
          matchesTerms(post.authorUsername ?? '', terms);
      final tagMatch = tagTerms.isNotEmpty &&
          post.tags.any((tag) => matchesTerms(tag, tagTerms));
      final mentionMatch = post.mentions.any(
        (mention) => matchesTerms(mention, terms),
      );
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
                            context,
                            post.authorIdentityData,
                          ),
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
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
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
              onOpenMedia: (selection) => CommunityPostNavigation.openPost(
                context,
                post,
                media: selection,
              ),
            ),
          if (hasWords)
            Padding(
              padding: const EdgeInsets.only(top: KubusSpacing.md),
              child: Semantics(
                container: true,
                child: KubusFamilyBrandText(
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
                    KubusStockIcon(Icons.place,
                        size: 18, color: roles.foregroundMuted),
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
    final sourceIndex = _communityPosts.indexWhere(
      (item) => item.id == post.id,
    );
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
    post.commentCount = commentsProvider.displayCountForPost(
      post.id,
      knownCount: post.commentCount,
    );
    final commentsExpanded = _expandedCommentPostIds.contains(post.id);
    return CommunityPostCard(
      post: post,
      accentColor: themeProvider.accentColor,
      onOpenPostDetail: (target) =>
          CommunityPostNavigation.openPost(context, target),
      onOpenPostMedia: (target, selection) =>
          CommunityPostNavigation.openPost(context, target, media: selection),
      onOpenProfileIdentity: (identity) =>
          openProfileIdentity(context, identity),
      onToggleLike: () => _toggleLike(index),
      onOpenComments: () => _toggleInlineComments(index),
      onRepost: () {
        if (post.postType == 'repost' &&
            Provider.of<ProfileProvider>(
              context,
              listen: false,
            ).isCurrentAccountActor(
              accountId: post.authorUserId,
              wallet: post.authorWallet,
            )) {
          _showRepostOptions(post);
        } else {
          _showRepostFlow(post);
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
        context.read<CommunityCommentsProvider>().loadComments(post.id),
      );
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
        post.commentCount = commentsProvider.displayCountForPost(
          post.id,
          knownCount: post.commentCount,
        );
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
            content: Text(
              e is CommentSendUnconfirmed
                  ? l10n.postDetailCommentSendUnconfirmed
                  : l10n.postDetailAddCommentFailedToast,
            ),
          ),
        );
      }
    }

    return CommunityInlineComments(
      post: post,
      controller: controller,
      replyTargetId: _inlineReplyToCommentIds[post.id],
      onSubmit: submitInlineComment,
      onReply: (comment) {
        final previousId = _inlineReplyToCommentIds[post.id];
        final previous = previousId == null
            ? null
            : context
                .read<CommunityCommentsProvider>()
                .commentById(post.id, previousId);
        final mention = '@${comment.authorName} ';
        final nextText = communityReplyDraftText(
          currentText: controller.text,
          previousMention: previous == null ? null : '@${previous.authorName} ',
          nextMention: mention,
        );
        _applyState(() {
          _inlineReplyToCommentIds[post.id] = comment.id;
          controller.text = nextText;
          controller.selection = TextSelection.collapsed(
            offset: controller.text.length,
          );
        });
      },
      onCancelReply: () => _applyState(() {
        _inlineReplyToCommentIds.remove(post.id);
        controller.clear();
      }),
      onLikeChanged: () {
        if (mounted) _applyState(() {});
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
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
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
