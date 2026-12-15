import 'dart:async';

import 'package:art_kubus/services/app_bootstrap_service.dart';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test('optional list preloads wait only for the matching public entry',
      () async {
    final provider = PublicEntityTakeoverProvider();
    addTearDown(provider.dispose);
    provider.seed(
      initialUri: Uri.parse('/en/artworks/art-42'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-42',
        localeCode: 'en',
      ),
    );
    expect(provider.target, isNotNull);
    var calls = 0;
    final pending = const AppBootstrapService()
        .waitForPublicDetail(provider)
        .then((_) => calls++);
    await provider.markArtworkReady('different');
    await Future<void>.delayed(Duration.zero);
    expect(calls, 0);
    await provider.markArtworkReady('art-42');
    await pending;
    expect(calls, 1);
    await const AppBootstrapService().waitForPublicDetail(provider);
  });

  test('a failed or missing public entry cannot strand list preloads',
      () async {
    final provider = PublicEntityTakeoverProvider();
    addTearDown(provider.dispose);
    const service = AppBootstrapService();
    await service.waitForPublicDetail(provider);
    provider.seed(
      initialUri: Uri.parse('/en/artworks/art-42'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-42',
        localeCode: 'en',
      ),
    );
    final pending = service.waitForPublicDetail(provider);
    await provider.markEntityFailed(ShareEntityType.artwork, 'art-42');
    await pending.timeout(const Duration(seconds: 1));
  });

  test('a restored in-app entity retains desktop shell presentation', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-42',
      localeCode: 'en',
    );
    provider.seed(
      initialUri: Uri.parse('/en/artworks/art-42'),
      target: target,
      restoreDesktopShell: true,
    );
    expect(provider.restoreDesktopShell, isTrue);
    provider.seed(initialUri: Uri.parse('/en/artworks/art-42'), target: target);
    expect(provider.restoreDesktopShell, isFalse);
    navigation.resetForTest();
  });

  test('a normalized share entry retains its original browser route', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    provider.seed(
      initialUri: Uri.parse('/en/artworks/art-42?lang=en#details'),
      entryUri: Uri.parse('/a/art-42?lang=en#details'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-42',
        localeCode: 'en',
      ),
    );
    expect(provider.target?.path, '/en/artworks/art-42');
    expect(navigation.pendingEntryUrl, '/a/art-42?lang=en#details');
    navigation.resetForTest();
  });

  test('keeps the frozen startup fragment and consumes it only once', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    navigation.captureStartupBrowserRoute(
      Uri.parse('https://app.example/en/artworks/art-42?ref=launch#details'),
    );
    final provider = PublicEntityTakeoverProvider();
    provider.seed(
      initialUri: Uri.parse('/en/artworks/art-42?ref=launch'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-42',
        localeCode: 'en',
      ),
    );

    expect(provider.returnRouteForArtwork('art-42'),
        '/en/artworks/art-42?ref=launch#details');

    provider.seed(
      initialUri: Uri.parse('/en/artworks/art-43?ref=next'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-43',
        localeCode: 'en',
      ),
    );
    expect(provider.returnRouteForArtwork('art-43'),
        '/en/artworks/art-43?ref=next');
    expect(
        navigation.takeStartupBrowserRouteFor('/en/artworks/art-43'), isNull);
    navigation.resetForTest();
  });

  test('a restored entity re-arms the entry its screen released', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.collection,
      id: 'c1',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/collections/c1');

    provider.seed(initialUri: uri, target: target);
    expect(navigation.pendingEntryUrl, '/en/collections/c1');

    // The visitor moved on: the entity screen left and released its entry.
    navigation.abandonEntry(ShareEntityType.collection, 'c1');
    expect(navigation.pendingEntryUrl, isNull);

    // Browser Back restores the page: the same target is seeded again.
    provider.seed(initialUri: uri, target: target);
    expect(navigation.pendingEntryUrl, '/en/collections/c1',
        reason: 'the restored page must keep its address while it loads');
    navigation.resetForTest();
  });

  test('seeds only an exact localized canonical artwork pathname', () {
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-42',
      localeCode: 'en',
    );

    provider.seed(
      initialUri: Uri.parse('/en/artworks/art-42?ref=search#details'),
      target: target,
    );

    expect(provider.target?.type, 'artwork');
    expect(provider.target?.id, 'art-42');
    expect(provider.target?.path, '/en/artworks/art-42');
    expect(
      provider.returnRouteForArtwork('art-42'),
      '/en/artworks/art-42?ref=search#details',
    );
  });

  test('rejects compact and mismatched targets; supports public collectible',
      () {
    final compact = PublicEntityTakeoverProvider();
    compact.seed(
      initialUri: Uri.parse('/a/art-42'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-42',
      ),
    );
    expect(compact.target, isNull);

    final mismatch = PublicEntityTakeoverProvider();
    mismatch.seed(
      initialUri: Uri.parse('/en/artworks/different'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-42',
        localeCode: 'en',
      ),
    );
    expect(mismatch.target, isNull);

    final profile = PublicEntityTakeoverProvider();
    profile.seed(
      initialUri: Uri.parse('/en/profiles/user-1'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.profile,
        id: 'user-1',
        localeCode: 'en',
      ),
    );
    expect(profile.target?.type, 'profile');

    final collectible = PublicEntityTakeoverProvider();
    collectible.seed(
      initialUri: Uri.parse('/en/collectibles/nft-1'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.nft,
        id: 'nft-1',
        localeCode: 'en',
      ),
    );
    if (!AppConfig.enableWeb3) {
      expect(collectible.target, isNull);
      return;
    }
    expect(collectible.target?.type, 'collectible');
    expect(collectible.target?.path, '/en/collectibles/nft-1');
  });

  test('covers the localized public-read entity route matrix', () {
    const cases = <(ShareEntityType, String, String)>[
      (ShareEntityType.profile, 'profiles', 'profili'),
      (ShareEntityType.event, 'events', 'dogodki'),
      (ShareEntityType.exhibition, 'exhibitions', 'razstave'),
      (ShareEntityType.collection, 'collections', 'zbirke'),
      (ShareEntityType.post, 'posts', 'objave'),
      (ShareEntityType.marker, 'map', 'zemljevid'),
      (ShareEntityType.institution, 'institutions', 'institucije'),
    ];

    for (final (type, english, slovenian) in cases) {
      for (final (locale, segment) in <(String, String)>[
        ('en', english),
        ('sl', slovenian),
      ]) {
        final provider = PublicEntityTakeoverProvider();
        provider.seed(
          initialUri: Uri.parse('/$locale/$segment/entity-1'),
          target: ShareDeepLinkTarget(
            type: type,
            id: 'entity-1',
            localeCode: locale,
          ),
        );
        expect(provider.target?.id, 'entity-1');
      }
    }
  });

  test('public presentation requires matching canonical type ID and path', () {
    final provider = PublicEntityTakeoverProvider();
    provider.seed(
      initialUri: Uri.parse('/sl/profili/profile-9?source=qr'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.profile,
        id: 'profile-9',
        localeCode: 'sl',
      ),
    );

    expect(
      provider.matchesCanonicalPath(
        type: 'profile',
        id: 'profile-9',
        pathname: '/sl/profili/profile-9',
      ),
      isTrue,
    );
    expect(
      provider.matchesCanonicalPath(
        type: 'event',
        id: 'profile-9',
        pathname: '/sl/profili/profile-9',
      ),
      isFalse,
    );
    expect(
      provider.matchesCanonicalPath(
        type: 'profile',
        id: 'different',
        pathname: '/sl/profili/profile-9',
      ),
      isFalse,
    );
    expect(
      provider.matchesCanonicalPath(
        type: 'profile',
        id: 'profile-9',
        pathname: '/en/profiles/profile-9',
      ),
      isFalse,
    );
  });

  test(
    'readiness accepts only the matching artwork after caller paint',
    () async {
      final provider = PublicEntityTakeoverProvider();
      provider.seed(
        initialUri: Uri.parse('/sl/umetnine/art-42'),
        target: const ShareDeepLinkTarget(
          type: ShareEntityType.artwork,
          id: 'art-42',
          localeCode: 'sl',
        ),
      );

      await provider.markArtworkReady('different');
      expect(provider.isReady, isFalse);

      final ready = provider.markArtworkReady('art-42');
      expect(provider.isReady, isTrue);
      await ready;
      expect(provider.isReady, isTrue);
    },
  );

  test(
    'accepts a fresh bootstrap only when identity and canonical path match',
    () {
      final provider = PublicEntityTakeoverProvider();
      const target = ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'art-42',
        localeCode: 'en',
      );
      final now = DateTime.utc(2026, 9, 23, 12);
      provider.seed(
        initialUri: Uri.parse('/en/artworks/art-42?from=search#details'),
        target: target,
      );
      final presentation = <String, dynamic>{
        'version': 1,
        'type': 'artwork',
        'id': 'art-42',
        'locale': 'en',
        'canonicalPath': '/en/artworks/art-42',
        'title': 'River Memory',
      };
      final payload = <String, dynamic>{
        'version': 1,
        'identity': <String, dynamic>{
          'type': 'artwork',
          'id': 'art-42',
          'locale': 'en',
          'canonicalPath': '/en/artworks/art-42',
        },
        'revision': List.filled(64, 'a').join(),
        'generatedAt': now.toIso8601String(),
        'expiresAt': now.add(const Duration(minutes: 10)).toIso8601String(),
        'presentation': presentation,
      };

      expect(
        provider.validateBootstrap(
          raw: payload,
          initialUri: Uri.parse('/en/artworks/art-42?from=search#details'),
          target: target,
          now: now,
        )?['presentation']['title'],
        'River Memory',
      );
      expect(
        provider.validateBootstrap(
          raw: payload,
          initialUri: Uri.parse('/en/artworks/other'),
          target: target,
          now: now,
        ),
        isNull,
      );
      expect(provider.bootstrap, isNull);
    },
  );

  test('public place label requires validated exact canonical presentation',
      () {
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.profile,
      id: 'profile-9',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/profiles/profile-9');
    final now = DateTime.now().toUtc();
    provider.seed(initialUri: uri, target: target);
    provider.validateBootstrap(
      raw: <String, dynamic>{
        'version': 1,
        'identity': <String, dynamic>{
          'type': 'profile',
          'id': 'profile-9',
          'locale': 'en',
          'canonicalPath': uri.path,
        },
        'revision': List.filled(64, 'c').join(),
        'generatedAt': now.toIso8601String(),
        'expiresAt': now.add(const Duration(minutes: 10)).toIso8601String(),
        'presentation': <String, dynamic>{
          'version': 1,
          'type': 'profile',
          'id': 'profile-9',
          'locale': 'en',
          'canonicalPath': uri.path,
          'place': <String, dynamic>{'label': 'Ljubljana'},
        },
      },
      initialUri: uri,
      target: target,
      now: now,
    );

    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'profile',
        id: 'profile-9',
        pathname: uri.path,
      ),
      'Ljubljana',
    );
    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'profile',
        id: 'another-profile',
        pathname: uri.path,
      ),
      isNull,
    );
    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'event',
        id: 'profile-9',
        pathname: uri.path,
      ),
      isNull,
    );
    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'profile',
        id: 'profile-9',
        pathname: '/sl/profili/profile-9',
      ),
      isNull,
    );
  });

  test('artwork context uses the validated public place label', () {
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'artwork-5',
      localeCode: 'sl',
    );
    final uri = Uri.parse('/sl/umetnine/artwork-5');
    final now = DateTime.now().toUtc();
    provider.seed(initialUri: uri, target: target);
    provider.validateBootstrap(
      raw: <String, dynamic>{
        'version': 1,
        'identity': <String, dynamic>{
          'type': 'artwork',
          'id': 'artwork-5',
          'locale': 'sl',
          'canonicalPath': uri.path,
        },
        'revision': List.filled(64, 'd').join(),
        'generatedAt': now.toIso8601String(),
        'expiresAt': now.add(const Duration(minutes: 10)).toIso8601String(),
        'presentation': <String, dynamic>{
          'version': 1,
          'type': 'artwork',
          'id': 'artwork-5',
          'locale': 'sl',
          'canonicalPath': uri.path,
          'place': <String, dynamic>{'label': 'Ljubljana'},
        },
      },
      initialUri: uri,
      target: target,
      now: now,
    );

    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'artwork',
        id: 'artwork-5',
        pathname: uri.path,
      ),
      'Ljubljana',
    );
    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'artwork',
        id: 'artwork-5',
        pathname: '/en/artworks/artwork-5',
      ),
      isNull,
    );
  });

  test(
    'rejects wrong type, locale, unsupported version, malformed, and expired bootstraps',
    () {
      final provider = PublicEntityTakeoverProvider();
      const target = ShareDeepLinkTarget(
        type: ShareEntityType.event,
        id: 'event-7',
        localeCode: 'sl',
      );
      final uri = Uri.parse('/sl/dogodki/event-7');
      provider.seed(initialUri: uri, target: target);
      final now = DateTime.utc(2026, 9, 23, 12);
      Map<String, dynamic> payload({
        int version = 1,
        String type = 'event',
        String locale = 'sl',
        String id = 'event-7',
        String expires = '2026-09-23T12:10:00Z',
      }) =>
          <String, dynamic>{
            'version': version,
            'identity': <String, dynamic>{
              'type': type,
              'id': id,
              'locale': locale,
              'canonicalPath': '/sl/dogodki/event-7',
            },
            'revision': List.filled(64, 'b').join(),
            'generatedAt': '2026-09-23T12:00:00Z',
            'expiresAt': expires,
            'presentation': <String, dynamic>{
              'version': version,
              'type': type,
              'id': id,
              'locale': locale,
              'canonicalPath': '/sl/dogodki/event-7',
            },
          };
      for (final raw in <Map<String, dynamic>>[
        payload(type: 'artwork'),
        payload(locale: 'en'),
        payload(version: 3),
        payload(expires: '2026-09-23T11:59:00Z'),
        <String, dynamic>{'version': 1},
      ]) {
        expect(
          provider.validateBootstrap(
            raw: raw,
            initialUri: uri,
            target: target,
            now: now,
          ),
          isNull,
        );
      }
      expect(
        provider.validateBootstrap(
          raw: payload(version: 2),
          initialUri: uri,
          target: target,
          now: now,
        ),
        isNotNull,
      );
    },
  );

  testWidgets(
      'protected-action return route keeps the canonical URL only for its entity',
      (tester) async {
    final provider = PublicEntityTakeoverProvider()
      ..seed(
        initialUri: Uri.parse('/en/posts/post-7?ref=feed#comments'),
        target: const ShareDeepLinkTarget(
          type: ShareEntityType.post,
          id: 'post-7',
          localeCode: 'en',
        ),
      );
    late BuildContext withProvider;
    late BuildContext withoutProvider;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Column(children: [
        Builder(builder: (context) {
          withoutProvider = context;
          return const SizedBox();
        }),
        ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: provider,
          child: Builder(builder: (context) {
            withProvider = context;
            return const SizedBox();
          }),
        ),
      ]),
    ));

    String route(BuildContext context, ShareEntityType type, String id) =>
        PublicEntityTakeoverProvider.returnRouteOr(
            context, type, id, '/fallback/$id');

    expect(route(withProvider, ShareEntityType.post, 'post-7'),
        '/en/posts/post-7?ref=feed#comments');
    expect(route(withProvider, ShareEntityType.post, 'post-8'),
        '/fallback/post-8');
    expect(route(withProvider, ShareEntityType.profile, 'post-7'),
        '/fallback/post-7');
    expect(route(withoutProvider, ShareEntityType.post, 'post-7'),
        '/fallback/post-7');
  });

  test('a failed lookup reports failure once, only for its pending entity', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.profile,
      id: 'p1',
      localeCode: 'en',
    );
    provider.seed(initialUri: Uri.parse('/en/profiles/p1'), target: target);

    unawaited(provider.markEntityFailed(ShareEntityType.profile, 'other'));
    expect(provider.isFailed, isFalse,
        reason: 'another entity cannot fail this takeover');

    unawaited(provider.markEntityFailed(ShareEntityType.profile, 'p1'));
    unawaited(provider.markEntityFailed(ShareEntityType.profile, 'p1'));
    expect(provider.isFailed, isTrue);
    expect(provider.isReady, isFalse);
    // The failed entity keeps its canonical address: it was not abandoned.
    expect(navigation.pendingEntryUrl, '/en/profiles/p1');
    expect(provider.returnRouteFor(ShareEntityType.profile, 'p1'),
        '/en/profiles/p1');
    navigation.resetForTest();
  });

  test('a failure never follows a ready entity', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    provider.seed(
      initialUri: Uri.parse('/en/map/m1'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.marker,
        id: 'm1',
        localeCode: 'en',
      ),
    );
    unawaited(provider.markEntityReady(ShareEntityType.marker, 'm1'));
    expect(provider.isReady, isTrue);

    unawaited(provider.markEntityFailed(ShareEntityType.marker, 'm1'));
    expect(provider.isFailed, isFalse);
    navigation.resetForTest();
  });

  test('a marker entry keeps the entity URL through readiness and failure', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.marker,
      id: 'm2',
      localeCode: 'sl',
    );
    provider.seed(initialUri: Uri.parse('/sl/zemljevid/m2'), target: target);

    // Success: the marker opens and the entry is ready; the address stays on
    // the entity URL, not the locale-free /map shell route.
    expect(navigation.pendingEntryUrl, '/sl/zemljevid/m2');
    unawaited(provider.markEntityReady(ShareEntityType.marker, 'm2'));
    expect(navigation.pendingEntryUrl, '/sl/zemljevid/m2');
    expect(provider.returnRouteFor(ShareEntityType.marker, 'm2'),
        '/sl/zemljevid/m2');
    navigation.resetForTest();
  });

  test('a not-found profile resolves its pending takeover, never fails it', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.profile,
      id: 'p2',
      localeCode: 'en',
    );
    provider.seed(initialUri: Uri.parse('/en/profiles/p2'), target: target);

    unawaited(
        provider.markEntityResolvedNotFound(ShareEntityType.profile, 'other'));
    expect(provider.isResolvedNotFound, isFalse,
        reason: 'another entity cannot resolve this takeover');

    unawaited(
        provider.markEntityResolvedNotFound(ShareEntityType.profile, 'p2'));
    unawaited(
        provider.markEntityResolvedNotFound(ShareEntityType.profile, 'p2'));
    expect(provider.isResolvedNotFound, isTrue);
    expect(provider.isFailed, isFalse, reason: 'not found is not a failure');
    expect(provider.isReady, isFalse);

    // Once resolved, neither a failure nor a ready signal follows it.
    unawaited(provider.markEntityFailed(ShareEntityType.profile, 'p2'));
    unawaited(provider.markEntityReady(ShareEntityType.profile, 'p2'));
    expect(provider.isFailed, isFalse);
    expect(provider.isReady, isFalse);
    // The entity keeps its canonical address.
    expect(navigation.pendingEntryUrl, '/en/profiles/p2');
    expect(provider.returnRouteFor(ShareEntityType.profile, 'p2'),
        '/en/profiles/p2');
    navigation.resetForTest();
  });

  test('a failed takeover is never resolved as not found', () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    provider.seed(
      initialUri: Uri.parse('/en/profiles/p3'),
      target: const ShareDeepLinkTarget(
        type: ShareEntityType.profile,
        id: 'p3',
        localeCode: 'en',
      ),
    );
    unawaited(provider.markEntityFailed(ShareEntityType.profile, 'p3'));
    expect(provider.isFailed, isTrue);

    unawaited(
        provider.markEntityResolvedNotFound(ShareEntityType.profile, 'p3'));
    expect(provider.isResolvedNotFound, isFalse);
    navigation.resetForTest();
  });

  test('the takeover target carries the locale of its canonical path', () {
    for (final (locale, segment) in <(String, String)>[
      ('en', 'artworks'),
      ('sl', 'umetnine'),
    ]) {
      final provider = PublicEntityTakeoverProvider();
      provider.seed(
        initialUri: Uri.parse('/$locale/$segment/art-1'),
        target: ShareDeepLinkTarget(
          type: ShareEntityType.artwork,
          id: 'art-1',
          localeCode: locale,
        ),
      );
      expect(provider.target?.locale, locale);
    }
  });
}
