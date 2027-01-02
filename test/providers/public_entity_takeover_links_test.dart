import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final navigation = PublicEntryNavigation.instance;

  setUp(() {
    navigation.resetForTest();
    navigation.clock = DateTime.now;
  });

  tearDown(navigation.resetForTest);

  testWidgets(
      'expired entry links stay on a second page at both localized paths until the entry ends',
      (tester) async {
    const id = 'art-42';
    const englishPath = '/en/artworks/$id';
    const slovenianPath = '/sl/umetnine/$id';
    const browserRoute = '$englishPath?ref=share#details';
    final start = DateTime.utc(2026, 12, 29, 8);
    var now = start;
    navigation.clock = () => now;
    final provider = PublicEntityTakeoverProvider();
    addTearDown(provider.dispose);
    const target = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: id,
      localeCode: 'en',
    );
    provider.seed(
      initialUri: Uri.parse(englishPath),
      entryUri: Uri.parse(browserRoute),
      target: target,
    );
    provider.validateBootstrap(
      raw: <String, dynamic>{
        'version': 2,
        'identity': <String, dynamic>{
          'type': 'artwork',
          'id': id,
          'locale': 'en',
          'canonicalPath': englishPath,
        },
        'revision': List.filled(64, 'd').join(),
        'generatedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(minutes: 10)).toIso8601String(),
        'presentation': <String, dynamic>{
          'version': 2,
          'type': 'artwork',
          'id': id,
          'locale': 'en',
          'canonicalPath': englishPath,
          'place': <String, dynamic>{'label': 'Ljubljana'},
          'links': <String, dynamic>{
            'nearbyArtworks': <dynamic>[
              <String, dynamic>{
                'title': 'Stone Gate',
                'url': '/en/artworks/a1'
              },
            ],
          },
        },
      },
      initialUri: Uri.parse(englishPath),
      target: target,
      now: start,
    );

    late BuildContext firstContext;
    late BuildContext secondContext;
    await tester.pumpWidget(MaterialApp(
      home: Navigator(
        onGenerateInitialRoutes: (navigator, initialRoute) => [
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: browserRoute),
            builder: (context) {
              firstContext = context;
              return const Text('first page');
            },
          ),
        ],
      ),
    ));
    final first = navigation.claim(
      firstContext,
      type: ShareEntityType.artwork,
      entityId: id,
      localizedPath: (language) =>
          ShareEntityType.artwork.publicPath(id, language),
    );
    now = start.add(const Duration(minutes: 25));
    Navigator.of(firstContext).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/second-artwork-page'),
      builder: (context) {
        secondContext = context;
        return const Text('second page');
      },
    ));
    await tester.pumpAndSettle();
    final second = navigation.claim(
      secondContext,
      type: ShareEntityType.artwork,
      entityId: id,
      localizedPath: (language) =>
          ShareEntityType.artwork.publicPath(id, language),
    );

    for (final path in <String>[englishPath, slovenianPath]) {
      expect(
        provider.publicLinksForCanonicalPath(
          type: 'artwork',
          id: id,
          pathname: path,
        )?['nearbyArtworks'],
        isA<List<dynamic>>(),
        reason: 'the seeded entry still owns the expired blocks at $path',
      );
    }
    expect(
      provider.publicPresentationForCanonicalPath(
        type: 'artwork',
        id: id,
        pathname: englishPath,
      )?['place'],
      isA<Map<String, dynamic>>(),
    );
    expect(
      provider.publicPlaceLabelForCanonicalPath(
        type: 'artwork',
        id: id,
        pathname: slovenianPath,
      ),
      isNull,
      reason: 'non-link presentation fields keep the seeded path strict',
    );
    expect(navigation.entryOwns(id), isTrue);
    expect(
      provider.publicLinksForCanonicalPath(
        type: 'artwork',
        id: 'other-record',
        pathname: englishPath,
      ),
      isNull,
      reason: 'a different record id cannot borrow the active entry links',
    );
    expect(
      provider.publicLinksForCanonicalPath(
        type: 'artwork',
        id: id,
        pathname: '/en/artworks/other-record',
      ),
      isNull,
      reason: 'a different canonical path cannot borrow the active entry links',
    );

    Navigator.of(secondContext).pop();
    await tester.pumpAndSettle();
    navigation.release(second);
    navigation.release(first);
    navigation.setEntry(
      type: ShareEntityType.post,
      entityId: 'other-record',
      browserRoute: '/en/posts/other-record',
      shellRoute: '/main',
    );
    expect(navigation.entryOwns(id), isFalse);
    expect(
      provider.publicLinksForCanonicalPath(
        type: 'artwork',
        id: id,
        pathname: slovenianPath,
      ),
      isNull,
      reason: 'the blocks disappear after their public entry ends',
    );
  });
}
