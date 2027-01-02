import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/map/detail/work_category_label.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/event.dart';
import '../../models/promotion.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/programme_schedule.dart';
import '../profile/home_opening_geometry.dart';
import '../profile/profile_opening_geometry.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_rail_ground.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_cube.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_kind_square.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_tap_area.dart';
import '../common/kubus_square_title.dart';
import '../common/programme_cover_fallback.dart';
import '../common/programme_detail_head.dart';
import '../navigation/kubus_family_header.dart';
import 'home_parts.dart';
import 'home_programme.dart';
import 'home_stories.dart';
import 'home_opening.dart';

@immutable
class HomeDesktopLead {
  const HomeDesktopLead({
    required this.id,
    required this.title,
    required this.kindLabel,
    required this.onOpen,
    this.place,
    this.maker,
    this.year,
    this.imageUrl,
    this.entityKind = KubusEntityKind.artwork,
    this.imageAuthor,
    this.imageLicense,
    this.creditLine,
    this.actionLabel,
    this.wrapFacts = false,
    this.smallPicture = false,
  });

  /// The facts of the work itself: its kind in the reader's language and its
  /// year only where the record states one.
  HomeDesktopLead.ofWork(
    AppLocalizations l10n,
    Artwork? artwork, {
    required this.id,
    required this.title,
    required this.onOpen,
    this.place,
    this.maker,
    this.imageUrl,
  })  : kindLabel =
            localizedArtworkWorkCategory(l10n: l10n, artwork: artwork) ??
                l10n.commonArtwork,
        year = artwork?.recordedYear,
        entityKind = KubusEntityKind.artwork,
        imageAuthor = artwork?.imageAuthor,
        imageLicense = artwork?.imageLicense,
        creditLine = null,
        actionLabel = null,
        wrapFacts = false,
        smallPicture = false;

  HomeDesktopLead.fromOpening(
    HomeOpeningRecord record,
    HomeOpeningCopy copy, {
    required this.onOpen,
  })  : id = record.id,
        title = copy.title,
        kindLabel = copy.kindLine,
        place = null,
        maker = copy.facts.join(' · '),
        year = null,
        imageUrl = record.imageUrl,
        entityKind = KubusEntitySemantics.fromHomeOpening(record.entityType),
        imageAuthor = null,
        imageLicense = null,
        creditLine = copy.credit,
        actionLabel = copy.action,
        wrapFacts = true,
        smallPicture = record.hasSmallPicture;

  final String id;
  final String title;
  final String kindLabel;
  final String? place;
  final String? maker;
  final String? year;
  final String? imageUrl;
  final VoidCallback onOpen;
  final KubusEntityKind entityKind;
  final String? imageAuthor;
  final String? imageLicense;
  final String? creditLine;
  final String? actionLabel;
  final bool wrapFacts;

  /// A face or a sign, see [HomeOpeningRecord.hasSmallPicture].
  final bool smallPicture;
}

/// Keeps the existing ranked order, while preferring its first usable photo.
HomeDesktopLead? selectHomeDesktopLead(Iterable<HomeDesktopLead> candidates) {
  final rows = candidates.toList(growable: false);
  for (final row in rows) {
    if (MediaUrlResolver.resolveDisplayUrl(row.imageUrl)?.isNotEmpty == true) {
      return row;
    }
  }
  return rows.isEmpty ? null : rows.first;
}

@immutable
class HomeDesktopWeek {
  const HomeDesktopWeek({
    required this.events,
    required this.rails,
    required this.onRetryEvents,
    required this.onOpenEvent,
    required this.onOpenRail,
    this.railsLoading = false,
    this.railsFailed = false,
    this.onRetryRails,
  });

  final Future<HomeEventsPage> events;
  final List<HomeRail> rails;
  final bool railsLoading;
  final bool railsFailed;
  final VoidCallback onRetryEvents;
  final VoidCallback? onRetryRails;
  final ValueChanged<KubusEvent> onOpenEvent;
  final Future<void> Function(HomeRailItem) onOpenRail;
}

/// The desktop-only opening and its first wall. The phone Home still receives
/// its original header and sections from HomeFlow.
class DesktopHomeOpening extends StatefulWidget {
  const DesktopHomeOpening({
    super.key,
    required this.greeting,
    required this.actions,
    required this.onSearch,
    this.onAccount,
    this.name,
    this.unread = 0,
    this.guest = false,
    this.lead,
    this.leadLoading = false,
    this.leadFailed = false,
    this.retryLead,
    this.week,
    this.saidByPage = false,
  });

  /// The page below already says which reads failed and offers Retry, so the
  /// opening adds no line of its own (R61.3, R61.5).
  final bool saidByPage;

  final String greeting;
  final String? name;
  final int unread;
  final List<KubusCubeItem> actions;
  final bool guest;
  final HomeDesktopLead? lead;
  final bool leadLoading;
  final bool leadFailed;
  final VoidCallback? retryLead;
  final VoidCallback onSearch;
  final VoidCallback? onAccount;
  final HomeDesktopWeek? week;

  @override
  State<DesktopHomeOpening> createState() => _DesktopHomeOpeningState();
}

class _DesktopHomeOpeningState extends State<DesktopHomeOpening> {
  List<KubusEvent> _lastEvents = const <KubusEvent>[];

  /// The longest side of a portrait or a sign beside the facts.
  static const double _smallPicture = 324;

  /// The record whose picture is a banner: filling the opening would cut its
  /// words away, so it stands whole.
  String? _bannerOf;

  void _learnBanner(String id, Size picture, double width, double height) {
    final banner = picture.height > 0 &&
        height > 0 &&
        picture.width / picture.height > 1.45 * width / height;
    if (!mounted || banner == (_bannerOf == id)) return;
    setState(() => _bannerOf = banner ? id : null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = math.min(constraints.maxWidth, 1440.0).toDouble();
          final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
          if (width < KubusGrid.desktopFrom || largeText) {
            return _reflow(context, width);
          }
          return _wide(context, width);
        },
      );

  /// The reads are over and brought no work: the page keeps no room for one.
  bool get _withoutLead => widget.lead == null && !widget.leadLoading;

  /// [seam]: the facts stand at the right edge of the picture.
  Widget _leadPicture(
    BuildContext context,
    double width,
    double height, {
    bool seam = false,
  }) {
    final lead = widget.lead;
    final small = lead?.smallPicture ?? false;
    final side = math.min(_smallPicture, math.min(width, height)).toDouble();
    final photoWidth = small ? side : width;
    final photoHeight = small ? side : height;
    final banner = !small && lead != null && _bannerOf == lead.id;
    // A small picture and a banner stand level with the end of the facts.
    final end = seam ? Alignment.bottomRight : Alignment.bottomLeft;
    final fallback = lead == null
        ? const SizedBox.expand()
        : ArtworkWallDrawing(
            recordId: lead.id, width: photoWidth, height: photoHeight);
    final hasPhoto = lead != null &&
        MediaUrlResolver.resolveDisplayUrl(lead.imageUrl) != null;
    final photo = !hasPhoto
        ? fallback
        : KubusCachedImage(
            key: const Key('desktop-home-lead-photo-image'),
            imageUrl: lead.imageUrl,
            // The picture fills the opening from its top edge (R78.1).
            fit: small || banner ? BoxFit.contain : BoxFit.cover,
            alignment: small || banner ? end : const Alignment(0, -0.2),
            width: photoWidth,
            height: photoHeight,
            decodeToDisplaySize: true,
            excludeFromSemantics: true,
            onImageDimensions: small
                ? null
                : (size) => _learnBanner(lead.id, size, width, height),
            placeholderBuilder: (_) => fallback,
            errorBuilder: (_, __, ___) => fallback,
          );
    final picture = Semantics(
      key: const Key('desktop-home-lead-photo'),
      image: lead != null,
      label:
          lead == null ? null : HomeOpeningCopy.sanitizePublicText(lead.title),
      child: SizedBox(width: photoWidth, height: photoHeight, child: photo),
    );
    if (lead == null) return picture;
    final opens = KubusTapArea(
      excludeFromSemantics: true,
      onTap: lead.onOpen,
      child: picture,
    );
    return KubusRailPicture(
      photograph: hasPhoto && !small && !banner,
      child: small ? Align(alignment: end, child: opens) : opens,
    );
  }

  /// The room the upright menu takes from this page. A narrower window has
  /// already moved the whole page clear of it.
  static double _menuRoom(BuildContext context) =>
      KubusGrid.of(context).isDesktop
          ? KubusIslandScope.maybeOf(context)?.uprightInset ?? homeNoSpacing
          : homeNoSpacing;

  Widget _search(BuildContext context, double width) {
    final l = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return KubusPressable(
      key: const Key('desktop-home-search-field'),
      label: l.homeBoardSearch,
      tooltip: l.homeBoardSearch,
      onPressed: widget.onSearch,
      child: KubusOffsetBlock(
        depth: KubusOffsetBlock.desktopDepth,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.ground,
            border: Border.all(color: colors.ink, width: 2),
          ),
          child: SizedBox(
            width: width,
            height: KubusSpace.s55,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
              child: Row(
                children: [
                  const KubusIcon(KubusGlyph.search, size: 20),
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(
                    // Whole in the narrowest column at larger text as well.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: KubusFamilyBrandText(
                        l.homeBoardSearch,
                        style: type.body.copyWith(fontSize: 17),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _greeting(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final name = widget.name?.trim() ?? '';
    final greeting = name.isEmpty
        ? widget.greeting
        : l.homeBoardGreeting(widget.greeting, name);
    // A role is named by its cube, not under the greeting as well.
    final fact = widget.unread > 0 ? l.homeBoardUnread(widget.unread) : null;
    final label =
        [greeting, if (fact != null && fact.isNotEmpty) fact].join(', ');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          greeting,
          key: const Key('desktop-home-greeting'),
          style: type.control.copyWith(
            fontSize: 21,
            height: 25 / 21,
            fontWeight: FontWeight.w700,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (fact != null && fact.isNotEmpty) ...[
          const SizedBox(height: HomeOpeningGeometry.factGap),
          Text(
            fact,
            key: const Key('desktop-home-greeting-fact'),
            style: type.small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
    return name.isEmpty || widget.onAccount == null
        ? content
        : KubusPressable(
            label: label,
            tooltip: label,
            onPressed: widget.onAccount,
            child: content,
          );
  }

  Widget _leadDetails(BuildContext context, {required bool wide}) {
    final lead = widget.lead;
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    if (lead == null) {
      if (widget.leadLoading) {
        return HomeMessage(l.commonLoading);
      }
      if (widget.leadFailed && !widget.saidByPage) {
        return HomeMessage(
          l.commonDidNotLoad,
          retry: widget.retryLead,
          retryInk: false,
        );
      }
      return const SizedBox.shrink();
    }

    final title = HomeOpeningCopy.sanitizePublicText(lead.title);
    final place = HomeOpeningCopy.sanitizePublicText(lead.place ?? '');
    final attribution = [
      if (HomeOpeningCopy.sanitizePublicText(lead.maker ?? '').isNotEmpty)
        HomeOpeningCopy.sanitizePublicText(lead.maker ?? ''),
      if (HomeOpeningCopy.sanitizePublicText(lead.year ?? '').isNotEmpty)
        HomeOpeningCopy.sanitizePublicText(lead.year ?? ''),
    ].join(', ');
    final creditLine = lead.creditLine ??
        ((lead.imageAuthor?.trim().isNotEmpty ?? false) ||
                (lead.imageLicense?.trim().isNotEmpty ?? false)
            ? [
                l.workPhoto,
                if (lead.imageAuthor?.trim().isNotEmpty == true)
                  HomeOpeningCopy.sanitizePublicText(lead.imageAuthor!),
                if (lead.imageLicense?.trim().isNotEmpty == true)
                  HomeOpeningCopy.sanitizePublicText(lead.imageLicense!),
              ].join(' · ')
            : null);
    final kindLine = [
      HomeOpeningCopy.sanitizePublicText(lead.kindLabel),
      if (place.isNotEmpty) place,
    ].where((part) => part.isNotEmpty).join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.leadFailed && !widget.saidByPage) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(l.commonDidNotLoad, style: type.small),
              ),
              if (widget.retryLead != null)
                HomeLink(
                  l.commonRetry,
                  widget.retryLead!,
                  ink: false,
                ),
            ],
          ),
          const SizedBox(height: KubusSpace.s8),
        ],
        Row(
          key: const Key('desktop-home-lead-kind'),
          children: [
            KubusKindSquare(kind: lead.entityKind),
            const SizedBox(width: KubusSpace.s8),
            Expanded(
              child: Text(
                kindLine,
                style: type.small.copyWith(
                  fontWeight: FontWeight.w700,
                  color: KubusFamilyColors.of(context).ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s8),
        ProgrammeRecordName(
          title,
          desktop: true,
          size: 44,
          semanticsKey: const Key('desktop-home-lead-title'),
        ),
        if (attribution.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(
            attribution,
            key: const Key('desktop-home-lead-maker-year'),
            style: type.body.copyWith(
              fontSize: 19,
              color: KubusFamilyColors.of(context).ink,
            ),
            maxLines: lead.wrapFacts ? null : 1,
            overflow:
                lead.wrapFacts ? TextOverflow.visible : TextOverflow.ellipsis,
          ),
        ],
        if (creditLine?.trim().isNotEmpty == true) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(
            creditLine!,
            key: const Key('desktop-home-photo-credit'),
            style: type.small,
          ),
        ],
        SizedBox(height: wide ? KubusSpace.s21 : KubusSpace.s34),
        SizedBox(
          key: const Key('desktop-home-take-a-look'),
          width: wide
              ? 234.0
              : math.min(234.0, MediaQuery.sizeOf(context).width).toDouble(),
          height: 55,
          child: HomeLink(
            lead.actionLabel ?? l.homeBoardTakeALook,
            lead.onOpen,
            ink: true,
          ),
        ),
      ],
    );
  }

  /// The picture on the left, the words in the column beside it.
  ///
  /// Words, field and cubes keep their size on a narrower page; only the room
  /// between them follows the picture. Where the column needs more height, the
  /// picture grows with it, so nothing in the column can meet.
  Widget _wide(BuildContext context, double width) {
    final geometry = ProfileOpeningGeometry.desktop(
      width: width,
      coverRatio: 899 / 599,
    );
    final photoWidth = geometry.coverWidth;
    final rightLeft = geometry.personLeft;
    final at = HomeOpeningGeometry.forCover(photoWidth);
    final rightWidth = width - rightLeft - at.endMargin;
    final actions = widget.actions.take(2).toList(growable: false);
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                if (!_withoutLead)
                  Positioned(
                    left: homeNoSpacing,
                    top: homeNoSpacing,
                    bottom: at.pictureFoot,
                    width: photoWidth,
                    child: LayoutBuilder(
                      builder: (context, box) => _leadPicture(
                          context, photoWidth, box.maxHeight,
                          seam: true),
                    ),
                  ),
                // The shell's rail has the family square; without a shell
                // the picture carries it.
                if (KubusIslandScope.maybeOf(context) == null)
                  Positioned(
                    left: at.squareInset,
                    top: KubusStatusGround.clear(context, at.squareInset),
                    child: KubusFamilySquare(
                      squareSize: Size.square(at.squareSize),
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: _withoutLead ? 0 : at.openingHeight,
                  ),
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: rightLeft,
                      right: at.endMargin,
                      top: KubusStatusGround.clear(context, at.searchTop),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _search(context, rightWidth),
                            SizedBox(height: at.greetingGap),
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: HomeOpeningGeometry.greetingHeight,
                              ),
                              child: _greeting(context),
                            ),
                            // A guest gets no cubes; Follow has the page's one
                            // Sign in.
                            if (!widget.guest && actions.isNotEmpty) ...[
                              SizedBox(height: at.cubesGap),
                              _cubes(actions),
                            ],
                            const SizedBox(height: KubusSpace.s21),
                          ],
                        ),
                        _leadDetails(context, wide: true),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            _week(context, pageWidth: width, scale: at.scale),
          ],
        ),
      ),
    );
  }

  /// The two cubes stand on a falling stair.
  Widget _cubes(List<KubusCubeItem> actions) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, action) in actions.indexed) ...[
            if (index > 0) const SizedBox(width: KubusSpace.s13),
            Padding(
              padding:
                  EdgeInsets.only(top: index * HomeOpeningGeometry.cubeStep),
              child: KubusCube(
                item: action,
                width: HomeOpeningGeometry.cubeWidth,
                slant: KubusSlant.falling,
              ),
            ),
          ],
        ],
      );

  /// One column: the narrower window, or large text.
  Widget _reflow(BuildContext context, double width) {
    final photoHeight =
        math.min(width * 599 / 899, HomeOpeningGeometry.masterPictureHeight);
    final start = math.max(HomeOpeningGeometry.margin, _menuRoom(context));
    final room =
        math.max(0.0, width - start - HomeOpeningGeometry.margin).toDouble();
    final ownSquare = KubusIslandScope.maybeOf(context) == null;
    final squareTop = KubusStatusGround.clear(
      context,
      HomeOpeningGeometry.margin,
    );
    // Without a work only the square's own row stays, or the page's margin.
    final openingHeight = !_withoutLead
        ? photoHeight
        : ownSquare
            ? squareTop + 48
            : squareTop - KubusSpace.s21;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: openingHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (!_withoutLead)
                Positioned.fill(
                    child: _leadPicture(context, width, photoHeight)),
              if (ownSquare)
                Positioned(
                  left: HomeOpeningGeometry.margin,
                  top: squareTop,
                  child: const KubusFamilySquare(squareSize: Size.square(48)),
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
              start, KubusSpace.s21, HomeOpeningGeometry.margin, homeNoSpacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _search(context, room),
              const SizedBox(height: KubusSpace.s34),
              _greeting(context),
              const SizedBox(height: KubusSpace.s21),
              if (!widget.guest && widget.actions.isNotEmpty)
                Wrap(
                  spacing: KubusSpace.s13,
                  runSpacing: KubusSpace.s21,
                  children: widget.actions.take(2).map((action) {
                    return KubusCube(
                        item: action, width: HomeOpeningGeometry.cubeWidth);
                  }).toList(growable: false),
                ),
              const SizedBox(height: KubusSpace.s34),
              _leadDetails(context, wide: false),
            ],
          ),
        ),
        _week(context, pageWidth: width, scale: 1, reflowStart: start),
      ],
    );
  }

  Widget _week(
    BuildContext context, {
    required double pageWidth,
    required double scale,
    double? reflowStart,
  }) {
    final week = widget.week;
    if (week == null) return const SizedBox.shrink();
    final at = HomeOpeningGeometry.atScale(scale);
    final titleLeft = math.max(at.weekTitleLeft, _menuRoom(context));
    final wallLeft = titleLeft + at.weekTitleWidth + at.weekTitleGap;
    return FutureBuilder<HomeEventsPage>(
      future: week.events,
      builder: (context, snapshot) {
        final hasNewRows = snapshot.hasData;
        if (hasNewRows) _lastEvents = snapshot.data!.rows;
        final eventRows = snapshot.data?.rows ?? _lastEvents;
        final now = DateTime.now();
        // The wall invites: nothing on it is over already.
        final events = homeEventsFor(eventRows, HomeGroup.week, now).where(
            (event) =>
                !ProgrammeScheduleProjection.eventHasEnded(event, now: now));
        final items = <_HomeWeekItem>[
          for (final event in events.take(3))
            _eventItem(context, event, week.onOpenEvent),
        ];
        if (items.length < 3) {
          items.addAll(_railsFor(
            week.rails,
            PromotionEntityType.exhibition,
            KubusEntityKind.exhibition,
            AppLocalizations.of(context)!.mapMarkerSubjectTypeExhibition,
            week.onOpenRail,
            already: items.length,
          ));
        }
        if (items.length < 3) {
          items.addAll(_railsFor(
            week.rails,
            PromotionEntityType.institution,
            KubusEntityKind.institution,
            AppLocalizations.of(context)!.commonInstitution,
            week.onOpenRail,
            already: items.length,
          ));
        }

        final eventFailed = snapshot.hasError;
        final eventLoading = snapshot.connectionState != ConnectionState.done;
        final showWait = items.isEmpty &&
            (eventLoading || week.railsLoading) &&
            !eventFailed;
        final railFailed = week.railsFailed;
        final says = !widget.saidByPage;
        if (items.isEmpty &&
            !showWait &&
            !(says && (eventFailed || railFailed))) {
          return const SizedBox.shrink();
        }

        final title = KubusSquareTitle(
          title: AppLocalizations.of(context)!.homeDesktopWeek,
          slant: KubusSlant.falling,
          maxWidth: at.weekTitleWidth,
          // 8 px squares: "Week." is about 152 wide.
          square: 8,
          contentGap: homeNoSpacing,
          gutter: homeNoSpacing,
          key: const Key('desktop-home-week-title'),
        );
        final VoidCallback? retry;
        if (!says) {
          retry = null;
        } else if (eventFailed &&
            week.railsFailed &&
            week.onRetryRails != null) {
          retry = () {
            week.onRetryEvents();
            week.onRetryRails!();
          };
        } else if (eventFailed) {
          retry = week.onRetryEvents;
        } else if (week.railsFailed) {
          retry = week.onRetryRails;
        } else {
          retry = null;
        }
        if (reflowStart != null) {
          final room = pageWidth - reflowStart - HomeOpeningGeometry.margin;
          return Padding(
            padding: EdgeInsets.fromLTRB(reflowStart, KubusSpace.s34,
                HomeOpeningGeometry.margin, homeNoSpacing),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                if (items.isNotEmpty) ...[
                  const SizedBox(height: HomeOpeningGeometry.reflowWeekGap),
                  _weekWall(items, room,
                      columns: room < KubusGrid.tabletFrom ? 1 : 2),
                ],
                if (retry != null)
                  HomeMessage(
                    AppLocalizations.of(context)!.commonDidNotLoad,
                    retry: retry,
                    retryInk: false,
                  ),
                if (showWait)
                  HomeMessage(AppLocalizations.of(context)!.commonLoading),
              ],
            ),
          );
        }

        return Padding(
          padding: EdgeInsets.only(top: at.weekTop),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: titleLeft),
              SizedBox(width: at.weekTitleWidth, child: title),
              SizedBox(width: at.weekTitleGap),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: at.weekWallTop),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (items.isNotEmpty)
                        _weekWall(items, pageWidth - wallLeft - at.squareInset),
                      if (retry != null)
                        HomeMessage(
                          AppLocalizations.of(context)!.commonDidNotLoad,
                          retry: retry,
                          retryInk: false,
                        ),
                      if (showWait)
                        HomeMessage(
                            AppLocalizations.of(context)!.commonLoading),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<_HomeWeekItem> _railsFor(
    List<HomeRail> rails,
    PromotionEntityType type,
    KubusEntityKind kind,
    String kindLabel,
    Future<void> Function(HomeRailItem) open, {
    required int already,
  }) {
    final result = <_HomeWeekItem>[];
    for (final rail in rails) {
      if (rail.entityType != type) continue;
      for (final item in rail.items) {
        if (result.length + already >= 3) break;
        final fact = _railFact(item, type);
        if (fact == null) continue;
        result.add(_HomeWeekItem(
          id: '${type.apiValue}:${item.id}',
          kind: kind,
          kindLabel: kindLabel,
          title: item.title,
          fact: fact,
          imageUrl: item.imageUrl,
          fallbackKind: type == PromotionEntityType.exhibition
              ? ProgrammeCoverKind.exhibition
              : null,
          institutionFallback: type == PromotionEntityType.institution,
          open: () => open(item),
        ));
      }
    }
    return result;
  }

  String? _railFact(HomeRailItem item, PromotionEntityType type) {
    String? value(Iterable<String> keys) {
      for (final key in keys) {
        final text = item.raw[key]?.toString().trim();
        if (text != null && text.isNotEmpty) return text;
      }
      return null;
    }

    final stored = item.subtitle?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    if (type == PromotionEntityType.institution) {
      return value(const <String>[
        'openingHoursText',
        'opening_hours_text',
        'city',
        'locationName',
        'location_name',
      ]);
    }
    return value(const <String>['city', 'locationName', 'location_name']);
  }

  _HomeWeekItem _eventItem(
    BuildContext context,
    KubusEvent event,
    ValueChanged<KubusEvent> open,
  ) {
    final date = event.startSchedule?.value;
    final dateFact = date == null
        ? null
        : MaterialLocalizations.of(context).formatMediumDate(date);
    String? place;
    for (final candidate in [event.locationName, event.city]) {
      final value = candidate?.trim() ?? '';
      if (value.isNotEmpty) {
        place = value;
        break;
      }
    }
    return _HomeWeekItem(
      id: 'event:${event.id}',
      kind: KubusEntityKind.event,
      kindLabel: AppLocalizations.of(context)!.mapMarkerSubjectTypeEvent,
      title: event.title,
      fact: [if (dateFact != null) dateFact, if (place != null) place]
          .join(' · '),
      imageUrl: event.coverUrl,
      fallbackKind: ProgrammeCoverKind.event,
      open: () => open(event),
    );
  }

  Widget _weekWall(
    List<_HomeWeekItem> items,
    double width, {
    int columns = 3,
  }) {
    return SizedBox(
      width: width,
      child: ArtworkWall(
        key: const Key('desktop-home-week-wall'),
        maxColumns: columns,
        tileRatio: 1.25,
        step: KubusSpace.s34,
        items: [
          for (final item in items)
            ArtworkWallItem(
              id: item.id,
              title: item.title,
              contentBuilder: (context, tileWidth) =>
                  _HomeWeekTile(item: item, width: tileWidth),
            ),
        ],
      ),
    );
  }
}

@immutable
class _HomeWeekItem {
  const _HomeWeekItem({
    required this.id,
    required this.kind,
    required this.kindLabel,
    required this.title,
    required this.fact,
    required this.open,
    this.imageUrl,
    this.fallbackKind,
    this.institutionFallback = false,
  });

  final String id;
  final KubusEntityKind kind;
  final String kindLabel;
  final String title;
  final String fact;
  final String? imageUrl;
  final ProgrammeCoverKind? fallbackKind;
  final bool institutionFallback;
  final VoidCallback open;
}

class _HomeWeekTile extends StatelessWidget {
  const _HomeWeekTile({required this.item, required this.width});

  final _HomeWeekItem item;
  final double width;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final mediaHeight = width / 1.25;
    Widget image;
    if (item.fallbackKind case final fallback?) {
      image = HomePhoto(
        item.imageUrl,
        recordId: item.id,
        programme: fallback,
      );
    } else if (item.institutionFallback) {
      image = HomePhoto(
        item.imageUrl,
        recordId: item.id,
        glyph: KubusGlyph.institution,
      );
    } else {
      image = HomePhoto(item.imageUrl, recordId: item.id);
    }
    return KubusPressable(
      label: '${item.kindLabel}, ${item.title}, ${item.fact}',
      onPressed: item.open,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: width, height: mediaHeight, child: image),
            const SizedBox(height: KubusSpace.s13),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                KubusKindSquare(kind: item.kind),
                const SizedBox(width: KubusSpace.s8),
                Expanded(
                  child: Text(
                    item.kindLabel,
                    style: type.smallStrong,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: KubusSpace.s8),
            KubusFamilyBrandText(
              item.title,
              style: type.rowTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: KubusSpace.s8),
            KubusFamilyBrandText(
              item.fact,
              style: type.small,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
