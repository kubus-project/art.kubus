part of '../desktop_community_screen.dart';

// Extracted from desktop_community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopCommunityScreenStatePart3 on _DesktopCommunityScreenState {
  Widget _buildPostCard(CommunityPost post, ThemeProvider themeProvider) {
    final commentsExpanded = _expandedCommentPostIds.contains(post.id);
    return CommunityPostCard(
      post: post,
      accentColor: KubusFamilyColors.of(context).active,
      onOpenPostDetail: _openPostDetail,
      onOpenProfileIdentity: (identity) =>
          openProfileIdentity(context, identity),
      onToggleLike: () => _togglePostLike(post),
      onOpenComments: () => _toggleInlineComments(post),
      onRepost: () => _handleRepostTap(post),
      onShare: () => _showShareDialog(post),
      onToggleBookmark: () => _toggleBookmark(post),
      onMoreOptions: () => _showPostOptionsForPost(post),
      onShowLikes: () => _showPostLikes(post.id),
      onShowReposts: () => _viewRepostsList(post),
      onTagTap: (tag) => unawaited(_openTagFeed(tag)),
      onMentionTap: (mention) => unawaited(
        _openUserProfile(
          userId: mention,
          username: mention,
        ),
      ),
      onOpenLocation: _openLocationOnMap,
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

  /// Every copy of the post in the feed's lists, once each.
  Iterable<CommunityPost> _feedCopiesOf(String postId) sync* {
    final seen = Set<CommunityPost>.identity();
    for (final list in <List<CommunityPost>>[
      _followingPosts,
      _discoverPosts,
    ]) {
      for (final post in list) {
        if (post.id == postId && seen.add(post)) yield post;
      }
    }
  }

  /// Shows a like the continuation confirmed for a post in this feed. Every
  /// copy of the post in the feed's lists is updated; nothing is reloaded.
  void _applySettledPostLike(String postId, PostLikeSnapshot snapshot) {
    if (!mounted) return;
    final interactions =
        Provider.of<CommunityInteractionsProvider>(context, listen: false);
    _applyState(() {
      for (final post in _feedCopiesOf(postId)) {
        applyConfirmedPostLike(post, snapshot);
        interactions.applyServerPostState(post);
      }
    });
  }

  /// A confirmed like on a post in this feed is in flight: the card shows it
  /// liked at once instead of after the server answers.
  void _applyStartedPostLike(String postId) {
    if (!mounted) return;
    final interactions =
        Provider.of<CommunityInteractionsProvider>(context, listen: false);
    _applyState(() {
      for (final post in _feedCopiesOf(postId)) {
        applyOptimisticPostLike(post);
        interactions.applyServerPostState(post);
      }
    });
  }

  /// The like attempt ended without a confirmed like: the card shows the
  /// server's state, not the optimistic one.
  void _applyEndedPostLike(String postId) {
    if (!mounted) return;
    final interactions =
        Provider.of<CommunityInteractionsProvider>(context, listen: false);
    final copies = _feedCopiesOf(postId).toList(growable: false);
    if (copies.isEmpty) return;
    unawaited(interactions.refreshPostStates(copies, force: true).then((_) {
      if (mounted) _applyState(() {});
    }));
  }

  Future<void> _togglePostLike(CommunityPost post) async {
    // A confirmed like on this post is still in flight: a tap now would take it
    // back while the server is recording it.
    if (_likeSettlements.isInFlight(post.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final pending = readPendingActionsOrNull(context);
    final interactions = context.read<CommunityInteractionsProvider>();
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
    if (!authenticated || !mounted || !fence.isCurrent) return;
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
      await CommunityPostSaveController.toggle(context, post);
      if (!mounted || !fence.isCurrent) return;
      _applyState(() {});
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(post.isBookmarked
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
    final l10n = AppLocalizations.of(context)!;
    final controller = _inlineCommentControllers.putIfAbsent(
      post.id,
      () => TextEditingController(),
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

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
        sourceScreen: 'desktop_community_feed',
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
          debugPrint('DesktopCommunityScreen: inline comment failed: $e');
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

    Widget buildComment(Comment comment, {required int depth}) {
      final isReply = depth > 0;
      final leftInset = (depth * 22.0).clamp(0.0, 44.0);
      return Padding(
        padding: EdgeInsets.only(left: leftInset, bottom: KubusSpacing.sm),
        child: LiquidGlassCard(
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.all(KubusSpacing.sm),
          borderRadius: BorderRadius.circular(KubusRadius.md),
          backgroundColor:
              scheme.surface.withValues(alpha: isReply ? 0.08 : 0.12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ProfileIdentitySummary(
                      identity: comment.authorIdentityData,
                      avatarRadius: isReply ? 12 : 14,
                      allowFabricatedFallback: true,
                      fetchMissingAvatar: false,
                      onTap: () => openProfileIdentity(
                        context,
                        comment.authorIdentityData,
                      ),
                      titleStyle: KubusTextStyles.actionTileTitle.copyWith(
                        fontSize: isReply ? 12 : 13,
                        color: scheme.onSurface,
                      ),
                      subtitleStyle: KubusTextStyles.sectionSubtitle.copyWith(
                        fontSize: isReply ? 11 : 12,
                        color: scheme.onSurface.withValues(alpha: 0.62),
                      ),
                    ),
                    const SizedBox(height: KubusSpacing.xxs),
                    KubusFamilyBrandText(
                      comment.content,
                      style: KubusTextStyles.sectionSubtitle.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.82),
                      ),
                    ),
                    const SizedBox(height: KubusSpacing.xs),
                    Row(
                      children: [
                        Tooltip(
                          message: comment.isLiked
                              ? l10n.commentUnlikeTooltip
                              : l10n.commentLikeTooltip,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(KubusRadius.sm),
                            onTap: () async {
                              final interactions =
                                  context.read<CommunityInteractionsProvider>();
                              final fence = CommunitySessionFence(interactions);
                              try {
                                await interactions.toggleCommentLike(
                                  postId: post.id,
                                  comment: comment,
                                );
                                if (mounted && fence.isCurrent) {
                                  _applyState(() {});
                                }
                              } catch (_) {
                                if (!mounted || !fence.isCurrent) return;
                                ScaffoldMessenger.of(context).showKubusSnackBar(
                                  SnackBar(
                                    content: Text(l10n
                                        .postDetailUpdateCommentLikeFailedToast),
                                  ),
                                );
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: KubusSpacing.xs,
                                vertical: KubusSpacing.xxs,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    comment.isLiked
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    size: 15,
                                    color: comment.isLiked
                                        ? KubusColorRoles.of(context).likeAction
                                        : scheme.onSurface
                                            .withValues(alpha: 0.56),
                                  ),
                                  const SizedBox(width: KubusSpacing.xs),
                                  Text(
                                    '${comment.likeCount}',
                                    style:
                                        KubusTextStyles.compactBadge.copyWith(
                                      color: scheme.onSurface
                                          .withValues(alpha: 0.66),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: KubusSpacing.sm),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: KubusSpacing.sm,
                            ),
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
                          child: Text(l10n.commonReply),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Divider(color: scheme.outline.withValues(alpha: 0.18)),
            if (comments.isEmpty &&
                (loading ||
                    (error == null &&
                        !commentsProvider.hasLoadedComments(post.id))))
              const Padding(
                padding: EdgeInsets.symmetric(vertical: KubusSpacing.md),
                child: Center(child: InlineLoading(width: 40, height: 40)),
              )
            else if (error != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                child: Text(
                  l10n.commonDidNotLoad,
                  style: KubusTextStyles.sectionSubtitle.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
              TextButton(
                  onPressed: () =>
                      commentsProvider.loadComments(post.id, force: true),
                  child: Text(l10n.commonRetry)),
            ] else if (comments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                child: Text(
                  l10n.postDetailNoCommentsDescription,
                  style: KubusTextStyles.sectionSubtitle.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.62),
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
                    child: Text(
                      l10n.communityReplyingToCommentLabel,
                      style: KubusTextStyles.compactBadge.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.62),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _applyState(() {
                        _inlineReplyToCommentIds.remove(post.id);
                        controller.clear();
                      });
                    },
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ],
            const SizedBox(height: KubusSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => submitInlineComment(),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.postDetailWriteCommentHint,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(KubusRadius.md),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: KubusSpacing.sm),
                KubusIconActionButton(
                  tooltip: l10n.commonSend,
                  onPressed: submitInlineComment,
                  icon: Icons.send_rounded,
                ),
              ],
            ),
          ],
        );
      },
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
    await showKubusDialog(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        Widget optionTile({
          required IconData icon,
          required String label,
          Color? iconColor,
          required Future<void> Function() onTap,
        }) {
          final scheme = Theme.of(dialogContext).colorScheme;
          return LiquidGlassPanel(
            padding: EdgeInsets.zero,
            margin: EdgeInsets.zero,
            showBorder: false,
            borderRadius: BorderRadius.circular(KubusRadius.md),
            backgroundColor: scheme.surface.withValues(alpha: 0.06),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(KubusRadius.md),
                onTap: () async {
                  Navigator.of(dialogContext).pop();
                  await onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpacing.lg,
                    vertical: KubusSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Icon(icon,
                          size: 18, color: iconColor ?? scheme.onSurface),
                      const SizedBox(width: KubusSpacing.md),
                      Expanded(
                        child: Text(
                          label,
                          style: KubusTextStyles.navLabel.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return KubusAlertDialog(
          title: Text(l10n.postDetailSharePostTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              optionTile(
                icon: Icons.repeat,
                label: l10n.communityQuickRepostAction,
                onTap: () => _createRepost(post, fence: fence),
              ),
              const SizedBox(height: KubusSpacing.md),
              optionTile(
                icon: Icons.edit_note,
                label: l10n.communityRepostWithCommentAction,
                onTap: () => _showQuoteRepostDialog(post, fence),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showQuoteRepostDialog(
    CommunityPost post,
    CommunitySessionFence fence,
  ) async {
    final controller = TextEditingController();
    bool isSubmitting = false;
    String? failure;

    await showKubusDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        return KubusAccountBound(
          enabled: true,
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              Future<void> submit() async {
                if (isSubmitting || !fence.isCurrent) return;
                if (context.read<ProfileProvider>().currentUser == null) {
                  setDialogState(() {
                    failure = l10n.commonDidNotLoad;
                  });
                  return;
                }
                setDialogState(() {
                  isSubmitting = true;
                  failure = null;
                });
                final success = await _createRepost(
                  post,
                  fence: fence,
                  comment: controller.text.trim(),
                  showFailureToast: false,
                );
                if (!mounted || !fence.isCurrent) return;
                if (!dialogContext.mounted ||
                    !kubusRouteIsOpen(dialogContext)) {
                  // Left after the hold ran out: a failure is still said.
                  if (!success) {
                    ScaffoldMessenger.of(this.context).showKubusSnackBar(
                      SnackBar(content: Text(l10n.postDetailRepostFailedToast)),
                    );
                  }
                  return;
                }
                if (success) {
                  closeKubusRoute(dialogContext);
                } else {
                  setDialogState(() {
                    isSubmitting = false;
                    failure = l10n.communityComposerSendFailedInline;
                  });
                }
              }

              Future<void> requestLeaveRepost() async {
                if (isSubmitting || !fence.isCurrent) return;
                if (controller.text.trim().isNotEmpty) {
                  final discard =
                      await confirmCommunityComposerLeave(dialogContext);
                  if (!discard || !dialogContext.mounted || !fence.isCurrent) {
                    return;
                  }
                }
                if (dialogContext.mounted && fence.isCurrent) {
                  closeKubusRoute(dialogContext);
                }
              }

              Future<void> retryProfileAndSubmit() async {
                final profile = context.read<ProfileProvider>();
                if (profile.currentUser == null) {
                  try {
                    await profile.loadAuthenticatedProfile();
                  } catch (_) {
                    // The form's retry line owns the profile read failure.
                  }
                }
                if (!mounted || !fence.isCurrent || !dialogContext.mounted) {
                  return;
                }
                if (profile.currentUser == null) {
                  setDialogState(() {
                    failure = l10n.commonDidNotLoad;
                  });
                  return;
                }
                await submit();
              }

              return KubusSendHold(
                busy: isSubmitting,
                builder: (context, held) => PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, result) {
                    if (!didPop && !held) {
                      unawaited(requestLeaveRepost());
                    }
                  },
                  child: KubusAlertDialog(
                    title: Text(l10n.communityRepostWithCommentAction),
                    content: SizedBox(
                      width: 520,
                      child: SingleChildScrollView(
                        child: CommunityComposerFormBody(
                          textField: CommunityComposerTextField(
                            label: l10n.communityRepostWithCommentAction,
                            hint: l10n.communityRepostWithCommentHint,
                            controller: controller,
                            enabled: !isSubmitting,
                            maxLines: 3,
                          ),
                          attachments: _buildRepostPreview(post),
                          failure: failure == null
                              ? null
                              : KubusProblemLine(
                                  failure!,
                                  retryLabel: l10n.commonRetry,
                                  onRetry: isSubmitting
                                      ? null
                                      : () =>
                                          unawaited(retryProfileAndSubmit()),
                                ),
                          action: CommunityComposerSubmitAction(
                            label: l10n.communityRepostButtonLabel,
                            isLoading: isSubmitting,
                            width: 208,
                            onPressed:
                                isSubmitting ? null : () => unawaited(submit()),
                          ),
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: held ? null : () => requestLeaveRepost(),
                        child: Text(AppLocalizations.of(context)!.commonCancel),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
    controller.dispose();
  }

  Future<bool> _createRepost(
    CommunityPost post, {
    required CommunitySessionFence fence,
    String? comment,
    bool showFailureToast = true,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    if (!fence.isCurrent) return false;
    try {
      final createdRepost =
          await context.read<CommunityInteractionsProvider>().createRepost(
                originalPost: post,
                content: comment != null && comment.trim().isNotEmpty
                    ? comment.trim()
                    : null,
              );
      if (!mounted || !fence.isCurrent) return false;
      _applyState(() {
        _discoverPosts = _prependUniquePost(_discoverPosts, createdRepost);
        _followingPosts = _prependUniquePost(_followingPosts, createdRepost);
      });
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(comment != null && comment.trim().isNotEmpty
              ? l10n.communityRepostedWithCommentToast
              : l10n.communityRepostedToast),
        ),
      );
      return true;
    } catch (e) {
      if (!fence.isCurrent || e is CommunitySessionChanged) return false;
      if (!mounted) return false;
      if (showFailureToast) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.postDetailRepostFailedToast)),
        );
      }
      return false;
    }
  }

  Widget _buildRepostPreview(CommunityPost post) {
    final scheme = Theme.of(context).colorScheme;
    final originalPost = post.originalPost;
    final displayPost = originalPost ?? post;

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(KubusSpacing.sm + KubusSpacing.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: ProfileIdentitySummary(
                  identity: displayPost.authorIdentityData,
                  avatarRadius: 14,
                  allowFabricatedFallback: true,
                  fetchMissingAvatar: false,
                  onTap: () => openProfileIdentity(
                    context,
                    displayPost.authorIdentityData,
                  ),
                  titleStyle: KubusTextStyles.actionTileTitle.copyWith(
                    color: scheme.onSurface,
                  ),
                  subtitleStyle: KubusTextStyles.navMetaLabel.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          KubusFamilyBrandText(
            displayPost.content,
            style: KubusTextStyles.detailBody.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.8),
              height: 1.4,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _openLocationOnMap(CommunityLocation location) {
    final target = communityLocationToLatLng(location);
    if (target == null) return;
    MapNavigation.open(context, center: target, zoom: 15);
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
      phonePageOwnsIsland: true,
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
    final shouldUnrepost = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) {
        bool selectionMade = false;
        Widget optionTile({
          required IconData icon,
          required String label,
          Color? iconColor,
          TextStyle? textStyle,
          required bool result,
        }) {
          final scheme = Theme.of(dialogContext).colorScheme;
          return LiquidGlassPanel(
            padding: EdgeInsets.zero,
            margin: EdgeInsets.zero,
            showBorder: false,
            borderRadius: BorderRadius.circular(KubusRadius.md),
            backgroundColor: scheme.surface.withValues(alpha: 0.06),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(KubusRadius.md),
                onTap: () {
                  if (selectionMade) return;
                  selectionMade = true;
                  Navigator.of(dialogContext).pop(result);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpacing.lg,
                    vertical: KubusSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Icon(icon,
                          size: 18, color: iconColor ?? scheme.onSurface),
                      const SizedBox(width: KubusSpacing.md),
                      Expanded(
                        child: Text(
                          label,
                          style: textStyle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final scheme = Theme.of(dialogContext).colorScheme;

        return KubusAlertDialog(
          title: Text(l10n.communityUnrepostTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              optionTile(
                icon: Icons.delete_outline,
                label: l10n.communityUnrepostAction,
                iconColor: KubusColorRoles.of(context).destructive,
                textStyle: KubusTextStyles.navLabel
                    .copyWith(color: KubusColorRoles.of(context).destructive),
                result: true,
              ),
              const SizedBox(height: KubusSpacing.md),
              optionTile(
                icon: Icons.cancel,
                label: l10n.commonCancel,
                iconColor: scheme.onSurface.withValues(alpha: 0.65),
                result: false,
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || !fence.isCurrent || shouldUnrepost != true) return;
    await _unrepostPost(post);
  }

  Future<void> _unrepostPost(CommunityPost post) async {
    if (!mounted) return;
    final interactions = context.read<CommunityInteractionsProvider>();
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
        title: Text(
          l10n.communityUnrepostTitle,
          style: KubusTextStyles.sectionTitle,
        ),
        content: Text(
          l10n.communityUnrepostConfirmBody,
          style: KubusTextStyles.sectionSubtitle,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.commonCancel, style: KubusTextStyles.navLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
              foregroundColor: KubusColorRoles.of(dialogContext).destructive,
            ),
            child: Text(
              l10n.communityUnrepostAction,
              style: KubusTextStyles.navLabel.copyWith(
                color: KubusColorRoles.of(dialogContext).destructive,
              ),
            ),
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

      if (!mounted || !fence.isCurrent) return;
      _applyState(() => _removePostFromLocalFeeds(post.id));
      try {
        final hub = Provider.of<CommunityHubProvider>(context, listen: false);
        if (post.groupId != null) {
          hub.removeGroupPost(post.groupId!, post.id);
        }
        hub.removeArtFeedPost(post.id);
      } catch (_) {}
      _appRefreshProvider?.triggerCommunity();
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

  void _showPostLikes(String postId) {
    final l10n = AppLocalizations.of(context)!;
    _showLikesDialog(
      title: l10n.communityPostLikesTitle,
      loader: () => BackendApiService().getPostLikes(postId),
    );
  }

  void _showLikesDialog({
    required String title,
    required Future<List<CommunityLikeUser>> Function() loader,
  }) {
    final l10n = AppLocalizations.of(context)!;
    showCommunityLikesSheet(
      context: context,
      title: title,
      loader: loader,
      formatTimeAgo: (likedAt) => _formatTimeAgo(likedAt),
      errorMessage: l10n.postDetailLoadLikesFailedMessage,
      unnamedUserLabel: l10n.commonUnnamed,
      isScrollControlled: true,
    );
  }

  void _viewRepostsList(CommunityPost post) {
    if (!mounted) return;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    // Subscribe when the sheet mounts so even an immediate failure is handled.
    Future<List<Map<String, dynamic>>>? repostsRequest;

    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KubusRadius.xl),
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.communityRepostedByTitle,
                    style: KubusTextStyles.sectionTitle
                        .copyWith(color: theme.colorScheme.onSurface),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: repostsRequest ??=
                    BackendApiService().getPostReposts(postId: post.id),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: InlineLoading(width: 40, height: 40));
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        l10n.communityRepostsLoadFailedMessage,
                        style: KubusTextStyles.sectionSubtitle,
                      ),
                    );
                  }
                  final reposts = snapshot.data ?? [];
                  if (reposts.isEmpty) {
                    return Center(
                      child: EmptyStateCard(
                        icon: Icons.repeat,
                        title: l10n.communityNoRepostsTitle,
                        description: l10n.communityNoRepostsDescription,
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: reposts.length,
                    itemBuilder: (ctx, idx) {
                      final repost = reposts[idx];
                      final user = repost['user'] as Map<String, dynamic>?;
                      final wallet = WalletUtils.coalesce(
                        walletAddress: user?['walletAddress']?.toString(),
                        wallet: user?['wallet_address']?.toString() ??
                            user?['wallet']?.toString(),
                        userId: user?['id']?.toString(),
                        fallback: '',
                      );
                      final comment = repost['repostComment'] as String?;
                      final createdAt =
                          DateTime.tryParse(repost['createdAt'] ?? '');
                      final identity = communityRepostIdentityDataFromPayload(
                        user,
                        fallbackLabel: wallet.isNotEmpty
                            ? maskWallet(wallet)
                            : l10n.commonUnknown,
                      );
                      final subtitle = identity.handle ??
                          (wallet.isNotEmpty ? maskWallet(wallet) : null);

                      return ListTile(
                        onTap: () => openProfileIdentity(context, identity),
                        leading: KubusIdentityAvatar.fromIdentity(
                          identity,
                          radius: 20,
                          allowFabricatedFallback: false,
                        ),
                        title: Text(
                          identity.label,
                          style: KubusTextStyles.sectionTitle,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (subtitle != null)
                              Text(
                                subtitle,
                                style: KubusTextStyles.navMetaLabel,
                              ),
                            if (comment != null && comment.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                comment,
                                style: KubusTextStyles.navMetaLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                        trailing: createdAt != null
                            ? Text(
                                _formatTimeAgo(createdAt),
                                style: KubusTextStyles.compactBadge.copyWith(
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                ),
                              )
                            : null,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<CommunityPost> _prependUniquePost(
      List<CommunityPost> source, CommunityPost post) {
    final filtered =
        source.where((existing) => existing.id != post.id).toList();
    return [post, ...filtered];
  }
}
