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
    bool compose = false,
    // The drawing stands on the line the text starts on, not in the middle
    // of its press area.
    bool flush = false}) {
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
              mainAxisAlignment: compose || flush
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                KubusIcon(glyph,
                    size: const {'like', 'comments'}.contains(id) ||
                            text == null ||
                            width != null ||
                            outline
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

/// A readable width for words under the opening.
Widget _reading(double width, Widget child) => Align(
    alignment: AlignmentDirectional.topStart,
    heightFactor: 1,
    child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: SizedBox(width: double.infinity, child: child)));

extension _Composition on _ArtworkDetailState {
  /// The island needs its places; a page shown without them has none.
  bool _hasIsland(BuildContext context) =>
      !widget.desktop &&
      DesktopPagePresentation.maybeOf(context) == null &&
      context.read<MainTabProvider?>() != null &&
      context.read<NotificationProvider?>() != null &&
      context.read<CollabProvider?>() != null;

  /// The page while its work is read: Back and the menu where the work's page
  /// has them, and the family's mark where its words will stand.
  Widget _waitingPage(BuildContext context) {
    final host = DesktopPagePresentation.maybeOf(context);
    final label = AppLocalizations.of(context)!.artDetailLoadingTitle;
    return KubusOpenedPage(
        place: KubusPlace.map,
        builder: (_) => FamilyPageMeasure(
            child: RecordColumns(
                child: KubusPage(
                    title: label,
                    showTitle: false,
                    place: KubusPlace.map,
                    embedded: host != null,
                    onBack: host?.onBack,
                    island: _hasIsland(context),
                    coverFullWidth: true,
                    coverHasPhoto: false,
                    cover: LayoutBuilder(builder: (context, box) {
                      final columns =
                          box.maxWidth >= RecordOpeningGeometry.desktopFrom;
                      final opening = columns
                          ? RecordOpeningGeometry.desktop(
                              width: box.maxWidth,
                              aspectRatio: 16 / 9,
                              artwork: true,
                            )
                          : null;
                      return Align(
                          alignment: Alignment.topLeft,
                          child: Padding(
                              padding: EdgeInsets.only(
                                  left: opening?.personLeft ?? KubusSpace.s21,
                                  top: opening != null
                                      ? 91 * opening.squareSize / 254
                                      : KubusStatusGround.clear(
                                              context, KubusSpace.s34) +
                                          48 +
                                          KubusSpace.s34),
                              child: KubusPageLoading.mark(label: label)));
                    }),
                    slivers: const []))));
  }

  Widget _recordPage(Artwork a, List<PublicLinkSection> links, bool owner,
      bool signed, ArtworkProvider provider, bool saved) {
    final host = DesktopPagePresentation.maybeOf(context);
    final island = _hasIsland(context);
    return KubusOpenedPage(
        place: KubusPlace.map,
        builder: (_) =>
            FamilyPageMeasure(child: LayoutBuilder(builder: (context, box) {
              final columns = box.maxWidth >= RecordOpeningGeometry.desktopFrom;
              final photos =
                  _Photos(a, onRouteOpened: _ownedSurfaces.trackRoute);
              final position = ArtworkLocationActions.hasValidLocation(a);
              final closeBy = position
                  ? CloseByRow(
                      key: _closeByKey,
                      artworkId: a.id,
                      place: a.position,
                      onOpenWork: (id) => unawaited(
                          openArtwork(context, id, source: 'art_detail')),
                      readNearby: ArtworkDetailPage.closeByReaderForTesting,
                      readBlockedAuthors:
                          ArtworkDetailPage.closeByBlockedForTesting,
                    )
                  : null;
              final opening = Builder(
                  builder: (context) => _opening(context, a, photos,
                      columns: columns,
                      owner: owner,
                      provider: provider,
                      saved: saved,
                      closeBy: columns ? closeBy : null));
              return RecordColumns(
                  child: KubusPage(
                      title: a.title,
                      place: KubusPlace.map,
                      embedded: host != null,
                      onBack: host?.onBack,
                      island: island,
                      controller: _scrollController,
                      coverFullWidth: true,
                      cover: opening,
                      // Back lies on the picture only where that begins at the
                      // window's edge; beside a narrower one it stands on the ground.
                      coverHasPhoto: photos.count > 0 &&
                          (!columns ||
                              RecordOpeningGeometry.desktop(
                                    width: box.maxWidth,
                                    aspectRatio: _coverRatio ?? 16 / 9,
                                    artwork: true,
                                  ).pictureLeft ==
                                  0),
                      slivers: [
                    const SliverToBoxAdapter(
                        child: SizedBox(height: KubusSpace.s21)),
                    SliverToBoxAdapter(
                        child: Builder(
                            builder: (context) => _chapters(
                                context, a, photos, links,
                                columns: columns,
                                owner: owner,
                                signed: signed,
                                provider: provider,
                                closeBy: columns ? null : closeBy))),
                  ]));
            })));
  }

  /// The one marker the record's place square and its drawing are made from.
  ArtMarker _workMarker(Artwork a) {
    final id = (a.arMarkerId ?? '').trim();
    return ArtMarker(
        id: id.isEmpty ? a.id : id,
        name: a.title,
        description: '',
        position: a.position,
        type: ArtMarkerType.artwork,
        artworkId: a.id,
        category: a.category,
        tags: a.tags,
        metadata: a.metadata,
        createdAt: a.createdAt,
        createdBy: '');
  }

  String _placeLabel(Artwork a) => (_publicEntryPlaceLabel() ??
          a.metadata?['locationName']?.toString() ??
          '')
      .trim();

  Widget _opening(BuildContext context, Artwork a, _Photos photos,
      {required bool columns,
      required bool owner,
      required ArtworkProvider provider,
      required bool saved,
      required Widget? closeBy}) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final category = resolveWorkCategory(l10n: l, artwork: a);
    final kind = category.label;
    final position = ArtworkLocationActions.hasValidLocation(a);
    final address = _placeLabel(a);
    final marker = _workMarker(a);
    final title = a.title.trim().isEmpty ? l.commonUntitled : a.title;
    final description = a.description.trim();
    final rail = columns ? ProgrammeCoverGeometry.railInsetOf(context) : 0.0;
    final credit = photos.openingCredit(l);
    final ofOwner = owner || a.viewerIsOwner == true;
    final scan = ofOwner
        ? PreparedScanLine(
            artworkId: a.id,
            ownerWallet: a.walletAddress,
            viewerIsOwner: a.viewerIsOwner)
        : null;

    // The photograph's credit goes with the photograph.
    Widget facts({required bool where}) => Builder(
        builder: (context) => ValueListenableBuilder<bool>(
            valueListenable: RecordColumns.pictureFailedOf(context) ??
                const AlwaysStoppedAnimation<bool>(false),
            builder: (context, failed, _) =>
                RecordFactTable(key: const Key('work-facts'), facts: [
                  if (where && address.isNotEmpty)
                    RecordFact(
                        label: l.recordFactWhere,
                        value: Text(address, key: const Key('work-place'))),
                  if (credit != null && !failed)
                    RecordFact(label: l.workPhoto, value: credit),
                ])));
    List<Widget> factList({required bool where}) => [
          if (where && address.isNotEmpty || credit != null)
            facts(where: where),
          if (scan != null) scan,
        ];

    final more = owner
        ? _action(context, 'more', KubusGlyph.more, l.commonActions,
            () => _showArtworkOptions(a))
        : ofOwner
            ? null
            : _action(context, 'more', KubusGlyph.more, l.commonMore,
                () => _showVisitorOptions(a, title));

    return RecordOpening(
      artwork: true,
      picture: photos.count == 0
          ? null
          : RecordOpeningPicture(
              url: photos.private
                  ? 'private:${a.id}:${photos.items.first}'
                  : photos.items.first,
              semanticLabel:
                  a.title.trim().isEmpty ? l.workPhoto : l.workPhotoOf(a.title),
              builder: (context, onSize, onFailed) =>
                  photos.openingPicture(context, (size) {
                _noteCoverShape(size);
                onSize(size);
              }, onFailed),
            ),
      artworkFallback: KeyedSubtree(
          key: const Key('work-picture'),
          // No caption is drawn (artwork-bare); it is still said.
          child: Builder(
              builder: (context) => ValueListenableBuilder<bool>(
                    valueListenable: RecordColumns.pictureFailedOf(context) ??
                        const AlwaysStoppedAnimation<bool>(false),
                    builder: (context, failed, _) => Semantics(
                      image: true,
                      label: failed ? l.commonDidNotLoad : l.workNoPhoto,
                      child: _WorkDrawing(marker: marker),
                    ),
                  ))),
      pictureFrame: (picture) => WalkAroundHost(
          artwork: a,
          words: const EdgeInsets.symmetric(horizontal: 21),
          rail: rail,
          child: ArrivalTarget(child: picture)),
      squarePosition: RecordSquarePosition.hangingUnderPicture,
      squareCaption: true,
      square: !position
          ? null
          : LayoutBuilder(
              // On the phone the written link beside the square is the one
              // control a screen reader meets.
              builder: (context, box) => ExcludeSemantics(
                  excluding: !columns,
                  child: PlaceSquare(
                      key: const Key('work-map'),
                      marker: marker,
                      size: box.maxWidth,
                      showOpenLink: columns,
                      onOpenMap: () =>
                          ArtworkLocationActions.showOnMap(context, a)))),
      phoneTextBesideSquare: !position ? null : _besideSquare(a, address),
      beside: closeBy,
      kindLine: kind == null || kind.isEmpty || kind == 'General'
          ? const SizedBox.shrink()
          : Row(
              key: const Key('work-kind'),
              mainAxisSize: MainAxisSize.min,
              children: [
                  const KubusKindSquare(
                      key: Key('work-square'), kind: KubusEntityKind.artwork),
                  const SizedBox(width: 8),
                  Flexible(child: Text(kind, style: type.smallStrong))
                ]),
      name: title,
      nameTextKey: const Key('work-name'),
      lineUnderName: ConstrainedBox(
          key: const Key('work-maker'),
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: ArtworkAuthorLine(
                  artwork: a,
                  detail: true,
                  suffix: switch (a.recordedYear) {
                    final year? => ', $year',
                    _ => ''
                  },
                  style: (columns ? type.lede : type.body)
                      .copyWith(fontWeight: FontWeight.w500),
                  maxLines: null))),
      actions: [
        if (_openingActions(context, a, position) case final actions?) actions,
        _responses(a, provider, saved),
      ],
      description: description.isEmpty
          ? null
          : KeyedSubtree(
              key: const Key('work-description'),
              child: ExpandableDetailText(text: description, style: type.lede)),
      facts: factList(where: true),
      // Beside its square the phone has already said where.
      phoneFacts: factList(where: !position),
      headTools: [if (more != null) more],
      phoneHeadTools: [if (more != null) more],
    );
  }

  void _noteCoverShape(Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final ratio = size.width / size.height;
    final before = _coverRatio ?? 16 / 9;
    _coverRatio = ratio;
    // The two shapes at which the picture's left edge moves.
    if (before < .9 != ratio < .9 || before < 1.2 != ratio < 1.2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _update(() {});
      });
    }
  }

  /// Street, town and distance beside the phone's map square.
  Widget _besideSquare(Artwork a, String address) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final comma = address.indexOf(',');
    final street = comma < 0 ? address : address.substring(0, comma).trim();
    final town = comma < 0 ? '' : address.substring(comma + 1).trim();
    // Only a distance the app already measured; the page asks for none.
    final markerId =
        (widget.attendanceMarkerId ?? a.arMarkerId ?? '').toString().trim();
    final state = markerId.isEmpty
        ? null
        : context.read<AttendanceProvider?>()?.stateFor(markerId);
    final metres = state?.hasFreshProximity == true
        ? state!.proximity?.distanceMeters
        : null;
    final under = [
      if (town.isNotEmpty) town,
      if (metres != null) CloseByRow.formatDistance(metres, l.localeName),
    ].join(' \u00b7 ');
    return _stack(key: const Key('work-address'), [
      if (street.isNotEmpty)
        Text(street, key: const Key('work-place'), style: type.smallStrong),
      if (under.isNotEmpty)
        Text(under, style: type.small.copyWith(color: colors.secondary)),
      TextButton(
          key: const Key('work-open-map'),
          onPressed: () => ArtworkLocationActions.showOnMap(context, a),
          style: TextButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
              foregroundColor: colors.active,
              textStyle: placeLinkStyle(context)),
          child: Text(l.commonOpenOnMap)),
    ]);
  }

  /// Directions, and the scanner where this work has a finished AR layer.
  Widget? _openingActions(BuildContext context, Artwork a, bool position) {
    final l = AppLocalizations.of(context)!;
    final ar = a.arEnabled &&
        a.arStatus == ArtworkArStatus.ready &&
        AppConfig.isFeatureEnabled('ar');
    final here = _canConfirmHere(context, a);
    final directions = !position
        ? null
        : KubusButton(
            key: const Key('work-directions'),
            label: l.commonGetDirections,
            glyph: KubusGlyph.directions,
            variant: here
                ? KubusButtonVariant.secondary
                : KubusButtonVariant.primary,
            isFullWidth: true,
            form: true,
            horizontalPadding: KubusSpace.s8,
            onPressed: () => MapDestination.ofArtwork(a).showNavigationOptions(
                context,
                navigationTitle: l.workDirectionsTitle(a.title)));
    final view = !ar
        ? null
        : KubusButton(
            key: const Key('work-scan'),
            label: l.commonViewInAr,
            glyph: KubusGlyph.ar,
            variant: KubusButtonVariant.secondary,
            isFullWidth: true,
            form: true,
            horizontalPadding: KubusSpace.s8,
            onPressed: () => Navigator.pushNamed(context, '/ar'));
    final first = directions ?? view;
    final pair = directions != null && view != null;
    final others = first == null
        ? null
        : RecordOpeningActionPair(
            first: first,
            firstLabel:
                directions != null ? l.commonGetDirections : l.commonViewInAr,
            second: pair ? view : null,
            secondLabel: pair ? l.commonViewInAr : null);
    if (!here) return others;
    return _stack([
      _buildAttendanceConfirmSection(a, 220, opening: true),
      if (others != null) ...[
        const SizedBox(height: KubusSpace.s13),
        others,
      ],
    ]);
  }

  Widget _responses(Artwork a, ArtworkProvider provider, bool saved) {
    final l = AppLocalizations.of(context)!;
    final liked = a.isLikedByCurrentUser;
    // A counted one ends where its number ends, so it carries the space after
    // it; a bare drawing has that space inside its own press area.
    Widget counted(int? count, Widget child) => Padding(
        padding: EdgeInsets.only(right: count == null ? 0 : KubusSpace.s21),
        child: child);
    return Wrap(
        key: const Key('work-responses'),
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          counted(
              a.reportedLikesCount,
              _action(
                  context,
                  'like',
                  KubusGlyph.heart(liked),
                  a.reportedLikesCount == null
                      ? (liked ? l.workUnlike : l.artworkDetailLike)
                      : '${liked ? l.workUnlike : l.artworkDetailLike}, ${l.communityPostLikesCount(a.likesCount)}',
                  provider.isLoading('like_${a.id}') ||
                          _pendingArtworkLikeTokens.containsKey(a.id)
                      ? null
                      : () => _toggleArtworkLike(provider, a.id),
                  active: liked,
                  text: a.reportedLikesCount?.toString(),
                  flush: true)),
          counted(
              a.reportedCommentsCount,
              _action(
                  context,
                  'comments',
                  KubusGlyph.comment,
                  a.reportedCommentsCount == null
                      ? l.commonComments
                      : '${l.commonComments}, ${l.commonCommentsCount(a.commentsCount)}',
                  () => unawaited(_openCommentsAndScroll(provider)),
                  text: a.reportedCommentsCount?.toString(),
                  flush: true)),
          _action(
              context,
              'save',
              KubusGlyph.bookmark(saved),
              saved ? l.workUnsave : l.commonSave,
              _pendingArtworkSaveTokens.containsKey(a.id)
                  ? null
                  : () => _toggleSaved(provider, a.id),
              active: saved,
              flush: true),
          if (AppConfig.isFeatureEnabled('sharing') && a.isPublic && a.isActive)
            _action(context, 'share', KubusGlyph.share, l.commonShare,
                () => _share(a),
                flush: true)
        ]);
  }

  /// Everything under the opening, each part only when it has something.
  Widget _chapters(BuildContext context, Artwork a, _Photos photos,
      List<PublicLinkSection> links,
      {required bool columns,
      required bool owner,
      required bool signed,
      required ArtworkProvider provider,
      required Widget? closeBy}) {
    final l = AppLocalizations.of(context)!;
    final scale =
        columns ? (RecordColumns.maybeOf(context)?.end ?? 40) / 40 : 1.0;
    final reading = columns ? 480 * scale : double.infinity;
    const gap = KubusSpace.s55;
    Widget content(Widget child) => RecordContent(child: child);
    Widget words(Widget child) => content(_reading(reading, child));
    final team = signed && AppConfig.isFeatureEnabled('collabInvites');
    final claim = AppConfig.isFeatureEnabled('streetArtClaims') &&
        (a.arMarkerId ?? '').trim().isNotEmpty;
    return _Chapters(gap: gap, gaps: [
      if (photos.count > 1) (gap, content(photos.gallery(context, columns))),
      (gap, words(_buildAttendanceConfirmSection(a, 220))),
      (gap, words(_buildPoapInfoCard(a))),
      if (a.arEnabled) (gap, words(_arState(a, owner))),
      (
        gap,
        words(ArtworkSpatialArchiveSection(
            artwork: a,
            contextMarkerId: widget.attendanceMarkerId,
            onOwnedRouteOpened: _ownedSurfaces.trackRoute))
      ),
      if (links.isNotEmpty)
        (
          gap,
          content(PublicLinkBlocks(
              sections: links,
              onOpen: (item) => unawaited(openPublicLinkItem(context, item))))
        ),
      if (claim)
        (
          gap,
          words(_action(context, 'claim', KubusGlyph.streetart, l.workClaim,
              () => _openStreetArtClaimsForMarkerId(a.arMarkerId!.trim()),
              text: l.workClaim))
        ),
      if (closeBy != null) (gap, content(closeBy)),
      (
        columns ? KubusSpace.s89 : gap,
        _conversation(a, provider, signed, reading)
      ),
      (gap, words(_figures(a))),
      if (team)
        (
          gap,
          words(_stack([
            KubusPressable(
                key: const Key('work-team'),
                label: l.workCollaborators,
                selected: _expandedTeam,
                onPressed: () => _update(() => _expandedTeam = !_expandedTeam),
                child: Row(children: [
                  Expanded(child: HomeHeading.panel(l.workCollaborators)),
                  SizedBox.square(
                    dimension: 48,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: KubusIcon(
                        KubusGlyph.chevron,
                        quarterTurns: _expandedTeam ? 2 : 0,
                      ),
                    ),
                  ),
                ])),
            if (_expandedTeam && _teamReadEmpty && !owner)
              Text(l.collabPanelNoCollaborators,
                  key: const Key('work-team-empty'),
                  style: KubusFamilyType.of(context).small)
            else if (_expandedTeam)
              CollaborationPanel(
                key: ValueKey<Object?>((widget.artworkId, _session)),
                onOwnedRouteOpened: _ownedSurfaces.trackRoute,
                embedded: true,
                entityType: 'artworks',
                entityId: a.id,
                myRole: owner ? 'owner' : null,
                onSuccessfulEmpty: () => _update(() => _teamReadEmpty = true),
              )
          ]))
        ),
    ]);
  }

  /// The numbers and the facts the opening does not carry: one quiet table,
  /// unknown ones left out.
  Widget _figures(Artwork a) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final date =
        KubusDateFormat.dMMMy(l.localeName).format(a.createdAt.toLocal());
    final average = a.averageRating;
    final score = average == null || !average.isFinite
        ? null
        : NumberFormat('0.0', l.localeName).format(average);
    final ratingTotal = a.reportedRatingsCount;
    final tags =
        artworkDetailTags(a.tags, resolveWorkCategory(l10n: l, artwork: a));
    RecordFact fact(String id, String label, String value, {String? spoken}) =>
        RecordFact(
            label: label,
            value: Text(value,
                key: Key('work-$id'),
                semanticsLabel: spoken,
                style: type.small
                    .copyWith(color: KubusFamilyColors.of(context).ink)));
    final facts = [
      if (a.reportedViewsCount != null)
        fact('views', l.homeStatViews, '${a.viewsCount}'),
      if (a.reportedDiscoveryCount != null)
        fact('discoveries', l.profilePerformanceDiscoveriesTitle,
            '${a.discoveryCount}'),
      if (a.hasCreatedAt) fact('date', l.workAdded, date),
      if (score != null)
        fact('rating', l.workRating,
            ratingTotal == null ? score : '$score ($ratingTotal)',
            spoken: ratingTotal == null
                ? null
                : l.workRatingSpoken(score, ratingTotal)),
      if (tags.isNotEmpty)
        fact('tags', l.workTags,
            tags.map((t) => t.startsWith('#') ? t : '#$t').join('   ')),
      if (ArtworkLocationActions.hasValidLocation(a))
        fact('position', l.workCoordinates,
            '${a.position.latitude.toStringAsFixed(4)}, ${a.position.longitude.toStringAsFixed(4)}'),
    ];
    if (facts.isEmpty) return const SizedBox.shrink();
    return RecordFactTable(key: const Key('work-figures'), facts: facts);
  }

  /// The AR layer. A finished one has its button in the opening, so only the
  /// hint about the marker stays; otherwise the state and the owner's setup.
  Widget _arState(Artwork a, bool owner) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final ready = a.arStatus == ArtworkArStatus.ready;
    final ar = AppConfig.isFeatureEnabled('ar');
    if (ready && ar) {
      return Text(l.workARHint, key: const Key('work-cue'), style: type.body);
    }
    return _stack([
      Text(
          switch (a.arStatus) {
            ArtworkArStatus.ready => l.workARReady,
            ArtworkArStatus.draft => l.workARDraft,
            ArtworkArStatus.error => l.workARAttention,
            ArtworkArStatus.none => l.workARNone
          },
          style: type.rowTitle,
          key: const Key('work-ar')),
      if (ar && !ready) ...[
        const SizedBox(height: 13),
        _action(context, 'scan', KubusGlyph.scan, l.workScanner,
            () => Navigator.pushNamed(context, '/ar'),
            text: l.workScanner),
        if (owner)
          _action(context, 'setup', KubusGlyph.qr, l.workARSetup,
              () => _openArtworkArManager(a),
              text: l.workARSetup)
      ]
    ]);
  }
}

/// Calls [onNear] once, when [child] comes within one screen of the view.
class _WhenNear extends StatefulWidget {
  const _WhenNear({super.key, required this.onNear, required this.child});

  final VoidCallback onNear;
  final Widget child;

  @override
  State<_WhenNear> createState() => _WhenNearState();
}

class _WhenNearState extends State<_WhenNear> {
  ScrollPosition? _position;
  bool _done = false, _queued = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (!identical(next, _position)) {
      _position?.removeListener(_schedule);
      _position = next?..addListener(_schedule);
    }
  }

  /// Measures after the next layout: a scroll listener runs before it.
  void _schedule() {
    if (_done || _queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted || _done) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final screen = MediaQuery.sizeOf(context).height;
      if (box.localToGlobal(Offset.zero).dy < 2 * screen) {
        _done = true;
        widget.onNear();
      }
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_schedule);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _schedule();
    return widget.child;
  }
}

/// The kind's drawing in the large place of a work without a photograph: the
/// same model that marks it on the map.
class _WorkDrawing extends StatefulWidget {
  const _WorkDrawing({required this.marker});

  final ArtMarker marker;

  @override
  State<_WorkDrawing> createState() => _WorkDrawingState();
}

class _WorkDrawingState extends State<_WorkDrawing> {
  ui.Image? _image;
  String? _key;
  bool _failed = false;

  Future<void> _load(bool dark) async {
    final key =
        '$dark:${MarkerModel.forMarker(widget.marker).image(selected: false, zoom: MapMarkerStyleConfig.streetImageMinZoom)}';
    if (key == _key) return;
    _key = key;
    try {
      final image = await MarkerModelSheet.loadLargeImage(
          dark, key.substring(key.indexOf(':') + 1));
      if (!mounted || key != _key) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
        _failed = false;
      });
    } catch (_) {
      if (mounted && key == _key) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    unawaited(_load(Theme.of(context).brightness == Brightness.dark));
    if (_failed) {
      return MapRecordDrawing(
          type: widget.marker.type, recordId: widget.marker.artworkId!);
    }
    return RawImage(
        image: _image,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium);
  }
}

/// The parts under the opening, with room only between parts that draw.
class _Chapters extends MultiChildRenderObjectWidget {
  _Chapters({required this.gap, required List<(double, Widget)> gaps})
      : gaps = [for (final (space, _) in gaps) space],
        super(children: [for (final (_, child) in gaps) child]);

  /// The room already kept above the first part.
  final double gap;
  final List<double> gaps;

  @override
  _RenderChapters createRenderObject(BuildContext context) =>
      _RenderChapters(gap, gaps);

  @override
  void updateRenderObject(BuildContext context, _RenderChapters renderObject) {
    renderObject
      ..lead = gap
      ..gaps = gaps
      ..markNeedsLayout();
  }
}

class _ChaptersParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderChapters extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ChaptersParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ChaptersParentData> {
  _RenderChapters(this.lead, this.gaps);

  double lead;
  List<double> gaps;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ChaptersParentData) {
      child.parentData = _ChaptersParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    var height = 0.0;
    var shown = false;
    var i = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      var above = 0.0;
      if (child.size.height > 0) {
        above = shown ? gaps[i] : math.max(0, gaps[i] - lead);
        shown = true;
      }
      (child.parentData! as _ChaptersParentData).offset =
          Offset(0, height + above);
      if (child.size.height > 0) height += above + child.size.height;
      i++;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
