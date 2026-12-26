import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop;
import 'package:art_kubus/widgets/common/kubus_stat_card.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:art_kubus/widgets/profile/profile_identity_hero.dart';
import 'package:art_kubus/widgets/profile/profile_owner_identity.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';
import '../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The head is measured: the word needs the squares font.
  setUpAll(QaFontLoader.ensureLoaded);

  for (final (label, surface, screenType, size) in <(
    String,
    ProfileSurface,
    Type,
    Size,
  )>[
    (
      'phone',
      ProfileSurface.mobileOwner,
      mobile.ProfileScreen,
      const Size(390, 844)
    ),
    (
      'desktop',
      ProfileSurface.desktopOwner,
      desktop.ProfileScreen,
      const Size(1440, 900)
    ),
  ]) {
    testWidgets('$label owner utilities are family square actions',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
      );

      final screen = find.byType(screenType);
      final squares = find.descendant(
        of: screen,
        matching: find.byType(HomeSquare),
      );
      expect(squares, findsAtLeastNWidgets(3));
      final word = find.descendant(
        of: screen,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is KubusSquareTitle &&
              widget.title ==
                  AppLocalizations.of(tester.element(screen))!.commonYou,
        ),
      );
      final wordHeading = find.descendant(
        of: word,
        matching: find.bySemanticsLabel(
          AppLocalizations.of(tester.element(screen))!.commonYou,
        ),
      );
      expect(wordHeading, findsOneWidget);
      for (final element in squares.evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(rect.width, 48);
        expect(rect.height, 48);
        if (surface == ProfileSurface.mobileOwner) {
          final wordRect = tester.getRect(wordHeading);
          expect(
            rect.top,
            lessThanOrEqualTo(wordRect.top),
          );
          expect(rect.overlaps(wordRect), isFalse);
        } else {
          final edit = find.widgetWithText(
            KubusButton,
            AppLocalizations.of(tester.element(screen))!
                .settingsEditProfileTileTitle,
          );
          expect(rect.top, greaterThan(tester.getRect(edit).bottom));
        }
      }
      if (surface == ProfileSurface.desktopOwner) {
        final edit = find.widgetWithText(
          KubusButton,
          AppLocalizations.of(tester.element(screen))!
              .settingsEditProfileTileTitle,
        );
        expect(
          tester.getRect(squares.at(squares.evaluate().length - 1)).right,
          closeTo(tester.getRect(edit).right, 1),
        );
      } else {
        // R73: the utility squares end on the gutter, over the portrait.
        final more = tester.getRect(squares.at(squares.evaluate().length - 1));
        expect(more.right, size.width - 21);
        expect(more.top, 8);
      }
    });

    testWidgets('$label owner Edit profile is the outlined family form',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
      );

      final screen = find.byType(screenType);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      final edit = find.widgetWithText(
        KubusButton,
        l10n.settingsEditProfileTileTitle,
      );
      expect(edit, findsOneWidget);
      final button = tester.widget<KubusButton>(edit);
      expect(button.variant, KubusButtonVariant.secondary);
      expect(button.form, isTrue);
      final rect = tester.getRect(edit);
      if (surface == ProfileSurface.desktopOwner) {
        expect(rect.width, 208);
        expect(rect.right, closeTo(1400, 1));
      } else {
        // R73: Edit profile spans the page under the name and role.
        expect(rect.left, 21);
        expect(rect.width, 348);
      }
    });

    testWidgets('$label owner figures use the quiet profile facts painter',
        (tester) async {
      final provider = _KnownOwnerStatsProvider();
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        injectedProfileProvider: provider,
        size: size,
      );

      final screen = find.byType(screenType);
      expect(
        find.descendant(of: screen, matching: find.byType(KubusStatCard)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: screen,
          matching: find.byType(ProfileFactsStatistics),
        ),
        findsOneWidget,
      );
      final l10n = AppLocalizations.of(tester.element(screen))!;
      Finder figure(String label) => find.descendant(
            of: find.byType(ProfileFactsStatistics),
            matching: find.text(label),
          );
      expect(figure(l10n.userProfilePostsStatLabel), findsOneWidget);
      expect(figure(l10n.userProfileFollowersStatLabel), findsOneWidget);
      expect(figure(l10n.userProfileFollowingStatLabel), findsOneWidget);
      expect(figure(l10n.exhibitionCreatorWorksStep), findsOneWidget);
      // Packet 3.4: a section below may carry the same word as its title.
      expect(figure(l10n.userProfileCollectionsTitle), findsOneWidget);
    });
  }

  testWidgets('a failed own profile read paints no figures', (tester) async {
    for (final (surface, size) in <(ProfileSurface, Size)>[
      (ProfileSurface.mobileOwner, const Size(390, 844)),
      (ProfileSurface.desktopOwner, const Size(1440, 900)),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        injectedProfileProvider: _UnreadProfileProvider(),
        size: size,
      );

      expect(find.text('This did not load.'), findsOneWidget);
      expect(find.byType(ProfileFactsStatistics), findsNothing);
      expect(find.byKey(const ValueKey<String>('profile-fact-value')),
          findsNothing);
    }
  });

  testWidgets('unknown owner figures are omitted while a known zero stays',
      (tester) async {
    for (final (surface, size) in <(ProfileSurface, Size)>[
      (ProfileSurface.mobileOwner, const Size(390, 844)),
      (ProfileSurface.desktopOwner, const Size(1440, 900)),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        injectedProfileProvider: _PartialOwnerStatsProvider(),
        size: size,
      );

      final values = find.byKey(const ValueKey<String>('profile-fact-value'));
      expect(values, findsNWidgets(2));
      expect(tester.widget<Text>(values.at(0)).data, '0');
      expect(tester.widget<Text>(values.at(1)).data, '2');
    }
  });

  testWidgets(
      'without a wallet the people lists offer no link that does nothing',
      (tester) async {
    for (final (surface, size) in <(ProfileSurface, Size)>[
      (ProfileSurface.mobileOwner, const Size(390, 2400)),
      (ProfileSurface.desktopOwner, const Size(1440, 2400)),
    ]) {
      for (final walletless in <bool>[false, true]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpProfileSurface(
          tester,
          surface: surface,
          // An account without a wallet is known by its account id.
          user: ProfileFixtures.user(
            id: walletless
                ? '10000000-0000-4000-8000-000000000096'
                : ProfileFixtures.wallet,
            isArtist: true,
          ),
          ownerWalletless: walletless,
          size: size,
        );
        final figures = tester.widget<ProfileOwnerStatistics>(
          find.byType(ProfileOwnerStatistics),
        );
        expect(figures.onFollowers, walletless ? isNull : isNotNull);
        expect(figures.onFollowing, walletless ? isNull : isNotNull);
      }
    }
  });

  for (final isArtist in [false, true]) {
    testWidgets(
        'desktop Posts take the first column when nothing stands there '
        '(artist $isArtist)', (tester) async {
      // Every list answers, and answers with nothing.
      final api = BackendApiService();
      api.setHttpClient(MockClient((_) async => http.Response(
          '{"success":true,"data":[]}', 200,
          headers: const {'content-type': 'application/json; charset=utf-8'})));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        user: ProfileFixtures.user(isArtist: isArtist),
        size: const Size(1440, 2400),
      );
      await tester.pump(const Duration(seconds: 1));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(desktop.ProfileScreen)),
      )!;
      final posts = find.byWidgetPredicate(
        (widget) =>
            widget is KubusSquareTitle &&
            widget.title == l10n.userProfilePostsTitle,
      );
      expect(posts, findsOneWidget);
      expect(tester.getTopLeft(posts).dx, closeTo(500, 1));
    });

    testWidgets(
        'desktop owner portrait is under You and the name starts at x500',
        (tester) async {
      final user = ProfileFixtures.user(
        name: 'Tina Novak',
        username: 'tina_novak',
        isArtist: true,
      );
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        user: user,
        size: const Size(1440, 900),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(desktop.ProfileScreen)),
      )!;
      final word = find.byWidgetPredicate(
        (widget) =>
            widget is KubusSquareTitle && widget.title == l10n.commonYou,
      );
      final wordHeading = find.descendant(
        of: word,
        matching: find.bySemanticsLabel(l10n.commonYou),
      );
      final portrait = tester.getRect(find.byType(AvatarWidget).first);
      expect(wordHeading, findsOneWidget);
      final wordRect = tester.getRect(wordHeading);
      expect(portrait.width, 209);
      expect(portrait.height, 209);
      expect(portrait.left, closeTo(155, 1));
      expect(portrait.top, greaterThanOrEqualTo(wordRect.bottom));
      expect(portrait.top - wordRect.bottom, lessThanOrEqualTo(55));

      final name = find.text(user.name);
      final nameWidget = tester.widget<Text>(name);
      expect(nameWidget.style?.fontSize, 34);
      expect(nameWidget.style?.height, closeTo(38 / 34, 0.001));
      expect(tester.getTopLeft(name).dx, closeTo(500, 1));
      expect(tester.getTopLeft(name).dy, lessThan(90));
    });
  }

  for (final (width, scale) in const <(double, double)>[
    (390, 1),
    (320, 1),
    (320, 2),
    (390, 1.5),
  ]) {
    testWidgets('R73 phone head at $width, text $scale', (tester) async {
      final user = ProfileFixtures.user(
        name: 'Tina Novak',
        username: 'tina_novak',
        bio: 'A clear profile biography.',
        isArtist: true,
      );
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobileOwner,
        user: user,
        size: Size(width, 844),
        textScale: scale,
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(mobile.ProfileScreen)),
      )!;
      final word = tester.getRect(find.descendant(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is KubusSquareTitle && widget.title == l10n.commonYou,
        ),
        matching: find.bySemanticsLabel(l10n.commonYou),
      ));
      final portrait = tester.getRect(find.byType(AvatarWidget).first);
      expect(word.left, 21);
      expect(portrait.left, 168);
      expect(portrait.top, 77);
      expect(portrait.height, portrait.width);
      if (width == 390) {
        expect(portrait.width, 134);
      } else {
        expect(portrait.right, lessThanOrEqualTo(width - 21));
        expect(portrait.width, greaterThanOrEqualTo(89));
      }
      expect(word.right, lessThanOrEqualTo(portrait.left));
      for (final square in find.byType(HomeSquare).evaluate()) {
        expect(
          tester.getRect(find.byWidget(square.widget)).overlaps(portrait),
          isFalse,
        );
      }

      final name = find.text(user.name);
      final nameRect = tester.getRect(name);
      final handle = tester.getRect(find.text('@tina_novak'));
      final role = tester.getRect(find.text(l10n.settingsRoleArtistTitle));
      final edit = tester.getRect(find.widgetWithText(
        KubusButton,
        l10n.settingsEditProfileTileTitle,
      ));
      final bio = tester.getRect(find.text(user.bio));
      expect(nameRect.left, 21);
      expect(handle.left, 21);
      expect(role.left, 21);
      expect(nameRect.top, greaterThanOrEqualTo(portrait.bottom));
      expect(nameRect.top, greaterThanOrEqualTo(word.bottom));
      expect(tester.widget<Text>(name).style?.fontSize, 24);
      expect(tester.widget<Text>(name).style?.height, closeTo(29 / 24, 0.001));
      expect(handle.top, greaterThan(nameRect.bottom));
      expect(role.top, greaterThan(handle.bottom));
      expect(edit.left, 21);
      expect(edit.width, width - 42);
      expect(edit.top - role.bottom, 21);
      expect(bio.top - edit.bottom, 21);
    });
  }

  testWidgets('R73 an institution leaves Works out of its figures',
      (tester) async {
    for (final (surface, size) in <(ProfileSurface, Size)>[
      (ProfileSurface.mobileOwner, const Size(390, 844)),
      (ProfileSurface.desktopOwner, const Size(1440, 900)),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isInstitution: true),
        injectedProfileProvider: _KnownOwnerStatsProvider(),
        size: size,
      );
      final figures = find.byType(ProfileFactsStatistics);
      final l10n = AppLocalizations.of(tester.element(figures))!;
      expect(
        find.descendant(
          of: figures,
          matching: find.text(l10n.userProfilePostsStatLabel),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: figures,
          matching: find.text(l10n.exhibitionCreatorWorksStep),
        ),
        findsNothing,
      );
    }
  });

  for (final (label, surface, screenType, size) in <(
    String,
    ProfileSurface,
    Type,
    Size,
  )>[
    (
      'phone',
      ProfileSurface.mobileOwner,
      mobile.ProfileScreen,
      const Size(390, 844)
    ),
    (
      'desktop',
      ProfileSurface.desktopOwner,
      desktop.ProfileScreen,
      const Size(1440, 900)
    ),
  ]) {
    testWidgets('$label owner portrait has no role or edit marks',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
      );
      final portrait = find.descendant(
        of: find.byType(screenType),
        matching: find.byType(ProfileOwnerPortrait),
      );
      expect(portrait, findsOneWidget);
      final l10n = AppLocalizations.of(tester.element(portrait))!;
      expect(find.text(l10n.settingsRoleArtistTitle), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          l10n.profileChangePictureLabel,
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: portrait,
          matching: find.byType(KubusAvatarRoleBadge),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: portrait,
          matching: find.byIcon(Icons.edit_outlined),
        ),
        findsNothing,
      );
    });
  }

  testWidgets('packet 3.4 desktop uploaded cover sits on the far right',
      (tester) async {
    final user = ProfileFixtures.user(
      name: 'Tina Novak',
      username: 'tina_novak',
      isArtist: true,
      coverImageUrl: 'https://example.invalid/owner-cover.png',
    );
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwner,
      user: user,
      size: const Size(1440, 1200),
    );

    final cover = tester.getRect(find.byType(ProfileCoverMedia));
    expect(cover.left, closeTo(1076, 1));
    expect(cover.width, closeTo(324, 1));
  });

  for (final (label, surface, screenType, size) in <(
    String,
    ProfileSurface,
    Type,
    Size,
  )>[
    (
      'phone',
      ProfileSurface.mobileOwner,
      mobile.ProfileScreen,
      const Size(390, 844)
    ),
    (
      'desktop',
      ProfileSurface.desktopOwner,
      desktop.ProfileScreen,
      const Size(1440, 900)
    ),
  ]) {
    testWidgets(
        '$label owner profile has no entry motion when reduced motion is on',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
        disableAnimations: true,
        settleEntryAnimation: false,
      );

      final screen = find.byType(screenType);
      final l10n = AppLocalizations.of(tester.element(screen))!;
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is KubusSquareTitle && widget.title == l10n.commonYou,
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: screen, matching: find.byType(FadeTransition)),
        findsNothing,
      );
      expect(
        find.descendant(of: screen, matching: find.byType(SlideTransition)),
        findsNothing,
      );

      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets(
      'packet 3.4 desktop owner keeps collection actionable in the figure row and omits the default cover',
      (tester) async {
    final user = ProfileFixtures.user(
      id: '10000000-0000-4000-8000-000000000096',
      name: 'Tina Novak',
      username: 'tina_novak',
      bio: 'A clear profile biography.',
    );
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwner,
      user: user,
      // Packet 3.4: only a read count is a numeral with its own target.
      injectedProfileProvider: _KnownOwnerStatsProvider(),
      size: const Size(1440, 900),
    );

    final screen = find.byType(desktop.ProfileScreen);
    final l10n = AppLocalizations.of(tester.element(screen))!;
    final figureFinder = find.byType(ProfileFactsStatistics);
    expect(figureFinder, findsOneWidget);
    // Packet 3.4: the Collections section keeps its own heading below.
    expect(
      find.descendant(
        of: figureFinder,
        matching: find.text(l10n.userProfileCollectionsTitle),
      ),
      findsOneWidget,
    );
    expect(find.byType(ProfileCoverMedia), findsNothing);

    final handleTop = tester.getTopLeft(find.text('@tina_novak')).dy;
    final biographyTop = tester.getTopLeft(find.text(user.bio)).dy;
    expect(handleTop, lessThan(biographyTop));

    final followers = find.text(l10n.userProfileFollowersStatLabel);
    final following = find.text(l10n.userProfileFollowingStatLabel);
    final followersTarget =
        find.ancestor(of: followers, matching: find.byType(InkWell));
    final followingTarget =
        find.ancestor(of: following, matching: find.byType(InkWell));
    expect(followersTarget, findsOneWidget);
    expect(followingTarget, findsOneWidget);
    expect(tester.getRect(followersTarget).height, greaterThanOrEqualTo(44));
    expect(tester.getRect(followingTarget).height, greaterThanOrEqualTo(44));
  });

  for (final (label, surface, size) in <(String, ProfileSurface, Size)>[
    ('phone', ProfileSurface.mobileOwner, const Size(390, 844)),
    ('desktop', ProfileSurface.desktopOwner, const Size(1440, 900)),
  ]) {
    testWidgets('$label failed profile read says so and offers Retry',
        (tester) async {
      final provider = _UnreadProfileProvider();
      await pumpProfileSurface(
        tester,
        surface: surface,
        injectedProfileProvider: provider,
        size: size,
      );

      expect(find.text('This did not load.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(provider.reads, 1);
    });
  }
}

/// A session whose own profile could not be read.
class _UnreadProfileProvider extends ProfileProvider {
  int reads = 0;

  @override
  UserProfile? get currentUser => null;

  @override
  bool get isSignedIn => false;

  @override
  bool get isLoading => false;

  @override
  String? get error => 'offline';

  @override
  Future<void> loadAuthenticatedProfile() async => reads++;
}

class _KnownOwnerStatsProvider extends ProfileProvider {
  @override
  int? get knownPostsCount => 47;

  @override
  int? get knownFollowersCount => 1284;

  @override
  int? get knownFollowingCount => 312;

  @override
  int? get knownWorksCount => 18;

  @override
  int? get knownCollectionsCount => 6;
}

class _PartialOwnerStatsProvider extends ProfileProvider {
  @override
  int? get knownPostsCount => 0;

  @override
  int? get knownFollowersCount => 2;

  @override
  int? get knownFollowingCount => null;

  @override
  int? get knownWorksCount => null;

  @override
  int? get knownCollectionsCount => null;
}
