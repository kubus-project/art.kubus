part of '../community_screen.dart';

// Extracted from community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _CommunityScreenStatePart5 on _CommunityScreenState {
  void _sharePost(int index) async {
    if (index >= _communityPosts.length) return;
    final post = _communityPosts[index];
    _showShareModal(post);
  }

  void _showShareModal(CommunityPost post) {
    if (!mounted) return;
    ShareService().showShareSheet(
      context,
      target: share_types.ShareTarget.post(
        postId: post.id,
        title: post.content,
      ),
      sourceScreen: 'community_feed',
      onCreatePostRequested: () async {
        if (!mounted) return;
        _showRepostFlow(post);
      },
    );
  }

  void _maybeHandleComposerOpenRequest(int nonce) {
    if (nonce == 0) return;
    if (nonce == _lastHandledComposerOpenNonce) return;
    _lastHandledComposerOpenNonce = nonce;
    context.read<CommunityHubProvider>().answeredComposerNonce = nonce;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _createNewPost(resetDraft: false);
    });
  }

  Future<void> _showRepostFlow(CommunityPost post) async {
    if (!mounted) return;
    await showCommunityRepostFlow(
      context,
      onQuickRepost: () => _quickRepost(post),
      onWriteRepost: () => _writeRepost(post),
    );
  }

  Future<void> _quickRepost(CommunityPost post) async {
    if (!mounted) return;
    final interactions = context.read<CommunityInteractionsProvider>();
    final fence = CommunitySessionFence(interactions);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    try {
      final createdRepost = await interactions.createRepost(
        originalPost: post,
        content: null,
      );
      if (!mounted || !fence.isCurrent) return;
      _applyState(() => _communityPosts.insert(0, createdRepost));
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailRepostSuccessToast)),
      );
    } catch (error) {
      if (!fence.isCurrent || error is CommunitySessionChanged) return;
      if (kDebugMode) {
        debugPrint('CommunityScreen: quick repost failed: $error');
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailRepostFailedToast)),
      );
    }
  }

  Future<void> _writeRepost(CommunityPost post) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    await showCommunityWriteRepost(
      context,
      post: post,
      onSent: (createdRepost, content) {
        if (!mounted) return;
        _applyState(() => _communityPosts.insert(0, createdRepost));
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(content == null
                ? l10n.postDetailRepostSuccessToast
                : l10n.postDetailRepostWithCommentSuccessToast),
          ),
        );
      },
    );
  }

  void _viewUserProfile(String userId) {
    unawaited(UserProfileNavigation.open(context, userId: userId));
  }

  void _viewRepostsList(CommunityPost post) {
    if (!mounted) return;
    unawaited(
      showCommunityRepostsSheet(
        context: context,
        loader: () => BackendApiService().getPostReposts(postId: post.id),
        formatTimeAgo: _getTimeAgo,
      ),
    );
  }

  Future<void> _showRepostOptions(CommunityPost post) async {
    if (!mounted) return;
    final fence = CommunitySessionFence(
      context.read<CommunityInteractionsProvider>(),
    );
    await showCommunityRepostFlow(
      context,
      undoOnly: true,
      onQuickRepost: () {},
      onWriteRepost: () {},
      onUndo: () {
        if (!mounted || !fence.isCurrent) return;
        _unrepostPost(post);
      },
    );
  }

  void _unrepostPost(CommunityPost post) async {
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

    // Show confirmation dialog
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title:
            Text(l10n.communityUnrepostTitle, style: KubusTypography.inter()),
        content: Text(l10n.communityUnrepostConfirmBody,
            style: KubusTypography.inter()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.commonCancel, style: KubusTypography.inter()),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
                foregroundColor: KubusColorRoles.of(dialogContext).destructive),
            child: Text(l10n.communityUnrepostAction,
                style: KubusTypography.inter()),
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
        SnackBar(content: Text(l10n.communityRepostRemovedToast)),
      );
    } catch (e) {
      if (!fence.isCurrent || e is CommunitySessionChanged) return;
      if (kDebugMode) {
        debugPrint('CommunityScreen: unrepost failed: $e');
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityUnrepostFailedToast)),
      );
    } finally {
      _deleteInFlightPostIds.remove(actionKey);
    }
  }

  Future<void> _showPostOptionsForPost(CommunityPost post) async {
    if (!mounted) return;
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final isOwner = Provider.of<ProfileProvider>(context, listen: false)
        .isCurrentAccountActor(
      accountId: post.authorUserId,
      wallet: post.authorWallet,
    );

    final action = await showCommunityPostOptionsSheet(
      context: context,
      post: post,
      isOwner: isOwner,
    );
    if (!mounted || !fence.isCurrent || action == null) return;

    switch (action) {
      case CommunityPostOptionsAction.block:
        _applyState(() {
          _discover.removeBlocked();
          _following.removeBlocked();
          _bufferedIncomingPosts.removeWhere(CommunityTimeline.isBlocked);
        });
        break;
      case CommunityPostOptionsAction.report:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PostDetailScreen(
              post: post,
              initialAction: PostDetailInitialAction.report,
            ),
          ),
        );
        break;
      case CommunityPostOptionsAction.edit:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PostDetailScreen(
              post: post,
              initialAction: PostDetailInitialAction.edit,
            ),
          ),
        );
        break;
      case CommunityPostOptionsAction.delete:
        await _confirmDeleteFeedPost(post);
        break;
    }
  }

  void _removePostFromLocalFeeds(String postId) {
    // Feed lists come straight from API results and can be fixed-length, so
    // never mutate them in place: build replacements instead.
    List<CommunityPost> without(List<CommunityPost> posts) =>
        posts.any((item) => item.id == postId)
            ? posts.where((item) => item.id != postId).toList()
            : posts;

    final showingFollowing = identical(_communityPosts, _followingFeedPosts);
    final showingDiscover = identical(_communityPosts, _discoverFeedPosts);
    _followingFeedPosts = without(_followingFeedPosts);
    _discoverFeedPosts = without(_discoverFeedPosts);
    _communityPosts = showingFollowing
        ? _followingFeedPosts
        : showingDiscover
            ? _discoverFeedPosts
            : without(_communityPosts);
    _artFeedPosts = without(_artFeedPosts);
    _bufferedIncomingPosts.removeWhere((item) => item.id == postId);
    _expandedCommentPostIds.remove(postId);
    _inlineReplyToCommentIds.remove(postId);
    _inlineCommentControllers.remove(postId)?.dispose();
  }

  Future<void> _confirmDeleteFeedPost(CommunityPost post) async {
    if (!mounted) return;
    final fence = CommunitySessionFence(
      context.read<CommunityInteractionsProvider>(),
    );
    final actionKey = '${fence.session}:${post.id}';
    if (_deleteDialogOpenPostIds.contains(actionKey)) return;
    _deleteDialogOpenPostIds.add(actionKey);
    try {
      await confirmAndDeleteCommunityPost(
        context: context,
        post: post,
        onDeleted: () {
          if (!mounted || !fence.isCurrent) return;
          final restartFirstLoad = _timeline.loading;
          _applyState(() => _removePostFromLocalFeeds(post.id));
          if (restartFirstLoad) {
            _timeline.reset();
            unawaited(_loadCommunityData());
          }
          try {
            final hub = Provider.of<CommunityHubProvider>(
              context,
              listen: false,
            );
            if (post.groupId != null) {
              hub.removeGroupPost(post.groupId!, post.id);
            }
            hub.removeArtFeedPost(post.id);
          } catch (_) {}
          _appRefreshProvider?.triggerCommunity();
        },
      );
    } finally {
      _deleteDialogOpenPostIds.remove(actionKey);
    }
  }

  void _filterByTag(String tag) {
    final cleaned = tag.replaceAll('#', '').trim();
    if (cleaned.isEmpty) return;
    // The filter is a search query: open the field so it is visible and can be
    // cleared with the Close control.
    if (!_communitySearchVisible) {
      _applyState(() {
        _communitySearchVisible = true;
        _communitySearchAutofocus = false;
      });
    }
    _communitySearchController.setQuery(context, '#$cleaned');
  }

  void _searchMention(String mention) {
    // Navigate to user profile search
    _viewUserProfile(mention);
  }

  void _openLocationOnMap(CommunityLocation location) {
    final target = communityLocationToLatLng(location);
    if (target == null) return;
    MapNavigation.open(context, center: target, zoom: 15);
  }

  void _openGroupFromPost(CommunityGroupReference group) {
    _openGroupFeed(communityGroupSummaryFromReference(group));
  }

  String _getTimeAgo(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    final l10n = AppLocalizations.of(context)!;

    if (difference.inDays > 7) {
      return l10n.commonTimeAgoWeeks((difference.inDays / 7).floor());
    } else if (difference.inDays > 0) {
      return l10n.commonTimeAgoDays(difference.inDays);
    } else if (difference.inHours > 0) {
      return l10n.commonTimeAgoHours(difference.inHours);
    } else if (difference.inMinutes > 0) {
      return l10n.commonTimeAgoMinutes(difference.inMinutes);
    } else {
      return l10n.commonTimeAgoJustNow;
    }
  }
}
