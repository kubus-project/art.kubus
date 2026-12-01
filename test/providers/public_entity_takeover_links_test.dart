import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/public_entity_takeover_ready.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'link blocks are read only for the exact seeded entity, on a valid bootstrap',
      () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-42',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/artworks/art-42');
    final now = DateTime.now().toUtc();
    provider.seed(initialUri: uri, target: target);

    provider.validateBootstrap(
      raw: <String, dynamic>{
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
        'presentation': <String, dynamic>{
          'version': 1,
          'type': 'artwork',
          'id': 'art-42',
          'locale': 'en',
          'canonicalPath': '/en/artworks/art-42',
          'links': <String, dynamic>{
            'nearbyArtworks': [
              {'title': 'Stone Gate', 'url': '/en/artworks/art-1'},
            ],
          },
        },
      },
      initialUri: uri,
      target: target,
      now: now,
    );

    final links = provider.publicLinksForCanonicalPath(
      type: 'artwork',
      id: 'art-42',
      pathname: '/en/artworks/art-42',
    );
    expect(links?['nearbyArtworks'], isA<List<dynamic>>());
    expect(
      provider.publicLinksForCanonicalPath(
        type: 'artwork',
        id: 'art-42',
        pathname: '/en/artworks/other',
      ),
      isNull,
      reason: 'another address never shows this entity blocks',
    );
    expect(
      provider.publicLinksForCanonicalPath(
        type: 'artwork',
        id: 'art-43',
        pathname: '/en/artworks/art-43',
      ),
      isNull,
      reason: 'another entity never shows these blocks',
    );
    navigation.resetForTest();
  });

  test(
      'link blocks and the first-frame place stay on the screen after the bootstrap expires (ruling 26)',
      () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-44',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/artworks/art-44');
    provider.seed(initialUri: uri, target: target);
    // The payload is accepted at its own time, eleven minutes before the real clock: validateBootstrap refuses it
    // only while it is fresh, and the reads below use the real clock, after its ten-minute window has closed.
    final generated = DateTime.now().toUtc().subtract(
          const Duration(minutes: 11),
        );

    final accepted = provider.validateBootstrap(
      raw: <String, dynamic>{
        'version': 2,
        'identity': <String, dynamic>{
          'type': 'artwork',
          'id': 'art-44',
          'locale': 'en',
          'canonicalPath': '/en/artworks/art-44',
        },
        'revision': List.filled(64, 'c').join(),
        'generatedAt': generated.toIso8601String(),
        'expiresAt':
            generated.add(const Duration(minutes: 10)).toIso8601String(),
        'presentation': <String, dynamic>{
          'version': 2,
          'type': 'artwork',
          'id': 'art-44',
          'locale': 'en',
          'canonicalPath': '/en/artworks/art-44',
          'place': <String, dynamic>{'label': 'Ljubljana'},
          'links': <String, dynamic>{
            'nearbyArtworks': [
              {'title': 'Stone Gate', 'url': '/en/artworks/art-1'},
            ],
          },
        },
      },
      initialUri: uri,
      target: target,
      now: generated.add(const Duration(seconds: 1)),
    );
    expect(accepted, isNotNull, reason: 'the payload is fresh when it arrives');

    final links = provider.publicLinksForCanonicalPath(
      type: 'artwork',
      id: 'art-44',
      pathname: '/en/artworks/art-44',
    );
    expect(
      links?['nearbyArtworks'],
      isA<List<dynamic>>(),
      reason: 'a rebuild after the ten minutes still shows the link blocks',
    );
    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'artwork',
        id: 'art-44',
        pathname: '/en/artworks/art-44',
      ),
      'Ljubljana',
      reason: 'the first-frame place of the same screen is kept too',
    );
    navigation.resetForTest();
  });

  test(
      'an expired startup snapshot is not served once another entity takes the entry (ruling 26)',
      () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-45',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/artworks/art-45');
    provider.seed(initialUri: uri, target: target);
    // Accepted at its own time, then expired before the reads below.
    final generated =
        DateTime.now().toUtc().subtract(const Duration(minutes: 25));
    provider.validateBootstrap(
      raw: _startupPayload('art-45', generated),
      initialUri: uri,
      target: target,
      now: generated.add(const Duration(seconds: 1)),
    );

    expect(
      _nearbyLinks(provider, 'art-45', '/en/artworks/art-45'),
      isNotNull,
      reason: 'the screen that shows the entity keeps its blocks after expiry',
    );

    navigation.setEntry(
      type: ShareEntityType.artwork,
      entityId: 'art-99',
      browserRoute: '/en/artworks/art-99',
      shellRoute: ShellRoutes.main,
    );
    expect(
      _nearbyLinks(provider, 'art-45', '/en/artworks/art-45'),
      isNull,
      reason: 'a visit after the screen left reads live data, not the snapshot',
    );
    navigation.resetForTest();
  });

  testWidgets(
      'an expired startup snapshot is not served once its arrival screen has left and its entry is retired (ruling 26)',
      (tester) async {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final start = DateTime.utc(2026, 12, 1, 10);
    var now = start;
    navigation.clock = () => now;
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-48',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/artworks/art-48');
    provider.seed(initialUri: uri, target: target);
    provider.validateBootstrap(
      raw: _startupPayload('art-48', start),
      initialUri: uri,
      target: target,
      now: start,
    );
    const pathname = '/en/artworks/art-48';
    await tester.pumpWidget(
      MaterialApp(
        home: const PublicEntityTakeoverReady(
          key: ValueKey('arrival'),
          type: ShareEntityType.artwork,
          entityId: 'art-48',
          signalReady: false,
          child: SizedBox.shrink(),
        ),
      ),
    );

    // The address bar reads the arrival entry while its screen is the top screen; the browser's URL observer does
    // this on every route change, and it marks the entry as shown.
    now = start.add(const Duration(minutes: 25));
    expect(
      navigation.visibleEntityUrl,
      isNotNull,
      reason: 'the arrival screen is the top screen',
    );
    expect(
      _nearbyLinks(provider, 'art-48', pathname),
      isNotNull,
      reason: 'the arrival screen keeps its blocks after the snapshot expired',
    );

    // The visitor leaves the entity: its route is replaced, the screen is disposed, and its claim releases the
    // shown entry, which is retired once no screen is left for it.
    Navigator.of(tester.element(find.byKey(const ValueKey('arrival'))))
        .pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('arrival')),
      findsNothing,
      reason: 'the arrival screen has left',
    );
    expect(
      navigation.entryOwns('art-48'),
      isFalse,
      reason: 'the retired entry no longer names the entity',
    );
    expect(
      _nearbyLinks(provider, 'art-48', pathname),
      isNull,
      reason: 'a visit after the screen left reads live data, not the snapshot',
    );
    navigation.resetForTest();
  });

  testWidgets(
      'a second screen for an expired entity is a new visit and reads live data; the screen beneath it keeps its blocks while it is the only one (ruling 26)',
      (tester) async {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final start = DateTime.utc(2026, 12, 1, 10);
    var now = start;
    navigation.clock = () => now;
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-47',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/artworks/art-47');
    provider.seed(initialUri: uri, target: target);
    provider.validateBootstrap(
      raw: _startupPayload('art-47', start),
      initialUri: uri,
      target: target,
      now: start,
    );
    const pathname = '/en/artworks/art-47';
    Widget app({Locale locale = const Locale('en')}) => MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('sl')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const PublicEntityTakeoverReady(
            key: ValueKey('first'),
            type: ShareEntityType.artwork,
            entityId: 'art-47',
            signalReady: false,
            child: SizedBox.shrink(),
          ),
        );

    await tester.pumpWidget(app());
    // The visit that arrived on the entity is claimed before the snapshot expires.
    now = start.add(const Duration(minutes: 25));
    expect(
      _nearbyLinks(provider, 'art-47', pathname),
      isNotNull,
      reason: 'the screen already showing the entity keeps its blocks',
    );

    // A language change re-claims the screen's URL; it is still the same visit.
    await tester.pumpWidget(app(locale: const Locale('sl')));
    expect(
      _nearbyLinks(provider, 'art-47', pathname),
      isNotNull,
      reason: 'a language change keeps the visit time of the screen',
    );

    // A second screen for the same entity, stacked above the first, opened after expiry.
    final firstContext = tester.element(
      find.byKey(const ValueKey('first')),
    );
    Navigator.of(firstContext).push(
      MaterialPageRoute<void>(
        builder: (_) => const PublicEntityTakeoverReady(
          key: ValueKey('second'),
          type: ShareEntityType.artwork,
          entityId: 'art-47',
          signalReady: false,
          child: SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('second')),
      findsOneWidget,
      reason: 'the stacked screen is on screen',
    );
    expect(
      _nearbyLinks(provider, 'art-47', pathname),
      isNull,
      reason: 'the stacked visit reads live data, not the expired snapshot',
    );

    // Back on the first screen, which is alone again, the blocks are served again.
    Navigator.of(tester.element(find.byKey(const ValueKey('second')))).pop();
    await tester.pumpAndSettle();
    expect(
      _nearbyLinks(provider, 'art-47', pathname),
      isNotNull,
      reason:
          'the screen beneath serves its blocks once the stacked screen has gone',
    );
    navigation.resetForTest();
  });

  test(
      'a restored visit to the same entity applies the expiry of the startup snapshot again',
      () {
    final navigation = PublicEntryNavigation.instance;
    navigation.resetForTest();
    final provider = PublicEntityTakeoverProvider();
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'art-46',
      localeCode: 'en',
    );
    final uri = Uri.parse('/en/artworks/art-46');
    provider.seed(initialUri: uri, target: target);
    final generated =
        DateTime.now().toUtc().subtract(const Duration(minutes: 25));
    provider.validateBootstrap(
      raw: _startupPayload('art-46', generated),
      initialUri: uri,
      target: target,
      now: generated.add(const Duration(seconds: 1)),
    );

    // The browser history returns to the same entity: the same target is seeded again.
    provider.seed(initialUri: uri, target: target);
    expect(
      _nearbyLinks(provider, 'art-46', '/en/artworks/art-46'),
      isNull,
      reason: 'the restored page reads live data once the snapshot expired',
    );
    navigation.resetForTest();
  });
}

/// A server payload (version 2) for [id] generated at [generated], with a 20-minute lifetime (the server's value).
Map<String, dynamic> _startupPayload(String id, DateTime generated) {
  return <String, dynamic>{
    'version': 2,
    'identity': <String, dynamic>{
      'type': 'artwork',
      'id': id,
      'locale': 'en',
      'canonicalPath': '/en/artworks/$id',
    },
    'revision': List.filled(64, 'd').join(),
    'generatedAt': generated.toIso8601String(),
    'expiresAt': generated.add(const Duration(minutes: 20)).toIso8601String(),
    'presentation': <String, dynamic>{
      'version': 2,
      'type': 'artwork',
      'id': id,
      'locale': 'en',
      'canonicalPath': '/en/artworks/$id',
      'links': <String, dynamic>{
        'nearbyArtworks': [
          {'title': 'Stone Gate', 'url': '/en/artworks/art-1'},
        ],
      },
    },
  };
}

List<dynamic>? _nearbyLinks(
  PublicEntityTakeoverProvider provider,
  String id,
  String pathname,
) {
  return provider.publicLinksForCanonicalPath(
    type: 'artwork',
    id: id,
    pathname: pathname,
  )?['nearbyArtworks'] as List<dynamic>?;
}
