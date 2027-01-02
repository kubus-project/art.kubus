import 'dart:convert';

import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:art_kubus/widgets/profile/profile_account_health_section.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop_own;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_public;
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';

import '../support/profile_fixtures.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/profile_screen_harness.dart';
import '../support/qa_font_loader.dart';

const _portraitKey = ValueKey<String>('profile-opening-portrait');
const _coverKey = ValueKey<String>('profile-opening-cover');
const _largePortraitKey = ValueKey<String>('profile-opening-large-portrait');
const _publicViewKey = ValueKey<String>('profile-public-view-button');
const _previewBarKey = ValueKey<String>('profile-public-preview-bar');
const _exitPreviewKey = ValueKey<String>('profile-preview-exit');

void main() {
  // Measured in the product's own faces.
  setUpAll(QaFontLoader.ensureLoaded);
  TestWidgetsFlutterBinding.ensureInitialized();

  // Every test starts signed out with readable stores: a page read that waits
  // on an unmocked store never ends in fake time.
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    ProfilePackageService.clearMemoryCacheForTesting();
  });
  tearDown(ProfilePackageService.clearMemoryCacheForTesting);

  // These page tests fail against the pre-R76 head: owner and visitor pages
  // had different portrait placement, no shared ratio-aware plate, the old
  // wall did not center the specified short rows, and public preview did not
  // exist as a local mode.

  testWidgets(
    'the shared plate uses its measured local geometry',
    (tester) async {
      for (final desktop in <bool>[false, true]) {
        final geometry = desktop
            ? ProfileOpeningGeometry.desktop(width: 1440)
            : ProfileOpeningGeometry.phone(width: 390);
        for (final owner in <bool>[false, true]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: ProfilePortraitPlate(
                    geometry: geometry,
                    cover: const ColoredBox(
                      key: _coverKey,
                      color: Colors.blue,
                    ),
                    portrait: ColoredBox(
                      key: _innerKey,
                      color: owner ? Colors.amber : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          );

          final cover = tester.getRect(find.byKey(_coverKey));
          final portrait = tester.getRect(find.byKey(_portraitKey));
          expect(cover.left, 0);
          expect(cover.top, 0);
          expect(cover.width, closeTo(geometry.coverWidth, 0.01));
          expect(cover.height, closeTo(geometry.coverHeight, 0.01));
          expect(portrait.left, closeTo(geometry.plateLeft, 0.01));
          expect(portrait.top, closeTo(geometry.plateTop, 0.01));
          expect(portrait.width, closeTo(geometry.plate, 0.01));
          expect(portrait.height, closeTo(geometry.plate, 0.01));
        }
      }
    },
  );

  testWidgets('covered owner and visitor pages share the plate on both sizes',
      (tester) async {
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(() async {
      await fixture.prepare();
      fixture.registerImage(
        'four-three.png',
        await fixture.imageBytes(width: 720, height: 720),
      );
    });
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    try {
      for (final desktop in <bool>[false, true]) {
        Rect? ownerPortrait;
        for (final surface in <ProfileSurface>[
          desktop ? ProfileSurface.desktopOwner : ProfileSurface.mobileOwner,
          desktop ? ProfileSurface.desktopPublic : ProfileSurface.mobilePublic,
        ]) {
          final size = desktop ? const Size(1440, 3200) : const Size(390, 3200);
          await tester.pumpWidget(const SizedBox.shrink());
          await pumpProfileSurface(
            tester,
            surface: surface,
            user: ProfileFixtures.user(
              isArtist: true,
              coverImageUrl: 'https://media.example.test/four-three.png',
            ),
            size: size,
            injectedProfileProvider: surface == ProfileSurface.desktopOwner
                ? _R76OwnerStatsProvider()
                : null,
          );
          await _decodePictures(tester);
          final geometry = desktop
              ? ProfileOpeningGeometry.desktop(
                  width: size.width,
                  coverRatio: 4 / 3,
                )
              : ProfileOpeningGeometry.phone(
                  width: size.width,
                  coverRatio: 4 / 3,
                );
          expect(
            geometry.plate,
            closeTo(desktop ? 254 : 167.5, 0.01),
          );
          expect(geometry.plateLeft, closeTo(desktop ? 144 : 21, 0.01));
          final cover = tester.getRect(find.byKey(_coverKey));
          final portrait = tester.getRect(find.byKey(_portraitKey));
          expect(cover.left, 0);
          expect(cover.top, 0);
          expect(cover.width, closeTo(geometry.coverWidth, 0.1));
          expect(cover.height, closeTo(geometry.coverHeight, 0.1));
          expect(portrait.left, closeTo(geometry.plateLeft, 0.5));
          expect(portrait.top, closeTo(geometry.plateTop, 0.5));
          expect(portrait.width, closeTo(geometry.plate, 0.5));
          if (desktop) {
            final figures = tester.getRect(
              find.byKey(
                const ValueKey<String>('profile-opening-figures'),
              ),
            );
            if (surface == ProfileSurface.desktopOwner) {
              expect(find.text('47'), findsOneWidget);
            }
            final figureWidget = find.byType(ProfileFactsStatistics);
            final l10n = AppLocalizations.of(tester.element(figureWidget))!;
            final label = find.descendant(
              of: figureWidget,
              matching: find.text(l10n.userProfilePostsStatLabel),
            );
            final labelRender = tester.renderObject<RenderParagraph>(label);
            final labelBaseline = tester.getTopLeft(label).dy +
                labelRender.getDryBaseline(
                  labelRender.constraints,
                  TextBaseline.alphabetic,
                )!;
            expect(labelBaseline, closeTo(cover.bottom, 2));
            expect(figures.bottom, lessThanOrEqualTo(cover.bottom + 5.1));
          }
          if (ownerPortrait == null) {
            ownerPortrait = portrait;
          } else {
            expect(portrait.left, closeTo(ownerPortrait.left, 0.1));
            expect(portrait.top, closeTo(ownerPortrait.top, 0.1));
            expect(portrait.width, closeTo(ownerPortrait.width, 0.1));
          }
          expectNoUnexpectedRenderErrors();
        }
      }
      // The follow state is re-read on a one second timer.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });

  testWidgets('uploaded cover portraits keep eight paper pixels; bare is full',
      (tester) async {
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(() async {
      await fixture.prepare();
      fixture.registerImage(
        'portrait.png',
        await fixture.imageBytes(width: 254, height: 254),
      );
    });
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    try {
      for (final covered in <bool>[true, false]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.desktopPublic,
          user: ProfileFixtures.user(
            isArtist: true,
            profileImageUrl: 'https://media.example.test/portrait.png',
            coverImageUrl:
                covered ? 'https://media.example.test/wide.png' : null,
          ),
          size: const Size(1440, 3200),
        );
        await _decodePictures(tester);
        final image = tester.getRect(
          find.descendant(
            of: find.byKey(covered ? _portraitKey : _largePortraitKey),
            matching: find.byType(Image),
          ),
        );
        expect(
          image.width,
          closeTo(covered ? 238 : 437.7, 0.5),
        );
        expect(image.height, closeTo(image.width, 0.5));
        expectNoUnexpectedRenderErrors();
      }
      // The follow state is re-read on a one second timer.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });

  testWidgets(
      'a wide desktop centers the page and keeps its cover on the page edge',
      (tester) async {
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(fixture.prepare);
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    try {
      const size = Size(1920, 1000);
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        user: ProfileFixtures.user(
          coverImageUrl: 'https://media.example.test/wide.png',
        ),
        size: size,
      );
      await pumpProfileFrames(tester);
      final pageLeft = (size.width - ProfileOpeningGeometry.maxPageWidth) / 2;
      final geometry = ProfileOpeningGeometry.desktop(width: 1440);
      final cover = tester.getRect(find.byKey(_coverKey));
      final portrait = tester.getRect(find.byKey(_portraitKey));
      expect(cover.left, closeTo(pageLeft, 0.5));
      expect(cover.top, 0);
      expect(portrait.left, closeTo(pageLeft + geometry.plateLeft, 0.5));
      expect(portrait.top, closeTo(geometry.plateTop, 0.5));

      for (final width in const <double>[1024, 1100]) {
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.desktopPublic,
          user: ProfileFixtures.user(
            coverImageUrl: 'https://media.example.test/wide.png',
          ),
          size: Size(width, 1000),
        );
        await pumpProfileFrames(tester);
        final narrowPortrait = tester.getRect(find.byKey(_portraitKey));
        final uprightMenuRight = KubusIslandMetrics.uprightRailLeft(width) +
            KubusIslandMetrics.thickness +
            KubusOffsetBlock.desktopDepth;
        expect(
          narrowPortrait.left - uprightMenuRight,
          greaterThanOrEqualTo(KubusSpace.s21),
        );
      }
      expectNoUnexpectedRenderErrors();
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });

  for (final surface in <ProfileSurface>[
    ProfileSurface.mobileOwner,
    ProfileSurface.mobilePublic,
    ProfileSurface.desktopOwner,
    ProfileSurface.desktopPublic,
  ]) {
    final desktop = surface == ProfileSurface.desktopOwner ||
        surface == ProfileSurface.desktopPublic;
    testWidgets('$surface uses the large portrait when no cover exists',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: desktop ? const Size(1440, 3200) : const Size(390, 3200),
      );

      expect(find.byKey(_coverKey), findsNothing);
      expect(
        tester
            .widget<DefaultPortrait>(
              find.descendant(
                of: find.byKey(_largePortraitKey),
                matching: find.byType(DefaultPortrait),
              ),
            )
            .margin,
        0,
      );
      final portrait = tester.getRect(find.byKey(_largePortraitKey));
      expect(portrait.width, greaterThan(250));
      expect(portrait.width, portrait.height);
      if (!desktop) {
        expect(portrait.left, closeTo(21, 0.5));
        expect(portrait.top, closeTo(103, 1));
      } else {
        expect(portrait.left, closeTo(419, 1));
        // R76: a drawn portrait starts 78 down.
        expect(portrait.top, closeTo(78, 1));
      }
      expectNoUnexpectedRenderErrors();
    });
  }

  testWidgets('a failed cover settles directly into the large portrait',
      (tester) async {
    final fixture = ProfileImageHttpFixture();
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    try {
      for (final surface in <ProfileSurface>[
        ProfileSurface.mobileOwner,
        ProfileSurface.mobilePublic,
        ProfileSurface.desktopOwner,
        ProfileSurface.desktopPublic,
      ]) {
        final desktop = surface == ProfileSurface.desktopOwner ||
            surface == ProfileSurface.desktopPublic;
        await pumpProfileSurface(
          tester,
          surface: surface,
          user: ProfileFixtures.user(
            isArtist: true,
            coverImageUrl: 'https://media.example.test/failure.png',
          ),
          size: desktop ? const Size(1440, 3200) : const Size(390, 3200),
        );
        await pumpProfileFrames(tester);
        expect(find.byKey(_coverKey), findsNothing);
        final portrait = tester.getRect(find.byKey(_largePortraitKey));
        expect(portrait.width, greaterThan(250));
        expect(portrait.width, portrait.height);
        expect(portrait.left, closeTo(desktop ? 419 : 21, 1));
        // R76: a drawn portrait starts 78 down.
        expect(portrait.top, closeTo(desktop ? 78 : 103, 1));
        expectNoUnexpectedRenderErrors();
      }
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });

  for (final desktop in <bool>[false, true]) {
    for (final count in <int>[1, 3, 4, 5, 6, 7]) {
      testWidgets(
        '${desktop ? 'desktop' : 'phone'} profile works use the R76 $count-work rows',
        (tester) async {
          await pumpProfileSurface(
            tester,
            surface: desktop
                ? ProfileSurface.desktopPublic
                : ProfileSurface.mobilePublic,
            user: ProfileFixtures.user(isArtist: true),
            size: desktop ? const Size(1440, 3200) : const Size(390, 3200),
            artistArtworks: _works(count),
          );

          final tiles = <Rect>[
            for (var index = 0; index < count; index++)
              tester.getRect(
                find.byKey(ValueKey<String>('wall:r76-work-$index')),
              ),
          ];
          expect(tiles, hasLength(count));
          final columns = profileColumnsFor(count, desktop: desktop);
          final firstRowCount = count < columns ? count : columns;
          final pitch = tiles.length < 2 ? 0 : tiles[1].left - tiles[0].left;
          expect(firstRowCount, greaterThan(0));
          if (firstRowCount > 1) {
            expect(
              pitch,
              closeTo(tiles.first.width + (desktop ? 21 : 13), 1),
            );
            expect(
              tiles[1].top - tiles[0].top,
              closeTo(desktop ? 34 : 55, 1),
            );
          } else {
            final wall = tester.getRect(find.byType(ArtworkWall));
            expect(tiles.single.center.dx, closeTo(wall.center.dx, 1));
          }
          if (desktop) {
            final wall = tester.getRect(find.byType(ArtworkWall));
            expect(wall.left, closeTo(419, 1));
            expect(wall.right, closeTo(1400, 1));
          }
          if (count > columns) {
            final firstRow = tiles.take(firstRowCount).toList();
            // A short last row is centred under the rows above it.
            final lastRow =
                tiles.skip(count - ((count - 1) % columns + 1)).toList();
            final firstCenter = (firstRow.first.left + firstRow.last.right) / 2;
            final shortCenter = (lastRow.first.left + lastRow.last.right) / 2;
            expect(shortCenter, closeTo(firstCenter, 1));
            expect(lastRow.first.top, greaterThan(firstRow.first.top));
          }
          expectNoUnexpectedRenderErrors();
        },
      );
    }
  }

  testWidgets('below 1024 a desktop shell uses the centred phone wall',
      (tester) async {
    _serveOwnWorks(6);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwnerInShell,
      user: ProfileFixtures.user(isArtist: true),
      size: const Size(1200, 3200),
      contentWidth: 720,
      artistArtworks: _works(6),
    );

    final wall = tester.getRect(find.byType(ArtworkWall));
    final first = tester.getRect(
      find.byKey(const ValueKey<String>('wall:r76-work-0')),
    );
    final second = tester.getRect(
      find.byKey(const ValueKey<String>('wall:r76-work-1')),
    );
    expect(wall.left, closeTo((1200 - 534) / 2 + 21, 1));
    expect(second.left, greaterThan(first.left));
    expect(second.left - first.right, closeTo(13, 1));
    expect(second.top - first.top, closeTo(55, 1));
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('without works, the latest desktop posts keep the works column',
      (tester) async {
    final user = ProfileFixtures.user(postsCount: 2);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: user,
      size: const Size(1440, 3200),
      posts: ProfileFixtures.posts(
        count: 2,
        authorId: user.id,
        authorName: user.name,
      ),
    );

    final cards = find.byType(CommunityPostCard);
    expect(cards, findsNWidgets(2));
    final first = tester.getRect(cards.at(0));
    final second = tester.getRect(cards.at(1));
    expect(
      first.left + CommunityPostCard.flatActionReach,
      closeTo(419, 1),
    );
    // Each card is set back by its action's reach, so words start on the edge.
    expect(second.left, closeTo(first.left, 1));
    expect(second.right, closeTo(first.right, 1));
    expect(second.top, greaterThanOrEqualTo(first.bottom));
    // The second column stays free for lists and badges.
    expect(first.right, lessThan(920));
    expect(find.text('View all posts'), findsNothing);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('desktop shows View all posts only above the two-card preview',
      (tester) async {
    final user = ProfileFixtures.user(postsCount: 3);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: user,
      size: const Size(1440, 3200),
      posts: ProfileFixtures.posts(
        count: 2,
        authorId: user.id,
        authorName: user.name,
      ),
    );
    expect(find.text('View all posts'), findsOneWidget);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('one desktop post occupies only the left column', (tester) async {
    final user = ProfileFixtures.user(postsCount: 1);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: user,
      size: const Size(1440, 3200),
      posts: ProfileFixtures.posts(
        count: 1,
        authorId: user.id,
        authorName: user.name,
      ),
    );

    final card = tester.getRect(find.byType(CommunityPostCard));
    expect(
      card.left + CommunityPostCard.flatActionReach,
      closeTo(419, 1),
    );
    expect(find.text('View all posts'), findsNothing);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('profile actions stay 55 px high, side by side, with 13 px gap',
      (tester) async {
    for (final (surface, firstKey, secondKey, size) in <(
      ProfileSurface,
      ValueKey<String>,
      ValueKey<String>,
      Size,
    )>[
      (
        ProfileSurface.mobileOwner,
        const ValueKey<String>('profile-edit-button'),
        const ValueKey<String>('profile-public-view-button'),
        const Size(390, 3200),
      ),
      (
        ProfileSurface.mobilePublic,
        const ValueKey<String>('profile-follow-button'),
        const ValueKey<String>('profile-message-button'),
        const Size(390, 3200),
      ),
      (
        ProfileSurface.desktopOwner,
        const ValueKey<String>('profile-edit-button'),
        const ValueKey<String>('profile-public-view-button'),
        const Size(1440, 3200),
      ),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
      );
      await pumpProfileFrames(tester);
      final first = tester.getRect(find.byKey(firstKey));
      final second = tester.getRect(find.byKey(secondKey));
      expect(first.height, closeTo(55, 0.1));
      expect(second.height, closeTo(55, 0.1));
      expect(second.top, closeTo(first.top, 0.1));
      expect(second.left - first.right, closeTo(13, 0.1));
      if (!surface.name.startsWith('desktop')) {
        expect(first.left, closeTo(21, 0.1));
        expect(second.right, closeTo(369, 0.1));
      }
      expectNoUnexpectedRenderErrors();
    }
  });

  for (final (surface, size) in const <(ProfileSurface, Size)>[
    (ProfileSurface.mobilePublic, Size(390, 3200)),
    (ProfileSurface.desktopPublic, Size(1440, 3200)),
  ]) {
    testWidgets(
        'a guest who reports a profile comes back to it (${surface.name})',
        (tester) async {
      Object? asked;
      final user = ProfileFixtures.user(isArtist: true);
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: user,
        size: size,
        onGenerateRoute: (settings) {
          if (settings.name != '/sign-in') return null;
          asked = settings.arguments;
          return MaterialPageRoute<void>(builder: (_) => const Scaffold());
        },
      );
      await pumpProfileFrames(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(ProfileOpening).first))!;
      await tester.tap(find
          .byTooltip(surface == ProfileSurface.mobilePublic
              ? l10n.commonMore
              : l10n.userProfileMoreTooltip)
          .first);
      await pumpProfileFrames(tester, count: 12);
      // Blocking takes somebody away; reporting takes nothing away.
      bool red(String label) => tester
          .widget<KubusOptionRow>(find.widgetWithText(KubusOptionRow, label))
          .destructive;
      expect(red(l10n.userProfileMoreOptionsReportUser), isFalse);
      expect(red(l10n.userProfileMoreOptionsBlockUser), isTrue);
      await tester.tap(find.text(l10n.userProfileMoreOptionsReportUser));
      await pumpProfileFrames(tester, count: 12);
      await tester.tap(find.text('Already have an account? Sign in'));
      await pumpProfileFrames(tester, count: 12);
      final arguments = asked! as Map;
      expect(arguments['redirectRoute'], '/u/${Uri.encodeComponent(user.id)}');
      expect(arguments['returnToOrigin'], isTrue);
    });
  }

  test('on the desktop the cover runs under the menu to the window edge', () {
    // The shell gives only such pages the room beneath the menu.
    expect(const desktop_own.ProfileScreen(), isA<KubusIslandAware>());
    expect(const desktop_public.UserProfileScreen(userId: 'a'),
        isA<KubusIslandAware>());
  });

  testWidgets('Public view shows visitor data and inert relationship actions',
      (tester) async {
    for (final (surface, size) in <(ProfileSurface, Size)>[
      (ProfileSurface.mobileOwner, const Size(390, 3200)),
      (ProfileSurface.desktopOwner, const Size(1440, 3200)),
    ]) {
      _servePublicProfile();
      await pumpProfileSurface(tester, surface: surface, size: size);
      await tester.tap(find.byKey(_publicViewKey));
      await pumpProfileFrames(tester, count: 8);

      expect(find.byKey(_previewBarKey), findsOneWidget);
      expect(find.text('This is what others see.'), findsOneWidget);
      // R76: an ink bar with a light underlined way out, 480 wide at the lower
      // right of a desktop and where the island stands on a phone.
      final bar = tester.getRect(find.byKey(_previewBarKey));
      final colors = KubusFamilyColors.of(
        tester.element(find.byKey(_previewBarKey)),
      );
      final plate = tester.widget<KubusOffsetBlock>(find
          .ancestor(
            of: find.byKey(_previewBarKey),
            matching: find.byType(KubusOffsetBlock),
          )
          .first);
      expect(plate.color, colors.ink);
      expect(bar.height, 56);
      expect(bar.width, size.width == 1440 ? 480 : 348);
      expect(bar.right, size.width == 1440 ? 1400 : 369);
      final exitWords = tester.widget<Text>(find.text('Exit preview')).style!;
      expect(exitWords.color, colors.ground);
      expect(exitWords.decoration, TextDecoration.underline);
      expect(find.byType(ProfileAccountHealthSection), findsNothing);
      expect(find.byKey(_publicViewKey), findsNothing);
      final follow = tester.widget<KubusSquareButton>(
        find.byKey(const ValueKey<String>('profile-follow-button')),
      );
      final message = tester.widget<KubusSquareButton>(
        find.byKey(const ValueKey<String>('profile-message-button')),
      );
      expect(follow.onPressed, isNull);
      expect(message.onPressed, isNull);
      await tester.tap(find.text('Follow'), warnIfMissed: false);
      await tester.tap(find.text('Message'), warnIfMissed: false);
      await tester.pump();
      expect(find.byKey(_previewBarKey), findsOneWidget);
      expectNoUnexpectedRenderErrors();
    }
  });

  for (final way in <String>['exit bar', 'Back', 'browser Back', 'Escape']) {
    for (final desktop in <bool>[false, true]) {
      testWidgets(
          'public preview leaves by $way on ${desktop ? 'desktop' : 'phone'}',
          (tester) async {
        _servePublicProfile();
        await pumpProfileSurface(
          tester,
          surface: desktop
              ? ProfileSurface.desktopOwner
              : ProfileSurface.mobileOwner,
          size: desktop ? const Size(1440, 3200) : const Size(390, 3200),
        );
        await tester.tap(find.byKey(_publicViewKey));
        await pumpProfileFrames(tester, count: 8);

        if (way == 'exit bar') {
          await tester.tap(find.byKey(_exitPreviewKey));
        } else if (way == 'Back') {
          await tester.tap(find.byKey(const Key('page_back')));
        } else if (way == 'browser Back') {
          await tester.binding.handlePopRoute();
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await pumpProfileFrames(tester, count: 8);
        expect(find.byKey(_publicViewKey), findsOneWidget);
        expect(find.byKey(_previewBarKey), findsNothing);
        expectNoUnexpectedRenderErrors();
      });
    }
  }

  testWidgets('a public preview that did not load keeps the desktop exit bar',
      (tester) async {
    _servePublicProfile();
    final api = BackendApiService();
    api.setHttpClient(
      MockClient((request) async => http.Response('Unavailable', 503)),
    );
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwner,
      size: const Size(1440, 900),
    );
    await tester.tap(find.byKey(_publicViewKey));
    // The client repeats a failed read before it gives up.
    await pumpProfileFrames(tester, count: 30);

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.byKey(_previewBarKey), findsOneWidget);
    await tester.tap(find.byKey(_exitPreviewKey));
    await pumpProfileFrames(tester, count: 8);
    expect(find.byKey(_publicViewKey), findsOneWidget);
    expect(find.byKey(_previewBarKey), findsNothing);
    expectNoUnexpectedRenderErrors();
    // The failed reads started the backend health monitor.
    await PublicFallbackService().resetForTesting();
  });

  testWidgets('320 px at 200 percent keeps every profile band in its gutter',
      (tester) async {
    _serveOwnWorks(7);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobileOwner,
      user: ProfileFixtures.user(
        name: 'Ana Kova\u010d Institute for Contemporary Muralism and Practice',
        username: ProfileFixtures.maxLengthUsername,
        isArtist: true,
      ),
      size: const Size(320, 3200),
      textScale: 2,
      artistArtworks: _works(7),
      locale: const Locale('sl'),
    );

    for (final key in const <ValueKey<String>>[
      ValueKey<String>('profile-opening-name'),
      ValueKey<String>('profile-opening-actions'),
      ValueKey<String>('profile-opening-figures'),
      ValueKey<String>('profile-opening-works'),
    ]) {
      final box = tester.getRect(find.byKey(key));
      expect(box.left, greaterThanOrEqualTo(20));
      expect(box.right, lessThanOrEqualTo(300));
    }
    final tiles = <Rect>[
      for (var index = 0; index < 7; index++)
        tester.getRect(find.byKey(ValueKey<String>('wall:r76-work-$index'))),
    ];
    for (final tile in tiles.skip(1)) {
      expect(tile.left, closeTo(tiles.first.left, 0.5));
      expect(tile.width, closeTo(tiles.first.width, 0.5));
    }
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('large phone text gives each public figure a full line',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      size: const Size(320, 3200),
      textScale: 2,
      user: ProfileFixtures.user(isArtist: true),
      publicStats: const <String, int>{
        'posts': 1234,
        'followers': 2345,
        'following': 3456,
        'authoredArtworks': 4567,
      },
      artistArtworks: _works(7),
    );

    final values = <Rect>[
      for (var index = 0; index < 4; index++)
        tester.getRect(
            find.byKey(const ValueKey<String>('profile-fact-value')).at(index)),
    ];
    for (var index = 1; index < values.length; index++) {
      expect(values[index].left, closeTo(values.first.left, 0.5));
      expect(values[index].top, greaterThan(values[index - 1].top));
    }
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('Slovene uses the approved joined-date wording and month case',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      locale: const Locale('sl'),
      size: const Size(390, 3200),
      user: ProfileFixtures.user().copyWith(joinedDate: '2025-11-01'),
    );

    expect(find.text('Tu od novembra 2025'), findsOneWidget);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('English uses the approved short joined-date wording',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      locale: const Locale('en'),
      size: const Size(390, 3200),
      user: ProfileFixtures.user().copyWith(joinedDate: '2025-11-01'),
    );

    expect(find.text('Here since November 2025'), findsOneWidget);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('Slovene public preview uses the approved controls and bar text',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobileOwner,
      locale: const Locale('sl'),
      size: const Size(390, 3200),
    );
    expect(find.text('Dodaj naslovno sliko'), findsOneWidget);
    expect(find.text('Javni profil'), findsOneWidget);
    await tester.tap(find.byKey(_publicViewKey));
    await pumpProfileFrames(tester);
    expect(find.text('Tako te vidijo drugi.'), findsOneWidget);
    expect(find.text('Zapri predogled'), findsOneWidget);
    expectNoUnexpectedRenderErrors();
  });
}

List<Map<String, dynamic>> _works(int count) => <Map<String, dynamic>>[
      for (var index = 0; index < count; index++)
        <String, dynamic>{
          'id': 'r76-work-$index',
          'title': 'Work $index',
          'artistName': 'Ana Kova\u010d',
        },
    ];

class _R76OwnerStatsProvider extends ProfileProvider {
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

const _innerKey = ValueKey<String>('profile-test-portrait');

/// Pictures decode outside the fake clock.
Future<void> _decodePictures(WidgetTester tester) async {
  for (var round = 0; round < 6; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await pumpProfileFrames(tester, count: 3);
  }
}

/// The owner's screen asks the server for their works.
void _serveOwnWorks(int count) {
  final api = BackendApiService();
  api.setHttpClient(MockClient((request) async {
    final works = request.url.path.endsWith('/artworks') &&
        request.url.queryParameters['relationship'] == 'authored';
    return http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'relationship': request.url.queryParameters['relationship'],
        'data': works ? _works(count) : const <Object>[],
      }),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }));
  addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
}

/// Public view reads the visitor's page from the server again.
void _servePublicProfile() {
  final api = BackendApiService();
  api.setHttpClient(MockClient((request) async {
    final Object? body;
    if (request.url.path.startsWith('/api/profiles/') &&
        request.url.pathSegments.length == 3) {
      body = <String, Object?>{
        'data': <String, Object?>{
          'walletAddress': ProfileFixtures.wallet,
          'userId': '10000000-0000-4000-8000-000000000076',
          'displayName': 'Fresh public name',
        },
      };
    } else if (request.url.path.startsWith('/api/achievements/users/')) {
      body = <String, Object?>{
        'success': true,
        'definitions': <Object?>[],
        'progress': <Object?>[],
        'unlocked': <Object?>[],
      };
    } else {
      return http.Response('', 400);
    }
    return http.Response(
      jsonEncode(body),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }));
  addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
}
