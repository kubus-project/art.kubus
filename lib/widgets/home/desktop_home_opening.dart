import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../models/promotion.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../profile/profile_opening_geometry.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_cube.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_kind_square.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_square_title.dart';
import '../common/programme_cover_fallback.dart';
import '../common/programme_detail_head.dart';
import '../navigation/kubus_family_header.dart';
import 'home_parts.dart';
import 'home_programme.dart';
import 'home_stories.dart';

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
  });

  final String id;
  final String title;
  final String kindLabel;
  final String? place;
  final String? maker;
  final int? year;
  final String? imageUrl;
  final VoidCallback onOpen;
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
    required this.onSignIn,
    this.onAccount,
    this.name,
    this.role,
    this.unread = 0,
    this.guest = false,
    this.lead,
    this.leadLoading = false,
    this.leadFailed = false,
    this.retryLead,
    this.week,
  });

  final String greeting;
  final String? name;
  final String? role;
  final int unread;
  final List<KubusCubeItem> actions;
  final bool guest;
  final HomeDesktopLead? lead;
  final bool leadLoading;
  final bool leadFailed;
  final VoidCallback? retryLead;
  final VoidCallback onSearch;
  final VoidCallback onSignIn;
  final VoidCallback? onAccount;
  final HomeDesktopWeek? week;

  @override
  State<DesktopHomeOpening> createState() => _DesktopHomeOpeningState();
}

class _DesktopHomeOpeningState extends State<DesktopHomeOpening> {
  List<KubusEvent> _lastEvents = const <KubusEvent>[];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = math.min(constraints.maxWidth, 1440.0).toDouble();
          final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
          if (width < 1200 || largeText) return _reflow(context, width);
          return _wide(context, width);
        },
      );

  Widget _leadPicture(BuildContext context, double width, double height) {
    final lead = widget.lead;
    final fallback = lead == null
        ? const SizedBox.expand()
        : ArtworkWallDrawing(recordId: lead.id, width: width, height: height);
    final photo = lead == null ||
            MediaUrlResolver.resolveDisplayUrl(lead.imageUrl) == null
        ? fallback
        : KubusCachedImage(
            key: const Key('desktop-home-lead-photo-image'),
            imageUrl: lead.imageUrl,
            fit: BoxFit.contain,
            width: width,
            height: height,
            decodeToDisplaySize: true,
            excludeFromSemantics: true,
            placeholderBuilder: (_) => fallback,
            errorBuilder: (_, __, ___) => fallback,
          );
    return Semantics(
      key: const Key('desktop-home-lead-photo'),
      image: lead != null,
      label: lead?.title,
      child: SizedBox(width: width, height: height, child: photo),
    );
  }

  Widget _search(BuildContext context, double width, {double scale = 1}) {
    final l = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return KubusPressable(
      key: const Key('desktop-home-search-field'),
      label: l.homeBoardSearch,
      tooltip: l.homeBoardSearch,
      onPressed: widget.onSearch,
      child: KubusOffsetBlock(
        depth: KubusOffsetBlock.desktopDepth * scale,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.ground,
            border: Border.all(color: colors.ink, width: 2 * scale),
          ),
          child: SizedBox(
            width: width,
            height: 55 * scale,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 21 * scale),
              child: Row(
                children: [
                  KubusIcon(KubusGlyph.search, size: 20 * scale),
                  SizedBox(width: 13 * scale),
                  Expanded(
                    child: KubusFamilyBrandText(
                      l.homeBoardSearch,
                      style: type.body.copyWith(fontSize: 17 * scale),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

  Widget _greeting(BuildContext context, {double scale = 1}) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final name = widget.name?.trim() ?? '';
    final greeting = name.isEmpty
        ? widget.greeting
        : l.homeBoardGreeting(widget.greeting, name);
    final fact = widget.unread > 0
        ? l.homeBoardUnread(widget.unread)
        : widget.role?.trim();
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
            fontSize: 21 * scale,
            height: 25 / 21,
            fontWeight: FontWeight.w700,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (fact != null && fact.isNotEmpty) ...[
          SizedBox(height: 3 * scale),
          Text(
            fact,
            key: const Key('desktop-home-greeting-fact'),
            style: type.small.copyWith(fontSize: 13 * scale, height: 18 / 13),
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

  Widget _actions(BuildContext context, {double scale = 1}) {
    final l = AppLocalizations.of(context)!;
    if (widget.guest) {
      return HomeLink(l.commonSignIn, widget.onSignIn);
    }
    final actions = widget.actions.take(2).toList(growable: false);
    return SizedBox(
      height: 103 * scale,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (index, action) in actions.indexed)
            Positioned(
              left: index == 0 ? 0 : 96 * scale,
              top: index == 0 ? 0 : 55.4 * scale,
              child: KubusCube(
                item: action,
                width: 48 * scale,
                slant: KubusSlant.falling,
              ),
            ),
        ],
      ),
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
      if (widget.leadFailed) {
        return HomeMessage(
          l.commonDidNotLoad,
          retry: widget.retryLead,
          retryInk: false,
        );
      }
      return const SizedBox.shrink();
    }

    final place = lead.place?.trim() ?? '';
    final attribution = [
      if (lead.maker?.trim().isNotEmpty == true) lead.maker!.trim(),
      if (lead.year != null) lead.year.toString(),
    ].join(' · ');
    final kindLine = [lead.kindLabel.trim(), if (place.isNotEmpty) place]
        .where((part) => part.isNotEmpty)
        .join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.leadFailed) ...[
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
            const KubusKindSquare(kind: KubusEntityKind.artwork),
            const SizedBox(width: KubusSpace.s8),
            Expanded(
              child: Text(
                kindLine,
                style: type.small,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s8),
        ProgrammeRecordName(
          lead.title,
          desktop: true,
          size: 44,
          semanticsKey: const Key('desktop-home-lead-title'),
        ),
        if (attribution.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(
            attribution,
            key: const Key('desktop-home-lead-maker-year'),
            style: type.small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        if (wide) const Spacer() else const SizedBox(height: KubusSpace.s34),
        SizedBox(
          key: const Key('desktop-home-take-a-look'),
          width: wide
              ? 234.0
              : math.min(234.0, MediaQuery.sizeOf(context).width).toDouble(),
          height: 55,
          child: HomeLink(
            l.homeBoardTakeALook,
            lead.onOpen,
            ink: true,
          ),
        ),
      ],
    );
  }

  Widget _wide(BuildContext context, double width) {
    final geometry = ProfileOpeningGeometry.desktop(
      width: width,
      coverRatio: 899 / 599,
    );
    final pageScale = geometry.coverWidth / ProfileOpeningGeometry.masterWidth;
    final photoWidth = geometry.coverWidth;
    final photoHeight = geometry.coverHeight;
    final rightLeft = geometry.personLeft;
    final rightWidth = width - rightLeft - 48 * pageScale;
    final actions = widget.actions.take(2).toList(growable: false);
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 604 * pageScale,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: _leadPicture(context, photoWidth, photoHeight),
                  ),
                  Positioned(
                    left: 40 * pageScale,
                    top: 40 * pageScale,
                    child: KubusFamilySquare(
                      squareSize: Size.square(48 * pageScale),
                    ),
                  ),
                  Positioned(
                    left: rightLeft,
                    top: 34 * pageScale,
                    child: _search(context, rightWidth, scale: pageScale),
                  ),
                  Positioned(
                    left: rightLeft,
                    right: 48 * pageScale,
                    top: 144 * pageScale,
                    child: _greeting(context, scale: pageScale),
                  ),
                  if (widget.guest)
                    Positioned(
                      left: rightLeft,
                      top: 212 * pageScale,
                      child: _actions(context, scale: pageScale),
                    )
                  else
                    for (final (index, action) in actions.indexed)
                      Positioned(
                        left: rightLeft + (index == 0 ? 0 : 96 * pageScale),
                        top: (index == 0 ? 212 : 267.4) * pageScale,
                        child: KubusCube(
                          item: action,
                          width: 48 * pageScale,
                          slant: KubusSlant.falling,
                        ),
                      ),
                  Positioned(
                    left: rightLeft,
                    right: 48 * pageScale,
                    top: 356 * pageScale,
                    bottom: 0,
                    child: _leadDetails(context, wide: true),
                  ),
                ],
              ),
            ),
            _week(context, pageWidth: width, scale: pageScale),
          ],
        ),
      ),
    );
  }

  Widget _reflow(BuildContext context, double width) {
    final photoHeight = width * 599 / 899;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: photoHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: _leadPicture(context, width, photoHeight)),
              const Positioned(
                left: 40,
                top: 40,
                child: KubusFamilySquare(squareSize: Size.square(48)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(40, 21, 40, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _search(context, math.max(0.0, width - 80).toDouble()),
              const SizedBox(height: 34),
              _greeting(context),
              const SizedBox(height: 21),
              if (widget.guest)
                _actions(context)
              else if (widget.actions.isNotEmpty)
                Wrap(
                  spacing: 48,
                  runSpacing: 21,
                  children: widget.actions.take(2).map((action) {
                    return KubusCube(item: action, width: 48);
                  }).toList(growable: false),
                ),
              const SizedBox(height: 34),
              _leadDetails(context, wide: false),
            ],
          ),
        ),
        _week(context, pageWidth: width, scale: 1, reflow: true),
      ],
    );
  }

  Widget _week(
    BuildContext context, {
    required double pageWidth,
    required double scale,
    bool reflow = false,
  }) {
    final week = widget.week;
    if (week == null) return const SizedBox.shrink();
    return FutureBuilder<HomeEventsPage>(
      future: week.events,
      builder: (context, snapshot) {
        final hasNewRows = snapshot.hasData;
        if (hasNewRows) _lastEvents = snapshot.data!.rows;
        final eventRows = snapshot.data?.rows ?? _lastEvents;
        final now = DateTime.now();
        final events = homeEventsFor(eventRows, HomeGroup.week, now);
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
        if (items.isEmpty && !eventFailed && !showWait && !railFailed) {
          return const SizedBox.shrink();
        }

        final title = KubusSquareTitle(
          title: '${AppLocalizations.of(context)!.homeDesktopWeek}.',
          slant: KubusSlant.falling,
          maxWidth: 254 * scale,
          contentGap: 0,
          gutter: 0,
          key: const Key('desktop-home-week-title'),
        );
        final VoidCallback? retry;
        if (eventFailed && week.railsFailed && week.onRetryRails != null) {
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
        if (reflow) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(40, 34, 40, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                if (items.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _weekWall(items, pageWidth - 80, 1, oneColumn: true),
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
          padding: EdgeInsets.only(top: 36 * scale),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 144 * scale),
              SizedBox(width: 254 * scale, child: title),
              SizedBox(width: 21 * scale),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 14 * scale),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (items.isNotEmpty)
                        _weekWall(items, pageWidth - 459 * scale, scale),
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
    double width,
    double scale, {
    bool oneColumn = false,
  }) {
    return SizedBox(
      width: width,
      child: ArtworkWall(
        key: const Key('desktop-home-week-wall'),
        maxColumns: oneColumn ? 1 : 3,
        tileRatio: 1.25,
        step: 34 * scale,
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
