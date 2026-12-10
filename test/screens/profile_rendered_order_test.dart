import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_entity_card.dart';
import 'package:art_kubus/widgets/detail/profile_identity_block.dart';
import 'package:art_kubus/widgets/common/kubus_stat_card.dart';
import 'package:art_kubus/widgets/profile/profile_identity_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';

/// The shared section order (`profile_section_order.dart`) as it is actually
/// rendered: identity/practice, statistics, work, posts, recognition and owner
/// tools. Covers canonical public entry and in-app owner/visitor layouts.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppLocalizations l10nOf(WidgetTester tester) => AppLocalizations.of(
        tester.element(find.byType(ProfileIdentityBlock).first),
      )!;

  Offset at(WidgetTester tester, String text) {
    // A statistics label such as "Posts" is not the later section heading.
    final headings = find.byElementPredicate((element) {
      if (element.widget is! Text || (element.widget as Text).data != text) {
        return false;
      }
      var metric = false;
      element.visitAncestorElements((ancestor) {
        metric = ancestor.widget is KubusStatCard;
        return !metric;
      });
      return !metric;
    });
    final finder = headings.evaluate().isNotEmpty ? headings : find.text(text);
    expect(finder, findsWidgets, reason: '"$text" is not rendered');
    return tester.getTopLeft(finder.first);
  }

  void expectOrder(
    WidgetTester tester,
    List<(String label, String text)> sections,
  ) {
    var previousTop = double.negativeInfinity;
    var previousLabel = '';
    for (final (label, text) in sections) {
      final top = at(tester, text).dy;
      expect(
        top,
        greaterThan(previousTop),
        reason: '$label ("$text", y=$top) must come after $previousLabel '
            '(y=$previousTop)',
      );
      previousTop = top;
      previousLabel = label;
    }
  }

  User artist() => ProfileFixtures.user(
        isArtist: true,
        isVerified: true,
        showAchievements: true,
      );

  group('public profile reads identity, statistics, work, posts, recognition',
      () {
    for (final canonical in const <bool>[false, true]) {
      final entry = canonical ? 'canonical public entry' : 'in-app';

      testWidgets('mobile artist, $entry', (tester) async {
        final user = artist();
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.mobilePublic,
          canonicalPublicEntry: canonical,
          user: user,
          posts: ProfileFixtures.posts(),
          withAchievements: true,
          size: const Size(390, 9000),
        );
        final l10n = l10nOf(tester);
        expectOrder(tester, [
          ('identity', user.bio),
          ('statistics', l10n.userProfileFollowersStatLabel),
          ('work', l10n.userProfileArtworksTitle),
          ('activity', l10n.userProfilePostsTitle),
          ('recognition', ProfileFixtures.achievementTitle),
        ]);
      });

      testWidgets(
          'mobile profile that is neither artist nor institution, '
          '$entry', (tester) async {
        final user = ProfileFixtures.user(showAchievements: true);
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.mobilePublic,
          canonicalPublicEntry: canonical,
          user: user,
          posts: ProfileFixtures.posts(),
          withAchievements: true,
          size: const Size(390, 9000),
        );
        final l10n = l10nOf(tester);
        expectOrder(tester, [
          ('identity', user.bio),
          ('statistics', l10n.userProfileFollowersStatLabel),
          ('activity', l10n.userProfilePostsTitle),
          ('recognition', ProfileFixtures.achievementTitle),
        ]);
        // Not given empty artist bands.
        expect(find.text(l10n.userProfileArtistHighlightsTitle), findsNothing);
      });
    }

    for (final width in const <double>[1024, 1440]) {
      testWidgets('desktop artist, canonical public entry @ ${width.toInt()}',
          (tester) async {
        final user = artist();
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.desktopPublic,
          canonicalPublicEntry: true,
          user: user,
          posts: ProfileFixtures.posts(),
          withAchievements: true,
          size: Size(width, 9000),
        );
        final l10n = l10nOf(tester);
        expectOrder(tester, [
          ('identity', user.bio),
          ('statistics', l10n.userProfileFollowersStatLabel),
          ('work', l10n.userProfileArtistPortfolioTitle),
          ('activity', l10n.userProfilePostsTitle),
          ('recognition', ProfileFixtures.achievementTitle),
        ]);
      });
    }

    testWidgets('desktop artist, in-app, single column @ 1024', (tester) async {
      final user = artist();
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        user: user,
        posts: ProfileFixtures.posts(),
        withAchievements: true,
        size: const Size(1024, 9000),
      );
      final l10n = l10nOf(tester);
      expectOrder(tester, [
        ('identity', user.bio),
        ('statistics', l10n.userProfileFollowersStatLabel),
        ('work', l10n.userProfileArtistPortfolioTitle),
        ('activity', l10n.userProfilePostsTitle),
        ('recognition', ProfileFixtures.achievementTitle),
      ]);
    });

    testWidgets('desktop artist, in-app @ 1440 reads in the left pane',
        (tester) async {
      final user = artist();
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        user: user,
        posts: ProfileFixtures.posts(),
        withAchievements: true,
        size: const Size(1440, 9000),
      );
      final l10n = l10nOf(tester);
      final sections = [
        ('identity', user.bio),
        ('statistics', l10n.userProfileFollowersStatLabel),
        ('work', l10n.userProfileArtistPortfolioTitle),
        ('activity', l10n.userProfilePostsTitle),
        ('recognition', ProfileFixtures.achievementTitle),
      ];
      expectOrder(tester, sections);
      for (final (label, text) in sections) {
        expect(at(tester, text).dx, inInclusiveRange(20, 370), reason: label);
      }
    });

    testWidgets(
        'desktop profile that is neither artist nor institution, '
        'canonical public entry', (tester) async {
      final user = ProfileFixtures.user(showAchievements: true);
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        canonicalPublicEntry: true,
        user: user,
        posts: ProfileFixtures.posts(),
        withAchievements: true,
        size: const Size(1440, 9000),
      );
      final l10n = l10nOf(tester);
      expectOrder(tester, [
        ('identity', user.bio),
        ('statistics', l10n.userProfileFollowersStatLabel),
        ('activity', l10n.userProfilePostsTitle),
        ('recognition', ProfileFixtures.achievementTitle),
      ]);
    });
  });

  group('"My profile" is the public sequence, then the owner tools', () {
    testWidgets('mobile artist', (tester) async {
      final user = artist();
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobileOwner,
        user: user,
        posts: ProfileFixtures.posts(),
        size: const Size(390, 9000),
      );
      final l10n = l10nOf(tester);
      expectOrder(tester, [
        ('identity', user.bio),
        ('statistics', l10n.userProfileFollowersStatLabel),
        ('work', l10n.userProfileArtistHighlightsTitle),
        ('activity', l10n.userProfilePostsTitle),
        ('recognition', l10n.userProfileAchievementsTitle),
        ('owner tools', l10n.settingsGroupAccount),
      ]);
    });

    testWidgets('desktop artist, single column @ 1024', (tester) async {
      final user = artist();
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        user: user,
        posts: ProfileFixtures.posts(),
        size: const Size(1024, 9000),
      );
      final l10n = l10nOf(tester);
      expectOrder(tester, [
        ('identity', user.bio),
        ('statistics', l10n.userProfileFollowersStatLabel),
        ('work', 'Portfolio'),
        ('activity', 'Your posts'),
        ('recognition', l10n.userProfileAchievementsTitle),
        ('owner tools', l10n.settingsGroupAccount),
      ]);
    });

    testWidgets('desktop artist, two columns @ 1440', (tester) async {
      final user = artist();
      final api = BackendApiService();
      api.setHttpClient(legacyProfileClient((request) async {
        if (request.url.path != '/api/profiles/${user.id}/artworks') {
          return http.Response('', 400);
        }
        final relationship = request.url.queryParameters['relationship'];
        final works = [
          if (relationship == 'authored')
            for (var index = 1; index <= 5; index++)
              {'id': 'work-$index', 'title': 'Board artwork $index'},
        ];
        return http.Response(
            jsonEncode({
              'data': works,
              'relationship': relationship,
              'pagination': {'total': works.length},
            }),
            200);
      }));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        user: user,
        posts: ProfileFixtures.posts(),
        size: const Size(1440, 9000),
      );
      final l10n = l10nOf(tester);
      final bio = at(tester, user.bio);
      Finder artwork(int index) => find.byWidgetPredicate((widget) =>
          widget is KubusEntityCard && widget.title == 'Board artwork $index');
      final work = tester.getTopLeft(artwork(1));
      final posts = at(tester, l10n.desktopProfileYourPostsTitle);
      final recognition = at(tester, l10n.userProfileAchievementsTitle);
      final stats = tester.getTopLeft(find.descendant(
        of: find.byType(ProfileIdentityStatsSummary),
        matching: find.textContaining(l10n.userProfileFollowersStatLabel,
            findRichText: true),
      ));
      final tools = at(tester, l10n.settingsGroupAccount);

      expect(work.dy, greaterThan(bio.dy));
      var previousWork = work;
      for (var index = 2; index <= 4; index++) {
        final nextWork = tester.getTopLeft(artwork(index));
        expect(nextWork.dx, greaterThan(previousWork.dx));
        expect(nextWork.dy, greaterThan(previousWork.dy));
        previousWork = nextWork;
      }
      expect(artwork(5), findsNothing);
      expect(posts.dy, greaterThan(previousWork.dy));
      expect(recognition.dx, greaterThan(posts.dx + 200));
      expect(stats.dy, lessThan(posts.dy));
      expect(stats.dy, lessThan(recognition.dy));
      expect(tools.dy, greaterThan(posts.dy));
      expect(tools.dy, greaterThan(recognition.dy));
    });

    testWidgets(
        'desktop owner keeps the cover and sections when the shell narrows the board',
        (tester) async {
      final user = ProfileFixtures.user(
        isArtist: true,
        showAchievements: true,
        coverImageUrl: 'https://example.invalid/owner-cover.png',
      );
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwnerInShell,
        user: user,
        posts: ProfileFixtures.posts(),
        size: const Size(1200, 900),
        contentWidth: 720,
      );

      expect(
          tester
              .widget<ProfileIdentityHero>(find.byType(ProfileIdentityHero))
              .desktopBoardComposition,
          false);
      expect(find.byType(ProfileCoverMedia), findsOneWidget);
      final l10n = l10nOf(tester);
      expectOrder(tester, [
        ('work', 'Portfolio'),
        ('activity', 'Your posts'),
        ('recognition', l10n.userProfileAchievementsTitle),
        ('owner tools', l10n.settingsGroupAccount),
      ]);
    });

    testWidgets('wide desktop owner opens both people lists from inline counts',
        (tester) async {
      final peopleRequests = <String>{};
      final api = BackendApiService();
      api.setHttpClient(legacyProfileClient((request) async {
        final segments = request.url.pathSegments;
        if (segments.length == 4 &&
            segments[0] == 'api' &&
            segments[1] == 'community' &&
            const {'followers', 'following'}.contains(segments[2])) {
          peopleRequests.add(segments[2]);
          return http.Response('{"data":[]}', 200);
        }
        return http.Response('', 400);
      }));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        size: const Size(1440, 1000),
      );
      expect(
        tester
            .widget<ProfileIdentityHero>(find.byType(ProfileIdentityHero))
            .desktopBoardComposition,
        isTrue,
      );
      final l10n = l10nOf(tester);
      for (final label in [
        l10n.userProfileFollowersStatLabel,
        l10n.userProfileFollowingStatLabel
      ]) {
        final count = find.descendant(
          of: find.byType(ProfileIdentityStatsSummary),
          matching: find.textContaining(label, findRichText: true),
        );
        expect(count, findsOneWidget);
        await tester.tap(count);
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        expect(sheet, findsOneWidget,
            reason: 'Opening $label must show its people list');
        expect(find.descendant(of: sheet, matching: find.textContaining(label)),
            findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
      expect(peopleRequests, {'followers', 'following'});
    });
  });
}
