part of 'artwork_detail_page.dart';

Widget _stack(List<Widget> children, {Key? key}) => Column(
    key: key,
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: children);

Widget _action(BuildContext context, String id, KubusGlyph glyph, String label,
    VoidCallback? press,
    {String? text,
    bool solid = false,
    bool outline = false,
    bool? active,
    bool? selected,
    double? width,
    double height = 48,
    int turns = 0,
    bool compose = false}) {
  final colors = KubusFamilyColors.of(context);
  final type = KubusFamilyType.of(context);
  final ink = solid ? colors.ground : colors.ink;
  return KubusPressable(
      key: ValueKey('work-$id'),
      label: label,
      tooltip: text == null || width != null ? label : null,
      onPressed: press,
      selected: selected ?? active,
      child: Container(
          width: width,
          constraints: BoxConstraints(minHeight: height, minWidth: 48),
          decoration: BoxDecoration(
              color: solid ? colors.ink : null,
              border: outline
                  ? Border.fromBorderSide(
                      KubusBorders.activeSide(context, accent: ink)
                          .copyWith(color: ink, width: 2))
                  : null),
          padding: EdgeInsets.symmetric(
              horizontal: compose || outline
                  ? 13
                  : solid
                      ? 8
                      : 0),
          child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment:
                  compose ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                KubusIcon(glyph,
                    size:
                        id == 'scan' || text == null || width != null || outline
                            ? 24
                            : 20,
                    color: active == true ? colors.active : ink,
                    quarterTurns: turns),
                if (text != null) ...[
                  SizedBox(width: compose ? 13 : 8),
                  Flexible(
                      child: Text(text,
                          style: compose
                              ? type.body.copyWith(color: colors.secondary)
                              : (['directions', 'map', 'visit'].contains(id) ||
                                          id.startsWith('reply-')
                                      ? type.smallStrong
                                      : type.control)
                                  .copyWith(color: ink)))
                ],
              ])));
}

class ArtworkName extends StatelessWidget {
  const ArtworkName(this.name, {required this.desktop, super.key});
  final String name;
  final bool desktop;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: ProgrammeRecordName(
          name,
          desktop: desktop,
          textKey: const Key('work-name'),
        ),
      );
}

extension _Composition on _ArtworkDetailState {
  /// [outer] is the ground on each side of the centred page.
  Widget _composition(
      Artwork a,
      KubusGrid grid,
      double outer,
      List<PublicLinkSection> links,
      bool owner,
      bool signed,
      ArtworkProvider provider,
      bool saved) {
    final desktop = grid.isDesktop;
    final type = KubusFamilyType.of(context);
    final words = AppLocalizations.of(context)!;
    final category = resolveWorkCategory(l10n: words, artwork: a);
    final kind = category.label;
    final tags = artworkDetailTags(a.tags, category);
    final position = ArtworkLocationActions.hasValidLocation(a);
    final address = (_publicEntryPlaceLabel() ??
            a.metadata?['locationName']?.toString() ??
            '')
        .trim();
    final hasPlace = address.isNotEmpty || position;
    final photos = _Photos(a, onRouteOpened: _ownedSurfaces.trackRoute);
    final margin = grid.gutter;
    final tablet = !grid.isPhone && !desktop;
    // Without a photograph the drawing stands beside the head.
    final beside = desktop ||
        photos.count == 0 && ProgrammeCoverGeometry.drawingStandsBeside(grid);
    final reading = desktop ? grid.span(5) : double.infinity;
    final section = desktop ? KubusSpace.s89 : KubusSpace.s55;
    final large = MediaQuery.textScalerOf(context).scale(17) > 22;
    final hasStory =
        a.description.trim().isNotEmpty || hasPlace || photos.count > 1;
    // At two desktop columns the reading width is 171.8, enough for the drawn
    // facts column too.
    final parallel = desktop && hasStory && grid.span(2) >= 171 && !large;
    final sparse = a.hasCreatedAt &&
        a.reportedViewsCount != null &&
        a.reportedDiscoveryCount != null &&
        !hasStory &&
        a.averageRating == null &&
        tags.isEmpty &&
        !a.arEnabled;
    final storyWidth = parallel ? grid.span(6) : reading;
    final routeWidth = parallel
        ? grid.span(2)
        : large
            ? double.infinity
            : desktop
                ? (grid.span(5) - 13) / 2
                : ((tablet ? grid.span(4) : grid.width - 2 * margin) - 13) / 2;
    final header = _stack([
      if (kind != null && kind.isNotEmpty && kind != 'General') ...[
        // Beside a drawing the options stand level with the kind.
        if (tablet && beside) const SizedBox(height: 14),
        Row(
            key: const Key('work-kind'),
            mainAxisSize: MainAxisSize.min,
            children: [
              const KubusKindSquare(
                  key: Key('work-square'), kind: KubusEntityKind.artwork),
              const SizedBox(width: 8),
              Flexible(child: Text(kind, style: type.smallStrong))
            ]),
        SizedBox(height: tablet && beside ? 21 : 8)
      ] else if (tablet && beside)
        const SizedBox(height: 55),
      ArtworkName(a.title.trim().isEmpty ? words.commonUntitled : a.title,
          desktop: desktop),
      const SizedBox(height: 8),
      ConstrainedBox(
          key: const Key('work-maker'),
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: ArtworkAuthorLine(
                  artwork: a,
                  detail: true,
                  style: desktop
                      ? type.lede.copyWith(fontWeight: FontWeight.w500)
                      : type.rowTitle.copyWith(fontWeight: FontWeight.w500),
                  maxLines: null))),
      const SizedBox(height: 13),
      SizedBox(
          width: desktop
              ? grid.span(3).clamp(324.25, grid.span(7))
              : double.infinity,
          child: _responses(a, provider, saved)),
    ]);
    final story = SizedBox(
        key: const Key("work-story"),
        width: storyWidth,
        child: _stack([
          if (a.description.trim().isNotEmpty)
            SizedBox(
                key: const Key('work-description'),
                width: reading,
                child: ExpandableDetailText(
                    text: a.description.trim(),
                    fade: false,
                    style: desktop ? type.lede : type.body)),
          if (hasPlace) ...[
            if (a.description.trim().isNotEmpty)
              SizedBox(height: desktop ? 34 : 55),
            _place(a, address, position, parallel, routeWidth)
          ],
          _buildAttendanceConfirmSection(a, routeWidth),
          _buildPoapInfoCard(a),
          if (photos.count > 1) ...[
            if (hasPlace || a.description.trim().isNotEmpty)
              const SizedBox(height: 55),
            photos.gallery(context, desktop)
          ],
        ]));
    final facts = _facts(a, tags, grid, sparse, owner);
    final content = _stack([
      SizedBox(width: desktop ? grid.span(7) : double.infinity, child: header),
      SizedBox(height: desktop && a.description.trim().isNotEmpty ? 21 : 55),
      if (parallel)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          story,
          const SizedBox(width: 21),
          SizedBox(width: grid.span(2), child: facts)
        ])
      else ...[
        story,
        if (hasStory) const SizedBox(height: 55),
        SizedBox(width: reading, child: facts)
      ],
      SizedBox(
          width: reading,
          child: ArtworkSpatialArchiveSection(
              artwork: a,
              contextMarkerId: widget.attendanceMarkerId,
              topGap: section,
              onOwnedRouteOpened: _ownedSurfaces.trackRoute)),
      if (links.isNotEmpty) ...[
        SizedBox(height: section),
        PublicLinkBlocks(
            sections: links,
            onOpen: (item) => unawaited(openPublicLinkItem(context, item)))
      ],
      if (AppConfig.isFeatureEnabled('streetArtClaims') &&
          (a.arMarkerId ?? '').trim().isNotEmpty) ...[
        SizedBox(height: section),
        _action(context, 'claim', KubusGlyph.streetart, words.workClaim,
            () => _openStreetArtClaimsForMarkerId(a.arMarkerId!.trim()),
            text: words.workClaim)
      ],
      SizedBox(height: section),
      SizedBox(width: reading, child: _conversation(a, provider, signed)),
      if (signed && AppConfig.isFeatureEnabled('collabInvites')) ...[
        SizedBox(height: section),
        SizedBox(
            width: reading,
            child: KubusPressable(
                key: const Key('work-team'),
                label: words.workCollaborators,
                selected: _expandedTeam,
                onPressed: () => _update(() => _expandedTeam = !_expandedTeam),
                child: Row(children: [
                  Expanded(
                      child:
                          Text(words.workCollaborators, style: type.rowTitle)),
                  SizedBox.square(
                      dimension: 48,
                      child: Center(
                          child: KubusIcon(KubusGlyph.chevron,
                              quarterTurns: _expandedTeam ? 2 : 0)))
                ]))),
        if (_expandedTeam)
          SizedBox(
              width: reading,
              child: CollaborationPanel(
                  key: ValueKey<Object?>((widget.artworkId, _session)),
                  onOwnedRouteOpened: _ownedSurfaces.trackRoute,
                  embedded: true,
                  entityType: 'artworks',
                  entityId: a.id,
                  myRole: owner ? 'owner' : null))
      ],
    ]);
    if (!desktop && !beside) {
      return _stack([
        photos.cover(context, grid),
        const SizedBox(height: KubusSpace.s34),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          child: tablet
              ? Padding(
                  padding: EdgeInsets.only(left: grid.readingX - margin),
                  child: content,
                )
              : content,
        ),
      ]);
    }
    // A photograph fills the ground beside the page too; a drawing stands in
    // its own column.
    final drawn = photos.count == 0;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (drawn) SizedBox(width: outer),
      SizedBox(
          width: ProgrammeCoverGeometry.pictureColumnWidth(grid, drawn: drawn) +
              (drawn ? 0 : outer),
          child: photos.cover(context, grid)),
      SizedBox(width: grid.gap),
      Expanded(
          child: Padding(
              padding: EdgeInsets.only(
                  top: desktop ? margin + 13 : margin, right: outer + margin),
              child: content))
    ]);
  }

  Widget _responses(Artwork a, ArtworkProvider provider, bool saved) {
    final l = AppLocalizations.of(context)!;
    final liked = a.isLikedByCurrentUser;
    final scale = MediaQuery.textScalerOf(context).scale(17) / 17;
    double width(int n) =>
        (42 + n.toString().length * 11 * scale).clamp(77.25, 144);
    return LayoutBuilder(builder: (context, box) {
      final first = a.reportedLikesCount == null ? 48.0 : width(a.likesCount),
          second =
              a.reportedCommentsCount == null ? 48.0 : width(a.commentsCount);
      final plain = AppConfig.isFeatureEnabled('sharing') ? 104 : 48;
      final gap = box.maxWidth - first - second - plain - 8;
      return SizedBox(
          width: double.infinity,
          child: Wrap(
              key: const Key('work-responses'),
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _action(
                    context,
                    'like',
                    KubusGlyph.like,
                    a.reportedLikesCount == null
                        ? (liked ? l.workUnlike : l.artworkDetailLike)
                        : '${liked ? l.workUnlike : l.artworkDetailLike}, ${l.communityPostLikesCount(a.likesCount)}',
                    provider.isLoading('like_${a.id}') ||
                            _pendingArtworkLikeTokens.containsKey(a.id)
                        ? null
                        : () => _toggleArtworkLike(provider, a.id),
                    active: liked,
                    width: first,
                    text: a.reportedLikesCount?.toString()),
                _action(
                    context,
                    'comments',
                    KubusGlyph.comment,
                    a.reportedCommentsCount == null
                        ? (_showComments
                            ? l.artworkDetailHideComments
                            : l.commonComments)
                        : '${_showComments ? l.artworkDetailHideComments : l.commonComments}, ${l.commonCommentsCount(a.commentsCount)}',
                    () => _toggleTalk(provider, scroll: true),
                    selected: _showComments,
                    width: second,
                    text: a.reportedCommentsCount?.toString()),
                if (gap > 16) SizedBox(width: gap - 16.001),
                _action(
                    context,
                    'save',
                    KubusGlyph.save,
                    saved ? l.workUnsave : l.commonSave,
                    _pendingArtworkSaveTokens.containsKey(a.id)
                        ? null
                        : () => _toggleSaved(provider, a.id),
                    active: saved),
                if (AppConfig.isFeatureEnabled('sharing') &&
                    a.isPublic &&
                    a.isActive)
                  _action(context, 'share', KubusGlyph.share, l.commonShare,
                      () => _share(a))
              ]));
    });
  }

  Widget _place(
      Artwork a, String address, bool valid, bool parallel, double width) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final where = SizedBox(
        width: double.infinity,
        key: const Key('work-address'),
        child: _stack([
          if (address.isNotEmpty)
            Text(address, key: const Key('work-place'), style: type.rowTitle),
          if (address.isNotEmpty && valid) const SizedBox(height: 8),
          if (valid)
            Text(
                '${a.position.latitude.toStringAsFixed(4)}, ${a.position.longitude.toStringAsFixed(4)}',
                key: const Key('work-position'),
                style: type.small)
        ]));
    if (!valid) return where;
    final buttons = [
      SizedBox(
          width: width,
          child: _action(context, 'map', KubusGlyph.map, l.artDetailShowOnMap,
              () => ArtworkLocationActions.showOnMap(context, a),
              text: l.artDetailShowOnMap)),
      SizedBox(
          width: width,
          child: _action(
              context,
              'directions',
              KubusGlyph.directions,
              l.commonGetDirections,
              () => MapDestination.ofArtwork(a).showNavigationOptions(context,
                  navigationTitle: l.workDirectionsTitle(a.title)),
              text: l.commonGetDirections,
              solid: true))
    ];
    if (parallel) {
      return Row(children: [
        SizedBox(width: width, child: where),
        for (final b in buttons) ...[const SizedBox(width: 21), b]
      ]);
    }
    return _stack([
      where,
      const SizedBox(height: 13),
      Wrap(spacing: 13, runSpacing: 8, children: buttons)
    ]);
  }

  Widget _facts(
      Artwork a, List<String> tags, KubusGrid grid, bool sparse, bool owner) {
    final desktop = grid.isDesktop;
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final date =
        DateFormat(l.localeName == 'sl' ? 'd. MMM y' : 'd MMM y', l.localeName)
            .format(a.createdAt.toLocal());
    final average = a.averageRating;
    final number = type.objectTitle.copyWith(
        fontSize: desktop ? 44 : 34,
        height: desktop ? 48 / 44 : 38 / 34,
        letterSpacing: 0);
    Widget figure(String id, int value, String title) => Expanded(
        child: _stack(
            key: ValueKey('work-$id'),
            [Text('$value', style: number), Text(title, style: type.small)]));
    final numbers =
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (a.reportedViewsCount != null)
        figure('views', a.viewsCount, l.homeStatViews),
      if (a.reportedViewsCount != null && a.reportedDiscoveryCount != null)
        SizedBox(width: desktop ? 21 : 13),
      if (a.reportedDiscoveryCount != null)
        figure('discoveries', a.discoveryCount,
            l.profilePerformanceDiscoveriesTitle)
    ]);
    if (sparse &&
        MediaQuery.textScalerOf(context).scale(17) <= 17 &&
        MediaQuery.sizeOf(context).width >= 360) {
      return Row(children: [
        SizedBox(
          width: desktop ? grid.span(2) : (grid.span(4) - 13) / 2,
          child: numbers,
        ),
        if (a.hasCreatedAt) ...[
          SizedBox(width: desktop ? 21 : 13),
          Expanded(
            child: _stack(key: const Key('work-added'), [
              Text(l.workAdded, style: type.smallStrong),
              Text(date, style: type.small),
            ]),
          ),
        ],
      ]);
    }
    final ready = a.arStatus == ArtworkArStatus.ready;
    final score = average == null
        ? null
        : NumberFormat('0.0', l.localeName).format(average);
    final ratingTotal = a.reportedRatingsCount;
    return _stack([
      if (a.reportedViewsCount != null || a.reportedDiscoveryCount != null) ...[
        numbers,
        const SizedBox(height: 34)
      ],
      if (a.hasCreatedAt)
        Text(l.workAddedOn(date),
            style: type.small, key: const Key('work-date')),
      if (average != null && average.isFinite && score != null) ...[
        const SizedBox(height: 8),
        Text.rich(
            TextSpan(text: '${l.workRating} ', children: [
              TextSpan(
                  text: ratingTotal == null ? score : '$score ($ratingTotal)',
                  style: type.smallStrong)
            ]),
            key: const Key('work-rating'),
            semanticsLabel: ratingTotal == null
                ? null
                : l.workRatingSpoken(score, ratingTotal),
            style: type.small)
      ],
      if (tags.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
            key: const Key("work-tags"),
            semanticsLabel: [l.workTags, ...tags].join(', '),
            tags.map((t) => t.startsWith('#') ? t : '#$t').join('   '),
            style: type.small)
      ],
      if (a.arEnabled) ...[
        const SizedBox(height: 55),
        Text(
            switch (a.arStatus) {
              ArtworkArStatus.ready => l.workARReady,
              ArtworkArStatus.draft => l.workARDraft,
              ArtworkArStatus.error => l.workARAttention,
              ArtworkArStatus.none => l.workARNone
            },
            style: type.rowTitle,
            key: const Key('work-ar')),
        if (AppConfig.isFeatureEnabled('ar')) ...[
          if (ready) ...[
            const SizedBox(height: 8),
            Text(l.workARHint, key: const Key("work-cue"), style: type.body)
          ],
          const SizedBox(height: 13),
          _action(
              context,
              'scan',
              KubusGlyph.scan,
              ready ? l.workScan : l.workScanner,
              () => Navigator.pushNamed(context, '/ar'),
              text: ready ? l.workScan : l.workScanner),
          if (!ready && owner)
            _action(context, 'setup', KubusGlyph.qr, l.workARSetup,
                () => _openArtworkArManager(a),
                text: l.workARSetup)
        ]
      ]
    ]);
  }
}
