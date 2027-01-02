part of '../community_screen.dart';

// Extracted from community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _CommunityScreenStatePart1 on _CommunityScreenState {
  void _openGroupFeed(CommunityGroupSummary group) {
    final l10n = AppLocalizations.of(context)!;
    unawaited(openInShell(
      context,
      title: group.isPublic && group.name.trim().isNotEmpty
          ? group.name.trim()
          : l10n.commonGroup,
      page: GroupFeedScreen.inShell(context, group),
      phonePage: GroupFeedScreen(group: group),
    ));
  }

  void _onGroupSearchChanged(String value) {
    _applyState(() {});
    _groupSearchDebounce?.cancel();
    _groupSearchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final hub = Provider.of<CommunityHubProvider>(context, listen: false);
        await hub.loadGroups(
          refresh: true,
          search: value.trim(),
          loadMore: false,
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint('CommunityScreen: failed to search community groups: $e');
        }
      }
    });
  }

  Future<void> _ensureGroupsLoaded() async {
    CommunitySessionFence? fence;
    try {
      final hub = Provider.of<CommunityHubProvider>(context, listen: false);
      fence = CommunitySessionFence(hub);
      if (hub.groupsInitialized || hub.groupsLoading) {
        return;
      }
      await hub.loadGroups(refresh: false, loadMore: false);
    } catch (e) {
      if (fence != null && !fence.isCurrent) return;
      if (kDebugMode) {
        debugPrint('CommunityScreen: failed to load community groups: $e');
      }
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showSnack(l10n.communityGroupsRefreshFailedToast);
    }
  }

  Future<void> _handleGroupMembershipToggle(CommunityGroupSummary group) async {
    // The group page's question: a guest is asked for an account first.
    if (!group.isMember && !group.isOwner) {
      final authenticated =
          await const ContextualAuthGate().ensureAuthenticated(
        context,
        requirements: ProtectedActionRequirements.accountOnly,
        actionLabel: AppLocalizations.of(context)!.commonJoin,
        returnRoute: '/community',
        sourceScreen: 'community_groups',
      );
      if (!mounted || !authenticated) return;
    }
    final hub = Provider.of<CommunityHubProvider>(context, listen: false);
    final fence = CommunitySessionFence(hub);
    final actionKey = '${fence.session}:${group.id}';
    if (_groupActionsInFlight.contains(actionKey)) return;
    _applyState(() {
      _groupActionsInFlight.add(actionKey);
    });
    try {
      await hub.changeMembership(group);
    } catch (e) {
      if (!fence.isCurrent) return;
      if (kDebugMode) {
        debugPrint('CommunityScreen: failed to update group membership: $e');
      }
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showSnack(l10n.communityGroupMembershipUpdateFailedToast);
    } finally {
      if (mounted) {
        _applyState(() {
          _groupActionsInFlight.remove(actionKey);
        });
      }
    }
  }

  Future<LatLng?> _obtainCurrentLocation(
    BuildContext pageContext,
  ) async {
    final fence = CommunitySessionFence(
      pageContext.read<CommunityHubProvider>(),
    );
    final l10n = AppLocalizations.of(pageContext)!;
    final result = await GeolocatorWalkingLocationService.shared.acquireLiveFix(
      requestPermission: true,
    );
    if (!pageContext.mounted || !fence.isCurrent) return null;
    final fix = result.fix;
    if (result.isAvailable && fix != null) return fix.position;
    ScaffoldMessenger.of(pageContext).showKubusSnackBar(SnackBar(
      content: Text(switch (result.status) {
        WalkingLocationAccessStatus.serviceDisabled =>
          l10n.communityLocationEnableServicesToast,
        WalkingLocationAccessStatus.permissionDenied ||
        WalkingLocationAccessStatus.permissionDeniedPermanently ||
        WalkingLocationAccessStatus.permissionNotRequested =>
          l10n.communityLocationPermissionRequiredToast,
        _ => l10n.communityLocationUnableToDetermineToast,
      }),
    ));
    return null;
  }

  /// Loads the Art discovery feed: personalised, nearby and new content
  /// composed by [CommunityArtDiscoveryProvider]. A missing or denied location
  /// never empties the tab; it only changes where "nearby" is measured from.
  Future<void> _ensureArtFeedLoaded({
    bool force = false,
    bool promptForLocation = false,
  }) =>
      refreshArtDiscovery(
        context,
        force: force,
        promptForLocation: promptForLocation,
      );

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showKubusSnackBar(SnackBar(content: Text(message)));
  }

  String? _currentWalletAddress() {
    try {
      return Provider.of<WalletProvider>(
        context,
        listen: false,
      ).currentWalletAddress;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadInitialFeeds() => _loadCommunityData();

  Future<void> _loadCommunityData({
    bool? followingOnly,
    bool loadMore = false,
  }) async {
    final list = followingOnly == null
        ? _timeline
        : (followingOnly ? _following : _discover);
    final owner = context.read<CommunityInteractionsProvider>();
    final initial = !list.loaded && !loadMore;
    if (initial &&
        list.following &&
        context.read<HomeFollowingProvider?>()?.isFollowingEnabled == false) {
      return;
    }
    void changed() => _applyState(() {});
    final prime = context.read<CommunitySubjectProvider>().primeFromPosts;
    if (loadMore) {
      await list.loadMore(
        owner,
        sort: 'hybrid',
        wallet: _currentWalletAddress(),
        changed: changed,
        mounted: () => mounted,
        prime: prime,
      );
    } else {
      await list.read(
        owner,
        sort: 'hybrid',
        wallet: _currentWalletAddress(),
        changed: changed,
        mounted: () => mounted,
        prime: prime,
      );
    }
  }

  void _activateFeed(CommunityFeedType target) {
    if (!mounted) return;
    _applyState(() => _activeFeed = target);
    _timeline.demand(context.read<CommunityInteractionsProvider>(),
        () => _loadInitialFeeds());
  }

  void _onAppRefreshTriggered() {
    if (!mounted || _appRefreshProvider == null) return;
    final communityVersion = _appRefreshProvider!.communityVersion;
    final globalVersion = _appRefreshProvider!.globalVersion;
    final shouldRefresh = communityVersion != _lastCommunityRefreshVersion ||
        globalVersion != _lastGlobalRefreshVersion;
    _lastCommunityRefreshVersion = communityVersion;
    _lastGlobalRefreshVersion = globalVersion;
    if (shouldRefresh) {
      unawaited(_loadInitialFeeds());
    }
  }

  void _startInitialCommunityLoad({bool startupWork = true}) {
    scheduleMicrotask(() {
      if (!mounted) return;
      final fence = CommunitySessionFence(
        context.read<CommunityHubProvider>(),
      );
      unawaited(() async {
        await _loadInitialFeeds();
        if (!mounted || !fence.isCurrent) return;
        if (startupWork) _schedulePostFeedStartupWork();
      }());
    });
  }

  void _schedulePostFeedStartupWork() {
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !fence.isCurrent) return;
      _postFeedStartupTimer?.cancel();
      _postFeedStartupTimer =
          Timer(const Duration(milliseconds: 250), () async {
        if (!mounted || !fence.isCurrent) return;

        if (kDebugMode) {
          debugPrint('CommunityScreen: post-feed startup work');
        }

        try {
          Provider.of<NavigationProvider>(
            context,
            listen: false,
          ).trackScreenVisit('community');
        } catch (_) {
          // Screen tracking is optional and does not block feed startup.
        }

        try {
          await SocketService().connect();
          if (!mounted) return;
          SocketService().addPostListener(_postListener);
        } catch (_) {
          // Feed loading continues without the optional live socket.
        }

        if (!fence.isCurrent) return;

        try {
          final provider = Provider.of<NotificationProvider>(
            context,
            listen: false,
          );
          await provider.refresh();
          if (!mounted || !fence.isCurrent) return;
          _applyState(() {
            _bellUnreadCount = provider.unreadCount;
          });
          provider.addListener(_onNotificationProviderChange);
        } catch (_) {
          // The feed renders without notification counts when that provider is absent.
        }

        try {
          final cp = Provider.of<ChatProvider>(context, listen: false);
          await cp.initialize();
          if (!mounted || !fence.isCurrent) return;
        } catch (_) {
          // Chat initialization is independent of the community feed.
        }
      });
    });
  }

  void _handleCommunitySearchControllerChanged() {
    if (!mounted) return;
    _applyState(() {});
  }

  void _onConfigChanged() {
    // Debounce: only reload if at least 1 second has passed since last change
    final now = DateTime.now();
    if (_lastConfigChange != null &&
        now.difference(_lastConfigChange!).inSeconds < 1) {
      return;
    }
    _lastConfigChange = now;
    _loadInitialFeeds();
  }

  void _handleIncomingPost(Map<String, dynamic> data) async {
    if (!mounted) return;
    try {
      final id = (data['id'] ?? data['postId'] ?? data['post_id'])?.toString();
      if (id == null) return;
      if (_recentlyCreatedPostIds.remove(id)) return;
      if (_communityPosts.any((p) => p.id == id)) return;
      final hub = context.read<CommunityHubProvider>();
      final requestSession = hub.session;
      try {
        final post = await BackendApiService().getCommunityPostById(id);
        if (!mounted || requestSession != hub.session) return;
        if (CommunityTimeline.isBlocked(post) || _isDuplicatePost(post)) return;
        try {
          context.read<CommunitySubjectProvider>().primeFromPosts([post]);
        } catch (_) {
          // A subject preview cache miss does not block rendering this post.
        }

        final atTop = _feedScrollController.hasClients
            ? _feedScrollController.offset <= 120
            : true;
        if (atTop) {
          _applyState(() {
            _communityPosts.insert(0, post);
          });
        } else {
          // Buffer incoming post and show indicator
          _applyState(() {
            // Avoid duplicates in buffer
            if (!_bufferedIncomingPosts.any((p) => p.id == post.id)) {
              _bufferedIncomingPosts.insert(0, post);
            }
          });
        }
      } catch (e) {
        debugPrint('Failed to fetch incoming post $id: $e');
      }
    } catch (e) {
      debugPrint('CommunityScreen incoming post handler error: $e');
    }
  }

  bool _isDuplicatePost(CommunityPost candidate) {
    const proximity = Duration(seconds: 4);

    bool matches(CommunityPost existing) {
      final sameAuthor = existing.authorId == candidate.authorId;
      final sameContent = existing.content == candidate.content;
      final timestampDiff =
          existing.timestamp.difference(candidate.timestamp).abs();
      final existingPostType = (existing.postType ?? '').toLowerCase();
      final candidatePostType = (candidate.postType ?? '').toLowerCase();
      final isRepost =
          candidatePostType == 'repost' || existingPostType == 'repost';
      final sameRepostSource = candidatePostType == 'repost' &&
          existingPostType == 'repost' &&
          candidate.originalPostId != null &&
          candidate.originalPostId == existing.originalPostId &&
          sameAuthor;

      if (existing.id == candidate.id) return true;
      if (sameRepostSource) return true;
      if (isRepost) return false;
      return sameAuthor && sameContent && timestampDiff < proximity;
    }

    return _communityPosts.any(matches) || _bufferedIncomingPosts.any(matches);
  }

  void _prependBufferedPosts() {
    if (_bufferedIncomingPosts.isEmpty) return;
    _applyState(() {
      // Prepend buffered posts preserving order: newest first
      _communityPosts.insertAll(0, _bufferedIncomingPosts);
      _bufferedIncomingPosts.clear();
    });
    // Scroll to top for visibility
    try {
      if (_feedScrollController.hasClients) {
        // A scroll animation is not shortened by the framework under reduced
        // motion: the list is at its top at once (contract 11).
        if (MediaQuery.disableAnimationsOf(context)) {
          _feedScrollController.jumpTo(0);
        } else {
          _feedScrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      }
    } catch (_) {
      // A stale or disposed scroll position has no further feed work to perform.
    }
  }

  Widget _buildAppBar() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final iconColor = scheme.onSurface;
    // The board's order is For you, Following, Groups, Art; the tabs and the
    // swipe order follow it, so a swipe always lands on the neighbour listed
    // above or below.
    final me = Provider.of<ProfileProvider>(context).currentUser;
    final sections = <CommunityFeedSection>[
      CommunityFeedSection(label: l10n.communityForYouTab, index: _tabForYou),
      CommunityFeedSection(
        label: l10n.communityFollowingTab,
        index: _tabFollowing,
      ),
      CommunityFeedSection(label: l10n.communityGroupsTab, index: _tabGroups),
      CommunityFeedSection(label: l10n.communityArtTab, index: _tabArt),
    ];
    final head = Padding(
      padding: EdgeInsets.fromLTRB(
        _feedHorizontalInset,
        KubusSpacing.sm,
        _feedHorizontalInset - CommunityFeedHeader.actionReach,
        // Contract 7.6: content starts 34 px under the lowest corner element.
        // Every section's list starts KubusSpacing.lg (24) down, so the head
        // keeps the other 10.
        _CommunityScreenState._feedHeadContentGap - KubusSpacing.lg,
      ),
      child: AnimatedBuilder(
        animation: _tabController,
        builder: (context, _) => CommunityFeedHeader(
          title: l10n.commonFeed,
          sections: sections,
          selectedIndex: _tabController.index,
          onSelectSection: _selectSectionFromHeader,
          composerLabel: l10n.communityFeedComposerEntry,
          // "Share what you found" is a post on every section; the + keeps the
          // section's own options (create group, art drop, review).
          onComposer: () => unawaited(_handleFeedFabPressed()),
          search: _communitySearchVisible ? _buildCommunitySearchBar() : null,
          composerAvatar: me == null
              ? null
              : KubusIdentityAvatar(
                  avatarUrl: me.avatar,
                  wallet: me.walletAddress,
                  displayName: me.displayName,
                  radius: 17,
                  allowFabricatedFallback: true,
                  fetchMissingAvatar: false,
                  // The whole line is one action, the portrait too.
                  enableProfileNavigation: false,
                  showStatusIndicator: false,
                  cornerRadiusFactor: 0,
                ),
          actions: [
            CommunityFeedActionButton(
              // While search is open the same control closes it and says so.
              tooltip: _communitySearchVisible
                  ? l10n.commonClose
                  : l10n.commonSearch,
              icon: KubusIcon(
                _communitySearchVisible ? KubusGlyph.close : KubusGlyph.search,
                color: iconColor,
                size: 24,
              ),
              onPressed: _toggleCommunitySearch,
            ),
            CommunityFeedActionButton(
              tooltip: l10n.homeBoardUpdates,
              unreadCount: _bellUnreadCount,
              icon: KubusIcon(
                KubusGlyph.bell,
                color: iconColor,
                size: 24,
              ),
              onPressed: () => unawaited(_showNotifications()),
            ),
            Selector<NotificationProvider, int>(
              selector: (_, np) => np.messageUnreadCount,
              builder: (context, totalUnread, child) {
                return CommunityFeedActionButton(
                  tooltip: l10n.messagesTitle,
                  unreadCount: totalUnread,
                  icon: KubusIcon(
                    KubusGlyph.mail,
                    // Ink, as the bell: the mark alone says unread, in the
                    // active role (contract 4.1).
                    color: iconColor,
                    size: 24,
                  ),
                  onPressed: _openMessagesOverlay,
                );
              },
            ),
            CommunityFeedActionButton(
              tooltip: l10n.communityFabNewPost,
              icon: KubusIcon(KubusGlyph.add, color: iconColor, size: 24),
              onPressed: () => unawaited(_handleAddPressed()),
            ),
          ],
        ),
      ),
    );
    // A feed opened from a #tag is a pushed page with nothing under it to lead
    // back. Over a falling word Back has its own line.
    if (widget.initialSearchQuery == null) return head;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: _feedHorizontalInset - KubusSpace.s13),
          child: IconButton(
            key: const Key('page_back'),
            tooltip: l10n.commonBack,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: KubusIcon(
              KubusGlyph.back,
              color: KubusFamilyColors.of(context).ink,
            ),
          ),
        ),
        head,
      ],
    );
  }

  void _toggleCommunitySearch() {
    final opening = !_communitySearchVisible;
    _applyState(() {
      _communitySearchVisible = opening;
      _communitySearchAutofocus = opening;
    });
    if (!opening) {
      _communitySearchController.clearQueryWithContext(context);
      FocusScope.of(context).unfocus();
    }
  }

  Widget _buildCommunitySearchBar() {
    final l10n = AppLocalizations.of(context)!;
    return CommunitySearchBar(
      controller: _communitySearchController,
      autofocus: _communitySearchAutofocus,
      // Spoken as "Search"; no QA tool reads an id here.
      semanticsLabel: l10n.commonSearch,
      hintText: l10n.commonSearchHint,
      onSubmitted: (_) => _communitySearchController.onSubmitted(),
      trailingBuilder: (context, query) {
        if (query.trim().isEmpty) return const SizedBox.shrink();
        return IconButton(
          // The same name as the group search's own control.
          tooltip: l10n.communityClearSearchTooltip,
          style: _squareIconButtonStyle,
          icon: KubusIcon(
            KubusGlyph.close,
            size: 20,
            color: KubusColorRoles.of(context).foregroundMuted,
          ),
          onPressed: () =>
              _communitySearchController.clearQueryWithContext(context),
        );
      },
    );
  }

  Future<void> _handleCommunitySearchResultTap(KubusSearchResult result) async {
    _communitySearchController.commitSelection(result.label);
    FocusScope.of(context).unfocus();
    await CommunitySearchActions.handle(
      context,
      result,
      onProfile: (userId) =>
          UserProfileNavigation.open(context, userId: userId),
      onArtwork: (artworkId) =>
          openArtwork(context, artworkId, source: 'community_search'),
      onCollection: (collectionId, title) =>
          CreatorShellNavigation.openCollectionDetailWorkspace(
        context,
        collectionId: collectionId,
        collectionName: title,
      ),
      onPost: (postId) => PostDetailScreen.openById(context, postId),
      onScreen: (screenKey) => unawaited(
        HomeQuickActionExecutor.execute(
          context,
          screenKey,
          source: HomeQuickActionSurface.legacyProvider,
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
        );
      },
    );
  }

  void _onNotificationProviderChange() {
    if (!mounted) return;
    try {
      final provider = Provider.of<NotificationProvider>(
        context,
        listen: false,
      );
      _applyState(() {
        _bellUnreadCount = provider.unreadCount;
      });
    } catch (_) {
      // The bell count remains unchanged when notification refresh fails.
    }
  }

  /// Opens the Messages overlay from the top bar, and again when a guest who
  /// asked to start a chat returns from sign-in.
  void _openMessagesOverlay() {
    final l10n = AppLocalizations.of(context)!;
    final animationTheme = context.animationTheme;
    showAccountGeneralDialog(
      context: context,
      barrierLabel: l10n.messagesTitle,
      barrierColor: kubusBarrierColor(context),
      transitionDuration: animationTheme.medium,
      pageBuilder: (ctx, a1, a2) => const MessagesScreen(),
      transitionBuilder: (ctx, anim1, anim2, child) {
        final slideCurve = CurvedAnimation(
          parent: anim1,
          curve: animationTheme.defaultCurve,
        );
        final fadeCurve = CurvedAnimation(
          parent: anim1,
          curve: animationTheme.fadeCurve,
        );
        return Transform.translate(
          offset: Offset(
            0,
            (1 - slideCurve.value) * MediaQuery.of(context).size.height,
          ),
          child: FadeTransition(opacity: fadeCurve, child: child),
        );
      },
    );
  }

  Widget _buildFeedTab() {
    final l10n = AppLocalizations.of(context)!;
    return _buildPostTimeline(
      timeline: _following,
      onRefresh: () async {
        await Future.wait([
          if (context.read<HomeFollowingProvider?>() case final following?)
            following.refreshEvents(),
          _loadCommunityData(followingOnly: true),
        ]);
      },
      emptyIcon: Icons.feed,
      emptyTitle: l10n.communityFeedEmptyTitle,
      showBufferedBanner: true,
    );
  }

  Widget _buildDiscoverTab() {
    final l10n = AppLocalizations.of(context)!;
    return _buildPostTimeline(
      timeline: _discover,
      onRefresh: () => _loadCommunityData(followingOnly: false),
      emptyIcon: Icons.travel_explore,
      emptyTitle: l10n.communityDiscoverEmptyTitle,
    );
  }

  Widget _buildPostTimeline({
    required CommunityTimeline timeline,
    required Future<void> Function() onRefresh,
    required IconData emptyIcon,
    required String emptyTitle,
    bool showBufferedBanner = false,
  }) {
    final filteredPosts = _filterPostsForQuery(timeline.posts);
    final hasQuery = _communitySearchQuery.isNotEmpty;
    final showFollowingEvents = timeline.following &&
        showBufferedBanner &&
        !hasQuery &&
        (context.watch<HomeFollowingProvider?>()?.isEventsEnabled ?? false);
    final horizontalInset = _feedHorizontalInset;
    final l10n = AppLocalizations.of(context)!;
    final offline =
        context.watch<AppModeProvider?>()?.isIpfsFallbackMode ?? false;

    if (timeline.loading) {
      return _buildSectionLoading();
    }

    if (!timeline.loaded && timeline.error == null) {
      return _buildSectionLoading();
    }

    if (filteredPosts.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: EdgeInsets.only(
              bottom: KubusIslandMetrics.contentClearance(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (timeline.error != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      _feedHorizontalInset,
                      KubusSpacing.lg,
                      _feedHorizontalInset,
                      0,
                    ),
                    child: _buildTimelineFailure(onRefresh),
                  )
                else ...[
                  if (offline)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        _feedHorizontalInset,
                        KubusSpacing.lg,
                        _feedHorizontalInset,
                        0,
                      ),
                      child: _buildOfflineNote(),
                    ),
                  if (showFollowingEvents)
                    FollowedInstitutionEventsFeed(
                      padding: EdgeInsets.fromLTRB(
                        _feedHorizontalInset,
                        KubusSpacing.lg,
                        _feedHorizontalInset,
                        KubusSpace.s13,
                      ),
                    ),
                  if (!hasQuery)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        _feedHorizontalInset,
                        offline ? KubusSpacing.md : KubusSpacing.lg,
                        _feedHorizontalInset,
                        0,
                      ),
                      child: _buildContributionCard(),
                    ),
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: _feedHorizontalInset,
                      end: _feedHorizontalInset,
                    ),
                    child: hasQuery
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.communitySearchEmptyNoResults,
                                style: KubusTypography.content(
                                  fontSize: 21,
                                  height: 1.25,
                                  color: KubusColorRoles.of(context).foreground,
                                ),
                              ),
                              const SizedBox(height: KubusSpace.s8),
                              KubusFlatLink(
                                key:
                                    const ValueKey<String>('empty_feed_action'),
                                label: l10n.commonClear,
                                onPressed: () => _communitySearchController
                                    .clearQueryWithContext(context),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                timeline.following
                                    ? l10n.desktopCommunityEmptyFollowingBody
                                    : emptyTitle,
                                style: KubusTypography.content(
                                  fontSize: 21,
                                  height: 1.25,
                                  color: KubusColorRoles.of(context).foreground,
                                ),
                              ),
                              if (timeline.following)
                                KubusFlatLink(
                                  key: const ValueKey<String>(
                                      'empty_feed_action'),
                                  label: l10n.commonRefresh,
                                  onPressed: () => unawaited(onRefresh()),
                                ),
                            ],
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final showOffline = offline && timeline.error == null;
    final hasContribution = !hasQuery;
    final contributionIndex = math.min(3, filteredPosts.length);
    final showPageError = timeline.moreError != null;
    final showPagingControl =
        timeline.hasMore || timeline.loadingMore || showPageError;
    final leadingItems = (timeline.error != null ? 1 : 0) +
        (showOffline ? 1 : 0) +
        (showFollowingEvents ? 1 : 0);

    return RefreshIndicator(
      onRefresh: onRefresh,
      // The banner stands over the top of the list and is read before it; by
      // position it would come after the last post.
      child: KubusReadingOrder(
        child: Stack(
          children: [
            KubusReadingOrderPart(
              order: 1,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  // The posts' action row starts left of their column.
                  horizontalInset - CommunityPostCard.flatActionReach,
                  KubusSpacing.lg,
                  horizontalInset,
                  KubusIslandMetrics.contentClearance(context),
                ),
                itemCount: leadingItems +
                    filteredPosts.length +
                    (hasContribution ? 1 : 0) +
                    (showPagingControl ? 1 : 0),
                itemBuilder: (context, index) {
                  var lead = 0;
                  if (timeline.error != null) {
                    if (index == lead) {
                      return Padding(
                        padding: const EdgeInsets.only(
                          left: CommunityPostCard.flatActionReach,
                          bottom: KubusSpace.s13,
                        ),
                        child: _buildTimelineFailure(onRefresh),
                      );
                    }
                    lead++;
                  }
                  if (showOffline) {
                    if (index == lead) {
                      return Padding(
                        padding: const EdgeInsets.only(
                          left: CommunityPostCard.flatActionReach,
                          // With the card's own 8 px: 21 px to its first line.
                          bottom: 13,
                        ),
                        child: _buildOfflineNote(),
                      );
                    }
                    lead++;
                  }
                  if (showFollowingEvents) {
                    if (index == lead) {
                      return const FollowedInstitutionEventsFeed(
                        padding: EdgeInsets.only(
                          left: CommunityPostCard.flatActionReach,
                          bottom: KubusSpace.s34,
                        ),
                      );
                    }
                    lead++;
                  }

                  final contentIndex = index - leadingItems;
                  if (hasContribution && contentIndex == contributionIndex) {
                    return Padding(
                      padding: const EdgeInsets.only(
                        left: CommunityPostCard.flatActionReach,
                        top: KubusSpacing.sm,
                      ),
                      child: _buildContributionCard(),
                    );
                  }
                  final postIndex =
                      hasContribution && contentIndex > contributionIndex
                          ? contentIndex - 1
                          : contentIndex;
                  if (postIndex < filteredPosts.length) {
                    final post = filteredPosts[postIndex];
                    return CommunityFeedArrival(
                      key: ValueKey<String>('community_post_${post.id}'),
                      child: _buildPostCardForPost(post),
                    );
                  }
                  if (timeline.loadingMore) {
                    // As high as the link it stands in for.
                    return Container(
                      constraints: const BoxConstraints(
                        minHeight: kMinInteractiveDimension,
                      ),
                      alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.only(
                        left: CommunityPostCard.flatActionReach,
                      ),
                      child: InlineLoading.square(
                        color: KubusColorRoles.of(context).active,
                        semanticLabel: l10n.commonLoading,
                      ),
                    );
                  }
                  if (showPageError) {
                    return Padding(
                      padding: const EdgeInsets.only(
                        left: CommunityPostCard.flatActionReach,
                      ),
                      child: _buildTimelineFailure(
                        () => _loadCommunityData(
                          followingOnly: timeline.following,
                          loadMore: true,
                        ),
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(
                      left: CommunityPostCard.flatActionReach,
                    ),
                    child: KubusFlatLink(
                      label: l10n.communityFeedMore,
                      onPressed: () => unawaited(
                        _loadCommunityData(
                          followingOnly: timeline.following,
                          loadMore: true,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (showBufferedBanner && _bufferedIncomingPosts.isNotEmpty)
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Center(
                  child: KubusReadingOrderPart(
                    order: 0,
                    child: CommunityNewPostsBanner(
                      label: AppLocalizations.of(context)!
                          .communityNewPostsBanner(
                              _bufferedIncomingPosts.length),
                      onTap: _prependBufferedPosts,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineFailure(Future<void> Function() retry) => HomeMessage(
        AppLocalizations.of(context)!.commonDidNotLoad,
        retry: () => unawaited(retry()),
      );

  Widget _buildOfflineNote() => KubusFamilyBrandText(
        AppLocalizations.of(context)!.commonOffline,
        style: KubusTypography.content(
          fontSize: 15,
          color: KubusColorRoles.of(context).foregroundMuted,
        ),
      );

  /// A section before its first answer: the family's gather in the active
  /// colour on the ground, the same in For you, Following, Groups and Art.
  Widget _buildSectionLoading() {
    return Center(
      child: InlineLoading.square(
        key: const ValueKey<String>('feed_section_loading'),
        size: 40,
        tileSize: 6,
        color: KubusColorRoles.of(context).active,
        semanticLabel: AppLocalizations.of(context)!.commonLoading,
      ),
    );
  }

  Widget _buildContributionCard() {
    return const ContextualContributionCard(
      returnRoute: '/community',
      flat: true,
    );
  }

  Widget _buildGroupsTab() {
    return Consumer<CommunityHubProvider>(
      builder: (context, hub, _) {
        hub.showDirectory();
        final l10n = AppLocalizations.of(context)!;
        if (!hub.groupsInitialized) {
          return _buildSectionLoading();
        }

        final edit = _groupSearchController.text.trim();
        final requested = edit == hub.requestedGroupSearchQuery;
        final matches = requested && edit == hub.currentGroupSearchQuery;
        final joinedGroups = hub.joinedGroups;
        final discoverableGroups = hub.discoverableGroups;
        final hasGroups = matches &&
            (joinedGroups.isNotEmpty || discoverableGroups.isNotEmpty);
        final listView = ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            _feedHorizontalInset,
            KubusSpacing.lg,
            _feedHorizontalInset,
            KubusIslandMetrics.contentClearance(context),
          ),
          children: [
            _buildGroupSearchField(),
            const SizedBox(height: KubusSpacing.md),
            if (requested && hub.groupsError != null)
              _buildGroupErrorBanner()
            else if (matches &&
                !hasGroups &&
                hub.groupsInitialized &&
                !hub.groupsLoading)
              Padding(
                padding: const EdgeInsets.only(top: KubusSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hub.currentGroupSearchQuery.isEmpty
                          ? l10n.communityGroupsEmptyDescription
                          : l10n.communityGroupsEmptySearchDescription(
                              hub.currentGroupSearchQuery,
                            ),
                      style: KubusTypography.content(
                        fontSize: 21,
                        height: 1.25,
                        color: KubusColorRoles.of(context).foreground,
                      ),
                    ),
                    const SizedBox(height: KubusSpace.s8),
                    KubusFlatLink(
                      key: const ValueKey<String>(
                          'community_groups_empty_action'),
                      label: hub.currentGroupSearchQuery.isEmpty
                          ? l10n.communityFabCreateGroup
                          : l10n.commonClear,
                      onPressed: hub.currentGroupSearchQuery.isEmpty
                          ? () => unawaited(_handleCreateGroupPressed())
                          : () {
                              _groupSearchController.clear();
                              _onGroupSearchChanged('');
                            },
                    ),
                  ],
                ),
              ),
            if (hasGroups)
              CommunityGroupSections(
                joinedGroups: joinedGroups,
                discoverableGroups: discoverableGroups,
                cardBuilder: (group) => _buildGroupCard(group),
              ),
            if (requested && hub.groupsLoading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.lg),
                child: Center(
                  child: InlineLoading.square(
                    key: const ValueKey<String>('group_paging_loading'),
                    color: KubusColorRoles.of(context).active,
                    semanticLabel: l10n.commonLoading,
                  ),
                ),
              ),
            if (!hub.groupsLoading &&
                hub.groupsError == null &&
                hasGroups &&
                !hub.hasMoreGroups)
              Padding(
                padding: const EdgeInsets.only(top: KubusSpacing.md),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n.communityGroupsEndOfDirectory,
                    key: const ValueKey<String>('group_directory_end'),
                    style: KubusTypography.content(
                      fontSize: 15,
                      height: 1.45,
                      color: KubusColorRoles.of(context).foregroundMuted,
                    ),
                  ),
                ),
              ),
          ],
        );

        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 160 &&
                hasGroups &&
                hub.hasMoreGroups &&
                !hub.groupsLoading &&
                hub.groupsError == null &&
                _groupSearchController.text.trim() ==
                    hub.currentGroupSearchQuery) {
              hub.loadGroups(
                search: hub.currentGroupSearchQuery,
                loadMore: true,
              );
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: () => hub.loadGroups(
              refresh: true,
              search: _groupSearchController.text.trim(),
              loadMore: false,
            ),
            child: listView,
          ),
        );
      },
    );
  }
}
