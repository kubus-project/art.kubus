import 'dart:convert';
import 'dart:math' as math;
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/utils/app_color_utils.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';
import 'package:art_kubus/widgets/map/map_cluster_stack.dart';
import 'package:art_kubus/widgets/map/map_world_chrome.dart';
import 'package:art_kubus/widgets/map/panels/marker_composer.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
// Standalone visual fixture. No renderer, API initialization or network data.
import 'package:art_kubus/widgets/map/map_desktop_chrome.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart';
import 'package:art_kubus/features/map/shared/map_marker_overlay_viewport_planner.dart';
import 'package:art_kubus/features/map/shared/map_marker_overlay_actions.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/filters/map_constraints.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:art_kubus/widgets/map/controls/kubus_map_primary_controls.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_constraint_strip.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_header.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_types.dart';
import 'package:art_kubus/widgets/map/map_result_rows.dart';
import 'package:art_kubus/widgets/map/navigation/map_route_sheet.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_filter_content.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
part 'map_marker_world_preview.dart';

final args = Uri.base.queryParameters;
final board = int.parse(args['id'] ?? '1');
final map = _buildMapController();
final search = KubusSearchController(
    config: const KubusSearchConfig(scope: KubusSearchScope.map));
final focus = FocusNode();
void noop() {}
void main() {
  if (board == 7 || board == 120) search.commitSelection('Cuk');
  launchPreview();
}

void launchPreview() => runApp(mapBoardApp());
Widget mapBoardApp() => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: Locale(args['lang'] ?? 'en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ThemeData(
        brightness:
            args['theme'] == 'dark' ? Brightness.dark : Brightness.light),
    home: Builder(builder: (context) {
      final colors = KubusFamilyColors.of(context);
      final l = AppLocalizations.of(context)!;
      if (board > 50) return previewDesktop(context);
      return Scaffold(
          backgroundColor: colors.ground,
          body: Stack(children: [
            if (board == 9)
              Positioned.fill(
                  bottom: KubusIslandMetrics.contentClearance(context),
                  child: const SampleMarker())
            else if (board == 10)
              Positioned.fill(child: sampleWorld(context))
            else if (board == 5)
              Positioned(
                  top: 24, left: 21, right: 21, child: routeHeader(context))
            else
              Positioned(
                  top: 24,
                  left: 21,
                  right: 21,
                  child: MapSearchRow(
                      controller: search,
                      focus: focus,
                      filters: 2,
                      open: board == 8,
                      toggle: noop)),
            if (board <= 6)
              Positioned(
                  top: board == 5 ? 120 : 96,
                  right: 21,
                  child: KubusMapPrimaryControls(
                      controller: map,
                      layout: KubusMapPrimaryControlsLayout.mobileRightRail,
                      onCenterOnMe: noop,
                      onCreateMarker: noop,
                      centerOnMeActive: true,
                      showIsometricViewToggle: board != 5,
                      showZoomControls: board != 5,
                      showCreate: board != 5,
                      isometricViewActive: true,
                      onToggleIsometricView: noop,
                      isometricViewTooltip: l.mapIsometricViewDisableTooltip)),
            if (board == 5)
              Positioned(
                  bottom: 111,
                  left: 21,
                  right: 21,
                  child: sampleRoute(context)),
            if (board == 6)
              Positioned(
                  top: 336,
                  bottom: 98,
                  left: 0,
                  right: 0,
                  child: sampleNear(context)),
            if (board == 7 || board == 8)
              Positioned(
                  top: 96,
                  bottom: 98,
                  left: 0,
                  right: 0,
                  child: board == 7
                      ? sampleSearch(context)
                      : KubusOffsetBlock(
                          child: SingleChildScrollView(
                              child: KubusMapFilterContent(
                                  state: KubusMapFilterState.defaults()
                                      .copyWith(nearMeRadiusKm: 1)
                                      .toggleContentLayer(
                                          ArtMarkerType.streetArt)
                                      .toggleContentLayer(
                                          ArtMarkerType.residency)
                                      .toggleContentLayer(ArtMarkerType.other)
                                      .toggleContentLayer(ArtMarkerType.drop)
                                      .withArOnly(true),
                                  resultCount: 14,
                                  onShow: noop,
                                  onChanged: (_) {})))),
            if (board >= 2 && board <= 4)
              Positioned.fill(child: sampleCard(context)),
            if (board == 1) ...[
              Positioned(
                  left: 21,
                  right: 82,
                  top: 96,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MapProximityNotice(
                            cover: ColoredBox(color: colors.photo),
                            name: 'Prometej',
                            meters: 40,
                            view: noop),
                        KubusMapConstraintStrip(constraints: const [
                          KubusMapConstraint.radius(
                              radiusKm: 1, locationPending: false),
                          KubusMapConstraint.arOnly(),
                          KubusMapConstraint.hiddenLayers(
                              [ArtMarkerType.artwork, ArtMarkerType.event])
                        ], onClear: (_) {}, onResetAll: noop)
                      ])),
              Positioned(
                  bottom: KubusIslandMetrics.contentClearance(context),
                  left: 0,
                  right: 0,
                  child: const MapNearbyPeek(count: 12, expand: noop)),
            ],
            Positioned(
                left: 0,
                right: 0,
                bottom: KubusIslandMetrics.bottomGap(context),
                child: Center(
                    child: KubusIsland(
                        semanticLabel: l.mapNearbyArtTitle,
                        entries: [
                          for (final p in KubusPlace.values.take(5))
                            KubusIslandEntry(
                                place: p,
                                label: p.label(l),
                                selected: p == KubusPlace.map,
                                unread: p == KubusPlace.community ? 1 : 0)
                        ],
                        onPressed: (_) {},
                        onOpen: noop))),
          ]));
    }));
Widget previewDesktop(BuildContext context) {
  final l = AppLocalizations.of(context)!;
  final frame = MapDesktopFrame(MediaQuery.sizeOf(context).width, 125);
  Widget rail(List<KubusPlace> places, bool selected) => KubusIsland(
          axis: Axis.vertical,
          showName: selected,
          semanticLabel: l.mapNearbyArtTitle,
          onPressed: (_) {},
          onOpen: noop,
          entries: [
            for (final p in places)
              KubusIslandEntry(
                  place: p,
                  label: p.label(l),
                  selected: p == KubusPlace.map,
                  unread: p == KubusPlace.community || p == KubusPlace.invites
                      ? 1
                      : 0)
          ]);
  return Scaffold(
      backgroundColor: KubusFamilyColors.of(context).ground,
      body: Stack(children: [
        if (board == 82)
          Positioned.fill(child: sampleWorld(context, desktop: true)),
        if (board == 113) ...[
          const Positioned(
              left: 134, right: 0, top: 0, bottom: 0, child: SampleMarker()),
          Positioned(
              left: 40,
              top: 40,
              child: KubusOffsetBlock(
                  child: MapSquare(l.commonBack, KubusGlyph.back, noop)))
        ] else
          const Positioned(
              left: 40,
              top: 40,
              child:
                  SizedBox.square(dimension: 48, child: KubusFamilySquare())),
        Positioned(
            left: 40,
            top: 0,
            bottom: 0,
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 21,
                children: [
                  rail(KubusPlace.values.take(5).toList(), true),
                  rail([
                    KubusPlace.notifications,
                    KubusPlace.invites,
                    KubusPlace.saved,
                    KubusPlace.settings,
                    KubusPlace.wallet
                  ], false)
                ])),
        if (board != 113) ...[
          MapDesktopHeader(
              frame: frame,
              controller: search,
              focus: focus,
              filters: 2,
              toggle: noop,
              open: false,
              strip: board == 75 || board == 82
                  ? KubusMapConstraintStrip(constraints: const [
                      KubusMapConstraint.radius(
                          radiusKm: 1, locationPending: false),
                      KubusMapConstraint.arOnly(),
                      KubusMapConstraint.hiddenLayers(
                          [ArtMarkerType.artwork, ArtMarkerType.event])
                    ], onClear: (_) {}, onResetAll: noop)
                  : null),
          if (board != 82)
            Positioned(
                left: frame.left,
                top: 122,
                width: frame.panelWidth,
                bottom: board == 76
                    ? 158
                    : board == 120
                        ? 117
                        : 40,
                child: board == 75
                    ? sampleNear(context, desktop: true)
                    : board == 76
                        ? sampleRoute(context, desktop: true)
                        : sampleSearch(context, desktop: true)),
          if (board == 75)
            Positioned.fill(child: sampleCard(context, desktop: true)),
          Positioned(
              right: 40,
              top: 40,
              child: KubusMapPrimaryControls(
                  controller: map,
                  layout: KubusMapPrimaryControlsLayout.desktopToolbar,
                  onCenterOnMe: noop,
                  onCreateMarker: noop,
                  centerOnMeActive: true,
                  showIsometricViewToggle: true,
                  isometricViewActive: true,
                  onToggleIsometricView: noop)),
          const Positioned(
              right: 40, bottom: 40, child: MapDesktopCredit(open: noop))
        ]
      ]));
}

Widget routeHeader(BuildContext context, {bool desktop = false}) =>
    MapRouteHeader(
        destination: AppLocalizations.of(context)!.localeName.startsWith('sl')
            ? 'Razstava, Cukrarna'
            : 'Group show, Cukrarna',
        close: noop,
        desktop: desktop);
Widget sampleRoute(BuildContext context, {bool desktop = false}) =>
    MapRouteSheet(
        duration: '8 min',
        distance: '600 m',
        arrival: '18:52',
        walkAction: AppLocalizations.of(context)!.mapRouteStart,
        onWalk: noop,
        onExternal: (_) {},
        desktop: desktop,
        details: desktop
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(AppLocalizations.of(context)!.mapRouteOnTheWay,
                    style: KubusFamilyType.of(context).smallStrong),
                for (final (i, step) in (AppLocalizations.of(context)!
                            .localeName
                            .startsWith('sl')
                        ? [
                            'Po Trubarjevi cesti proti vzhodu',
                            'Čez Mesarski most',
                            'Desno na Poljanski nasip',
                            'Cukrarna je na levi'
                          ]
                        : [
                            'Head east on Trubarjeva cesta',
                            "Cross the river at the Butchers’ Bridge",
                            'Turn right onto Poljanski nasip',
                            'Cukrarna is on your left'
                          ])
                    .indexed)
                  Padding(
                      padding: const EdgeInsets.only(top: 21, bottom: 13),
                      child: Row(spacing: 8, children: [
                        Expanded(
                            child: Text(step,
                                style: KubusFamilyType.of(context).body)),
                        if (i < 3)
                          Text('${[200, 120, 280][i]} m',
                              style: KubusFamilyType.of(context).small)
                      ]))
              ])
            : null,
        header: desktop ? routeHeader(context, desktop: true) : null);
Widget sampleSearch(BuildContext context, {bool desktop = false}) {
  final sl = AppLocalizations.of(context)!.localeName.startsWith('sl');
  const point = LatLng(46.0108, 14);
  return MapSearchSheet(
      select: (_) {},
      loading: false,
      onDismiss: noop,
      desktop: desktop,
      location: const LatLng(46, 14),
      results: desktop
          ? [
              KubusSearchResult(
                  label: 'Cukrarna',
                  detail: sl ? 'Galerija · 1.2 km' : 'Gallery · 1.2 km',
                  kind: KubusSearchResultKind.institution),
              KubusSearchResult(
                  label: sl ? 'Zid Cukrarne' : 'Cukrarna wall',
                  detail:
                      sl ? 'Ulična umetnost · 1.3 km' : 'Street art · 1.3 km',
                  kind: KubusSearchResultKind.marker),
              KubusSearchResult(
                  label: sl ? 'Svetlobna študija' : 'Cukrarna, light study',
                  detail: sl ? 'Instalacija · 1.2 km' : 'Installation · 1.2 km',
                  kind: KubusSearchResultKind.artwork),
              KubusSearchResult(
                  label: sl ? 'Ekipa Cukrarne' : 'Cukrarna team',
                  detail: sl ? 'Račun ustanove' : 'Institution account',
                  kind: KubusSearchResultKind.profile),
              KubusSearchResult(
                  label: sl ? 'Odprtje razstave' : 'Group show opening',
                  detail: sl ? 'Cukrarna · pet 12.' : 'Cukrarna · Fri 12',
                  kind: KubusSearchResultKind.event)
            ]
          : [
              KubusSearchResult(
                  label: 'Cukrarna',
                  kind: KubusSearchResultKind.institution,
                  detail: sl
                      ? 'Galerija · Poljanski nasip 40'
                      : 'Gallery · Poljanski nasip 40',
                  position: point),
              KubusSearchResult(
                  label: sl ? 'Svetlobno delo' : 'Cukrarna light piece',
                  kind: KubusSearchResultKind.artwork,
                  detail: sl
                      ? 'Instalacija · Maja Novak'
                      : 'Installation · Maja Novak',
                  position: point),
              KubusSearchResult(
                  label: sl ? 'Prostori poslušanja' : 'Rooms for listening',
                  kind: KubusSearchResultKind.exhibition,
                  detail: sl ? 'Razstava v Cukrarni' : 'Exhibition at Cukrarna',
                  position: point),
              KubusSearchResult(
                  label: sl ? 'Ekipa Cukrarne' : 'Cukrarna team',
                  kind: KubusSearchResultKind.profile,
                  detail: sl ? 'Račun ustanove' : 'Institution account')
            ]);
}

Widget sampleNear(BuildContext context, {bool desktop = false}) {
  final sl = AppLocalizations.of(context)!.localeName.startsWith('sl');
  final c = KubusFamilyColors.of(context);
  return KubusOffsetBlock(
      child: SingleChildScrollView(
          child: Column(children: [
    KubusNearbyArtPanelHeader(
        layout: desktop
            ? KubusNearbyArtPanelLayout.desktopSidePanel
            : KubusNearbyArtPanelLayout.mobileBottomSheet,
        titleKey: null,
        measurementKey: null,
        artworkCount: 8,
        discoveryProgress: .42,
        viewportScope: false,
        radiusKm: 1,
        useGrid: false,
        sort: KubusNearbyArtSort.nearest,
        accentColor: c.active,
        onClose: desktop ? noop : null,
        onRadiusTap: noop,
        onExpand: noop,
        onToggleGrid: noop,
        onSortChanged: (_) {}),
    Padding(
        padding: const EdgeInsets.symmetric(horizontal: 21),
        child: Column(spacing: 13, children: [
          for (final r in [
            if (desktop)
              (
                'Cyanometer',
                sl ? 'Instalacija' : 'Installation',
                '330 m',
                c.kubusMember
              ),
            (
              'Prometej',
              desktop
                  ? (sl ? 'Kip' : 'Sculpture')
                  : sl
                      ? 'Kip · Jakov Brdar'
                      : 'Sculpture · Jakov Brdar',
              '290 m',
              c.kubusMember
            ),
            (
              'Cukrarna',
              desktop
                  ? (sl ? 'Galerija' : 'Gallery')
                  : sl
                      ? 'Galerija · odprto do 18.00'
                      : 'Gallery · open until 18:00',
              '1.2 km',
              KubusColorRoles.of(context).statGreen
            ),
            (
              sl ? 'Razstava' : 'Group show',
              sl ? 'Danes · 19.00' : 'Today · 19:00',
              '600 m',
              c.artMember
            ),
            if (desktop)
              (
                'Emonian Man',
                sl ? 'Ulična umetnost' : 'Street art',
                '180 m',
                c.nodeMember
              )
            else
              (
                'Cyanometer',
                sl ? 'Instalacija' : 'Installation',
                '330 m',
                c.kubusMember
              )
          ])
            MapResultRow(
                title: r.$1,
                detail: r.$2,
                distance: r.$3,
                color: r.$4,
                onTap: noop,
                compact: false)
        ]))
  ])));
}

Widget sampleCard(BuildContext context, {bool desktop = false}) {
  final sl = AppLocalizations.of(context)!.localeName.startsWith('sl');
  final art = board == 2 || board == 75, place = board == 3;
  final title = art
      ? 'Cyanometer'
      : place
          ? 'Cukrarna'
          : sl
              ? 'Razstava'
              : 'Group show';
  final colors = KubusFamilyColors.of(context);
  final kind = art
      ? ArtMarkerType.artwork
      : place
          ? ArtMarkerType.institution
          : ArtMarkerType.event;
  final color = art
      ? colors.kubusMember
      : place
          ? Colors.green
          : colors.artMember;
  final marker = ArtMarker(
      id: 'fixture',
      metadata:
          art ? null : {'likesCount': place ? 52 : 31, 'commentsCount': 4},
      name: title,
      description: art
          ? (sl
              ? 'Steber vsako uro izmeri modrino neba.'
              : 'A column that measures the blue of the sky every hour.')
          : place
              ? (sl
                  ? 'Danes odprto do 18.00. Na ogled je razstava Prostori poslušanja.'
                  : 'Open today until 18:00. Rooms for listening is on now.')
              : (sl
                  ? 'Umetniki bodo razstavo odprli s kratkim sprehodom.'
                  : 'The artists open Rooms for listening with a short walk.'),
      position: const LatLng(46, 14),
      type: kind,
      createdAt: DateTime(2026),
      createdBy: 'sample');
  final card = KubusMarkerOverlayCard(
      marker: marker,
      baseColor: color,
      displayTitle: title,
      canPresentExhibition: art,
      linkedSubjectTypeLabel: art
          ? (sl ? 'Instalacija' : 'Installation')
          : place
              ? (sl ? 'Galerija' : 'Gallery')
              : (sl ? 'Odprtje' : 'Opening'),
      distanceText: art
          ? '330 m'
          : place
              ? '1.2 km'
              : '600 m',
      linkedSubjectSubtitle: art
          ? null
          : place
              ? 'Poljanski nasip 40'
              : sl
                  ? 'Pet 12. · 19.00 · Cukrarna'
                  : 'Fri 12 · 19:00 · Cukrarna',
      artwork: art
          ? Artwork(
              id: 'a',
              title: title,
              artist: 'Martin Bricelj Baraga',
              description: marker.description,
              position: marker.position,
              rewards: 0,
              createdAt: DateTime(2026),
              arEnabled: true)
          : null,
      onClose: noop,
      onPrimaryAction: noop,
      onNearby: noop,
      nearbyCount: 12,
      primaryActionIcon: art ? Icons.view_in_ar : Icons.info_outline,
      primaryActionLabel: art
          ? AppLocalizations.of(context)!.commonViewInAr
          : place
              ? AppLocalizations.of(context)!.mapViewPlace
              : AppLocalizations.of(context)!.commonViewDetails,
      stackCount: art ? 3 : 1,
      onNextStacked: noop,
      onPreviousStacked: noop,
      actions: [
        if (!art)
          ...markerSocialCounts(
              marker, AppLocalizations.of(context)!, colors.ink),
        for (final id in (place
            ? ['institution_save', 'share', 'directions', 'claim']
            : art
                ? ['like', 'comments', 'save', 'share', 'directions', 'info']
                : ['event_save', 'event_share', 'directions', 'info']))
          MarkerOverlayActionSpec(
              id: 'marker_$id',
              icon: Icons.info,
              label: id == 'like'
                  ? '18'
                  : id == 'comments'
                      ? '4'
                      : id == 'claim'
                          ? AppLocalizations.of(context)!.mapMarkerClaimButton
                          : id == 'institution_save'
                              ? AppLocalizations.of(context)!.commonSave
                              : AppLocalizations.of(context)!.commonNavigate,
              isActive: false,
              activeColor: colors.ink,
              onTap: noop),
      ]);
  return KubusMarkerOverlayCardWrapper(
      anchorListenable: ValueNotifier<Offset?>(desktop
          ? const Offset(821, 387)
          : Offset(
              art
                  ? 238
                  : place
                      ? 261
                      : 205,
              320)),
      anchorPreference: desktop
          ? MapMarkerOverlayAnchorPreference.desktop
          : MapMarkerOverlayAnchorPreference.phone,
      horizontalPadding: 21,
      bottomPadding:
          desktop ? 40 : KubusIslandMetrics.contentClearance(context),
      includeLiftedCover: true,
      widthResolver: (_, __) => 348,
      maxHeightResolver: (_, __) => 500,
      heightResolver: (_, __, h) => card
          .resolveComposition(
              availableHeight: h,
              isCompactWidth: false,
              textScale: 1,
              cardWidth: 348)
          .contentHeight,
      cardBuilder: (_, __) => card);
}

KubusMapController _buildMapController() {
  return KubusMapController(
    ids: const KubusMapControllerIds(
      layers: MapLayersIds(
        markerSourceId: 'kubus_markers',
        markerLayerId: 'kubus_marker_layer',
        markerHitboxLayerId: 'kubus_marker_hitbox_layer',
        markerHitboxImageId: 'kubus_hitbox_square_transparent',
        markerDotLayerId: 'kubus_marker_dot_layer',
        markerPulseLayerId: 'kubus_marker_pulse_layer',
        cubeLayerId: 'kubus_marker_cubes_layer',
        cubeIconLayerId: 'kubus_marker_cubes_icon_layer',
        locationSourceId: 'kubus_user_location',
        locationLayerId: 'kubus_user_location_layer',
      ),
    ),
    debugTracing: false,
    tapConfig: const KubusMapTapConfig(),
    distance: const Distance(),
  );
}
