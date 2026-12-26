part of '../desktop_community_screen.dart';

// Extracted from desktop_community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopCommunityScreenStatePart6 on _DesktopCommunityScreenState {
  Future<void> _retryProfileThenPost() => _retryProfileThenSubmit(_submitPost);

  Future<void> _retryProfileThenSubmit(Future<void> Function() submit) async {
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final profile = context.read<ProfileProvider>();
    // Retry of a failed send reads the profile only when it is missing.
    if (profile.currentUser == null) {
      try {
        await profile.loadAuthenticatedProfile();
      } catch (_) {
        // The form's retry line is the single place that reports this read.
      }
    }
    if (!mounted || !fence.isCurrent) return;
    if (profile.currentUser == null) {
      _applyState(() => _composerFailureMessage =
          AppLocalizations.of(context)!.commonDidNotLoad);
      return;
    }
    await submit();
  }

  bool get _canSubmitComposer =>
      (_composeController.text.trim().isNotEmpty ||
          _composerMedia.isNotEmpty) &&
      !communityPostExceedsLimit(_composeController.text);

  void _showComposerTextLimitToast(AppLocalizations l10n) {
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(
          l10n.communityComposerCharacterLimitExceeded(
            kCommunityPostMaxCharacters,
          ),
        ),
      ),
    );
  }

  Future<void> _pickPhotos() async {
    final remaining = _composerMedia.remainingSlots;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!
              .communityComposerMediaLimitReached(_composerMedia.maxItems)),
        ),
      );
      return;
    }
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final picked = await pickCommunityComposerPhotos(limit: remaining);
    if (picked.isEmpty || !mounted || !fence.isCurrent) return;
    var added = 0;
    _applyState(() {
      added = _composerMedia.add(picked);
    });
    final trimmed = communityComposerTrimmedMessage(
      AppLocalizations.of(context)!,
      added: added,
      picked: picked.length,
      max: _composerMedia.maxItems,
    );
    if (trimmed != null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(trimmed)),
      );
    }
  }

  Future<void> _pickVideo() async {
    if (_composerMedia.isFull) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!
              .communityComposerMediaLimitReached(_composerMedia.maxItems)),
        ),
      );
      return;
    }
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final picked = await pickCommunityComposerVideo();
    if (picked == null || !mounted || !fence.isCurrent) return;
    _applyState(() {
      _composerMedia.add(<CommunityComposerPickedMedia>[picked]);
    });
  }

  Future<void> _pickLocation() async {
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final controller = TextEditingController(text: _selectedLocation ?? '');
    final result = await showKubusDialog<String>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return KubusAlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text(
            l10n.desktopCommunityTagLocationDialogTitle,
            style: KubusTextStyles.sectionTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          content: TextField(
            controller: controller,
            decoration: InputDecoration(
              hintText: l10n.desktopCommunityLocationSearchHint,
            ),
            style: KubusTypography.inter(
              color: Theme.of(context).colorScheme.onSurface,
            ),
            cursorColor: Theme.of(context).colorScheme.onSurface,
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: Text(l10n.commonSave),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    if (result != null && result.isNotEmpty && fence.isCurrent) {
      _applyState(() => _selectedLocation = result);
      Provider.of<CommunityHubProvider>(context, listen: false)
          .setDraftLocation(null, label: result);
    }
  }

  void _showEmojiPicker() {
    const emojis = ['🎨', '🔥', '✨', '🛰️', '🖼️', '🌐', '💫', '🚀'];
    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KubusRadius.lg),
        ),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(KubusSpacing.md),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: emojis.map((emoji) {
            return GestureDetector(
              onTap: () {
                _composeController.text = '${_composeController.text}$emoji';
                Navigator.pop(context);
              },
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(KubusRadius.md),
                ),
                child: Center(
                  child: Text(
                    emoji,
                    style: TextStyle(
                      fontSize: KubusChromeMetrics.heroTitle - KubusSpacing.xxs,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCategorySelector() {
    final l10n = AppLocalizations.of(context)!;
    return CommunityComposerCategorySelector(
      options: buildCommunityComposerCategoryOptions(
        l10n: l10n,
        variant: CommunityComposerCategoryLabelVariant.desktop,
      ),
      selectedValue: _selectedCategory,
      variant: CommunityComposerCategorySelectorVariant.desktop,
      onSelected: (value) {
        _applyState(() => _selectedCategory = value);
        Provider.of<CommunityHubProvider>(context, listen: false)
            .setDraftCategory(value);
      },
    );
  }

  Widget _buildTagMentionRow() {
    final hub = Provider.of<CommunityHubProvider>(context);
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: CreatorTextBox(
                label: l10n.communityComposerTagsLabel,
                controller: _tagController,
                hint: '# ${l10n.desktopCommunityAddTagHint}',
                maxLines: 1,
                textInputAction: TextInputAction.done,
                labelTrailing: TextButton.icon(
                  onPressed: () => _showTagSearch(hub),
                  icon: const KubusIcon(KubusGlyph.search, size: 20),
                  label: Text(
                    l10n.commonSearch,
                    style: KubusFamilyType.of(context)
                        .link
                        .copyWith(decoration: TextDecoration.underline),
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: EdgeInsets.zero,
                  ),
                ),
                suffix: IconButton(
                  tooltip: l10n.commonAdd,
                  icon: const KubusIcon(KubusGlyph.add, size: 20),
                  onPressed: () {
                    final value = _tagController.text.trim();
                    if (value.isEmpty) {
                      _showAddTagDialog(hub);
                      return;
                    }
                    hub.addTag(value);
                    _tagController.clear();
                    _applyState(() {});
                  },
                ),
                onSubmitted: (value) {
                  final v = value.trim();
                  if (v.isEmpty) return;
                  hub.addTag(v);
                  _tagController.clear();
                  _applyState(() {});
                },
              ),
            ),
            const SizedBox(width: KubusSpace.s21),
            Expanded(
              child: CreatorTextBox(
                label: l10n.communityComposerMentionsLabel,
                controller: _mentionController,
                hint: '@ ${l10n.desktopCommunityMentionHint}',
                maxLines: 1,
                textInputAction: TextInputAction.done,
                labelTrailing: TextButton.icon(
                  onPressed: () => _showMentionPicker(hub),
                  icon: const KubusIcon(KubusGlyph.search, size: 20),
                  label: Text(
                    l10n.commonSearch,
                    style: KubusFamilyType.of(context)
                        .link
                        .copyWith(decoration: TextDecoration.underline),
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: EdgeInsets.zero,
                  ),
                ),
                suffix: IconButton(
                  tooltip: l10n.commonAdd,
                  icon: const KubusIcon(KubusGlyph.add, size: 20),
                  onPressed: () {
                    final value = _mentionController.text.trim();
                    if (value.isEmpty) {
                      _showMentionPicker(hub);
                      return;
                    }
                    hub.addMention(value);
                    _mentionController.clear();
                    _applyState(() {});
                  },
                ),
                onSubmitted: (value) {
                  final v = value.trim();
                  if (v.isEmpty) return;
                  hub.addMention(v);
                  _mentionController.clear();
                  _applyState(() {});
                },
              ),
            ),
          ],
        ),
        if (hub.draft.tags.isNotEmpty || hub.draft.mentions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...hub.draft.tags.map((tag) => _buildChip('#$tag', () {
                      hub.removeTag(tag);
                      _applyState(() {});
                    })),
                ...hub.draft.mentions.map((m) => _buildChip('@$m', () {
                      hub.removeMention(m);
                      _applyState(() {});
                    })),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildGroupAttachmentCard(CommunityHubProvider hub) {
    final group = hub.draft.targetGroup;
    final l10n = AppLocalizations.of(context)!;
    return CommunityComposerGroupTarget(
      label: l10n.communityComposerTargetGroupLabel,
      removeLabel: l10n.commonRemove,
      groupName: group?.name,
      onSelect: () async {
        final fence = CommunitySessionFence(hub);
        final selection = await _showGroupPicker();
        if (selection != null && fence.isCurrent) {
          hub.setDraftGroup(selection);
        }
      },
      onRemove: () => hub.setDraftGroup(null),
    );
  }

  Widget _buildSubjectAttachmentCard(
    CommunityHubProvider hub, {
    bool showLink = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final subjectProvider = context.read<CommunitySubjectProvider>();
    final subjectRef = communityDraftSubjectRef(hub.draft);
    final previewValue = resolveCommunityDraftSubjectPreview(
      draft: hub.draft,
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
      more: hub.draft.subjects.length - 1,
      picture: imageUrl == null
          ? null
          : Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => ColoredBox(
                color: KubusFamilyColors.of(context).offset,
                child: const Center(
                  child: KubusIcon(KubusGlyph.nopicture, size: 24),
                ),
              ),
            ),
      showLink: showLink,
      onLink: () => _pickSubject(hub),
      onRemove: () {
        hub.setDraftSubject();
        hub.setDraftArtwork(null);
      },
    );
  }

  Future<void> _pickSubject(CommunityHubProvider hub) async {
    final fence = CommunitySessionFence(hub);
    final subjectProvider = context.read<CommunitySubjectProvider>();
    final selection = await CommunitySubjectPicker.pick(
      context,
      initialType: hub.draft.subjectType,
    );
    if (selection == null || !fence.isCurrent || !mounted) return;
    if (selection.cleared) {
      hub.setDraftSubject();
      hub.setDraftArtwork(null);
      return;
    }
    final selected = selection.preview;
    if (selected == null) return;
    subjectProvider.upsertPreview(selected);
    hub.setDraftSubject(type: selected.ref.normalizedType, id: selected.ref.id);
    if (selected.ref.normalizedType == 'artwork') {
      hub.setDraftArtwork(
        CommunityArtworkReference(
          id: selected.ref.id,
          title: selected.title,
          imageUrl: selected.imageUrl,
        ),
      );
    } else {
      hub.setDraftArtwork(null);
    }
  }

  Widget _buildLocationAttachmentCard(CommunityHubProvider hub) {
    final location = hub.draft.location;
    final label =
        _selectedLocation ?? hub.draft.locationLabel ?? location?.name;
    return CommunityComposerLocationControl(
      locationName: label,
      removeLabel: AppLocalizations.of(context)!.commonRemove,
      onRemove: () {
        _applyState(() => _selectedLocation = null);
        hub.setDraftLocation(null);
      },
    );
  }

  Future<CommunityGroupSummary?> _showGroupPicker() async {
    final hub = Provider.of<CommunityHubProvider>(context, listen: false);
    final fence = CommunitySessionFence(hub);
    if (!hub.groupsInitialized && !hub.groupsLoading) {
      try {
        await hub.loadGroups(refresh: true, loadMore: false);
      } catch (e) {
        if (!fence.isCurrent) return null;
        debugPrint('Failed to refresh community groups: $e');
      }
    }
    if (!mounted || !fence.isCurrent) return null;
    final groups = hub.groups.where((g) => g.isMember || g.isOwner).toList();
    if (groups.isEmpty) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.desktopCommunityJoinGroupToPostToast,
          ),
        ),
      );
      return null;
    }
    return showKubusDialog<CommunityGroupSummary>(
      closesWithAccount: true,
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        return Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KubusRadius.xl),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
            child: CommunityGroupPickerContent(
              title: l10n.desktopCommunitySelectCommunityDialogTitle,
              groups: groups,
              subtitleBuilder: (group) => group.description?.isNotEmpty == true
                  ? group.description!
                  : l10n.desktopCommunityGroupMembersLabel(group.memberCount),
              onSelect: (group) => Navigator.of(dialogContext).pop(group),
              headerTrailing: IconButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                color: Theme.of(dialogContext).colorScheme.onSurface,
                icon: const Icon(Icons.close),
              ),
              footer: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor:
                            Theme.of(dialogContext).colorScheme.onSurface,
                      ),
                      child: Text(l10n.commonCancel),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(null),
                      style: TextButton.styleFrom(
                        foregroundColor:
                            Theme.of(dialogContext).colorScheme.onSurface,
                      ),
                      child: Text(
                        l10n.desktopCommunityClearSelectionButtonLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildChip(String label, VoidCallback onRemove) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, style: KubusFamilyType.of(context).body)),
        IconButton(
          tooltip: AppLocalizations.of(context)!.commonRemove,
          onPressed: onRemove,
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          padding: EdgeInsets.zero,
          icon: const KubusIcon(KubusGlyph.close, size: 18),
        ),
      ],
    );
  }

  Future<void> _showARAttachmentInfo() {
    return showKubusDialog<void>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return KubusAlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KubusRadius.lg),
          ),
          title: Row(
            children: [
              Icon(Icons.view_in_ar,
                  color: Theme.of(context).colorScheme.onSurface),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.desktopCommunityArAttachmentsTitle,
                  style: KubusTextStyles.sectionTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            l10n.desktopCommunityArAttachmentsBody,
            style: KubusTextStyles.detailBody.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.8),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.commonClose),
            ),
            // An installed app has nothing to download, and the download
            // screen names other platforms.
            if (kIsWeb)
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  final shellScope = DesktopShellScope.of(context);
                  if (shellScope != null) {
                    shellScope.pushScreen(
                      DesktopSubScreen(
                        title: l10n.desktopCommunityDownloadAppTitle,
                        child: const DownloadAppScreen(),
                      ),
                    );
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DownloadAppScreen(),
                      ),
                    );
                  }
                },
                child: Text(l10n.desktopCommunityDownloadAppButtonLabel),
              ),
          ],
        );
      },
    );
  }

  /// Sends the full composer once. See [_submitInlinePost] for why the flag is
  /// set before the first await.
  Future<void> _submitPost() async {
    if (_composerSubmitInFlight) return;
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    _composerSubmitInFlight = true;
    try {
      await _runPost();
    } finally {
      if (fence.isCurrent) _composerSubmitInFlight = false;
    }
  }

  Future<void> _runPost() async {
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final rawContent = _composeController.text.trim();
    if (rawContent.isEmpty && _composerMedia.isEmpty) return;
    if (communityPostExceedsLimit(rawContent)) {
      _showComposerTextLimitToast(AppLocalizations.of(context)!);
      return;
    }
    // Guests see the contextual account surface; their draft stays in the
    // composer so posting can continue after sign-in.
    final canPost = await ensureCommunityComposeAccess(
      context,
      intent: CommunityComposeIntent.post,
      actionLabel: AppLocalizations.of(context)!.communityComposeAuthAction,
      sourceScreen: 'desktop_community_screen',
    );
    if (!canPost || !mounted || !fence.isCurrent) return;

    final l10n = AppLocalizations.of(context)!;
    // A signed-in account posts with or without a wallet; stop before any
    // upload or request only while its profile has not loaded. The draft and
    // media stay in the dialog.
    final profile = context.read<ProfileProvider>();
    if (profile.currentUser == null) {
      _applyState(() => _composerFailureMessage = l10n.commonDidNotLoad);
      return;
    }
    if (!mounted) return;
    final appModeProvider =
        Provider.of<AppModeProvider?>(context, listen: false);
    if (appModeProvider?.isIpfsFallbackMode ?? false) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(appModeProvider!.unavailableMessageFor('Posting')),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    _postingBackMessageShown = false;
    _applyState(() {
      _isPosting = true;
      _composerFailureMessage = null;
    });
    _startBackHold();

    try {
      final hub = Provider.of<CommunityHubProvider>(context, listen: false);
      hub.setDraftCategory(_selectedCategory);

      final api = BackendApiService();
      final interactions = context.read<CommunityInteractionsProvider>();
      final postType = communityComposerPostType(
        hasImage: _composerMedia.hasImages,
        hasVideo: _composerMedia.hasVideos,
      );

      final draft = hub.draft;
      final draftRevision = hub.draftRevision;
      var submittedDraftCleared = false;
      final location = draft.location;
      final locationName =
          _selectedLocation ?? draft.locationLabel ?? location?.name;

      await _composerMedia.publish<void>(
        upload: (item, isCurrentSession) => uploadCommunityComposerMediaItem(
          api,
          item,
          isCurrentSession: isCurrentSession,
        ),
        submit: (mediaUrls) async {
          final content = rawContent.isNotEmpty
              ? rawContent
              : communityComposerMediaFallbackCaption(
                  l10n,
                  hasImages: _composerMedia.hasImages,
                  hasVideos: _composerMedia.hasVideos,
                );
          if (draft.targetGroup != null) {
            await hub.submitGroupPost(
              draft.targetGroup!.id,
              content: content,
              idempotencyKey: _composerMedia.submissionKey,
              mediaUrls: mediaUrls.isEmpty ? null : mediaUrls,
              postType: postType,
              category: draft.category,
              artworkId: draft.artwork?.id,
              subjectType: draft.subjectType,
              subjectId: draft.subjectId,
              subjects: draft.subjects,
              tags: draft.tags,
              mentions: draft.mentions,
              location: location,
              locationLabel: locationName,
            );
          } else {
            await interactions.createCommunityPost(
              content: content,
              idempotencyKey: _composerMedia.submissionKey,
              mediaUrls: mediaUrls.isEmpty ? null : mediaUrls,
              postType: postType,
              category: draft.category,
              artworkId: draft.artwork?.id,
              subjectType: draft.subjectType,
              subjectId: draft.subjectId,
              subjects: draft.subjects,
              tags: draft.tags,
              mentions: draft.mentions,
              location: location,
              locationName: locationName,
              locationLat: location?.lat,
              locationLng: location?.lng,
            );
          }
          // As in the inline composer: the words are sent, whether the page is
          // still there or not.
          if (fence.isCurrent) {
            submittedDraftCleared = hub.resetDraftIfRevision(draftRevision);
          }
        },
      );

      if (!fence.isCurrent) throw const CommunitySessionChanged();
      if (mounted && fence.isCurrent) {
        _applyState(() {
          _isPosting = false;
          _composerFailureMessage = null;
          if (submittedDraftCleared) {
            _showComposeDialog = false;
            _composeController.clear();
            _composerMedia.clear();
            _selectedLocation = null;
          }
        });

        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!
                .desktopCommunityPostCreatedSuccessToast),
            backgroundColor:
                Provider.of<ThemeProvider>(context, listen: false).accentColor,
            behavior: SnackBarBehavior.floating,
          ),
        );

        // Refresh the feed
        await _loadFeed();
      }
    } on CommunityPublishCancelled {
      return;
    } on CommunitySessionChanged {
      return;
    } catch (e) {
      if (mounted && fence.isCurrent) {
        final l10nError = AppLocalizations.of(context)!;
        _applyState(() => _composerFailureMessage =
            AppConfig.web3Enabled && isCommunityWalletRequiredError(e)
                ? l10nError.communityPostingNeedsWalletToast
                : communityComposerFailureMessage(
                    l10nError,
                    e,
                    unuploadedMediaCount: _composerMedia.hasFailedUploads
                        ? _composerMedia.unuploadedCount
                        : null,
                    fallback: l10nError.communityComposerSendFailedInline,
                  ));
      }
    } finally {
      if (mounted && fence.isCurrent) {
        _endBackHold();
        _applyState(() => _isPosting = false);
      }
    }
  }
}
