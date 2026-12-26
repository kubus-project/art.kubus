part of '../community_screen.dart';

// Extracted from community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _CommunityScreenStatePart4 on _CommunityScreenState {
  Widget _buildSearchSuggestionsList({
    required List<Map<String, dynamic>> suggestions,
    required String searchType,
    required ThemeProvider themeProvider,
    required ColorScheme scheme,
    required void Function(Map<String, dynamic>) onSelect,
  }) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      itemCount: suggestions.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              searchType == 'tags'
                  ? AppLocalizations.of(context)!.communityPopularTagsTitle
                  : AppLocalizations.of(context)!.communitySuggestionsTitle,
              style: KubusTypography.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          );
        }
        final suggestion = suggestions[index - 1];
        return _buildSearchResultTile(
          result: suggestion,
          searchType: searchType,
          themeProvider: themeProvider,
          scheme: scheme,
          onTap: () => onSelect(suggestion),
        );
      },
    );
  }

  Widget _buildSearchResultsList({
    required List<Map<String, dynamic>> results,
    required String searchType,
    required ThemeProvider themeProvider,
    required ColorScheme scheme,
    required void Function(Map<String, dynamic>) onSelect,
  }) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      itemCount: results.length,
      itemBuilder: (context, index) {
        final result = results[index];
        return _buildSearchResultTile(
          result: result,
          searchType: searchType,
          themeProvider: themeProvider,
          scheme: scheme,
          onTap: () => onSelect(result),
        );
      },
    );
  }

  Widget _buildSearchResultTile({
    required Map<String, dynamic> result,
    required String searchType,
    required ThemeProvider themeProvider,
    required ColorScheme scheme,
    required VoidCallback onTap,
  }) {
    if (searchType == 'tags') {
      final tag = result['tag'] ?? result['name'] ?? '';
      final rawCount = result['count'] ?? result['search_count'] ?? 0;
      final count =
          rawCount is num ? rawCount : num.tryParse(rawCount.toString()) ?? 0;
      final isCustom = result['isCustom'] == true;

      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: themeProvider.accentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.tag,
            color: themeProvider.accentColor,
            size: 20,
          ),
        ),
        title: Text(
          '#$tag',
          style: KubusTypography.inter(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        subtitle: isCustom
            ? Text(
                AppLocalizations.of(context)!.communitySearchAddNewTag,
                style: KubusTypography.inter(
                  fontSize: 12,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              )
            : count > 0
                ? Text(
                    AppLocalizations.of(context)!.communitySearchTagUses(count),
                    style: KubusTypography.inter(
                      fontSize: 12,
                      color: scheme.onSurface.withValues(alpha: 0.6),
                    ),
                  )
                : null,
        trailing: Icon(
          Icons.add_circle_outline,
          size: 20,
          color: scheme.onSurface.withValues(alpha: 0.72),
        ),
        onTap: onTap,
      );
    } else if (searchType == 'profiles') {
      final identity = ProfileIdentityData.fromProfileMap(
        result,
        fallbackLabel: AppLocalizations.of(context)!.commonUnknownArtist,
      );

      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
        title: ProfileIdentitySummary(
          identity: identity,
          layout: ProfileIdentityLayout.row,
          avatarRadius: 20,
          allowFabricatedFallback: true,
          onTap: onTap,
          titleStyle: KubusTypography.inter(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          subtitleStyle: KubusTypography.inter(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        trailing: Icon(
          Icons.add_circle_outline,
          size: 20,
          color: scheme.onSurface.withValues(alpha: 0.72),
        ),
        onTap: onTap,
      );
    } else if (searchType == 'artworks') {
      final title =
          result['title'] ?? AppLocalizations.of(context)!.commonUntitled;
      final artist = result['artist_name'] ??
          result['artistName'] ??
          AppLocalizations.of(context)!.commonUnknown;
      final image =
          result['image_url'] ?? result['imageUrl'] ?? result['thumbnailUrl'];
      final resolvedImage = image == null
          ? null
          : MediaUrlResolver.resolveDisplayUrl(image.toString());

      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: themeProvider.accentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(KubusRadius.sm),
          ),
          child: resolvedImage != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(KubusRadius.sm),
                  child: Image.network(
                    resolvedImage,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.image,
                      color: themeProvider.accentColor,
                    ),
                  ),
                )
              : Icon(
                  Icons.view_in_ar,
                  color: themeProvider.accentColor,
                ),
        ),
        title: Text(
          title,
          style: KubusTypography.inter(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          AppLocalizations.of(context)!.commonByArtist(artist.toString()),
          style: KubusTypography.inter(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        trailing: Icon(
          Icons.add_circle_outline,
          size: 20,
          color: scheme.onSurface.withValues(alpha: 0.72),
        ),
        onTap: onTap,
      );
    } else if (searchType == 'institutions') {
      return CommunitySearchInstitutionTile(
        institution: result,
        accentColor: themeProvider.accentColor,
        fallbackName:
            AppLocalizations.of(context)!.communitySearchFallbackInstitution,
        onTap: onTap,
      );
    } else if (searchType == 'screens') {
      final name = result['name'] ??
          AppLocalizations.of(context)!.communitySearchFallbackScreen;
      final icon = result['icon'] as IconData? ?? Icons.open_in_new;

      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: themeProvider.accentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: themeProvider.accentColor, size: 20),
        ),
        title: Text(
          name.toString(),
          style: KubusTypography.inter(fontWeight: FontWeight.w600),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          AppLocalizations.of(context)!.communityOpenScreenSubtitle,
          style: KubusTypography.inter(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: onTap,
      );
    } else if (searchType == 'posts') {
      final content =
          (result['content'] ?? result['text'] ?? result['message'] ?? '')
              .toString();
      final author = (result['authorName'] ??
              result['author_name'] ??
              result['author'] ??
              AppLocalizations.of(context)!.communityComposerCategoryPostLabel)
          .toString();
      final snippet = content.trim().isNotEmpty
          ? content.trim()
          : AppLocalizations.of(context)!.communityViewPostButton;

      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: themeProvider.accentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.article_outlined,
              color: themeProvider.accentColor, size: 20),
        ),
        title: KubusFamilyBrandText(
          snippet,
          style: KubusTypography.inter(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          author,
          style: KubusTypography.inter(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: onTap,
      );
    }

    // Default tile
    return ListTile(
      title: Text(result.toString()),
      onTap: onTap,
    );
  }

  Future<CommunityGroupSummary?> _showComposerGroupPicker(
    BuildContext pageContext,
    CommunityHubProvider hub,
  ) async {
    final fence = CommunitySessionFence(hub);
    if (!hub.groupsInitialized && !hub.groupsLoading) {
      try {
        await hub.loadGroups(refresh: false, loadMore: false);
      } catch (error) {
        if (kDebugMode) {
          debugPrint(
            'CommunityScreen: failed to load groups for composer: $error',
          );
        }
        if (pageContext.mounted && fence.isCurrent) {
          ScaffoldMessenger.of(pageContext).showKubusSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(pageContext)!
                  .communityGroupsRefreshFailedToast),
            ),
          );
        }
        return null;
      }
    }
    if (!pageContext.mounted || !fence.isCurrent) return null;
    final joined = hub.groups.where((g) => g.isMember || g.isOwner).toList();
    if (joined.isEmpty) {
      ScaffoldMessenger.of(pageContext).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(pageContext)!
              .communityGroupPickerJoinFirstToast),
        ),
      );
      return null;
    }
    return showAccountModalBottomSheet<CommunityGroupSummary>(
      context: pageContext,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.6,
        decoration: BoxDecoration(
          color: Theme.of(ctx).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KubusRadius.xl),
          ),
        ),
        child: CommunityGroupPickerContent(
          title: AppLocalizations.of(ctx)!.communityGroupPickerTitle,
          groups: joined,
          showHandle: true,
          headerPadding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
          listPadding: const EdgeInsets.symmetric(horizontal: 16),
          subtitleBuilder: (group) => group.description?.isNotEmpty == true
              ? group.description!
              : AppLocalizations.of(ctx)!.communityGroupNoDescription,
          onSelect: (group) => Navigator.of(ctx).pop(group),
          headerTrailing: const SizedBox.shrink(),
        ),
      ),
    );
  }

  Future<void> _captureDraftLocation(
    BuildContext pageContext,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
  ) async {
    final hub = pageContext.read<CommunityHubProvider>();
    final fence = CommunitySessionFence(hub);
    final l10n = AppLocalizations.of(pageContext)!;
    final locationData = await _obtainCurrentLocation(pageContext);
    if (locationData == null || !pageContext.mounted || !fence.isCurrent) {
      return;
    }
    final lat = locationData.latitude;
    final lng = locationData.longitude;
    final label = (lat != null && lng != null)
        ? l10n.communityComposerLocationDropLabel(
            lat.toStringAsFixed(3),
            lng.toStringAsFixed(3),
          )
        : l10n.communityComposerCurrentLocationLabel;
    _updateComposerDetails(
      composerDraft,
      setPageState,
      (current) => current.copyWith(
        location: CommunityLocation(name: label, lat: lat, lng: lng),
        locationLabel: label,
        clearLocation: false,
        clearLocationLabel: false,
      ),
    );
  }

  Future<void> _promptLocationLabelEdit(
    BuildContext pageContext,
    _CommunityPostComposerDraft composerDraft,
    StateSetter setPageState,
    CommunityLocation? location, {
    String? initialLabel,
  }) async {
    final hub = pageContext.read<CommunityHubProvider>();
    final fence = CommunitySessionFence(hub);
    final controller = TextEditingController(text: initialLabel ?? '');
    final l10n = AppLocalizations.of(pageContext)!;
    final result = await showKubusDialog<String>(
      context: pageContext,
      builder: (ctx) => KubusAlertDialog(
        title: Text(l10n.communityNameThisPlaceTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: l10n.communityNamePlaceHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(l10n.commonSave),
          ),
        ],
      ),
    );
    if (result == null ||
        result.isEmpty ||
        !pageContext.mounted ||
        !fence.isCurrent) {
      return;
    }
    _updateComposerDetails(
      composerDraft,
      setPageState,
      (current) => current.copyWith(
        location: location,
        locationLabel: result,
        clearLocation: location == null,
        clearLocationLabel: false,
      ),
    );
  }

  /// Publish gate. A walletless signed-in account posts as itself, and a guest
  /// is sent to sign-in with the compose intent remembered. A wallet session
  /// keeps the wallet check.
  Future<bool> _ensurePostingIdentity(
    BuildContext ctx,
    CommunityHubProvider hub,
  ) async {
    final fence = CommunitySessionFence(hub);
    try {
      final walletProvider = ctx.read<WalletProvider?>();
      final prefs = await SharedPreferences.getInstance();
      if (!ctx.mounted || !fence.isCurrent) return false;
      final walletAddress = StoredWalletAddress.read(
          prefs, const <String>['wallet', 'wallet_address', 'walletAddress']);
      if (walletAddress == null || walletAddress.isEmpty) {
        if (!ctx.mounted) return false;
        final l10n = AppLocalizations.of(ctx)!;
        final canPost = await const ContextualAuthGate().ensureAuthenticated(
          ctx,
          requirements: ProtectedActionRequirements.participant,
          actionLabel: l10n.communityComposeAuthAction,
          returnRoute: '/community',
          sourceScreen: 'community_screen',
          onAuthJourneyStarted: () =>
              hub.rememberComposeIntentForAuth(CommunityComposeIntent.post),
        );
        if (!canPost || !ctx.mounted || !fence.isCurrent) return false;
        if (!ctx.read<ProfileProvider>().isSignedIn) return false;
        return true;
      }
      final api = BackendApiService();
      await api.restoreExistingSession(allowRefresh: false);
      if (!fence.isCurrent) return false;
      final currentAuthWallet =
          (api.getCurrentAuthWalletAddress() ?? '').trim();
      final hasMatchingSession = (api.getAuthToken() ?? '').trim().isNotEmpty &&
          WalletUtils.equals(currentAuthWallet, walletAddress);
      if (!hasMatchingSession) {
        final signerReady = walletProvider != null &&
            walletProvider.canTransact &&
            WalletUtils.equals(
              walletProvider.currentWalletAddress,
              walletAddress,
            );
        if (!signerReady) {
          throw StateError(
            'A ready signer is required to authenticate posting.',
          );
        }
        final sessionReady =
            await walletProvider.ensureBackendSessionForActiveSigner(
          walletAddress: walletAddress,
        );
        if (!fence.isCurrent) return false;
        if (!sessionReady) {
          throw StateError(
            'A ready signer is required to authenticate posting.',
          );
        }
      }
      return true;
    } catch (e) {
      if (!fence.isCurrent) return false;
      if (kDebugMode) {
        debugPrint('CommunityScreen: wallet auth failed: $e');
      }
      if (!ctx.mounted) return false;
      final l10n = AppLocalizations.of(ctx)!;
      ScaffoldMessenger.of(ctx).showKubusSnackBar(
        SnackBar(content: Text(l10n.communityUnableToAuthenticateToast)),
      );
      return false;
    }
  }

  String _resolveComposerPostType(_CommunityPostComposerDraft composerDraft) {
    return communityComposerPostType(
      hasImage: composerDraft.media.hasImages,
      hasVideo: composerDraft.media.hasVideos,
    );
  }

  Future<CommunityPost> _submitCommunityPost({
    required BuildContext pageContext,
    required _CommunityPostComposerDraft composerDraft,
    required CommunityHubProvider hub,
    required CommunityPostDraft draft,
    required String content,
    required List<String> mediaUrls,
  }) async {
    final location = draft.location;
    final locationLabel = draft.locationLabel ?? location?.name;
    final artworkId = draft.artwork?.id;
    final subjectType = draft.subjectType;
    final subjectId = draft.subjectId;
    final postType = _resolveComposerPostType(composerDraft);
    final tags = draft.tags;
    final mentions = draft.mentions;
    final category = draft.category.isNotEmpty ? draft.category : 'post';

    if (draft.targetGroup != null) {
      final created = await hub.submitGroupPost(
        draft.targetGroup!.id,
        content: content,
        idempotencyKey: composerDraft.media.submissionKey,
        mediaUrls: mediaUrls.isEmpty ? null : mediaUrls,
        artworkId: artworkId,
        subjectType: subjectType,
        subjectId: subjectId,
        subjects: draft.subjects,
        postType: postType,
        category: category,
        tags: tags,
        mentions: mentions,
        location: location,
        locationLabel: locationLabel,
      );
      if (created == null) {
        throw Exception('Group post creation failed');
      }
      return created;
    }

    return pageContext
        .read<CommunityInteractionsProvider>()
        .createCommunityPost(
          content: content,
          idempotencyKey: composerDraft.media.submissionKey,
          mediaUrls: mediaUrls.isEmpty ? null : mediaUrls,
          artworkId: artworkId,
          subjectType: subjectType,
          subjectId: subjectId,
          subjects: draft.subjects,
          postType: postType,
          category: category,
          tags: tags,
          mentions: mentions,
          location: location,
          locationName: locationLabel,
          locationLat: location?.lat,
          locationLng: location?.lng,
          normalizePost: (created) => _mergeDraftSubject(created, draft),
        );
  }

  /// Publishes the composer once. The flag is set synchronously, so a second tap
  /// during account checks cannot start a second post.
  Future<void> _submitComposer({
    required BuildContext pageContext,
    required _CommunityPostComposerDraft composerDraft,
    required StateSetter setPageState,
    required CommunityHubProvider hub,
    required ValueChanged<CommunityPost> onPublished,
  }) async {
    if (composerDraft.isSubmitting) return;
    final fence = CommunitySessionFence(hub);
    composerDraft.isSubmitting = true;
    if (pageContext.mounted) {
      setPageState(() => composerDraft.failureMessage = null);
    }
    try {
      await _runComposerSubmit(
        pageContext: pageContext,
        composerDraft: composerDraft,
        setPageState: setPageState,
        hub: hub,
        onPublished: onPublished,
      );
    } finally {
      if (fence.isCurrent && pageContext.mounted) {
        setPageState(() {
          composerDraft.isSubmitting = false;
          composerDraft.isPosting = false;
        });
      }
    }
  }

  Future<void> _runComposerSubmit({
    required BuildContext pageContext,
    required _CommunityPostComposerDraft composerDraft,
    required StateSetter setPageState,
    required CommunityHubProvider hub,
    required ValueChanged<CommunityPost> onPublished,
  }) async {
    final fence = CommunitySessionFence(hub);
    void update(VoidCallback change) {
      if (pageContext.mounted && fence.isCurrent) setPageState(change);
    }

    final messenger = ScaffoldMessenger.of(pageContext);
    final l10n = AppLocalizations.of(pageContext)!;
    final appModeProvider =
        Provider.of<AppModeProvider?>(pageContext, listen: false);
    final submittedBody = composerDraft.bodyController.text;
    final content = submittedBody.trim();
    if (content.isEmpty && composerDraft.media.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityComposerAddContentToast)),
      );
      return;
    }

    if (communityPostExceedsLimit(content)) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.communityComposerCharacterLimitExceeded(
              kCommunityPostMaxCharacters,
            ),
          ),
        ),
      );
      return;
    }

    final submissionDraft = composerDraft.details;
    final submissionDraftRevision = hub.draftRevision;
    final groupName = submissionDraft.targetGroup?.name;
    final isGroupPost = submissionDraft.targetGroup != null;

    if (!await _ensurePostingIdentity(pageContext, hub) || !fence.isCurrent) {
      return;
    }
    if (appModeProvider?.isIpfsFallbackMode ?? false) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            appModeProvider!.unavailableMessageFor(
              l10n.communityPostingFeatureLabel,
            ),
          ),
        ),
      );
      return;
    }

    update(() => composerDraft.isPosting = true);
    var submittedDraftCleared = false;

    try {
      final api = BackendApiService();
      final createdPost = await composerDraft.media.publish<CommunityPost>(
        upload: (item, isCurrentSession) => uploadCommunityComposerMediaItem(
          api,
          item,
          isCurrentSession: isCurrentSession,
        ),
        submit: (mediaUrls) async {
          final created = await _submitCommunityPost(
            pageContext: pageContext,
            composerDraft: composerDraft,
            hub: hub,
            draft: submissionDraft,
            content: content.isEmpty
                ? communityComposerMediaFallbackCaption(
                    l10n,
                    hasImages: composerDraft.media.hasImages,
                    hasVideos: composerDraft.media.hasVideos,
                  )
                : content,
            mediaUrls: mediaUrls,
          );
          // The words are sent, whether the page is still there or not.
          if (fence.isCurrent) {
            submittedDraftCleared =
                hub.resetDraftIfRevision(submissionDraftRevision);
          }
          return created;
        },
      );

      if (!fence.isCurrent) throw const CommunitySessionChanged();
      if (mounted) {
        _handlePostSuccess(
          createdPost,
          isGroupPost: isGroupPost,
          draft: submissionDraft,
          submittedDraftCleared: submittedDraftCleared,
          composerDraft: composerDraft,
        );
      }
      onPublished(createdPost);
      if (pageContext.mounted) {
        closeKubusRoute(pageContext);
      }
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            isGroupPost
                ? l10n.communityComposerSharedInGroupToast(
                    groupName ?? l10n.communityGroupFallbackName)
                : l10n.communityComposerPostCreatedToast,
          ),
        ),
      );
    } on CommunityPublishCancelled {
      return;
    } on CommunitySessionChanged {
      return;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('CommunityScreen: create post failed: $e');
      }
      if (!pageContext.mounted || !fence.isCurrent) return;
      update(
        () => composerDraft.failureMessage = communityComposerFailureMessage(
          l10n,
          e,
          unuploadedMediaCount: composerDraft.media.hasFailedUploads
              ? composerDraft.media.unuploadedCount
              : null,
        ),
      );
    }
  }

  CommunityPost _mergeDraftSubject(
    CommunityPost createdPost,
    CommunityPostDraft draft,
  ) {
    final createdType = (createdPost.subjectType ?? '').trim();
    final createdId = (createdPost.subjectId ?? '').trim();
    final draftType = (draft.subjectType ?? '').trim();
    final draftId = (draft.subjectId ?? '').trim();
    final draftSubjects = draft.subjects;

    var resolved = createdPost;
    final needsType = createdType.isEmpty;
    final needsId = createdId.isEmpty;
    if ((needsType || needsId) && draftType.isNotEmpty && draftId.isNotEmpty) {
      resolved = resolved.copyWith(
        subjectType: needsType ? draftType : createdType,
        subjectId: needsId ? draftId : createdId,
        subjects:
            createdPost.subjects.isEmpty ? draftSubjects : createdPost.subjects,
        artwork: (draftType == 'artwork' && draft.artwork != null)
            ? draft.artwork
            : resolved.artwork,
      );
    } else if (createdPost.subjects.isEmpty && draftSubjects.isNotEmpty) {
      resolved = resolved.copyWith(subjects: draftSubjects);
    } else if (createdType == 'artwork' &&
        resolved.artwork == null &&
        draft.artwork != null &&
        draft.artwork!.id == createdId) {
      resolved = resolved.copyWith(artwork: draft.artwork);
    }

    return resolved;
  }

  void _handlePostSuccess(
    CommunityPost createdPost, {
    required bool isGroupPost,
    required CommunityPostDraft draft,
    required bool submittedDraftCleared,
    required _CommunityPostComposerDraft composerDraft,
  }) {
    final subjectProvider =
        Provider.of<CommunitySubjectProvider>(context, listen: false);
    final resolvedPost = _mergeDraftSubject(createdPost, draft);
    final achievementResult = resolvedPost.achievementResult;
    if (achievementResult != null) {
      context.read<TaskProvider>().applyAchievementResult(achievementResult);
      showBadgeUnlocked(
        context,
        achievementResult.unlocked,
        onView: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AchievementsPage()),
        ),
      );
    }
    if (!mounted) return;
    subjectProvider.primeFromPosts([resolvedPost]);
    final restartFirstLoad = !isGroupPost && _timeline.loading;
    _applyState(() {
      if (restartFirstLoad) {
        _timeline.reset();
      } else if (!isGroupPost) {
        if (resolvedPost.id.isNotEmpty) {
          _recentlyCreatedPostIds.add(resolvedPost.id);
        }
        final updated = [resolvedPost, ..._communityPosts];
        _communityPosts = updated;
        if (_activeFeed == CommunityFeedType.following) {
          _followingFeedPosts = updated;
        } else {
          _discoverFeedPosts = updated;
        }
      }
      if (submittedDraftCleared) {
        composerDraft.bodyController.clear();
        composerDraft.media.clear();
      }
    });
    if (restartFirstLoad) unawaited(_loadCommunityData());
  }

  // Interaction methods
  void _toggleLike(int index) async {
    if (index >= _communityPosts.length) {
      return;
    }

    final post = _communityPosts[index];
    // A like confirmed on this post is still in flight: a tap now would take
    // the like back while the server is recording it.
    if (_likeSettlements.isInFlight(post.id)) return;
    final wasLiked = post.isLiked;
    final l10n = AppLocalizations.of(context)!;
    final pending = readPendingActionsOrNull(context);
    final interactions =
        Provider.of<CommunityInteractionsProvider>(context, listen: false);
    final fence = CommunitySessionFence(interactions);
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonLikes.toLowerCase(),
      // The visitor returns to the feed they tapped; the confirmed like is
      // applied to its card. Returning to the post opened a second screen
      // that showed the pre-like state.
      returnRoute: '/community',
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: 'community_feed',
      onAuthJourneyStarted: () =>
          pending?.rememberFocusReturn('like:${post.id}'),
    );
    if (!authenticated || !mounted || !fence.isCurrent) return;
    try {
      final confirmedLike = await interactions.togglePostLike(post);

      if (!mounted || !fence.isCurrent || (!wasLiked && !confirmedLike)) {
        return;
      }
      // Rebuild UI to reflect the updated post state
      _applyState(() {});

      // Show feedback message
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(!wasLiked
              ? l10n.postDetailPostLikedToast
              : l10n.postDetailLikeRemovedToast),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!fence.isCurrent) return;
      if (kDebugMode) {
        debugPrint('CommunityScreen: togglePostLike failed: $e');
      }
      // CommunityService performs rollback on error; ensure UI is refreshed
      _applyState(() {});
      if (!mounted) return;

      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityToggleLikeFailedToast),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// Every copy of the post in the feed's lists, once each.
  Iterable<CommunityPost> _feedCopiesOf(String postId) sync* {
    final seen = Set<CommunityPost>.identity();
    for (final list in <List<CommunityPost>>[
      _followingFeedPosts,
      _discoverFeedPosts,
      _communityPosts,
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
    final fence = CommunitySessionFence(interactions);
    final copies = _feedCopiesOf(postId).toList(growable: false);
    if (copies.isEmpty) return;
    unawaited(interactions.refreshPostStates(copies, force: true).then((_) {
      if (mounted && fence.isCurrent) _applyState(() {});
    }));
  }

  void _showPostLikes(String postId) {
    final l10n = AppLocalizations.of(context)!;
    _showLikesDialog(
      title: l10n.communityPostLikesTitle,
      loader: () =>
          context.read<CommunityInteractionsProvider>().loadPostLikes(postId),
    );
  }

  void _showLikesDialog(
      {required String title,
      required Future<List<CommunityLikeUser>> Function() loader}) {
    showCommunityLikesSheet(
      context: context,
      title: title,
      loader: loader,
      formatTimeAgo: _getTimeAgo,
      errorMessage:
          AppLocalizations.of(context)!.postDetailLoadLikesFailedMessage,
      unnamedUserLabel: 'Unnamed User',
      showDetailedError: true,
      allowFabricatedFallback: true,
    );
  }

  void _toggleBookmark(int index) async {
    if (index >= _communityPosts.length) return;

    final post = _communityPosts[index];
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
      sourceScreen: 'community_feed',
    );
    if (!authenticated || !mounted || !fence.isCurrent) return;
    try {
      await CommunityPostSaveController.toggle(context, post);
      if (!mounted || !fence.isCurrent) return;

      _applyState(() {});

      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            post.isBookmarked
                ? l10n.communityBookmarkAddedToast
                : l10n.communityBookmarkRemovedToast,
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (error) {
      if (!fence.isCurrent) return;
      if (kDebugMode) {
        debugPrint('CommunityScreen: bookmark toggle failed: $error');
      }
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.communityBookmarkUpdateFailedToast),
          duration: const Duration(seconds: 2),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}
