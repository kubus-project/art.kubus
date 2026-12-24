part of '../desktop_community_screen.dart';

// Extracted from desktop_community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopCommunityScreenStatePart4 on _DesktopCommunityScreenState {
  String _resolveConversationOtherWallet(Conversation conversation) {
    final counterpart = conversation.counterpartProfile?.wallet ?? '';
    if (counterpart.trim().isNotEmpty) return counterpart.trim();

    ProfileProvider? profileProvider;
    try {
      profileProvider = Provider.of<ProfileProvider>(context, listen: false);
    } catch (_) {
      profileProvider = null;
    }
    final myWallet = profileProvider?.currentUser?.walletAddress ?? '';

    for (final w in conversation.memberWallets) {
      final candidate = w.trim();
      if (candidate.isEmpty) continue;
      if (myWallet.isNotEmpty && WalletUtils.equals(candidate, myWallet)) {
        continue;
      }
      return candidate;
    }

    return '';
  }

  /// Messages is its own page: list and conversation side by side, inside the
  /// shell with Back on the rail, or over this page without a shell.
  void _openMessages([String? conversationId]) {
    final page = MessagesScreen(initialConversationId: conversationId);
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(page);
    } else {
      unawaited(Navigator.of(context)
          .push<void>(MaterialPageRoute<void>(builder: (_) => page)));
    }
  }

  /// Collapsing the quick composer never needs an account; opening it does.
  Future<void> _toggleComposerExpansion() async {
    if (_isComposerExpanded) {
      _applyState(() => _isComposerExpanded = false);
      return;
    }
    await _requestComposerExpansion();
  }

  /// Opens the inline composer once the visitor may compose. [beforeOpen] runs
  /// in the same state update, for a caller that also sets the draft category.
  Future<void> _requestComposerExpansion({VoidCallback? beforeOpen}) async {
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    final allowed = await ensureCommunityComposeAccess(
      context,
      intent: CommunityComposeIntent.post,
      actionLabel: AppLocalizations.of(context)!.communityComposeAuthAction,
      sourceScreen: 'desktop_community_screen',
    );
    if (!allowed || !mounted || !fence.isCurrent) return;
    _applyState(() {
      beforeOpen?.call();
      _isComposerExpanded = true;
      if (_feedScroll.hasClients) _feedScroll.jumpTo(0);
    });
  }

  Widget _buildExpandedComposer(
    ThemeProvider themeProvider,
    dynamic user,
    CommunityHubProvider hub,
  ) {
    final remainingChars = kCommunityPostMaxCharacters -
        communityPostCharacterCount(_composeController.text);
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(
          height: 1,
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.1),
        ),

        // Category selector
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: _buildCategorySelector(themeProvider),
        ),

        // Text input
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: TextField(
            controller: _composeController,
            maxLines: 4,
            minLines: 2,
            onChanged: (_) => _applyState(() {}),
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!
                  .desktopCommunityComposerPromptHint,
              hintStyle: KubusTextStyles.navLabel.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.4),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(KubusRadius.md),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: Theme.of(context)
                  .colorScheme
                  .primaryContainer
                  .withValues(alpha: 0.3),
              contentPadding: const EdgeInsets.all(KubusSpacing.md),
            ),
            style: KubusTextStyles.detailBody.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.4,
            ),
          ),
        ),

        // Tags and mentions
        if (hub.draft.tags.isNotEmpty || hub.draft.mentions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...hub.draft.tags
                    .map((tag) => _buildMiniChip('#$tag', themeProvider, () {
                          hub.removeTag(tag);
                          _applyState(() {});
                        })),
                ...hub.draft.mentions
                    .map((m) => _buildMiniChip('@$m', themeProvider, () {
                          hub.removeMention(m);
                          _applyState(() {});
                        })),
              ],
            ),
          ),

        // What the post would carry besides its words and pictures. Shown
        // here too, so nothing is posted unseen.
        if (hub.draft.targetGroup != null ||
            communityDraftSubjectRef(hub.draft) != null ||
            _composerPlace != null)
          Padding(
            key: const Key('desktop-inline-attachments'),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: KubusSpace.s8,
              children: [
                if (hub.draft.targetGroup != null)
                  _buildGroupAttachmentCard(themeProvider, hub),
                if (communityDraftSubjectRef(hub.draft) != null)
                  _buildSubjectAttachmentCard(themeProvider, hub),
                if (_composerPlace != null)
                  _buildLocationAttachmentCard(themeProvider, hub),
              ],
            ),
          ),

        // Selected media tray
        if (_composerMedia.isNotEmpty || _composerMedia.publishError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: CommunityComposerMediaTray(
              controller: _composerMedia,
              onAddPhotos: _pickPhotos,
              onAddVideo: _pickVideo,
              showAddActions: false,
              thumbnailSize: 72,
            ),
          ),

        // Action bar
        Padding(
          padding: const EdgeInsets.all(KubusSpacing.sm + KubusSpacing.xs),
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: KubusSpacing.xs,
            runSpacing: KubusSpacing.xs,
            children: [
              _buildCompactActionButton(
                Icons.image_outlined,
                AppLocalizations.of(context)!
                    .desktopCommunityComposerPhotoLabel,
                themeProvider,
                onTap: _pickPhotos,
              ),
              _buildCompactActionButton(
                Icons.videocam_outlined,
                AppLocalizations.of(context)!.communityComposerMediaAddVideo,
                themeProvider,
                onTap: _pickVideo,
              ),
              _buildCompactActionButton(
                Icons.location_on_outlined,
                AppLocalizations.of(context)!
                    .desktopCommunityComposerLocationLabel,
                themeProvider,
                onTap: _pickLocation,
              ),
              _buildCompactActionButton(
                Icons.tag,
                AppLocalizations.of(context)!.desktopCommunityComposerTagLabel,
                themeProvider,
                onTap: () => _showAddTagDialog(hub),
              ),
              _buildCompactActionButton(
                Icons.alternate_email_outlined,
                AppLocalizations.of(context)!
                    .desktopCommunityComposerMentionLabel,
                themeProvider,
                onTap: () => _showMentionPicker(hub),
              ),
              // Character count
              Text(
                '$remainingChars',
                style: KubusTextStyles.navMetaLabel.copyWith(
                  fontWeight: FontWeight.w500,
                  color: remainingChars < 0
                      ? Theme.of(context).colorScheme.error
                      : remainingChars < 20
                          ? KubusColorRoles.of(context).warningAction
                          : Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(width: 12),
              // Post button
              ElevatedButton(
                onPressed: !_canSubmitComposer || _isPosting
                    ? null
                    : _submitInlinePost,
                style: ElevatedButton.styleFrom(
                  backgroundColor: themeProvider.accentColor,
                  foregroundColor: onPrimary,
                  disabledBackgroundColor:
                      themeProvider.accentColor.withValues(alpha: 0.4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  minimumSize: const Size(60, 32),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KubusRadius.lg),
                  ),
                ),
                child: _isPosting
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: InlineLoading(tileSize: 4, color: onPrimary),
                      )
                    : Text(
                        AppLocalizations.of(context)!.commonPost,
                        style: KubusTextStyles.navLabel.copyWith(
                          fontWeight: FontWeight.w600,
                          color: onPrimary,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiniChip(
      String label, ThemeProvider themeProvider, VoidCallback onRemove) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: themeProvider.accentColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(KubusRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: KubusTextStyles.navMetaLabel.copyWith(
              color: themeProvider.accentColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child:
                Icon(Icons.close, size: 12, color: themeProvider.accentColor),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactActionButton(
    IconData icon,
    String tooltip,
    ThemeProvider themeProvider, {
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(KubusRadius.sm),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              icon,
              size: 18,
              color: themeProvider.accentColor,
            ),
          ),
        ),
      ),
    );
  }

  void _showAddTagDialog(CommunityHubProvider hub) {
    final controller = TextEditingController();
    showKubusDialog(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return KubusAlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KubusRadius.lg),
          ),
          title: Text(
            l10n.desktopCommunityAddTagDialogTitle,
            style: KubusTextStyles.sectionTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: l10n.desktopCommunityAddTagDialogHint,
              prefixText: '# ',
            ),
            style: KubusTypography.inter(
              color: Theme.of(context).colorScheme.onSurface,
            ),
            cursorColor: Theme.of(context).colorScheme.onSurface,
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) {
                hub.addTag(value.trim());
                Navigator.pop(context);
                _applyState(() {});
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: () {
                if (controller.text.trim().isNotEmpty) {
                  hub.addTag(controller.text.trim());
                  Navigator.pop(context);
                  _applyState(() {});
                }
              },
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              child: Text(l10n.commonAdd),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openUserProfileModal({
    required String userId,
    String? username,
  }) async {
    if (userId.isEmpty) return;
    await UserProfileNavigation.openCommunityOverlay(
      context,
      userId: userId,
      username: username,
    );
  }

  void _openPostDetail(CommunityPost post) {
    // Avoid stacking duplicate instances of the same post detail
    final existingIndex = _paneStack.lastIndexWhere(
      (route) =>
          route.type == _PaneViewType.postDetail && route.post?.id == post.id,
    );
    if (existingIndex != -1 && existingIndex == _paneStack.length - 1) {
      return;
    }
    _applyState(() {
      // Remove any older instance of the same post to keep stack clean
      if (existingIndex != -1) {
        _paneStack.removeAt(existingIndex);
      }
      _paneStack.add(_PaneRoute.post(post));
    });
  }

  void _openPostDetailWithAction(
    CommunityPost post,
    PostDetailInitialAction initialAction,
  ) {
    // Force a new route key when opening with an action, otherwise we may reuse
    // an existing subtree and the initialAction won't run.
    final existingIndex = _paneStack.lastIndexWhere(
      (route) =>
          route.type == _PaneViewType.postDetail && route.post?.id == post.id,
    );
    _applyState(() {
      if (existingIndex != -1) {
        _paneStack.removeAt(existingIndex);
      }
      _paneStack.add(_PaneRoute.post(post, initialAction: initialAction));
    });
  }

  bool _isCurrentUserPost(CommunityPost post) {
    try {
      return Provider.of<ProfileProvider>(context, listen: false)
          .isCurrentAccountActor(
        accountId: post.authorUserId,
        wallet: post.authorWallet,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _showPostOptionsForPost(CommunityPost post) async {
    if (!mounted) return;
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final isOwner = _isCurrentUserPost(post);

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
          for (final tag in _tagFeeds.values) {
            tag.removeBlocked();
          }
        });
        break;
      case CommunityPostOptionsAction.report:
        _openPostDetailWithAction(post, PostDetailInitialAction.report);
        break;
      case CommunityPostOptionsAction.edit:
        _openPostDetailWithAction(post, PostDetailInitialAction.edit);
        break;
      case CommunityPostOptionsAction.delete:
        await _confirmDeleteFeedPost(post);
        break;
    }
  }

  void _removePostFromLocalFeeds(String postId) {
    // Fetched lists can be fixed-length; replace them rather than mutate.
    _discoverPosts = _discoverPosts.where((post) => post.id != postId).toList();
    _followingPosts =
        _followingPosts.where((post) => post.id != postId).toList();
    _paneStack.removeWhere(
      (route) =>
          route.type == _PaneViewType.postDetail && route.post?.id == postId,
    );
    _expandedCommentPostIds.remove(postId);
    _inlineReplyToCommentIds.remove(postId);
    _inlineCommentControllers.remove(postId)?.dispose();
    for (final list in _tagFeeds.values) {
      list.posts.removeWhere((post) => post.id == postId);
    }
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
          final timeline = _tabs[_tabController.index] == 'following'
              ? _following
              : _discover;
          final restartFirstLoad = timeline.loading;
          _applyState(() => _removePostFromLocalFeeds(post.id));
          if (restartFirstLoad) {
            timeline.reset();
            unawaited(_loadActiveFeed());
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
      if (fence.isCurrent) _deleteDialogOpenPostIds.remove(actionKey);
    }
  }
}
