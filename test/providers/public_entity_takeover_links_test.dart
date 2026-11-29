import 'package:art_kubus/core/public_entry_navigation.dart';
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
}
