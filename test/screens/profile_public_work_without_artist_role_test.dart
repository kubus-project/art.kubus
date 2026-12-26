import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/artist_badge.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';

/// Authored works and a public collection belong to the profile whatever its
/// role. Only the artist label, the artist's events and the artist's own
/// actions depend on the role.
const List<Map<String, dynamic>> _authoredWorks = <Map<String, dynamic>>[
  <String, dynamic>{
    'id': 'authored-lala',
    'title': 'Lala Pilot Work',
    'artistName': 'turrdl',
    'relationship': 'authored',
  },
];

const List<Map<String, dynamic>> _collections = <Map<String, dynamic>>[
  <String, dynamic>{
    'id': 'collection-hof',
    'name': 'Head of Flowers',
    'artworkCount': 1,
  },
];

const List<Map<String, dynamic>> _events = <Map<String, dynamic>>[
  <String, dynamic>{'id': 'event-open', 'title': 'Open Studio Night'},
];

/// The authored works wall: the public-art wall carries its own title.
final Finder _authoredWall = find.byWidgetPredicate(
  (widget) => widget is ProfileArtworkWallSection && widget.title == null,
);

/// The role as the identity says it.
const _identityMetaKey = ValueKey<String>('profile-opening-meta');

Finder _roleInIdentity(String role) => find.descendant(
      of: find.byKey(_identityMetaKey),
      matching: find.textContaining(role),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppLocalizations l10nOf(WidgetTester tester) => AppLocalizations.of(
        tester.element(find.byKey(_identityMetaKey)),
      )!;

  testWidgets(
      'mobile profile without the artist role shows its works and collection, '
      'with no artist label or events', (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(),
      artistArtworks: _authoredWorks,
      artistCollections: _collections,
      artistEvents: _events,
      size: const Size(390, 9000),
    );
    final l10n = l10nOf(tester);

    expect(find.text('Lala Pilot Work'), findsWidgets);
    expect(find.text('Head of Flowers'), findsWidgets);
    expect(find.text(l10n.userProfileArtistHighlightsTitle), findsNothing);
    expect(find.textContaining('· ${l10n.peopleRoleArtist}'), findsNothing);
    expect(_roleInIdentity(l10n.peopleRoleArtist), findsNothing);
    expect(find.text(l10n.userProfileEventsTitle), findsNothing);
    expect(find.text('Open Studio Night'), findsNothing);
  });

  testWidgets(
      'desktop profile without the artist role shows its works and collection, '
      'with no artist label', (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      publicEntityView: true,
      user: ProfileFixtures.user(),
      artistArtworks: _authoredWorks,
      artistCollections: _collections,
      size: const Size(1440, 9000),
    );
    final l10n = l10nOf(tester);

    expect(find.text('Lala Pilot Work'), findsWidgets);
    expect(find.text('Head of Flowers'), findsWidgets);
    expect(find.text(l10n.userProfileArtistPortfolioTitle), findsNothing);
    expect(find.textContaining('· ${l10n.peopleRoleArtist}'), findsNothing);
    expect(_roleInIdentity(l10n.peopleRoleArtist), findsNothing);
  });

  testWidgets('mobile artist keeps the artist highlights, label and events',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(isArtist: true),
      artistArtworks: _authoredWorks,
      artistCollections: _collections,
      artistEvents: _events,
      size: const Size(390, 9000),
    );
    final l10n = l10nOf(tester);

    expect(_authoredWall, findsOneWidget);
    expect(_roleInIdentity(l10n.peopleRoleArtist), findsOneWidget);
    expect(find.text('Open Studio Night'), findsOneWidget);
    expect(find.text(l10n.userProfileEventsTitle), findsWidgets);
    expect(find.text('Lala Pilot Work'), findsWidgets);
    expect(find.text('Head of Flowers'), findsWidgets);
  });

  testWidgets('desktop artist keeps the artist works and says the role once',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      publicEntityView: true,
      user: ProfileFixtures.user(isArtist: true),
      artistArtworks: _authoredWorks,
      artistCollections: _collections,
      size: const Size(1440, 9000),
    );
    final l10n = l10nOf(tester);

    expect(_authoredWall, findsOneWidget);
    expect(_roleInIdentity(l10n.peopleRoleArtist), findsOneWidget);
    expect(find.byType(ArtistBadge), findsNothing);
    expect(find.textContaining(l10n.settingsRoleArtistTitle), findsNothing);
    expect(find.text('Lala Pilot Work'), findsWidgets);
  });

  testWidgets(
      'mobile profile without the artist role and with only a collection '
      'shows no empty Artworks band', (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(),
      artistCollections: _collections,
      size: const Size(390, 9000),
    );
    final l10n = l10nOf(tester);

    expect(find.text('Head of Flowers'), findsWidgets);
    expect(
      find.text(l10n.userProfileNoItemsTitle(l10n.userProfileArtworksTitle)),
      findsNothing,
    );
    expect(_authoredWall, findsNothing);
  });

  testWidgets(
      'desktop profile without the artist role and with only a collection '
      'shows no empty portfolio band', (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      publicEntityView: true,
      user: ProfileFixtures.user(),
      artistCollections: _collections,
      size: const Size(1440, 9000),
    );
    final l10n = l10nOf(tester);

    expect(find.text('Head of Flowers'), findsWidgets);
    expect(find.text(l10n.userProfileNoCreatorContentTitle), findsNothing);
    expect(find.text(l10n.userProfileArtistPortfolioTitle), findsNothing);
    expect(_authoredWall, findsNothing);
  });

  for (final (name, surface, size) in <(String, ProfileSurface, Size)>[
    ('mobile', ProfileSurface.mobilePublic, const Size(390, 9000)),
    ('desktop', ProfileSurface.desktopPublic, const Size(1440, 9000)),
  ]) {
    for (final withCollection in <bool>[false, true]) {
      testWidgets(
          '$name non-artist keeps authored-work retry visible with ${withCollection ? 'a collection' : 'empty scopes'}',
          (tester) async {
        await pumpProfileSurface(
          tester,
          surface: surface,
          publicEntityView: surface == ProfileSurface.desktopPublic,
          user: ProfileFixtures.user(),
          authoredArtworksUnavailable: true,
          artistCollections: withCollection ? _collections : const [],
          size: size,
        );

        expect(find.text(l10nOf(tester).commonDidNotLoad), findsWidgets);
        expect(find.text('Retry'), findsWidgets);
        if (withCollection) {
          expect(find.text('Head of Flowers'), findsWidgets);
        }
      });
    }
  }
}
