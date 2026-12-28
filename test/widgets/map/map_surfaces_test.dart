import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/common/kubus_glass_chip.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/widgets/common/marker_attribution_section.dart';
import 'package:art_kubus/widgets/map/cards/kubus_discovery_card.dart';
import 'package:art_kubus/widgets/map/kubus_map_chrome.dart';
import 'package:art_kubus/widgets/map/map_desktop_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/map/panels/kubus_detail_panel.dart';
import 'package:flutter/rendering.dart';

import '../../support/qa_font_loader.dart';

/// The map's surfaces in the family's flat look (0.8.10 map chapter, step 1,
/// R46): 21 px card title, 15 px or more, 48 px targets, no glass.
Widget _host(Widget child,
        {String locale = 'en', double textScale = 1, Brightness? brightness}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness ?? Brightness.light),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale(locale),
      builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: app!),
      home: Scaffold(body: Center(child: child)),
    );

const _longTitle = 'An unusually long title of a work on a public wall';

KubusMarkerOverlayCard _card(String category,
    {String title = 'Morning wall', String? distance = '1,2 km'}) {
  return KubusMarkerOverlayCard(
    marker: ArtMarker(
      id: 'm',
      name: title,
      description: 'A painted wall beside the river.',
      position: const LatLng(46.05, 14.5),
      type: ArtMarkerType.artwork,
      createdAt: DateTime(2024),
      createdBy: 'tester',
      metadata: {'subjectCategory': category, 'artistName': 'Ana Novak'},
    ),
    baseColor: Colors.orange,
    displayTitle: title,
    canPresentExhibition: false,
    distanceText: distance,
    onClose: () {},
    onPrimaryAction: () {},
    primaryActionLabel: 'View details',
    stackCount: 3,
    actions: [
      for (final id in ['like', 'comments', 'save', 'share'])
        MarkerOverlayActionSpec(
            id: 'marker_$id',
            icon: Icons.circle_outlined,
            label: '12',
            tooltip: id,
            isActive: false,
            activeColor: Colors.teal,
            onTap: () {}),
    ],
  );
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('no kind is cut on the 354 px card in Slovene', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cut = <String>[];
    for (final category in [
      'Mural',
      'Street art',
      'Sculpture',
      'Installation',
      'Photography',
      'Painting',
      'Public art',
    ]) {
      await tester.pumpWidget(_host(
          SizedBox(width: 354, height: 560, child: _card(category)),
          locale: 'sl'));
      await tester.pumpAndSettle();
      final kind = find.descendant(
          of: find.byKey(const ValueKey('marker_overlay_title_group')),
          matching: find.byType(RichText));
      final first = tester.renderObject<RenderParagraph>(kind.first);
      // Ellipsized text is laid out narrower than the words want.
      if (first.didExceedMaxLines) cut.add(first.text.toPlainText());
    }
    expect(cut, isEmpty);
  });

  for (final distance in [null, '240 m']) {
    testWidgets('the reserved height holds the description, distance $distance',
        (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final marker = ArtMarker(
        id: 'm',
        name: 'Morning on the embankment wall',
        description: 'A painted wall beside the river, made in two weeks by a '
            'group of six and repainted every spring since.',
        position: const LatLng(46.05, 14.5),
        type: ArtMarkerType.institution,
        createdAt: DateTime(2024),
        createdBy: 'tester',
        metadata: const {'artistName': 'Ana Novak'},
      );
      final height = KubusMarkerOverlayHelpers.estimateCardHeight(
        marker: marker,
        artwork: null,
        event: null,
        exhibition: null,
        maxCardHeight: 700,
        cardWidth: 348,
        distanceText: distance,
        hasSecondaryActions: true,
      );
      // The slot the overlay wrapper gives: the reservation and the cover lift.
      await tester.pumpWidget(_host(SizedBox(
        width: 348,
        height: height + 34,
        child: KubusMarkerOverlayCard(
          marker: marker,
          baseColor: Colors.green,
          displayTitle: marker.name,
          canPresentExhibition: false,
          distanceText: distance,
          onClose: () {},
          onPrimaryAction: () {},
          primaryActionLabel: 'View place',
          actions: [
            MarkerOverlayActionSpec(
                id: 'marker_share',
                icon: Icons.share,
                label: '',
                isActive: false,
                activeColor: Colors.teal,
                onTap: () {}),
          ],
        ),
      )));
      await tester.pumpAndSettle();

      final preview = tester.state<ScrollableState>(find.descendant(
          of: find.byKey(const ValueKey('marker_overlay_preview')),
          matching: find.byType(Scrollable)));
      expect(preview.position.maxScrollExtent, 0);
      final card = tester
          .widget<KubusMarkerOverlayCard>(find.byType(KubusMarkerOverlayCard));
      expect(
          height,
          card
              .resolveComposition(
                  availableHeight: 700,
                  isCompactWidth: false,
                  textScale: 1,
                  cardWidth: 348)
              .estimatedHeight);
    });
  }

  testWidgets('at 320 and double text the card keeps its order and its action',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(
        SizedBox(
            width: 304,
            height: 620,
            child: _card('Mural', title: _longTitle * 2, distance: '240 m')),
        textScale: 2));
    await tester.pumpAndSettle();

    final kind = find.text('Mural');
    final title = find.text(_longTitle * 2);
    final maker = find.text('Ana Novak');
    expect(kind, findsOneWidget);
    // The distance is whole, beside the kind or on the line under it.
    expect(find.textContaining('240 m'), findsOneWidget);
    expect(tester.getTopLeft(kind).dy, lessThan(tester.getTopLeft(title).dy));
    expect(tester.getTopLeft(title).dy, lessThan(tester.getTopLeft(maker).dy));
    expect(tester.widget<Text>(title).maxLines, 4);

    final action = find.text('View details').hitTestable();
    expect(action, findsOneWidget);
    expect(tester.getRect(action).bottom, lessThanOrEqualTo(620));
  });

  for (final height in [232.0, 540.0]) {
    testWidgets('a $height px panel keeps its primary action at the foot',
        (tester) async {
      await tester.pumpWidget(_host(SizedBox(
        width: 324,
        height: height,
        child: KubusDetailPanel(
          kind: DetailPanelKind.artwork,
          presentation: PanelPresentation.sidePanel,
          header: DetailHeader(
              closeTooltip: 'Close',
              onClose: () {},
              fallback: const SizedBox.expand()),
          sections: [
            MapDetailContent(
              kindColor: Colors.orange,
              kind: 'Artwork',
              title: _longTitle,
              facts: const [(KubusGlyph.locate, '240 m')],
              primaryLabel: 'View details',
              onPrimary: () {},
              description: _longTitle * 8,
            ),
          ],
        ),
      )));
      await tester.pumpAndSettle();

      final panel = tester.getRect(find.byType(KubusDetailPanel));
      final action = find.text('View details');
      expect(action, findsOneWidget);
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.getRect(action).bottom, greaterThan(panel.bottom - 55));
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('Map credits stands on paper, 4.5:1, ${brightness.name}',
        (tester) async {
      await tester.pumpWidget(
          _host(MapDesktopCredit(open: () {}), brightness: brightness));
      final colors =
          KubusFamilyColors.of(tester.element(find.byType(MapDesktopCredit)));
      final plate = find.descendant(
          of: find.byType(MapDesktopCredit),
          matching: find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == colors.ground));
      expect(plate, findsOneWidget);
      final text = tester.widget<Text>(find.text('Map credits'));
      double lum(Color c) => c.computeLuminance() + 0.05;
      final a = lum(text.style!.color!), b = lum(colors.ground);
      expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
    });
  }
  testWidgets('the marker card title is 21 px and wraps', (tester) async {
    await tester.pumpWidget(_host(SizedBox(
      width: 348,
      height: 500,
      child: KubusMarkerOverlayCard(
        marker: ArtMarker(
          id: 'm',
          name: _longTitle,
          description: '',
          position: const LatLng(46.05, 14.5),
          type: ArtMarkerType.artwork,
          createdAt: DateTime(2024),
          createdBy: 'tester',
        ),
        baseColor: Colors.orange,
        displayTitle: _longTitle,
        canPresentExhibition: false,
        onClose: () {},
        onPrimaryAction: () {},
        primaryActionLabel: 'Open',
      ),
    )));
    await tester.pump();

    final title = tester.widget<Text>(find.text(_longTitle));
    expect(title.style!.fontSize, 21);
    expect(title.maxLines, greaterThan(1));
  });

  testWidgets('credits are 15 px or more', (tester) async {
    await tester.pumpWidget(_host(const MarkerAttributionSection(
      imageAuthor: 'Ana Novak',
      imageLicense: 'CC BY 4.0',
    )));

    final text = tester.widget<Text>(find.textContaining('Ana Novak'));
    expect(text.style!.fontSize, greaterThanOrEqualTo(15));
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('discovery has a square 48 px toggle and no glass chips',
      (tester) async {
    var changed = false;
    await tester.pumpWidget(_host(SizedBox(
      width: 324,
      child: KubusDiscoveryCard(
        overallProgress: 0.5,
        expanded: true,
        taskRows: const [],
        onToggleExpanded: () {},
        titleStyle: const TextStyle(fontSize: 17),
        percentStyle: const TextStyle(fontSize: 15),
        toggleConfigs: [
          KubusDiscoveryToggleConfig(
            label: 'Travel',
            icon: Icons.travel_explore,
            value: false,
            onChanged: (value) => changed = value,
          ),
        ],
      ),
    )));
    await tester.pump(const Duration(seconds: 1));

    final toggle = find.byType(KubusMapChromeIconButton);
    expect(tester.getSize(toggle), const Size(48, 48));
    expect(tester.widget<KubusMapChromeIconButton>(toggle).borderRadius, 0);
    expect(find.byType(KubusGlassChip), findsNothing);
    await tester.tap(find.text('Travel'));
    expect(changed, isTrue);
  });

  testWidgets('the desktop credit is a 48 px target', (tester) async {
    await tester.pumpWidget(_host(MapDesktopCredit(open: () {})));
    expect(tester.getSize(find.byType(MapDesktopCredit)).height,
        greaterThanOrEqualTo(48));
  });
}
