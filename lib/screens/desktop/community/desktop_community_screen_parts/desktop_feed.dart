part of '../desktop_community_screen.dart';

extension _DesktopFeed on _DesktopCommunityScreenState {
  String? get _activeTag => _paneStack.lastOrNull?.tag;

  void _leaveTags() {
    if (_activeTag != null) {
      _applyState(() => _paneStack
          .removeWhere((route) => route.type == _PaneViewType.tagFeed));
    }
  }

  void _selectSection(int index) {
    _leaveTags();
    _tabController.index = index;
  }

  // The shell centres the island and the entire grid together. A functions
  // panel can leave the page less room than the shell's full reading width.
  Widget _desktopBoard(ThemeProvider theme) =>
      LayoutBuilder(builder: (context, box) {
        final grid = KubusGrid.forWidth(box.maxWidth);
        final board = KubusGrid.forWidth(DesktopShellFrame.maxWidth);
        final inset = KubusIslandMetrics.uprightInset(box.maxWidth);
        final narrow = box.maxWidth < KubusIslandMetrics.uprightFrom;
        final start = narrow ? KubusSpace.s21 : math.max(inset, grid.titleX);
        final reading = narrow ? start : grid.readingX;
        final railBeside = grid.isDesktop && grid.span(3) >= 260;
        final gap = grid.gap;
        final width = math.min(board.span(5),
            railBeside ? grid.span(5) : box.maxWidth - reading - grid.gutter);
        final rail = _rail(theme);
        final l = AppLocalizations.of(context)!;
        final tag = _activeTag;
        final panel =
            _showMessagesPanel || (_paneStack.isNotEmpty && tag == null);
        final top = MediaQuery.paddingOf(context).top + board.gutter;
        final controls = _controls(theme);
        Widget scroll(Widget child) => SingleChildScrollView(
            primary: false,
            padding: EdgeInsets.only(top: top, bottom: KubusSpace.s55),
            child: child);
        // Keep the draft in its own scroll view. A changing media tray must
        // never scroll the reorder controls off the top of a nested header.
        final feed =
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: box.maxHeight *
                      (narrow || _isComposerExpanded ? .8 : .5)),
              child: SingleChildScrollView(
                  controller: _feedScroll,
                  child: Padding(
                      padding: EdgeInsets.only(
                          top: top,
                          left: CommunityPostCard.flatActionReach,
                          bottom: KubusSpace.s34),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (narrow) ...[
                              controls,
                              const SizedBox(height: KubusSpace.s21)
                            ],
                            if (_searchOpen && tag == null) ...[
                              CommunitySearchBar(
                                  controller: _communitySearchController,
                                  hintText: l.desktopCommunitySearchHint,
                                  semanticsLabel: l.commonSearch,
                                  onSubmitted: _handleSearchSubmit,
                                  autofocus: true,
                                  flat: true),
                              const SizedBox(height: KubusSpace.s13)
                            ],
                            _composer(theme),
                            if (narrow) rail,
                          ])))),
          Expanded(
              child: Stack(fit: StackFit.expand, children: [
            Offstage(
                offstage: tag != null,
                child: TabBarView(controller: _tabController, children: [
                  for (final tab in _tabs) _buildFeedList(tab, theme)
                ])),
            if (tag != null) _buildPaneView(_paneStack.last, theme),
          ]))
        ]);
        return Stack(fit: StackFit.expand, children: [
          Offstage(
              offstage: panel,
              child: Padding(
                  padding: EdgeInsets.only(left: start),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!narrow) ...[
                          SizedBox(
                              width: reading - start - gap,
                              child: scroll(Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    controls,
                                    if (!railBeside) ...[
                                      const SizedBox(height: KubusSpace.s34),
                                      rail
                                    ],
                                  ]))),
                          SizedBox(
                              width: gap - CommunityPostCard.flatActionReach)
                        ],
                        SizedBox(
                            width: narrow
                                ? width
                                : width + CommunityPostCard.flatActionReach,
                            child: feed),
                        if (railBeside) ...[
                          SizedBox(width: gap),
                          SizedBox(
                              width: math.min(board.span(3), grid.span(3)),
                              child: scroll(rail)),
                        ]
                      ]))),
          if (panel)
            Padding(
                padding: EdgeInsets.only(left: narrow ? 0 : inset),
                child: Row(children: [
                  if (_paneStack.isNotEmpty && tag == null)
                    Expanded(child: _buildPaneView(_paneStack.last, theme)),
                  if (_showMessagesPanel &&
                      (!narrow || _paneStack.isEmpty || tag != null))
                    SizedBox(
                        width: _paneStack.isEmpty || tag != null
                            ? box.maxWidth - (narrow ? 0 : inset)
                            : board.span(3),
                        child: Column(children: [
                          Align(
                              alignment: Alignment.centerLeft,
                              child: _feedLink(l.commonFeed,
                                  () => _handleSidebarTabChange(false))),
                          Expanded(child: _buildMessagesPanel(theme))
                        ]))
                ])),
        ]);
      });

  Widget _feedIcon(KubusGlyph glyph, String label, VoidCallback onTap,
          {bool unread = false}) =>
      IconButton(
          onPressed: onTap,
          tooltip: label,
          style: IconButton.styleFrom(
              shape: const RoundedRectangleBorder(),
              minimumSize: const Size.square(48)),
          icon: Stack(clipBehavior: Clip.none, children: [
            KubusIcon(glyph,
                size: 24, color: KubusFamilyColors.of(context).ink),
            if (unread)
              Positioned(
                  right: 0,
                  top: 0,
                  child: SizedBox.square(
                      dimension: KubusSpace.s8,
                      child: ColoredBox(
                          color: KubusFamilyColors.of(context).active))),
          ]));

  Widget _feedLink(String label, VoidCallback tap) => KubusFlatTap(
      onTap: tap,
      semanticLabel: label,
      child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Align(
              widthFactor: 1,
              heightFactor: 1,
              alignment: Alignment.centerLeft,
              child: Text(label, style: KubusFamilyType.of(context).link))));

  Widget _feedLoading(String message) => MediaQuery.disableAnimationsOf(context)
      ? _feedNotice(message)
      : Align(
          alignment: Alignment.centerLeft,
          child: InlineLoading.square(
              size: 40,
              tileSize: 6,
              color: KubusFamilyColors.of(context).active,
              semanticLabel: message));

  Widget _feedNotice(String message, [String? label, VoidCallback? tap]) =>
      Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, style: KubusFamilyType.of(context).body),
            if (label != null && tap != null) _feedLink(label, tap),
          ]);

  Widget _controls(ThemeProvider theme) {
    final l = AppLocalizations.of(context)!;
    final tab = _tabs[_tabController.index];
    final chat = context.watch<ChatProvider?>();
    final profile = context.watch<ProfileProvider>();
    final unread = profile.isSignedIn &&
        (chat?.unreadCounts.values.any((n) => n > 0) ?? false);
    final actions =
        Wrap(spacing: KubusSpace.s8, alignment: WrapAlignment.end, children: [
      _feedIcon(
          _searchOpen && _activeTag == null
              ? KubusGlyph.close
              : KubusGlyph.search,
          _searchOpen && _activeTag == null ? l.commonClose : l.commonSearch,
          () {
        final closing = _searchOpen && _activeTag == null;
        _leaveTags();
        if (closing) {
          _communitySearchController.clearQueryWithContext(context);
        }
        _applyState(() => _searchOpen = !closing);
        if (_feedScroll.hasClients) _feedScroll.jumpTo(0);
      }),
      _feedIcon(
          KubusGlyph.mail, l.messagesTitle, () => _handleSidebarTabChange(true),
          unread: unread),
      _feedIcon(KubusGlyph.add, l.communityFabNewPost, () {
        if (_tabController.index < 2) {
          unawaited(_requestComposer(
              intent: CommunityComposeIntent.post, open: _openComposeDialog));
        } else {
          _applyState(() => _createOpen = !_createOpen);
        }
      }),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, box) {
        // Measure the word before placing controls in the clear corners.
        final room = box.maxWidth;
        final ramp = KubusSquareTitle.rampOf(context, l.commonFeed,
            slant: KubusSlant.falling, room: room);
        final compact = room < 320 ||
            MediaQuery.textScalerOf(context).scale(130) > room / 2;
        final sections = SizedBox(
            width: math.max(130, MediaQuery.textScalerOf(context).scale(130)),
            child: CommunityFeedSections(
                desktop: true,
                sections: [
                  for (final (i, name) in _tabs.indexed)
                    CommunityFeedSection(label: _tabLabel(l, name), index: i)
                ],
                selectedIndex: _tabController.index,
                onSelectSection: _selectSection));
        final title = KubusSquareTitle(
            title: l.commonFeed,
            slant: KubusSlant.falling,
            gutter: 0,
            square: ramp == null || ramp.square < 8 ? 8 : ramp.square,
            contentGap: 0,
            underHighEnd: compact
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: KubusSpace.s8),
                    child: sections));
        return compact
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                actions,
                title,
                const SizedBox(height: KubusSpace.s13),
                sections
              ])
            : Stack(alignment: Alignment.topRight, children: [title, actions]);
      }),
      if (_createOpen) ...[
        if (tab == 'groups') ...[
          _feedLink(l.desktopCommunityCreateOptionCreateGroup,
              () => _requestCreateGroup(theme)),
          _feedLink(
              l.desktopCommunityCreateOptionGroupPost,
              () => _requestComposer(
                  intent: CommunityComposeIntent.groupPost,
                  open: _openComposeDialog)),
        ] else ...[
          _feedLink(
              l.desktopCommunityCreateOptionArtDrop,
              () => _requestComposer(
                  intent: CommunityComposeIntent.artDrop,
                  open: _openArtDropComposer)),
          _feedLink(
              l.desktopCommunityCreateOptionPostReview,
              () => _requestComposer(
                  intent: CommunityComposeIntent.review,
                  open: _openComposeDialog)),
        ]
      ],
      if (_tabController.index < 2 || _activeTag != null) ...[
        const SizedBox(height: KubusSpace.s21),
        _filters(tab, l),
        if (tab == 'discover')
          const Padding(
              padding: EdgeInsets.only(top: KubusSpace.s34),
              child: ContextualContributionCard(
                  returnRoute: '/community', desktopFeed: true)),
      ]
    ]);
  }

  Widget _filters(String tab, AppLocalizations l) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final tag = _activeTag;
    final tagged = tag == null ? null : _tagFeeds[tag.toLowerCase()];
    final ar = tagged?.arOnly ?? _arOnly.contains(tab);
    final sort = tagged?.sortMode ??
        (tab == 'following' ? _followingSortMode : _discoverSortMode);
    Future<void> refresh() =>
        tag == null ? _loadFeed() : _loadTagFeed(tag, forceRefresh: true);
    final options = {
      if (tag == null) 'hybrid': l.desktopCommunitySortHybrid,
      'recent': l.desktopCommunitySortRecent,
      'popularity': l.desktopCommunitySortTop
    };
    Widget filter(String label, bool value, {bool following = false}) {
      final selected =
          tagged == null || value ? ar == value : tagged.following == following;
      return SizedBox(
          width: 112,
          child: Material(
              color: selected ? colors.ink : Colors.transparent,
              child: KubusFlatTap(
                  onTap: () {
                    if (tag != null && tagged != null) {
                      if (value) {
                        unawaited(_updateTagFeedFilters(tag, arOnly: !ar));
                      } else {
                        unawaited(_updateTagFeedFilters(tag,
                            followingOnly: following));
                      }
                    } else if (ar != value) {
                      _changeTimeline(tab, arOnly: value);
                    }
                  },
                  selected: selected,
                  semanticLabel: label,
                  child: Container(
                      alignment: Alignment.center,
                      constraints: const BoxConstraints(minHeight: 44),
                      padding:
                          const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
                      child: Text(label,
                          textAlign: TextAlign.center,
                          style: type.smallStrong.copyWith(
                              color:
                                  selected ? colors.ground : colors.ink))))));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l.desktopCommunityShow, style: type.smallStrong),
      const SizedBox(height: KubusSpace.s8),
      Wrap(spacing: KubusSpace.s13, runSpacing: KubusSpace.s8, children: [
        filter(l.desktopCommunityFilterAllPosts, false),
        if (tag != null && tagged != null)
          filter(l.communityFollowingTab, false, following: true),
        filter(l.desktopCommunityFilterArOnly, true)
      ]),
      const SizedBox(height: KubusSpace.s21),
      Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: KubusSpace.s21,
          children: [
            PopupMenuButton<String>(
                tooltip: l.desktopCommunitySortTitle,
                initialValue: sort,
                color: colors.ground,
                shape: const RoundedRectangleBorder(),
                elevation: 0,
                onSelected: (s) {
                  if (sort == s) return;
                  if (tag != null) {
                    unawaited(_updateTagFeedFilters(tag, sortMode: s));
                  } else {
                    _changeTimeline(tab, sort: s);
                  }
                },
                itemBuilder: (_) => [
                      for (final option in options.entries)
                        PopupMenuItem(
                            value: option.key,
                            child: Text(option.value, style: type.smallStrong))
                    ],
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                          child: Text(options[sort]!, style: type.smallStrong)),
                      const SizedBox(width: KubusSpace.s8),
                      KubusIcon(KubusGlyph.chevron, size: 16, color: colors.ink)
                    ]))),
            _feedIcon(KubusGlyph.refresh, l.commonRefresh, refresh)
          ]),
    ]);
  }

  Widget _composer(ThemeProvider theme) {
    final l = AppLocalizations.of(context)!;
    final profile = context.watch<ProfileProvider>();
    final user = profile.isSignedIn ? profile.currentUser : null;
    return Column(
        key: const Key('desktop-feed-composer'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CommunityFeedComposerEntry(
              desktop: true,
              composerLabel: _isComposerExpanded
                  ? l.desktopCommunityCreatePostTitle
                  : l.communityFeedComposerEntry,
              composerAvatar: user == null
                  ? null
                  : KubusIdentityAvatar(
                      avatarUrl: user.avatar,
                      wallet: user.walletAddress,
                      displayName: user.displayName,
                      isArtist: user.isArtist,
                      isInstitution: user.isInstitution,
                      radius: 17,
                      cornerRadiusFactor: 0,
                      showStatusIndicator: false),
              onComposer: _toggleComposerExpansion),
          if (_isComposerExpanded)
            _buildExpandedComposer(
                theme, user, context.read<CommunityHubProvider>()),
        ]);
  }

  Widget _railHeading(String text, Widget action) {
    final type = KubusFamilyType.of(context);
    return LayoutBuilder(
        builder: (context, box) => Row(children: [
              Expanded(child: Text(text, style: type.subheading)),
              const SizedBox(width: KubusSpace.s8),
              ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.42),
                  child: action)
            ]));
  }

  Widget _railEntry(String title, String detail, VoidCallback? onTap,
      {Widget? leading, bool unread = false}) {
    final type = KubusFamilyType.of(context);
    final body = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(children: [
          if (leading != null) ...[
            leading,
            const SizedBox(width: KubusSpace.s13)
          ],
          Expanded(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title, style: type.rowTitle),
                if (detail.isNotEmpty)
                  Text(detail,
                      style: type.small,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis)
              ])),
          if (unread)
            SizedBox.square(
                dimension: KubusSpace.s13,
                child: ColoredBox(color: KubusFamilyColors.of(context).active))
        ]));
    return onTap == null ? body : KubusFlatTap(onTap: onTap, child: body);
  }

  Future<void> _toggleEvent(String id, String title) async {
    final l = AppLocalizations.of(context)!;
    final fence = CommunitySessionFence(context.read<CommunityHubProvider>());
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l.commonSave.toLowerCase(),
      returnRoute: '/community',
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.event,
      targetId: id,
      targetLabel: title,
      sourceScreen: 'desktop_community_feed',
    );
    if (!authenticated || !mounted || !fence.isCurrent) return;
    try {
      await context.read<SavedItemsProvider>().toggleEventSaved(id);
    } catch (_) {
      if (!mounted || !fence.isCurrent) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l.commonSomethingWentWrong)));
    }
  }

  Widget _eventSave(String id, String title) =>
      Selector<SavedItemsProvider, bool>(
        selector: (_, items) => items.isEventSaved(id),
        builder: (context, saved, _) {
          final l = AppLocalizations.of(context)!;
          final colors = KubusFamilyColors.of(context);
          return Semantics(
            toggled: saved,
            child: IconButton(
              tooltip: saved ? l.commonRemove : l.commonSave,
              style: IconButton.styleFrom(
                  shape: const RoundedRectangleBorder(),
                  minimumSize: const Size.square(48)),
              onPressed: () => _toggleEvent(id, title),
              icon: KubusIcon(KubusGlyph.save,
                  color: saved ? colors.active : colors.ink),
            ),
          );
        },
      );

  Widget _rail(ThemeProvider theme) {
    final l = AppLocalizations.of(context)!;
    final hub = context.watch<CommunityHubProvider>();
    final chat = context.watch<ChatProvider?>();
    final signedIn = context.watch<ProfileProvider>().isSignedIn;
    final type = KubusFamilyType.of(context);
    final tab = _tabs[_tabController.index];
    final matches =
        _groupSearchController.text.trim() == hub.requestedGroupSearchQuery &&
            hub.requestedGroupSearchQuery == hub.currentGroupSearchQuery;
    final groups = matches ? hub.groups : const <CommunityGroupSummary>[];
    final joined = groups.where((g) => g.isMember);
    final active = groups.where((g) => !g.isMember);
    const groupIcon = Center(child: KubusIcon(KubusGlyph.community, size: 24));
    Widget group(CommunityGroupSummary g) => _railEntry(
        g.name,
        l.desktopCommunityGroupMembersLabel(g.memberCount),
        () => _openDirectoryGroup(g),
        leading: SizedBox.square(
            dimension: 48,
            child: switch (MediaUrlResolver.resolveDisplayUrl(g.coverImage)) {
              final String url => Image.network(url,
                  fit: BoxFit.cover, errorBuilder: (_, __, ___) => groupIcon),
              null => groupIcon
            }));
    final events = {
      for (final post
          in (tab == 'following' ? _followingPosts : _discoverPosts))
        for (final ref in post.subjects)
          if (ref.normalizedType == 'event' &&
              ref.startsAt != null &&
              (ref.title ?? '').trim().isNotEmpty &&
              !DateUtils.dateOnly(ref.startsAt!)
                  .isBefore(DateUtils.dateOnly(DateTime.now())))
            ref.key: ref
    }.values.toList()
      ..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
    Widget section(List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    return Column(
        key: const Key('desktop-feed-rail'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: KubusSpace.s34,
        children: [
          if (signedIn && chat != null && chat.conversations.isNotEmpty)
            section([
              _railHeading(
                  l.messagesTitle,
                  _feedLink(
                      l.commonViewAll, () => _handleSidebarTabChange(true))),
              for (final item in chat.conversations.take(3))
                Padding(
                    padding: const EdgeInsets.only(top: KubusSpace.s13),
                    child: _railEntry(
                        item.title ?? l.messagesFallbackConversationTitle,
                        item.lastMessage ?? '',
                        () => _openConversation(item),
                        unread: (chat.unreadCounts[item.id] ?? 0) > 0,
                        leading: KubusIdentityAvatar(
                            wallet: _resolveConversationOtherWallet(item),
                            avatarUrl: item.displayAvatar,
                            displayName: item.title,
                            radius: 24,
                            cornerRadiusFactor: 0,
                            showStatusIndicator: false,
                            enableProfileNavigation: false,
                            fetchMissingAvatar: false))),
            ]),
          if (signedIn && joined.isNotEmpty)
            section([
              _railHeading(
                  l.desktopCommunityYourGroups,
                  _feedLink(l.desktopCommunityNewGroup,
                      () => _requestCreateGroup(theme))),
              for (final g in joined.take(3))
                Padding(
                    padding: const EdgeInsets.only(top: KubusSpace.s13),
                    child: group(g)),
            ]),
          if (events.isNotEmpty)
            section([
              Text(l.desktopCommunityComingUp, style: type.subheading),
              for (final ref in events.take(2))
                Padding(
                    padding: const EdgeInsets.only(top: KubusSpace.s13),
                    child: Row(children: [
                      Expanded(
                          child: _railEntry(
                              ref.title!,
                              [
                                if (ref.startsAtHasTime)
                                  DateFormat.Hm().format(ref.startsAt!),
                                if (ref.venue != null) ref.venue!
                              ].join(' · '),
                              () => CommunitySubjectNavigation.open(context,
                                  subject: ref, titleOverride: ref.title!),
                              leading: SizedBox(
                                  width: 48,
                                  child: Column(children: [
                                    Text(
                                        DateFormat.E(
                                                Localizations.localeOf(context)
                                                    .languageCode)
                                            .format(ref.startsAt!),
                                        style: type.small),
                                    Text('${ref.startsAt!.day}',
                                        style: type.numeral),
                                  ])))),
                      _eventSave(ref.id, ref.title!),
                    ])),
            ]),
          if (tab == 'discover' || tab == 'art')
            section([
              _railHeading(
                  l.desktopCommunityTrendingTitle,
                  _feedIcon(KubusGlyph.refresh, l.commonRefresh,
                      _loadTrendingTopics)),
              if (_isLoadingTrending)
                _feedLoading(l.commonLoading)
              else if (_trendingError != null)
                _feedNotice(l.commonFailedToLoadLabel, l.commonRetry,
                    _loadTrendingTopics)
              else if (_trendingTopics.isEmpty)
                _feedNotice(l.desktopCommunityNoTags)
              else ...[
                if (_trendingFromFeed)
                  Text(l.desktopCommunityTrendingBasedOnRecentPostsLabel,
                      style: type.small),
                for (final topic in _trendingTopics.take(5))
                  _tagRow(topic, hub, l)
              ]
            ]),
          if (tab == 'discover' || tab == 'following')
            section([
              _railHeading(
                  l.desktopCommunityWhoToFollowTitle,
                  _feedIcon(
                      KubusGlyph.refresh, l.commonRefresh, _loadSuggestions)),
              if (_isLoadingSuggestions && _suggestedArtists.isEmpty)
                _feedLoading(l.commonLoading)
              else if (_suggestionsError != null)
                _feedNotice(
                    l.commonFailedToLoadLabel, l.commonRetry, _loadSuggestions)
              else if (_suggestedArtists.isEmpty)
                _feedNotice(l.desktopCommunityNoSuggestions)
              else
                for (final artist in _suggestedArtists.take(4))
                  _suggestion(artist),
            ]),
          if (tab != 'groups' &&
              (!signedIn ||
                  active.isNotEmpty ||
                  groups.isEmpty ||
                  hub.groupsError != null))
            section([
              _railHeading(l.desktopCommunityActiveCommunitiesTitle,
                  _feedLink(l.commonViewAll, () => _selectSection(2))),
              if (hub.groupsLoading)
                _feedLoading(l.desktopCommunityLoadingGroupsLabel)
              else if (hub.groupsError != null)
                _feedNotice(
                    l.communityGroupsLoadFailed, l.commonRetry, hub.retryGroups)
              else if (groups.isEmpty)
                _feedNotice(l.desktopCommunityNoCommunitiesFoundLabel),
              for (final g in (signedIn ? active : groups).take(3)) group(g)
            ])
        ]);
  }

  Widget _tagRow(Map<String, dynamic> topic, CommunityHubProvider hub,
      AppLocalizations l) {
    final tag = _sanitizeTagValue(topic['tag']?.toString());
    if (tag == null) return const SizedBox.shrink();
    final count = topic['count'];
    return Row(children: [
      Expanded(
          child: _railEntry(
              '#$tag',
              count is num && count > 0
                  ? l.desktopCommunityTagCount(count.toInt())
                  : '',
              () => _openTagFeed(tag))),
      _feedIcon(KubusGlyph.add, l.desktopCommunityAddToPostTooltip, () {
        unawaited(_requestComposerExpansion(beforeOpen: () {
          hub.addTag(tag);
          _appendComposerToken('#$tag');
        }));
      })
    ]);
  }
}
