import 'dart:async';
import 'dart:math' as math;
import 'package:art_kubus/widgets/glass_components.dart';

import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import '../../models/collection_record.dart';
import '../../providers/collections_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/creator_display_format.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/user_profile_navigation.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_ink_numeral.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/common/artwork_wall.dart';
import '../../widgets/common/programme_place_row.dart' show GapAboveIfAny;
import '../../widgets/detail/record_columns.dart';
import '../../widgets/detail/record_opening.dart';
import '../../widgets/navigation/kubus_rail_ground.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/creator/creator_kit.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/home/home_flow.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_island_mount.dart';
import '../../widgets/navigation/kubus_opened_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/unavailable_entity_scaffold.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/report_record.dart';
import '../../widgets/search/kubus_search_result_list.dart';
import '../../config/config.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/common/kubus_family_brand.dart';

/// One collection: its cover and name, what can be done with it, and its works.
class CollectionDetailScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  final String collectionId;
  final bool embedded;

  @override
  KubusPlace get desktopPlace => KubusPlace.map;

  @override
  bool get ownsDesktopBack => true;

  @override
  bool get fillsWindow => false;

  const CollectionDetailScreen({
    super.key,
    required this.collectionId,
    this.embedded = false,
  });

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> {
  double _windowMargin = 0;
  late final _scroll =
      RestoringScrollController('collection:${widget.collectionId}');
  final Set<String> _deleteDialogOpenCollectionIds = <String>{};
  final Set<String> _deleteInFlightCollectionIds = <String>{};

  /// Whether the server has been asked and has answered, well or badly.
  bool _answered = false;

  /// The provider's account when it was last asked.
  int _askedFor = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_load());
    });
  }

  @override
  void didUpdateWidget(CollectionDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.collectionId == widget.collectionId) return;
    _answered = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  /// Always asks the server: a remembered record stays up meanwhile.
  Future<void> _load() async {
    final id = widget.collectionId;
    final provider = context.read<CollectionsProvider>();
    _askedFor = provider.accountEpoch;
    try {
      await provider.fetchCollection(id, force: true);
    } catch (_) {
      // Provider handles error state.
    }
    if (mounted && id == widget.collectionId) {
      setState(() => _answered = true);
    }
  }

  void _reload() => unawaited(_load());

  Future<void> _toggleCollectionSaved(CollectionRecord collection) async {
    final l10n = AppLocalizations.of(context)!;
    final returnRoute =
        context.read<PublicEntityTakeoverProvider>().returnRouteFor(
                  ShareEntityType.collection,
                  collection.id,
                ) ??
            Uri.base.path;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: returnRoute,
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.collection,
      targetId: collection.id,
      targetLabel: collection.name,
      sourceScreen: 'collection_detail',
    );
    if (!authenticated || !mounted) return;
    await context.read<SavedItemsProvider>().toggleCollectionSaved(
          collection.id,
        );
  }

  /// Its owner edits or deletes the collection, everybody else can report it.
  Widget _menu(CollectionRecord collection, String name,
      {required bool canEdit}) {
    final l10n = AppLocalizations.of(context)!;
    return CreatorSubjectActionsButton(
      title: name,
      subtitle: canEdit ? l10n.collectionSettingsTitle : null,
      tooltip: l10n.commonMore,
      actions: canEdit
          ? [
              SubjectOptionsAction(
                id: 'edit',
                icon: Icons.edit_outlined,
                label: l10n.commonEdit,
                onSelected: () => _openEditor(collection),
              ),
              SubjectOptionsAction(
                id: 'delete',
                icon: Icons.delete_outline,
                label: l10n.commonDelete,
                isDestructive: true,
                onSelected: () => _deleteCollection(collection),
              ),
            ]
          : [
              SubjectOptionsAction(
                id: 'report',
                label: l10n.reportContentTitle,
                onSelected: () => unawaited(reportRecord(
                  context,
                  type: ShareEntityType.collection,
                  id: collection.id,
                  title: name,
                )),
              ),
            ],
    );
  }

  void _shareCollection(CollectionRecord collection, String name) {
    ShareService().showShareSheet(
      context,
      target: ShareTarget.collection(collectionId: collection.id, title: name),
      sourceScreen: 'collection_detail',
    );
  }

  Future<void> _openEditor(CollectionRecord collection) async {
    await CreatorShellNavigation.openCollectionSettingsWorkspace(
      context,
      collectionId: collection.id,
      collectionIndex: -1,
      collectionName: collection.name,
    );
  }

  Future<void> _deleteCollection(CollectionRecord collection) async {
    if (_deleteDialogOpenCollectionIds.contains(collection.id) ||
        _deleteInFlightCollectionIds.contains(collection.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final collectionsProvider = context.read<CollectionsProvider>();
    // Inside the shell the page is left the way its Back leaves it.
    final leave = DesktopPagePresentation.maybeOf(context)?.onBack;
    _deleteDialogOpenCollectionIds.add(collection.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        backgroundColor: scheme.surfaceContainerHighest,
        title: Text(l10n.collectionSettingsDeleteDialogTitle),
        content: Text(
          l10n.collectionSettingsDeleteDialogContent(collection.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: KubusColorRoles.of(dialogContext).destructive,
              foregroundColor: KubusColorRoles.of(dialogContext).onDestructive,
            ),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenCollectionIds.remove(collection.id);
    });
    if (confirmed != true) return;
    if (_deleteInFlightCollectionIds.contains(collection.id)) return;

    _deleteInFlightCollectionIds.add(collection.id);
    try {
      await collectionsProvider.deleteCollection(collection.id);
      if (!mounted) return;
      if (leave != null) {
        leave();
      } else {
        Navigator.of(context).maybePop();
      }
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.collectionSettingsDeletedToast)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightCollectionIds.remove(collection.id);
    }
  }

  @override
  Widget build(BuildContext context) => KubusOpenedPage(
        enabled: !widget.embedded,
        place: KubusPlace.map,
        builder: _build,
      );

  Widget _build(BuildContext context) {
    final provider = context.watch<CollectionsProvider>();
    final cached = provider.getCollectionById(widget.collectionId);
    // Only the record that was asked for; never one made up in its place.
    final collection = cached?.id == widget.collectionId.trim() ? cached : null;
    final loading = provider.isLoading(widget.collectionId);
    final error = provider.errorFor(widget.collectionId);

    // Signing in drops what was read; ask again as that account.
    if (collection == null &&
        _answered &&
        !loading &&
        (error ?? '').isEmpty &&
        _askedFor != provider.accountEpoch) {
      _answered = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load());
      });
    }

    // The API's 404 or 410 is a definitive not-found (contract 7.5), also for
    // a record still remembered: the owner's copy, with no retry (ruling 27).
    // Anything else keeps Retry.
    final gone = provider.isNotFound(widget.collectionId);
    if ((collection == null || gone) &&
        !loading &&
        (_answered || (error ?? '').isNotEmpty)) {
      // The address stays the record's own while the page says it is gone.
      return PublicEntityTakeoverReady(
        type: ShareEntityType.collection,
        entityId: widget.collectionId,
        signalReady: false,
        child: PublicEntityTakeoverOutcome(
          type: ShareEntityType.collection,
          entityId: widget.collectionId,
          outcome:
              gone ? PublicEntityOutcome.notFound : PublicEntityOutcome.failed,
          child: UnavailableEntityScaffold(
            reason: gone
                ? UnavailableEntityReason.notFound
                : UnavailableEntityReason.loadFailed,
            onRetry: _reload,
            place: KubusPlace.map,
            embedded: widget.embedded,
            // A page that can be left keeps its own arrow outside the shell.
            onBack: widget.embedded &&
                    DesktopShellScope.of(context) == null &&
                    Navigator.canPop(context)
                ? () => unawaited(Navigator.of(context).maybePop())
                : null,
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.of(context);
        final pageWidth = math.min(constraints.maxWidth, KubusGrid.widest);
        _windowMargin = (constraints.maxWidth - pageWidth) / 2;
        final upright = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;
        // As a family page: on desktop the columns already leave the rail room.
        final left = KubusGrid.forWidth(pageWidth).isDesktop ? 0.0 : upright;
        final phoneIsland = !widget.embedded &&
            media.size.width < KubusIslandMetrics.uprightFrom &&
            upright == 0;
        return MediaQuery(
          data: media.copyWith(
            size: Size(pageWidth - left, media.size.height),
          ),
          child: Scaffold(
            backgroundColor: KubusFamilyColors.of(context).ground,
            extendBody: true,
            bottomNavigationBar: phoneIsland
                ? const KubusPhoneIsland(current: KubusPlace.map)
                : null,
            body: Padding(
              padding: EdgeInsets.only(left: left),
              child: Builder(builder: (context) => _page(context, collection)),
            ),
          ),
        );
      },
    );
  }

  Widget _page(BuildContext context, CollectionRecord? collection) {
    final provider = context.read<CollectionsProvider>();
    final loading = provider.isLoading(widget.collectionId);
    final error = provider.errorFor(widget.collectionId);
    final grid = KubusGrid.of(context);
    final presentation = DesktopPagePresentation.maybeOf(context);
    final shell = DesktopShellScope.of(context);
    // In the shell the page draws an arrow only when neither the rail nor the
    // sub-screen gives one; outside it, a page that can be left keeps its own.
    final VoidCallback? onBack = presentation != null
        ? presentation.onBack
        : (shell == null || !widget.embedded) && Navigator.canPop(context)
            ? () => unawaited(Navigator.of(context).maybePop())
            : null;
    final back = KubusIslandScope.railHasBackOf(context) ? null : onBack;
    final backBeside = grid.isDesktop;

    // [picture] is set for a record whose opening starts at the window's top:
    // true where its picture is a photograph.
    Widget frame(List<Widget> children, {bool? picture}) {
      final media = MediaQuery.of(context);
      final list = ListView(
        controller: _scroll,
        padding: EdgeInsets.only(
          left: _windowMargin,
          right: _windowMargin,
          // The opening runs under the clock.
          top: picture != null
              ? 0
              : media.padding.top +
                  (back != null && !backBeside
                      ? KubusSpace.s34
                      : grid.isDesktop
                          ? KubusFamilySquare.top
                          : KubusSpace.s21),
          bottom: media.padding.bottom + KubusSpace.s89,
        ),
        children: [
          if (back != null && !backBeside && picture == null) ...[
            Padding(
              padding: EdgeInsets.only(left: grid.gutter),
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: KubusBackSquare(onPressed: back)),
            ),
            const SizedBox(height: KubusSpace.s13),
          ],
          // Over the opening, 48 square at the page margin, and gone with it,
          // as on the other records.
          if (back != null && !backBeside && picture != null)
            Stack(children: [
              children.first,
              Positioned(
                left: grid.gutter,
                top: KubusStatusGround.clear(
                  context,
                  grid.isPhone ? KubusSpace.s34 : KubusFamilySquare.top,
                ),
                child: KubusBackSquare(
                  onPressed: back,
                  block: picture,
                  size: const Size.square(48),
                ),
              ),
            ])
          else if (children.isNotEmpty)
            children.first,
          ...children.skip(1),
        ],
      );
      final page = KubusStatusGround(child: list);
      if (back == null || !backBeside) return page;
      return Stack(children: [
        Positioned.fill(child: page),
        Positioned(
          left: _windowMargin + grid.gutter,
          top: media.padding.top + KubusFamilySquare.top,
          child: KubusBackSquare(onPressed: back),
        ),
      ]);
    }

    if (collection == null || provider.isNotFound(widget.collectionId)) {
      return frame(const [HomeReading(KubusSearchLoading())]);
    }

    return PublicEntityTakeoverReady(
      type: ShareEntityType.collection,
      entityId: collection.id,
      signalReady: true,
      child: frame(
          _record(context, collection,
              failed: (error ?? '').isNotEmpty && !loading,
              reading: loading || !_answered),
          picture: _coverUrl(collection) != null),
    );
  }

  /// Who made the collection, on one line under its name. The server names the
  /// person; for an account without any name the address stands in, and in the
  /// store app, which never shows one, the way to the profile.
  Widget? _maker(BuildContext context, CollectionRecord collection) {
    final profile = context.watch<ProfileProvider>();
    final ownName = profile.isCurrentAccount(collection.walletAddress)
        ? profile.currentUser?.displayName.trim() ?? ''
        : '';
    final name = ownName.isNotEmpty
        ? ownName
        : CreatorDisplayFormat.format(
            displayName: collection.ownerName,
            username: collection.ownerUsername,
            wallet: AppConfig.web3Enabled ? collection.walletAddress : null,
            fallbackLabel: collection.walletAddress.isEmpty
                ? ''
                : AppLocalizations.of(context)!.commonViewProfile,
          ).primary;
    if (name.isEmpty) return null;
    final username = collection.ownerUsername ?? '';
    if (collection.walletAddress.isEmpty && username.isEmpty) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          alignment: Alignment.centerLeft,
          child: KubusFamilyBrandText(
            name,
            style: KubusFamilyType.of(context).body,
          ),
        ),
      );
    }
    return HomeLink(
      name,
      () => unawaited(
        UserProfileNavigation.open(
          context,
          userId: collection.walletAddress,
          username: username.isEmpty ? null : username,
        ),
      ),
      start: true,
      reference: true,
    );
  }

  String? _coverUrl(CollectionRecord collection) =>
      MediaUrlResolver.resolveDisplayUrl(collection.thumbnailUrl) ??
      MediaUrlResolver.firstDisplayUrl(
        collection.artworks
            .take(1)
            .expand((work) => <String?>[work.imageUrl, work.imageCid])
            .toList(growable: false),
        maxWidth: MediaUrlResolver.cardMaxWidth,
      );

  /// The opening of the other records (artwork, event, institution) at every
  /// width, with the works under it.
  List<Widget> _record(BuildContext context, CollectionRecord collection,
      {required bool failed, required bool reading}) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final saved =
        context.watch<SavedItemsProvider>().isCollectionSaved(collection.id);
    // Owner affordances belong to the signed-in account only.
    final canEdit = context
        .watch<ProfileProvider>()
        .isCurrentAccount(collection.walletAddress);
    final name = collection.name.isNotEmpty
        ? collection.name
        : l10n.userProfileCollectionFallbackTitle;
    final description = (collection.description ?? '').trim();
    final maker = _maker(context, collection);
    // A record opened from its public preview may carry no count: none is a
    // number only once the collection itself has answered.
    final countKnown = collection.artworkCount > 0 || (!reading && !failed);
    final coverUrl = _coverUrl(collection);

    return [
      RecordColumns(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Two columns from the width the opening takes them.
            final opened =
                constraints.maxWidth >= RecordOpeningGeometry.desktopFrom;
            final geometry = opened
                ? RecordOpeningGeometry.desktop(
                    width: constraints.maxWidth,
                    aspectRatio: 899 / 599,
                    artwork: false,
                  )
                : RecordOpeningGeometry.phone(
                    width: constraints.maxWidth,
                    aspectRatio: 899 / 599,
                    artwork: false,
                  );
            final scale = geometry.squareSize / 254;
            // The kind line is words: it shrinks only beside a picture column.
            final lineScale = opened ? scale : 1.0;
            final columns = RecordColumns.maybeOf(context);
            final localizedCount = l10n.homeBoardWorks(collection.artworkCount);
            final worksBody = collection.artworks.isNotEmpty
                ? ArtworkWall(
                    key: const ValueKey<String>('collection-artwork-wall'),
                    maxColumns: 3,
                    tileRatio: 4 / 5,
                    pageSize: collection.artworks.length,
                    step: KubusSpace.s34,
                    items: [
                      for (final work in collection.artworks)
                        ArtworkWallItem(
                          id: work.id,
                          title: work.title.isNotEmpty
                              ? work.title
                              : l10n.commonUntitled,
                          imageUrl: MediaUrlResolver.firstDisplayUrl(
                            <String?>[work.imageUrl, work.imageCid],
                            maxWidth: MediaUrlResolver.cardMaxWidth,
                          ),
                          onOpen: work.id.trim().isEmpty
                              ? null
                              : () => openArtwork(
                                    context,
                                    work.id,
                                    source: 'collection_detail',
                                  ),
                          below: CollectionArtworkCredit(
                            artwork: work,
                            ownerName: collection.ownerName,
                            ownerUsername: collection.ownerUsername,
                          ),
                        ),
                    ],
                  )
                : reading
                    ? const KubusSearchLoading()
                    : Text(
                        l10n.collectionDetailNoArtworksYet,
                        style: type.body,
                      );

            Widget saveAction() {
              final label = saved ? l10n.commonSavedToast : l10n.commonSave;
              // The column stretches its children; the button keeps the
              // drawing's width.
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox(
                  width:
                      opened ? math.max(144.0, 234 * scale) : double.infinity,
                  child: Tooltip(
                    message: label,
                    child: Semantics(
                      toggled: saved,
                      child: RecordOpeningActionPair(
                        firstLabel: label,
                        first: KubusButton(
                          key: const ValueKey<String>('collection-save-action'),
                          onPressed: () =>
                              unawaited(_toggleCollectionSaved(collection)),
                          label: label,
                          glyph: KubusGlyph.bookmark(saved),
                          isFullWidth: true,
                          form: true,
                          horizontalPadding: KubusSpace.s8,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            final headTools = <Widget>[
              // Nobody else can open a private collection.
              if (collection.isPublic)
                HomeSquare(
                  KubusGlyph.share,
                  l10n.commonShare,
                  () => _shareCollection(collection, name),
                ),
              _menu(collection, name, canEdit: canEdit),
            ];

            // The opening takes the height its side column needs.
            final opening = RecordOpening(
              key: ValueKey<String>('collection-opening-${collection.id}'),
              picture: RecordOpeningPicture(
                url: coverUrl ?? '',
                semanticLabel: name,
              ),
              initialAspectRatio: 899 / 599,
              keepsShape: true,
              pictureFallback: ArtworkWallDrawing(recordId: collection.id),
              square: countKnown
                  ? _CollectionWorkCountSquare(
                      count: collection.artworkCount,
                      label: localizedCount,
                      scale: scale,
                    )
                  : opened
                      ? null
                      : const SizedBox.shrink(),
              kindLine: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ColoredBox(
                    color: colors.active,
                    child: SizedBox.square(dimension: 13 * lineScale),
                  ),
                  SizedBox(width: KubusSpace.s8 * lineScale),
                  Flexible(
                    child: Text(
                      l10n.commonCollection,
                      style: type.smallStrong,
                    ),
                  ),
                ],
              ),
              name: name,
              lineUnderName: maker,
              actions: [saveAction()],
              // A failed read is said in the side column, never over the
              // picture.
              description: description.isEmpty && !failed
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (description.isNotEmpty)
                          KubusFamilyBrandText(description, style: type.lede),
                        if (failed)
                          HomeMessage(
                            l10n.commonDidNotLoad,
                            action: HomeLink(l10n.commonRetry, _reload,
                                start: true),
                          ),
                      ],
                    ),
              headTools: headTools,
              balanceDesktopColumn: false,
              desktopFloorInset: 5,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                opening,
                if (AppConfig.isFeatureEnabled('collabInvites')) ...[
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: geometry.contentLeft,
                      end:
                          columns == null ? KubusSpace.s21 : geometry.endMargin,
                    ),
                    // No room is kept where the panel has nothing to show.
                    child: GapAboveIfAny(
                      gap: KubusSpace.s34 * lineScale,
                      child: CollaborationPanel(
                        entityType: 'collections',
                        entityId: collection.id,
                        myRole: canEdit ? 'owner' : null,
                      ),
                    ),
                  ),
                ],
                // "No artworks yet" only after the works were read. A failed
                // read leaves the block to the line above.
                if (collection.artworks.isNotEmpty || !failed)
                  if (columns == null || !opened) ...[
                    const SizedBox(height: KubusSpace.s55),
                    HomeChapter(
                      l10n.exhibitionCreatorWorksStep,
                      collection.artworks.isNotEmpty
                          ? _works(context, collection)
                          : reading
                              ? const KubusSearchLoading()
                              : Text(
                                  l10n.collectionDetailNoArtworksYet,
                                  style: type.body,
                                ),
                      falls: true,
                    ),
                  ] else ...[
                    // The wall starts 55 under the picture; the opening ends 5
                    // under it.
                    SizedBox(
                        height: (KubusSpace.s34 + 2 * KubusSpace.s8) * scale),
                    Padding(
                      padding:
                          EdgeInsetsDirectional.only(start: columns.wordLeft),
                      child: RecordChapter(
                        head: KubusSquareTitle(
                          title: l10n.exhibitionCreatorWorksStep,
                          headingLevel: 2,
                          slant: KubusSlant.falling,
                          square: 13,
                          contentGap: 0,
                        ),
                        body: Padding(
                          padding: EdgeInsetsDirectional.only(
                            end: geometry.endMargin,
                          ),
                          child: worksBody,
                        ),
                      ),
                    ),
                  ],
              ],
            );
          },
        ),
      ),
    ];
  }

  /// The works in the record's order, on the family's stair of pictures.
  // The phone keeps its existing whole-row presentation.
  Widget _works(BuildContext context, CollectionRecord collection) {
    final l10n = AppLocalizations.of(context)!;
    final works = collection.artworks;
    return HomeNear(
      [
        for (final work in works)
          HomeEntry(
            work.title.isNotEmpty ? work.title : l10n.commonUntitled,
            () => openArtwork(context, work.id, source: 'collection_detail'),
            id: work.id.isEmpty ? null : work.id,
            inert: work.id.isEmpty,
            photo: HomePhoto(
              MediaUrlResolver.firstDisplayUrl(
                <String?>[work.imageUrl, work.imageCid],
                maxWidth: MediaUrlResolver.cardMaxWidth,
              ),
              recordId: work.id,
              artwork: true,
            ),
          ),
      ],
      all: true,
      falls: true,
      below: (index) => CollectionArtworkCredit(
        artwork: works[index],
        ownerName: collection.ownerName,
        ownerUsername: collection.ownerUsername,
      ),
    );
  }
}

class _CollectionWorkCountSquare extends StatelessWidget {
  const _CollectionWorkCountSquare({
    required this.count,
    required this.label,
    required this.scale,
  });

  final int count;
  final String label;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final word = label.replaceFirst(RegExp(r'^\S+\s*'), '').trim();
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: KubusSpace.s21 * scale),
        // Large text shrinks the pair into the square, on its left edge.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: KubusInkNumeral(
                  count.toString(),
                  style: type.numeralLarge.copyWith(
                    fontSize: 144 * scale,
                    fontWeight: FontWeight.w200,
                    height: 1,
                  ),
                ),
              ),
              SizedBox(height: KubusSpace.s8 * scale),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  word,
                  maxLines: 1,
                  style: type.lede.copyWith(fontSize: math.max(15, 21 * scale)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the artwork's recorded credit, linking only its explicit attribution.
class CollectionArtworkCredit extends StatelessWidget {
  const CollectionArtworkCredit({
    super.key,
    required this.artwork,
    this.ownerName,
    this.ownerUsername,
  });

  final CollectionArtworkRecord artwork;

  /// The collection's maker, whose name the head already says.
  final String? ownerName;
  final String? ownerUsername;

  /// The name first; a handle only where no name is known.
  String? get _credit {
    final recorded = artwork.artistName?.trim();
    if (recorded == null) return null;
    final handle = recorded.replaceFirst('@', '').toLowerCase();
    for (final (username, name) in [
      (artwork.authorProfile?.username, artwork.authorProfile?.displayName),
      (ownerUsername, ownerName),
    ]) {
      if (username?.trim().toLowerCase() == handle &&
          (name?.trim().isNotEmpty ?? false)) {
        return name!.trim();
      }
    }
    return recorded;
  }

  @override
  Widget build(BuildContext context) {
    final credit = _credit;
    if (!isRecordedArtistName(credit)) return const SizedBox.shrink();
    final author = artwork.authorProfile;
    final type = KubusFamilyType.of(context);
    final style = type.small;
    if (author == null) return KubusFamilyBrandText(credit!, style: style);
    final active = KubusFamilyColors.of(context).active;
    final label =
        AppLocalizations.of(context)!.artworkAuthorOpenProfile(credit!);
    void open() => UserProfileNavigation.open(context,
        userId: author.profileId,
        username: author.username.isEmpty ? null : author.username);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: KubusFamilyBrandText(
              credit,
              style: style.copyWith(
                color: active,
                decoration: TextDecoration.underline,
                decorationColor: active,
              ),
            )),
      ),
    );
  }
}
