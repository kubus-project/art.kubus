part of '../desktop_community_screen.dart';

// Extracted from desktop_community_screen.dart (godfile split). Same library:
// private state access is intact. setState is routed through
// the State's _applyState shim.
extension _DesktopCommunityScreenStatePart1 on _DesktopCommunityScreenState {
  String _tabLabel(AppLocalizations l10n, String tabKey) {
    switch (tabKey) {
      case 'discover':
        return l10n.communityForYouTab;
      case 'following':
        return l10n.communityFollowingTab;
      case 'groups':
        return l10n.communityGroupsTab;
      case 'art':
        return l10n.communityArtTab;
      default:
        return tabKey;
    }
  }

  void _startInitialCommunityLoad({bool startupWork = true}) {
    scheduleMicrotask(() {
      if (!mounted) return;
      unawaited(() async {
        final currentTab = _tabs[_tabController.index];
        final timeline = currentTab == 'following'
            ? _following
            : currentTab == 'discover'
                ? _discover
                : null;
        if (timeline == null) {
          await _loadFeed();
        } else {
          await timeline.waitForCurrentRead();
          if (!mounted) return;
          if (!timeline.loaded || timeline.error != null) {
            await _loadFeed();
          }
        }
        if (!mounted) return;
        if (startupWork) _schedulePostFeedStartupWork();
      }());
    });
  }

  void _schedulePostFeedStartupWork() {
    _sidebarStartup?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _sidebarStartup = Timer(
        const Duration(milliseconds: 250),
        () async {
          if (!mounted) return;
          if (kDebugMode) {
            debugPrint('DesktopCommunityScreen: post-feed startup work');
          }
          _startSidebarRefresh();
        },
      );
    });
  }

  void _startSidebarRefresh() {
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    unawaited(_loadSidebarData().then((_) {
      if (mounted && fence.isCurrent) unawaited(_syncFollowingWallets());
    }));
  }

  void _handleSearchControllerChanged() {
    // The overlay listens for focus separately. A field being unmounted also
    // releases its anchor, which must not invalidate the screen during dispose.
    final query = _communitySearchController.state.query.trim().toLowerCase();
    if (!mounted || query == _feedQuery) return;
    _applyState(() => _feedQuery = query);
  }

  void _onAppRefreshTriggered() {
    if (!mounted || _appRefreshProvider == null) return;
    final communityVersion = _appRefreshProvider!.communityVersion;
    final globalVersion = _appRefreshProvider!.globalVersion;
    if (communityVersion == _lastCommunityRefreshVersion &&
        globalVersion == _lastGlobalRefreshVersion) {
      return;
    }
    _lastCommunityRefreshVersion = communityVersion;
    _lastGlobalRefreshVersion = globalVersion;

    if (_refreshInFlight) return;
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    _refreshInFlight = true;
    unawaited(() async {
      try {
        await _loadFeed();
        await _syncFollowingWallets();
      } finally {
        if (fence.isCurrent) _refreshInFlight = false;
      }
    }());
  }

  Future<void> _syncFollowingWallets() async {
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final read = ++_followingRead;
    try {
      // Null when the server did not answer: what is shown stays.
      final wallets = await UserService.getKnownFollowingUsers();
      if (wallets == null ||
          !mounted ||
          !fence.isCurrent ||
          read != _followingRead) {
        return;
      }
      _applyState(() {
        _followingWallets = wallets
            .map(WalletUtils.canonical)
            .where((w) => w.isNotEmpty)
            .toSet();
      });
    } catch (_) {
      // Keep the last known following set when the optional refresh fails.
    }
  }

  /// A follow pressed as a guest went through after the sign-in. The list may
  /// have been read before it: the button says so at once, and only a newer
  /// reading replaces that.
  void _applySettledFollow(String targetId) {
    final wallet = WalletUtils.canonical(targetId);
    if (!mounted || wallet.isEmpty) return;
    _applyState(() => _followingWallets.add(wallet));
    unawaited(_syncFollowingWallets());
  }

  Future<void> _toggleSuggestedFollow({
    required String walletAddress,
    required String displayName,
  }) {
    final request = _performSuggestedFollow(
      walletAddress: walletAddress,
      displayName: displayName,
    );
    widget.onFollowActionForTesting?.call(request);
    return request;
  }

  Future<void> _performSuggestedFollow({
    required String walletAddress,
    required String displayName,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = context.read<ProfileProvider>();
    // A session whose profile is still being read, or could not be read, may
    // follow: the gate would let it pass and nothing would happen.
    if (profileProvider.isGuest) {
      await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.commonFollow,
        returnRoute: '/community',
        actionType: PendingActionType.follow,
        targetType: PendingActionTargetType.user,
        targetId: walletAddress,
        targetLabel: displayName,
        sourceScreen: 'desktop_community_suggestions',
      );
      return;
    }

    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    final fence = CommunitySessionFence(
      context.read<CommunityHubProvider>(),
    );
    final actionKey = '${fence.session}:$wallet';
    if (_followRequestsInFlight.contains(actionKey)) return;

    final wasFollowing = _followingWallets.contains(wallet);
    final shouldFollow = !wasFollowing;

    _applyState(() {
      _followRequestsInFlight.add(actionKey);
      if (shouldFollow) {
        _followingWallets.add(wallet);
      } else {
        _followingWallets.remove(wallet);
      }
    });

    var keepPendingFollowBusy = false;
    try {
      if (await ProfilePackageController.hasQueuedFollow(wallet)) {
        if (!mounted || !fence.isCurrent) return;
        keepPendingFollowBusy = true;
        _applyState(() {
          _pendingSuggestedFollowTargets[actionKey] = wallet;
          if (wasFollowing) {
            _followingWallets.add(wallet);
          } else {
            _followingWallets.remove(wallet);
          }
        });
        // The queue may have been sent between its read and this entry.
        scheduleMicrotask(_onSuggestedFollowOutboxChanged);
        return;
      }
      final mutation = await ProfilePackageController.setWalletFollowState(
        walletAddress: wallet,
        shouldFollow: shouldFollow,
        displayName: displayName,
      );
      if (!mounted || !fence.isCurrent) return;
      if (mutation.pending) {
        keepPendingFollowBusy = true;
        _applyState(() {
          _pendingSuggestedFollowTargets[actionKey] = wallet;
          if (wasFollowing) {
            _followingWallets.add(wallet);
          } else {
            _followingWallets.remove(wallet);
          }
        });
        scheduleMicrotask(_onSuggestedFollowOutboxChanged);
        return;
      }
      _applyState(() {
        _followRequestsInFlight.remove(actionKey);
        if (mutation.isFollowing) {
          _followingWallets.add(wallet);
        } else {
          _followingWallets.remove(wallet);
        }
      });

      final confirmed = mutation.isFollowing == shouldFollow;
      if (confirmed) {
        _appRefreshProvider?.triggerCommunity();
        _appRefreshProvider?.triggerProfile();
      }
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            confirmed
                ? (shouldFollow
                    ? l10n.userProfileNowFollowingToast(displayName)
                    : l10n.userProfileUnfollowedToast(displayName))
                : l10n.userProfileFollowUpdateFailedToast,
          ),
          duration: Duration(seconds: confirmed ? 2 : 3),
        ),
      );
    } catch (_) {
      if (!mounted || !fence.isCurrent) return;
      _applyState(() {
        _followRequestsInFlight.remove(actionKey);
        if (wasFollowing) {
          _followingWallets.add(wallet);
        } else {
          _followingWallets.remove(wallet);
        }
      });

      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.userProfileFollowUpdateFailedToast),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (!keepPendingFollowBusy && mounted && fence.isCurrent) {
        _applyState(() => _followRequestsInFlight.remove(actionKey));
      }
    }
  }

  void _onSuggestedFollowOutboxChanged() {
    if (!mounted || _pendingSuggestedFollowTargets.isEmpty) return;
    final pending = Map<String, String>.of(_pendingSuggestedFollowTargets);
    for (final entry in pending.entries) {
      unawaited(
        _reconcilePendingSuggestedFollow(entry.key, entry.value),
      );
    }
  }

  Future<void> _reconcilePendingSuggestedFollow(
    String actionKey,
    String wallet,
  ) async {
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    try {
      if (await ProfilePackageController.hasQueuedFollow(wallet)) return;
      if (!mounted ||
          !fence.isCurrent ||
          _pendingSuggestedFollowTargets[actionKey] != wallet) {
        return;
      }
      final confirmed =
          await ProfilePackageController.fetchWalletFollowState(wallet);
      if (!mounted ||
          !fence.isCurrent ||
          _pendingSuggestedFollowTargets[actionKey] != wallet) {
        return;
      }
      _applyState(() {
        _pendingSuggestedFollowTargets.remove(actionKey);
        _followRequestsInFlight.remove(actionKey);
        // An unreadable answer changes nothing shown, but the button works
        // again: a repeated follow is one follow on the server.
        if (confirmed == true) _followingWallets.add(wallet);
        if (confirmed == false) _followingWallets.remove(wallet);
      });
    } catch (_) {
      // A failed follow-state read leaves this card's reconciliation pending.
    }
  }

  Future<void> _loadFeed() async {
    await _loadActiveFeed();

    // Trending topics are loaded in parallel with the feeds. When the trending
    // request finishes before the feed data is available, we end up with
    // "0 tagged posts" because the backend trending endpoint does not include
    // community tag counts. Once feeds are loaded, enrich (or seed) trending
    // counts from the local posts so the desktop sidebar stays informative.
    if (!mounted) return;
    _enrichTrendingTopicsFromFeedCounts();
  }

  Future<void> _loadActiveFeed() async {
    final currentTab = _tabs[_tabController.index];
    switch (currentTab) {
      case 'following':
        await _loadFollowingFeed();
        break;
      case 'groups':
        final communityProvider = context.read<CommunityHubProvider>();
        if (!communityProvider.groupsInitialized) {
          await communityProvider.loadGroups(loadMore: false);
        }
        break;
      case 'art':
        await _loadArtFeed(force: true);
        break;
      case 'discover':
      default:
        await _loadDiscoverFeed();
        break;
    }
  }

  void _ensureActiveTabLoaded() {
    final currentTab = _tabs[_tabController.index];
    switch (currentTab) {
      case 'following':
        _following.demand(
            context.read<CommunityInteractionsProvider>(), _loadFollowingFeed);
        break;
      case 'groups':
        final communityProvider = context.read<CommunityHubProvider>();
        if (!communityProvider.groupsInitialized &&
            !communityProvider.groupsLoading) {
          unawaited(communityProvider.loadGroups(loadMore: false));
        }
        break;
      case 'art':
        unawaited(_loadArtFeed());
        break;
      case 'discover':
      default:
        _discover.demand(
            context.read<CommunityInteractionsProvider>(), _loadDiscoverFeed);
        break;
    }
  }

  /// Loads the Art discovery feed (personalised, nearby, new and noteworthy).
  /// Without a usable location it falls back to public discovery.
  Future<void> _loadArtFeed({
    bool force = false,
    bool promptForLocation = false,
  }) =>
      refreshArtDiscovery(
        context,
        force: force,
        promptForLocation: promptForLocation,
      );

  void _enrichTrendingTopicsFromFeedCounts() {
    if (!mounted) return;
    final fallback = _buildFallbackTrendingTopics();
    if (fallback.isEmpty) return;

    // If trending wasn't loaded yet (or failed), seed from feed-derived counts.
    if (_trendingTopics.isEmpty) {
      _applyState(() {
        _trendingTopics = fallback.length > 12
            ? fallback.sublist(0, 12)
            : List<Map<String, dynamic>>.from(fallback);
        _trendingFromFeed = true;
      });
      return;
    }

    final fallbackCounts = <String, int>{
      for (final item in fallback)
        (item['tag'] as String).toLowerCase(): (item['count'] as int),
    };

    var changed = false;
    final updated = <Map<String, dynamic>>[];
    for (final entry in _trendingTopics) {
      final rawTag = entry['tag'];
      final normalizedTag = _sanitizeTagValue(rawTag)?.toLowerCase();
      if (normalizedTag == null) {
        updated.add(Map<String, dynamic>.from(entry));
        continue;
      }

      final currentValue = entry['count'];
      final currentCount = currentValue is num
          ? currentValue
          : num.tryParse(currentValue?.toString() ?? '') ?? 0;

      if (currentCount == 0 && fallbackCounts.containsKey(normalizedTag)) {
        updated.add({
          ...entry,
          'tag': _sanitizeTagValue(rawTag) ?? rawTag,
          'count': fallbackCounts[normalizedTag]!,
        });
        changed = true;
      } else {
        // Ensure count is consistently numeric.
        updated.add({
          ...entry,
          'tag': _sanitizeTagValue(rawTag) ?? rawTag,
          'count': currentCount,
        });
      }
    }

    if (!changed) return;
    _applyState(() {
      _trendingTopics = updated;
      _trendingFromFeed = true;
    });
  }

  Future<void> _loadDiscoverFeed({String? sortOverride}) {
    if (sortOverride != null) _discoverSortMode = sortOverride;
    return _loadTimeline(_discover, _discoverSortMode);
  }

  Future<void> _loadTimeline(
    CommunityTimeline list,
    String sort, {
    bool loadMore = false,
  }) {
    if (!list.loaded &&
        list.following &&
        context.read<HomeFollowingProvider?>()?.isFollowingEnabled == false) {
      return Future<void>.value();
    }
    final fetch = _arOnly.contains(list.following ? 'following' : 'discover')
        ? ({
            required int page,
            required int limit,
            required void Function(int rawPageCount) onRawPageCount,
          }) =>
            _backendApi.getCommunityPosts(
              page: page,
              limit: limit,
              followingOnly: list.following,
              surface: list.following ? 'following' : 'discover',
              arOnly: true,
              sort: sort,
              onRawPageCount: onRawPageCount,
            )
        : null;
    final owner = context.read<CommunityInteractionsProvider>();
    final args = (
      sort: sort,
      mounted: () => mounted,
      changed: () => _applyState(() {}),
      prime: _primeSubjectPreviews,
      fetch: fetch,
    );
    return loadMore
        ? list.loadMore(
            owner,
            sort: args.sort,
            mounted: args.mounted,
            changed: args.changed,
            prime: args.prime,
            fetch: args.fetch,
          )
        : list.read(
            owner,
            sort: args.sort,
            mounted: args.mounted,
            changed: args.changed,
            prime: args.prime,
            fetch: args.fetch,
          );
  }

  Future<void> _loadSidebarData() async {
    if (kDebugMode) {
      debugPrint('DesktopCommunityScreen: sidebar/suggestions fetch');
    }
    await Future.wait([
      _loadTrendingTopics(),
      _loadSuggestions(),
    ]);
  }

  Future<void> _loadTrendingTopics() async {
    if (!mounted) return;
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    _applyState(() {
      _isLoadingTrending = true;
      _trendingError = null;
    });
    try {
      final backend = BackendApiService();
      // Prefer real community tag counts from the community API.
      // This endpoint returns { tag, count }.
      final tagResults = await backend.getTrendingCommunityTags();

      // Fallback to the search trending endpoint only if the community tag
      // endpoint is empty/unavailable.
      final searchResults = tagResults.isEmpty
          ? await backend.getTrendingSearches(limit: 24)
          : const <Map<String, dynamic>>[];

      if (!mounted || !fence.isCurrent) return;
      var normalized = _normalizeTrendingTopics(
          tagResults.isNotEmpty ? tagResults : searchResults,
          communityTags: tagResults.isNotEmpty);
      var usedFallback = false;
      final fallback = _buildFallbackTrendingTopics();
      final fallbackCounts = {
        for (final item in fallback)
          (item['tag'] as String).toLowerCase(): item['count'] as int
      };

      if (normalized.isEmpty && fallback.isNotEmpty) {
        normalized = List<Map<String, dynamic>>.from(fallback);
        usedFallback = true;
      } else if (normalized.length < 6 && fallback.isNotEmpty) {
        final seen = normalized
            .map((entry) => entry['tag']?.toString().toLowerCase())
            .whereType<String>()
            .toSet();
        for (final entry in fallback) {
          final key = entry['tag']?.toString().toLowerCase();
          if (key == null || seen.contains(key)) continue;
          normalized.add(entry);
          seen.add(key);
          usedFallback = true;
          if (normalized.length >= 12) break;
        }
      }

      // If backend provided tags but without counts, enrich from fallback map
      for (final entry in normalized) {
        final tag = entry['tag']?.toString().toLowerCase();
        if (tag == null) continue;
        final count = (entry['count'] ?? 0) as num;
        if (count == 0 && fallbackCounts.containsKey(tag)) {
          entry['count'] = fallbackCounts[tag]!;
          usedFallback = true;
        }
      }

      if (normalized.length > 12) {
        normalized = normalized.sublist(0, 12);
      }
      if (mounted && fence.isCurrent) {
        _applyState(() {
          _trendingTopics = normalized;
          _isLoadingTrending = false;
          _trendingFromFeed = usedFallback;
        });
      }
    } catch (e) {
      if (mounted && fence.isCurrent) {
        _applyState(() {
          _trendingError = e.toString();
          _isLoadingTrending = false;
          _trendingFromFeed = false;
        });
      }
    }
  }

  Future<void> _loadSuggestions() {
    final request = _performLoadSuggestions();
    widget.onSuggestionsLoadForTesting?.call(request);
    return request;
  }

  Future<void> _performLoadSuggestions() async {
    if (!mounted) return;
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    final locale = Localizations.localeOf(context).languageCode;
    _applyState(() {
      _isLoadingSuggestions = true;
      _suggestionsError = null;
    });
    try {
      final backend = BackendApiService();
      final aggregated = <Map<String, dynamic>>[];

      try {
        final featured = await backend.getPublicHomeRails(locale: locale);
        final suggestionItems = featured.rails
            .where((rail) =>
                rail.entityType == PromotionEntityType.profile ||
                rail.entityType == PromotionEntityType.institution)
            .expand((rail) => rail.items)
            .toList(growable: false);
        aggregated.addAll(
          suggestionItems
              .map(_promotionRailItemToSuggestion)
              .whereType<Map<String, dynamic>>(),
        );
      } catch (e) {
        debugPrint('Featured artists fetch failed: $e');
      }

      if (aggregated.length < 8) {
        try {
          final general = await backend.listArtists(limit: 20, offset: 0);
          aggregated.addAll(general);
        } catch (e) {
          debugPrint('General artists fetch failed: $e');
        }
      }

      if (aggregated.length < 8) {
        try {
          final response =
              await backend.search(query: 'art', type: 'profiles', limit: 20);
          aggregated.addAll(communitySearchRows(response, 'profiles'));
        } catch (e) {
          debugPrint('Profile search fallback failed: $e');
        }
      }

      final artists = _dedupeSuggestedProfiles(aggregated, take: 8);
      if (mounted && fence.isCurrent) {
        _applyState(() {
          _suggestedArtists = artists;
          _isLoadingSuggestions = false;
        });
      }
    } catch (e) {
      if (mounted && fence.isCurrent) {
        _applyState(() {
          _suggestionsError = e.toString();
          _isLoadingSuggestions = false;
        });
      }
    }
  }

  Future<void> _loadFollowingFeed({String? sortOverride}) {
    if (sortOverride != null) _followingSortMode = sortOverride;
    final request = _loadTimeline(_following, _followingSortMode);
    widget.onFollowingReadForTesting?.call(request);
    return request;
  }

  Widget _buildPaneView(_PaneRoute route, ThemeProvider themeProvider,
      [double lead = 0]) {
    Widget child;
    switch (route.type) {
      case _PaneViewType.tagFeed:
        final tag = route.tag ?? '';
        child = _buildTagFeedPane(tag, themeProvider, lead);
        break;
      case _PaneViewType.postDetail:
        final post = route.post;
        child = post == null
            ? const SizedBox.shrink()
            : _buildPostDetailPane(
                post,
                themeProvider: themeProvider,
                initialAction: route.initialAction,
                media: route.media,
              );
        break;
    }
    return KeyedSubtree(
      key: ValueKey(route.viewKey),
      child: child,
    );
  }

  void _popPane() {
    if (_paneStack.isEmpty) return;
    _applyState(() {
      _paneStack.removeLast();
    });
  }

  Widget _buildTagFeedPane(String tag, ThemeProvider theme, double lead) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    // _openTagFeed validates the tag before pushing a route.
    final key = tag.toLowerCase();
    final list = _tagFeeds.putIfAbsent(key, _TagFeedState.new);
    final interactions = context.watch<CommunityInteractionsProvider>();
    final posts = interactions.withoutDeletedPosts(
      _sortPosts(list.posts, list.sortMode),
    );
    final count = _trendingTopics
        .where((topic) => topic['tag']?.toString().toLowerCase() == key)
        .firstOrNull?['count'];
    Future<void> refresh() => _loadTagFeed(tag, forceRefresh: true);
    list.demand(interactions, refresh);
    Widget heading() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              // Inside the shell the rail has the one Back (R65).
              if (!KubusIslandScope.railHasBackOf(context))
                _feedIcon(KubusGlyph.back, l.desktopCommunityBackToFeedTooltip,
                    _popPane),
              // The controls beside the feed sort and refresh this list too.
              Expanded(
                  child: HomeHeading.panel('#$tag',
                      trailing: count is num && count > 0
                          ? Text(l.desktopCommunityTagCount(count.toInt()),
                              style: type.small)
                          : null)),
            ]),
            const SizedBox(height: KubusSpace.s21),
            if (list.loading)
              _feedLoading(l.desktopCommunityTagFeedLoadingPostsLabel(tag))
            else if (list.error != null)
              HomeMessage(l.commonDidNotLoad, retry: refresh)
            else if (posts.isEmpty)
              _feedNotice(l.desktopCommunityTagFeedNoPostsFoundError(tag),
                  l.commonRefresh, refresh),
          ],
        );
    return RefreshIndicator(
      key: ValueKey('tag-pane-$key'),
      onRefresh: refresh,
      color: KubusFamilyColors.of(context).active,
      child: ListView.builder(
        key: PageStorageKey('tag-feed-$key'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _listPadding(lead),
        itemCount: posts.length + 1,
        itemBuilder: (_, index) => index == 0
            ? Padding(
                padding: const EdgeInsets.only(
                    left: CommunityPostCard.flatActionReach),
                child: heading())
            : IndexedSemantics(
                index: index - 1,
                child:
                    OwnPlace(child: _buildPostCard(posts[index - 1], theme))),
        addSemanticIndexes: false,
        semanticChildCount: posts.length,
      ),
    );
  }

  Widget _buildPostDetailPane(
    CommunityPost post, {
    required ThemeProvider themeProvider,
    PostDetailInitialAction? initialAction,
    CommunityPostMediaSelection? media,
  }) {
    return Container(
      key: ValueKey('post-pane-${post.id}'),
      // It covers the feed below on the page's own ground.
      color: KubusFamilyColors.of(context).ground,
      child: PostDetailScreen(
        post: post,
        initialAction: initialAction,
        initialMediaIndex: media?.index ?? 0,
        initialMediaUrl: media?.url,
        onClose: _popPane,
      ),
    );
  }

  Future<void> _openTagFeed(String rawTag) async {
    final sanitized = _sanitizeTagValue(rawTag);
    if (sanitized == null) return;
    final tagKey = sanitized.toLowerCase();
    _applyState(() {
      _paneStack.removeWhere(
        (route) =>
            route.type == _PaneViewType.tagFeed &&
            (route.tag?.toLowerCase() == tagKey),
      );
      _paneStack.add(_PaneRoute.tag(sanitized));
    });
    await _loadTagFeed(sanitized);
  }

  Future<void> _updateTagFeedFilters(
    String tag, {
    bool? followingOnly,
    bool? arOnly,
    String? sortMode,
  }) async {
    final sanitized = _sanitizeTagValue(tag);
    if (sanitized == null) return;
    final key = sanitized.toLowerCase();
    final previous = _tagFeeds[key]!;
    _tagFeeds[key] = _TagFeedState(
      followingOnly: followingOnly ?? previous.following,
      arOnly: arOnly ?? previous.arOnly,
      sortMode: sortMode ?? previous.sortMode,
    )..posts = previous.posts;
    await _loadTagFeed(sanitized, forceRefresh: true);
  }

  Future<void> _loadTagFeed(String tag, {bool forceRefresh = false}) async {
    final sanitized = _sanitizeTagValue(tag);
    if (sanitized == null) return;
    final key = sanitized.toLowerCase();
    final list = _tagFeeds.putIfAbsent(key, _TagFeedState.new);
    final fetched = list.lastFetched;
    if (!forceRefresh &&
        fetched != null &&
        list.posts.isNotEmpty &&
        DateTime.now().difference(fetched) < const Duration(minutes: 5)) {
      return;
    }
    final owner = context.read<CommunityInteractionsProvider>();
    final person = owner.session;
    bool current() =>
        mounted && owner.session == person && identical(list, _tagFeeds[key]);
    await list.read(owner,
        sort: list.sortMode,
        mounted: current,
        changed: () => _applyState(() {}),
        prime: _primeSubjectPreviews,
        fetch: ({
          required int page,
          required int limit,
          required void Function(int rawPageCount) onRawPageCount,
        }) async {
          try {
            final rows = await _backendApi.getCommunityPosts(
                page: page,
                limit: limit,
                tag: sanitized,
                sort: list.sortMode,
                followingOnly: list.following,
                arOnly: list.arOnly,
                onRawPageCount: onRawPageCount);
            // A local tag match cannot prove a follow relationship or AR.
            if (rows.isNotEmpty ||
                !current() ||
                list.following ||
                list.arOnly) {
              return rows;
            }
          } catch (_) {
            if (!current() || list.following || list.arOnly) rethrow;
            final local = _filterLocalPostsByTag(sanitized);
            if (local.isEmpty) rethrow;
            return local;
          }
          return _filterLocalPostsByTag(sanitized);
        });
  }
}
