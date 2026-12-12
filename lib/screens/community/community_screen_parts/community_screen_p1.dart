part of '../community_screen.dart';

// Extracted from community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _CommunityScreenStatePart1 on _CommunityScreenState {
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

  Future<void> _ensureGroupsLoaded({bool force = false}) async {
    try {
      final hub = Provider.of<CommunityHubProvider>(context, listen: false);
      if (!force && (hub.groupsInitialized || hub.groupsLoading)) {
        return;
      }
      await hub.loadGroups(refresh: force, loadMore: false);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('CommunityScreen: failed to load community groups: $e');
      }
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showSnack(l10n.communityGroupsRefreshFailedToast);
    }
  }

  Future<void> _handleGroupMembershipToggle(CommunityGroupSummary group) async {
    if (_groupActionsInFlight.contains(group.id)) return;
    _applyState(() {
      _groupActionsInFlight.add(group.id);
    });
    try {
      final hub = Provider.of<CommunityHubProvider>(context, listen: false);
      if (group.isMember) {
        await hub.leaveGroup(group.id);
      } else {
        await hub.joinGroup(group.id);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('CommunityScreen: failed to update group membership: $e');
      }
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showSnack(l10n.communityGroupMembershipUpdateFailedToast);
    } finally {
      if (mounted) {
        _applyState(() {
          _groupActionsInFlight.remove(group.id);
        });
      }
    }
  }

  void _openGroupFeed(CommunityGroupSummary group) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GroupFeedScreen(group: group)),
    );
  }

  Future<loc.LocationData?> _obtainCurrentLocation() async {
    final l10n = AppLocalizations.of(context)!;
    final result = await GeolocatorWalkingLocationService.shared.acquireLiveFix(
      requestPermission: true,
    );
    if (!mounted) return null;
    final fix = result.fix;
    if (result.isAvailable && fix != null) {
      return loc.LocationData.fromMap(<String, dynamic>{
        'latitude': fix.position.latitude,
        'longitude': fix.position.longitude,
        'accuracy': fix.accuracyMeters,
      });
    }
    _showSnack(switch (result.status) {
      WalkingLocationAccessStatus.serviceDisabled =>
        l10n.communityLocationEnableServicesToast,
      WalkingLocationAccessStatus.permissionDenied ||
      WalkingLocationAccessStatus.permissionDeniedPermanently ||
      WalkingLocationAccessStatus.permissionNotRequested =>
        l10n.communityLocationPermissionRequiredToast,
      _ => l10n.communityLocationUnableToDetermineToast,
    });
    return null;
  }

  /// Loads the Art discovery feed: personalised, nearby and new content
  /// composed by [CommunityArtDiscoveryProvider]. A missing or denied location
  /// never empties the tab; it only changes where "nearby" is measured from.
  Future<void> _ensureArtFeedLoaded({
    bool force = false,
    bool promptForLocation = false,
  }) async {
    final discovery = context.read<CommunityArtDiscoveryProvider>();
    if (!force && (discovery.loaded || discovery.loading)) return;
    await discovery.refresh(
      buildLiveArtDiscoverySources(context),
      promptForLocation: promptForLocation,
    );
  }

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

  Future<void> _ensureBackendAuthForCommunity(String? walletAddress) async {
    final backendApi = BackendApiService();
    try {
      if (walletAddress != null && walletAddress.isNotEmpty) {
        await backendApi.ensureAuthLoaded(walletAddress: walletAddress);
      } else {
        await backendApi.loadAuthToken();
      }
      if (kDebugMode) {
        debugPrint('CommunityScreen: auth token ready for community posts');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          'CommunityScreen: auth token not ready for community posts: $e',
        );
      }
    }
  }

  Future<List<CommunityPost>> _fetchCommunityFeed({
    required bool followingOnly,
    String sort = 'hybrid',
  }) async {
    final backendApi = BackendApiService();
    final subjectProvider = Provider.of<CommunitySubjectProvider>(
      context,
      listen: false,
    );
    if (kDebugMode) {
      debugPrint(
        'CommunityScreen: active feed fetch ${followingOnly ? 'following' : 'discover'} limit=24',
      );
    }
    final posts = await backendApi.getCommunityPosts(
      page: 1,
      limit: 24,
      followingOnly: followingOnly,
      surface: followingOnly ? 'following' : 'discover',
      sort: sort,
    );
    if (mounted) {
      subjectProvider.primeFromPosts(posts);
      final interactionsProvider = Provider.of<CommunityInteractionsProvider>(
        context,
        listen: false,
      );
      interactionsProvider.hydratePostsFromServer(posts);
      _refreshViewerStates(posts);
    }

    final blocked = await BlockListService().loadBlockedWallets();
    if (blocked.isEmpty) return posts;

    return posts.where((post) {
      return !BlockListService.blocksAuthor(
        blocked,
        wallet: post.authorWallet,
        accountId: post.authorUserId,
      );
    }).toList();
  }

  Future<void> _loadInitialFeeds({
    bool force = false,
    String? walletAddress,
  }) async {
    if (_combinedFeedLoadInFlight && !force) return;
    _combinedFeedLoadInFlight = true;
    final resolvedWallet = walletAddress ?? _currentWalletAddress();
    final targetFollowing = _activeFeed == CommunityFeedType.following;

    if (mounted) {
      _applyState(() {
        _isLoading = true;
        if (force) {
          if (targetFollowing) {
            _followingFeedPosts = [];
            _followingFeedLoaded = false;
          } else {
            _discoverFeedPosts = [];
            _discoverFeedLoaded = false;
          }
        }
        _isLoadingFollowingFeed = targetFollowing;
        _isLoadingDiscoverFeed = !targetFollowing;
      });
    }

    await _ensureBackendAuthForCommunity(resolvedWallet);

    List<CommunityPost>? posts;
    try {
      posts = await _fetchCommunityFeed(followingOnly: targetFollowing);
      if (kDebugMode) {
        debugPrint(
          'CommunityScreen: loaded ${posts.length} ${targetFollowing ? 'following' : 'discover'} posts',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          'CommunityScreen: error loading ${targetFollowing ? 'following' : 'discover'} feed: $e',
        );
      }
    }

    if (!mounted) {
      _combinedFeedLoadInFlight = false;
      return;
    }

    _applyState(() {
      if (targetFollowing) {
        _followingFeedPosts = List<CommunityPost>.of(
          posts ?? const <CommunityPost>[],
        );
        _followingFeedLoaded = true;
        _isLoadingFollowingFeed = false;
        if (_activeFeed == CommunityFeedType.following) {
          _communityPosts = _followingFeedPosts;
        }
      } else {
        _discoverFeedPosts = List<CommunityPost>.of(
          posts ?? const <CommunityPost>[],
        );
        _discoverFeedLoaded = true;
        _isLoadingDiscoverFeed = false;
        if (_activeFeed == CommunityFeedType.discover) {
          _communityPosts = _discoverFeedPosts;
        }
      }

      _isLoading = false;
    });

    if (posts == null && mounted) {
      final l10n = AppLocalizations.of(context)!;
      _showSnack(
        targetFollowing
            ? l10n.communityFollowingFeedUnavailableToast
            : l10n.communityDiscoverFeedUnavailableToast,
      );
    }

    _combinedFeedLoadInFlight = false;
  }

  Future<void> _loadCommunityData({
    bool? followingOnly,
    bool force = false,
  }) async {
    final bool targetFollowing =
        followingOnly ?? (_activeFeed == CommunityFeedType.following);
    final bool isActiveFeed =
        (_activeFeed == CommunityFeedType.following && targetFollowing) ||
            (_activeFeed == CommunityFeedType.discover && !targetFollowing);

    if (targetFollowing) {
      if (_isLoadingFollowingFeed && !force) return;
    } else {
      if (_isLoadingDiscoverFeed && !force) return;
    }

    if (mounted) {
      _applyState(() {
        if (targetFollowing) {
          _isLoadingFollowingFeed = true;
        } else {
          _isLoadingDiscoverFeed = true;
        }
        if (isActiveFeed) {
          _isLoading = true;
        }
      });
    }

    final walletAddress = _currentWalletAddress();
    await _ensureBackendAuthForCommunity(walletAddress);

    List<CommunityPost>? posts;
    try {
      posts = await _fetchCommunityFeed(followingOnly: targetFollowing);
      if (kDebugMode) {
        debugPrint(
          'CommunityScreen: loaded ${posts.length} ${targetFollowing ? 'following' : 'discover'} posts',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('CommunityScreen: error loading community data: $e');
      }
    }

    if (!mounted) return;

    _applyState(() {
      if (targetFollowing) {
        _followingFeedPosts = List<CommunityPost>.of(
          posts ?? const <CommunityPost>[],
        );
        _followingFeedLoaded = true;
        _isLoadingFollowingFeed = false;
        if (isActiveFeed) {
          _communityPosts = _followingFeedPosts;
          _isLoading = false;
        }
      } else {
        _discoverFeedPosts = List<CommunityPost>.of(
          posts ?? const <CommunityPost>[],
        );
        _discoverFeedLoaded = true;
        _isLoadingDiscoverFeed = false;
        if (isActiveFeed) {
          _communityPosts = _discoverFeedPosts;
          _isLoading = false;
        }
      }
    });

    if (posts == null || posts.isEmpty) {
      if (isActiveFeed && _communityPosts.isEmpty) {
        final alternative =
            targetFollowing ? _discoverFeedPosts : _followingFeedPosts;
        if (alternative.isNotEmpty) {
          final fallbackFeed = targetFollowing
              ? CommunityFeedType.discover
              : CommunityFeedType.following;
          final l10n = AppLocalizations.of(context)!;
          _showSnack(
            fallbackFeed == CommunityFeedType.following
                ? l10n.communityFollowingFeedUnavailableToast
                : l10n.communityDiscoverFeedUnavailableToast,
          );
          _applyState(() {
            _activeFeed = fallbackFeed;
            _communityPosts = alternative;
            try {
              _tabController.animateTo(
                fallbackFeed == CommunityFeedType.following
                    ? _tabFollowing
                    : _tabForYou,
              );
            } catch (_) {}
          });
        }
      }
    }
  }

  void _activateFeed(CommunityFeedType target) {
    if (!mounted) return;

    _applyState(() {
      _activeFeed = target;
      if (target == CommunityFeedType.following) {
        _communityPosts = _followingFeedPosts;
        _isLoading = _isLoadingFollowingFeed;
      } else {
        _communityPosts = _discoverFeedPosts;
        _isLoading = _isLoadingDiscoverFeed;
      }
    });

    if (target == CommunityFeedType.following) {
      if (!_followingFeedLoaded && !_isLoadingFollowingFeed) {
        _loadCommunityData(followingOnly: true);
      }
    } else {
      if (!_discoverFeedLoaded && !_isLoadingDiscoverFeed) {
        _loadCommunityData(followingOnly: false);
      }
    }
  }

  Future<void> _reloadCommunityFeedsForWallet({
    String? walletAddress,
    bool force = false,
  }) async {
    if (_communityReloadInFlight) return;
    _communityReloadInFlight = true;
    try {
      final normalized = walletAddress?.trim() ?? '';
      if (normalized.isNotEmpty) {
        try {
          await BackendApiService().ensureAuthLoaded(walletAddress: normalized);
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
              'CommunityScreen: ensureAuthLoaded failed for $normalized: $e',
            );
          }
        }
      }

      await _loadInitialFeeds(
        force: force,
        walletAddress: normalized.isNotEmpty ? normalized : null,
      );
    } finally {
      _communityReloadInFlight = false;
    }
  }

  void _onAppRefreshTriggered() {
    if (!mounted || _appRefreshProvider == null) return;
    final communityVersion = _appRefreshProvider!.communityVersion;
    final globalVersion = _appRefreshProvider!.globalVersion;
    final shouldRefresh = communityVersion != _lastCommunityRefreshVersion ||
        globalVersion != _lastGlobalRefreshVersion;
    _lastCommunityRefreshVersion = communityVersion;
    _lastGlobalRefreshVersion = globalVersion;
    if (!shouldRefresh) return;
    try {
      _lastWalletAddress = Provider.of<WalletProvider>(
        context,
        listen: false,
      ).currentWalletAddress;
    } catch (_) {}
    _reloadCommunityFeedsForWallet(
      walletAddress: _lastWalletAddress,
      force: true,
    );
  }

  void _startInitialCommunityLoad() {
    unawaited(() async {
      await _loadInitialFeeds();
      if (!mounted) return;
      _schedulePostFeedStartupWork();
    }());
  }

  void _schedulePostFeedStartupWork() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 250), () async {
          if (!mounted) return;

          if (kDebugMode) {
            debugPrint('CommunityScreen: post-feed startup work');
          }

          try {
            Provider.of<NavigationProvider>(
              context,
              listen: false,
            ).trackScreenVisit('community');
          } catch (_) {}

          try {
            SocketService().addNotificationListener(
              _onSocketNotificationForCommunity,
            );
          } catch (_) {}

          try {
            await SocketService().connect();
            if (!mounted) return;
            SocketService().addPostListener(_handleIncomingPost);
          } catch (_) {}

          try {
            final provider = Provider.of<NotificationProvider>(
              context,
              listen: false,
            );
            await provider.refresh();
            if (!mounted) return;
            _applyState(() {
              _bellUnreadCount = provider.unreadCount;
            });
            provider.addListener(_onNotificationProviderChange);
          } catch (_) {}

          try {
            final cp = Provider.of<ChatProvider>(context, listen: false);
            await cp.initialize();
            if (!mounted) return;
            _messageUnreadCount = Provider.of<NotificationProvider>(
              context,
              listen: false,
            ).messageUnreadCount;
          } catch (_) {}
        }),
      );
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
    _loadInitialFeeds(force: true);
  }

  void _handleIncomingPost(Map<String, dynamic> data) async {
    try {
      final id = (data['id'] ?? data['postId'] ?? data['post_id'])?.toString();
      if (id == null) return;
      if (_recentlyCreatedPostIds.remove(id)) return;
      if (_communityPosts.any((p) => p.id == id)) return;
      try {
        final post = await BackendApiService().getCommunityPostById(id);
        if (_isDuplicatePost(post)) return;
        if (!mounted) return;
        try {
          context.read<CommunitySubjectProvider>().primeFromPosts([post]);
        } catch (_) {}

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
    } catch (_) {}
  }

  void _onWalletProviderChanged() async {
    try {
      final walletProvider = Provider.of<WalletProvider>(
        context,
        listen: false,
      );
      final currentWallet = walletProvider.currentWalletAddress ?? '';
      final normalized = WalletUtils.normalize(currentWallet);
      final previous = WalletUtils.normalize(_lastWalletAddress);
      final hasChanged = previous != normalized;

      if (hasChanged) {
        _lastWalletAddress = normalized;
        await _reloadCommunityFeedsForWallet(
          walletAddress: normalized,
          force: true,
        );
        return;
      }

      if (_communityPosts.isNotEmpty) {
        context.read<CommunityInteractionsProvider>().hydratePostsFromServer(
              _communityPosts,
            );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('CommunityScreen: wallet interaction refresh failed: $e');
      }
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
    return Padding(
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
          onSelectSection: (index) => _tabController.animateTo(index),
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
                  showStatusIndicator: false,
                  cornerRadiusFactor: 0,
                ),
          actions: [
            CommunityFeedActionButton(
              // While search is open the same control closes it and says so.
              tooltip: _communitySearchVisible
                  ? l10n.commonClose
                  : l10n.commonSearch,
              icon: Icon(
                _communitySearchVisible ? Icons.close : Icons.search,
                color: iconColor,
                size: 24,
              ),
              onPressed: _toggleCommunitySearch,
            ),
            CommunityFeedActionButton(
              tooltip: l10n.commonNotifications,
              unreadCount: _bellUnreadCount,
              icon: ScaleTransition(
                scale: _bellScale,
                child: Icon(
                  _bellUnreadCount > 0
                      ? Icons.notifications
                      : Icons.notifications_outlined,
                  color: iconColor,
                  size: 24,
                ),
              ),
              onPressed: () => unawaited(_showNotifications()),
            ),
            Selector<NotificationProvider, int>(
              selector: (_, np) => np.messageUnreadCount,
              builder: (context, totalUnread, child) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (totalUnread > 0 && _messageScale.value == 1.0) {
                    _messagePulseController.forward(from: 0.0);
                  }
                });
                return CommunityFeedActionButton(
                  tooltip: l10n.messagesTitle,
                  unreadCount: totalUnread,
                  icon: ScaleTransition(
                    scale: _messageScale,
                    child: Icon(
                      totalUnread > 0
                          ? Icons.chat_bubble
                          : Icons.chat_bubble_outline,
                      // Ink, as the bell: the mark alone says unread, in the
                      // active role (contract 4.1).
                      color: iconColor,
                      size: 24,
                    ),
                  ),
                  onPressed: _openMessagesOverlay,
                );
              },
            ),
            CommunityFeedActionButton(
              tooltip: l10n.communityFabNewPost,
              icon: Icon(Icons.add, color: iconColor, size: 28),
              onPressed: () => unawaited(_handleAddPressed()),
            ),
          ],
        ),
      ),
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
      // The family's flat field, the same as the group search.
      flat: true,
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
          icon: Icon(
            Icons.close,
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

  Future<void> _onSocketNotificationForCommunity(
    Map<String, dynamic> data,
  ) async {
    if (!mounted) return;
    try {
      _bellController.forward(from: 0.0);
      // UI will be refreshed by NotificationProvider which is already listening for socket events and
      // updating the unread count and showing local notifications. No local show/dedupe here.
    } catch (_) {}
  }

  void _onNotificationProviderChange() {
    if (!mounted) return;
    try {
      final provider = Provider.of<NotificationProvider>(
        context,
        listen: false,
      );
      final newMessageCount = provider.messageUnreadCount;
      if (newMessageCount > _messageUnreadCount) {
        _messagePulseController.forward(from: 0.0);
      }
      _applyState(() {
        _bellUnreadCount = provider.unreadCount;
        _messageUnreadCount = newMessageCount;
      });
    } catch (_) {}
  }

  /// Opens the Messages overlay from the top bar, and again when a guest who
  /// asked to start a chat returns from sign-in.
  void _openMessagesOverlay() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final animationTheme = context.animationTheme;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: l10n.messagesTitle,
      barrierColor: scheme.primaryContainer.withValues(alpha: 0.7),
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
      onRefresh: () => _loadCommunityData(followingOnly: true),
      emptyIcon: Icons.feed,
      emptyTitle: l10n.communityFeedEmptyTitle,
      emptySubtitle: l10n.communityFeedEmptyDescription,
      showBufferedBanner: true,
    );
  }

  Widget _buildDiscoverTab() {
    final l10n = AppLocalizations.of(context)!;
    return _buildPostTimeline(
      onRefresh: () => _loadCommunityData(followingOnly: false),
      emptyIcon: Icons.travel_explore,
      emptyTitle: l10n.communityDiscoverEmptyTitle,
      emptySubtitle: l10n.communityDiscoverEmptyDescription,
    );
  }

  Widget _buildPostTimeline({
    required Future<void> Function() onRefresh,
    required IconData emptyIcon,
    required String emptyTitle,
    required String emptySubtitle,
    bool showBufferedBanner = false,
  }) {
    final filteredPosts = _filterPostsForQuery(_communityPosts);
    final hasQuery = _communitySearchQuery.isNotEmpty;
    final horizontalInset = _feedHorizontalInset;

    if (_isLoading) {
      return _buildSectionLoading();
    }

    if (filteredPosts.isEmpty) {
      final l10n = AppLocalizations.of(context)!;
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.only(
              bottom: KubusLayout.mainBottomNavBarHeight,
            ),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    _feedHorizontalInset,
                    KubusSpacing.lg,
                    _feedHorizontalInset,
                    0,
                  ),
                  child: _buildContributionCard(),
                ),
                // The state stands right under the entry, not in the middle of
                // a tall empty slot: it is the one message on the screen, and
                // on a small phone a slot pushed it under the navigation.
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    _feedColumnExtraInset,
                    KubusSpacing.md,
                    _feedColumnExtraInset,
                    0,
                  ),
                  child: EmptyStateCard(
                    flat: true,
                    icon: emptyIcon,
                    title: hasQuery ? l10n.commonNoResultsFound : emptyTitle,
                    description: hasQuery
                        ? l10n.communitySearchEmptyNoResults
                        : emptySubtitle,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
                  KubusSpacing.lg + KubusLayout.mainBottomNavBarHeight,
                ),
                itemCount: filteredPosts.length + 1,
                itemBuilder: (context, index) {
                  // One contextual contribution entry for this timeline.
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(
                        left: CommunityPostCard.flatActionReach,
                      ),
                      child: _buildContributionCard(),
                    );
                  }
                  final postIndex = index - 1;
                  return _buildPostCardForPost(filteredPosts[postIndex]);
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
        final l10n = AppLocalizations.of(context)!;
        if (!hub.groupsInitialized && hub.groupsLoading) {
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
            KubusSpacing.lg + KubusLayout.mainBottomNavBarHeight,
          ),
          children: [
            _buildGroupDirectoryHeader(),
            const SizedBox(height: KubusSpacing.md),
            _buildGroupSearchField(),
            const SizedBox(height: KubusSpacing.md),
            if (requested && hub.groupsError != null)
              _buildGroupErrorBanner(hasGroups
                  ? l10n.communityGroupsRefreshFailedToast
                  : l10n.communityGroupsLoadFailed)
            else if (matches &&
                !hasGroups &&
                hub.groupsInitialized &&
                !hub.groupsLoading)
              Padding(
                padding: const EdgeInsets.only(top: KubusSpacing.xl),
                child: EmptyStateCard(
                  flat: true,
                  icon: Icons.groups_outlined,
                  title: l10n.communityGroupsEmptyTitle,
                  description: hub.currentGroupSearchQuery.isEmpty
                      ? l10n.communityGroupsEmptyDescription
                      : l10n.communityGroupsEmptySearchDescription(
                          hub.currentGroupSearchQuery,
                        ),
                ),
              ),
            if (hasGroups)
              CommunityGroupSections(
                flat: true,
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
                child: Center(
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
