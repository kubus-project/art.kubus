part of '../community_screen.dart';

// Extracted from community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _CommunityScreenStatePart3 on _CommunityScreenState {
  /// Guests meet the contextual account surface *before* the composer opens,
  /// instead of drafting a post that can only fail on submit. When they go on
  /// to sign in, the requested surface is remembered and reopened by
  /// `CommunityComposeIntentResumer` once the account exists.
  Future<bool> _ensureCanCompose(
    CommunityComposeIntent intent, {
    String? actionLabel,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    final allowed = await ensureCommunityComposeAccess(
      context,
      intent: intent,
      actionLabel: actionLabel ?? l10n.communityComposeAuthAction,
      sourceScreen: 'community_screen',
    );
    return allowed && mounted && fence.isCurrent;
  }

  Future<void> _openComposeIntent(CommunityComposeIntent intent) {
    switch (intent) {
      case CommunityComposeIntent.post:
        return _handleFeedFabPressed();
      case CommunityComposeIntent.groupPost:
        return _handleGroupFabPressed();
      case CommunityComposeIntent.artDrop:
        return _handleArtFabPressed();
      case CommunityComposeIntent.review:
        return _handleReviewFabPressed();
      case CommunityComposeIntent.createGroup:
        return _handleCreateGroupPressed();
      case CommunityComposeIntent.startChat:
        // The chat start the guest asked for: back in Messages, where the
        // new-conversation entry is.
        _openMessagesOverlay();
        return Future<void>.value();
    }
  }

  Future<void> _handleFeedFabPressed() async {
    if (!await _ensureCanCompose(CommunityComposeIntent.post) || !mounted) {
      return;
    }
    _createNewPost();
  }

  Future<void> _handleGroupFabPressed() async {
    if (!await _ensureCanCompose(CommunityComposeIntent.groupPost) ||
        !mounted) {
      return;
    }
    unawaited(_ensureGroupsLoaded());
    _createNewPost(presetCategory: 'group');
  }

  Future<void> _handleArtFabPressed() async {
    if (!await _ensureCanCompose(CommunityComposeIntent.artDrop) || !mounted) {
      return;
    }
    _createNewPost(presetCategory: 'art_drop', artContext: true);
  }

  Future<void> _handleCreateGroupPressed() async {
    final l10n = AppLocalizations.of(context)!;
    if (!await _ensureCanCompose(
          CommunityComposeIntent.createGroup,
          actionLabel: l10n.communityCreateGroupAuthAction,
        ) ||
        !mounted) {
      return;
    }
    CommunityGroupCreation.open(context);
  }

  Future<void> _handleReviewFabPressed() async {
    if (!await _ensureCanCompose(CommunityComposeIntent.review) || !mounted) {
      return;
    }
    _createNewPost(presetCategory: 'review', artContext: true);
  }

  // Navigation and interaction methods
  Future<void> _showNotifications() async {
    openHomeUpdates(context);
  }

  void _createNewPost({
    CommunityGroupSummary? presetGroup,
    String? presetCategory,
    bool artContext = false,
    bool resetDraft = true,
  }) {
    final hub = Provider.of<CommunityHubProvider>(context, listen: false);
    if (resetDraft) hub.resetDraft();

    final seedCategory = presetCategory ?? (artContext ? 'art_drop' : null);
    if (seedCategory != null && seedCategory.trim().isNotEmpty) {
      hub.setDraftCategory(seedCategory);
    }

    if (presetGroup != null) {
      hub.setDraftGroup(presetGroup);
    }

    var postPublished = false;
    final composerFence = CommunitySessionFence(hub);
    final pageFuture = openInShell(
      context,
      title: AppLocalizations.of(context)!.communityComposerPageTitle,
      phonePageOwnsIsland: true,
      page: _CommunityPostComposerPage(
        // The global key keeps this page's editor state when the standalone
        // route moves between its phone and desktop shell frames.
        key: GlobalKey<_CommunityPostComposerPageState>(),
        initialBody: hub.draftBody,
        initialDetails: hub.draft,
        builder: (pageContext, composerDraft, setPageState) =>
            KubusAccountWatch(
          onChanged: (changedContext, hadAccount) {
            if (!hadAccount) return;
            if (composerFence.isCurrent) hub.resetDraft();
            closeKubusRoute(changedContext);
          },
          child: Consumer<CommunityHubProvider>(
            builder: (context, provider, _) {
              final draft = composerDraft.details;
              final l10n = AppLocalizations.of(context)!;
              final failure = composerDraft.failureMessage ??
                  (composerDraft.media.publishError == null
                      ? null
                      : communityComposerFailureMessage(
                          l10n,
                          composerDraft.media.publishError!,
                          unuploadedMediaCount:
                              composerDraft.media.hasFailedUploads
                                  ? composerDraft.media.unuploadedCount
                                  : null,
                        ));
              // The post that is being sent is the one that was on the page when
              // it was sent, and the page closes with it: nothing can be added
              // in between and be lost.
              Widget stillWhileSending(Widget child) => IgnorePointer(
                    ignoring: composerDraft.isSubmitting,
                    child: ExcludeFocus(
                      excluding: composerDraft.isSubmitting,
                      child: child,
                    ),
                  );
              return KubusSendHold(
                busy: composerDraft.isPosting,
                builder: (context, held) => PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, result) {
                    if (!didPop && !held) {
                      unawaited(_closeComposer(pageContext, composerDraft));
                    }
                  },
                  child: KubusPage(
                    title: l10n.communityComposerPageTitle,
                    place: KubusPlace.community,
                    slant: KubusSlant.rising,
                    // A focused task: the island would leave past the
                    // question about typed words.
                    island: false,
                    backHeld: held,
                    onBack: () =>
                        unawaited(_closeComposer(pageContext, composerDraft)),
                    underHighEnd: stillWhileSending(_buildComposerGroupSelector(
                      pageContext,
                      draft,
                      composerDraft,
                      setPageState,
                    )),
                    contentGap: KubusSpace.s34,
                    slivers: [
                      // The page already holds its 21 px gutter.
                      SliverToBoxAdapter(
                        child: CommunityComposerFormBody(
                          category:
                              stillWhileSending(_buildComposerCategorySelector(
                            pageContext,
                            draft,
                            composerDraft,
                            setPageState,
                          )),
                          textField:
                              stillWhileSending(CommunityComposerTextField(
                            label: l10n.communityComposerTextLabel,
                            hint: l10n.communityComposerTextHint,
                            controller: composerDraft.bodyController,
                            counter: CommunityComposerCharacterCounter(
                              controller: composerDraft.bodyController,
                            ),
                          )),
                          attachments: stillWhileSending(Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              CommunityComposerAddActions(
                                children: [
                                  CommunityComposerMediaAddAction(
                                    controller: composerDraft.media,
                                    glyph: KubusGlyph.camera,
                                    label: l10n.communityComposerMediaAddPhotos,
                                    onPressed: composerDraft.isPosting
                                        ? null
                                        : () => _addComposerPhotos(
                                              pageContext,
                                              composerDraft,
                                              setPageState,
                                            ),
                                  ),
                                  CommunityComposerMediaAddAction(
                                    controller: composerDraft.media,
                                    glyph: KubusGlyph.video,
                                    label: l10n.communityComposerMediaAddVideo,
                                    onPressed: composerDraft.isPosting
                                        ? null
                                        : () => _addComposerVideo(
                                              pageContext,
                                              composerDraft,
                                              setPageState,
                                            ),
                                  ),
                                  CommunityComposerAddAction(
                                    glyph: KubusGlyph.link,
                                    label: l10n.communitySubjectSelectPrompt,
                                    onPressed: composerDraft.isPosting
                                        ? null
                                        : () => _selectComposerSubject(
                                              pageContext,
                                              draft,
                                              composerDraft,
                                              setPageState,
                                            ),
                                  ),
                                  CommunityComposerAddAction(
                                    glyph: KubusGlyph.locate,
                                    label: l10n
                                        .desktopCommunityComposerAddLocationTooltip,
                                    onPressed: composerDraft.isPosting
                                        ? null
                                        : () => _captureDraftLocation(
                                              pageContext,
                                              composerDraft,
                                              setPageState,
                                            ),
                                  ),
                                ],
                              ),
                              _buildComposerSubjectSelector(
                                pageContext,
                                draft,
                                composerDraft,
                                setPageState,
                              ),
                              _buildComposerLocationSection(
                                pageContext,
                                composerDraft,
                                draft,
                                setPageState,
                              ),
                            ],
                          )),
                          media: CommunityComposerMediaTray(
                            controller: composerDraft.media,
                            showFailure: false,
                          ),
                          metadata: stillWhileSending(Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildChipEditor(
                                pageContext: pageContext,
                                label: l10n.communityComposerTagsLabel,
                                hint: l10n.communityComposerTagsHint,
                                values: draft.tags,
                                controller: composerDraft.tagController,
                                prefix: '#',
                                onAdd: (value) {
                                  final tag =
                                      value.replaceFirst('#', '').trim();
                                  if (tag.isEmpty || draft.tags.contains(tag)) {
                                    return;
                                  }
                                  _updateComposerDetails(
                                    composerDraft,
                                    setPageState,
                                    (current) => current.copyWith(
                                      tags: [...current.tags, tag],
                                    ),
                                  );
                                },
                                onRemove: (value) => _updateComposerDetails(
                                  composerDraft,
                                  setPageState,
                                  (current) => current.copyWith(
                                    tags: current.tags
                                        .where((tag) => tag != value)
                                        .toList(),
                                  ),
                                ),
                              ),
                              _buildChipEditor(
                                pageContext: pageContext,
                                label: l10n.communityComposerMentionsLabel,
                                hint: l10n.communityComposerMentionsHint,
                                values: draft.mentions,
                                controller: composerDraft.mentionController,
                                prefix: '@',
                                onAdd: (value) {
                                  final mention = value.startsWith('@')
                                      ? value.substring(1).trim()
                                      : value.trim();
                                  if (mention.isEmpty ||
                                      draft.mentions.contains(mention)) {
                                    return;
                                  }
                                  _updateComposerDetails(
                                    composerDraft,
                                    setPageState,
                                    (current) => current.copyWith(
                                      mentions: [...current.mentions, mention],
                                    ),
                                  );
                                },
                                onRemove: (value) => _updateComposerDetails(
                                  composerDraft,
                                  setPageState,
                                  (current) => current.copyWith(
                                    mentions: current.mentions
                                        .where((mention) => mention != value)
                                        .toList(),
                                  ),
                                ),
                              ),
                            ],
                          )),
                          failure: failure == null
                              ? null
                              : KubusProblemLine(
                                  failure,
                                  retryLabel: l10n.commonRetry,
                                  onRetry: composerDraft.isPosting
                                      ? null
                                      : () => _submitComposer(
                                            pageContext: pageContext,
                                            composerDraft: composerDraft,
                                            setPageState: setPageState,
                                            hub: provider,
                                            onPublished: (_) {
                                              postPublished = true;
                                              if (!mounted &&
                                                  pageContext.mounted) {
                                                Provider.of<
                                                    AppRefreshProvider?>(
                                                  pageContext,
                                                  listen: false,
                                                )?.triggerCommunity();
                                              }
                                            },
                                          ),
                                ),
                          action: CommunityComposerSubmitAction(
                            label: l10n.communityComposerSubmitPostButton,
                            isLoading: composerDraft.isPosting,
                            onPressed: composerDraft.isPosting
                                ? null
                                : () => _submitComposer(
                                      pageContext: pageContext,
                                      composerDraft: composerDraft,
                                      setPageState: setPageState,
                                      hub: provider,
                                      onPublished: (_) {
                                        postPublished = true;
                                        if (!mounted && pageContext.mounted) {
                                          Provider.of<AppRefreshProvider?>(
                                            pageContext,
                                            listen: false,
                                          )?.triggerCommunity();
                                        }
                                      },
                                    ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    pageFuture.whenComplete(() {
      if (!composerFence.isCurrent) return;
      if (!postPublished) hub.resetDraft();
    });
  }

  /// Every way out of the composer. The callers hold it back while a post is
  /// being sent.
  Future<void> _closeComposer(
    BuildContext pageContext,
    _CommunityPostComposerDraft composerDraft,
  ) async {
    final hub = pageContext.read<CommunityHubProvider>();
    final fence = CommunitySessionFence(hub);
    final draft = composerDraft.details;
    final hasDraft = composerDraft.bodyController.text.trim().isNotEmpty ||
        composerDraft.media.isNotEmpty ||
        draft.tags.isNotEmpty ||
        draft.mentions.isNotEmpty ||
        draft.subjects.isNotEmpty ||
        draft.targetGroup != null ||
        draft.location != null ||
        draft.artwork != null ||
        composerDraft.tagController.text.trim().isNotEmpty ||
        composerDraft.mentionController.text.trim().isNotEmpty;
    if (hasDraft) {
      final discard = await confirmCommunityComposerLeave(pageContext);
      if (!discard || !pageContext.mounted || !fence.isCurrent) {
        return;
      }
    }
    if (pageContext.mounted && fence.isCurrent) {
      closeKubusRoute(pageContext);
    }
  }

  void _updateComposerDetails(
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
    CommunityPostDraft Function(CommunityPostDraft current) update,
  ) {
    setPageState(() {
      composerDraft.details = update(composerDraft.details);
    });
  }

  Future<void> _addComposerPhotos(
    BuildContext pageContext,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
  ) async {
    final media = composerDraft.media;
    final remaining = media.remainingSlots;
    if (remaining <= 0) {
      ScaffoldMessenger.of(pageContext).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(pageContext)!
              .communityComposerMediaLimitReached(media.maxItems)),
        ),
      );
      return;
    }
    final fence = CommunitySessionFence(
      pageContext.read<CommunityHubProvider>(),
    );
    final picked = await pickCommunityComposerPhotos(limit: remaining);
    if (picked.isEmpty || !pageContext.mounted || !fence.isCurrent) return;
    final added = media.add(picked);
    setPageState(() {});
    final trimmed = communityComposerTrimmedMessage(
      AppLocalizations.of(pageContext)!,
      added: added,
      picked: picked.length,
      max: media.maxItems,
    );
    if (trimmed != null) {
      ScaffoldMessenger.of(pageContext).showKubusSnackBar(
        SnackBar(content: Text(trimmed)),
      );
    }
  }

  Future<void> _addComposerVideo(
    BuildContext pageContext,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
  ) async {
    final media = composerDraft.media;
    if (media.isFull) {
      ScaffoldMessenger.of(pageContext).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(pageContext)!
              .communityComposerMediaLimitReached(media.maxItems)),
        ),
      );
      return;
    }
    final fence = CommunitySessionFence(
      pageContext.read<CommunityHubProvider>(),
    );
    final picked = await pickCommunityComposerVideo();
    if (picked == null || !pageContext.mounted || !fence.isCurrent) return;
    media.add(<CommunityComposerPickedMedia>[picked]);
    setPageState(() {});
  }

  Widget _buildComposerCategorySelector(
    BuildContext pageContext,
    CommunityPostDraft draft,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
  ) {
    final l10n = AppLocalizations.of(pageContext)!;
    return CommunityComposerCategorySelector(
      options: buildCommunityComposerCategoryOptions(
        l10n: l10n,
        variant: CommunityComposerCategoryLabelVariant.mobile,
      ),
      selectedValue: draft.category,
      variant: CommunityComposerCategorySelectorVariant.mobile,
      onSelected: (category) => _updateComposerDetails(
        composerDraft,
        setPageState,
        (current) => current.copyWith(category: category),
      ),
    );
  }

  Widget _buildComposerGroupSelector(
    BuildContext pageContext,
    CommunityPostDraft draft,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
  ) {
    final l10n = AppLocalizations.of(pageContext)!;
    final group = draft.targetGroup;
    return CommunityComposerGroupTarget(
      label: l10n.communityComposerTargetGroupLabel,
      removeLabel: l10n.commonRemove,
      groupName: group?.name,
      onSelect: () async {
        final hub = pageContext.read<CommunityHubProvider>();
        final fence = CommunitySessionFence(hub);
        final selection = await _showComposerGroupPicker(pageContext, hub);
        if (selection != null && pageContext.mounted && fence.isCurrent) {
          _updateComposerDetails(
            composerDraft,
            setPageState,
            (current) => current.copyWith(targetGroup: selection),
          );
        }
      },
      onRemove: () => _updateComposerDetails(
        composerDraft,
        setPageState,
        (current) => current.copyWith(clearGroup: true),
      ),
    );
  }

  Widget _buildComposerSubjectSelector(
    BuildContext pageContext,
    CommunityPostDraft draft,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
  ) {
    final l10n = AppLocalizations.of(pageContext)!;
    final subjectProvider =
        Provider.of<CommunitySubjectProvider>(pageContext, listen: false);
    final subjectRef = communityDraftSubjectRef(draft);
    final previewValue = resolveCommunityDraftSubjectPreview(
      draft: draft,
      providerPreview:
          subjectRef == null ? null : subjectProvider.previewFor(subjectRef),
    );
    final imageUrl = previewValue == null
        ? null
        : MediaUrlResolver.resolveDisplayUrl(previewValue.imageUrl);
    return CommunityComposerSubjectControl(
      linkLabel: l10n.communitySubjectSelectPrompt,
      removeLabel: l10n.commonRemove,
      title: previewValue?.title,
      kind: previewValue == null
          ? null
          : communitySubjectTypeLabel(l10n, previewValue.ref.normalizedType),
      more: draft.subjects.length - 1,
      picture: imageUrl == null
          ? null
          : Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => ColoredBox(
                color: KubusFamilyColors.of(pageContext).offset,
                child: const Center(
                  child: KubusIcon(KubusGlyph.nopicture, size: 24),
                ),
              ),
            ),
      showLink: false,
      onLink: () => _selectComposerSubject(
        pageContext,
        draft,
        composerDraft,
        setPageState,
      ),
      onRemove: () => _updateComposerDetails(
        composerDraft,
        setPageState,
        (current) => current.copyWith(clearSubject: true, clearArtwork: true),
      ),
    );
  }

  Future<void> _selectComposerSubject(
    BuildContext pageContext,
    CommunityPostDraft draft,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
  ) async {
    final hub = pageContext.read<CommunityHubProvider>();
    final fence = CommunitySessionFence(hub);
    final subjectProvider =
        Provider.of<CommunitySubjectProvider>(pageContext, listen: false);
    final selection = await CommunitySubjectPicker.pick(
      pageContext,
      initialType: draft.subjectType,
    );
    if (selection == null || !fence.isCurrent || !pageContext.mounted) {
      return;
    }
    if (selection.cleared) {
      _updateComposerDetails(
        composerDraft,
        setPageState,
        (current) => current.copyWith(clearSubject: true, clearArtwork: true),
      );
      return;
    }
    final selected = selection.preview;
    if (selected == null) return;
    subjectProvider.upsertPreview(selected);
    final nextArtwork = selected.ref.normalizedType == 'artwork'
        ? CommunityArtworkReference(
            id: selected.ref.id,
            title: selected.title,
            imageUrl: selected.imageUrl,
          )
        : null;
    final subjects = [...draft.subjects];
    final selectedRef = selected.ref;
    final existingIndex =
        subjects.indexWhere((subject) => subject.key == selectedRef.key);
    if (existingIndex == -1) {
      subjects.add(selectedRef);
    } else {
      subjects[existingIndex] = selectedRef;
    }
    _updateComposerDetails(
      composerDraft,
      setPageState,
      (current) => current.copyWith(
        subjectType: current.subjectType ?? selectedRef.normalizedType,
        subjectId: current.subjectId ?? selectedRef.id,
        subjects: subjects,
        artwork: nextArtwork,
        clearArtwork: nextArtwork == null,
      ),
    );
  }

  Widget _buildComposerLocationSection(
    BuildContext pageContext,
    _CommunityPostComposerDraft composerDraft,
    CommunityPostDraft draft,
    StateSetter setPageState,
  ) {
    final l10n = AppLocalizations.of(pageContext)!;
    final location = draft.location;
    final label = draft.locationLabel ?? location?.name;
    final animationTheme = pageContext.animationTheme;
    Widget currentChild;
    if (location == null) {
      currentChild = const SizedBox.shrink();
    } else {
      currentChild = Column(
        key: const ValueKey('composer_location_attached'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CommunityComposerLocationControl(
            locationName: label ?? l10n.communityComposerAttachedLocationLabel,
            removeLabel: l10n.commonRemove,
            onRemove: () => _updateComposerDetails(
              composerDraft,
              setPageState,
              (current) => current.copyWith(
                clearLocation: true,
                clearLocationLabel: true,
              ),
            ),
          ),
          Wrap(
            spacing: KubusSpace.s8,
            children: [
              TextButton(
                onPressed: () => _promptLocationLabelEdit(
                  pageContext,
                  composerDraft,
                  setPageState,
                  location,
                  initialLabel: label,
                ),
                child: Text(
                  l10n.commonRename,
                  style: KubusFamilyType.of(pageContext)
                      .link
                      .copyWith(decoration: TextDecoration.underline),
                ),
              ),
              TextButton(
                onPressed: () => _captureDraftLocation(
                  pageContext,
                  composerDraft,
                  setPageState,
                ),
                child: Text(
                  l10n.commonRefresh,
                  style: KubusFamilyType.of(pageContext)
                      .link
                      .copyWith(decoration: TextDecoration.underline),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return CommunityComposerLocationSection(
      isAttached: location != null,
      sectionKey: location == null
          ? 'composer_location_add'
          : 'composer_location_attached',
      animationDuration: animationTheme.medium,
      emptyChild: const SizedBox.shrink(),
      attachedChild: currentChild,
    );
  }

  Widget _buildChipEditor({
    required BuildContext pageContext,
    required String label,
    required String hint,
    required List<String> values,
    required TextEditingController controller,
    required String prefix,
    required void Function(String value) onAdd,
    required void Function(String value) onRemove,
  }) {
    final l10n = AppLocalizations.of(pageContext)!;
    final isMentions = prefix == '@';
    final isTags = prefix == '#';
    final search = TextButton.icon(
      onPressed: () => _showSearchPicker(
        pageContext: pageContext,
        title: isMentions
            ? l10n.communitySearchUsersTitle
            : isTags
                ? l10n.communityPopularTagsTitle
                : l10n.commonSearch,
        searchType: isMentions
            ? 'profiles'
            : isTags
                ? 'tags'
                : 'all',
        onSelect: (result) {
          if (isMentions) {
            final handle = result['username'] ??
                result['wallet_address'] ??
                result['id'] ??
                '';
            if (handle.toString().isNotEmpty) onAdd(handle.toString());
          } else if (isTags) {
            final tag =
                result['tag'] ?? result['name'] ?? result['value'] ?? '';
            if (tag.toString().isNotEmpty) onAdd(tag.toString());
          }
        },
      ),
      icon: const KubusIcon(KubusGlyph.search, size: 20),
      label: Text(
        l10n.commonSearch,
        style: KubusFamilyType.of(pageContext)
            .link
            .copyWith(decoration: TextDecoration.underline),
      ),
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: EdgeInsets.zero,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: KubusSpace.s8),
        CreatorTextBox(
          label: label,
          controller: controller,
          hint: hint,
          labelTrailing: search,
          maxLines: 1,
          textInputAction: TextInputAction.done,
          onSubmitted: (value) {
            final entry = value.trim();
            if (entry.isNotEmpty) {
              onAdd(entry);
              controller.clear();
            }
          },
          suffix: IconButton(
            tooltip: l10n.commonAdd,
            icon: const KubusIcon(KubusGlyph.add, size: 20),
            onPressed: () {
              final entry = controller.text.trim();
              if (entry.isNotEmpty) {
                onAdd(entry);
                controller.clear();
              }
            },
          ),
        ),
        if (values.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          Wrap(
            spacing: KubusSpace.s13,
            runSpacing: KubusSpace.s8,
            children: values.map((value) {
              final display = prefix.isEmpty
                  ? value
                  : '$prefix${value.replaceAll(prefix, '')}';
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                      child: Text(display,
                          style: KubusFamilyType.of(pageContext).body)),
                  IconButton(
                    tooltip: l10n.commonRemove,
                    onPressed: () => onRemove(value),
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const KubusIcon(KubusGlyph.close, size: 18),
                  ),
                ],
              );
            }).toList(growable: false),
          ),
        ],
      ],
    );
  }

  void _showSearchPicker({
    required BuildContext pageContext,
    required String title,
    required String searchType,
    required void Function(Map<String, dynamic> result) onSelect,
  }) {
    final searchController = TextEditingController();
    final backend = BackendApiService();
    List<Map<String, dynamic>> results = [];
    List<Map<String, dynamic>> suggestions = [];
    bool isLoading = false;
    bool showSuggestions = true;
    // True when the backend reported this kind as degraded and returned no
    // rows, so the empty state must not say "no results".
    bool searchUnavailable = false;

    showAccountModalBottomSheet(
      context: pageContext,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) {
          final scheme = Theme.of(context).colorScheme;
          final themeProvider =
              Provider.of<ThemeProvider>(context, listen: false);
          final l10n = AppLocalizations.of(context)!;

          // Load suggestions on first build
          if (showSuggestions && suggestions.isEmpty && !isLoading) {
            Future.microtask(() async {
              setModalState(() => isLoading = true);
              try {
                if (searchType == 'tags') {
                  // Get trending tags
                  final trending = await backend.getTrendingSearches(limit: 15);
                  if (sheetContext.mounted && kubusRouteIsOpen(sheetContext)) {
                    setModalState(() {
                      suggestions = trending
                          .map((t) {
                            final count = t['count'] ??
                                t['search_count'] ??
                                t['post_count'] ??
                                t['frequency'] ??
                                0;
                            return {
                              'tag': t['term'] ?? t['tag'] ?? t['query'] ?? '',
                              'count': count,
                            };
                          })
                          .where((t) => t['tag'].toString().isNotEmpty)
                          .toList();
                      isLoading = false;
                    });
                  }
                } else if (searchType == 'profiles') {
                  // Could load suggested users or leave empty for search-only
                  setModalState(() => isLoading = false);
                } else if (searchType == 'artworks') {
                  // Could load featured artworks
                  setModalState(() => isLoading = false);
                } else {
                  setModalState(() => isLoading = false);
                }
              } catch (e) {
                debugPrint('Failed to load suggestions: $e');
                if (sheetContext.mounted && kubusRouteIsOpen(sheetContext)) {
                  setModalState(() => isLoading = false);
                }
              }
            });
          }

          return KeyboardInsetPadding(
            child: Container(
              height: MediaQuery.of(context).size.height * 0.7,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(KubusRadius.xl),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 5,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: scheme.outline.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                    child: Row(
                      children: [
                        Text(
                          title,
                          style: KubusTypography.inter(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: TextField(
                      controller: searchController,
                      autofocus: true,
                      style: KubusTypography.inter(
                        color: scheme.onPrimaryContainer,
                      ),
                      decoration: InputDecoration(
                        hintText: searchType == 'tags'
                            ? l10n.communitySearchSheetHintTags
                            : searchType == 'profiles'
                                ? l10n.communitySearchSheetHintProfiles
                                : searchType == 'artworks'
                                    ? l10n.communitySearchSheetHintArtworks
                                    : l10n.communitySearchSheetHintDefault,
                        hintStyle: KubusTypography.inter(
                          color:
                              scheme.onPrimaryContainer.withValues(alpha: 0.72),
                        ),
                        prefixIcon: Icon(
                          Icons.search,
                          color: scheme.onPrimaryContainer.withValues(
                            alpha: 0.72,
                          ),
                        ),
                        suffixIcon: searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                color: scheme.onPrimaryContainer,
                                onPressed: () {
                                  searchController.clear();
                                  setModalState(() {
                                    results.clear();
                                    searchUnavailable = false;
                                    showSuggestions = true;
                                  });
                                },
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(KubusRadius.lg),
                          borderSide: BorderSide.none,
                        ),
                        filled: true,
                        fillColor:
                            scheme.primaryContainer.withValues(alpha: 0.4),
                      ),
                      onChanged: (query) async {
                        final q = query.trim();
                        if (q.isEmpty) {
                          setModalState(() {
                            results.clear();
                            searchUnavailable = false;
                            showSuggestions = true;
                          });
                          return;
                        }
                        setModalState(() {
                          isLoading = true;
                          showSuggestions = false;
                        });
                        try {
                          // The request's `type` and the rows read back are the
                          // same kind. Tags are searched as `all` (the backend
                          // has no tag kind) and only the custom entry is added.
                          final response = await backend.search(
                            query: q,
                            type: searchType == 'tags' ? 'all' : searchType,
                            limit: 20,
                          );
                          final list = <Map<String, dynamic>>[];
                          var unavailable = false;
                          if (response['success'] == true) {
                            if (searchType == 'tags') {
                              list.add(
                                  {'tag': q, 'count': 0, 'isCustom': true});
                            }
                            final rows =
                                communitySearchRows(response, searchType);
                            list.addAll(rows);
                            unavailable = rows.isEmpty &&
                                communitySearchKindDegraded(
                                  response,
                                  searchType,
                                );
                          }
                          if (sheetContext.mounted &&
                              kubusRouteIsOpen(sheetContext)) {
                            setModalState(() {
                              results = list;
                              searchUnavailable = unavailable;
                              isLoading = false;
                            });
                          }
                        } catch (e) {
                          if (kDebugMode) {
                            debugPrint('CommunityScreen: search error: $e');
                          }
                          if (sheetContext.mounted &&
                              kubusRouteIsOpen(sheetContext)) {
                            setModalState(() => isLoading = false);
                          }
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: isLoading
                        ? Center(
                            child: InlineLoading(
                              expand: false,
                              shape: BoxShape.circle,
                              tileSize: 4,
                            ),
                          )
                        : showSuggestions && suggestions.isNotEmpty
                            ? _buildSearchSuggestionsList(
                                suggestions: suggestions,
                                searchType: searchType,
                                themeProvider: themeProvider,
                                scheme: scheme,
                                onSelect: (result) {
                                  Navigator.pop(sheetContext);
                                  onSelect(result);
                                },
                              )
                            : results.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          searchType == 'tags'
                                              ? Icons.tag
                                              : searchType == 'profiles'
                                                  ? Icons.person_search
                                                  : Icons.search,
                                          size: 48,
                                          color: scheme.onSurface
                                              .withValues(alpha: 0.3),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          searchController.text.isEmpty
                                              ? l10n
                                                  .communitySearchEmptyStartTyping
                                              : searchUnavailable
                                                  ? l10n
                                                      .commonSomethingWentWrong
                                                  : l10n
                                                      .communitySearchEmptyNoResults,
                                          style: KubusTypography.inter(
                                            color: scheme.onSurface
                                                .withValues(alpha: 0.5),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : _buildSearchResultsList(
                                    results: results,
                                    searchType: searchType,
                                    themeProvider: themeProvider,
                                    scheme: scheme,
                                    onSelect: (result) {
                                      Navigator.pop(sheetContext);
                                      onSelect(result);
                                    },
                                  ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
