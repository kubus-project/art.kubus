import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/widgets/detail/public_link_blocks.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/public_entity_outcome_fakes.dart';

Map<String, dynamic> _row(String title, {String? url, String? subtitle}) => {
      'title': title,
      'url': url ?? '/en/artworks/${title.toLowerCase().replaceAll(' ', '-')}',
      if (subtitle != null) 'subtitle': subtitle,
    };

Map<String, dynamic> _artworkLinks() => {
      'artist': {'name': 'Rok', 'url': '/en/profiles/profile-1'},
      'city': {
        'key': 'ljubljana',
        'name': 'Ljubljana',
        'url': '/en/cities/ljubljana',
        'block': {
          'institutions': [
            _row(
              'Moderna galerija',
              url: '/en/institutions/inst-1',
              subtitle: 'Museum',
            ),
          ],
          'artworks': [_row('River Memory')],
        },
      },
      'nearbyArtworks': [_row('Stone Gate'), _row('Bridge')],
      'moreByArtist': <Object>[],
      'institutionsWithArtwork': [
        _row('Kubus Gallery', url: '/en/institutions/inst-2'),
      ],
      'nearbyInstitutions': [
        {'title': 'Bad link', 'url': 'https://evil.example/x'},
        {'url': '/en/institutions/inst-3'},
        _row('Nearby gallery', url: '/en/institutions/inst-3'),
      ],
    };

Future<AppLocalizations> _pumpWithL10n(
  WidgetTester tester,
  Widget child,
) async {
  late AppLocalizations l10n;
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          l10n = AppLocalizations.of(context)!;
          return Scaffold(body: SingleChildScrollView(child: child));
        },
      ),
    ),
  );
  await tester.pump();
  return l10n;
}

void main() {
  testWidgets('artwork blocks follow the contract order and omit empty ones',
      (tester) async {
    final l10n = await _pumpWithL10n(tester, const SizedBox.shrink());
    final sections = publicArtworkLinkSections(
      links: _artworkLinks(),
      l10n: l10n,
    );

    expect(
      sections.map((section) => section.heading),
      [
        l10n.publicLinksCity,
        l10n.publicLinksNearbyArtworks,
        l10n.publicLinksInstitutionsWithArtwork,
        l10n.publicLinksNearbyInstitutions,
      ],
      reason: 'city, nearby artworks, institutions with the artwork, nearby '
          'institutions; the empty more-by-artist block and the author row are not shown',
    );
    expect(
      sections.first.items.single.institutions.single.title,
      'Moderna galerija',
      reason: 'a city row carries its own institutions',
    );
    expect(
      sections.last.items.map((item) => item.title),
      ['Nearby gallery'],
      reason: 'a row with a foreign or missing title or address is dropped',
    );
  });

  testWidgets('a block shows at most six rows', (tester) async {
    final l10n = await _pumpWithL10n(tester, const SizedBox.shrink());
    final links = <String, dynamic>{
      'nearbyArtworks': [for (var i = 0; i < 9; i++) _row('Artwork $i')],
    };
    final sections = publicArtworkLinkSections(links: links, l10n: l10n);
    expect(sections.single.items, hasLength(kPublicLinkBlockLimit));
    expect(kPublicLinkBlockLimit, 6);
  });

  testWidgets('institution blocks follow the contract order', (tester) async {
    final l10n = await _pumpWithL10n(tester, const SizedBox.shrink());
    final sections = publicInstitutionLinkSections(
      links: {
        'city': {
          'key': 'maribor',
          'name': 'Maribor',
          'url': '/en/cities/maribor',
          'block': {
            'institutions': [_row('Umetnostna galerija')],
          },
        },
        'sameCityInstitutions': [_row('Other gallery')],
        'artworksHere': [_row('Here')],
        'nearbyArtworks': <Object>[],
      },
      l10n: l10n,
    );
    expect(
      sections.map((section) => section.heading),
      [
        l10n.publicLinksCity,
        l10n.publicLinksOtherInstitutionsInCity,
        l10n.publicLinksArtworksHere,
      ],
    );
  });

  test(
      'no server links means no blocks, and a city without rows is still a '
      'city row', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(publicArtworkLinkSections(links: null, l10n: l10n), isEmpty);
    // The server page links the city even when its block lists nothing (contract 3.2), so the row stays; this is
    // the server's own shape for such a city (bootstrapLinks, seoPublicPagesService.js).
    final sections = publicInstitutionLinkSections(
      links: {
        'city': {
          'key': 'koper',
          'name': 'Koper',
          'url': '/en/cities/koper',
          'block': {'institutions': <Object>[], 'artworks': <Object>[]},
        },
      },
      l10n: l10n,
    );
    expect(sections.map((section) => section.heading), [l10n.publicLinksCity]);
    expect(sections.single.items.single.title, 'Koper');
    expect(sections.single.items.single.url, '/en/cities/koper');
    expect(sections.single.items.single.institutions, isEmpty);
    expect(sections.single.items.single.artworks, isEmpty);
  });

  testWidgets('tapping a row reports the row it shows', (tester) async {
    final l10n = await _pumpWithL10n(tester, const SizedBox.shrink());
    final opened = <PublicLinkItem>[];
    await _pumpWithL10n(
      tester,
      PublicLinkBlocks(
        sections: [
          PublicLinkSection(
            heading: l10n.publicLinksNearbyArtworks,
            items: const [
              PublicLinkItem(
                title: 'Stone Gate',
                url: '/en/artworks/art-7',
                subtitle: 'Ljubljana',
              ),
            ],
          ),
        ],
        onOpen: opened.add,
      ),
    );

    expect(find.text(l10n.publicLinksNearbyArtworks), findsOneWidget);
    expect(find.text('Stone Gate'), findsOneWidget);
    expect(find.text('Ljubljana'), findsOneWidget);
    await tester.tap(find.text('Stone Gate'));
    await tester.pump();
    expect(opened.single.url, '/en/artworks/art-7');
  });

  testWidgets(
      'a city row opens the city block with its institutions and artworks',
      (tester) async {
    final l10n = await _pumpWithL10n(tester, const SizedBox.shrink());
    const city = PublicLinkItem(
      title: 'Ljubljana',
      url: '/en/cities/ljubljana',
      institutions: [
        PublicLinkItem(title: 'Moderna galerija', url: '/en/institutions/x'),
      ],
      artworks: [
        PublicLinkItem(title: 'River Memory', url: '/en/artworks/y'),
      ],
    );
    await _pumpWithL10n(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showPublicCityBlock(context, city),
          child: const Text('open city'),
        ),
      ),
    );

    await tester.tap(find.text('open city'));
    await tester.pumpAndSettle();

    expect(find.text('Ljubljana'), findsOneWidget);
    expect(find.text(l10n.publicLinksCityInstitutions), findsOneWidget);
    expect(find.text('Moderna galerija'), findsOneWidget);
    expect(find.text(l10n.publicLinksCityArtworks), findsOneWidget);
    expect(find.text('River Memory'), findsOneWidget);
  });

  testWidgets('a city with no rows opens a sheet that says nothing is listed',
      (tester) async {
    final l10n = await _pumpWithL10n(tester, const SizedBox.shrink());
    const city = PublicLinkItem(title: 'Koper', url: '/en/cities/koper');
    await _pumpWithL10n(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showPublicCityBlock(context, city),
          child: const Text('open city'),
        ),
      ),
    );

    await tester.tap(find.text('open city'));
    await tester.pumpAndSettle();

    expect(find.text('Koper'), findsOneWidget);
    expect(find.text(l10n.publicLinksCityEmpty), findsOneWidget);
    expect(find.text(l10n.publicLinksCityInstitutions), findsNothing);
    expect(find.text(l10n.publicLinksCityArtworks), findsNothing);
  });

  testWidgets('an artwork row opens that artwork in the app', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final takeover = PublicEntityTakeoverProvider();
    addTearDown(takeover.dispose);
    final pushes = <Route<dynamic>>[];

    await tester.pumpWidget(_opener(
      providers: publicArtworkProviders(
        artworkProvider: ArtworkProvider(
          backendApi: FailingArtworkBackendApi(publicArtworkNotFound),
        ),
        takeover: takeover,
      ),
      observer: _PushRecorder(pushes),
      item: const PublicLinkItem(
        title: 'Stone Gate',
        url: '/en/artworks/art-7',
      ),
    ));
    await tester.tap(find.text('open'));
    // The open awaits the artwork navigation before it pushes; a few frames let the route build. The screen has
    // entrance animations that never settle, so there is no pumpAndSettle here.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // The home route is the first push; the artwork route is the second.
    expect(pushes.length, 2);
    expect(find.byType(ArtDetailScreen), findsOneWidget);
    expect(
      tester.widget<ArtDetailScreen>(find.byType(ArtDetailScreen)).artworkId,
      'art-7',
    );
  });

  for (final (width, frame) in [
    (390.0, BottomSheet),
    (1440.0, KubusAlertDialog)
  ]) {
    testWidgets('a city row opens the city block in the app at $width',
        (tester) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final pushes = <Route<dynamic>>[];
      await tester.pumpWidget(_opener(
        providers: const <SingleChildWidget>[],
        observer: _PushRecorder(pushes),
        item: const PublicLinkItem(
          title: 'Ljubljana',
          url: '/en/cities/ljubljana',
          institutions: [
            PublicLinkItem(
                title: 'Moderna galerija', url: '/en/institutions/x'),
          ],
          artworks: [
            PublicLinkItem(title: 'River Memory', url: '/en/artworks/y'),
          ],
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final l10n =
          AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
      expect(find.byType(frame), findsOneWidget);
      expect(find.text('Ljubljana'), findsWidgets);
      expect(find.text(l10n.publicLinksCityInstitutions), findsOneWidget);
      expect(find.text('Moderna galerija'), findsOneWidget);
      expect(find.text(l10n.publicLinksCityArtworks), findsOneWidget);
      expect(find.text('River Memory'), findsOneWidget);

      // Its own words keep it, a tap beside it closes it.
      await tester.tap(find.text(l10n.publicLinksCityInstitutions));
      await tester.pumpAndSettle();
      expect(find.byType(frame), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byType(frame), findsNothing);
    });
  }

  testWidgets('an address that is not an entity route opens nothing',
      (tester) async {
    for (final url in ['/en/events/evt-1', '/en/artworks', '/en/artworks/']) {
      final pushes = <Route<dynamic>>[];
      await tester.pumpWidget(_opener(
        providers: const <SingleChildWidget>[],
        observer: _PushRecorder(pushes),
        item: PublicLinkItem(title: 'Row', url: url),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(pushes.length, 1, reason: '$url pushes nothing but the home');
      expect(find.byType(BottomSheet), findsNothing, reason: url);
      expect(find.byType(KubusAlertDialog), findsNothing, reason: url);
    }
  });
}

/// A screen with one button that opens [item] through [openPublicLinkItem], as a link row does.
Widget _opener({
  required List<SingleChildWidget> providers,
  required NavigatorObserver observer,
  required PublicLinkItem item,
}) {
  final app = MaterialApp(
    // A fresh navigator per call: a NavigatorObserver is read only when the navigator is created.
    key: UniqueKey(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    navigatorObservers: [observer],
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => unawaited(openPublicLinkItem(context, item)),
          child: const Text('open'),
        ),
      ),
    ),
  );
  // MultiProvider asserts on an empty list; a city or a non-route needs no providers.
  return providers.isEmpty
      ? app
      : MultiProvider(providers: providers, child: app);
}

/// Keeps every route the navigator pushes, in order.
class _PushRecorder extends NavigatorObserver {
  _PushRecorder(this.pushes);

  final List<Route<dynamic>> pushes;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes.add(route);
  }
}
