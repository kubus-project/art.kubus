import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('matchesCanonicalPublicEntry', () {
    test('accepts exact public collectible routes in both locales', () {
      for (final locale in ['en', 'sl']) {
        final segment =
            locale == 'sl' ? 'zbirateljski-predmeti' : 'collectibles';
        final path = '/$locale/$segment/collectible-1';
        expect(
          matchesCanonicalPublicEntry(
            seededTarget: PublicEntityTakeoverTarget(
              type: 'collectible',
              id: 'collectible-1',
              path: path,
              browserRoute: path,
            ),
            requestedTarget: ShareDeepLinkTarget(
              type: ShareEntityType.nft,
              id: 'collectible-1',
              localeCode: locale,
            ),
          ),
          isTrue,
        );
      }
    });

    test('accepts the exact localized institution route and stable ID', () {
      for (final locale in ['en', 'sl']) {
        final segment = locale == 'sl' ? 'institucije' : 'institutions';
        final path = '/$locale/$segment/institution-1';
        expect(
          matchesCanonicalPublicEntry(
            seededTarget: PublicEntityTakeoverTarget(
              type: 'institution',
              id: 'institution-1',
              path: path,
              browserRoute: path,
            ),
            requestedTarget: ShareDeepLinkTarget(
              type: ShareEntityType.institution,
              id: 'institution-1',
              localeCode: locale,
            ),
          ),
          isTrue,
        );
      }
    });

    test('accepts the exact localized artwork route and stable ID', () {
      final requested = ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: 'artwork-1',
        localeCode: 'en',
      );

      expect(
        matchesCanonicalPublicEntry(
          seededTarget: const PublicEntityTakeoverTarget(
            type: 'artwork',
            id: 'artwork-1',
            path: '/en/artworks/artwork-1',
            browserRoute: '/en/artworks/artwork-1',
          ),
          requestedTarget: requested,
        ),
        isTrue,
      );
    });

    test('accepts every shared entity kind only at its localized exact route',
        () {
      const entries = <(ShareEntityType, String, String, String)>[
        (ShareEntityType.event, 'event', 'events', 'dogodki'),
        (ShareEntityType.exhibition, 'exhibition', 'exhibitions', 'razstave'),
        (ShareEntityType.artwork, 'artwork', 'artworks', 'umetnine'),
        (
          ShareEntityType.institution,
          'institution',
          'institutions',
          'institucije'
        ),
        (ShareEntityType.profile, 'profile', 'profiles', 'profili'),
        (ShareEntityType.collection, 'collection', 'collections', 'zbirke'),
      ];

      for (final (type, wireType, english, slovenian) in entries) {
        for (final (locale, segment) in <(String, String)>[
          ('en', english),
          ('sl', slovenian),
        ]) {
          final path = '/$locale/$segment/$wireType-1';
          expect(
            matchesCanonicalPublicEntry(
              seededTarget: PublicEntityTakeoverTarget(
                type: wireType,
                id: '$wireType-1',
                path: path,
                browserRoute: '$path?source=share#details',
              ),
              requestedTarget: ShareDeepLinkTarget(
                type: type,
                id: '$wireType-1',
                localeCode: locale,
              ),
            ),
            isTrue,
            reason: '$type at $path',
          );
          expect(
            matchesCanonicalPublicEntry(
              seededTarget: PublicEntityTakeoverTarget(
                type: wireType,
                id: '$wireType-1',
                path: path,
                browserRoute: path,
              ),
              requestedTarget: ShareDeepLinkTarget(
                type: type,
                id: '$wireType-2',
                localeCode: locale,
              ),
            ),
            isFalse,
            reason: 'wrong ID for $type at $path',
          );
        }
      }
    });

    test('names mobile public routes with their exact browser entry', () {
      const entries = <(ShareEntityType, String, String)>[
        (ShareEntityType.event, 'event', 'events'),
        (ShareEntityType.exhibition, 'exhibition', 'exhibitions'),
        (ShareEntityType.artwork, 'artwork', 'artworks'),
        (ShareEntityType.institution, 'institution', 'institutions'),
        (ShareEntityType.profile, 'profile', 'profiles'),
        (ShareEntityType.collection, 'collection', 'collections'),
      ];

      for (final (type, wireType, segment) in entries) {
        final path = '/en/$segment/$wireType-1';
        final browserRoute = '$path?source=share#details';
        final seeded = PublicEntityTakeoverTarget(
          type: wireType,
          id: '$wireType-1',
          path: path,
          browserRoute: browserRoute,
        );
        final requested = ShareDeepLinkTarget(
          type: type,
          id: '$wireType-1',
          localeCode: 'en',
        );

        expect(
          canonicalPublicEntryRouteName(
            isWeb: true,
            seededTarget: seeded,
            requestedTarget: requested,
            browserUri: Uri.parse(browserRoute),
          ),
          browserRoute,
          reason: '$type keeps query and fragment in its route identity',
        );
        expect(
          canonicalPublicEntryRouteName(
            isWeb: true,
            seededTarget: seeded,
            requestedTarget: requested,
            browserUri: Uri.parse('/en/$segment/other?source=share#details'),
          ),
          isNull,
          reason: '$type route name stops when another path owns the address',
        );
      }

      expect(
        canonicalPublicEntryRouteName(
          isWeb: false,
          seededTarget: const PublicEntityTakeoverTarget(
            type: 'event',
            id: 'event-1',
            path: '/en/events/event-1',
            browserRoute: '/en/events/event-1',
          ),
          requestedTarget: const ShareDeepLinkTarget(
            type: ShareEntityType.event,
            id: 'event-1',
            localeCode: 'en',
          ),
          browserUri: Uri.parse('/en/events/event-1'),
        ),
        isNull,
        reason: 'native route naming stays unchanged',
      );
    });

    test('accepts Slovenian profile route but rejects a different locale path',
        () {
      final requested = ShareDeepLinkTarget(
        type: ShareEntityType.profile,
        id: 'profile-1',
        localeCode: 'sl',
      );

      expect(
        matchesCanonicalPublicEntry(
          seededTarget: const PublicEntityTakeoverTarget(
            type: 'profile',
            id: 'profile-1',
            path: '/sl/profili/profile-1',
            browserRoute: '/sl/profili/profile-1',
          ),
          requestedTarget: requested,
        ),
        isTrue,
      );
      expect(
        matchesCanonicalPublicEntry(
          seededTarget: const PublicEntityTakeoverTarget(
            type: 'profile',
            id: 'profile-1',
            path: '/en/profiles/profile-1',
            browserRoute: '/en/profiles/profile-1',
          ),
          requestedTarget: requested,
        ),
        isFalse,
      );
    });

    test('rejects a mismatched entity ID or type', () {
      const seeded = PublicEntityTakeoverTarget(
        type: 'event',
        id: 'event-1',
        path: '/en/events/event-1',
        browserRoute: '/en/events/event-1',
      );

      expect(
        matchesCanonicalPublicEntry(
          seededTarget: seeded,
          requestedTarget: const ShareDeepLinkTarget(
            type: ShareEntityType.event,
            id: 'event-2',
            localeCode: 'en',
          ),
        ),
        isFalse,
      );
      expect(
        matchesCanonicalPublicEntry(
          seededTarget: seeded,
          requestedTarget: const ShareDeepLinkTarget(
            type: ShareEntityType.exhibition,
            id: 'event-1',
            localeCode: 'en',
          ),
        ),
        isFalse,
      );
    });

    test('does not enable the public presentation for marker routes', () {
      expect(
        matchesCanonicalPublicEntry(
          seededTarget: const PublicEntityTakeoverTarget(
            type: 'marker',
            id: 'marker-1',
            path: '/en/map/marker-1',
            browserRoute: '/en/map/marker-1',
          ),
          requestedTarget: const ShareDeepLinkTarget(
            type: ShareEntityType.marker,
            id: 'marker-1',
            localeCode: 'en',
          ),
        ),
        isFalse,
      );
    });

    test('rejects non-canonical aliases even for the same entity identity', () {
      expect(
        matchesCanonicalPublicEntry(
          seededTarget: const PublicEntityTakeoverTarget(
            type: 'artwork',
            id: 'artwork-1',
            path: '/en/artworks/artwork-1',
            browserRoute: '/en/artworks/artwork-1',
          ),
          requestedTarget: const ShareDeepLinkTarget(
            type: ShareEntityType.artwork,
            id: 'artwork-1',
            localeCode: 'en',
          ),
        ),
        isTrue,
      );
      expect(
        matchesCanonicalPublicEntry(
          seededTarget: const PublicEntityTakeoverTarget(
            type: 'artwork',
            id: 'artwork-1',
            path: '/u/artwork-1',
            browserRoute: '/u/artwork-1',
          ),
          requestedTarget: const ShareDeepLinkTarget(
            type: ShareEntityType.artwork,
            id: 'artwork-1',
            localeCode: 'en',
          ),
        ),
        isFalse,
      );
    });
  });

  test('a localized address still names only its seeded public entry', () {
    const records = <(ShareEntityType, String, String, String)>[
      (ShareEntityType.event, 'event', 'events', 'dogodki'),
      (ShareEntityType.exhibition, 'exhibition', 'exhibitions', 'razstave'),
      (ShareEntityType.artwork, 'artwork', 'artworks', 'umetnine'),
      (ShareEntityType.profile, 'profile', 'profiles', 'profili'),
      (ShareEntityType.collection, 'collection', 'collections', 'zbirke'),
      (
        ShareEntityType.institution,
        'institution',
        'institutions',
        'institucije'
      ),
    ];

    for (final (type, wireType, english, slovenian) in records) {
      final englishPath = '/en/$english/$wireType-1';
      final slovenianPath = '/sl/$slovenian/$wireType-1';
      final browserRoute = '$englishPath?source=share#details';
      final seeded = PublicEntityTakeoverTarget(
        type: wireType,
        id: '$wireType-1',
        path: englishPath,
        browserRoute: browserRoute,
      );

      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: seeded,
          requestedTarget: ShareDeepLinkTarget(
            type: type,
            id: '$wireType-1',
            localeCode: 'sl',
          ),
          browserUri: Uri.parse('$slovenianPath?source=share#details'),
        ),
        isTrue,
        reason: '$type may use its translated address for the same entry',
      );
      expect(
        canonicalPublicEntryRouteName(
          isWeb: true,
          seededTarget: seeded,
          requestedTarget: ShareDeepLinkTarget(
            type: type,
            id: '$wireType-1',
            localeCode: 'sl',
          ),
          browserUri: Uri.parse('$slovenianPath?source=share#details'),
        ),
        browserRoute,
        reason: '$type keeps the entry route query and fragment',
      );
      final slovenianSeed = PublicEntityTakeoverTarget(
        type: wireType,
        id: '$wireType-1',
        path: slovenianPath,
        browserRoute: '$slovenianPath?source=share#details',
      );
      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: slovenianSeed,
          requestedTarget: ShareDeepLinkTarget(
            type: type,
            id: '$wireType-1',
            localeCode: 'en',
          ),
          browserUri: Uri.parse('$englishPath?source=share#details'),
        ),
        isTrue,
        reason: '$type may return to its English address',
      );
      expect(
        matchesCanonicalPublicEntry(
          seededTarget: slovenianSeed,
          requestedTarget: ShareDeepLinkTarget(
            type: type,
            id: '$wireType-1',
            localeCode: 'en',
          ),
        ),
        isFalse,
        reason: 'strict startup and visitor matching stays locale exact',
      );
      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: seeded,
          requestedTarget: ShareDeepLinkTarget(
            type: type,
            id: '$wireType-2',
            localeCode: 'sl',
          ),
          browserUri:
              Uri.parse('/sl/$slovenian/$wireType-2?source=share#details'),
        ),
        isFalse,
        reason: '$type rejects another record address',
      );
      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: seeded,
          requestedTarget: ShareDeepLinkTarget(
            type: type,
            id: '$wireType-1',
            localeCode: 'sl',
          ),
          browserUri:
              Uri.parse('/sl/$slovenian/other-record?source=share#details'),
        ),
        isFalse,
        reason: '$type rejects another browser path',
      );
      for (final changed in <String>[
        slovenianPath,
        '$slovenianPath?source=other#details',
        '$slovenianPath?source=share#other',
        '$englishPath?source=share&attendance=proof#details',
      ]) {
        expect(
          matchesLocalizedCanonicalPublicEntryAddress(
            seededTarget: seeded,
            requestedTarget: ShareDeepLinkTarget(
              type: type,
              id: '$wireType-1',
              localeCode: 'sl',
            ),
            browserUri: Uri.parse(changed),
          ),
          isFalse,
          reason: '$changed is no longer the link that opened the app',
        );
      }
    }
  });

  test('a trailing slash keeps the exact browser route identity', () {
    const path = '/en/artworks/artwork-1';
    const browserRoute = '$path/?source=share#details';
    final seeded = PublicEntityTakeoverTarget(
      type: 'artwork',
      id: 'artwork-1',
      path: path,
      browserRoute: browserRoute,
    );
    const requested = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'artwork-1',
      localeCode: 'en',
    );

    expect(
      matchesLocalizedCanonicalPublicEntryAddress(
        seededTarget: seeded,
        requestedTarget: requested,
        browserUri: Uri.parse(browserRoute),
      ),
      isTrue,
    );
    expect(
      canonicalPublicEntryRouteName(
        isWeb: true,
        seededTarget: seeded,
        requestedTarget: requested,
        browserUri: Uri.parse(browserRoute),
      ),
      browserRoute,
      reason:
          'the named route preserves the original slash, query and fragment',
    );
    expect(
      matchesLocalizedCanonicalPublicEntryAddress(
        seededTarget: seeded,
        requestedTarget: requested,
        browserUri: Uri.parse('$path//?source=share#details'),
      ),
      isFalse,
      reason: 'two extra slashes do not identify the canonical entry',
    );
    expect(
      matchesLocalizedCanonicalPublicEntryAddress(
        seededTarget: seeded,
        requestedTarget: requested,
        browserUri: Uri.parse('$path/?source=share#other'),
      ),
      isFalse,
      reason: 'the entry fragment remains part of its identity',
    );
  });

  testWidgets('public entry keeps the ordinary desktop sub-screen head',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: true,
          isPublicEntityView: true,
          child: const DesktopSubScreen(
            title: 'Artwork',
            child: Text('Public content'),
          ),
        ),
      ),
    );

    expect(find.text('art.kubus'), findsNothing);
    expect(find.text('Artwork'), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Public content'), findsOneWidget);
  });

  testWidgets('public-view state does not replace the ordinary shell head',
      (tester) async {
    final publicEntryMode = ValueNotifier<bool>(true);

    Widget buildShell() => MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: publicEntryMode,
            builder: (context, isPublicEntry, _) => DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: true,
              isPublicEntityView: isPublicEntry,
              child: const DesktopSubScreen(
                title: 'Artwork',
                child: Text('Public content'),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildShell());
    expect(find.text('Artwork'), findsOneWidget);
    expect(find.text('art.kubus'), findsNothing);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);

    publicEntryMode.value = false;
    await tester.pump();

    expect(find.text('Artwork'), findsOneWidget);
    expect(find.text('art.kubus'), findsNothing);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Public content'), findsOneWidget);
    publicEntryMode.dispose();
  });
}
