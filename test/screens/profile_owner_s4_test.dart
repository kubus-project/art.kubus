import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop;
import 'package:art_kubus/widgets/common/kubus_stat_card.dart';
import 'package:art_kubus/widgets/detail/first_view_column.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:art_kubus/widgets/profile/profile_owner_identity.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

import '../support/profile_fixtures.dart';
import '../support/profile_image_http_fixture.dart';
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
      expect(squares, findsNWidgets(4));
      final portrait = tester.getRect(find.byKey(
        const ValueKey<String>('profile-opening-large-portrait'),
      ));
      final identity = find.byKey(
        const ValueKey<String>('profile_display_name'),
      );
      expect(tester.widget<Text>(identity).textSpan?.toPlainText(),
          contains('Ana Kova'));
      expect(_ownTitle, findsOneWidget);
      for (final element in squares.evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(rect.width, 48);
        expect(rect.height, 48);
        expect(rect.overlaps(portrait), isFalse);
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
      final edit = find.byKey(const ValueKey<String>('profile-edit-button'));
      final preview =
          find.byKey(const ValueKey<String>('profile-public-view-button'));
      expect(edit, findsOneWidget);
      final button = tester.widget<KubusSquareButton>(edit);
      expect(button.label, l10n.settingsEditProfileTileTitle);
      expect(button.outlined, isFalse);
      expect(tester.widget<KubusSquareButton>(preview).outlined, isTrue);
      final rect = tester.getRect(edit);
      if (surface == ProfileSurface.desktopOwner) {
        final word = tester.getRect(_ownTitle);
        expect(word.left, closeTo(920, 1));
        expect(rect.left, closeTo(word.right + 34, 1));
        expect(
          tester.getRect(preview).right,
          closeTo(1400, 1),
        );
      } else {
        // The 348 px phone measure fits both actions on one line.
        expect(rect.left, 21);
        expect(rect.width, closeTo(167.5, 0.1));
        expect(tester.getRect(preview).left - rect.right, closeTo(13, 0.1));
      }
      expect(tester.getRect(preview).top, closeTo(rect.top, 0.1));
      expect(rect.height, closeTo(55, 0.1));
      expect(tester.getRect(preview).height, closeTo(55, 0.1));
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

  testWidgets('a visitor gets no people link for an account without a wallet',
      (tester) async {
    for (final (surface, size) in <(ProfileSurface, Size)>[
      (ProfileSurface.mobilePublic, const Size(390, 2400)),
      (ProfileSurface.desktopPublic, const Size(1440, 2400)),
    ]) {
      for (final walletless in <bool>[false, true]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpProfileSurface(
          tester,
          surface: surface,
          user: ProfileFixtures.user(
            id: walletless
                ? '10000000-0000-4000-8000-000000000096'
                : ProfileFixtures.wallet,
            isArtist: true,
          ),
          publicStats: const <String, int>{'followers': 12, 'following': 3},
          size: size,
        );
        final figures = tester.widget<ProfileFactsStatistics>(
          find.byType(ProfileFactsStatistics),
        );
        expect(figures.facts!.onFollowers, walletless ? isNull : isNotNull);
        expect(figures.facts!.onFollowing, walletless ? isNull : isNotNull);
      }
    }
  });

  for (final isArtist in [false, true]) {
    testWidgets(
        'desktop without posts says so in one line where pictures start '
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
      // The word stands over the short line too (29 December, point 4), and
      // the line starts where pictures start.
      expect(posts, findsOneWidget);
      final geometry = ProfileOpeningGeometry.desktop(width: 1440);
      expect(
        tester.getTopLeft(find.text(l10n.profileNoPostsYetDescription)).dx,
        closeTo(geometry.contentLeft, 1),
      );
    });

    testWidgets('desktop owner uses the R76 large portrait and person column',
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
      final portrait = tester.getRect(find.byType(AvatarWidget).first);
      // R76: a drawn portrait starts 78 down and stands 34 above the line.
      expect(portrait.width, closeTo(393.6875, 1));
      expect(portrait.height, closeTo(393.6875, 1));
      expect(portrait.left, closeTo(419, 1));
      expect(portrait.top, closeTo(78, 1));

      final name = find.byKey(
        const ValueKey<String>('profile_display_name'),
      );
      final wordRect = tester.getRect(_ownTitle);
      final nameWidget = tester.widget<Text>(name);
      expect(nameWidget.style?.fontSize, 34);
      expect(nameWidget.style?.height, closeTo(1.12, 0.001));
      expect(wordRect.left, closeTo(920, 1));
      expect(
        tester.getTopLeft(name).dx,
        closeTo(wordRect.right + 34, 1),
      );
      expect(nameWidget.textSpan?.toPlainText(), user.name);
      final word = tester.widget<ProfileSlantedWord>(
        _ownTitle,
      );
      expect(word.word, l10n.commonYou);
    });
  }

  // Without a cover the portrait takes the whole column where the two actions
  // still stand above the island, else three of the four columns, else what is
  // left for it, down to two.
  for (final (width, height, scale, side)
      in const <(double, double, double, double)>[
    (390, 844, 1, 258),
    (390, 932, 1, 348),
    (320, 844, 1, 278),
    // The two actions stand one under the other from here on.
    (320, 844, 1.5, 205),
    // "Add a cover" stands under the word here, and nothing leaves the actions
    // in sight: two columns, so that the page opens on the name.
    (320, 844, 2, 133),
    // The actions stand one under the other, and the portrait gives way.
    (390, 844, 1.5, 213),
  ]) {
    testWidgets('R76 phone opening at ${width}x$height, text $scale',
        (tester) async {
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
        size: Size(width, height),
        textScale: scale,
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(mobile.ProfileScreen)),
      )!;
      final portrait = tester.getRect(find.byType(AvatarWidget).first);
      expect(portrait.left, 21);
      expect(portrait.top, 103);
      expect(portrait.height, portrait.width);
      expect(portrait.width, closeTo(side, 0.5));
      for (final square in find.byType(HomeSquare).evaluate()) {
        expect(
          tester.getRect(find.byWidget(square.widget)).overlaps(portrait),
          isFalse,
        );
      }

      final name = find.byKey(
        const ValueKey<String>('profile_display_name'),
      );
      final nameRect = tester.getRect(name);
      final meta = tester.getRect(
        find.byKey(const ValueKey<String>('profile-opening-meta')),
      );
      final edit = tester.getRect(
        find.byKey(const ValueKey<String>('profile-edit-button')),
      );
      final publicView = tester.getRect(
        find.byKey(const ValueKey<String>('profile-public-view-button')),
      );
      final bio = tester.getRect(find.text(user.bio));
      expect(nameRect.left, 21);
      expect(meta.left, 21);
      expect(nameRect.top, greaterThanOrEqualTo(portrait.bottom));
      expect(tester.widget<Text>(name).textSpan?.toPlainText(), user.name);
      final word = tester.widget<ProfileSlantedWord>(
        _ownTitle,
      );
      expect(word.word, l10n.commonYou);
      final expectedNameSize = (width - 42) / scale < 225 ? 24.0 : 34.0;
      expect(tester.widget<Text>(name).style?.fontSize, expectedNameSize);
      expect(
        tester.widget<Text>(name).style?.height,
        closeTo(1.12, 0.001),
      );
      expect(meta.top, greaterThan(nameRect.bottom));
      expect(edit.left, 21);
      final contentWidth = width - 42;
      final stacked = contentWidth < 254 * scale;
      expect(
        edit.width,
        closeTo(
          stacked ? contentWidth : (contentWidth - 13) / 2,
          0.1,
        ),
      );
      expect(edit.top, greaterThan(meta.bottom));
      if (stacked) {
        expect(publicView.left, 21);
        // R76: the drawn pair keeps its 13 gap when stacked.
        expect(publicView.top - edit.bottom, closeTo(13, 0.1));
      } else {
        expect(publicView.top, closeTo(edit.top, 0.1));
        expect(publicView.left - edit.right, closeTo(13, 0.1));
      }
      expect(bio.top, greaterThan(publicView.bottom));
    });
  }

  for (final (size, bars) in const <(Size, EdgeInsets)>[
    (Size(360, 800), EdgeInsets.zero),
    // A common Android phone with its clock and gesture bar.
    (Size(360, 800), EdgeInsets.only(top: 24, bottom: 16)),
    (Size(375, 812), EdgeInsets.zero),
    (Size(390, 844), EdgeInsets.zero),
    (Size(430, 932), EdgeInsets.zero),
    // A low window: the portrait gives way, down to two of the four columns.
    (Size(360, 740), EdgeInsets.zero),
  ]) {
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      testWidgets(
          'the own page opens with both actions above the island '
          '(${size.width.toInt()}x${size.height.toInt()}, $bars, $locale)',
          (tester) async {
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.mobileOwner,
          user: ProfileFixtures.user(
            name: 'Studio 08',
            username: 'studio08',
            isArtist: true,
          ),
          size: size,
          locale: locale,
          systemBars: bars,
        );
        for (final key in const <String>[
          'profile-edit-button',
          'profile-public-view-button',
        ]) {
          final action = find.byKey(ValueKey<String>(key));
          expect(
            tester.getRect(action).bottom,
            lessThanOrEqualTo(
              size.height - KubusIslandMetrics.slot(tester.element(action)),
            ),
            reason: key,
          );
        }
      });
    }
  }

  for (final size in const <Size>[Size(390, 844), Size(320, 900)]) {
    testWidgets(
        'with larger letters both own actions stand above the island '
        '(${size.width.toInt()}x${size.height.toInt()})', (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobileOwner,
        user: ProfileFixtures.user(
          name: 'Studio 08',
          username: 'studio08',
          isArtist: true,
        ),
        size: size,
        textScale: 1.5,
      );
      final action = find.byKey(
        const ValueKey<String>('profile-public-view-button'),
      );
      expect(
        tester.getRect(action).bottom,
        lessThanOrEqualTo(
          size.height - KubusIslandMetrics.slot(tester.element(action)),
        ),
      );
    });
  }

  testWidgets('a window made lower and high again keeps both actions in sight',
      (tester) async {
    final portrait =
        find.byKey(const ValueKey<String>('profile-opening-large-portrait'));
    Future<void> pump(double height) => pumpProfileSurface(
          tester,
          surface: ProfileSurface.mobileOwner,
          user: ProfileFixtures.user(name: 'Studio 08', username: 'studio08'),
          size: Size(390, height),
        );
    await pump(932);
    expect(tester.getSize(portrait).width, 348);
    final face = tester.state(find
        .descendant(of: portrait, matching: find.byType(AvatarWidget))
        .first);
    for (final (height, side) in const [(844.0, 258.0), (932.0, 348.0)]) {
      await pump(height);
      expect(tester.getSize(portrait).width, side);
      final action = find.byKey(
        const ValueKey<String>('profile-public-view-button'),
      );
      expect(
        tester.getRect(action).bottom,
        lessThanOrEqualTo(
            height - KubusIslandMetrics.slot(tester.element(action))),
      );
      // The same portrait, not one loaded anew.
      expect(
          tester.state(find
              .descendant(of: portrait, matching: find.byType(AvatarWidget))
              .first),
          same(face));
    }
  });

  testWidgets('on the smallest phone the page still opens on the own name',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobileOwner,
      user: ProfileFixtures.user(name: 'Studio 08', username: 'studio08'),
      size: const Size(320, 568),
    );
    final portrait =
        find.byKey(const ValueKey<String>('profile-opening-large-portrait'));
    expect(tester.getSize(portrait).width, FirstViewColumn.twoColumns(278));
    expect(
      tester.getRect(find.text('Studio 08').first).bottom,
      lessThanOrEqualTo(
          568 - KubusIslandMetrics.slot(tester.element(portrait))),
    );
  });

  for (final size in const [Size(390, 800), Size(390, 780)]) {
    testWidgets(
        'with larger letters a visitor sees Follow and Message above the '
        'island (${size.width.toInt()}x${size.height.toInt()})',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        user: ProfileFixtures.user(
          name: 'Studio 08',
          username: 'studio08',
          isArtist: true,
        ),
        size: size,
        textScale: 1.5,
      );
      final message = find.byKey(
        const ValueKey<String>('profile-message-button'),
      );
      expect(
        tester.getRect(message).bottom,
        lessThanOrEqualTo(
          size.height - KubusIslandMetrics.slot(tester.element(message)),
        ),
      );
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

  testWidgets('R76 figure numerals use the width of the profile surface',
      (tester) async {
    for (final (surface, size, contentWidth, expectedSize, expectedWeight) in <(
      ProfileSurface,
      Size,
      double?,
      double,
      FontWeight,
    )>[
      (
        ProfileSurface.mobileOwner,
        const Size(390, 844),
        null,
        34,
        FontWeight.w400,
      ),
      (
        ProfileSurface.desktopOwner,
        const Size(1440, 900),
        null,
        44,
        FontWeight.w300,
      ),
      (
        ProfileSurface.desktopOwnerInShell,
        const Size(1200, 900),
        720,
        34,
        FontWeight.w400,
      ),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
        contentWidth: contentWidth,
        injectedProfileProvider: _KnownOwnerStatsProvider(),
      );
      final value = tester.widget<Text>(
        find.byKey(const ValueKey<String>('profile-fact-value')).first,
      );
      expect(value.style?.fontSize, expectedSize, reason: '$surface');
      expect(value.style?.fontWeight, expectedWeight, reason: '$surface');
      expectNoUnexpectedRenderErrors();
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
        matching: find.byKey(
          const ValueKey<String>('profile-opening-large-portrait'),
        ),
      );
      expect(portrait, findsOneWidget);
      final l10n = AppLocalizations.of(tester.element(portrait))!;
      // R76: the role stands on one line with the handle.
      expect(find.textContaining('· ${l10n.peopleRoleArtist}'), findsOneWidget);
      expect(
          find.bySemanticsLabel(l10n.profileChangePictureLabel), findsNothing);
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

  testWidgets('R76 desktop uploaded cover begins at the page edge',
      (tester) async {
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(fixture.prepare);
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    try {
      const coverUrl = 'https://media.example.test/wide.png';
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        user: ProfileFixtures.user(
          name: 'Tina Novak',
          username: 'tina_novak',
          isArtist: true,
          coverImageUrl: coverUrl,
        ),
        size: const Size(1440, 1200),
      );
      final cover = tester.getRect(
        find.byKey(const ValueKey<String>('profile-opening-cover')),
      );
      final portrait = tester.getRect(
        find.byKey(const ValueKey<String>('profile-opening-portrait')),
      );
      expect(cover.left, 0);
      expect(cover.top, 0);
      expect(cover.width, closeTo(899, 1));
      expect(portrait.left, closeTo(144, 1));
      expect(portrait.bottom, greaterThan(cover.bottom));
      expect(
        find.byKey(const ValueKey<String>('profile-opening-large-portrait')),
        findsNothing,
      );
    } finally {
      debugNetworkImageHttpClientProvider = previous;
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
        find.descendant(
          of: screen,
          matching: find.byKey(
            const ValueKey<String>('profile-opening-name'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey<String>('profile_display_name')),
            )
            .textSpan
            ?.toPlainText(),
        'Ana Kova\u010d',
      );
      expect(
        tester.widget<ProfileSlantedWord>(_ownTitle).word,
        l10n.commonYou,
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
    expect(
      find.byKey(const ValueKey<String>('profile-opening-cover')),
      findsNothing,
    );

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

/// R76: "Works." and "Posts." are slanted words too; the page's own title
/// is the one that is its first heading.
final Finder _ownTitle = find.byWidgetPredicate(
  (widget) => widget is ProfileSlantedWord && widget.headingLevel == 1,
);
