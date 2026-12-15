part of '../desktop_community_screen.dart';

// Extracted from desktop_community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopCommunityScreenStatePart2 on _DesktopCommunityScreenState {
  void _changeTimeline(String tab, {String? sort, bool? arOnly}) {
    final following = tab == 'following';
    final list = following ? _following : _discover;
    final next = sort ?? (following ? _followingSortMode : _discoverSortMode);
    // Invalidate a pending read before requesting a different server order.
    list.reset();
    if (arOnly != null) {
      if (arOnly) {
        _arOnly.add(tab);
      } else {
        _arOnly.remove(tab);
      }
    }
    unawaited(following
        ? _loadFollowingFeed(sortOverride: next)
        : _loadDiscoverFeed(sortOverride: next));
  }

  List<Map<String, dynamic>> _parseProfileSearchResults(
      Map<String, dynamic> payload) {
    final results = <Map<String, dynamic>>[];

    void addEntries(List<dynamic>? entries) {
      if (entries == null) return;
      for (final item in entries) {
        if (item is Map<String, dynamic>) {
          results.add(item);
        } else if (item is Map) {
          results.add(_toStringKeyedMap(item));
        }
      }
    }

    final dynamic resultsNode = payload['results'];
    if (resultsNode is Map<String, dynamic>) {
      addEntries((resultsNode['profiles'] as List?) ??
          (resultsNode['results'] as List?));
    } else if (resultsNode is List) {
      addEntries(resultsNode);
    }

    final dynamic dataNode = payload['data'];
    if (dataNode is Map<String, dynamic>) {
      addEntries(
          (dataNode['profiles'] as List?) ?? (dataNode['results'] as List?));
    } else if (dataNode is List) {
      addEntries(dataNode);
    }

    if (results.isEmpty) {
      final dynamic profilesRoot = payload['profiles'];
      if (profilesRoot is List) {
        addEntries(profilesRoot);
      }
      if (payload['data'] is Map<String, dynamic>) {
        final dynamic nestedProfiles =
            (payload['data'] as Map<String, dynamic>)['profiles'];
        if (nestedProfiles is List) {
          addEntries(nestedProfiles);
        }
      }
    }

    return results;
  }

  Map<String, dynamic> _toStringKeyedMap(Map<dynamic, dynamic> source) {
    final mapped = <String, dynamic>{};
    source.forEach((key, value) {
      mapped[key.toString()] = value;
    });
    return mapped;
  }

  void _handleSearchSubmit(String value) {
    final results = _communitySearchController.state.results;
    if (value.trim().isEmpty || results.isEmpty) return;
    unawaited(_handleSearchResultTap(results.first));
  }

  Future<void> _handleSearchResultTap(KubusSearchResult result) async {
    _communitySearchController.commitSelection(result.label);
    FocusScope.of(context).unfocus();
    await CommunitySearchActions.handle(
      context,
      result,
      onProfile: (userId) => _openUserProfileModal(userId: userId),
      onArtwork: (artworkId) => openArtwork(
        context,
        artworkId,
        source: 'desktop_community_search',
      ),
      onCollection: (collectionId, title) =>
          CreatorShellNavigation.openCollectionDetailWorkspace(
        context,
        collectionId: collectionId,
        collectionName: title,
      ),
      onPost: (postId) async {
        final post = _findPostById(postId);
        if (post != null) {
          _openPostDetail(post);
        } else {
          await PostDetailScreen.openById(context, postId);
        }
      },
      onScreen: (screenKey) => unawaited(
        HomeQuickActionExecutor.execute(
          context,
          screenKey,
          source: HomeQuickActionSurface.desktopHome,
        ),
      ),
      onInstitution: ({
        required String institutionId,
        required String? profileTargetId,
        required Map<String, dynamic> data,
        required String title,
      }) {
        return InstitutionNavigation.open(
          context,
          institutionId: institutionId,
          profileTargetId: profileTargetId,
          data: data,
          title: title,
          openProfileTarget: (resolvedProfileTargetId) =>
              _openUserProfileModal(userId: resolvedProfileTargetId),
        );
      },
    );
  }

  Map<String, dynamic>? _promotionRailItemToSuggestion(
    HomeRailItem item,
  ) {
    if (item.entityType != PromotionEntityType.profile &&
        item.entityType != PromotionEntityType.institution) {
      return null;
    }

    final profileTargetId = item.profileTargetId;
    final institutionId = item.id.trim();
    if (item.entityType == PromotionEntityType.institution &&
        institutionId.isEmpty &&
        (profileTargetId == null || profileTargetId.isEmpty)) {
      return null;
    }
    if (item.entityType == PromotionEntityType.profile &&
        (profileTargetId == null || profileTargetId.isEmpty)) {
      return null;
    }

    final identity = ProfileIdentityData.fromHomeRailItem(
      item,
      fallbackLabel: 'Creator',
    );

    return <String, dynamic>{
      ...item.raw,
      'id': item.entityType == PromotionEntityType.institution
          ? institutionId
          : profileTargetId,
      'entityType': item.entityType.apiValue,
      if (institutionId.isNotEmpty) 'institutionId': institutionId,
      if (profileTargetId != null) 'profileTargetId': profileTargetId,
      'displayName': identity.label,
      'username':
          identity.username ?? item.raw['username'] ?? item.raw['handle'],
      if (profileTargetId != null) 'walletAddress': profileTargetId,
      if (profileTargetId != null) 'wallet': profileTargetId,
      if (identity.avatarUrl != null) 'avatarUrl': identity.avatarUrl,
      if (identity.avatarUrl != null) 'avatar': identity.avatarUrl,
      'verified': item.raw['verified'] ?? false,
    };
  }

  CommunityPost? _findPostById(String postId) {
    for (final post in <CommunityPost>[
      ..._discoverPosts,
      ..._followingPosts,
      ...context.read<CommunityHubProvider>().artFeedPosts,
    ]) {
      if (post.id == postId) {
        return post;
      }
    }
    return null;
  }

  Widget _buildFeedList(String tabName, ThemeProvider themeProvider) {
    // Route to appropriate tab content
    switch (tabName) {
      case 'following':
        return _timelinePosts(_following, tabName, themeProvider);
      case 'groups':
        return _buildGroupsTab(themeProvider);
      case 'art':
        return _buildArtFeed(themeProvider);
      default:
        return _timelinePosts(_discover, tabName, themeProvider);
    }
  }

  List<CommunityPost> _filterPostsForQuery(List<CommunityPost> posts) {
    final query = _feedQuery;
    if (query.isEmpty) return posts;
    final normalizedTagQuery =
        query.startsWith('#') ? query.substring(1) : query;

    return posts.where((post) {
      final contentMatch = post.content.toLowerCase().contains(query);
      final authorMatch = post.authorName.toLowerCase().contains(query) ||
          (post.authorUsername?.toLowerCase().contains(query) ?? false);
      final tagMatch =
          post.tags.any((t) => t.toLowerCase().contains(normalizedTagQuery));
      final mentionMatch =
          post.mentions.any((m) => m.toLowerCase().contains(query));
      final groupMatch =
          post.group?.name.toLowerCase().contains(query) ?? false;
      return contentMatch ||
          authorMatch ||
          tagMatch ||
          mentionMatch ||
          groupMatch;
    }).toList();
  }

  void _primeSubjectPreviews(List<CommunityPost> posts) {
    try {
      context.read<CommunitySubjectProvider>().primeFromPosts(posts);
    } catch (_) {}
  }

  Widget _timelinePosts(
      CommunityTimeline list, String tab, ThemeProvider theme) {
    final l = AppLocalizations.of(context)!;
    final posts = _sortPosts(_filterPostsForQuery(list.posts),
        list.following ? _followingSortMode : _discoverSortMode);
    final refresh = list.following ? _loadFollowingFeed : _loadDiscoverFeed;
    final query = _feedQuery.isNotEmpty;
    Widget status() {
      if (list.loading || (!list.loaded && list.error == null)) {
        return _feedLoading(l.desktopCommunityLoadingPostsLabel);
      }
      if (list.error != null) {
        return _feedNotice(
            l.userProfilePostsLoadFailedDescription, l.commonRetry, refresh);
      }
      if (query) {
        return _feedNotice(l.desktopCommunityEmptySearchBody, l.commonClear,
            () => _communitySearchController.clearQueryWithContext(context));
      }
      if (_arOnly.contains(tab)) {
        return _feedNotice(
            l.desktopCommunityNoAr,
            l.desktopCommunityFilterAllPosts,
            () => _changeTimeline(tab, arOnly: false));
      }
      return list.following
          ? _feedNotice(
              l.desktopCommunityEmptyFollowingBody, l.commonRefresh, refresh)
          : _feedNotice(
              l.desktopCommunityEmptyDiscoverTitle, l.commonRefresh, refresh);
    }

    return RefreshIndicator(
        onRefresh: refresh,
        color: KubusFamilyColors.of(context).active,
        child: ListView.builder(
            key: PageStorageKey('desktop-timeline-$tab'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: KubusSpace.s55),
            itemCount: math.max(1, posts.length),
            itemBuilder: (context, index) => posts.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(
                        left: CommunityPostCard.flatActionReach),
                    child: status())
                : _buildPostCard(posts[index], theme)));
  }

  Widget _buildArtFeed(ThemeProvider themeProvider) {
    final query = _feedQuery;
    return CommunityArtDiscoveryFeed(
      flat: true,
      padding: const EdgeInsets.only(bottom: KubusSpace.s55),
      postBuilder: (context, post) => _buildPostCard(post, themeProvider),
      onRefresh: () => _loadArtFeed(force: true),
      onUseMyLocation: () => _loadArtFeed(force: true, promptForLocation: true),
      matches:
          query.isEmpty ? null : (item) => _artDiscoveryMatches(item, query),
    );
  }

  /// The tab's search field applies to every kind of discovery entry.
  bool _artDiscoveryMatches(ArtDiscoveryItem item, String query) {
    switch (item.kind) {
      case ArtDiscoveryKind.post:
        return _filterPostsForQuery([item.post!]).isNotEmpty;
      case ArtDiscoveryKind.artwork:
        final art = item.artwork!;
        return art.title.toLowerCase().contains(query) ||
            art.artist.toLowerCase().contains(query) ||
            art.tags.any((tag) => tag.toLowerCase().contains(query));
      case ArtDiscoveryKind.exhibition:
        final show = item.exhibition!;
        return show.title.toLowerCase().contains(query) ||
            (show.locationName ?? '').toLowerCase().contains(query);
    }
  }

  /// Guests meet the contextual account surface before any composer opens,
  /// as on mobile. Signed-in visitors pass straight through.
  Future<void> _requestComposer({
    required CommunityComposeIntent intent,
    required VoidCallback open,
  }) async {
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    final allowed = await ensureCommunityComposeAccess(
      context,
      intent: intent,
      actionLabel: AppLocalizations.of(context)!.communityComposeAuthAction,
      sourceScreen: 'desktop_community_screen',
    );
    if (!allowed || !mounted || !fence.isCurrent) return;
    open();
  }

  void _openComposeDialog() {
    _applyState(() => _showComposeDialog = true);
  }

  /// The art drop composer also explains how the AR attachment works.
  void _openArtDropComposer() {
    _openComposeDialog();
    _showARAttachmentInfo();
  }

  Widget _buildGroupsTab(ThemeProvider themeProvider) {
    return Consumer<CommunityHubProvider>(
      builder: (context, communityProvider, _) {
        final l10n = AppLocalizations.of(context)!;
        final edit = _groupSearchController.text.trim();
        final requested = edit == communityProvider.requestedGroupSearchQuery;
        final matches =
            requested && edit == communityProvider.currentGroupSearchQuery;
        final joinedGroups = communityProvider.joinedGroups;
        final discoverableGroups = communityProvider.discoverableGroups;
        final hasGroups =
            joinedGroups.isNotEmpty || discoverableGroups.isNotEmpty;
        final isLoading = communityProvider.groupsLoading;
        final error = communityProvider.groupsError;

        communityProvider.showDirectory();
        if (!communityProvider.groupsInitialized) {
          return _feedLoading(l10n.desktopCommunityLoadingGroupsLabel);
        }

        // The search row is the list's first item even when nothing matches,
        // so a query can always be changed or cleared.
        return RefreshIndicator(
          onRefresh: () async {
            await communityProvider.loadGroups(
              refresh: true,
              search: _groupSearchController.text,
              loadMore: false,
            );
          },
          color: themeProvider.accentColor,
          child: ListView.builder(
            padding: const EdgeInsets.only(
                left: CommunityPostCard.flatActionReach,
                bottom: KubusSpace.s55),
            itemCount: 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: KubusSearchBar(
                          key: const Key('desktop-group-search'),
                          style: KubusSearchBarStyle.flat(
                              KubusColorRoles.of(context)),
                          enableBlur: false,
                          controller: _groupSearchController,
                          hintText: l10n.desktopCommunityGroupsSearchHint,
                          onChanged: (value) {
                            _applyState(() {});
                            _groupSearchDebounce?.cancel();
                            _groupSearchDebounce =
                                Timer(const Duration(milliseconds: 300), () {
                              communityProvider.loadGroups(
                                refresh: true,
                                search: value.trim(),
                                loadMore: false,
                              );
                            });
                          },
                          onSubmitted: (value) {
                            _groupSearchDebounce?.cancel();
                            communityProvider.loadGroups(
                              refresh: true,
                              search: value.trim(),
                              loadMore: false,
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: KubusSpace.s13),
                      _feedLink(l10n.commonCreate,
                          () => _requestCreateGroup(themeProvider)),
                    ],
                  ),
                );
              }
              if (!requested) return const SizedBox.shrink();
              Widget sections() => CommunityGroupSections(
                    flat: true,
                    joinedGroups: joinedGroups,
                    discoverableGroups: discoverableGroups,
                    cardBuilder: (group) =>
                        _buildGroupCard(group, themeProvider),
                  );
              if (error != null) {
                final retain = matches && hasGroups;
                final retry = _feedNotice(
                    retain
                        ? l10n.communityGroupsRefreshFailedToast
                        : l10n.communityGroupsLoadFailed,
                    l10n.commonRetry,
                    communityProvider.retryGroups);
                return retain ? Column(children: [retry, sections()]) : retry;
              }
              if (!matches || (isLoading && !hasGroups)) {
                return _feedLoading(l10n.desktopCommunityLoadingGroupsLabel);
              }
              if (!hasGroups) {
                final query = communityProvider.currentGroupSearchQuery;
                return Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s34),
                  child: _feedNotice(query.isEmpty
                      ? l10n.desktopCommunityEmptyGroupsBody
                      : l10n.communityGroupsEmptySearchDescription(query)),
                );
              }
              return sections();
            },
          ),
        );
      },
    );
  }

  /// Guests meet the contextual account surface before the group form; when
  /// they continue into sign-in the request is remembered and reopened by
  /// `CommunityComposeIntentResumer`.
  Future<void> _requestCreateGroup(ThemeProvider themeProvider) async {
    final hub = context.read<CommunityHubProvider>();
    final fence = CommunitySessionFence(hub);
    final allowed = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.participant,
      context,
      actionLabel: AppLocalizations.of(context)!.communityCreateGroupAuthAction,
      returnRoute: '/community',
      sourceScreen: 'desktop_community_screen',
      onAuthJourneyStarted: () =>
          hub.rememberComposeIntentForAuth(CommunityComposeIntent.createGroup),
    );
    if (!allowed || !mounted || !fence.isCurrent) return;
    await _showCreateGroupDialog(themeProvider);
  }

  /// Reopens the creation surface a guest requested before signing in
  /// (delivered by `CommunityComposeIntentResumer`).
  void _resumeComposeIntent(CommunityComposeIntent intent) {
    switch (intent) {
      case CommunityComposeIntent.createGroup:
        unawaited(_requestCreateGroup(
          Provider.of<ThemeProvider>(context, listen: false),
        ));
        break;
      case CommunityComposeIntent.post:
        // The inline composer keeps any draft still held by this screen.
        unawaited(_requestComposerExpansion());
        break;
      case CommunityComposeIntent.groupPost:
      case CommunityComposeIntent.review:
        unawaited(_requestComposer(intent: intent, open: _openComposeDialog));
        break;
      case CommunityComposeIntent.artDrop:
        unawaited(_requestComposer(
          intent: intent,
          open: _openArtDropComposer,
        ));
        break;
      case CommunityComposeIntent.startChat:
        // Back in the Messages panel, where the new-conversation entry is.
        _handleSidebarTabChange(true);
        break;
    }
  }

  Future<void> _showCreateGroupDialog(ThemeProvider themeProvider) async {
    final l10n = AppLocalizations.of(context)!;
    final form = CommunityGroupCreation(context.read<CommunityHubProvider>());
    await showKubusDialog(
      context: context,
      builder: (context) {
        form.attach(context);
        return StatefulBuilder(
            builder: (context, update) => KubusAlertDialog(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KubusRadius.lg),
                  ),
                  title: Text(
                    l10n.desktopCommunityCreateOptionCreateGroup,
                    style: KubusTextStyles.sectionTitle,
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: form.name,
                        decoration: InputDecoration(
                          labelText: l10n.desktopCommunityCreateGroupNameLabel,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: form.description,
                        decoration: InputDecoration(
                          labelText:
                              l10n.desktopCommunityCreateGroupDescriptionLabel,
                        ),
                        maxLines: 2,
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(AppLocalizations.of(context)!.commonCancel),
                    ),
                    ElevatedButton(
                      onPressed: form.creating
                          ? null
                          : () => form.submit(context, update),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: themeProvider.accentColor,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimary,
                      ),
                      child: Text(AppLocalizations.of(context)!.commonCreate),
                    ),
                  ],
                ));
      },
    );
  }

  /// Join or leave from the card. A failed change leaves the list as it was and
  /// says so, rather than showing a membership that did not happen.
  Future<void> _handleGroupMembershipToggle(CommunityGroupSummary group) async {
    final hub = context.read<CommunityHubProvider>();
    final fence = CommunitySessionFence(hub);
    final actionKey = '${fence.session}:${group.id}';
    if (_groupActionsInFlight.contains(actionKey)) return;
    _applyState(() {
      _groupActionsInFlight.add(actionKey);
    });
    try {
      if (group.isMember) {
        await hub.leaveGroup(group.id);
      } else {
        await hub.joinGroup(group.id);
      }
    } catch (e) {
      if (!fence.isCurrent) return;
      if (kDebugMode) {
        debugPrint(
            'DesktopCommunityScreen: failed to update group membership: $e');
      }
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.communityGroupMembershipUpdateFailedToast)),
      );
    } finally {
      if (mounted) {
        _applyState(() {
          _groupActionsInFlight.remove(actionKey);
        });
      }
    }
  }

  Widget _buildGroupCard(
      CommunityGroupSummary group, ThemeProvider themeProvider) {
    final actionKey =
        '${context.read<CommunityHubProvider>().session}:${group.id}';
    void open() => _openDirectoryGroup(group);
    // Keep the entire desktop row clickable, including its whitespace.
    return KubusFlatTap.around(
        onTap: open,
        child: CommunityGroupCard(
          group: group,
          accentColor: themeProvider.accentColor,
          variant: CommunityGroupCardVariant.mobile,
          onToggleMembership: () =>
              unawaited(_handleGroupMembershipToggle(group)),
          isMembershipActionInFlight: _groupActionsInFlight.contains(actionKey),
          onOpenGroupFeed: open,
          timeAgoBuilder: (dateTime) => _formatTimeAgo(dateTime),
        ));
  }

  void _openDirectoryGroup(CommunityGroupSummary group) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(
          title: group.name,
          child: GroupFeedScreen(group: group, embedded: true),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GroupFeedScreen(group: group),
        ),
      );
    }
  }

  String _formatTimeAgo(DateTime? dateTime) {
    if (dateTime == null) return '';
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays >= 365) {
      return l10n.commonTimeAgoYears((difference.inDays / 365).floor());
    }
    if (difference.inDays >= 30) {
      return l10n.commonTimeAgoMonths((difference.inDays / 30).floor());
    }
    if (difference.inDays >= 7) {
      return l10n.commonTimeAgoWeeks((difference.inDays / 7).floor());
    }
    if (difference.inDays > 0) {
      return l10n.commonTimeAgoDays(difference.inDays);
    }
    if (difference.inHours > 0) {
      return l10n.commonTimeAgoHours(difference.inHours);
    }
    if (difference.inMinutes > 0) {
      return l10n.commonTimeAgoMinutes(difference.inMinutes);
    }
    return l10n.commonTimeAgoJustNow;
  }
}
