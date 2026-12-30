import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';

import '../../features/map/detail/work_category_label.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/gallery_presentation.dart';
import '../../providers/gallery_controller.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/backend_api_service.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_square_title.dart';
import '../common/programme_load_failure.dart';
import '../glass_components.dart';
import '../inline_loading.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../creator/flat/creator_fields.dart';
import 'record_columns.dart';
import '../common/kubus_stock_icon.dart';
import '../common/kubus_dropdown.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_check_square.dart';
import '../common/kubus_pressable.dart';

class _GalleryMedia {
  _GalleryMedia() : epoch = BackendApiService().authSessionEpoch;
  final int epoch;
  final _api = BackendApiService();
  final _requests = <String, Future<ArtworkCurrentMediaDetail?>>{};
  final _waiting = Queue<Future<void> Function()>();
  int _running = 0;
  PublishedGallery? _published;
  DraftGallery? _draft;

  /// Works whose read failed, as against works the public may not see.
  final failed = <String>{};

  /// Told whenever one more read has failed.
  final onFailed = <VoidCallback>{};

  void bindSnapshot(PublishedGallery? published, DraftGallery? draft) {
    if (identical(published, _published) && identical(draft, _draft)) return;
    _published = published;
    _draft = draft;
    _requests.clear();
    failed.clear();
  }

  Future<ArtworkCurrentMediaDetail?> load(String id) {
    return _requests.putIfAbsent(id, () {
      final result = Completer<ArtworkCurrentMediaDetail?>();
      _waiting.add(() async {
        try {
          if (epoch != _api.authSessionEpoch) {
            result.complete(null);
            return;
          }
          final data =
              await _api.getArtworkCurrentMediaDetail(id, includeAuth: false);
          result.complete(
              epoch == _api.authSessionEpoch && data.publicMediaAllowed
                  ? data
                  : null);
        } catch (error) {
          final refused = error is BackendApiRequestException &&
              const {401, 403, 404, 410}.contains(error.statusCode);
          if (!refused && epoch == _api.authSessionEpoch) {
            failed.add(id);
            for (final tell in [...onFailed]) {
              tell();
            }
          }
          result.complete(null);
        }
      });
      _advance();
      return result.future;
    });
  }

  void _advance() {
    while (_running < 4 && _waiting.isNotEmpty) {
      _running++;
      unawaited(_waiting.removeFirst()().whenComplete(() {
        _running--;
        _advance();
      }));
    }
  }
}

class GalleryHostScope extends StatefulWidget {
  const GalleryHostScope({
    super.key,
    required this.type,
    required this.hostId,
    required this.builder,
  });

  final GalleryHostType type;
  final String? hostId;
  final Widget Function(BuildContext) builder;

  static _GalleryMedia? _mediaOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GalleryInherited>()?.media;

  static GalleryController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GalleryInherited>()?.notifier;

  @override
  State<GalleryHostScope> createState() => _GalleryHostScopeState();
}

class _GalleryHostScopeState extends State<GalleryHostScope> {
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$',
    caseSensitive: false,
  );
  final _api = BackendApiService();
  GalleryController? _controller;
  _GalleryMedia? _media;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bind(Provider.of<ProfileProvider?>(context)?.isSignedIn ?? false);
  }

  @override
  void didUpdateWidget(covariant GalleryHostScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bind(
      Provider.of<ProfileProvider?>(context, listen: false)?.isSignedIn ??
          false,
    );
  }

  void _bind(bool signedIn) {
    final id = widget.hostId?.trim();
    final current = _controller;
    if (id == null || !_uuid.hasMatch(id)) {
      current?.dispose();
      _controller = null;
      _media = null;
      return;
    }
    final host = (type: widget.type, id: id.toLowerCase());
    if (current != null &&
        current.host == host &&
        current.signedIn == signedIn &&
        current.isCurrent) {
      return;
    }
    current?.dispose();
    final next = GalleryController(api: _api, host: host, signedIn: signedIn);
    _controller = next;
    _media = _GalleryMedia();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(next, _controller)) unawaited(next.reload());
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final child = Builder(builder: widget.builder);
    if (controller == null) return child;
    return _GalleryInherited(
      key: ObjectKey(controller),
      notifier: controller,
      media: _media!,
      child: child,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }
}

class _GalleryInherited extends InheritedNotifier<GalleryController> {
  const _GalleryInherited(
      {super.key,
      required super.notifier,
      required super.child,
      required this.media});
  final _GalleryMedia media;
}

/// "Installation, 2026": what the record states of a work's kind and year, and
/// nothing where it states neither.
String artworkKindYear(AppLocalizations l10n, Artwork? artwork) {
  final kind = localizedArtworkWorkCategory(l10n: l10n, artwork: artwork);
  return [
    if (kind != null && kind.isNotEmpty && kind != l10n.commonArtwork) kind,
    if (artwork?.recordedYear case final year?) year,
  ].join(', ');
}

class GalleryPanel extends StatelessWidget {
  const GalleryPanel({
    super.key,
    required this.fallback,
    this.hideWhenEmpty = false,
    this.exhibitionDetail = false,
    this.worksWall = false,
    this.showWorksHeading = true,
    this.ownWorks = false,
    this.topGap,
    this.onRetry,
    this.titleSquare,
  });

  /// The square of the "Works." word where the host draws it smaller.
  final double? titleSquare;

  /// The page's "Works." and, for a gallery nobody has curated, the family's
  /// one wall.
  final bool worksWall;

  /// Profile's desktop board places the one Works word in its left column.
  final bool showWorksHeading;

  /// Use the exhibition's Works heading and wall without changing curation.
  final bool exhibitionDetail;

  /// Omit a confirmed empty public section while retaining curator access.
  final bool hideWhenEmpty;

  /// Profile composition supplies its own section gap; other hosts can keep
  /// the gallery's local leading space.
  final double? topGap;

  /// The works are the page's own person's: a caption says the kind and the
  /// year, not the maker again.
  final bool ownWorks;

  final Widget fallback;

  /// Reads the host's own list of works again beside the gallery, when that
  /// one failed too: the section has one Retry for both.
  final VoidCallback? onRetry;

  GalleryPanel withoutWorksHeading({Widget? fallbackOverride}) => GalleryPanel(
        fallback: fallbackOverride ?? fallback,
        hideWhenEmpty: hideWhenEmpty,
        exhibitionDetail: exhibitionDetail,
        worksWall: worksWall,
        showWorksHeading: false,
        ownWorks: ownWorks,
        topGap: topGap,
        onRetry: onRetry,
        titleSquare: titleSquare,
      );

  @override
  Widget build(BuildContext context) {
    final controller = GalleryHostScope.maybeOf(context);
    if (controller == null) return fallback;
    final published = controller.published;
    final editor = controller.draft;
    final media = GalleryHostScope._mediaOf(context)!;
    media.bindSnapshot(published, editor);
    final error = controller.error;
    // Old backends return the generic router 404. Preserve their existing view.
    if (published == null &&
        editor == null &&
        error is GalleryRequestException &&
        error.statusCode == 404 &&
        error.code == null) {
      return fallback;
    }
    if (hideWhenEmpty &&
        published != null &&
        published.artworkIds.isEmpty &&
        editor == null &&
        !controller.busy &&
        error == null) {
      return fallback;
    }
    final l10n = AppLocalizations.of(context)!;
    // A visitor's "Works." never stands over nothing: not while the gallery
    // loads, and not where every work is hidden or denied.
    final forVisitor = worksWall && hideWhenEmpty && editor == null;
    if (forVisitor && published == null && controller.busy) return fallback;
    // The venue's works that could not be read say so once, with Retry (R69).
    void again() {
      unawaited(controller.reload());
      onRetry?.call();
    }

    final failure = Semantics(
      liveRegion: true,
      child: ProgrammeLoadFailure(
        message: l10n.stateReadFailedTitle,
        onRetry: again,
      ),
    );
    Widget works(PublishedGallery published) => _WithUnread(
          key: ObjectKey(published),
          artworkIds: published.artworkIds,
          media: media,
          failed: ProgrammeLoadFailure(
            message: l10n.galleryWorksPartlyLoaded,
            onRetry: again,
          ),
          child: _works(published, media),
        );
    Widget section({bool unread = false}) {
      // On a record page the word stands beside its works.
      final named = exhibitionDetail || worksWall;
      final head = !named || !showWorksHeading
          ? null
          : KubusSquareTitle(
              title: l10n.exhibitionCreatorWorksStep,
              headingLevel: 2,
              slant: KubusSlant.falling,
              square: titleSquare,
              beside: editor == null
                  ? null
                  : GalleryCurateButton(controller: controller),
            );
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The host wrote the word itself; the editor keeps the control.
          if (named && !showWorksHeading) ...[
            if (editor != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: GalleryCurateButton(controller: controller),
              ),
          ] else if (head == null)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KubusSpacing.md,
              children: [
                Semantics(
                  header: true,
                  child: Text(l10n.galleryTitle,
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                if (editor != null) GalleryCurateButton(controller: controller),
              ],
            ),
          if (!exhibitionDetail && !worksWall)
            const SizedBox(height: KubusSpacing.md),
          if (unread)
            failure
          else if (published != null && worksWall && !forVisitor)
            _WhenAnyPublic(
              key: ObjectKey(published),
              artworkIds: published.artworkIds,
              media: media,
              fallback: works(published),
              failed: failure,
              child: works(published),
            )
          else if (published != null)
            works(published)
          else if (controller.busy)
            const InlineLoading(width: 96, height: 4)
          else if (error != null && worksWall)
            failure
          else if (error != null && exhibitionDetail)
            ProgrammeLoadFailure(
              message: l10n.programmeWorksLoadFailed,
              onRetry: again,
            )
          else if (error != null)
            Text(l10n.galleryUnavailable),
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hideWhenEmpty)
            SizedBox(
              height: topGap ?? (worksWall ? KubusSpace.s55 : KubusSpacing.lg),
            ),
          if (head == null) body else RecordChapter(head: head, body: body),
        ],
      );
    }

    if (!forVisitor || published == null) return section();
    return _WhenAnyPublic(
      key: ObjectKey(published),
      artworkIds: published.artworkIds,
      media: media,
      fallback: fallback,
      failed: section(unread: true),
      child: section(),
    );
  }

  /// Automatic profile and venue galleries use the shared wall; curated
  /// layouts keep their saved order and sizing.
  Widget _works(PublishedGallery published, _GalleryMedia media) => worksWall &&
          published.automatic &&
          published.layout.mode == GalleryMode.wall &&
          published.artworkIds.isNotEmpty
      ? _AutomaticWall(
          key: ObjectKey(published),
          layout: published.layout,
          artworkIds: published.artworkIds,
          media: media,
          ownWorks: ownWorks,
        )
      : _GalleryGrid(
          key: ObjectKey(published),
          exhibitionDetail: exhibitionDetail,
          profileWall: worksWall,
          ownWorks: ownWorks,
          layout: published.layout,
          artworkIds: published.artworkIds,
          media: media,
        );
}

/// [child] once one of the works may be shown to the public; [failed] when
/// none may and a read did not answer; else [fallback].
class _WhenAnyPublic extends StatefulWidget {
  const _WhenAnyPublic(
      {super.key,
      required this.artworkIds,
      required this.media,
      required this.fallback,
      required this.failed,
      required this.child});

  final List<String> artworkIds;
  final _GalleryMedia media;
  final Widget fallback;
  final Widget failed;
  final Widget child;

  @override
  State<_WhenAnyPublic> createState() => _WhenAnyPublicState();
}

class _WhenAnyPublicState extends State<_WhenAnyPublic> {
  bool _any = false;
  bool _unread = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    for (final id in widget.artworkIds) {
      final detail = await widget.media.load(id);
      if (!mounted) return;
      if (detail != null && detail.publicMediaAllowed) {
        setState(() => _any = true);
        return;
      }
    }
    if (widget.artworkIds.any(widget.media.failed.contains)) {
      setState(() => _unread = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (BackendApiService().authSessionEpoch != widget.media.epoch) {
      return widget.fallback;
    }
    if (_any) return widget.child;
    return _unread ? widget.failed : widget.fallback;
  }
}

/// The works, and under them [failed] while a work among them could not be
/// read: a work the public may not see is left out without a word.
class _WithUnread extends StatefulWidget {
  const _WithUnread(
      {super.key,
      required this.artworkIds,
      required this.media,
      required this.failed,
      required this.child});

  final List<String> artworkIds;
  final _GalleryMedia media;
  final Widget failed;
  final Widget child;

  @override
  State<_WithUnread> createState() => _WithUnreadState();
}

class _WithUnreadState extends State<_WithUnread> {
  // Keyed by its snapshot, so the media stay the same for its lifetime.
  late final _GalleryMedia _media = widget.media;

  @override
  void initState() {
    super.initState();
    _media.onFailed.add(_look);
  }

  @override
  void dispose() {
    _media.onFailed.remove(_look);
    super.dispose();
  }

  void _look() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final unread = widget.artworkIds.any(_media.failed.contains);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.child,
        if (unread)
          Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s21),
            child: Semantics(liveRegion: true, child: widget.failed),
          ),
      ],
    );
  }
}

class GalleryCurateButton extends StatelessWidget {
  const GalleryCurateButton({super.key, required this.controller});

  final GalleryController controller;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: controller.draft == null || controller.busy
          ? null
          : () => showAccountDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _GalleryEditor(
                    controller: controller,
                    media:
                        GalleryHostScope._mediaOf(context) ?? _GalleryMedia()),
              ),
      label: Text(AppLocalizations.of(context)!.galleryCurate),
      icon: const KubusStockIcon(Icons.tune),
    );
  }
}

class _GalleryGrid extends StatefulWidget {
  const _GalleryGrid(
      {super.key,
      required this.layout,
      required this.artworkIds,
      this.exhibitionDetail = false,
      this.profileWall = false,
      this.ownWorks = false,
      required this.media});

  final GalleryLayout layout;
  final List<String> artworkIds;
  final bool exhibitionDetail;
  final bool profileWall;
  final bool ownWorks;
  final _GalleryMedia media;

  @override
  State<_GalleryGrid> createState() => _GalleryGridState();
}

class _GalleryGridState extends State<_GalleryGrid> {
  int _limit = 12;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (widget.artworkIds.isEmpty) {
      return Text(l10n.galleryEmpty,
          style: widget.exhibitionDetail
              ? KubusFamilyType.of(context).body
              : null);
    }
    final layout = widget.layout;
    final ids = <String>{
      if (layout.mode == GalleryMode.field &&
          widget.artworkIds.contains(layout.leadArtworkId))
        layout.leadArtworkId!,
      ...layout.artworkOrder.where(widget.artworkIds.contains),
      ...widget.artworkIds,
    }.take(_limit).toList();
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final wall = (widget.exhibitionDetail || widget.profileWall) &&
          layout.mode == GalleryMode.wall;
      // A record page's works: three 4:5 pictures, stepping down.
      final record = wall && RecordColumns.isRecordPage(context);
      final step = record ? KubusSpace.s34 : KubusSpace.s21;
      final columns = width >= (record ? double.infinity : 740)
          ? 4
          : width >= 530
              ? 3
              : width >= 260
                  ? 2
                  : 1;
      final gap = width >= 530 ? KubusSpace.s21 : KubusSpace.s13;
      final column = wall
          ? (width - gap * (columns - 1)) / columns
          : width < 350
              ? width
              : math.min(264.0, (width - KubusSpacing.md) / 2);
      final cards = [
        for (var index = 0; index < ids.length; index++)
          _GalleryTile(
            key: ValueKey(ids[index]),
            exhibitionDetail: widget.exhibitionDetail,
            profileWall: widget.profileWall,
            ownWorks: widget.ownWorks,
            inset: wall && layout.artworkSizes.isEmpty && index < columns
                ? columns > 2
                    ? index % columns * step
                    : record && columns == 2
                        ? index % 2 * ArtworkWall.phoneStep
                        : 0
                : 0,
            record: record,
            id: ids[index],
            media: widget.media,
            width: switch (layout.artworkSizes[ids[index]]) {
              'small' => column * .82,
              'lead' => math.min(width, column * 1.26),
              _ => layout.mode == GalleryMode.field && index == 0
                  ? math.min(width, column * 1.6)
                  : column,
            },
            describe: !widget.profileWall &&
                layout.mode == GalleryMode.field &&
                index == 0,
          ),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (layout.mode) {
            // Each column goes on under its own last work, as on the other
            // record pages. Works of chosen sizes stand row by row.
            GalleryMode.wall when wall && layout.artworkSizes.isEmpty =>
              FocusTraversalGroup(
                policy: OrderedTraversalPolicy(),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var first = 0; first < columns; first++) ...[
                      if (first > 0) SizedBox(width: gap),
                      SizedBox(
                        width: column,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var index = first;
                                index < cards.length;
                                index += columns)
                              Padding(
                                key: ValueKey('place:${ids[index]}'),
                                padding: EdgeInsets.only(
                                    top: index == first ? 0 : KubusSpace.s21),
                                // Read and tabbed in the order given.
                                child: FocusTraversalOrder(
                                  order: NumericFocusOrder(index.toDouble()),
                                  child: Semantics(
                                    container: true,
                                    explicitChildNodes: true,
                                    sortKey: OrdinalSortKey(index.toDouble()),
                                    child: cards[index],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            GalleryMode.wall when wall => Wrap(
                spacing: gap,
                runSpacing: KubusSpace.s21,
                children: cards,
              ),
            GalleryMode.wall => _wrap(cards),
            GalleryMode.rooms => Column(
                children: [
                  for (var index = 0; index < cards.length; index += 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: KubusSpacing.md),
                      child: _wrap([
                        for (var face = index;
                            face < math.min(index + 2, cards.length);
                            face++)
                          Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, .0008)
                              ..rotateY(face.isEven ? .09 : -.09),
                            child: cards[face],
                          ),
                      ]),
                    ),
                ],
              ),
            GalleryMode.field => Column(
                children: [
                  Center(child: cards.first),
                  const SizedBox(height: KubusSpacing.md),
                  _wrap(cards.skip(1).toList()),
                ],
              ),
          },
          if (widget.artworkIds.length > _limit)
            Align(
              child: TextButton(
                onPressed: () => setState(() => _limit += 12),
                child: Text(l10n.galleryMore),
              ),
            ),
        ],
      );
    });
  }

  Widget _wrap(List<Widget> cards) => Wrap(
        alignment: WrapAlignment.center,
        spacing: KubusSpacing.md,
        runSpacing: KubusSpacing.md,
        children: cards,
      );
}

/// The uncurated gallery on the family's wall. A work the public may not see is
/// left out, never drawn as a gap.
class _AutomaticWall extends StatefulWidget {
  const _AutomaticWall(
      {super.key,
      required this.layout,
      required this.artworkIds,
      required this.media,
      this.ownWorks = false});

  final GalleryLayout layout;
  final bool ownWorks;
  final List<String> artworkIds;
  final _GalleryMedia media;

  @override
  State<_AutomaticWall> createState() => _AutomaticWallState();
}

class _AutomaticWallState extends State<_AutomaticWall> {
  static const int _page = 12;

  final _api = BackendApiService();
  final Map<String, ArtworkCurrentMediaDetail?> _read = {};
  final Set<String> _asked = {};
  int _limit = _page;

  void _ask(String id) {
    if (!_asked.add(id)) return;
    widget.media.load(id).then((detail) {
      if (mounted) setState(() => _read[id] = detail);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = <String>{
      ...widget.layout.artworkOrder.where(widget.artworkIds.contains),
      ...widget.artworkIds,
    };
    final sameSession = _api.authSessionEpoch == widget.media.epoch;
    final items = <ArtworkWallItem>[];
    for (final id in ids) {
      final detail = _read[id];
      final denied = !sameSession ||
          _read.containsKey(id) &&
              (detail == null || !detail.publicMediaAllowed);
      if (denied) continue;
      if (items.length < _limit) _ask(id);
      final artwork = detail?.artwork;
      final l10n = AppLocalizations.of(context)!;
      items.add(artwork == null
          ? ArtworkWallItem(id: id, state: ArtworkWallState.pending)
          : ArtworkWallItem(
              id: id,
              title: artwork.title,
              credit: widget.ownWorks
                  ? artworkKindYear(l10n, artwork)
                  : artwork.artist,
              imageUrl: ArtworkMediaResolver.resolveCover(artwork: artwork),
              onOpen: () => openArtwork(context, artwork.id),
            ));
    }
    // A record page's works: three 4:5 pictures, stepping down.
    final record = RecordColumns.isRecordPage(context);
    return ArtworkWall(
      items: items,
      profileLayout: !record,
      pageSize: _page,
      maxColumns: record ? 3 : null,
      tileRatio: record ? 4 / 5 : null,
      step: record ? KubusSpace.s34 : ArtworkWall.columnStep,
      phoneFalls: record,
      onShowMore: (shown) => setState(() => _limit = shown),
    );
  }
}

class _GalleryTile extends StatefulWidget {
  const _GalleryTile({
    super.key,
    required this.exhibitionDetail,
    required this.profileWall,
    required this.inset,
    required this.id,
    required this.width,
    required this.describe,
    required this.media,
    this.record = false,
    this.ownWorks = false,
  });

  final String id;
  final bool record;
  final bool ownWorks;
  final bool exhibitionDetail;
  final bool profileWall;
  final double inset;
  final double width;
  final bool describe;
  final _GalleryMedia media;

  @override
  State<_GalleryTile> createState() => _GalleryTileState();
}

class _GalleryTileState extends State<_GalleryTile> {
  late final _api = BackendApiService();
  late final _epoch = _api.authSessionEpoch;
  late final _detail = widget.media.load(widget.id);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ArtworkCurrentMediaDetail?>(
      future: _detail,
      builder: (context, snapshot) {
        final details = snapshot.data;
        if (details == null ||
            !details.publicMediaAllowed ||
            _api.authSessionEpoch != _epoch) {
          return const SizedBox.shrink();
        }
        final artwork = details.artwork;
        final maker = widget.ownWorks
            ? artworkKindYear(AppLocalizations.of(context)!, artwork)
            : artwork.artist.trim();
        // The server withholds a picture that may not be public.
        final cover = ArtworkMediaResolver.resolveCover(artwork: artwork);
        final theme = Theme.of(context);
        final family = widget.exhibitionDetail || widget.profileWall
            ? KubusFamilyType.of(context)
            : null;
        final height = widget.record
            ? widget.width * 1.25
            : math.min(360.0, widget.width * 1.2);
        final profilePicture = widget.profileWall || widget.record
            ? SizedBox(
                width: widget.width,
                height: height,
                child: cover == null
                    ? ArtworkWallDrawing(
                        recordId: artwork.id,
                        width: widget.width,
                        height: height,
                      )
                    : KubusCachedImage(
                        imageUrl: cover,
                        width: widget.width,
                        height: height,
                        fit: widget.record ? BoxFit.cover : BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
              )
            : null;
        return ConstrainedBox(
            constraints: family == null
                ? BoxConstraints(maxWidth: widget.width)
                : BoxConstraints.tightFor(width: widget.width),
            child: Padding(
              padding: EdgeInsets.only(top: widget.inset),
              // The work stands on the ground: no card, no corners.
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => openArtwork(context, artwork.id),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (profilePicture != null)
                        profilePicture
                      else if (cover != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 360),
                          child: KubusCachedImage(
                            imageUrl: cover,
                            width: family == null ? null : widget.width,
                            fit: BoxFit.contain,
                            excludeFromSemantics: true,
                          ),
                        ),
                      SizedBox(
                        height: widget.profileWall
                            ? KubusSpace.s13
                            : KubusSpacing.sm,
                      ),
                      KubusFamilyBrandText(
                        artwork.title,
                        style: family?.rowTitle ?? theme.textTheme.titleSmall,
                      ),
                      if (maker.isNotEmpty)
                        KubusFamilyBrandText(
                          maker,
                          style: family?.small ?? theme.textTheme.bodySmall,
                        ),
                      if (widget.describe &&
                          artwork.description.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: KubusSpacing.sm),
                          child: KubusFamilyBrandText(
                            artwork.description,
                            style: family?.body,
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ));
      },
    );
  }
}

class _GalleryEditor extends StatelessWidget {
  const _GalleryEditor({required this.controller, required this.media});

  final GalleryController controller;
  final _GalleryMedia media;

  @override
  Widget build(BuildContext context) {
    context.watch<WalletProvider?>();
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final draft = controller.draft;
        final layout = controller.editing ?? draft?.defaultLayout;
        if (draft == null || layout == null) {
          return AlertDialog(
            content: Text(l10n.galleryUnavailable),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(MaterialLocalizations.of(context).closeButtonLabel),
              ),
            ],
          );
        }
        // Reset to automatic drops the custom layout: the lists must show the
        // host's own order at once, not the order the draft was saved in.
        final automatic = controller.editing == null;
        final known = controller.automaticArtworkOrder;
        final resolve = automatic && known == null;
        List<String> orderFor(List<String> automaticIds) => automatic
            ? automaticIds
            : <String>{...layout.artworkOrder, ...draft.artworkIds}.toList();
        Widget editor(List<String> order) =>
            _buildEditor(context, l10n, draft, layout, order);
        if (resolve) {
          return _AutomaticOrder(
            ids: draft.artworkIds,
            media: media,
            builder: (context, ids) => editor(orderFor(ids)),
          );
        }
        return editor(orderFor([
          ...?known?.where(draft.artworkIds.contains),
          ...draft.artworkIds.where((id) => !(known?.contains(id) ?? false)),
        ]));
      },
    );
  }

  Widget _buildEditor(
    BuildContext context,
    AppLocalizations l10n,
    DraftGallery draft,
    GalleryLayout layout,
    List<String> order,
  ) {
    // `working` is a request in flight; `busy` also holds the controls while a
    // refresh after a saved write is still owed.
    final working = controller.busy;
    final busy = working || controller.needsRefresh;
    final error = controller.error;
    final nestedSection = switch (controller.host.type) {
      GalleryHostType.profile => null,
      GalleryHostType.exhibition => 'poap',
      GalleryHostType.institution => 'credits',
    };
    final previewIds = order.where(draft.artworkIds.contains).toList();
    return PopScope(
      canPop: !controller.dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close(context));
      },
      // KubusAlertDialog, not AlertDialog: AlertDialog measures its content's
      // intrinsic size, which the shrink-wrapped reorder lists and the preview's
      // LayoutBuilder cannot answer (a debug assertion), and it lets the three
      // actions stack when a localized label does not fit a phone.
      child: KubusAlertDialog(
        size: KubusDialogSize.standard,
        // Solid panel: the reorder rows and the three actions sit over page
        // text otherwise.
        opaque: true,
        semanticLabel: l10n.galleryCurate,
        title: Text(l10n.galleryCurate),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: KubusSpacing.md,
          vertical: KubusSpacing.lg,
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!controller.refreshFailed)
              Semantics(
                liveRegion: true,
                child: Text(controller.dirty
                    ? l10n.galleryUnsaved
                    : draft.hasUnpublishedChanges
                        ? l10n.galleryUnpublished
                        : l10n.galleryPublished),
              ),
            if (!draft.canPublish)
              Padding(
                padding: const EdgeInsets.only(top: KubusSpacing.xs),
                child: Text(
                  l10n.galleryPublishNotAllowed,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: KubusSpacing.md),
            KubusDropdownField<GalleryMode>(
              key: ValueKey(layout.mode),
              initialValue: layout.mode,
              decoration: InputDecoration(labelText: l10n.galleryModeLabel),
              items: [
                for (final mode in GalleryMode.values)
                  DropdownMenuItem(
                    value: mode,
                    child: Text(_modeLabel(l10n, mode),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (mode) => controller.edit(layout.copyWith(mode: mode)),
            ),
            const SizedBox(height: KubusSpacing.md),
            Text(l10n.galleryPersonalPreview,
                style: Theme.of(context).textTheme.titleSmall),
            _GalleryGrid(layout: layout, artworkIds: previewIds, media: media),
            const SizedBox(height: KubusSpacing.md),
            Text(l10n.galleryArtworkOrder,
                style: Theme.of(context).textTheme.titleSmall),
            _GalleryReorder(
              keys: order,
              fixedFirst: false,
              busy: busy,
              label: (id) => draft.unavailableArtworkIds.contains(id)
                  ? Text(l10n.galleryArtworkUnavailable,
                      maxLines: 1, overflow: TextOverflow.ellipsis)
                  : _GalleryArtworkLabel(id: id, media: media),
              onChanged: (value) =>
                  controller.edit(layout.copyWith(artworkOrder: value)),
              trailing: (id) => PopupMenuButton<String>(
                tooltip: l10n.galleryArtworkSizing,
                icon: const KubusIcon(KubusGlyph.more),
                enabled: !busy,
                onSelected: (action) => controller.edit(layout.placeArtwork(
                  id,
                  size: action == 'toggle-lead' ? null : action,
                  toggleLead: action == 'toggle-lead',
                )),
                itemBuilder: (context) => [
                  PopupMenuItem(
                      value: 'small', child: Text(l10n.gallerySizeSmall)),
                  PopupMenuItem(
                      value: 'standard', child: Text(l10n.gallerySizeStandard)),
                  PopupMenuItem(
                      value: 'lead', child: Text(l10n.gallerySizeLead)),
                  PopupMenuItem(
                    value: 'toggle-lead',
                    child: Text(layout.leadArtworkId == id
                        ? l10n.galleryClearLead
                        : l10n.galleryMakeLead),
                  ),
                ],
              ),
            ),
            Text(l10n.gallerySectionOrder,
                style: Theme.of(context).textTheme.titleSmall),
            _GalleryReorder(
              keys: layout.sectionOrder
                  .where((section) => section != nestedSection)
                  .toList(),
              fixedFirst: true,
              busy: busy,
              label: (id) => Text(_sectionLabel(l10n, id),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              onChanged: (value) {
                final reordered = Queue<String>.of(value);
                controller.edit(layout.copyWith(sectionOrder: [
                  for (final section in layout.sectionOrder)
                    if (section == nestedSection)
                      section
                    else
                      reordered.removeFirst(),
                ]));
              },
              trailing: (id) =>
                  id == 'identity' || id == 'work' || id == 'artworks'
                      ? const SizedBox.shrink()
                      : KubusPressable(
                          label: l10n.galleryHideSection,
                          checked: layout.hiddenSections.contains(id),
                          focusGap: 0,
                          onPressed: busy
                              ? null
                              : () => controller.edit(
                                    layout.copyWith(hiddenSections: [
                                      ...layout.hiddenSections
                                          .where((section) => section != id),
                                      if (!layout.hiddenSections.contains(id))
                                        id,
                                    ]),
                                  ),
                          child: SizedBox.square(
                            dimension: 44,
                            child: Center(
                              child: KubusCheckSquare(
                                value: layout.hiddenSections.contains(id),
                                enabled: !busy,
                              ),
                            ),
                          ),
                        ),
            ),
            if (working) const InlineLoading(width: 96, height: 4),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: busy || controller.editing == null
                    ? null
                    : () => controller.edit(null),
                child: Text(l10n.galleryResetToAutomatic),
              ),
            ),
            if (controller.refreshFailed) ...[
              CreatorProblem(l10n.galleryRefreshFailed),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: working ? null : controller.retryRefresh,
                  child: Text(l10n.galleryReload),
                ),
              ),
            ],
            if (error != null) ...[
              CreatorProblem(
                  error is GalleryRequestException && error.isRevisionConflict
                      ? l10n.galleryConflict
                      : l10n.galleryUnavailable),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                    onPressed: working ? null : () => _reload(context),
                    child: Text(l10n.galleryReload)),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: working ? null : () => _close(context),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
          OutlinedButton(
            onPressed: busy || !controller.dirty ? null : controller.save,
            child: Text(l10n.gallerySaveDraft),
          ),
          // A role that can edit but never publish gets the reason above
          // instead of a button that stays disabled: controls appear only
          // when they can do what they say.
          if (draft.canPublish)
            FilledButton(
              onPressed:
                  busy || controller.dirty || !draft.hasUnpublishedChanges
                      ? null
                      : controller.publish,
              child: Text(l10n.galleryPublish),
            ),
        ],
      ),
    );
  }

  Future<bool> _discard(BuildContext context) async {
    if (!controller.dirty) return true;
    final l10n = AppLocalizations.of(context)!;
    return await showAccountDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(l10n.galleryDiscardPrompt),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child:
                    Text(MaterialLocalizations.of(context).cancelButtonLabel),
              ),
              TextButton(
                style: kubusDestructiveStyle(context, filled: false),
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.galleryDiscard),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _reload(BuildContext context) async {
    if (await _discard(context) && context.mounted) await controller.reload();
  }

  Future<void> _close(BuildContext context) async {
    if (controller.busy || !await _discard(context)) return;
    if (!context.mounted) return;
    if (controller.dirty) await controller.reload();
    if (context.mounted) Navigator.pop(context);
  }
}

/// Orders [ids] the way the host does when it has no saved layout (newest
/// first) for a draft that never saw the automatic order. Until the artwork
/// details arrive the given order stands.
class _AutomaticOrder extends StatefulWidget {
  const _AutomaticOrder({
    required this.ids,
    required this.media,
    required this.builder,
  });

  final List<String> ids;
  final _GalleryMedia media;
  final Widget Function(BuildContext, List<String>) builder;

  @override
  State<_AutomaticOrder> createState() => _AutomaticOrderState();
}

class _AutomaticOrderState extends State<_AutomaticOrder> {
  late Future<List<String>> _sorted = _sort();

  Future<List<String>> _sort() async {
    final ids = widget.ids;
    final details = await Future.wait(ids.map(widget.media.load));
    final created = <String, DateTime>{
      for (var index = 0; index < ids.length; index++)
        if (details[index] case final detail?)
          if (detail.artwork.hasCreatedAt) ids[index]: detail.artwork.createdAt,
    };
    return [...ids]..sort((a, b) {
        final left = created[a];
        final right = created[b];
        if (left != null && right != null) {
          final byDate = right.compareTo(left);
          if (byDate != 0) return byDate;
        } else if (left != null || right != null) {
          return left == null ? 1 : -1;
        }
        return a.compareTo(b);
      });
  }

  @override
  void didUpdateWidget(covariant _AutomaticOrder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ids.join(',') != widget.ids.join(',')) _sorted = _sort();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
        future: _sorted,
        initialData: widget.ids,
        builder: (context, snapshot) =>
            widget.builder(context, snapshot.data ?? widget.ids),
      );
}

class _GalleryReorder extends StatefulWidget {
  const _GalleryReorder({
    required this.keys,
    required this.fixedFirst,
    required this.busy,
    required this.label,
    required this.onChanged,
    this.trailing,
  });

  final List<String> keys;
  final bool fixedFirst;
  final bool busy;
  final Widget Function(String) label;
  final Widget Function(String)? trailing;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_GalleryReorder> createState() => _GalleryReorderState();
}

class _GalleryReorderState extends State<_GalleryReorder> {
  static const _control = 44.0;
  final _earlier = <String, FocusNode>{};
  final _later = <String, FocusNode>{};

  FocusNode _node(Map<String, FocusNode> nodes, String id) => nodes.putIfAbsent(
        id,
        () => FocusNode(
          debugLabel:
              'gallery move ${identical(nodes, _earlier) ? 'earlier' : 'later'} $id',
        ),
      );

  @override
  void didUpdateWidget(covariant _GalleryReorder oldWidget) {
    super.didUpdateWidget(oldWidget);
    final live = widget.keys.toSet();
    for (final nodes in [_earlier, _later]) {
      nodes.removeWhere((id, node) {
        if (live.contains(id)) return false;
        node.dispose();
        return true;
      });
    }
  }

  @override
  void dispose() {
    for (final node in [..._earlier.values, ..._later.values]) {
      node.dispose();
    }
    super.dispose();
  }

  int get _minimum => widget.fixedFirst ? 1 : 0;

  /// Moves one entry. [control] names the keyboard control that asked for the
  /// move; focus then returns to that control on the moved row, so a keyboard
  /// user can press it again.
  void _move(int from, int to, {Map<String, FocusNode>? control}) {
    final keys = widget.keys;
    if (widget.busy ||
        from < _minimum ||
        to < _minimum ||
        from >= keys.length ||
        to >= keys.length ||
        from == to) {
      return;
    }
    final id = keys[from];
    final ordered = [...keys];
    ordered.insert(to, ordered.removeAt(from));
    widget.onChanged(ordered);
    unawaited(SemanticsService.sendAnnouncement(
      View.of(context),
      AppLocalizations.of(context)!
          .galleryMovedTo(to + 1 - _minimum, keys.length - _minimum),
      Directionality.of(context),
    ));
    if (control == null) return;
    // The control on the far end of the list is disabled after the move, so
    // focus goes to the opposite one on the same row rather than to the body.
    final canEarlier = to > _minimum;
    final canLater = to < keys.length - 1;
    final target = identical(control, _earlier)
        ? (canEarlier ? _earlier : _later)
        : (canLater ? _later : _earlier);
    _refocus(target, id, leaving: identical(target, control));
  }

  /// Puts focus back on the [nodes] entry for [id] once the move is laid out.
  ///
  /// The move re-parents the row's semantics node. On the web the browser then
  /// drops DOM focus to `<body>`, and Flutter's engine restores it only when
  /// the node's focused flag changes. When focus stays on the very control
  /// that was pressed, logical focus never changes, a plain `requestFocus` is a
  /// no-op, and DOM focus stays lost until something else rebuilds the node
  /// (seconds on a slow device, indefinitely otherwise). With [leaving] the
  /// control gives up focus now, so the frame that carries the move reports the
  /// flag as false, and takes it back after that frame, so the next frame
  /// reports true and the engine re-focuses the element. A different control
  /// (the pressed one became disabled) changes the flag by itself.
  void _refocus(
    Map<String, FocusNode> nodes,
    String id, {
    required bool leaving,
  }) {
    final node = nodes[id];
    if (node == null) return;
    if (leaving) node.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(nodes[id], node)) node.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final keys = widget.keys;
    final busy = widget.busy;
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: keys.length,
      onReorderItem: _move,
      itemBuilder: (context, index) {
        final id = keys[index];
        const constraints = BoxConstraints.tightFor(
          width: _control,
          height: _control,
        );
        // One line per entry: the title gives way, the controls never wrap.
        return Row(
          key: ValueKey(id),
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(KubusSpacing.sm),
                child: widget.label(id),
              ),
            ),
            IconButton(
              focusNode: _node(_earlier, id),
              tooltip: l10n.galleryMoveEarlier,
              constraints: constraints,
              padding: EdgeInsets.zero,
              onPressed: busy || index <= _minimum
                  ? null
                  : () => _move(index, index - 1, control: _earlier),
              icon: const KubusStockIcon(Icons.arrow_upward),
            ),
            IconButton(
              focusNode: _node(_later, id),
              tooltip: l10n.galleryMoveLater,
              constraints: constraints,
              padding: EdgeInsets.zero,
              onPressed: busy || index < _minimum || index == keys.length - 1
                  ? null
                  : () => _move(index, index + 1, control: _later),
              icon: const KubusStockIcon(Icons.arrow_downward),
            ),
            if (!busy && index >= _minimum)
              ReorderableDragStartListener(
                index: index,
                child: const SizedBox(
                  width: 32,
                  height: _control,
                  child: KubusStockIcon(Icons.drag_handle),
                ),
              ),
            if (widget.trailing != null) widget.trailing!(id),
          ],
        );
      },
    );
  }
}

class _GalleryArtworkLabel extends StatefulWidget {
  const _GalleryArtworkLabel({required this.id, required this.media});
  final String id;
  final _GalleryMedia media;

  @override
  State<_GalleryArtworkLabel> createState() => _GalleryArtworkLabelState();
}

class _GalleryArtworkLabelState extends State<_GalleryArtworkLabel> {
  late final _detail = widget.media.load(widget.id);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ArtworkCurrentMediaDetail?>(
      future: _detail,
      builder: (context, snapshot) => Text(
          snapshot.data?.publicMediaAllowed == true
              ? snapshot.data!.artwork.title
              : AppLocalizations.of(context)!.commonArtwork,
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
    );
  }
}

String _modeLabel(AppLocalizations l10n, GalleryMode mode) => switch (mode) {
      GalleryMode.wall => l10n.galleryModeWall,
      GalleryMode.rooms => l10n.galleryModeRooms,
      GalleryMode.field => l10n.galleryModeField,
    };

String _sectionLabel(AppLocalizations l10n, String id) => switch (id) {
      'identity' => l10n.gallerySectionIdentity,
      'stats' => l10n.gallerySectionStats,
      'work' || 'artworks' => l10n.gallerySectionWork,
      'publicArt' => l10n.gallerySectionPublicArt,
      'activity' => l10n.gallerySectionActivity,
      'recognition' => l10n.gallerySectionRecognition,
      'program' => l10n.gallerySectionProgram,
      'poap' => l10n.gallerySectionPoap,
      'visit' => l10n.gallerySectionVisit,
      'events' => l10n.gallerySectionEvents,
      'credits' => l10n.gallerySectionCredits,
      _ => l10n.galleryTitle,
    };

Iterable<T> gallerySectionOrder<T extends Enum>(
  BuildContext context,
  Iterable<T> fallback,
) {
  final published = GalleryHostScope.maybeOf(context)?.published;
  if (published == null || published.automatic) return fallback;
  final layout = published.layout;
  final managed = layout.sectionOrder.toSet();
  final byName = {for (final section in fallback) section.name: section};
  return [
    for (final id in layout.sectionOrder)
      if (byName[id] case final section?)
        if (!layout.hiddenSections.contains(id)) section,
    for (final section in fallback)
      if (!managed.contains(section.name)) section,
  ];
}

List<Widget> orderedGallerySections(
    BuildContext context, Map<String, Widget> sections) {
  final gallery = GalleryHostScope.maybeOf(context)?.published;
  if (gallery == null || gallery.automatic) return sections.values.toList();
  final layout = gallery.layout;
  return [
    for (final key in layout.sectionOrder)
      if (!layout.hiddenSections.contains(key) && sections[key] != null)
        sections[key]!,
  ];
}
