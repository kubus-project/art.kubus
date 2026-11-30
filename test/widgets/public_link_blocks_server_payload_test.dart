import 'dart:convert';

import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/detail/public_link_blocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The city row, fed the server's own bootstrap (contract 7.7, interface I1, ruling 25). The two payloads below are the
// output of lane B's public router at backend commit 83a1517a: `linkBlocksFor` in src/routes/seoPublicPages.js sets
// the city block's lists (lines 498-506), and `bootstrapLinks` in src/services/seoPublicPagesService.js writes
// `links.city` as { key, name, url, block: { institutions, artworks } } (lines 1639-1670). The router ran on a scratch
// export of that commit against a fake repository holding one city: River Memory and Stone Gate in Ljubljana, and
// Moderna galerija and Mestna galerija in Ljubljana, both with an own description so they are indexable (cityInstitutionIndexable).
// The fake ignores query parameters, so the institution page's `sameCityInstitutions` also lists its own institution; the
// real query excludes it (`i.id <> $self`). This test reads only the city row, which is not affected by that.
const String _artworkPayload =
    r'''{"version":2,"identity":{"type":"artwork","id":"11111111-1111-4111-8111-111111111111","locale":"en","canonicalPath":"/en/artworks/11111111-1111-4111-8111-111111111111"},"revision":"8cb660e0689de9127107d1818df596508debfca3d5d2b720038b17cf15799fa4","generatedAt":"2026-11-30T19:34:19.011Z","expiresAt":"2026-11-30T19:44:19.011Z","presentation":{"version":2,"type":"artwork","id":"11111111-1111-4111-8111-111111111111","locale":"en","canonicalPath":"/en/artworks/11111111-1111-4111-8111-111111111111","title":"River Memory","description":"A public installation tracing the changing relationship between the river and the city.","authorship":{"status":"attributed","name":"Maja Novak","verified":false},"primaryMedia":null,"place":{"label":"Ljubljana","name":null,"streetAddress":null,"postalCode":null,"city":null,"region":null,"country":null,"latitude":46.0569,"longitude":14.5058},"facts":[{"label":"Location","value":"Ljubljana"}],"itemCount":null,"related":[],"provenance":{"recordSource":null,"identifiers":[],"documentedBy":null},"profileKind":null,"dates":null,"freshnessRevision":"2026-07-12T10:30:00.000Z","links":{"city":{"key":"ljubljana","name":"Ljubljana","url":"/en/cities/ljubljana","block":{"institutions":[{"title":"Moderna galerija","subtitle":"Museum","url":"/en/institutions/55555555-5555-4555-8555-555555555555"},{"title":"Mestna galerija","subtitle":"Gallery","url":"/en/institutions/66666666-6666-4666-8666-666666666666"}],"artworks":[{"title":"Stone Gate","subtitle":"Luka Turk","url":"/en/artworks/44444444-4444-4444-8444-444444444444"}]}},"artist":{"name":"Maja Novak","url":"/en/profiles/22222222-2222-4222-8222-222222222222"},"nearbyArtworks":[],"moreByArtist":[],"institutionsWithArtwork":[],"nearbyInstitutions":[]}}}''';

const String _institutionPayload =
    r'''{"version":2,"identity":{"type":"institution","id":"55555555-5555-4555-8555-555555555555","locale":"en","canonicalPath":"/en/institutions/55555555-5555-4555-8555-555555555555"},"revision":"ce71f5f96134b4c9610e1a2acc50f8788f56a134a9fc48e9a78e5c99ca732c33","generatedAt":"2026-11-30T19:34:19.019Z","expiresAt":"2026-11-30T19:44:19.019Z","presentation":{"version":2,"type":"institution","id":"55555555-5555-4555-8555-555555555555","locale":"en","canonicalPath":"/en/institutions/55555555-5555-4555-8555-555555555555","title":"Moderna galerija","description":"A museum of modern art.","authorship":{"status":"unknown","name":null},"primaryMedia":null,"place":{"label":"Ljubljana","name":null,"streetAddress":null,"postalCode":null,"city":"Ljubljana","region":null,"country":null,"latitude":46.0535,"longitude":14.5083},"facts":[],"itemCount":null,"related":[],"provenance":{"recordSource":null,"identifiers":[],"documentedBy":null},"profileKind":"institution","dates":null,"freshnessRevision":"public-record","links":{"city":{"key":"ljubljana","name":"Ljubljana","url":"/en/cities/ljubljana","block":{"institutions":[{"title":"Mestna galerija","subtitle":"Gallery","url":"/en/institutions/66666666-6666-4666-8666-666666666666"}],"artworks":[{"title":"River Memory","subtitle":"Maja Novak","url":"/en/artworks/11111111-1111-4111-8111-111111111111"},{"title":"Stone Gate","subtitle":"Luka Turk","url":"/en/artworks/44444444-4444-4444-8444-444444444444"}]}},"sameCityInstitutions":[{"title":"Moderna galerija","subtitle":"Museum","url":"/en/institutions/55555555-5555-4555-8555-555555555555"},{"title":"Mestna galerija","subtitle":"Gallery","url":"/en/institutions/66666666-6666-4666-8666-666666666666"}],"artworksHere":[],"nearbyArtworks":[]}}}''';

const String _artworkId = '11111111-1111-4111-8111-111111111111';
const String _institutionId = '55555555-5555-4555-8555-555555555555';

/// Seeds the takeover with a server payload as the page's bootstrap does, inside its window.
PublicEntityTakeoverProvider _seeded(
  String raw, {
  required ShareEntityType type,
  required String id,
  required String path,
}) {
  final provider = PublicEntityTakeoverProvider();
  final target = ShareDeepLinkTarget(type: type, id: id, localeCode: 'en');
  final uri = Uri.parse(path);
  provider.seed(initialUri: uri, target: target);
  final payload = jsonDecode(raw) as Map<String, dynamic>;
  final generatedAt = DateTime.parse(payload['generatedAt'] as String).toUtc();
  final accepted = provider.validateBootstrap(
    raw: payload,
    initialUri: uri,
    target: target,
    now: generatedAt.add(const Duration(minutes: 1)),
  );
  expect(
    accepted,
    isNotNull,
    reason: 'the server payload passes the app bootstrap checks',
  );
  return provider;
}

void main() {
  setUp(() => PublicEntryNavigation.instance.resetForTest());
  tearDown(() => PublicEntryNavigation.instance.resetForTest());

  test(
      'an artwork page shows its city row with the institutions and artworks of the city',
      () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final provider = _seeded(
      _artworkPayload,
      type: ShareEntityType.artwork,
      id: _artworkId,
      path: '/en/artworks/$_artworkId',
    );

    final sections = publicArtworkLinkSections(
      links: provider.publicLinksForCanonicalPath(
        type: 'artwork',
        id: _artworkId,
        pathname: '/en/artworks/$_artworkId',
      ),
      l10n: l10n,
    );

    expect(sections.first.heading, l10n.publicLinksCity);
    final city = sections.first.items.single;
    expect(city.title, 'Ljubljana');
    expect(city.url, '/en/cities/ljubljana');
    expect(
      city.institutions.map((institution) => institution.title),
      ['Moderna galerija', 'Mestna galerija'],
    );
    expect(city.artworks.map((artwork) => artwork.title), ['Stone Gate']);
  });

  test('an institution page shows its city row, without its own institution',
      () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final provider = _seeded(
      _institutionPayload,
      type: ShareEntityType.institution,
      id: _institutionId,
      path: '/en/institutions/$_institutionId',
    );

    final sections = publicInstitutionLinkSections(
      links: provider.publicLinksForCanonicalPath(
        type: 'institution',
        id: _institutionId,
        pathname: '/en/institutions/$_institutionId',
      ),
      l10n: l10n,
    );

    expect(sections.first.heading, l10n.publicLinksCity);
    final city = sections.first.items.single;
    expect(city.title, 'Ljubljana');
    expect(
      city.institutions.map((institution) => institution.title),
      ['Mestna galerija'],
    );
    expect(
      city.artworks.map((artwork) => artwork.title),
      ['River Memory', 'Stone Gate'],
    );
  });

  testWidgets('the city row is on screen with its heading and name',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final provider = _seeded(
      _artworkPayload,
      type: ShareEntityType.artwork,
      id: _artworkId,
      path: '/en/artworks/$_artworkId',
    );
    final sections = publicArtworkLinkSections(
      links: provider.publicLinksForCanonicalPath(
        type: 'artwork',
        id: _artworkId,
        pathname: '/en/artworks/$_artworkId',
      ),
      l10n: l10n,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PublicLinkBlocks(sections: sections, onOpen: (_) {}),
          ),
        ),
      ),
    );

    expect(find.text(l10n.publicLinksCity), findsOneWidget);
    expect(find.text('Ljubljana'), findsOneWidget);
  });
}
