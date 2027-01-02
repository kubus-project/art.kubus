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

  /// A group's own name; for two people the other one. An address is never a
  /// name.
  String _conversationName(Conversation conversation, AppLocalizations l) {
    for (final known in <String?>[
      conversation.title,
      if (!conversation.isGroup) conversation.counterpartProfile?.displayName,
    ]) {
      final name = CreatorDisplayFormat.normalizeDisplayName(known);
      if (name.isNotEmpty) return name;
    }
    return conversation.isGroup
        ? l.messagesFallbackGroupTitle
        : l.collabUnknownSender;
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
                      onPressed: _isPosting
                          ? null
                          : () => addCommunityComposerMedia(
                              context, _composerMedia),
                    ),
                    CommunityComposerMediaAddAction(
                      controller: _composerMedia,
                      glyph: KubusGlyph.video,
                      label: l10n.communityComposerMediaAddVideo,
                      onPressed: _isPosting
                          ? null
                          : () => addCommunityComposerMedia(
                              context, _composerMedia,
                              video: true),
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
                _buildSubjectAttachmentCard(hub),
                _buildLocationAttachmentCard(hub),
              ],
            ),
            media: CommunityComposerMediaTray(
              controller: _composerMedia,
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
    showKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.desktopCommunityAddTagDialogTitle,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext)!;
        void addTag() {
          final value = controller.text.trim();
          if (value.isEmpty) return;
          hub.addTag(value);
          _applyState(() {});
          Navigator.of(sheetContext).pop();
        }

        return KubusDisposedWithSheet(
          onDispose: controller.dispose,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.desktopCommunityAddTagDialogHint,
                  prefixText: '# ',
                ),
                style: KubusFamilyType.of(sheetContext).body,
                onSubmitted: (_) => addTag(),
              ),
              const SizedBox(height: KubusSpace.s21),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: KubusSpace.s13,
                runSpacing: KubusSpace.s8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: Text(l10n.commonCancel),
                  ),
                  TextButton(
                    onPressed: addTag,
                    child: Text(l10n.commonAdd),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showTagSearch(CommunityHubProvider hub) async {
    final fence = CommunitySessionFence(hub);
    final controller = TextEditingController();
    final backend = _backendApi;
    List<Map<String, dynamic>> results = <Map<String, dynamic>>[];
    List<Map<String, dynamic>> suggestions = <Map<String, dynamic>>[];
    var isLoading = false;
    var suggestionsRequested = false;
    var showSuggestions = true;
    var searchFailed = false;
    var requestGeneration = 0;
    final selected = await showKubusSheet<String>(
      context: context,
      title: AppLocalizations.of(context)!.communitySearchSheetHintTags,
      builder: (sheetContext) => KubusDisposedWithSheet(
        onDispose: controller.dispose,
        child: StatefulBuilder(
          builder: (context, setSheetState) {
            final l10n = AppLocalizations.of(context)!;
            final type = KubusFamilyType.of(context);

            bool requestIsCurrent(int generation) =>
                context.mounted &&
                sheetContext.mounted &&
                kubusRouteIsOpen(sheetContext) &&
                fence.isCurrent &&
                generation == requestGeneration;

            Future<void> loadSuggestions() async {
              final generation = ++requestGeneration;
              setSheetState(() {
                isLoading = true;
                searchFailed = false;
                showSuggestions = true;
              });
              try {
                final trending = await backend.getTrendingSearches(
                  limit: 15,
                  throwOnFailure: true,
                );
                if (!requestIsCurrent(generation)) return;
                setSheetState(() {
                  suggestions = trending
                      .map((item) {
                        final count = item['count'] ??
                            item['search_count'] ??
                            item['post_count'] ??
                            item['frequency'];
                        return <String, dynamic>{
                          'tag': item['term'] ??
                              item['tag'] ??
                              item['query'] ??
                              '',
                          if (count != null) 'count': count,
                        };
                      })
                      .where((item) => item['tag'].toString().isNotEmpty)
                      .toList();
                  suggestionsRequested = true;
                  isLoading = false;
                });
              } catch (error) {
                if (kDebugMode) {
                  debugPrint(
                    'DesktopCommunity: tag suggestions failed: $error',
                  );
                }
                if (!requestIsCurrent(generation)) return;
                setSheetState(() {
                  suggestionsRequested = true;
                  searchFailed = true;
                  isLoading = false;
                });
              }
            }

            Future<void> search(String value) async {
              final query = value.trim();
              if (query.isEmpty) {
                ++requestGeneration;
                setSheetState(() {
                  results = <Map<String, dynamic>>[];
                  searchFailed = false;
                  showSuggestions = true;
                  isLoading = false;
                });
                if (suggestions.isEmpty) {
                  await loadSuggestions();
                }
                return;
              }

              final generation = ++requestGeneration;
              setSheetState(() {
                isLoading = true;
                searchFailed = false;
                showSuggestions = false;
              });
              try {
                final response = await backend.search(
                  query: query,
                  type: 'tags',
                  limit: 12,
                );
                if (!requestIsCurrent(generation)) return;
                final rows = communitySearchRows(response, 'tags');
                final unavailable = response['success'] != true ||
                    (rows.isEmpty &&
                        communitySearchKindDegraded(response, 'tags'));
                setSheetState(() {
                  results = rows
                      .map((row) => <String, dynamic>{
                            ...row,
                            'tag':
                                row['tag'] ?? row['name'] ?? row['value'] ?? '',
                          })
                      .where(
                        (row) => row['tag'].toString().trim().isNotEmpty,
                      )
                      .toList();
                  searchFailed = unavailable;
                  isLoading = false;
                });
              } catch (error) {
                if (kDebugMode) {
                  debugPrint('DesktopCommunity: tag search failed: $error');
                }
                if (!requestIsCurrent(generation)) return;
                setSheetState(() {
                  results = <Map<String, dynamic>>[];
                  searchFailed = true;
                  isLoading = false;
                });
              }
            }

            if (!suggestionsRequested && !isLoading) {
              suggestionsRequested = true;
              Future<void>.microtask(() => loadSuggestions());
            }

            void choose(String tag) {
              if (!fence.isCurrent || !kubusRouteIsOpen(sheetContext)) return;
              Navigator.of(sheetContext).pop(tag);
            }

            Widget tagRow(Map<String, dynamic> result) {
              final tag = (result['tag'] ?? '').toString().trim();
              final rawCount = result['count'] ?? result['search_count'];
              final count = rawCount is num
                  ? rawCount
                  : rawCount == null
                      ? null
                      : num.tryParse(rawCount.toString());
              return CommunitySearchRow(
                title: KubusFamilyBrandText('#$tag', style: type.rowTitle),
                subtitle: count != null && count > 0
                    ? l10n.communitySearchTagUses(count)
                    : null,
                onTap: () => choose(tag),
              );
            }

            final query = controller.text.trim();
            final cleanTag = query.replaceFirst(RegExp(r'^#'), '').trim();
            final hasCustomResult = cleanTag.isNotEmpty &&
                results.any(
                  (result) =>
                      result['tag']
                          .toString()
                          .replaceFirst(RegExp(r'^#'), '')
                          .toLowerCase() ==
                      cleanTag.toLowerCase(),
                );
            final Widget state = isLoading
                ? const InlineLoading.square(size: 24, tileSize: 4)
                : searchFailed
                    ? KubusProblemLine(
                        l10n.commonDidNotLoad,
                        retryLabel: l10n.commonRetry,
                        onRetry: () => unawaited(
                          query.isEmpty ? loadSuggestions() : search(query),
                        ),
                      )
                    : showSuggestions && suggestions.isNotEmpty
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.communityPopularTagsTitle,
                                style: type.small.copyWith(
                                  color: KubusFamilyColors.of(context).ink,
                                ),
                              ),
                              const SizedBox(height: KubusSpace.s8),
                              for (final suggestion in suggestions)
                                tagRow(suggestion),
                            ],
                          )
                        : query.isNotEmpty
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (results.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: KubusSpace.s8,
                                      ),
                                      child: Text(
                                        l10n.communitySearchEmptyNoResults,
                                        style: type.small.copyWith(
                                          color:
                                              KubusFamilyColors.of(context).ink,
                                        ),
                                      ),
                                    ),
                                  if (!hasCustomResult)
                                    CommunitySearchRow(
                                      title: KubusFamilyBrandText(
                                        '#$cleanTag',
                                        style: type.rowTitle,
                                      ),
                                      subtitle: l10n.communitySearchAddNewTag,
                                      onTap: () => choose(cleanTag),
                                    ),
                                  for (final result in results) tagRow(result),
                                ],
                              )
                            : Text(
                                l10n.communitySearchEmptyStartTyping,
                                style: type.small.copyWith(
                                  color: KubusFamilyColors.of(context).ink,
                                ),
                              );

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  style: type.body,
                  decoration: InputDecoration(
                    hintText: l10n.communitySearchSheetHintTags,
                    prefixIcon: const Padding(
                      padding:
                          EdgeInsetsDirectional.only(start: KubusSpace.s13),
                      child: KubusIcon(KubusGlyph.search, size: 20),
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    suffixIcon: controller.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l10n.commonClear,
                            onPressed: () {
                              controller.clear();
                              ++requestGeneration;
                              setSheetState(() {
                                results = <Map<String, dynamic>>[];
                                searchFailed = false;
                                showSuggestions = true;
                                isLoading = false;
                              });
                              if (suggestions.isEmpty) {
                                unawaited(loadSuggestions());
                              }
                            },
                            icon: const KubusIcon(KubusGlyph.close, size: 18),
                          ),
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                  onChanged: (value) => unawaited(search(value)),
                  onSubmitted: (value) => unawaited(search(value)),
                ),
                const SizedBox(height: KubusSpace.s13),
                state,
              ],
            );
          },
        ),
      ),
    );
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

  void _openPostDetail(CommunityPost post,
      {CommunityPostMediaSelection? media}) {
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
      _paneStack.add(_PaneRoute.post(post, media: media));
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
          } catch (_) {
            // The server deletion is confirmed; the community refresh follows.
          }
          _appRefreshProvider?.triggerCommunity();
        },
      );
    } finally {
      if (fence.isCurrent) _deleteDialogOpenPostIds.remove(actionKey);
    }
  }
}
