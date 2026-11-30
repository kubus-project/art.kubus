import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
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
      'an expired startup snapshot is not served once its screen has left (ruling 26)',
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
