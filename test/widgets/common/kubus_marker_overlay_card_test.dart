import 'dart:convert';
import 'dart:io' as io;
import '../../support/qa_font_loader.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/features/map/shared/marker_overlay_card_metrics.dart';
import 'package:art_kubus/features/map/shared/map_overlay_sizing.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/services/storage_config.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/utils/media_failure_registry.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/glass/glass_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

late io.HttpServer _imageServer;
late String _imageUrl;

ArtMarker _marker() {
  return ArtMarker(
    id: 'marker-1',
    name: 'Marker',
    description:
        'Marker description that is intentionally long so the constrained body has to scroll.',
    position: const LatLng(46.0569, 14.5058),
    type: ArtMarkerType.artwork,
    createdAt: DateTime(2024, 1, 1),
    createdBy: 'tester',
    metadata: const <String, dynamic>{
      'subjectCategory': 'Digital',
      'locationName': 'Gallery',
    },
  );
}

Artwork _artwork() {
  return Artwork(
    id: 'art-1',
    title: 'Artwork',
    artist: 'Artist',
    description:
        'Artwork description that is intentionally long so the card body needs a scroll container.',
    imageUrl: _imageUrl,
    position: const LatLng(46.0569, 14.5058),
    rewards: 3,
    createdAt: DateTime(2024, 1, 1),
    updatedAt: DateTime(2024, 1, 2),
    category: 'Painting',
  );
}

String _buildWordSequence(int count) {
  final words = List<String>.generate(
    count,
    (index) => 'word${(index + 1).toString().padLeft(3, '0')}',
  );
  return words.join(' ');
}

Widget _wrap(Widget child,
    {ThemeMode themeMode = ThemeMode.light, Locale? locale}) {
  return MaterialApp(
    locale: locale,
    theme: ThemeData.light(useMaterial3: true).copyWith(
      splashFactory: NoSplash.splashFactory,
    ),
    darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
      splashFactory: NoSplash.splashFactory,
    ),
    themeMode: themeMode,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  setUpAll(() async {
    _imageServer = await io.HttpServer.bind(io.InternetAddress.loopbackIPv4, 0);
    final pngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO8B9fQAAAAASUVORK5CYII=',
    );
    _imageServer.listen((request) {
      request.response.headers.contentType = io.ContentType('image', 'png');
      request.response.add(pngBytes);
      request.response.close();
    });
    _imageUrl = 'http://127.0.0.1:${_imageServer.port}/artwork.png';
    // Plain http is accepted only for the app's own dev API base, so the local
    // image server is that base for this test.
    StorageConfig.setHttpBackend('http://127.0.0.1:${_imageServer.port}');
  });

  test('lifted institution cards reserve programme and credits on one row', () {
    for (final width in [318.0, 333.0, 348.0]) {
      final inner = width - 2 * MarkerOverlayCardMetrics.boardInset;
      const actions = [60.0, 52.0, 48.0, 48.0, 48.0];
      final count = MarkerOverlayCardMetrics.visibleBoardActions(
          width: inner, actionWidths: actions, programme: true, credits: true);
      expect(count, width == 318 ? 3 : 4);
      expect(actions.take(count).reduce((a, b) => a + b) + 2 * 48,
          lessThanOrEqualTo(inner));
    }
    expect(
        MarkerOverlayCardMetrics.visibleBoardActions(
            width: 330,
            actionWidths: const [60, 52, 48, 48, 48],
            programme: true,
            credits: false),
        5);
  });

  testWidgets(
      'Slovenian artwork card localizes both category labels and keeps the source prose',
      (tester) async {
    const description = 'Holzhaus mit Laub.';
    final artwork = _artwork().copyWith(category: 'installation');
    final marker = _marker().copyWith(
      artworkId: artwork.id,
      description: description,
      metadata: const {'subjectCategory': 'Street Art'},
    );
    await tester.pumpWidget(_wrap(
      SizedBox(
        width: 340,
        child: KubusMarkerOverlayCard(
          marker: marker,
          artwork: artwork,
          displayTitle: artwork.title,
          baseColor: Colors.teal,
          canPresentExhibition: false,
          onClose: () {},
          onPrimaryAction: () {},
          primaryActionLabel: 'Poglej podrobnosti',
          maxHeight: 420,
        ),
      ),
      locale: const Locale('sl'),
    ));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
          of: find.byKey(const Key('marker_overlay_title_group')),
          matching: find.text('Instalacija'),
        ),
        findsOneWidget);
    expect(find.text('Ulična umetnost'), findsOneWidget);
    expect(find.text(description), findsOneWidget);
    expect(find.text('installation'), findsNothing);
    expect(find.text('Street Art'), findsNothing);
  });

  testWidgets('a programme card writes its dates in the chosen language',
      (tester) async {
    final marker = ArtMarker(
      id: 'marker-exhibition',
      name: 'Summer Show',
      description: 'A show.',
      position: const LatLng(46.0569, 14.5058),
      type: ArtMarkerType.exhibition,
      createdAt: DateTime(2026),
      createdBy: 'fixture',
      metadata: const <String, dynamic>{
        'subjectType': 'exhibition',
        'subjectId': 'exh-1',
        'subjectTitle': 'Summer Show',
      },
    );
    final startsAt = DateTime(2025, 6, 1);
    final endsAt = DateTime(2025, 8, 10);
    await tester.pumpWidget(_wrap(
      Builder(
        builder: (context) => KubusMarkerOverlayHelpers.buildOverlayCard(
          context: context,
          marker: marker,
          artwork: null,
          event: null,
          exhibition: Exhibition(
            id: 'exh-1',
            title: 'Summer Show',
            startsAt: startsAt,
            endsAt: endsAt,
          ),
          baseColor: Colors.teal,
          canPresentExhibition: true,
          distanceText: null,
          onClose: () {},
          onOpenDetails: () {},
          actions: const [],
          stackCount: 1,
          stackIndex: 0,
          maxCardHeight: 420,
        ),
      ),
      locale: const Locale('sl'),
    ));
    await tester.pumpAndSettle();

    final slovene = KubusDateFormat.range(startsAt, endsAt, locale: 'sl')!;
    expect(
        slovene, isNot(KubusDateFormat.range(startsAt, endsAt, locale: 'en')));
    expect(find.textContaining(slovene, findRichText: true), findsOneWidget);
  });

  testWidgets('institution marker without media uses its stable portrait',
      (tester) async {
    final marker = ArtMarker(
      id: 'marker-institution',
      name: 'Kunsthalle Beispiel',
      description:
          'The museum is in the city centre and the main exhibition is open until the end of the month. See the collection on both floors.',
      position: const LatLng(46, 14),
      type: ArtMarkerType.institution,
      createdAt: DateTime(2026),
      createdBy: 'fixture',
      metadata: const {
        'subjectId': 'institution-42',
        'subjectCategory': 'museum'
      },
    );
    await tester.pumpWidget(_wrap(SizedBox(
      width: 348,
      child: KubusMarkerOverlayCard(
        marker: marker,
        displayTitle: marker.name,
        actions: [
          MarkerOverlayActionSpec(
              id: 'marker_institution_save',
              icon: Icons.bookmark,
              label: 'Save',
              tooltip: 'Save',
              semanticsLabel: 'Save',
              isActive: false,
              activeColor: Colors.teal,
              onTap: () {}),
        ],
        baseColor: Colors.teal,
        canPresentExhibition: false,
        onClose: () {},
        onPrimaryAction: () {},
        primaryActionLabel: 'View details',
        maxHeight: 420,
      ),
    )));
    await tester.pumpAndSettle();
    final portrait =
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(portrait.subjectId, 'institution-42');
    expect(portrait.isInstitution, isTrue);
    final scroll = find.descendant(
      of: find.byKey(const Key('marker_overlay_card_surface')),
      matching: find.byType(Scrollable),
    );
    expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0,
        reason:
            'Two description lines must fit above the institution actions.');
  });

  testWidgets('a place names its kind in words, never by its code',
      (tester) async {
    for (final (locale, words) in const [
      (Locale('en'), 'Arts centre'),
      (Locale('sl'), 'Umetniški center'),
    ]) {
      await tester.pumpWidget(_wrap(
        SizedBox(
          width: 348,
          child: KubusMarkerOverlayCard(
            marker: ArtMarker(
              id: 'marker-${locale.languageCode}',
              name: 'Galerija Jakopič',
              description: 'One of the city galleries.',
              position: const LatLng(46, 14),
              type: ArtMarkerType.institution,
              createdAt: DateTime(2026),
              createdBy: 'fixture',
              metadata: const {
                'subjectId': 'institution-7',
                'subjectCategory': 'arts_centre',
              },
            ),
            displayTitle: 'Galerija Jakopič',
            linkedSubjectTypeLabel: 'Institution',
            baseColor: Colors.teal,
            canPresentExhibition: false,
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'View place',
            maxHeight: 420,
          ),
        ),
        locale: locale,
      ));
      await tester.pumpAndSettle();
      expect(find.text(words), findsOneWidget);
      expect(find.textContaining('_centre'), findsNothing);
    }
  });

  tearDownAll(() async {
    StorageConfig.customHttpBackend = null;
    await _imageServer.close(force: true);
  });

  testWidgets(
      'two preview lines keep the 288px panel below its marker and the action order follows the board',
      (tester) async {
    final tapped = <String>[];
    const ids = [
      'marker_directions',
      'marker_save',
      'marker_share',
      'marker_comments',
      'marker_like',
      'marker_info'
    ];
    final marker = ArtMarker(
        id: 'work',
        name: 'Cyanometer',
        description: 'A column that measures the blue of the sky every hour.',
        position: const LatLng(46, 14),
        type: ArtMarkerType.artwork,
        createdAt: DateTime(2026),
        createdBy: 'fixture');
    await tester.pumpWidget(_wrap(SizedBox(
        width: 348,
        child: KubusMarkerOverlayCard(
          marker: marker,
          displayTitle: marker.name,
          baseColor: Colors.teal,
          linkedSubjectTypeLabel: 'Installation',
          distanceText: '330 m',
          canPresentExhibition: true,
          onClose: () {},
          onPrimaryAction: () {},
          primaryActionLabel: 'View details',
          nearbyCount: 12,
          onNearby: () => tapped.add('nearby'),
          maxHeight: 420,
          actions: [
            for (final id in ids)
              MarkerOverlayActionSpec(
                  icon: Icons.info,
                  id: id,
                  label: '4',
                  tooltip: id,
                  onTap: () => tapped.add(id),
                  isActive: false,
                  activeColor: Colors.blue)
          ],
        ))));
    await tester.pumpAndSettle();
    final rect =
        tester.getRect(find.byKey(const Key('marker_overlay_card_surface')));
    // R59/2: the card is as tall as its content, 13 px between the text and
    // the actions.
    expect(rect.size, const Size(348, 298));
    final order = [ids[4], ids[3], ids[1], ids[2], ids[0]];
    var x = rect.left;
    for (final id in order) {
      final target = find.byTooltip(id);
      final point = tester.getCenter(target);
      expect(point.dx, greaterThan(x));
      x = point.dx;
      await tester.tap(target);
    }
    await tester.tap(find.byKey(const Key('marker_overlay_action_overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ids[5]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12 more nearby'));
    expect(tapped, [...order, ids[5], 'nearby']);
    expect(tester.takeException(), isNull);
  });
  testWidgets('approved map card aligns the cover, title and pager at 348px',
      (tester) async {
    await tester.pumpWidget(_wrap(SizedBox(
      width: 348,
      child: KubusMarkerOverlayCard(
        marker: _marker(),
        artwork: _artwork(),
        baseColor: Colors.teal,
        displayTitle: 'Cyanometer',
        linkedSubjectTypeLabel: 'Installation',
        description: 'A column that measures the blue of the sky.',
        canPresentExhibition: false,
        stackCount: 3,
        onNextStacked: () {},
        onPreviousStacked: () {},
        onClose: () {},
        onPrimaryAction: () {},
        primaryActionLabel: 'View in AR',
        maxHeight: 420,
      ),
    )));
    await tester.pumpAndSettle();

    Rect box(String key) => tester.getRect(find.byKey(ValueKey(key)));
    final card = box('marker_overlay_card_surface');
    // R59/2 ended the fixed 288 board height: no empty rows.
    expect(card.size, const Size(348, 229));
    expect(box('marker_overlay_media').shift(-card.topLeft),
        const Rect.fromLTWH(13, -34, 104, 134));
    expect(box('marker_overlay_title_group').topLeft - card.topLeft,
        const Offset(133, 13));
    expect(tester.getRect(find.text('Cyanometer')).top - card.top, 42);
    expect(box('marker_overlay_pager').shift(-card.topLeft),
        const Rect.fromLTWH(5, 168, 123, 48));
    expect(box('marker_overlay_primary_action').shift(-card.topLeft),
        const Rect.fromLTWH(133, 168, 202, 48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('long selected artwork title keeps the lifted portrait layout',
      (tester) async {
    const title = 'Zweite Türkenbelagerung 1683, das Zelt von Kara Mustata';
    final artwork = _artwork().copyWith(
      metadata: const <String, dynamic>{
        'imageAuthor': 'Mural Photograph Archive',
        'imageLicense': 'CC BY 4.0',
      },
    );
    final marker = _marker().copyWith(
      metadata: const <String, dynamic>{
        'imageAuthor': 'Mural Photograph Archive',
        'imageLicense': 'CC BY 4.0',
        'sourceAttribution': 'Wien Kultur Open Data',
      },
    );
    await tester.pumpWidget(_wrap(SizedBox(
      width: 348,
      child: KubusMarkerOverlayCard(
        marker: marker,
        artwork: artwork,
        baseColor: Colors.teal,
        displayTitle: title,
        linkedSubjectTypeLabel: 'Artwork',
        distanceText: '330 m',
        canPresentExhibition: false,
        description:
            'A historical mural at the entrance. The painting records the siege and the tent of Kara Mustata.',
        placeText: 'Vienna Â· 152 nearby',
        nearbyCount: 152,
        onNearby: () {},
        actions: [
          for (final (id, icon) in <(String, IconData)>[
            ('like', Icons.favorite_outline),
            ('reply', Icons.chat_bubble_outline),
            ('save', Icons.bookmark_outline),
            ('share', Icons.share_outlined),
            ('directions', Icons.directions_walk),
          ])
            MarkerOverlayActionSpec(
              id: id,
              icon: icon,
              label: '2',
              tooltip: id,
              semanticsLabel: id,
              isActive: false,
              activeColor: Colors.teal,
              onTap: () {},
            ),
        ],
        onClose: () {},
        onPrimaryAction: () {},
        primaryActionLabel: 'View details',
        maxWidth: 348,
        maxHeight: 382,
      ),
    )));
    await tester.pumpAndSettle();

    final card = tester.getRect(
      find.byKey(const Key('marker_overlay_card_surface')),
    );
    expect(card.height, lessThanOrEqualTo(382));
    final media = tester.getRect(
      find.byKey(const Key('marker_overlay_media')),
    );
    expect(media.top, lessThan(card.top),
        reason: 'a long title must not demote its cover into the body flow');
    expect(
      tester
          .getRect(find.byKey(const Key('marker_overlay_title_group')))
          .bottom,
      lessThanOrEqualTo(
          tester.getRect(find.byKey(const Key('marker_overlay_preview'))).top),
      reason: 'bounded title/byline/place never paints into the preview',
    );
    expect(find.text(title), findsOneWidget);
    expect(find.textContaining('Artist', findRichText: true), findsOneWidget);
    expect(find.textContaining('Vienna'), findsOneWidget);
    await tester.tap(find.byKey(const Key('marker_overlay_action_overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photo credits'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mural Photograph Archive / CC BY 4.0'),
        findsOneWidget);
    expect(find.textContaining('Wien Kultur Open Data'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('152 more nearby'), findsOneWidget);
    for (final action in ['like', 'reply', 'save', 'share', 'directions']) {
      expect(find.byTooltip(action), findsOneWidget);
    }
    expect(find.text('View details'), findsOneWidget);
    final scroll = find.descendant(
      of: find.byKey(const Key('marker_overlay_card_surface')),
      matching: find.byType(Scrollable),
    );
    expect(scroll, findsOneWidget);
    expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0,
        reason: 'the ordinary selected card keeps all preview content in view');
    expect(tester.takeException(), isNull);
  });

  testWidgets('runtime 7-action card stays portrait and fits 348 by 382',
      (tester) async {
    final marker = _marker().copyWith(
      type: ArtMarkerType.streetArt,
      name: 'Hermes',
      artworkId: 'art-1',
      metadata: const <String, dynamic>{
        'imageAuthor': 'Vienna Photo Archive',
        'imageLicense': 'CC BY 4.0',
        'sourceAttribution': 'Wien Kultur Open Data',
        'locationName': 'Vienna Austria',
      },
    );
    final artwork = _artwork().copyWith(
      title: 'Hermes',
      artist: 'Ernst Herter',
      category: 'Street Art',
      description: 'A bronze statue in Vienna Austria.',
      metadata: const <String, dynamic>{
        'imageAuthor': 'Vienna Photo Archive',
        'imageLicense': 'CC BY 4.0',
      },
    );
    final dimensions = MapOverlaySizing.resolveMarkerOverlayCardLayout(
      constraints: const BoxConstraints(maxWidth: 1218, maxHeight: 762),
      media: const MediaQueryData(size: Size(1218, 762)),
      isDesktop: true,
    );
    expect(dimensions.width, 348);
    expect(
        markerOverlayBadgeCount(
          marker: marker,
          artwork: artwork,
          distanceText: '330 m',
        ),
        2);
    const heightCap = 382.0;
    final estimatedHeight = KubusMarkerOverlayHelpers.estimateCardHeight(
      marker: marker,
      artwork: artwork,
      event: null,
      exhibition: null,
      maxCardHeight: heightCap,
      cardWidth: dimensions.width,
      distanceText: '330 m',
      hasSecondaryActions: true,
    );
    expect(estimatedHeight, lessThanOrEqualTo(heightCap));

    final tapped = <String>[];
    final actions = <(String, IconData)>[
      ('marker_like', Icons.favorite_outline),
      ('marker_comments', Icons.chat_bubble_outline),
      ('marker_save', Icons.bookmark_outline),
      ('marker_share', Icons.share_outlined),
      ('marker_directions', Icons.directions_walk),
      ('marker_institution', Icons.account_balance_outlined),
    ]
        .map((entry) => MarkerOverlayActionSpec(
              id: entry.$1,
              icon: entry.$2,
              label: entry.$1 == 'marker_like' || entry.$1 == 'marker_comments'
                  ? '12'
                  : entry.$1,
              tooltip: entry.$1,
              semanticsLabel: entry.$1.replaceFirst('marker_', ''),
              isActive: false,
              activeColor: Colors.teal,
              onTap: () => tapped.add(entry.$1),
            ))
        .toList();
    await tester.pumpWidget(_wrap(SizedBox(
      width: dimensions.width,
      child: Builder(
        builder: (context) => KubusMarkerOverlayHelpers.buildOverlayCard(
          context: context,
          marker: marker,
          artwork: artwork,
          event: null,
          exhibition: null,
          baseColor: Colors.teal,
          canPresentExhibition: false,
          distanceText: '330 m',
          onClose: () {},
          onOpenDetails: () => tapped.add('info'),
          onNearby: () => tapped.add('nearby'),
          nearbyCount: 152,
          actions: actions,
          stackCount: 1,
          stackIndex: 0,
          maxCardHeight: heightCap,
        ),
      ),
    )));
    await tester.pumpAndSettle();

    final card = tester.getRect(
      find.byKey(const Key('marker_overlay_card_surface')),
    );
    expect(card.width, 348);
    expect(card.height, lessThanOrEqualTo(heightCap));
    expect(
      tester.getRect(find.byKey(const Key('marker_overlay_media'))).top,
      lessThan(card.top),
    );
    expect(find.textContaining('Ernst Herter', findRichText: true),
        findsOneWidget);
    expect(find.textContaining('Vienna Austria'), findsWidgets);
    expect(find.text('152 more nearby'), findsOneWidget);
    expect(find.text('12'), findsNWidgets(2));
    expect(find.text('View details'), findsOneWidget);
    expect(find.byKey(const Key('marker_overlay_action_overflow')),
        findsOneWidget);
    final scroll = find.descendant(
      of: find.byKey(const Key('marker_overlay_card_surface')),
      matching: find.byType(Scrollable),
    );
    expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0);

    await tester.tap(find.byKey(const Key('marker_overlay_action_overflow')));
    await tester.pumpAndSettle();
    for (final action in ['marker_institution', 'More info']) {
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(tapped,
          contains(action == 'More info' ? 'info' : 'marker_institution'));
      if (action == 'marker_institution') {
        await tester
            .tap(find.byKey(const Key('marker_overlay_action_overflow')));
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(find.byKey(const Key('marker_overlay_action_overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photo credits'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Vienna Photo Archive / CC BY 4.0'),
        findsOneWidget);
    expect(find.textContaining('Wien Kultur Open Data'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('credits remain reachable on a no-action lifted card',
      (tester) async {
    final marker = _marker().copyWith(
      metadata: const <String, dynamic>{
        'imageAuthor': 'Photo Archive',
        'imageLicense': 'CC BY 4.0',
        'sourceAttribution': 'City Archive',
      },
    );
    final artwork = _artwork().copyWith(metadata: const <String, dynamic>{
      'imageAuthor': 'Photo Archive',
      'imageLicense': 'CC BY 4.0',
    });
    await tester.pumpWidget(_wrap(SizedBox(
      width: 348,
      child: KubusMarkerOverlayCard(
        marker: marker,
        artwork: artwork,
        baseColor: Colors.teal,
        displayTitle: 'Hermes',
        canPresentExhibition: false,
        description: 'A bronze statue.',
        onClose: () {},
        onPrimaryAction: () {},
        primaryActionLabel: 'View details',
        maxWidth: 348,
        maxHeight: 382,
      ),
    )));
    await tester.pumpAndSettle();

    final menu = find.byKey(const Key('marker_overlay_action_overflow'));
    if (menu.evaluate().isNotEmpty) {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photo credits'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Photo Archive / CC BY 4.0'), findsOneWidget);
    expect(find.textContaining('City Archive'), findsOneWidget);
  });

  testWidgets('a share action never wraps inside its control at 320 and 1.8x',
      (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 600),
          textScaler: TextScaler.linear(1.8),
        ),
        child: SizedBox(
          width: 320,
          child: KubusMarkerOverlayCard(
            marker: _marker(),
            baseColor: Colors.teal,
            displayTitle: 'Marker',
            canPresentExhibition: false,
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'Details',
            maxWidth: 320,
            maxHeight: 600,
            actions: const <MarkerOverlayActionSpec>[
              MarkerOverlayActionSpec(
                id: 'marker_share',
                icon: Icons.share_outlined,
                label: 'Share',
                isActive: false,
                activeColor: Colors.teal,
                showLabelWhenCompact: true,
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final share = tester.widget<Text>(find.text('Share'));
    expect(share.maxLines, 1);
    expect(share.softWrap, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('N398 walking directions lead share at the 360 px card width',
      (tester) async {
    final marker = _marker().copyWith(name: 'Hermes', artworkId: 'art-1');
    final artwork = _artwork().copyWith(
      title: 'Hermes',
      artist: 'Ernst Herter',
      category: 'Street Art',
    );
    final actions = <MarkerOverlayActionSpec>[
      for (final (id, icon) in <(String, IconData)>[
        ('marker_like', Icons.favorite_outline),
        ('marker_comments', Icons.chat_bubble_outline),
        ('marker_save', Icons.bookmark_outline),
        ('marker_share', Icons.share_outlined),
        ('marker_directions', Icons.directions_walk),
        ('marker_institution', Icons.account_balance_outlined),
      ])
        MarkerOverlayActionSpec(
          id: id,
          icon: icon,
          label: id == 'marker_like' || id == 'marker_comments' ? '12' : id,
          tooltip: id == 'marker_directions'
              ? 'Get directions'
              : id == 'marker_share'
                  ? 'Share'
                  : id,
          semanticsLabel: id == 'marker_directions'
              ? 'Navigate to Zweite Türkenbelagerung 1683, das Zelt von Kara Mustata'
              : id,
          isActive: false,
          activeColor: Colors.teal,
          onTap: () {},
        ),
    ];

    for (final (viewportWidth, expectedCardWidth) in [
      (360.0, 318.0),
      (375.0, 333.0)
    ]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(viewportWidth, 780);
      final layout = MapOverlaySizing.resolveMarkerOverlayCardLayout(
        constraints: BoxConstraints(maxWidth: viewportWidth, maxHeight: 780),
        media: MediaQueryData(size: Size(viewportWidth, 780)),
        isDesktop: false,
      );
      expect(layout.width, expectedCardWidth);
      await tester.pumpWidget(_wrap(SizedBox(
        width: layout.width,
        child: Builder(
          builder: (context) => KubusMarkerOverlayHelpers.buildOverlayCard(
            context: context,
            marker: marker,
            artwork: artwork,
            event: null,
            exhibition: null,
            baseColor: Colors.teal,
            canPresentExhibition: false,
            distanceText: '330 m',
            onClose: () {},
            onOpenDetails: () {},
            nearbyCount: 152,
            onNearby: () {},
            actions: actions,
            stackCount: 1,
            stackIndex: 0,
            maxCardHeight: 500,
          ),
        ),
      )));
      await tester.pumpAndSettle();
      final card = tester.getRect(
        find.byKey(const Key('marker_overlay_card_surface')),
      );
      expect(card.width, expectedCardWidth);
      expect(
        tester.getRect(find.byKey(const Key('marker_overlay_media'))).top,
        lessThan(card.top),
      );
      expect(find.byTooltip('Get directions'), findsOneWidget);
      expect(find.byTooltip('Share'), findsNothing);
      expect(find.text('Share'), findsNothing);
      expect(find.byKey(const Key('marker_overlay_action_overflow')),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('marker_overlay_action_overflow')));
      await tester.pumpAndSettle();
      expect(find.text('Share'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
            'Navigate to Zweite Türkenbelagerung 1683, das Zelt von Kara Mustata'),
        findsOneWidget,
      );
      final menuLabel = tester.getRect(find.text('Share'));
      expect(menuLabel.right, lessThanOrEqualTo(viewportWidth));
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Get directions'));
      await tester.pumpAndSettle();
      expect(find.text('View details'), findsOneWidget);
      final scroll = find.descendant(
        of: find.byKey(const Key('marker_overlay_card_surface')),
        matching: find.byType(Scrollable),
      );
      expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0);
      expect(tester.takeException(), isNull);
    }
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets(
    'full marker card keeps artist, quick actions, and stack controls accessible',
    (tester) async {
      final marker = _marker();
      var closeCount = 0;
      var detailsCount = 0;
      var nextCount = 0;
      var previousCount = 0;
      var quickActionCount = 0;

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 320,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: _artwork(),
              baseColor: Colors.teal,
              displayTitle: 'A deliberately long marker title',
              canPresentExhibition: false,
              description: 'A concise marker description.',
              onClose: () => closeCount += 1,
              onPrimaryAction: () => detailsCount += 1,
              primaryActionLabel: 'View details',
              stackCount: 3,
              stackIndex: 1,
              onPreviousStacked: () => previousCount += 1,
              onNextStacked: () => nextCount += 1,
              onHorizontalDragEnd: (_) => nextCount += 1,
              actions: [
                MarkerOverlayActionSpec(
                  icon: Icons.favorite_outline,
                  label: 'Favorite',
                  tooltip: 'Favorite',
                  semanticsLabel: 'Favorite',
                  isActive: false,
                  activeColor: Colors.teal,
                  onTap: () => quickActionCount += 1,
                ),
              ],
              maxWidth: 320,
              maxHeight: 420,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final surface = tester.getRect(
        find.byKey(const ValueKey<String>('marker_overlay_card_surface')),
      );
      expect(surface.width, lessThanOrEqualTo(320));
      expect(surface.height, lessThanOrEqualTo(420));
      expect(
        find.textContaining('Artist', findRichText: true),
        findsOneWidget,
      );
      expect(find.byTooltip('Favorite'), findsOneWidget);
      final previewSemantics = tester.widget<Semantics>(
        find.byKey(const ValueKey<String>('marker_overlay_card_surface')),
      );
      expect(
        previewSemantics.properties.label,
        'A deliberately long marker title',
      );

      await tester.tap(find.byTooltip('Close'));
      await tester.tap(find.byTooltip('Next page'));
      await tester.tap(find.byTooltip('Previous page'));
      await tester.tap(find.byTooltip('Favorite'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View details'));
      await tester.pump();

      expect(closeCount, 1);
      expect(nextCount, 1);
      expect(previousCount, 1);
      expect(detailsCount, 1);
      expect(quickActionCount, 1);

      final primary = tester.getRect(
        find.byKey(const ValueKey<String>('marker_overlay_primary_action')),
      );
      expect(primary.height, greaterThanOrEqualTo(44));
    },
  );

  testWidgets('marker card uses the approved square offset block',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 320,
          child: KubusMarkerOverlayCard(
            marker: _marker(),
            baseColor: Colors.teal,
            displayTitle: 'Open studio: city light',
            canPresentExhibition: false,
            linkedSubjectTypeLabel: 'Event',
            linkedSubjectSubtitle: '12 December · 18:00–21:00',
            placeText: 'Kino Šiška · Ljubljana',
            description: 'A public evening exhibition in the main hall.',
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'View details',
            offsetBlockExtent: 8,
            maxWidth: 320,
            maxHeight: 460,
          ),
        ),
      ),
    );

    final block = tester.widget<ColoredBox>(
      find.byKey(const ValueKey<String>('marker_overlay_offset_block')),
    );
    expect(block.color, KubusProductPalette.offsetBlockLight);
    expect(find.text('Open studio: city light'), findsOneWidget);
    expect(find.text('Kino Šiška · Ljubljana'), findsOneWidget);
    expect(find.text('12 December · 18:00–21:00'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.text('View details'), findsOneWidget);
  });

  testWidgets('full mobile card supports large accessibility text',
      (tester) async {
    final marker = _marker();
    await tester.pumpWidget(
      _wrap(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: SizedBox(
            width: 328,
            child: KubusMarkerOverlayCard(
              marker: marker,
              baseColor: Colors.teal,
              displayTitle: 'Accessible marker title',
              canPresentExhibition: false,
              description: 'Description yields to essential content.',
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'View details',
              maxWidth: 328,
              maxHeight: 360,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final surface = tester.getRect(
      find.byKey(const ValueKey<String>('marker_overlay_card_surface')),
    );
    expect(surface.height, lessThanOrEqualTo(360));
    expect(find.text('Accessible marker title'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.text('View details'), findsOneWidget);
    expect(
      tester
          .getRect(find
              .byKey(const ValueKey<String>('marker_overlay_primary_action')))
          .height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets(
    'selected marker stays within phone and desktop slots at large text while media loads',
    (tester) async {
      for (final scenario
          in <({Size viewport, double slotWidth, double slotHeight})>[
        (viewport: const Size(390, 844), slotWidth: 340, slotHeight: 420),
        (viewport: const Size(1440, 900), slotWidth: 360, slotHeight: 520),
      ]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = scenario.viewport;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _wrap(
            MediaQuery(
              data: MediaQueryData(
                size: scenario.viewport,
                textScaler: const TextScaler.linear(1.7),
              ),
              child: SizedBox(
                width: scenario.slotWidth,
                child: KubusMarkerOverlayCard(
                  marker: _marker(),
                  artwork: _artwork(),
                  baseColor: Colors.teal,
                  displayTitle: 'Selected artwork with a longer title',
                  canPresentExhibition: false,
                  description:
                      'A preview that remains secondary to the title and actions.',
                  onClose: () {},
                  onPrimaryAction: () {},
                  primaryActionLabel: 'View details',
                  maxWidth: scenario.slotWidth,
                  maxHeight: scenario.slotHeight,
                ),
              ),
            ),
          ),
        );

        // The local HTTP fixture may still be loading at this frame; geometry
        // must already fit before the cover resolves.
        await tester.pump();
        expect(tester.takeException(), isNull);
        final card = tester.getRect(
          find.byKey(const ValueKey<String>('marker_overlay_card_surface')),
        );
        expect(card.width, lessThanOrEqualTo(scenario.slotWidth));
        expect(card.height, lessThanOrEqualTo(scenario.slotHeight));
        final primary = tester.getRect(
          find.byKey(const ValueKey<String>('marker_overlay_primary_action')),
        );
        expect(primary.bottom, lessThanOrEqualTo(card.bottom));
        expect(primary.height, greaterThanOrEqualTo(44));
        expect(find.byTooltip('Close'), findsOneWidget);

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final resolvedCard = tester.getRect(
          find.byKey(const ValueKey<String>('marker_overlay_card_surface')),
        );
        expect(resolvedCard.right, lessThanOrEqualTo(scenario.viewport.width));
        expect(
            resolvedCard.bottom, lessThanOrEqualTo(scenario.viewport.height));
        expect(find.text('View details'), findsOneWidget);
      }
    },
  );

  testWidgets('marker card credits the artwork image instead of marker media',
      (tester) async {
    final marker = _marker().copyWith(
      metadata: const <String, dynamic>{
        'imageAuthor': 'Marker Photo Creator',
        'imageLicense': 'Marker License',
      },
    );
    final artwork = Artwork(
      id: 'art-attributed',
      title: 'Artwork',
      artist: 'Artist',
      description: 'Artwork description',
      imageUrl: _imageUrl,
      position: const LatLng(46.0569, 14.5058),
      rewards: 3,
      createdAt: DateTime(2024, 1, 1),
      metadata: const <String, dynamic>{
        'imageAuthor': 'Artwork Photo Creator',
        'imageLicense': 'CC BY-SA 4.0',
      },
    );

    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 340,
          child: KubusMarkerOverlayCard(
            marker: marker,
            artwork: artwork,
            baseColor: Colors.teal,
            displayTitle: 'Attributed artwork',
            canPresentExhibition: false,
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'View details',
            maxWidth: 340,
            maxHeight: 520,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('marker_overlay_action_overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photo credits'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Artwork Photo Creator / CC BY-SA 4.0'),
      findsOneWidget,
    );
    expect(find.textContaining('Marker Photo Creator'), findsNothing);
    await tester.tap(find.text('Close'));
  });

  testWidgets('marker card uses marker attribution when artwork has no cover',
      (tester) async {
    final marker = _marker().copyWith(
      metadata: <String, dynamic>{
        'coverImageUrl': _imageUrl,
        'imageAuthor': 'Marker Photo Creator',
        'imageLicense': 'CC BY 4.0',
      },
    );
    final artwork = Artwork(
      id: 'art-without-cover',
      title: 'Artwork',
      artist: 'Artist',
      description: 'Artwork description',
      position: const LatLng(46.0569, 14.5058),
      rewards: 3,
      createdAt: DateTime(2024, 1, 1),
      metadata: const <String, dynamic>{
        'imageAuthor': 'Unused Artwork Photo Creator',
        'imageLicense': 'Unused License',
      },
    );

    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 340,
          child: KubusMarkerOverlayCard(
            marker: marker,
            artwork: artwork,
            baseColor: Colors.teal,
            displayTitle: 'Marker-backed artwork',
            canPresentExhibition: false,
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'View details',
            maxWidth: 340,
            maxHeight: 520,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('marker_overlay_action_overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photo credits'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Marker Photo Creator / CC BY 4.0'),
      findsOneWidget,
    );
    expect(find.textContaining('Unused Artwork Photo Creator'), findsNothing);
    await tester.tap(find.text('Close'));
  });

  testWidgets(
    'constrained marker overlay card keeps cover image filling media box',
    (tester) async {
      final marker = _marker();
      final artwork = _artwork();

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description:
                  '${marker.description} ${artwork.description} ${marker.description} ${artwork.description} ${marker.description}',
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              actions: const [
                MarkerOverlayActionSpec(
                  icon: Icons.favorite,
                  label: 'Like',
                  isActive: false,
                  activeColor: Colors.teal,
                ),
              ],
              stackCount: 3,
              stackIndex: 1,
              onNextStacked: () {},
              onPreviousStacked: () {},
              onSelectStackIndex: (_) {},
              maxWidth: 340,
              // A realistic anchored slot on a phone-height viewport. The card
              // has a full header, a secondary action row, a stack pager and a
              // primary CTA, so this is the space the media area competes for.
              maxHeight: 520,
            ),
          ),
        ),
      );

      // The card is not scaled. A cover that fails to load now shows the
      // family's default drawing (RULES-0810 point 4), which fits itself.
      expect(
        find.ancestor(
          of: find.byType(KubusCachedImage),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.byType(GlassSurface), findsNothing);

      final imageWidget = tester.widget<KubusCachedImage>(
        find.byType(KubusCachedImage),
      );
      expect(imageWidget.fit, BoxFit.cover);
      expect(imageWidget.width, double.infinity);
      expect(imageWidget.height, isNotNull);
      expect(
        imageWidget.height!,
        inInclusiveRange(
          MarkerOverlayCardMetrics.mediaHeightMinimum,
          MarkerOverlayCardMetrics.mediaHeightRegular,
        ),
      );

      expect(find.text('More info'), findsOneWidget);
    },
  );

  testWidgets(
    'title and card area taps can trigger detail callbacks',
    (tester) async {
      final marker = _marker();
      final artwork = _artwork();
      var titleTapCount = 0;
      var cardTapCount = 0;

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description: marker.description,
              onClose: () {},
              onPrimaryAction: () {},
              onCardTap: () => cardTapCount += 1,
              onTitleTap: () => titleTapCount += 1,
              primaryActionLabel: 'More info',
              maxWidth: 340,
              maxHeight: 360,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Artwork'));
      await tester.pump();
      expect(titleTapCount, 1);

      await tester.tap(find.byType(KubusCachedImage));
      await tester.pump();
      expect(cardTapCount, 1);
    },
  );

  testWidgets(
    'rapid primary marker action taps stay local to the overlay',
    (tester) async {
      final marker = _marker();
      final artwork = _artwork();
      var primaryTapCount = 0;

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description: marker.description,
              onClose: () {},
              onPrimaryAction: () => primaryTapCount += 1,
              primaryActionLabel: 'More info',
              maxWidth: 340,
              maxHeight: 360,
            ),
          ),
        ),
      );

      final primaryAction =
          find.byKey(const ValueKey<String>('marker_overlay_primary_action'));
      await tester.tap(primaryAction);
      await tester.tap(primaryAction);
      await tester.tap(primaryAction);
      await tester.pump();

      expect(primaryTapCount, 3);
      expect(tester.takeException(), isNull);
      expect(find.text('More info'), findsOneWidget);
    },
  );

  testWidgets(
    'mobile marker overlay actions keep minimum touch height',
    (tester) async {
      final marker = _marker();

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 300,
            child: KubusMarkerOverlayCard(
              marker: marker,
              baseColor: Colors.teal,
              displayTitle: marker.name,
              canPresentExhibition: false,
              description: _buildWordSequence(80),
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              actions: const [
                MarkerOverlayActionSpec(
                  icon: Icons.favorite,
                  label: 'Save',
                  isActive: false,
                  activeColor: Colors.teal,
                ),
              ],
              maxWidth: 300,
              maxHeight: 320,
            ),
          ),
        ),
      );

      final secondary = find.byKey(
        const ValueKey<String>('marker_overlay_secondary_action'),
      );
      final primary = find.byKey(
        const ValueKey<String>('marker_overlay_primary_action'),
      );

      expect(secondary, findsOneWidget);
      expect(primary, findsOneWidget);
      expect(tester.getSize(secondary).height,
          greaterThanOrEqualTo(MarkerOverlayCardMetrics.touchTargetHeight));
      expect(tester.getSize(primary).height,
          greaterThanOrEqualTo(MarkerOverlayCardMetrics.touchTargetHeight));
    },
  );

  testWidgets(
    'renders marker title first and linked subject context separately',
    (tester) async {
      final marker = _marker();

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              baseColor: Colors.teal,
              displayTitle: 'North Plaza Marker',
              canPresentExhibition: false,
              linkedSubjectTypeLabel: 'Artwork',
              linkedSubjectTitle: 'Main Artwork',
              linkedSubjectSubtitle: 'Gallery Hall - 2025-05-01',
              description: marker.description,
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              maxWidth: 340,
              maxHeight: 360,
            ),
          ),
        ),
      );

      expect(find.text('North Plaza Marker'), findsOneWidget);
      expect(find.text('Artwork'), findsOneWidget);
      expect(find.text('Main Artwork'), findsOneWidget);
      expect(find.text('Gallery Hall - 2025-05-01'), findsOneWidget);
    },
  );

  testWidgets(
    'linked event and exhibition details can wrap onto a second line',
    (tester) async {
      final marker = _marker();
      const subtitle =
          'Kino Šiška, Ljubljana, Slovenia - 2026-08-14 -> 2026-08-15';

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 300,
            child: KubusMarkerOverlayCard(
              marker: marker,
              baseColor: Colors.teal,
              displayTitle: 'Ljubljana Night Art Walk',
              canPresentExhibition: false,
              linkedSubjectTypeLabel: 'Event',
              linkedSubjectTitle: 'Ljubljana Night Art Walk',
              linkedSubjectSubtitle: subtitle,
              description: marker.description,
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'View details',
              maxWidth: 300,
              maxHeight: 420,
            ),
          ),
        ),
      );

      final subtitleWidget = tester.widget<Text>(find.text(subtitle));
      expect(subtitleWidget.maxLines, isNull);
    },
  );

  testWidgets(
    'long description uses a compact floating-card preview budget',
    (tester) async {
      final marker = _marker();
      final artwork = _artwork();
      final longDescription = _buildWordSequence(220);

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description: longDescription,
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              maxWidth: 340,
              maxHeight: 360,
            ),
          ),
        ),
      );

      final descriptionFinder = find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            (widget.data?.startsWith('word001 word002 word003') ?? false),
      );

      expect(descriptionFinder, findsOneWidget);

      final descriptionWidget = tester.widget<Text>(descriptionFinder);
      final descriptionData = descriptionWidget.data ?? '';
      final words = descriptionData
          .split(RegExp(r'\s+'))
          .where((segment) => segment.trim().isNotEmpty)
          .length;

      expect(words, lessThanOrEqualTo(90));
      expect(descriptionData.length, lessThanOrEqualTo(703));
    },
  );

  testWidgets(
    'short description card does not expand to maximum height',
    (tester) async {
      final marker = _marker();
      final artwork = _artwork();

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description: 'Short preview.',
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              maxWidth: 340,
              maxHeight: 460,
            ),
          ),
        ),
      );

      final cardSize = tester.getSize(
        find.byKey(const ValueKey<String>('marker_overlay_card_surface')),
      );
      expect(cardSize.height, lessThan(460));
      expect(find.text('More info'), findsOneWidget);
    },
  );

  testWidgets(
    'long description stays bounded and keeps footer visible',
    (tester) async {
      final marker = _marker();
      final artwork = _artwork();

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description: _buildWordSequence(180),
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              actions: const [
                MarkerOverlayActionSpec(
                  icon: Icons.bookmark_border,
                  label: 'Save',
                  isActive: false,
                  activeColor: Colors.teal,
                ),
                MarkerOverlayActionSpec(
                  icon: Icons.share_outlined,
                  label: 'Share',
                  isActive: false,
                  activeColor: Colors.teal,
                ),
              ],
              maxWidth: 340,
              maxHeight: 360,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('More info'), findsOneWidget);
      final cardRect = tester.getRect(
        find.byKey(const ValueKey<String>('marker_overlay_card_surface')),
      );
      final primaryRect = tester.getRect(
        find.byKey(const ValueKey<String>('marker_overlay_primary_action')),
      );
      expect(primaryRect.bottom, lessThanOrEqualTo(cardRect.bottom));
    },
  );

  testWidgets(
    'footer actions are compact and narrow cards use icon-only secondary actions',
    (tester) async {
      final marker = _marker();
      final artwork = _artwork();

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 280,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description: 'Short preview.',
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              actions: const [
                MarkerOverlayActionSpec(
                  icon: Icons.bookmark_border,
                  label: 'Save',
                  isActive: false,
                  activeColor: Colors.teal,
                  tooltip: 'Save',
                ),
                MarkerOverlayActionSpec(
                  icon: Icons.share_outlined,
                  label: 'Share',
                  isActive: false,
                  activeColor: Colors.teal,
                  tooltip: 'Share',
                ),
                MarkerOverlayActionSpec(
                  icon: Icons.favorite_border,
                  label: 'Like',
                  isActive: false,
                  activeColor: Colors.teal,
                  tooltip: 'Like',
                ),
              ],
              maxWidth: 280,
              maxHeight: 380,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Save'), findsNothing);
      expect(find.text('Share'), findsNothing);
      expect(find.text('Like'), findsNothing);
      expect(find.byTooltip('Save'), findsOneWidget);
      expect(
        tester
            .getSize(
              find
                  .byKey(
                      const ValueKey<String>('marker_overlay_secondary_action'))
                  .first,
            )
            .height,
        MarkerOverlayCardMetrics.touchTargetHeight,
      );
      expect(
        tester
            .getSize(
              find.byKey(
                  const ValueKey<String>('marker_overlay_primary_action')),
            )
            .height,
        MarkerOverlayCardMetrics.touchTargetHeight,
      );
    },
  );

  testWidgets('no width of the card breaks the word for the kind',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.reset);
    var beside = 0;
    var under = 0;
    for (var width = 318.0; width <= 348; width++) {
      await tester.pumpWidget(_wrap(SizedBox(
        width: width,
        child: Builder(
          builder: (context) => KubusMarkerOverlayHelpers.buildOverlayCard(
            context: context,
            marker: _marker(),
            artwork: _artwork(),
            event: null,
            exhibition: null,
            baseColor: Colors.teal,
            canPresentExhibition: false,
            distanceText: '142.4 km',
            onClose: () {},
            onOpenDetails: () {},
            nearbyCount: 152,
            onNearby: () {},
            actions: const [],
            stackCount: 1,
            stackIndex: 0,
            maxCardHeight: 560,
          ),
        ),
      )));
      final kind = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text('Painting'), matching: find.byType(RichText)));
      expect(kind.size.height, lessThan(24), reason: '$width');
      find.text(' \u00b7 142.4 km').evaluate().isEmpty ? under++ : beside++;
    }
    expect(beside, greaterThan(0));
    expect(under, greaterThan(0));
  });

  testWidgets('distance badge renders when distance text is passed',
      (tester) async {
    final marker = _marker();
    final artwork = _artwork();

    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 340,
          child: KubusMarkerOverlayCard(
            marker: marker,
            artwork: artwork,
            baseColor: Colors.teal,
            displayTitle: artwork.title,
            canPresentExhibition: false,
            distanceText: '1.2 km',
            description: 'Short preview.',
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'More info',
            maxWidth: 340,
            maxHeight: 420,
          ),
        ),
      ),
    );

    expect(find.textContaining('1.2 km'), findsOneWidget);
  });

  testWidgets(
      'a cover whose first IPFS gateway failed moments ago loads from the next '
      'gateway instead of the placeholder', (tester) async {
    const cid = 'bafybeigdyrzt5sfp7udm7hu76uh7y26nf3efuylqabf3oclgtqy55fbzdi';
    addTearDown(KubusMediaFailureRegistry.shared.clear);
    // The card is reopened inside the failure window of the first gateway.
    final version = KubusCachedImage.versionTokenFromDate(
      _artwork().updatedAt,
    );
    String versioned(String url) =>
        KubusCachedImage.withStableVersion(url, version)!;
    KubusMediaFailureRegistry.shared.markFailed(
      versioned('https://dweb.link/ipfs/$cid'),
    );

    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 340,
          child: KubusMarkerOverlayCard(
            marker: _marker(),
            artwork: _artwork(),
            subjectImageUrl: 'ipfs://$cid',
            baseColor: Colors.teal,
            displayTitle: 'Artwork',
            canPresentExhibition: false,
            description: 'Short preview.',
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'More info',
            maxWidth: 340,
            maxHeight: 420,
          ),
        ),
      ),
    );

    final shown = tester
        .widgetList<Image>(find.byType(Image))
        .map((image) {
          final provider = image.image;
          return provider is ResizeImage ? provider.imageProvider : provider;
        })
        .whereType<NetworkImage>()
        .map((provider) => provider.url)
        .toList();
    expect(shown, contains(versioned('https://ipfs.io/ipfs/$cid')));
    expect(shown, isNot(contains(versioned('https://dweb.link/ipfs/$cid'))));
  });

  testWidgets('primary CTA foreground follows brightness contrast rule',
      (tester) async {
    Future<Color?> pumpAndReadColor(ThemeMode mode) async {
      final marker = _marker();
      final artwork = _artwork();
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artwork,
              baseColor: Colors.teal,
              displayTitle: artwork.title,
              canPresentExhibition: false,
              description: 'Short preview.',
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              maxWidth: 340,
              maxHeight: 420,
            ),
          ),
          themeMode: mode,
        ),
      );
      await tester.pumpAndSettle();
      final label = find.text('More info');
      final text = tester.widget<Text>(label);
      expect(text.style?.color,
          KubusFamilyColors.of(tester.element(label)).ground);
      return text.style?.color;
    }

    final light = (await pumpAndReadColor(ThemeMode.light))!;
    final dark = (await pumpAndReadColor(ThemeMode.dark))!;
    expect(light.computeLuminance(), greaterThan(dark.computeLuminance()));
  });

  testWidgets(
    'missing image uses fallback without stretching network image widget',
    (tester) async {
      final marker = _marker();
      final artworkWithoutImage = Artwork(
        id: 'art-no-image',
        title: 'No Image Artwork',
        artist: 'Artist',
        description: 'Description without a cover image.',
        imageUrl: '',
        position: const LatLng(46.0569, 14.5058),
        rewards: 0,
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 2),
        category: 'Painting',
      );

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 340,
            child: KubusMarkerOverlayCard(
              marker: marker,
              artwork: artworkWithoutImage,
              baseColor: Colors.teal,
              displayTitle: artworkWithoutImage.title,
              canPresentExhibition: false,
              description: artworkWithoutImage.description,
              onClose: () {},
              onPrimaryAction: () {},
              primaryActionLabel: 'More info',
              maxWidth: 340,
              maxHeight: 360,
            ),
          ),
        ),
      );

      expect(find.byType(KubusCachedImage), findsNothing);
      expect(find.byKey(const Key('marker_overlay_media')), findsOneWidget);
    },
  );
  testWidgets(
      'with no others there is no nearby link: the action is full width',
      (tester) async {
    Future<double> primaryWidth(int nearby) async {
      await tester.pumpWidget(_wrap(SizedBox(
          width: 348,
          child: KubusMarkerOverlayCard(
            marker: ArtMarker(
                id: 'work',
                name: 'Cyanometer',
                description: 'A column.',
                position: const LatLng(46, 14),
                type: ArtMarkerType.artwork,
                createdAt: DateTime(2026),
                createdBy: 'fixture'),
            displayTitle: 'Cyanometer',
            baseColor: Colors.teal,
            canPresentExhibition: false,
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel: 'View details',
            nearbyCount: nearby,
            onNearby: () {},
            maxHeight: 420,
            actions: const [],
          ))));
      await tester.pumpAndSettle();
      return tester
          .getSize(find
              .ancestor(
                  of: find.text('View details'),
                  matching: find.byType(FocusTraversalOrder))
              .first)
          .width;
    }

    final alone = await primaryWidth(0);
    expect(find.textContaining('nearby'), findsNothing);
    final withOthers = await primaryWidth(5);
    expect(find.text('5 more nearby'), findsOneWidget);
    expect(alone, greaterThan(withOthers + 100));
  });
}
