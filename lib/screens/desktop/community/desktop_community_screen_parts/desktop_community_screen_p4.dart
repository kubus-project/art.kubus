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
      _composerFailureMessage = null;
      _isComposerExpanded = true;
      if (_feedScroll.hasClients) _feedScroll.jumpTo(0);
    });
  }

  Widget _buildExpandedComposer(
    CommunityHubProvider hub,
  ) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(
          height: 1,
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.1),
        ),
        Padding(
          padding: const EdgeInsets.all(KubusSpace.s21),
          child: CommunityComposerFormBody(
            target: _buildGroupAttachmentCard(hub),
            textField: CommunityComposerTextField(
              label: l10n.communityComposerTextLabel,
              hint: l10n.desktopCommunityComposerPromptHint,
              controller: _composeController,
              maxLines: 4,
              onChanged: (_) => _applyState(() {}),
              counter: CommunityComposerCharacterCounter(
                controller: _composeController,
                alwaysVisible: true,
              ),
            ),
            attachments: Column(
              key: const Key('desktop-inline-attachments'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CommunityComposerAddActions(
                  children: [
                    CommunityComposerMediaAddAction(
                      controller: _composerMedia,
                      glyph: KubusGlyph.camera,
                      label: l10n.communityComposerMediaAddPhotos,
                      onPressed: _isPosting ? null : _pickPhotos,
                    ),
                    CommunityComposerMediaAddAction(
                      controller: _composerMedia,
                      glyph: KubusGlyph.video,
                      label: l10n.communityComposerMediaAddVideo,
                      onPressed: _isPosting ? null : _pickVideo,
                    ),
                    CommunityComposerAddAction(
                      glyph: KubusGlyph.link,
                      label: l10n.communitySubjectSelectPrompt,
                      onPressed: _isPosting ? null : () => _pickSubject(hub),
                    ),
                    CommunityComposerAddAction(
                      glyph: KubusGlyph.locate,
                      label: l10n.desktopCommunityComposerAddLocationTooltip,
                      onPressed: _isPosting ? null : _pickLocation,
                    ),
                  ],
                ),
                _buildSubjectAttachmentCard(hub, showLink: false),
                _buildLocationAttachmentCard(hub),
              ],
            ),
            media: CommunityComposerMediaTray(
              controller: _composerMedia,
              showFailure: false,
            ),
            category: _buildCategorySelector(),
            metadata: _buildTagMentionRow(),
            failure: _composerFailureMessage == null
                ? null
                : KubusProblemLine(
                    _composerFailureMessage!,
                    retryLabel: l10n.commonRetry,
                    onRetry: _isPosting ? null : _retryProfileThenInlinePost,
                  ),
            action: CommunityComposerSubmitAction(
              label: l10n.communityComposerSubmitPostButton,
              isLoading: _isPosting,
              width: 208,
              onPressed:
                  !_canSubmitComposer || _isPosting ? null : _submitInlinePost,
            ),
          ),
        ),
      ],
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
              child: Text(l10n.commonAdd),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showTagSearch(CommunityHubProvider hub) async {
    final fence = CommunitySessionFence(hub);
    final controller = TextEditingController();
    List<String> results = <String>[];
    bool isLoading = false;
    String? errorMessage;

    String? selected;
    try {
      selected = await showKubusDialog<String>(
        context: context,
        builder: (dialogContext) {
          final l10n = AppLocalizations.of(dialogContext)!;
          return StatefulBuilder(
            builder: (context, setDialogState) {
              Future<void> search() async {
                final query = controller.text.trim();
                if (query.isEmpty) return;
                setDialogState(() {
                  isLoading = true;
                  errorMessage = null;
                  results = <String>[];
                });
                try {
                  final response = await _backendApi.search(
                    query: query,
                    type: 'tags',
                    limit: 12,
                  );
                  if (!context.mounted) return;
                  final root = response['results'] ?? response['data'];
                  final dynamic entries = root is Map
                      ? root['tags'] ?? root['results'] ?? root['items']
                      : root;
                  final found = <String>[];
                  if (entries is List) {
                    for (final entry in entries) {
                      final raw = entry is String
                          ? entry
                          : entry is Map
                              ? entry['tag'] ?? entry['name'] ?? entry['value']
                              : null;
                      final value = raw?.toString().trim() ?? '';
                      if (value.isNotEmpty && !found.contains(value)) {
                        found.add(value);
                      }
                    }
                  }
                  setDialogState(() {
                    results = found;
                    isLoading = false;
                    errorMessage = response['success'] == false
                        ? l10n.desktopCommunitySearchFailedTryAgain
                        : null;
                  });
                } catch (_) {
                  if (!context.mounted) return;
                  setDialogState(() {
                    isLoading = false;
                    results = <String>[];
                    errorMessage = l10n.desktopCommunitySearchFailedTryAgain;
                  });
                }
              }

              return KubusAlertDialog(
                title: Text(l10n.communityPopularTagsTitle),
                content: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: controller,
                        autofocus: true,
                        style: KubusFamilyType.of(context).body,
                        decoration: InputDecoration(
                          hintText: l10n.desktopCommunityAddTagDialogHint,
                        ),
                        onChanged: (_) => setDialogState(() {}),
                        onSubmitted: (_) => unawaited(search()),
                      ),
                      if (isLoading)
                        Padding(
                          padding: const EdgeInsets.only(top: KubusSpace.s13),
                          child: InlineLoading.square(
                            size: 32,
                            tileSize: 5,
                            color: KubusFamilyColors.of(context).active,
                          ),
                        ),
                      if (errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(top: KubusSpace.s13),
                          child: Text(
                            errorMessage!,
                            style: KubusFamilyType.of(context).body,
                          ),
                        ),
                      if (!isLoading &&
                          errorMessage == null &&
                          results.isEmpty &&
                          controller.text.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: KubusSpace.s13),
                          child: Text(
                            l10n.desktopCommunitySearchNoResults,
                            style: KubusFamilyType.of(context).body,
                          ),
                        ),
                      for (final tag in results)
                        TextButton(
                          onPressed: () => Navigator.pop(context, tag),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            alignment: AlignmentDirectional.centerStart,
                          ),
                          child: Text(
                            '#$tag',
                            style: KubusFamilyType.of(context).body,
                          ),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n.commonCancel),
                  ),
                  TextButton(
                    onPressed: controller.text.trim().isEmpty
                        ? null
                        : () => Navigator.pop(context, controller.text.trim()),
                    child: Text(l10n.commonAdd),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      controller.dispose();
    }
    if (!mounted || !fence.isCurrent || selected == null || selected.isEmpty) {
      return;
    }
    hub.addTag(selected);
    _applyState(() {});
  }

  Future<void> _openUserProfile({
    required String userId,
    String? username,
  }) async {
    if (userId.isEmpty) return;
    await UserProfileNavigation.open(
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
