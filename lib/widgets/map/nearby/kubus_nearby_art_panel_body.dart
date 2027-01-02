import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../features/map/nearby/nearby_art_controller.dart';
import '../../../features/map/filters/map_filter_state.dart';
import '../../../features/map/nearby/nearby_results.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/public_venue_projection.dart';
import '../../../utils/app_color_utils.dart';
import '../../../utils/kubus_date_format.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_distance_format.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/programme_source_credit.dart';
import '../../common/kubus_offset_block.dart';
import '../map_family_chrome.dart';
import '../map_result_rows.dart';
import '../filters/kubus_map_marker_layer_chips.dart';
import '../../../utils/avatar_media.dart';
import '../map_record_drawing.dart';
import 'kubus_nearby_art_panel_header.dart';
import 'kubus_nearby_art_panel_items.dart';
import '../../../features/map/shared/map_marker_read.dart';
import 'kubus_nearby_art_panel_states.dart';
import 'kubus_nearby_art_panel_types.dart';

class KubusNearbyArtPanelBody extends StatelessWidget {
  const KubusNearbyArtPanelBody({
    super.key,
    required this.controller,
    required this.layout,
    required this.artworks,
    this.allArtworks,
    required this.markers,
    required this.basePosition,
    required this.markerRead,
    this.countKnown,
    this.displayCount,
    this.resultsLoading,
    required this.onRetry,
    required this.location,
    required this.viewportScope,
    required this.radiusKm,
    required this.titleKey,
    required this.headerMeasurementKey,
    required this.expandedHeaderKey,
    required this.firstRowKey,
    required this.collapsedHeight,
    required this.discoveryProgress,
    required this.sort,
    required this.useGrid,
    required this.accentColor,
    required this.onClose,
    required this.onRadiusTap,
    required this.onExpand,
    this.nearbyPeekFocusNode,
    required this.scrollController,
    required this.onSortChanged,
    required this.onToggleGrid,
    this.programmeVenues = const <PublicVenueProjection>[],
    required this.filterState,
    required this.searchQuery,
  });

  final NearbyArtController controller;
  final KubusNearbyArtPanelLayout layout;
  final List<Artwork> artworks;
  final List<Artwork>? allArtworks;
  final List<ArtMarker> markers;
  final LatLng? basePosition;
  final MapMarkerRead markerRead;
  final bool? countKnown;
  final int? displayCount;
  final bool? resultsLoading;
  final VoidCallback? onRetry;
  final MapLocationProblem? location;
  final bool viewportScope;
  final double radiusKm;
  final Key? titleKey;
  final Key? headerMeasurementKey;
  final Key? expandedHeaderKey;
  final Key? firstRowKey;
  final double? collapsedHeight;
  final double? discoveryProgress;
  final KubusNearbyArtSort sort;
  final bool useGrid;
  final Color accentColor;
  final VoidCallback? onClose;
  final VoidCallback? onRadiusTap;
  final VoidCallback? onExpand;
  final FocusNode? nearbyPeekFocusNode;
  final ScrollController scrollController;
  final ValueChanged<KubusNearbyArtSort> onSortChanged;
  final VoidCallback onToggleGrid;
  final List<PublicVenueProjection> programmeVenues;
  final KubusMapFilterState filterState;
  final String searchQuery;

  /// Works, programme and places in the chosen order. A row without a value
  /// for that order (a place or a programme by views, a programme by date)
  /// follows the rows that have one, by distance.
  List<_NearRow> _ordered(
    List<_NearRow> rows, {
    KubusNearbyArtSort? by,
  }) {
    final orderBy = by ?? sort;
    final indexed = rows.indexed.toList();
    int byDistance(_NearRow a, _NearRow b) =>
        (a.metres ?? 0).compareTo(b.metres ?? 0);
    int compare(_NearRow a, _NearRow b) {
      switch (orderBy) {
        case KubusNearbyArtSort.nearest:
          return byDistance(a, b);
        case KubusNearbyArtSort.newest:
          final (first, second) = (a.date, b.date);
          if (first != null && second != null) return second.compareTo(first);
          if (first != null) return -1;
          if (second != null) return 1;
          return byDistance(a, b);
        case KubusNearbyArtSort.popular:
          final (first, second) = (a.work, b.work);
          if (first == null || second == null) {
            if (first != null) return -1;
            if (second != null) return 1;
            return byDistance(a, b);
          }
          if (first.reportedViewsCount == null) {
            return second.reportedViewsCount == null
                ? first.id.compareTo(second.id)
                : 1;
          }
          if (second.reportedViewsCount == null) return -1;
          return second.viewsCount.compareTo(first.viewsCount);
      }
    }

    indexed.sort((a, b) {
      final order = compare(a.$2, b.$2);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
    return [for (final entry in indexed) entry.$2];
  }

  Color _subjectColorFor(
    BuildContext context,
    Artwork artwork,
    ArtMarker? marker,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);

    if (marker != null) {
      return AppColorUtils.markerSubjectColor(
        markerType: marker.displayType.name,
        metadata: marker.displayType == marker.type ? marker.metadata : null,
        scheme: scheme,
        roles: roles,
      );
    }

    return AppColorUtils.markerSubjectColor(
      markerType: ArtMarkerType.artwork.name,
      metadata: <String, dynamic>{
        if (artwork.metadata != null) ...artwork.metadata!,
        'subjectCategory': artwork.category,
      },
      scheme: scheme,
      roles: roles,
    );
  }

  Future<void> _handlePrimaryTap(Artwork artwork, LatLng fallback) async {
    await controller.handleArtworkTap(
      artwork: artwork,
      markers: markers,
      fallbackPosition: fallback,
      minZoom: 15.0,
      compositionYOffsetPx:
          layout == KubusNearbyArtPanelLayout.mobileBottomSheet ? 0.0 : null,
    );
  }

  /// A place on the map that no work and no programme row stands for.
  Widget _placeRow(BuildContext context, ArtMarker place,
      {required bool isMobile}) {
    final l10n = AppLocalizations.of(context)!;
    return MapResultRow(
      key: ValueKey<String>('nearby-place-${place.id}'),
      title: place.name,
      detail: mapMarkerKindLabel(l10n, place.displayType),
      color: AppColorUtils.markerSubjectColor(
        markerType: place.displayType.name,
        metadata: place.displayType == place.type ? place.metadata : null,
        scheme: Theme.of(context).colorScheme,
        roles: KubusColorRoles.of(context),
      ),
      distance: basePosition == null
          ? null
          : formatDistanceMeters(
              l10n,
              controller.distanceMeters(
                  from: basePosition!, to: place.position),
            ),
      cover: place.type == ArtMarkerType.institution
          ? AvatarMedia.managerPicture(place.metadata ?? const {})
          : null,
      placeholder: MapRecordDrawing(
          type: place.type, recordId: place.subjectId ?? place.id),
      onTap: () => controller.handlePlaceTap(place,
          compositionYOffsetPx: isMobile ? 0 : null),
    );
  }

  String _distanceText(BuildContext context, Artwork artwork) =>
      basePosition == null
          ? ''
          : formatDistanceMeters(
              AppLocalizations.of(context)!,
              controller.distanceMeters(
                  from: basePosition!, to: artwork.position),
            );

  Widget _row(BuildContext context, _NearRow row,
      {required List<ArtMarker> markers, required bool isMobile}) {
    final place = row.place;
    if (place != null) return _placeRow(context, place, isMobile: isMobile);
    final artwork = row.work;
    if (artwork == null) {
      return _ProgrammeRow(
        venue: row.venue!,
        item: row.item!,
        distanceMeters: row.metres,
        onTap: (venue, item) => controller.handleProgrammeTap(
          venue: venue,
          item: item,
          markers: markers,
          compositionYOffsetPx: isMobile ? 0 : null,
        ),
      );
    }
    final marker = controller.findMarkerForArtwork(artwork, markers);
    return KubusNearbyArtArtworkListItem(
      key: ValueKey<String>('nearby-art-${artwork.id}'),
      artwork: artwork,
      distanceText: _distanceText(context, artwork),
      accentColor: _subjectColorFor(context, artwork, marker),
      onTap: () => _handlePrimaryTap(artwork, artwork.position),
    );
  }

  /// One sliver per run: in the grid view neighbouring works share a grid,
  /// every other row keeps its own full width, and the order stays.
  List<Widget> _sections(BuildContext context, List<_NearRow> rows,
      {required List<ArtMarker> markers,
      required bool isMobile,
      required bool showGrid}) {
    final runs = <List<_NearRow>>[];
    bool cell(_NearRow row) => showGrid && row.work != null;
    for (final row in rows) {
      if (runs.isEmpty || cell(runs.last.first) != cell(row)) runs.add([]);
      runs.last.add(row);
    }
    return [
      for (final (index, run) in runs.indexed)
        if (cell(run.first))
          SliverPadding(
            padding: EdgeInsets.fromLTRB(KubusSpace.s21, 0, KubusSpace.s21,
                index == runs.length - 1 ? 0 : KubusSpace.s13),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate((context, index) {
                final artwork = run[index].work!;
                final marker =
                    controller.findMarkerForArtwork(artwork, markers);
                final item = KubusNearbyArtArtworkGridItem(
                  key: ValueKey<String>('nearby-art-${artwork.id}'),
                  artwork: artwork,
                  distanceText: _distanceText(context, artwork),
                  accentColor: _subjectColorFor(context, artwork, marker),
                  onTap: () => _handlePrimaryTap(artwork, artwork.position),
                );
                return identical(run[index], rows.first) && firstRowKey != null
                    ? SizeChangedLayoutNotifier(
                        child: KeyedSubtree(key: firstRowKey, child: item))
                    : item;
              }, childCount: run.length),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                mainAxisExtent:
                    // The picture and its gaps, then five lines of words: the
                    // kind, the name on two, the maker, the distance.
                    138 + MediaQuery.textScalerOf(context).scale(114),
                crossAxisCount: 2,
                mainAxisSpacing: KubusSpace.s13,
                crossAxisSpacing: KubusSpace.s13,
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
                21, 0, 21, index == runs.length - 1 ? 21 : 13),
            sliver: SliverList.separated(
              itemCount: run.length,
              separatorBuilder: (_, __) => const SizedBox(height: 13),
              itemBuilder: (context, index) {
                final row = run[index];
                final item =
                    _row(context, row, markers: markers, isMobile: isMobile);
                return identical(row, rows.first) && firstRowKey != null
                    ? SizeChangedLayoutNotifier(
                        child: KeyedSubtree(key: firstRowKey, child: item))
                    : item;
              },
            ),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = layout == KubusNearbyArtPanelLayout.mobileBottomSheet;
    // The world view draws counted groups: no record and no count is listed.
    final withheld = markerRead == MapMarkerRead.overview ||
        markerRead == MapMarkerRead.noLocation;
    final works = withheld ? const <Artwork>[] : artworks;
    final viewMarkers = withheld ? const <ArtMarker>[] : markers;
    final results = nearbyResults(
      artworks: works,
      allArtworks: allArtworks ?? artworks,
      markers: viewMarkers,
      programmeVenues:
          withheld ? const <PublicVenueProjection>[] : programmeVenues,
      filterState: filterState,
      searchQuery: searchQuery,
      basePosition: basePosition,
    );
    final visibleProgrammeVenues = results.venues;
    final base = basePosition;
    double? metres(LatLng to) =>
        base == null ? null : controller.distanceMeters(from: base, to: to);
    final unsortedRows = <_NearRow>[
      for (final artwork in works)
        _NearRow(
            work: artwork,
            metres: metres(artwork.position),
            date: artwork.hasCreatedAt ? artwork.createdAt : null),
      for (final venue in visibleProgrammeVenues)
        for (final item in venue.items)
          _NearRow(
              venue: venue,
              item: item,
              metres: metres(LatLng(venue.latitude, venue.longitude)),
              date: item.startsAt ?? item.startsOn),
      for (final place in results.places)
        _NearRow(
            place: place,
            metres: metres(place.position),
            date: place.createdAt),
    ];
    bool sameOrder(List<_NearRow> first, List<_NearRow> second) {
      if (first.length != second.length) return false;
      for (var index = 0; index < first.length; index++) {
        if (!identical(first[index], second[index])) return false;
      }
      return true;
    }

    final nearestRows = _ordered(unsortedRows, by: KubusNearbyArtSort.nearest);
    final availableSorts = <KubusNearbyArtSort>[KubusNearbyArtSort.nearest];
    for (final candidate in <KubusNearbyArtSort>[
      KubusNearbyArtSort.newest,
      KubusNearbyArtSort.popular,
    ]) {
      if (unsortedRows.length > 1 &&
          !sameOrder(nearestRows, _ordered(unsortedRows, by: candidate))) {
        availableSorts.add(candidate);
      }
    }
    final effectiveSort =
        availableSorts.contains(sort) ? sort : KubusNearbyArtSort.nearest;
    final rows = _ordered(unsortedRows, by: effectiveSort);
    final showGrid = works.length > 1;
    final effectiveGrid = useGrid && showGrid;
    final knownCount = countKnown ??
        (results.count > 0 || isMobile && markerRead == MapMarkerRead.done);
    final shownCount = displayCount ?? results.count;
    final loading = (resultsLoading ?? markerRead == MapMarkerRead.reading) &&
        markerRead != MapMarkerRead.failed &&
        markerRead != MapMarkerRead.overview &&
        markerRead != MapMarkerRead.noLocation;

    return LayoutBuilder(builder: (context, box) {
      final peek = isMobile &&
          onExpand != null &&
          box.maxHeight <=
              math.max(MediaQuery.textScalerOf(context).scale(64),
                      collapsedHeight ?? 0) +
                  12;
      // With nothing in it the desktop panel ends under its words.
      final fit = !isMobile &&
          !loading &&
          markerRead == MapMarkerRead.done &&
          results.count == 0;
      final panel = Stack(clipBehavior: Clip.none, children: [
// Keep the collapsed measurement valid when the viewport changes mid-drag.
        if (!peek &&
            isMobile &&
            onExpand != null &&
            headerMeasurementKey != null)
          Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Offstage(
                  child: ExcludeFocus(
                      excluding: true,
                      child: ExcludeSemantics(
                          child: SizeChangedLayoutNotifier(
                              child: MapNearbyPeek(
                                  key: headerMeasurementKey,
                                  count: shownCount,
                                  countKnown: knownCount,
                                  loading: loading,
                                  read: markerRead,
                                  retry: onRetry,
                                  expand: onExpand!)))))),
        if (!peek)
          const Positioned.fill(
              child: KubusOffsetBlock(child: SizedBox.expand())),
        CustomScrollView(
            key: const ValueKey('map.nearby.scroll'),
            shrinkWrap: fit,
            clipBehavior: peek ? Clip.none : Clip.hardEdge,
            physics: const AlwaysScrollableScrollPhysics(),
            controller: scrollController,
            slivers: [
              if (peek)
                SliverToBoxAdapter(
                    child: SizeChangedLayoutNotifier(
                        child: MapNearbyPeek(
                            key: headerMeasurementKey,
                            count: shownCount,
                            countKnown: knownCount,
                            loading: loading,
                            read: markerRead,
                            retry: onRetry,
                            expand: onExpand!,
                            titleKey: titleKey,
                            focusNode: nearbyPeekFocusNode)))
              else ...[
                SliverToBoxAdapter(
                  child: SizeChangedLayoutNotifier(
                    child: KubusNearbyArtPanelHeader(
                      layout: layout,
                      titleKey: titleKey,
                      measurementKey: onExpand == null
                          ? headerMeasurementKey
                          : expandedHeaderKey,
                      artworkCount: shownCount,
                      // No "0" while the read has not said so. On the desktop
                      // the empty state says it once (R59/8).
                      countKnown: knownCount,
                      // Discovery applies only to artworks, never event rows.
                      discoveryProgress:
                          !withheld && visibleProgrammeVenues.isEmpty
                              ? discoveryProgress
                              : null,
                      viewportScope: viewportScope,
                      radiusKm: radiusKm,
                      useGrid: effectiveGrid,
                      showGrid: showGrid,
                      availableSorts: availableSorts,
                      sort: effectiveSort,
                      accentColor: accentColor,
                      onClose: onClose,
                      onRadiusTap: onRadiusTap,
                      onExpand: onExpand,
                      collapseFocusNode: nearbyPeekFocusNode,
                      onToggleGrid: onToggleGrid,
                      onSortChanged: onSortChanged,
                      showTools: markerRead != MapMarkerRead.noLocation &&
                          !(markerRead == MapMarkerRead.failed &&
                              results.count == 0),
                    ),
                  ),
                ),
                // A reload with rows already on screen keeps them: a viewport change
                // reloads artworks, and replacing the rows would unmount the focused
                // row (keyboard focus then cannot return to the card's opener).
                if (fit)
                  SliverToBoxAdapter(
                      child: KubusNearbyArtEmptyState(
                          viewportScope: viewportScope))
                else if (results.count == 0)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: loading
                        ? const KubusNearbyArtLoadingState()
                        : switch (markerRead) {
                            MapMarkerRead.reading =>
                              const KubusNearbyArtLoadingState(),
                            MapMarkerRead.failed =>
                              KubusNearbyArtFailedState(retry: onRetry),
                            MapMarkerRead.overview =>
                              const KubusNearbyArtOverviewState(),
                            MapMarkerRead.noLocation =>
                              KubusNearbyArtNoLocationState(problem: location),
                            MapMarkerRead.done => KubusNearbyArtEmptyState(
                                viewportScope: viewportScope),
                          },
                  )
                else ...[
                  if (loading)
                    const SliverToBoxAdapter(
                        child: KubusNearbyArtLoadingState()),
                  if (markerRead == MapMarkerRead.failed)
                    SliverToBoxAdapter(
                        child: KubusNearbyArtFailedState(retry: onRetry)),
                  ..._sections(context, rows,
                      markers: viewMarkers,
                      isMobile: isMobile,
                      showGrid: effectiveGrid),
                ],
                if (isMobile)
                  // The sheet already stands above the island.
                  const SliverToBoxAdapter(
                      child: SizedBox(height: KubusSpacing.xl)),
              ]
            ]),
      ]);
      return panel;
    });
  }
}

class _NearRow {
  const _NearRow(
      {this.work, this.venue, this.item, this.place, this.metres, this.date});

  final Artwork? work;
  final PublicVenueProjection? venue;
  final PublicVenueItemProjection? item;
  final ArtMarker? place;
  final double? metres;
  final DateTime? date;
}

class _ProgrammeRow extends StatelessWidget {
  const _ProgrammeRow({
    required this.venue,
    required this.item,
    required this.distanceMeters,
    required this.onTap,
  });
  final PublicVenueProjection venue;
  final PublicVenueItemProjection item;
  final double? distanceMeters;
  final Future<void> Function(PublicVenueProjection, PublicVenueItemProjection)
      onTap;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final kind = item.type == 'exhibition'
        ? l10n.mapMarkerSubjectTypeExhibition
        : l10n.mapMarkerLayerEvent;
    final detail = '$kind \u00b7 ${venue.name}';
    final date = KubusDateFormat.range(
      item.startsAt ?? item.startsOn,
      item.endsAt ?? item.endsOn,
      locale: l10n.localeName,
    );
    final distance = distanceMeters == null
        ? null
        : formatDistanceMeters(l10n, distanceMeters!);

    final row = MapResultRow(
      title: item.title,
      // Spoken with the row: the byline below is only its drawing.
      detail: [detail, if (date != null) date].join(', '),
      color: AppColorUtils.markerSubjectColor(
        markerType: item.type,
        metadata: null,
        scheme: Theme.of(context).colorScheme,
        roles: KubusColorRoles.of(context),
      ),
      distance: distance == null || distance.isEmpty ? null : distance,
      placeholder: MapRecordDrawing(
        type: ArtMarkerType.event,
        exhibition: item.type == 'exhibition',
        recordId: item.id,
      ),
      byline: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            detail,
            style: type.small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (date != null) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(date, style: type.small),
          ],
        ],
      ),
      onTap: () => onTap(venue, item),
    );
    if (!ProgrammeSourceCredit.hasContent(item.sourceAttribution)) return row;
    // The source is a link of its own, under the words of the row.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 77 + KubusSpace.s13),
          child: ProgrammeSourceCredit(credit: item.sourceAttribution),
        ),
      ],
    );
  }
}
