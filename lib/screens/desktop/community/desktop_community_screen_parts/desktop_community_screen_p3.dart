part of '../desktop_community_screen.dart';

// Extracted from desktop_community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopCommunityScreenStatePart3 on _DesktopCommunityScreenState {
  Widget _buildPostCard(CommunityPost post, ThemeProvider themeProvider) {
    post.commentCount = Provider.of<CommunityCommentsProvider>(context)
        .displayCountForPost(post.id, knownCount: post.commentCount);
    final commentsExpanded = _expandedCommentPostIds.contains(post.id);
    return CommunityPostCard(
      post: post,
      accentColor: KubusFamilyColors.of(context).active,
      onOpenPostDetail: _openPostDetail,
      onOpenPostMedia: (target, media) => _openPostDetail(target, media: media),
      onOpenProfileIdentity: (identity) =>
          openProfileIdentity(context, identity),
      onToggleLike: () => _togglePostLike(post),
      onOpenComments: () => _toggleInlineComments(post),
      onRepost: () => _handleRepostTap(post),
      onShare: () => _showShareDialog(post),
      onToggleBookmark: () => CommunityPostNavigation.bookmark(
        context,
        post,
        sourceScreen: 'desktop_community_feed',
      ),
      onMoreOptions: () => _showPostOptionsForPost(post),
      onShowLikes: () => CommunityPostNavigation.showLikes(
        context,
        post.id,
        loader: () => BackendApiService().getPostLikes(post.id),
      ),
      onShowReposts: () => CommunityPostNavigation.reposts(context, post),
      onTagTap: (tag) => unawaited(_openTagFeed(tag)),
      onMentionTap: (mention) => unawaited(
        _openUserProfile(
          userId: mention,
          username: mention,
        ),
      ),
      onOpenLocation: (location) =>
          CommunityPostNavigation.openLocation(context, location),
      onOpenGroup: _openGroupFromPost,
      onOpenSubject: (preview) => CommunitySubjectNavigation.open(
        context,
        subject: preview.ref,
        titleOverride: preview.title,
      ),
      commentsExpanded: commentsExpanded,
      desktopFeed: true,
      inlineComments: commentsExpanded ? _buildInlineComments(post) : null,
      pinnedSurfaceName: (id) => _tabs.contains(id) && id != 'groups'
          ? _tabLabel(AppLocalizations.of(context)!, id)
          : null,
    );
  }

  Future<void> _togglePostLike(CommunityPost post) async {
    // A like kept through a sign-in is still on its way.
    if (_likeSettlements.isInFlight(post.id)) return;
    final pending = readPendingActionsOrNull(context);
    await CommunityPostNavigation.like(
      context,
      post,
      // Back to the feed the like was tapped on; the card shows the confirmed
      // like there.
      returnRoute: '/community',
      sourceScreen: 'desktop_community_feed',
      onAuthJourneyStarted: () =>
          pending?.rememberFocusReturn('like:${post.id}'),
    );
  }

  void _toggleInlineComments(CommunityPost post) {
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
    final controller = _inlineCommentControllers.putIfAbsent(
      post.id,
      () => TextEditingController(),
    );
    return CommunityInlineComments.forPost(
      context,
      post,
      sourceScreen: 'desktop_community_feed',
      controller: controller,
      replyId: () => _inlineReplyToCommentIds[post.id],
      setReplyId: (replyId) {
        if (replyId == null) {
          _inlineReplyToCommentIds.remove(post.id);
        } else {
          _inlineReplyToCommentIds[post.id] = replyId;
        }
      },
      onToggle: () {
        if (mounted) _applyState(() {});
      },
      isCurrent: () => _inlineCommentControllers[post.id] == controller,
    );
  }

  Future<void> _showShareDialog(CommunityPost post) async {
    final fence = CommunitySessionFence(
      context.read<CommunityInteractionsProvider>(),
    );
    await ShareService().showShareSheet(
      context,
      target: share_types.ShareTarget.post(
        postId: post.id,
        title: post.content,
      ),
      sourceScreen: 'desktop_community_feed',
      onCreatePostRequested: () async {
        if (!mounted || !fence.isCurrent) return;
        await _showRepostOptions(post);
      },
    );
  }

  void _maybeHandleComposerOpenRequest(CommunityHubProvider hub) {
    final nonce = hub.composerOpenNonce;
    if (nonce == 0) return;
    if (nonce == _lastHandledComposerOpenNonce) return;
    _lastHandledComposerOpenNonce = nonce;
    hub.answeredComposerNonce = nonce;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_isComposerExpanded) return;
      unawaited(_requestComposerExpansion(beforeOpen: () {
        _selectedCategory = hub.draft.category.isNotEmpty
            ? hub.draft.category
            : _selectedCategory;
      }));
    });
  }

  Future<void> _showRepostOptions(CommunityPost post) async {
    final fence = CommunitySessionFence(
      context.read<CommunityInteractionsProvider>(),
    );
    await showCommunityRepostFlow(
      context,
      post: post,
      onQuickRepost: () async {
        if (!mounted || !fence.isCurrent) return;
        await _createRepost(post, fence: fence);
      },
      onWriteRepost: () async {
        if (!mounted || !fence.isCurrent) return;
        final messenger = ScaffoldMessenger.of(context);
        final l10n = AppLocalizations.of(context)!;
        await showCommunityWriteRepost(
          context,
          post: post,
          prepareToSend: _prepareRepostProfile,
          onSent: (createdRepost, comment) {
            if (!mounted || !fence.isCurrent) return;
            _applyState(() {
              _discoverPosts =
                  _prependUniquePost(_discoverPosts, createdRepost);
              _followingPosts =
                  _prependUniquePost(_followingPosts, createdRepost);
            });
            messenger.showKubusSnackBar(
              SnackBar(
                content: Text(comment != null
                    ? l10n.communityRepostedWithCommentToast
                    : l10n.communityRepostedToast),
              ),
            );
          },
        );
      },
    );
  }

  Future<bool> _prepareRepostProfile() async {
    final profile = context.read<ProfileProvider>();
    if (profile.currentUser != null) return true;
    try {
      await profile.loadAuthenticatedProfile();
    } catch (_) {
      // The shared repost form owns the retry line.
    }
    return mounted && profile.currentUser != null;
  }

  Future<bool> _createRepost(
    CommunityPost post, {
    required CommunitySessionFence fence,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    if (!fence.isCurrent) return false;
    try {
      final createdRepost =
          await context.read<CommunityInteractionsProvider>().createRepost(
                originalPost: post,
              );
      if (!mounted || !fence.isCurrent) return false;
      _applyState(() {
        _discoverPosts = _prependUniquePost(_discoverPosts, createdRepost);
        _followingPosts = _prependUniquePost(_followingPosts, createdRepost);
      });
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityRepostedToast),
        ),
      );
      return true;
    } catch (e) {
      if (!fence.isCurrent || e is CommunitySessionChanged) return false;
      if (!mounted) return false;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailRepostFailedToast)),
      );
      return false;
    }
  }

  void _openGroupFromPost(CommunityGroupReference group) {
    final summary = communityGroupSummaryFromReference(group);
    final l10n = AppLocalizations.of(context)!;
    unawaited(openInShell(
      context,
      title: summary.isPublic && summary.name.trim().isNotEmpty
          ? summary.name.trim()
          : l10n.commonGroup,
      page: GroupFeedScreen.inShell(context, summary),
      phonePage: GroupFeedScreen(group: summary),
    ));
  }

  void _handleRepostTap(CommunityPost post) {
    if (post.postType == 'repost' &&
        Provider.of<ProfileProvider>(context, listen: false)
            .isCurrentAccountActor(
          accountId: post.authorUserId,
          wallet: post.authorWallet,
        )) {
      unawaited(_showUnrepostOptions(post));
      return;
    }
    unawaited(_showRepostOptions(post));
  }

  Future<void> _showUnrepostOptions(CommunityPost post) async {
    final fence = CommunitySessionFence(
      context.read<CommunityInteractionsProvider>(),
    );
    final l10n = AppLocalizations.of(context)!;
    var selectionMade = false;
    final shouldUnrepost = await showKubusSheet<bool>(
      context: context,
      title: l10n.communityUnrepostTitle,
      builder: (sheetContext) {
        void choose(bool unrepost) {
          if (selectionMade) return;
          selectionMade = true;
          Navigator.of(sheetContext).pop(unrepost);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KubusOptionRow(
              label: l10n.communityUnrepostAction,
              destructive: true,
              onTap: () => choose(true),
            ),
            KubusOptionRow(
              label: l10n.commonCancel,
              onTap: () => choose(false),
            ),
          ],
        );
      },
    );
    if (!mounted || !fence.isCurrent || shouldUnrepost != true) return;
    await confirmAndRemoveCommunityRepost(
      context: context,
      post: post,
      onRemoved: () => _applyState(() => _removePostFromLocalFeeds(post.id)),
    );
  }

  List<CommunityPost> _prependUniquePost(
      List<CommunityPost> source, CommunityPost post) {
    final filtered =
        source.where((existing) => existing.id != post.id).toList();
    return [post, ...filtered];
  }
}
