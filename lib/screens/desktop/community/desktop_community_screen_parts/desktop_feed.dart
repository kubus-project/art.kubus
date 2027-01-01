part of '../desktop_community_screen.dart';

/// The strip between a column and its gap where the column's scroll bar
/// stands, so that it never covers what the column shows.
const double _scrollStrip = KubusSpace.s13;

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
        final panel = _paneStack.isNotEmpty && tag == null;
        final top = MediaQuery.paddingOf(context).top + board.gutter;
        final controls = _controls(theme);
        // What scrolls away goes under the writing field's own edge (N215).
        // An open draft and the narrow column end in words: they keep the gap.
        final lead = narrow || _isComposerExpanded ? 0.0 : KubusSpace.s34;
        Widget scroll(Widget child) => SingleChildScrollView(
            primary: false,
            padding: EdgeInsets.only(
                top: top, right: _scrollStrip, bottom: KubusSpace.s55),
            child: child);
        // Keep the draft in its own scroll view. A changing media tray must
        // never scroll the reorder controls off the top of a nested header.
        final feed =
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ConstrainedBox(
              constraints: BoxConstraints(
                  // Someone writing gets the page; the feed waits below.
                  maxHeight: _isComposerExpanded
                      ? box.maxHeight
                      : box.maxHeight * (narrow ? .8 : .5)),
              child: SingleChildScrollView(
                  controller: _feedScroll,
                  child: Padding(
                      padding: EdgeInsets.only(
                          top: top,
                          left: CommunityPostCard.flatActionReach,
                          right: _scrollStrip,
                          bottom: KubusSpace.s34 - lead),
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
                  for (final tab in _tabs) _buildFeedList(tab, theme, lead)
                ])),
            if (tag != null) _buildPaneView(_paneStack.last, theme, lead),
          ]))
        ]);
        return KubusStatusGround(
            child: Stack(fit: StackFit.expand, children: [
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
                              // The feed's touch reach begins in the gap:
                              // there is no strip for a bar here.
                              child: ScrollConfiguration(
                                  behavior: ScrollConfiguration.of(context)
                                      .copyWith(scrollbars: false),
                                  child: SingleChildScrollView(
                                      primary: false,
                                      padding: EdgeInsets.only(
                                          top: top, bottom: KubusSpace.s55),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            controls,
                                            if (!railBeside) ...[
                                              const SizedBox(
                                                  height: KubusSpace.s34),
                                              rail
                                            ],
                                          ])))),
                          SizedBox(
                              width: gap - CommunityPostCard.flatActionReach)
                        ],
                        SizedBox(
                            width: _scrollStrip +
                                (narrow
                                    ? width
                                    : width +
                                        CommunityPostCard.flatActionReach),
                            child: feed),
                        if (railBeside) ...[
                          SizedBox(width: gap - _scrollStrip),
                          SizedBox(
                              width: _scrollStrip +
                                  math.min(board.span(3), grid.span(3)),
                              child: scroll(rail)),
                        ]
                      ]))),
          if (panel)
            Padding(
                padding: EdgeInsets.only(left: narrow ? 0 : inset),
                child: _buildPaneView(_paneStack.last, theme)),
        ]));
      });

  Widget _feedIcon(KubusGlyph glyph, String label, VoidCallback onTap,
      {bool unread = false, String? semanticLabel}) {
    final button = IconButton(
        onPressed: onTap,
        tooltip: semanticLabel == null ? label : null,
        style: IconButton.styleFrom(
            shape: const RoundedRectangleBorder(),
            minimumSize: const Size.square(48)),
        icon: Stack(clipBehavior: Clip.none, children: [
          KubusIcon(glyph, size: 24, color: KubusFamilyColors.of(context).ink),
          if (unread)
            Positioned(
                right: 0,
                top: 0,
                child: SizedBox.square(
                    dimension: KubusSpace.s8,
                    child: ColoredBox(
                        color: KubusFamilyColors.of(context).active))),
        ]));
    if (semanticLabel == null) return button;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: MergeSemantics(
        child: Semantics(label: semanticLabel, child: button),
      ),
    );
  }

  Widget _feedLink(
    String label,
    VoidCallback tap, {
    EdgeInsets inset = EdgeInsets.zero,
    String? semanticLabel,
  }) =>
      KubusFlatTap(
        onTap: tap,
        semanticLabel: semanticLabel ?? label,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: inset,
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: KubusFamilyType.of(context).link.copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: KubusFamilyColors.of(context).active,
                  ),
            ),
          ),
        ),
      );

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
    final unreadCount = profile.isSignedIn
        ? chat?.unreadCounts.values
                .fold<int>(0, (total, count) => total + count) ??
            0
        : 0;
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
      _feedIcon(KubusGlyph.mail, l.messagesTitle, _openMessages,
          unread: unreadCount > 0,
          semanticLabel: unreadCount > 0
              ? '${l.messagesTitle}, ${l.messagesUnreadCount(unreadCount)}'
              : null),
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
        final content = compact
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                KubusReadingOrderPart(order: 0, child: actions),
                KubusReadingOrderPart(order: 1, child: title),
                const SizedBox(height: KubusSpace.s13),
                KubusReadingOrderPart(order: 2, child: sections),
              ])
            : Stack(alignment: Alignment.topRight, children: [
                KubusReadingOrderPart(order: 0, child: actions),
                KubusReadingOrderPart(order: 1, child: title),
              ]);
        return KubusReadingOrder(child: content);
      }),
      if (_createOpen) ...[
        if (tab == 'groups') ...[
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
    const choiceWidth = 112.0;
    const paintedHeight = 44.0;
    const reach = (kMinInteractiveDimension - paintedHeight) / 2;
    final hasFollowing = tag != null && tagged != null;
    Widget filter(String label, bool value,
        {required bool stacked, bool following = false}) {
      final selected =
          tagged == null || value ? ar == value : tagged.following == following;
      return SizedBox(
          width: stacked ? double.infinity : choiceWidth,
          child: Material(
              type: MaterialType.transparency,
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
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: reach),
                      child: Ink(
                          color: selected ? colors.ink : Colors.transparent,
                          child: Container(
                              alignment: stacked
                                  ? Alignment.centerLeft
                                  : Alignment.center,
                              constraints: const BoxConstraints(
                                  minHeight: paintedHeight),
                              padding: EdgeInsets.symmetric(
                                  horizontal:
                                      stacked ? KubusSpace.s13 : KubusSpace.s8),
                              child: Text(label,
                                  textAlign: stacked
                                      ? TextAlign.left
                                      : TextAlign.center,
                                  style: type.smallStrong.copyWith(
                                      color: selected
                                          ? colors.ground
                                          : colors.ink))))))));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l.desktopCommunityShow, style: type.smallStrong),
      // Spend the extra hit area inside the gaps around the painted choices.
      const SizedBox(height: KubusSpace.s8 - reach),
      LayoutBuilder(builder: (_, box) {
        final count = hasFollowing ? 3 : 2;
        final stacked =
            box.maxWidth < count * choiceWidth + (count - 1) * KubusSpace.s13;
        return Wrap(
            spacing: KubusSpace.s13,
            runSpacing: KubusSpace.s8 - 2 * reach,
            children: [
              filter(l.desktopCommunityFilterAllPosts, false, stacked: stacked),
              if (hasFollowing)
                filter(l.communityFollowingTab, false,
                    following: true, stacked: stacked),
              filter(l.desktopCommunityFilterArOnly, true, stacked: stacked)
            ]);
      }),
      const SizedBox(height: KubusSpace.s21 - reach),
      Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: KubusSpace.s21,
          children: [
            PopupMenuButton<String>(
                tooltip: l.desktopCommunitySortTitle,
                initialValue: sort,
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
                    constraints:
                        const BoxConstraints(minHeight: 48, minWidth: 48),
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
                      enableProfileNavigation: false,
                      showStatusIndicator: false),
              onComposer: _toggleComposerExpansion),
          if (_isComposerExpanded)
            _buildExpandedComposer(context.read<CommunityHubProvider>()),
        ]);
  }

  /// N204: the first heading of the right column stands on the line of the
  /// writing field beside it.
  Widget _onFieldLine(Widget heading) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Align(
          alignment: AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: heading));

  Widget _railHeading(String text, String label, VoidCallback onTap,
      {bool refresh = false, bool gapAbove = false, bool first = false}) {
    final type = KubusFamilyType.of(context);
    return LayoutBuilder(builder: (context, box) {
      // R75.2: the action stands at the end of the heading's own line, and
      // goes under the words only when both do not fit.
      double widthOf(String words, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(
              text: words,
              style: DefaultTextStyle.of(context).style.merge(style)),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      final actionWidth = refresh
          ? kMinInteractiveDimension
          : math.max(kMinInteractiveDimension,
              widthOf(label, KubusFamilyType.of(context).link));
      final stacked =
          widthOf(text, type.subheading) + KubusSpace.s8 + actionWidth >
              box.maxWidth;
      // A wide link uses 4 px of the existing gap on its free side. Keep
      // both labels centred on the original 44 px line and the rows in place.
      final reach = refresh || stacked ? 0.0 : kMinInteractiveDimension - 44;
      final inset = first
          ? EdgeInsets.zero
          : gapAbove
              ? EdgeInsets.only(top: reach)
              : EdgeInsets.only(bottom: reach);
      final l = AppLocalizations.of(context)!;
      final words = Semantics(
        header: true,
        headingLevel: 2,
        child: Text(text, style: type.subheading),
      );
      final heading =
          first ? _onFieldLine(words) : Padding(padding: inset, child: words);
      final action = refresh
          ? _feedIcon(
              KubusGlyph.refresh,
              label,
              onTap,
              semanticLabel: l.desktopCommunityRefreshSection(text),
            )
          : _feedLink(
              label,
              onTap,
              inset: inset,
              semanticLabel: label == l.commonViewAll
                  ? l.desktopCommunityViewAllSection(text)
                  : null,
            );
      return Padding(
          padding: refresh
              ? EdgeInsets.zero
              : gapAbove
                  ? EdgeInsets.only(top: KubusSpace.s34 - reach)
                  : EdgeInsets.only(bottom: KubusSpace.s13 - reach),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [heading, action])
              : Row(children: [
                  Expanded(child: heading),
                  const SizedBox(width: KubusSpace.s8),
                  action
                ]));
    });
  }

  Widget _railEntry(String title, String detail, VoidCallback? onTap,
      {Widget? leading, int unreadCount = 0}) {
    final l = AppLocalizations.of(context)!;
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
                KubusFamilyBrandText(title, style: type.rowTitle),
                if (detail.isNotEmpty)
                  KubusFamilyBrandText(detail,
                      style: type.small,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis)
              ])),
          if (unreadCount > 0)
            SizedBox.square(
                dimension: KubusSpace.s13,
                child: ColoredBox(color: KubusFamilyColors.of(context).active))
        ]));
    final semanticLabel = unreadCount > 0
        ? <String>[
            title,
            if (detail.isNotEmpty) detail,
            l.messagesUnreadCount(unreadCount),
          ].join(', ')
        : null;
    return onTap == null
        ? body
        : KubusFlatTap(
            onTap: onTap,
            semanticLabel: semanticLabel,
            child: body,
          );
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
              tooltip: saved ? l.commonSavedToast : l.commonSave,
              style: IconButton.styleFrom(
                  shape: const RoundedRectangleBorder(),
                  minimumSize: const Size.square(48)),
              onPressed: () => _toggleEvent(id, title),
              icon: KubusIcon(KubusGlyph.bookmark(saved),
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
    final now = widget.now().toLocal();
    final today = DateUtils.dateOnly(now);
    // EventScheduleTime stores floating civil fields in UTC. Instants have
    // already been converted to local time by CommunitySubjectRef.
    DateTime localStart(DateTime start) =>
        start.isUtc ? start.copyWith(isUtc: false) : start;
    final events = {
      for (final post
          in (tab == 'following' ? _followingPosts : _discoverPosts))
        for (final ref in post.subjects)
          if (ref.normalizedType == 'event' &&
              ref.startsAt != null &&
              (ref.title ?? '').trim().isNotEmpty &&
              (ref.startsAtHasTime
                  ? localStart(ref.startsAt!).isAfter(now)
                  : !DateUtils.dateOnly(ref.startsAt!).isBefore(today)))
            ref.key: ref
    }.values.toList()
      ..sort(
          (a, b) => localStart(a.startsAt!).compareTo(localStart(b.startsAt!)));
    Widget section(List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    final messages = signedIn && chat != null && chat.conversations.isNotEmpty;
    // The Groups tab lists these itself, with its own way to start one.
    final yours = tab != 'groups' && signedIn && joined.isNotEmpty;
    final comingFirst = !messages && !yours;
    final sections = <Widget>[
      if (messages)
        section([
          _railHeading(l.messagesTitle, l.commonViewAll, _openMessages,
              first: true),
          for (final (index, item) in chat.conversations.take(3).indexed)
            Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : KubusSpace.s13),
                child: _railEntry(_conversationName(item, l),
                    item.lastMessage ?? '', () => _openMessages(item.id),
                    unreadCount: chat.unreadCounts[item.id] ?? 0,
                    leading: KubusIdentityAvatar(
                        wallet: _resolveConversationOtherWallet(item),
                        subjectId: item.isGroup
                            ? item.id
                            : item.counterpartProfile?.userId,
                        avatarUrl: item.displayAvatar,
                        displayName: _conversationName(item, l),
                        radius: 24,
                        cornerRadiusFactor: 0,
                        showStatusIndicator: false,
                        enableProfileNavigation: false,
                        fetchMissingAvatar: false))),
        ]),
      if (yours)
        section([
          _railHeading(l.desktopCommunityYourGroups, l.desktopCommunityNewGroup,
              () => _requestCreateGroup(),
              first: !messages),
          for (final (index, g) in joined.take(3).indexed)
            Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : KubusSpace.s13),
                child: group(g)),
        ]),
      if (events.isNotEmpty)
        section([
          if (comingFirst)
            _onFieldLine(Semantics(
              header: true,
              headingLevel: 2,
              child: Text(l.desktopCommunityComingUp, style: type.subheading),
            ))
          else
            Semantics(
              header: true,
              headingLevel: 2,
              child: Text(l.desktopCommunityComingUp, style: type.subheading),
            ),
          for (final (index, ref) in events.take(2).indexed)
            Padding(
                padding: EdgeInsets.only(
                    top: comingFirst && index == 0
                        ? KubusSpace.s13 - (kMinInteractiveDimension - 44)
                        : KubusSpace.s13),
                child: Row(children: [
                  Expanded(
                      child: _railEntry(
                          ref.title!,
                          [
                            if (ref.startsAtHasTime)
                              KubusDateFormat.wallClock(context, ref.startsAt!),
                            if (ref.venue != null) ref.venue!
                          ].join(' · '),
                          () => CommunitySubjectNavigation.open(context,
                              subject: ref, titleOverride: ref.title!),
                          leading: SizedBox(
                              width: MediaQuery.textScalerOf(context)
                                  .scale(KubusSpace.s55),
                              child: Column(children: [
                                Text(
                                    DateFormat.E(Localizations.localeOf(context)
                                            .languageCode)
                                        .format(ref.startsAt!),
                                    style: type.small),
                                Text(
                                    KubusDateFormat.dayNumber(
                                        ref.startsAt!,
                                        Localizations.localeOf(context)
                                            .languageCode),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.visible,
                                    style: type.numeral),
                              ])))),
                  _eventSave(ref.id, ref.title!),
                ])),
        ]),
      if ((tab == 'discover' || tab == 'art') &&
          (_isLoadingTrending ||
              _trendingError != null ||
              _trendingTopics.isNotEmpty))
        section([
          _railHeading(l.desktopCommunityTrendingTitle, l.commonRefresh,
              _loadTrendingTopics,
              refresh: true),
          if (_isLoadingTrending)
            _feedLoading(l.commonLoading)
          else if (_trendingError != null)
            _feedNotice(
                l.commonFailedToLoadLabel, l.commonRetry, _loadTrendingTopics)
          else ...[
            if (_trendingFromFeed)
              Text(l.desktopCommunityTrendingBasedOnRecentPostsLabel,
                  style: type.small),
            for (final topic in _trendingTopics.take(5)) _tagRow(topic, hub, l)
          ]
        ]),
      if ((tab == 'discover' || tab == 'following') &&
          (_isLoadingSuggestions ||
              _suggestionsError != null ||
              _suggestedArtists.isNotEmpty))
        section([
          _railHeading(l.desktopCommunityWhoToFollowTitle, l.commonRefresh,
              _loadSuggestions,
              refresh: true),
          if (_isLoadingSuggestions && _suggestedArtists.isEmpty)
            _feedLoading(l.commonLoading)
          else if (_suggestionsError != null)
            _feedNotice(
                l.commonFailedToLoadLabel, l.commonRetry, _loadSuggestions)
          else
            for (final artist in _suggestedArtists.take(4)) _suggestion(artist),
        ]),
    ];
    return Column(
        key: const Key('desktop-feed-rail'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sections.isNotEmpty)
            Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: KubusSpace.s34,
                children: sections),
          if (tab != 'groups' &&
              (active.isNotEmpty ||
                  hub.groupsLoading ||
                  hub.groupsError != null ||
                  (!signedIn && groups.isNotEmpty)))
            section([
              _railHeading(l.desktopCommunityActiveCommunitiesTitle,
                  l.commonViewAll, () => _selectSection(2),
                  gapAbove: sections.isNotEmpty, first: sections.isEmpty),
              if (hub.groupsLoading)
                _feedLoading(l.desktopCommunityLoadingGroupsLabel)
              else if (hub.groupsError != null)
                _feedNotice(
                    l.communityGroupsLoadFailed, l.commonRetry, hub.retryGroups)
              else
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
      }, semanticLabel: l.desktopCommunityAddTagToPost('#$tag'))
    ]);
  }
}
