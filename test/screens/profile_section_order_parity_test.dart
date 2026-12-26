import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:art_kubus/widgets/profile/profile_identity_hero.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:art_kubus/widgets/profile/profile_posts_preview_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';

/// The public profile's hierarchy, shared by mobile and desktop.
///
/// Identity and practice lead, followed by statistics, work, public contribution,
/// community and recognition on every public profile surface.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  double topOf(WidgetTester tester, Finder section) {
    expect(section, findsOneWidget);
    return tester.getTopLeft(section).dy;
  }

  // The authored works wall: the public-art wall carries its own title.
  final works = find.byWidgetPredicate(
    (widget) => widget is ProfileArtworkWallSection && widget.title == null,
  );
  final posts = find.byType(ProfilePostsPreviewBlock);
  final followers = find.byType(ProfileFactsStatistics);

  const authored = <Map<String, dynamic>>[
    <String, dynamic>{'id': 'parity-work', 'title': 'Parity work'},
  ];

  AppLocalizations l10nOf(WidgetTester tester) => AppLocalizations.of(
        tester.element(find.byType(ProfileFactsIdentity)),
      )!;

  group(
      'statistics follow practice and precede work, community and recognition',
      () {
    for (final width in const <double>[1024, 1440]) {
      testWidgets('desktop artist @ ${width.toInt()}', (tester) async {
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.desktopPublic,
          user: ProfileFixtures.user(
            isArtist: true,
            isVerified: true,
            showAchievements: true,
          ),
          posts: ProfileFixtures.posts(),
          artistArtworks: authored,
          size: Size(width, 6000),
        );

        final portfolio = topOf(tester, works);
        expect(portfolio, lessThan(topOf(tester, posts)));
        expect(topOf(tester, followers), lessThan(portfolio));
      });
    }

    testWidgets('mobile artist', (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        user: ProfileFixtures.user(
          isArtist: true,
          isVerified: true,
          showAchievements: true,
        ),
        posts: ProfileFixtures.posts(),
        artistArtworks: authored,
        size: const Size(390, 8000),
      );

      final portfolio = topOf(tester, works);
      expect(portfolio, lessThan(topOf(tester, posts)));
      expect(topOf(tester, followers), lessThan(portfolio));
    });
  });

  group('identity leads and practice follows it directly', () {
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
      ProfileSurface.desktopPublicInShellStack,
    ]) {
      testWidgets('${surface.name} composes one identity hero', (tester) async {
        final user = ProfileFixtures.user(isArtist: true, isVerified: true);
        await pumpProfileSurface(
          tester,
          surface: surface,
          user: user,
          artistArtworks: authored,
          size: const Size(1024, 6000),
        );

        // One identity, holding the name and the practice; the old cover-led
        // hero is not on the visitor's page.
        final identity = find.byType(ProfileFactsIdentity);
        expect(identity, findsOneWidget);
        expect(find.byType(ProfileIdentityHero), findsNothing);
        final name = find.descendant(
          of: identity,
          matching: find.byKey(const ValueKey<String>('profile_display_name')),
        );
        final bio =
            find.descendant(of: identity, matching: find.text(user.bio));
        expect(name, findsOneWidget);
        expect(bio, findsOneWidget);

        // The biography reads under the identity, before any work section.
        expect(topOf(tester, bio), greaterThan(topOf(tester, name)));
        expect(topOf(tester, bio), lessThan(topOf(tester, works)));
      });
    }
  });

  group('the profile post preview is bounded', () {
    // Two posts on a phone or in a shared row, three once the preview has a
    // column of 600 or more to itself (no public art beside it).
    for (final (surface, size, expectedCount, publicArt) in const [
      (ProfileSurface.mobilePublic, Size(390, 8000), 2, true),
      (ProfileSurface.desktopPublic, Size(1440, 6000), 2, true),
      (ProfileSurface.desktopPublicInShellStack, Size(1440, 6000), 2, true),
      (ProfileSurface.desktopPublicInShellStack, Size(1440, 6000), 3, false),
    ]) {
      testWidgets(
          '${surface.name} shows a preview of $expectedCount '
          'and a way to the rest', (tester) async {
        await pumpProfileSurface(
          tester,
          surface: surface,
          user: ProfileFixtures.user(isArtist: true, postsCount: 47),
          posts: ProfileFixtures.posts(count: 6),
          publicStats: publicArt ? null : const <String, int>{'posts': 47},
          size: size,
        );
        final l10n = l10nOf(tester);

        final preview = tester.widget<ProfilePostsPreviewSection>(
          find.byType(ProfilePostsPreviewSection),
        );
        // Six posts are available and 47 exist; only the preview renders.
        // Desktop public has a narrow reading pane even on a wide viewport.
        expect(preview.posts.length, 6);
        expect(
          find.textContaining('Mural study number'),
          findsNWidgets(expectedCount),
        );

        // And the complete history is explicitly reachable.
        expect(find.text(l10n.userProfileViewAllPostsLabel), findsOneWidget);
      });
    }

    testWidgets('no "view all" when there is nothing more to see',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        user: ProfileFixtures.user(isArtist: true, postsCount: 1),
        posts: ProfileFixtures.posts(count: 1),
        size: const Size(390, 8000),
      );
      final l10n = l10nOf(tester);
      expect(find.text(l10n.userProfileViewAllPostsLabel), findsNothing);
    });
  });

  testWidgets('a non-artist profile is not given empty artist sections',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(isArtist: false, isInstitution: false),
      posts: ProfileFixtures.posts(count: 2),
      size: const Size(390, 6000),
    );
    final l10n = l10nOf(tester);

    expect(find.text(l10n.userProfileArtistHighlightsTitle), findsNothing);
    expect(works, findsNothing);
    expect(find.text(l10n.userProfileEventsTitle), findsNothing);
    expect(find.text(l10n.userProfileCollectionsTitle), findsNothing);
    expect(posts, findsOneWidget);
  });
}
