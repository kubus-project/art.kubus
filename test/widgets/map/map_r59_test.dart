import 'dart:io';
import 'dart:math' as math;

import 'package:art_kubus/features/map/detail/marker_info_detail_presentation.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/features/map/nearby/nearby_art_controller.dart';
import 'package:art_kubus/features/map/shared/map_marker_overlay_viewport_planner.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/models/task.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/task_service.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_marker_layer_chips.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_filter_content.dart';
import 'package:art_kubus/widgets/map/map_record_drawing.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel.dart';
import 'package:art_kubus/widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart';
import 'package:art_kubus/widgets/map/panels/kubus_detail_panel.dart';
import 'package:art_kubus/widgets/map/panels/marker_info_detail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/qa_font_loader.dart';

/// R59: the map after the second look. Measured on the built widgets.
Widget _host(Widget child, {String locale = 'en', double textScale = 1}) =>
    ChangeNotifierProvider(
      create: (_) => ThemeProvider(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(locale),
        builder: (context, app) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: app!),
        home: Scaffold(body: Center(child: child)),
      ),
    );

ArtMarker _marker({
  ArtMarkerType type = ArtMarkerType.artwork,
  Map<String, dynamic> metadata = const {},
  String? subjectId,
}) =>
    ArtMarker(
      id: 'marker-7',
      name: 'Morning wall',
      description: 'A painted wall beside the river, made in two weeks by a '
          'group of six and repainted every spring since.',
      position: const LatLng(46.05, 14.5),
      type: type,
      createdAt: DateTime(2024),
      createdBy: 'tester',
      metadata: {
        if (subjectId != null) 'subjectId': subjectId,
        ...metadata,
      },
    );

List<MarkerOverlayActionSpec> _actions(List<String> ids) => [
      for (final id in ids)
        MarkerOverlayActionSpec(
            id: 'marker_$id',
            icon: Icons.circle_outlined,
            label: '12',
            tooltip: id,
            isActive: false,
            activeColor: Colors.teal,
            onTap: () {}),
    ];

KubusMarkerOverlayCard _card({
  List<String> actions = const ['like', 'comments', 'save', 'share'],
  int stack = 1,
  Map<String, dynamic> metadata = const {},
  ArtMarkerType type = ArtMarkerType.artwork,
  String? distanceText,
  VoidCallback? onTitleTap,
}) {
  final marker = _marker(type: type, metadata: metadata);
  return KubusMarkerOverlayCard(
    marker: marker,
    baseColor: Colors.orange,
    displayTitle: marker.name,
    canPresentExhibition: false,
    onClose: () {},
    onPrimaryAction: () {},
    primaryActionLabel: 'View details',
    distanceText: distanceText,
    onTitleTap: onTitleTap,
    stackCount: stack,
    onNextStacked: () {},
    onPreviousStacked: () {},
    actions: _actions(actions),
  );
}

Future<void> _pumpCard(
    WidgetTester tester, KubusMarkerOverlayCard card, double width) async {
  tester.view.physicalSize = const Size(500, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester
      .pumpWidget(_host(SizedBox(width: width, height: 560, child: card)));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

/// Where the drawing's ink starts, not its box.
double _inkLeft(WidgetTester tester, Finder icon) {
  final widget = tester.widget<KubusIcon>(icon);
  final box = tester.getRect(icon);
  final painter = KubusGlyphPainter(
      glyph: widget.glyph, color: Colors.black, pixelRatio: 1);
  if (widget.quarterTurns == 1) {
    // Turned clockwise: the drawing's foot is on the left.
    final size = widget.size!;
    return box.left +
        size -
        painter.inkShift(box.size).dy -
        painter.edge(widget.glyph.ink.bottom + 1, size);
  }
  return box.left +
      painter.inkShift(box.size).dx +
      painter.edge(widget.glyph.ink.left, box.width);
}

Finder _key(String key) => find.byKey(ValueKey<String>(key));
Finder _glyph(KubusGlyph glyph) =>
    find.byWidgetPredicate((w) => w is KubusIcon && w.glyph == glyph);

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('2: a place with a programme and only "…"', () {
    for (final width in [348.0, 300.0]) {
      testWidgets('keeps "…" in the button\'s row at $width', (tester) async {
        final marker = _marker(
          type: ArtMarkerType.institution,
          subjectId: 'institution-7',
          metadata: const {'imageAuthor': 'Ana Novak'},
        );
        await _pumpCard(
            tester,
            KubusMarkerOverlayCard(
              marker: marker,
              baseColor: Colors.orange,
              displayTitle: marker.name,
              canPresentExhibition: false,
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'View place',
              actions: const [],
            ),
            width);
        final more = tester.getRect(_glyph(KubusGlyph.more));
        final button = tester.getRect(_key('marker_overlay_primary_action'));
        expect(more.center.dy, closeTo(button.center.dy, 0.5));
        expect(more.right, lessThanOrEqualTo(button.left));
      });
    }
  });

  group('1: one content edge inside the card', () {
    // 348 is the board layout, 300 the stacked one.
    for (final width in [348.0, 300.0]) {
      testWidgets('picture, text, first icon and button at $width',
          (tester) async {
        await _pumpCard(tester, _card(), width);
        final left = tester.getRect(_key('marker_overlay_media')).left;
        final text = tester.getRect(find.textContaining('A painted wall'));
        final button = tester.getRect(_key('marker_overlay_primary_action'));
        final card = tester.getRect(_key('marker_overlay_card_surface'));
        expect(text.left, closeTo(left, 0.5));
        expect(button.left, closeTo(left, 0.5));
        expect(_inkLeft(tester, _glyph(KubusGlyph.like)), closeTo(left, 0.5));
        // The button ends where the text column ends.
        expect(button.right, closeTo(card.right - (left - card.left), 0.5));
      });
    }

    testWidgets('a paged card starts its foot row on the same edge',
        (tester) async {
      await _pumpCard(tester, _card(stack: 3), 348);
      final left = tester.getRect(_key('marker_overlay_media')).left;
      expect(_inkLeft(tester, _glyph(KubusGlyph.chevron).first),
          closeTo(left, 0.5));
      expect(_inkLeft(tester, _glyph(KubusGlyph.like)), closeTo(left, 0.5));
    });
  });

  group('2: no empty rows', () {
    for (final actions in [
      <String>['share'],
      <String>['like', 'comments', 'save', 'share'],
    ]) {
      testWidgets('13 px under the text with ${actions.length} actions',
          (tester) async {
        await _pumpCard(tester, _card(actions: actions), 348);
        final text = tester.getRect(find.textContaining('A painted wall'));
        final row =
            tester.getRect(_key('marker_overlay_secondary_action').first);
        expect(row.top - text.bottom, closeTo(13, 0.5));
      });
    }

    testWidgets('13 px under the text with no action at all', (tester) async {
      await _pumpCard(tester, _card(actions: const []), 348);
      final text = tester.getRect(find.textContaining('A painted wall'));
      final button = tester.getRect(_key('marker_overlay_primary_action'));
      expect(button.top - text.bottom, closeTo(13, 0.5));
    });

    for (final width in [348.0, 300.0]) {
      testWidgets('only "…" stands left of the button at $width',
          (tester) async {
        await _pumpCard(
            tester,
            _card(
                actions: const [],
                metadata: const {'imageAuthor': 'Ana Novak'}),
            width);
        final more = tester.getRect(_key('marker_overlay_action_overflow'));
        final button = tester.getRect(_key('marker_overlay_primary_action'));
        expect(more.center.dy, closeTo(button.center.dy, 0.5));
        expect(more.right, lessThanOrEqualTo(button.left));
        expect(_inkLeft(tester, _glyph(KubusGlyph.more)),
            closeTo(tester.getRect(_key('marker_overlay_media')).left, 0.5));
      });
    }
  });

  testWidgets('3: the ink button is words only', (tester) async {
    await _pumpCard(tester, _card(), 348);
    for (final icon in [KubusIcon, Icon]) {
      expect(
          find.descendant(
              of: _key('marker_overlay_primary_action'),
              matching: find.byType(icon)),
          findsNothing);
    }
  });

  group('4: the line joins two things', () {
    MapMarkerOverlayAnchorLayout at(MapMarkerOverlayAnchorPreference preference,
            Size viewport, Offset anchor) =>
        resolveMapMarkerOverlayAnchorLayout(
          preference: preference,
          viewportSize: viewport,
          cardSize: const Size(348, 288),
          markerAnchor: anchor,
          safeInsets: EdgeInsets.zero,
          horizontalPadding: 16,
          topPadding: 12,
          bottomPadding: 12,
          markerOffset: 24,
          coverLift: 34,
        );

    test('below the marker: from its foot to the picture it meets', () {
      const anchor = Offset(75, 300);
      final layout = at(
          MapMarkerOverlayAnchorPreference.phone, const Size(390, 844), anchor);
      expect(layout.side, MapMarkerOverlayAnchorSide.below);
      expect(layout.connectorStart, anchor);
      // Over the picture: its top edge, 34 above the card's.
      expect(layout.connectorEnd, Offset(75, layout.card.top - 34));
    });

    test('below the marker, past the picture: the card edge', () {
      const anchor = Offset(239, 300);
      final layout = at(
          MapMarkerOverlayAnchorPreference.phone, const Size(390, 844), anchor);
      expect(layout.connectorStart, anchor);
      expect(layout.connectorEnd, Offset(239, layout.card.top));
    });

    test('beside the marker: the card edge, no gap', () {
      final right = at(MapMarkerOverlayAnchorPreference.desktop,
          const Size(1440, 900), const Offset(500, 450));
      expect(right.connectorEnd!.dx, right.card.left);
      final left = at(MapMarkerOverlayAnchorPreference.desktop,
          const Size(1440, 900), const Offset(1290, 450));
      expect(left.connectorEnd!.dx, left.card.right);
    });

    testWidgets('above the marker: the drawn card reaches the line',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final anchor = ValueNotifier<Offset?>(const Offset(195, 700));
      addTearDown(anchor.dispose);
      KubusMarkerOverlayResolvedLayout? resolved;
      await tester.pumpWidget(_host(KubusMarkerOverlayCardWrapper(
        anchorListenable: anchor,
        anchorPreference: MapMarkerOverlayAnchorPreference.phone,
        widthResolver: (_, __) => 348,
        // More than the card needs.
        heightResolver: (_, __, ___) => 420,
        onLayoutResolved: (layout) => resolved = layout,
        cardBuilder: (_, __) => _card(actions: const ['share']),
      )));
      await tester.pumpAndSettle();
      expect(resolved!.anchorLayout!.side, MapMarkerOverlayAnchorSide.above);
      expect(tester.getRect(_key('marker_overlay_card_surface')).bottom,
          closeTo(resolved!.anchorLayout!.connectorEnd!.dy, 0.5));
    });
  });

  group('5: no picture, the family drawing', () {
    testWidgets('a work takes the work drawing', (tester) async {
      await tester.pumpWidget(_host(const SizedBox(
          width: 104,
          height: 134,
          child:
              MapRecordDrawing(type: ArtMarkerType.artwork, recordId: 'r'))));
      final drawing = tester.widget<SvgPicture>(find.byType(SvgPicture));
      expect(drawing.key.toString(), contains('programme_covers/artwork-'));
      expect(find.byType(Icon), findsNothing);
    });

    testWidgets(
        'a place takes its default portrait, square, on the card ground',
        (tester) async {
      await tester.pumpWidget(_host(const SizedBox(
          width: 104,
          height: 134,
          child: MapRecordDrawing(
              type: ArtMarkerType.institution, recordId: 'r'))));
      final portrait = find.byType(DefaultPortrait);
      expect(tester.widget<DefaultPortrait>(portrait).isInstitution, isTrue);
      final slot = tester.getRect(find.byType(MapRecordDrawing));
      final drawn = tester.getRect(portrait);
      expect(drawn.width, closeTo(slot.width, 0.5));
      expect(drawn.height, closeTo(slot.width, 0.5));
      expect(drawn.center.dy, closeTo(slot.center.dy, 0.5));
      final ground = tester.widget<ColoredBox>(find.descendant(
          of: find.byType(MapRecordDrawing),
          matching: find.byType(ColoredBox)));
      expect(
          ground.color,
          KubusFamilyColors.of(tester.element(find.byType(MapRecordDrawing)))
              .ground);
    });

    for (final subjectId in ['institution-1', null]) {
      testWidgets('a place card without a picture, subject $subjectId',
          (tester) async {
        final marker =
            _marker(type: ArtMarkerType.institution, subjectId: subjectId);
        await _pumpCard(
            tester,
            KubusMarkerOverlayCard(
              marker: marker,
              baseColor: Colors.green,
              displayTitle: marker.name,
              canPresentExhibition: false,
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'View place',
            ),
            348);
        final media = _key('marker_overlay_media');
        final portrait =
            find.descendant(of: media, matching: find.byType(DefaultPortrait));
        expect(tester.widget<DefaultPortrait>(portrait).subjectId,
            subjectId ?? marker.id);
        expect(
            find.descendant(of: media, matching: find.byType(MapRecordDrawing)),
            findsOneWidget);
      });
    }
  });

  testWidgets('14: the panel actions stand under the maker, facts follow',
      (tester) async {
    await tester.pumpWidget(_host(SizedBox(
        width: 324,
        child: MapDetailContent(
          kindColor: Colors.red,
          kind: 'Artwork',
          title: 'Morning wall',
          byline: const Text('Ana Novak'),
          facts: const [(KubusGlyph.tag, 'Mural')],
          primaryLabel: 'View details',
          onPrimary: () {},
          actions: [
            MarkerInfoDetailAction(
                icon: Icons.share, label: '', tooltip: 'Share', onTap: () {}),
          ],
        ))));
    final maker = tester.getRect(find.text('Ana Novak'));
    final action = tester.getRect(find.byType(MapPanelActionButton));
    expect(action.top, closeTo(maker.bottom + 13, 0.5));
    expect(tester.getRect(find.text('Mural')).top,
        greaterThanOrEqualTo(action.bottom));
  });

  testWidgets('15: each model in Filters stands on the line of its word',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final visible = {for (final type in ArtMarkerType.values) type: true};
    await tester.pumpWidget(_host(SizedBox(
        width: 300,
        child: KubusMapMarkerLayerChips(
            l10n: lookupAppLocalizations(const Locale('en')),
            visibility: visible,
            onToggle: (_, __) {}))));
    await tester.pumpAndSettle();
    for (final type in ArtMarkerType.values) {
      final row = _key('map_filter_${type.name}');
      final drawing =
          find.descendant(of: row, matching: find.byType(SvgPicture));
      final word = find.descendant(of: row, matching: find.byType(Text));
      // The ink of the drawing, read from its own file.
      final svg =
          File('assets/map_filters/${type.name}_light.svg').readAsStringSync();
      final top = double.parse(
          RegExp(r'viewBox="\S+ (\S+)').firstMatch(svg)!.group(1)!);
      final ys = [
        for (final m in RegExp(r'points="([^"]+)"').allMatches(svg))
          for (final point in m.group(1)!.trim().split(' '))
            double.parse(point.split(',')[1]) - top
      ];
      final ink = (ys.reduce(math.min) + ys.reduce(math.max)) / 2;
      expect(tester.getRect(drawing).top + ink,
          closeTo(tester.getRect(word).center.dy, 0.5),
          reason: type.name);
    }
  });

  testWidgets('16: a line under a card ends at its face, over the shadow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final anchor = ValueNotifier<Offset?>(const Offset(195, 600));
    addTearDown(anchor.dispose);
    KubusMarkerOverlayResolvedLayout? resolved;
    await tester.pumpWidget(_host(RepaintBoundary(
        key: const ValueKey<String>('shot'),
        child: SizedBox.expand(
            child: KubusMarkerOverlayCardWrapper(
          anchorListenable: anchor,
          widthResolver: (_, __) => 300,
          heightResolver: (_, __, ___) => 200,
          animation: const KubusMarkerOverlayAnimationConfig(
              duration: Duration.zero, allowsSpatialTransform: false),
          onLayoutResolved: (value) => resolved = value,
          // A face, and the shadow it throws 6 px lower.
          cardBuilder: (_, __) => const SizedBox(
              width: 300,
              height: 200,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                    left: 6,
                    top: 6,
                    right: -6,
                    bottom: -6,
                    child: ColoredBox(color: Color(0xFF00FF00))),
                Positioned.fill(child: ColoredBox(color: Color(0xFFFF0000))),
              ])),
        )))));
    await tester.pumpAndSettle();
    final end = resolved!.anchorLayout!.connectorEnd!;
    final ink = Theme.of(tester.element(find.byType(RepaintBoundary).first))
        .colorScheme
        .onSurface;
    await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(_key('shot'))
          .toImage();
      final data = await image.toByteData();
      int at(double x, double y) {
        final i = (y.round() * image.width + x.round()) * 4;
        return (data!.getUint8(i + 3) << 24) |
            (data.getUint8(i) << 16) |
            (data.getUint8(i + 1) << 8) |
            data.getUint8(i + 2);
      }

      expect(at(end.dx, end.dy + 3), ink.toARGB32());
      expect(at(end.dx, end.dy - 3), 0xFFFF0000);
    });
  });

  testWidgets('17: with nothing in it, the desktop panel ends under its words',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(SizedBox(
        width: 324,
        height: 738,
        child: Align(
            alignment: Alignment.topCenter,
            child: KubusNearbyArtPanel(
              controller: NearbyArtController(map: _NoMap()),
              layout: KubusNearbyArtPanelLayout.desktopSidePanel,
              artworks: const [],
              markers: const [],
              basePosition: const LatLng(46.05, 14.5),
              viewportScope: true,
              radiusKm: 2,
            )))));
    await tester.pumpAndSettle();
    final hint = tester.getRect(find.textContaining('Move the map'));
    final panel = tester.getRect(find.byType(KubusNearbyArtPanel));
    expect(panel.bottom, closeTo(hint.bottom + 21, 0.5));
  });

  group('8, 13: the Near panel', () {
    Widget panel(KubusNearbyArtPanelLayout layout,
            {List<Artwork> artworks = const [],
            List<PublicVenueProjection> venues = const []}) =>
        _host(SizedBox(
            width: 360,
            height: 800,
            child: KubusNearbyArtPanel(
              controller: NearbyArtController(map: _NoMap()),
              layout: layout,
              artworks: artworks,
              markers: const [],
              programmeVenues: venues,
              basePosition: const LatLng(46.05, 14.5),
              viewportScope: true,
              radiusKm: 2,
            )));

    testWidgets('the empty desktop panel says zero once', (tester) async {
      await tester
          .pumpWidget(panel(KubusNearbyArtPanelLayout.desktopSidePanel));
      await tester.pumpAndSettle();
      expect(find.text('Nothing on this part of the map.'), findsOneWidget);
      expect(find.textContaining('0 on the map'), findsNothing);
    });

    testWidgets('a listed work has its drawing, and the number is the list',
        (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(panel(KubusNearbyArtPanelLayout.desktopSidePanel,
          artworks: [_artwork('a'), _artwork('b')]));
      await tester.pumpAndSettle();
      expect(find.text('2 on the map'), findsOneWidget);
      expect(find.byType(MapRecordDrawing), findsNWidgets(2));
    });
  });

  testWidgets('9: Reset is under the word, and only with something set',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget filters(KubusMapFilterState state) => _host(SizedBox(
        width: 324,
        child: SingleChildScrollView(
            child: KubusMapFilterContent(
                state: state, onChanged: (_) {}, onClose: () {}))));
    await tester.pumpWidget(filters(KubusMapFilterState.defaults()));
    await tester.pumpAndSettle();
    expect(_key('map_filter_reset'), findsNothing);

    await tester
        .pumpWidget(filters(KubusMapFilterState.defaults().withArOnly(true)));
    await tester.pumpAndSettle();
    final content = tester.getRect(find.byType(KubusMapFilterContent));
    final reset = tester.getRect(_key('map_filter_reset'));
    final word = tester.getRect(find.bySemanticsLabel('Filters').first);
    expect(reset.right, closeTo(content.right - 21, 0.5));
    expect(reset.top, lessThan(word.bottom));
  });

  test('10: facts are translated and an unknown value is no fact', () {
    final sl = lookupAppLocalizations(const Locale('sl'));
    final detail = resolveMarkerInfoDetail(
        marker: _marker(metadata: const {
          'subjectCategory': 'Mural',
          'locationName': 'Unknown',
        }),
        l10n: sl);
    expect(detail.categoryLabel, 'Poslikava');
    expect(detail.locationLabel, isNull);
  });

  testWidgets('32: marker kind stays whole and title target fills its column',
      (tester) async {
    var titleTaps = 0;
    await _pumpCard(
      tester,
      _card(
        type: ArtMarkerType.institution,
        metadata: const {'subjectCategory': 'Institution'},
        distanceText: '28 m',
        onTitleTap: () => titleTaps++,
      ),
      180,
    );

    final kind = tester.getRect(find.text('Institution'));
    final distance = tester.getRect(find.text('28 m'));
    final titleTarget = tester.getRect(
      find.byKey(const ValueKey<String>('marker_overlay.titleTarget')),
    );
    final close = tester.getRect(find.byTooltip('Close'));
    expect(kind.bottom, lessThanOrEqualTo(distance.top));
    expect(titleTarget.height, greaterThanOrEqualTo(44));
    expect(titleTarget.right, lessThanOrEqualTo(close.left));

    // On a card where the title is shorter than its column, a finger beside
    // the words still opens the work.
    await _pumpCard(
      tester,
      _card(distanceText: '28 m', onTitleTap: () => titleTaps++),
      320,
    );
    final wide = tester.getRect(
      find.byKey(const ValueKey<String>('marker_overlay.titleTarget')),
    );
    expect(
      wide.width,
      greaterThan(tester.getRect(find.text('Morning wall')).width),
    );
    await tester.tapAt(wide.topRight + const Offset(-3, 22));
    expect(titleTaps, 1);
  });

  testWidgets('11: a long task name takes the width, its count sits below',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final task = TaskService().getTaskById('discover_local_art')!;
    await tester.pumpWidget(_host(
        SizedBox(
            width: 288,
            child: Builder(
                builder: (context) => KubusMapTaskProgressRow.build(
                    context: context,
                    progress: TaskProgress(
                        taskId: task.id,
                        completed: 1,
                        total: 5,
                        isCompleted: false,
                        lastUpdated: DateTime(2024))))),
        locale: 'sl',
        textScale: 2));
    await tester.pumpAndSettle();
    final name = find.text(
        lookupAppLocalizations(const Locale('sl')).mapTaskNameDiscoverLocalArt);
    final count = find.text('1 od 5');
    expect(tester.getRect(count).top,
        greaterThanOrEqualTo(tester.getRect(name).bottom));
  });

  testWidgets('a task, its colour and its count stand on one line',
      (tester) async {
    final task = TaskService().getTaskById('discover_local_art')!;
    await tester.pumpWidget(_host(SizedBox(
        width: 288,
        child: Builder(
            builder: (context) => KubusMapTaskProgressRow.build(
                context: context,
                progress: TaskProgress(
                    taskId: task.id,
                    completed: 1,
                    total: 5,
                    isCompleted: false,
                    lastUpdated: DateTime(2024)))))));
    await tester.pumpAndSettle();
    final name = tester.getRect(find.text(
        lookupAppLocalizations(const Locale('en'))
            .mapTaskNameDiscoverLocalArt));
    final count = tester.getRect(find.text('1 of 5'));
    final square = tester.getRect(find.byWidgetPredicate((w) =>
        w is SizedBox && w.width == 13 && w.height == 13 && w.child == null));
    expect(count.top, name.top);
    expect(square.center.dy, moreOrLessEquals(count.center.dy, epsilon: .6));
  });
  testWidgets('18: what is typed in the panel outlives a change of height',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget panel(double height) => _host(SizedBox(
        width: 324,
        height: height,
        child: KubusDetailPanel(
          kind: DetailPanelKind.artwork,
          presentation: PanelPresentation.sidePanel,
          header: const SizedBox(height: 100),
          sections: [
            MapDetailContent(
              kindColor: Colors.red,
              kind: 'Artwork',
              title: 'Morning wall',
              primaryLabel: 'View details',
              onPrimary: () {},
              children: const [_Draft()],
            ),
          ],
        )));
    await tester.pumpWidget(panel(700));
    await tester.enterText(find.byType(TextField), 'half a comment');
    await tester.ensureVisible(find.text('More'));
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    for (final height in [600.0, 400.0, 700.0]) {
      await tester.pumpWidget(panel(height));
      await tester.pump();
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.controller.text, 'half a comment', reason: '$height');
      expect(field.focusNode.hasFocus, isTrue, reason: '$height');
      expect(find.text('Opened'), findsOneWidget, reason: '$height');
      expect(find.text('View details'), findsOneWidget, reason: '$height');
    }
  });

  testWidgets('19: a place with nothing on is listed, and counted',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final place =
        _marker(type: ArtMarkerType.institution, subjectId: 'institution-7');
    Widget panel({String query = ''}) => _host(SizedBox(
        width: 360,
        height: 800,
        child: KubusNearbyArtPanel(
          controller: NearbyArtController(map: _NoMap()),
          layout: KubusNearbyArtPanelLayout.desktopSidePanel,
          artworks: const [],
          markers: [place],
          searchQuery: query,
          basePosition: const LatLng(46.05, 14.5),
          viewportScope: true,
          radiusKm: 2,
        )));
    await tester.pumpWidget(panel());
    await tester.pumpAndSettle();
    expect(find.text('Morning wall'), findsOneWidget);
    expect(find.text('1 on the map'), findsOneWidget);
    expect(find.byType(DefaultPortrait), findsOneWidget);
    expect(find.textContaining('Institution'), findsOneWidget);
    expect(find.text('Nothing on this part of the map.'), findsNothing);

    await tester.pumpWidget(panel(query: 'no such thing'));
    await tester.pumpAndSettle();
    expect(find.text('Morning wall'), findsNothing);
    expect(find.text('Nothing on this part of the map.'), findsOneWidget);
  });

  testWidgets('20: a panel toggle says whether it is on, a share does not',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(Column(children: [
      MapPanelActionButton(
          action: MarkerInfoDetailAction(
              icon: Icons.bookmark,
              label: 'Save',
              isToggle: true,
              isActive: true,
              onTap: () {})),
      MapPanelActionButton(
          action: MarkerInfoDetailAction(
              icon: Icons.share, label: 'Share', onTap: () {})),
    ])));
    expect(tester.getSemantics(find.text('Save')),
        isSemantics(hasSelectedState: true, isSelected: true));
    expect(tester.getSemantics(find.text('Share')),
        isSemantics(hasSelectedState: false));
    handle.dispose();
  });

  testWidgets('21: with nothing beside it the button keeps the content edge',
      (tester) async {
    final marker =
        _marker(type: ArtMarkerType.institution, subjectId: 'institution-7');
    await _pumpCard(
        tester,
        KubusMarkerOverlayCard(
          marker: marker,
          baseColor: Colors.green,
          displayTitle: marker.name,
          canPresentExhibition: false,
          onClose: () {},
          onPrimaryAction: () {},
          primaryActionLabel: 'View place',
        ),
        348);
    expect(tester.getRect(_key('marker_overlay_primary_action')).left,
        closeTo(tester.getRect(_key('marker_overlay_media')).left, 0.5));
  });
}

Artwork _artwork(String id) => Artwork(
      id: id,
      title: 'Work $id',
      artist: 'Ana Novak',
      description: '',
      position: const LatLng(46.05, 14.5),
      rewards: 0,
      createdAt: DateTime(2024),
    );

class _NoMap implements NearbyArtMapDelegate {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Draft extends StatefulWidget {
  const _Draft();

  @override
  State<_Draft> createState() => _DraftState();
}

class _DraftState extends State<_Draft> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(children: [
        const TextField(),
        TextButton(
            onPressed: () => setState(() => _open = true),
            child: const Text('More')),
        if (_open) const Text('Opened'),
      ]);
}
