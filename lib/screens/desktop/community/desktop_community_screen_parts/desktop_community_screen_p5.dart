part of '../desktop_community_screen.dart';

// Extracted from desktop_community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopCommunityScreenStatePart5 on _DesktopCommunityScreenState {
  Future<void> _showMentionPicker(CommunityHubProvider hub) async {
    final fence = CommunitySessionFence(hub);
    final selectedHandle = await _presentMentionPickerDialog();
    if (selectedHandle == null || selectedHandle.isEmpty || !fence.isCurrent) {
      return;
    }
    hub.addMention(selectedHandle);
    if (mounted) _applyState(() {});
  }

  Future<String?> _presentMentionPickerDialog() async {
    final controller = TextEditingController();
    List<Map<String, dynamic>> results = <Map<String, dynamic>>[];
    bool isLoading = false;
    String? errorMessage;
    Timer? debounce;

    final selection = await showKubusDialog<String>(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> runSearch(String query) async {
              if (query.length < 2) {
                setDialogState(() {
                  results = <Map<String, dynamic>>[];
                  isLoading = false;
                  errorMessage = null;
                });
                return;
              }
              setDialogState(() {
                isLoading = true;
                errorMessage = null;
              });
              try {
                final response = await _backendApi.search(
                  query: query,
                  type: 'profiles',
                  limit: 12,
                );
                if (!context.mounted) return;
                final parsed = _parseProfileSearchResults(response);
                setDialogState(() {
                  results = parsed;
                  isLoading = false;
                  errorMessage = parsed.isEmpty
                      ? AppLocalizations.of(context)!
                          .desktopCommunitySearchNoResults
                      : null;
                });
              } catch (e) {
                debugPrint('Mention picker search failed: $e');
                if (!context.mounted) return;
                setDialogState(() {
                  isLoading = false;
                  results = <Map<String, dynamic>>[];
                  errorMessage = AppLocalizations.of(context)!
                      .desktopCommunitySearchFailedTryAgain;
                });
              }
            }

            return KubusAlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KubusRadius.lg)),
              title: Text(
                AppLocalizations.of(context)!
                    .desktopCommunityMentionDialogTitle,
                style: KubusTextStyles.sectionTitle.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      style: KubusTypography.inter(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      cursorColor: Theme.of(context).colorScheme.onSurface,
                      decoration: InputDecoration(
                        hintText: AppLocalizations.of(context)!
                            .desktopCommunitySearchPeopleHint,
                        prefixIcon: Icon(
                          Icons.search,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.72),
                        ),
                        suffixIcon: controller.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.clear),
                                color: Theme.of(context).colorScheme.onSurface,
                                onPressed: () {
                                  controller.clear();
                                  setDialogState(() {
                                    results = <Map<String, dynamic>>[];
                                    errorMessage = null;
                                  });
                                },
                              ),
                      ),
                      onChanged: (value) {
                        debounce?.cancel();
                        final query = value.trim();
                        if (query.length < 2) {
                          setDialogState(() {
                            results = <Map<String, dynamic>>[];
                            isLoading = false;
                            errorMessage = null;
                          });
                          return;
                        }
                        debounce = Timer(const Duration(milliseconds: 275), () {
                          unawaited(runSearch(query));
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 260,
                      child: isLoading
                          ? const Center(child: InlineLoading(tileSize: 4))
                          : results.isEmpty
                              ? Center(
                                  child: Text(
                                    controller.text.trim().length < 2
                                        ? AppLocalizations.of(context)!
                                            .desktopCommunitySearchMinCharsHint
                                        : (errorMessage ??
                                            AppLocalizations.of(context)!
                                                .desktopCommunitySearchNoResults),
                                    style: KubusTextStyles.sectionSubtitle
                                        .copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: results.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: KubusSpace.s8),
                                  itemBuilder: (_, index) {
                                    final profile = results[index];
                                    final wallet = (profile['wallet_address'] ??
                                                profile['wallet'] ??
                                                profile['id'])
                                            ?.toString() ??
                                        '';
                                    final profileIdentity =
                                        ProfileIdentityData.fromProfileMap(
                                      profile,
                                      fallbackLabel:
                                          l10n.desktopHomeCreatorFallbackName,
                                      fallbackUserId: wallet,
                                    );
                                    void selectProfile() {
                                      Navigator.of(dialogContext).pop(
                                        profileIdentity.username != null &&
                                                profileIdentity
                                                    .username!.isNotEmpty
                                            ? profileIdentity.username
                                            : wallet,
                                      );
                                    }

                                    final type = KubusFamilyType.of(context);
                                    final colors =
                                        KubusFamilyColors.of(context);
                                    return KubusPressable(
                                      label: [
                                        profileIdentity.label,
                                        if (profileIdentity.username != null)
                                          profileIdentity.username!,
                                      ].join(', '),
                                      onPressed: selectProfile,
                                      focusGap: 0,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: KubusSpace.s55,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: KubusSpace.s8,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: ProfileIdentitySummary(
                                                  identity: profileIdentity,
                                                  layout:
                                                      ProfileIdentityLayout.row,
                                                  avatarRadius: KubusSpace.s21,
                                                  allowFabricatedFallback: true,
                                                  titleStyle: type.rowTitle,
                                                  subtitleStyle:
                                                      type.smallStrong.copyWith(
                                                    color: colors.secondary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(
                                                  width: KubusSpace.s13),
                                              Icon(
                                                Icons.person_add_alt_1_outlined,
                                                size: 18,
                                                color: colors.secondary,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(AppLocalizations.of(context)!.commonCancel),
                ),
                TextButton(
                  onPressed: controller.text.trim().isEmpty
                      ? null
                      : () => Navigator.of(dialogContext)
                          .pop(_sanitizeHandle(controller.text)),
                  child: Text(AppLocalizations.of(context)!
                      .desktopCommunityAddHandleButtonLabel),
                ),
              ],
            );
          },
        );
      },
    );

    debounce?.cancel();
    controller.dispose();
    final sanitized = _sanitizeHandle(selection ?? '');
    return sanitized.isEmpty ? null : sanitized;
  }

  String _sanitizeHandle(Object? raw) {
    final value = (raw ?? '').toString().trim();
    if (value.isEmpty) return '';
    return value.replaceFirst(RegExp(r'^@+'), '');
  }

  /// Sends the inline composer once. The flag is set before the first await, so
  /// a second tap during the sign-in check cannot start a second post.
  Future<void> _submitInlinePost() async {
    if (_composerSubmitInFlight) return;
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    _composerSubmitInFlight = true;
    try {
      await _runInlinePost(fence);
    } finally {
      if (fence.isCurrent) _composerSubmitInFlight = false;
    }
  }

  Future<void> _retryProfileThenInlinePost() =>
      _retryProfileThenSubmit(_submitInlinePost);

  Future<void> _runInlinePost(CommunitySessionFence fence) async {
    if (communityPostExceedsLimit(_composeController.text)) {
      _showComposerTextLimitToast(AppLocalizations.of(context)!);
      return;
    }
    if (!_canSubmitComposer) return;
    // Guests see the contextual account surface; their draft stays in the
    // composer so posting can continue after sign-in.
    final canPost = await ensureCommunityComposeAccess(
      context,
      intent: CommunityComposeIntent.post,
      actionLabel: AppLocalizations.of(context)!.communityComposeAuthAction,
      sourceScreen: 'desktop_community_screen',
    );
    if (!canPost || !mounted || !fence.isCurrent) return;
    // A signed-in account posts with or without a wallet. While its profile has
    // not loaded the draft stays in the composer and says so.
    final profile = context.read<ProfileProvider>();
    if (profile.currentUser == null) {
      _applyState(() => _composerFailureMessage =
          AppLocalizations.of(context)!.commonDidNotLoad);
      return;
    }
    if (!mounted) return;
    final appModeProvider =
        Provider.of<AppModeProvider?>(context, listen: false);
    if (appModeProvider?.isIpfsFallbackMode ?? false) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(appModeProvider!.unavailableMessageFor('Posting')),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final interactions = context.read<CommunityInteractionsProvider>();
    _postingBackMessageShown = false;
    _applyState(() {
      _isPosting = true;
      _composerFailureMessage = null;
    });
    _startBackHold();

    try {
      final hub = Provider.of<CommunityHubProvider>(context, listen: false);
      hub.setDraftCategory(_selectedCategory);

      final rawContent = _composeController.text.trim();
      final postType = communityComposerPostType(
        hasImage: _composerMedia.hasImages,
        hasVideo: _composerMedia.hasVideos,
      );

      final draft = hub.draft;
      final draftRevision = hub.draftRevision;
      var submittedDraftCleared = false;
      // At once, as the page may be gone by now and its composer with it: the
      // words are sent, not a draft any more.
      void clearSubmittedDraft() {
        if (!fence.isCurrent) return;
        submittedDraftCleared = hub.resetDraftIfRevision(draftRevision);
      }

      final location = draft.location;
      final locationName =
          _selectedLocation ?? draft.locationLabel ?? location?.name;

      final api = BackendApiService();
      final createdPost = await _composerMedia.publish<CommunityPost>(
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
            final groupPost = await hub.submitGroupPost(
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
            if (groupPost == null) {
              throw Exception('Group post creation failed');
            }
            clearSubmittedDraft();
            return groupPost;
          }
          final post = await interactions.createCommunityPost(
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
          clearSubmittedDraft();
          return post;
        },
      );
      if (!fence.isCurrent) throw const CommunitySessionChanged();
      final achievementResult = createdPost.achievementResult;
      if (achievementResult != null && mounted) {
        context.read<TaskProvider>().applyAchievementResult(achievementResult);
        showBadgeUnlocked(
          context,
          achievementResult.unlocked,
          onView: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AchievementsPage()),
          ),
        );
      }

      if (mounted) {
        // Clear composer state
        if (submittedDraftCleared) {
          _composeController.clear();
          _composerMedia.clear();
          _selectedLocation = null;
          _selectedCategory = 'post';
        }

        _applyState(() {
          _isPosting = false;
          _composerFailureMessage = null;
          if (submittedDraftCleared) _isComposerExpanded = false;
        });

        // A publication during the first read replaces that read from scratch.
        final timeline =
            _tabs[_tabController.index] == 'following' ? _following : _discover;
        final restartFirstLoad = timeline.loading;
        if (restartFirstLoad) timeline.reset();
        if (restartFirstLoad) {
          _loadActiveFeed();
        } else {
          _loadDiscoverFeed();
        }

        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!
                .desktopCommunityPostPublishedToast),
            behavior: SnackBarBehavior.floating,
            backgroundColor:
                Provider.of<ThemeProvider>(context, listen: false).accentColor,
          ),
        );
      }
    } on CommunityPublishCancelled {
      return;
    } on CommunitySessionChanged {
      return;
    } catch (e) {
      if (!fence.isCurrent) return;
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _applyState(() => _composerFailureMessage =
            AppConfig.web3Enabled && isCommunityWalletRequiredError(e)
                ? l10n.communityPostingNeedsWalletToast
                : communityComposerFailureMessage(
                    l10n,
                    e,
                    unuploadedMediaCount: _composerMedia.hasFailedUploads
                        ? _composerMedia.unuploadedCount
                        : null,
                    fallback: l10n.communityComposerSendFailedInline,
                  ));
      }
    } finally {
      if (mounted && fence.isCurrent) {
        _endBackHold();
        _applyState(() => _isPosting = false);
      }
    }
  }

  void _appendComposerToken(String token) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return;
    final existing = _composeController.text.trimRight();
    final updated = existing.isEmpty ? trimmed : '$existing $trimmed';
    _applyState(() {
      _composeController.text = '$updated ';
    });
  }

  List<Map<String, dynamic>> _normalizeTrendingTopics(
      List<Map<String, dynamic>> raw,
      {required bool communityTags}) {
    final normalized = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final entry in raw) {
      final tag = _extractTrendingTag(entry);
      if (tag == null) continue;
      final key = tag.toLowerCase();
      if (seen.contains(key)) continue;
      // The fallback ranks searches. A search frequency isn't a post count.
      final countValue =
          entry['post_count'] ?? (communityTags ? entry['count'] : null) ?? 0;
      final numCount = countValue is num
          ? countValue
          : num.tryParse(countValue.toString()) ?? 0;
      normalized.add({'tag': tag, 'count': numCount});
      seen.add(key);
    }
    return normalized;
  }

  String? _extractTrendingTag(Map<String, dynamic> topic) {
    final rawTerm =
        topic['tag'] ?? topic['term'] ?? topic['query'] ?? topic['search'];
    if (rawTerm == null) return null;
    final type = (topic['type'] ?? topic['category'] ?? topic['kind'] ?? '')
        .toString()
        .toLowerCase();
    final rawString = rawTerm.toString().trim();
    if (rawString.isEmpty) return null;
    if (rawString.startsWith('@')) return null;

    if (type.isNotEmpty &&
        type != 'tag' &&
        type != 'tags' &&
        type != 'hashtag') {
      if (!rawString.startsWith('#') && topic['tag'] == null) {
        return null;
      }
    }

    final sanitized = _sanitizeTagValue(rawString);
    return sanitized;
  }

  String? _sanitizeTagValue(Object? raw) {
    if (raw == null) return null;
    var value = raw.toString().trim();
    if (value.isEmpty) return null;
    value = value.replaceFirst(RegExp(r'^#+'), '');
    value = value.replaceAll(RegExp(r'\s+'), '');
    if (value.isEmpty) return null;
    if (!RegExp(r'[a-zA-Z0-9_-]').hasMatch(value)) return null;
    return value;
  }

  List<Map<String, dynamic>> _buildFallbackTrendingTopics() {
    final combinedPosts = <CommunityPost>[];
    combinedPosts
      ..addAll(_discoverPosts)
      ..addAll(_followingPosts);
    try {
      final communityProvider = context.read<CommunityHubProvider>();
      combinedPosts.addAll(communityProvider.artFeedPosts);
    } catch (_) {}
    if (combinedPosts.isEmpty) return const [];

    final counts = <String, Map<String, dynamic>>{};
    final seenPosts = <String>{};
    for (final post in combinedPosts) {
      if (!seenPosts.add(post.id)) continue;
      final seenTags = <String>{};
      for (final tag in post.tags) {
        final sanitized = _sanitizeTagValue(tag);
        if (sanitized == null) continue;
        final key = sanitized.toLowerCase();
        if (!seenTags.add(key)) continue;
        final existing =
            counts.putIfAbsent(key, () => {'tag': sanitized, 'count': 0});
        existing['count'] = (existing['count'] as int) + 1;
      }
    }

    final sorted = counts.values.toList()
      ..sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
    return sorted;
  }

  List<CommunityPost> _sortPosts(List<CommunityPost> posts, String sortMode) {
    if (posts.length <= 1) return posts;
    final normalized = sortMode.toLowerCase();
    if (normalized == 'hybrid') {
      return List<CommunityPost>.from(posts);
    }
    final sorted = List<CommunityPost>.from(posts);
    if (normalized == 'popularity' || normalized == 'popular') {
      sorted.sort((a, b) => _popularityScore(b).compareTo(_popularityScore(a)));
    } else {
      sorted.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    }
    return sorted;
  }

  double _popularityScore(CommunityPost post) {
    final likes = post.likeCount.toDouble();
    final comments = post.commentCount.toDouble();
    final shares = post.shareCount.toDouble();
    final views = post.viewCount.toDouble();
    final hoursOld = DateTime.now().difference(post.timestamp).inMinutes / 60.0;
    final recencyBoost = math.max(0, 72 - hoursOld);
    return (likes * 4) +
        (comments * 6) +
        (shares * 5) +
        (views * 0.25) +
        recencyBoost;
  }

  List<CommunityPost> _filterLocalPostsByTag(String tag) {
    final key = _sanitizeTagValue(tag)?.toLowerCase() ?? tag.toLowerCase();
    final List<CommunityPost> local = [];
    local
      ..addAll(_discoverPosts)
      ..addAll(_followingPosts);
    try {
      local.addAll(context.read<CommunityHubProvider>().artFeedPosts);
    } catch (_) {}
    return local.where((post) {
      return post.tags.any((t) {
        final normalized =
            _sanitizeTagValue(t)?.toLowerCase() ?? t.toLowerCase();
        return normalized == key;
      });
    }).toList();
  }

  List<Map<String, dynamic>> _dedupeSuggestedProfiles(
      List<Map<String, dynamic>> source,
      {int take = 8}) {
    if (source.isEmpty) return const [];
    final seen = <String>{};
    final deduped = <Map<String, dynamic>>[];
    for (final entry in source) {
      if (entry.isEmpty) continue;
      final key = <Object?>[
        entry['walletAddress'],
        entry['wallet_address'],
        entry['wallet'],
        entry['id'],
        entry['username'],
      ]
          .map((value) => value?.toString().trim() ?? '')
          .firstWhere((value) => value.isNotEmpty, orElse: () => '')
          .toLowerCase();
      if (key.isEmpty || seen.contains(key)) continue;
      seen.add(key);
      deduped.add(entry);
      if (deduped.length >= take) break;
    }
    return deduped;
  }

  Widget _suggestion(Map<String, dynamic> artist) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final entityType =
        (artist['entityType'] ?? PromotionEntityType.profile.apiValue)
            .toString();
    final isInstitutionSuggestion =
        entityType == PromotionEntityType.institution.apiValue;
    final rawWallet = (artist['walletAddress'] ??
            artist['wallet_address'] ??
            artist['wallet'])
        ?.toString();
    final canonicalWallet = WalletUtils.looksLikeWallet(rawWallet) &&
            !WalletUtils.isAccountUuid(rawWallet)
        ? WalletUtils.canonical(rawWallet)
        : '';
    final rawId = (artist['id'] ?? '').toString().trim();
    final hasExplicitUsername = const <String>[
      'username',
      'handle',
      'userName',
      'user_name',
    ].any((key) => (artist[key]?.toString() ?? '').trim().isNotEmpty);
    final idWallet = !isInstitutionSuggestion &&
            !hasExplicitUsername &&
            WalletUtils.looksLikeWallet(rawId) &&
            !WalletUtils.isAccountUuid(rawId)
        ? WalletUtils.canonical(rawId)
        : '';
    final resolvedWallet =
        canonicalWallet.isNotEmpty ? canonicalWallet : idWallet;
    final handle =
        (artist['username'] ?? artist['handle'] ?? resolvedWallet).toString();
    final institutionId =
        (artist['institutionId'] ?? artist['id'])?.toString() ?? '';
    final profileTargetId = artist['profileTargetId']?.toString();
    final walletAddress = resolvedWallet.isEmpty ? null : resolvedWallet;
    final navigationId = isInstitutionSuggestion
        ? institutionId
        : ((profileTargetId != null && profileTargetId.isNotEmpty)
            ? profileTargetId
            : ((walletAddress ?? artist['id'])?.toString() ?? handle));
    final canFollow = resolvedWallet.isNotEmpty &&
        !context.read<ProfileProvider>().isCurrentAccount(resolvedWallet);
    final isFollowing = canFollow && _followingWallets.contains(resolvedWallet);
    final followingActionKey =
        '${context.read<CommunityHubProvider>().session}:$resolvedWallet';
    final isFollowBusy =
        canFollow && _followRequestsInFlight.contains(followingActionKey);
    final identity = ProfileIdentityData.fromProfileMap(
      <String, dynamic>{
        ...artist,
        'walletAddress': resolvedWallet,
        'wallet': resolvedWallet,
      },
      fallbackLabel: l10n.desktopHomeCreatorFallbackName,
      fallbackUserId: navigationId,
    ).copyWith(walletSeed: resolvedWallet);
    final VoidCallback? openSuggestion = isInstitutionSuggestion
        ? (navigationId.isEmpty && walletAddress == null
            ? null
            : () => InstitutionNavigation.open(
                  context,
                  institutionId: navigationId,
                  profileTargetId: profileTargetId,
                  title: identity.label,
                  openProfileTarget: (profileTargetId) => _openUserProfile(
                    userId: profileTargetId,
                    username: identity.username,
                  ),
                ))
        : (navigationId.isEmpty
            ? null
            : () => _openUserProfile(
                  userId: navigationId,
                  username: identity.username,
                ));

    final person = _railEntry(
        identity.label, handle.isEmpty ? '' : '@$handle', openSuggestion,
        leading: isInstitutionSuggestion
            ? KubusIdentityAvatar.forInstitution(identity,
                institutionId: institutionId, cornerRadiusFactor: 0, radius: 17)
            : KubusIdentityAvatar.fromIdentity(identity,
                wallet: resolvedWallet,
                subjectId: navigationId,
                fetchMissingAvatar: false,
                cornerRadiusFactor: 0,
                showStatusIndicator: false,
                radius: 17));
    if (!canFollow) return person;
    final follow = TextButton(
        style: TextButton.styleFrom(
            shape: const RoundedRectangleBorder(),
            minimumSize: const Size.square(48)),
        onPressed: isFollowBusy
            ? null
            : () => _toggleSuggestedFollow(
                walletAddress: resolvedWallet, displayName: identity.label),
        child: Text(
            isFollowing
                ? l10n.desktopCommunityFollowingButton
                : l10n.desktopCommunityFollowButton,
            style: isFollowing ? type.smallStrong : type.link));
    return LayoutBuilder(
        builder: (context, box) =>
            box.maxWidth < MediaQuery.textScalerOf(context).scale(240)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [person, follow])
                : Row(children: [Expanded(child: person), follow]));
  }

  /// The place a post would carry, typed here or held by the shared draft.
  String? get _composerPlace {
    final draft = context.read<CommunityHubProvider>().draft;
    return _selectedLocation ?? draft.locationLabel ?? draft.location?.name;
  }

  /// Every way out of the composer. The words stay for the next time; pictures
  /// and a place are dropped, so they are asked about first. False when the
  /// person stays. Whoever asks while the question stands gets its answer.
  Future<bool> _closeComposer() =>
      _closing ??= _askAndClose().whenComplete(() => _closing = null);

  Future<bool> _askAndClose() async {
    if (_holdsBack) {
      _showCreatorStillSaving();
      return false;
    }
    if ((_composerMedia.isNotEmpty || _composerPlace != null) &&
        !await CreatorUnsavedGuard.askToLeave(context,
            body: AppLocalizations.of(context)!.communityComposerLeaveBody)) {
      return false;
    }
    // Gone meanwhile: nothing is left to close, and the answer stands.
    if (!mounted) return true;
    if (_holdsBack) {
      _showCreatorStillSaving();
      return false;
    }
    final hub = context.read<CommunityHubProvider>();
    _applyState(() {
      _showComposeDialog = false;
      _composerMedia.clear();
      _selectedLocation = null;
    });
    if (hub.draft.locationLabel != null || hub.draft.location != null) {
      hub.setDraftLocation(null);
    }
    return true;
  }

  /// Asked by the shell before it takes this page away. Null when neither
  /// composer has anything to say about it.
  Future<bool>? _askBeforeDeparture() {
    if (!mounted) return null;
    final open = _showComposeDialog || _isComposerExpanded;
    if (open && _holdsBack) {
      _showCreatorStillSaving();
      return Future.value(false);
    }
    if (_composerMedia.isNotEmpty || (open && _composerPlace != null)) {
      return _closeComposer();
    }
    // Words alone are kept, so the covering composer lets the person go.
    return _showComposeDialog ? Future.value(true) : null;
  }

  void _showCreatorStillSaving() {
    if (!mounted || _postingBackMessageShown) return;
    _postingBackMessageShown = true;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.creatorStillSaving)),
    );
  }

  Widget _buildComposeDialog(ThemeProvider themeProvider) {
    final hub = Provider.of<CommunityHubProvider>(context);

    return GestureDetector(
      onTap: _closeComposer,
      child: Container(
        color: Colors.black.withValues(alpha: 0.5),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: CommunityComposerSurface(
              width: 560,
              maxHeight: 600,
              backgroundColor: Theme.of(context).colorScheme.surface,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 20,
                ),
              ],
              header: CommunityComposerHeaderBar(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                borderColor: Theme.of(context)
                    .colorScheme
                    .outline
                    .withValues(alpha: 0.1),
                title: Text(
                  AppLocalizations.of(context)!.desktopCommunityCreatePostTitle,
                  style: KubusTextStyles.sectionTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                leading: IconButton(
                  onPressed: _closeComposer,
                  color: Theme.of(context).colorScheme.onSurface,
                  icon: const KubusIcon(KubusGlyph.close, size: 24),
                  tooltip: AppLocalizations.of(context)!.commonClose,
                ),
              ),
              bodyPadding: const EdgeInsets.all(KubusSpacing.lg),
              body: CommunityComposerFormBody(
                category: _buildCategorySelector(),
                target: _buildGroupAttachmentCard(hub),
                textField: CommunityComposerTextField(
                  label:
                      AppLocalizations.of(context)!.communityComposerTextLabel,
                  hint: AppLocalizations.of(context)!
                      .desktopCommunityComposerWhatsHappeningHint,
                  controller: _composeController,
                  maxLines: 5,
                  onChanged: (_) => _applyState(() {}),
                  counter: CommunityComposerCharacterCounter(
                    controller: _composeController,
                    alwaysVisible: true,
                  ),
                ),
                metadata: _buildTagMentionRow(),
                attachments: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CommunityComposerAddActions(
                      children: [
                        CommunityComposerMediaAddAction(
                          controller: _composerMedia,
                          glyph: KubusGlyph.camera,
                          label: AppLocalizations.of(context)!
                              .communityComposerMediaAddPhotos,
                          onPressed: _isPosting ? null : _pickPhotos,
                        ),
                        CommunityComposerMediaAddAction(
                          controller: _composerMedia,
                          glyph: KubusGlyph.video,
                          label: AppLocalizations.of(context)!
                              .communityComposerMediaAddVideo,
                          onPressed: _isPosting ? null : _pickVideo,
                        ),
                        CommunityComposerAddAction(
                          glyph: KubusGlyph.link,
                          label: AppLocalizations.of(context)!
                              .communitySubjectSelectPrompt,
                          onPressed:
                              _isPosting ? null : () => _pickSubject(hub),
                        ),
                        CommunityComposerAddAction(
                          glyph: KubusGlyph.locate,
                          label: AppLocalizations.of(context)!
                              .desktopCommunityComposerAddLocationTooltip,
                          onPressed: _isPosting ? null : _pickLocation,
                        ),
                        CommunityComposerAddAction(
                          glyph: KubusGlyph.ar,
                          label: AppLocalizations.of(context)!
                              .desktopCommunityComposerAddArContentTooltip,
                          onPressed: _isPosting ? null : _showARAttachmentInfo,
                        ),
                        CommunityComposerAddAction(
                          glyph: KubusGlyph.star,
                          label: AppLocalizations.of(context)!
                              .desktopCommunityComposerAddEmojiTooltip,
                          onPressed: _isPosting ? null : _showEmojiPicker,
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
                failure: _composerFailureMessage == null
                    ? null
                    : KubusProblemLine(
                        _composerFailureMessage!,
                        retryLabel: AppLocalizations.of(context)!.commonRetry,
                        onRetry: _isPosting ? null : _retryProfileThenPost,
                      ),
                action: CommunityComposerSubmitAction(
                  label: AppLocalizations.of(context)!
                      .communityComposerSubmitPostButton,
                  isLoading: _isPosting,
                  width: 208,
                  onPressed:
                      !_canSubmitComposer || _isPosting ? null : _submitPost,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
