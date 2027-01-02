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
      onToggleBookmark: () => _toggleBookmark(post),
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

  /// Shows a like the continuation confirmed for a post in this feed. Every
  /// copy of the post in the feed's lists is updated; nothing is reloaded.
  void _applySettledPostLike(String postId, PostLikeSnapshot snapshot) {
    if (!mounted) return;
    final interactions =
        Provider.of<CommunityInteractionsProvider>(context, listen: false);
    _applyState(() {
      applyFeedLike(
        feedCopiesOf(
          postId,
          <List<CommunityPost>>[_followingPosts, _discoverPosts],
        ),
        snapshot,
        interactions.applyServerPostState,
      );
    });
  }

  /// A confirmed like on a post in this feed is in flight: the card shows it
  /// liked at once instead of after the server answers.
  void _applyStartedPostLike(String postId) {
    if (!mounted) return;
    final interactions =
        Provider.of<CommunityInteractionsProvider>(context, listen: false);
    _applyState(() {
      applyFeedLike(
        feedCopiesOf(
          postId,
          <List<CommunityPost>>[_followingPosts, _discoverPosts],
        ),
        null,
        interactions.applyServerPostState,
      );
    });
  }

  /// The like attempt ended without a confirmed like: the card shows the
  /// server's state, not the optimistic one.
  void _applyEndedPostLike(String postId) {
    if (!mounted) return;
    final interactions =
        Provider.of<CommunityInteractionsProvider>(context, listen: false);
    final copies = feedCopiesOf(
      postId,
      <List<CommunityPost>>[_followingPosts, _discoverPosts],
    ).toList(growable: false);
    if (copies.isEmpty) return;
    unawaited(interactions.refreshPostStates(copies).then((_) {
      if (mounted) _applyState(() {});
    }));
  }

  Future<void> _togglePostLike(CommunityPost post) async {
    final interactions = context.read<CommunityInteractionsProvider>();
    // A like of this post is still on its way: a tap now would take it back
    // while the server is recording it.
    if (_likeSettlements.isInFlight(post.id) ||
        interactions.isPostLikeUnderWay(post.id)) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final pending = readPendingActionsOrNull(context);
    final fence = CommunitySessionFence(interactions);
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonLikes.toLowerCase(),
      // Back to the feed the like was tapped on, as on mobile (the card shows
      // the confirmed like there).
      returnRoute: '/community',
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: 'desktop_community_feed',
      onAuthJourneyStarted: () =>
          pending?.rememberFocusReturn('like:${post.id}'),
    );
    if (!authenticated ||
        !mounted ||
        !fence.isCurrent ||
        interactions.isPostLikeUnderWay(post.id)) {
      return;
    }
    final wasLiked = post.isLiked;
    try {
      final confirmedLike = await interactions.togglePostLike(post);
      if (!mounted || !fence.isCurrent || (!wasLiked && !confirmedLike)) {
        return;
      }
      _applyState(() {});
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            wasLiked
                ? l10n.postDetailPostUnlikedToast
                : l10n.postDetailPostLikedToast,
          ),
          duration: const Duration(milliseconds: 1300),
        ),
      );
    } catch (e) {
      if (!mounted || !fence.isCurrent) return;
      _applyState(() {});
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityToggleLikeFailedToast),
        ),
      );
    }
  }

  Future<void> _toggleBookmark(CommunityPost post) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: '/p/${Uri.encodeComponent(post.id)}',
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: 'desktop_community_feed',
    );
    if (!authenticated || !mounted || !fence.isCurrent) return;
    try {
      final saved = await CommunityPostSaveController.toggle(context, post);
      if (!mounted || !fence.isCurrent || post.isBookmarked != saved) return;
      _applyState(() {});
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(saved
              ? l10n.communityBookmarkAddedToast
              : l10n.communityBookmarkRemovedToast),
          duration: const Duration(milliseconds: 1500),
        ),
      );
    } catch (e) {
      if (!mounted || !fence.isCurrent) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityBookmarkUpdateFailedToast)),
      );
    }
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
    await _unrepostPost(post);
  }

  Future<void> _unrepostPost(CommunityPost post) async {
    if (!mounted) return;
    final interactions = context.read<CommunityInteractionsProvider>();
    final discovery = context.read<CommunityArtDiscoveryProvider>();
    final hub = context.read<CommunityHubProvider>();
    final appRefresh = _appRefreshProvider;
    final fence = CommunitySessionFence(interactions);
    final actionKey = '${fence.session}:${post.id}';
    if (_deleteDialogOpenPostIds.contains(actionKey) ||
        _deleteInFlightPostIds.contains(actionKey)) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    _deleteDialogOpenPostIds.add(actionKey);

    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.communityUnrepostTitle),
        content: Text(l10n.communityUnrepostConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: kubusDestructiveStyle(dialogContext),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.communityUnrepostAction),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenPostIds.remove(actionKey);
    });

    if (confirmed != true || !mounted || !fence.isCurrent) return;
    if (_deleteInFlightPostIds.contains(actionKey)) return;
    _deleteInFlightPostIds.add(actionKey);

    try {
      await interactions.deleteRepost(post);

      if (!applyCommunityRepostRemoval(
        fence: fence,
        discovery: discovery,
        hub: hub,
        postId: post.id,
        groupId: post.groupId,
        appRefresh: appRefresh,
      )) {
        return;
      }
      if (!mounted) return;
      _applyState(() => _removePostFromLocalFeeds(post.id));
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.communityRepostRemovedToast)));
    } catch (e) {
      if (!fence.isCurrent || e is CommunitySessionChanged) return;
      if (!mounted) return;
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.communityUnrepostFailedToast)));
    } finally {
      if (fence.isCurrent) _deleteInFlightPostIds.remove(actionKey);
    }
  }

  List<CommunityPost> _prependUniquePost(
      List<CommunityPost> source, CommunityPost post) {
    final filtered =
        source.where((existing) => existing.id != post.id).toList();
    return [post, ...filtered];
  }
}
