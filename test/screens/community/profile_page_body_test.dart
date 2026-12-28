import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_section_order.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:art_kubus/widgets/profile/profile_gone_body.dart';
import 'package:art_kubus/widgets/profile/profile_avatar_mount.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/widgets/artist_badge.dart';
import 'package:art_kubus/widgets/institution_badge.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/qa_font_loader.dart';
import '../../support/profile_fixtures.dart';
import '../../support/profile_screen_harness.dart';

void main() {
  // The figures are measured: the family's own faces decide what fits.
  setUpAll(QaFontLoader.ensureLoaded);

  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() {
    ProfilePackageService.clearMemoryCacheForTesting();
    api = BackendApiService();
    api.setHttpClient(legacyProfileClient());
  });
  tearDown(() => api.setHttpClient(http.Client()));

  test('one full page of posts is never called the total', () {
    expect(ownerPostsTotal(0, 7, complete: true), 0);
    expect(ownerPostsTotal(3, null, complete: true), 3);
    expect(ownerPostsTotal(20, null, complete: false), isNull);
    expect(ownerPostsTotal(20, 64, complete: false), 64);
    expect(ownerPostsTotal(5, 2, complete: true), 5);
    // A figure smaller than what was read is no total either.
    expect(ownerPostsTotal(20, 0, complete: false), isNull);
  });

  testWidgets('a work shows its own picture, credited or not', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProfileArtworkWallSection(
            onOpen: (_) {},
            items: const <Map<String, dynamic>>[
              // What an artist uploads carries no photographer or licence.
              <String, dynamic>{
                'id': 'own',
                'title': 'Own upload',
                'imageUrl': 'https://example.test/own.png',
              },
              <String, dynamic>{'id': 'bare', 'title': 'No picture'},
            ],
          ),
        ),
      ),
    ));
    await tester.pump();
    final items = tester.widget<ArtworkWall>(find.byType(ArtworkWall)).items;
    expect(items.first.imageUrl, contains('own.png'));
    expect(items.last.imageUrl, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('documented work View all appears from a known total',
      (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProfileArtworkWallSection(
            title: 'Public art added',
            slantedTitle: false,
            items: const <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'documented-first',
                'title': 'First documented work',
                'markerType': 'street_art',
              },
              <String, dynamic>{
                'id': 'documented-second',
                'title': 'Second documented work',
                'markerType': 'street_art',
              },
            ],
            totalCount: 9,
            onOpen: (_) {},
            onViewAll: () => opened = true,
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(find.text('View all'), findsOneWidget);
    await tester.tap(find.text('View all'));
    expect(opened, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('phone and desktop pages share one profile painter',
      (tester) async {
    final surfaces = <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
      ProfileSurface.desktopPublicInShellStack,
    ];

    for (final surface in surfaces) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true, isVerified: true),
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        phoneMenu: surface == ProfileSurface.mobilePublic,
        publicEntityView: surface == ProfileSurface.desktopPublic,
      );

      expect(find.byType(ProfilePageBody), findsOneWidget, reason: '$surface');
      expectNoUnexpectedRenderErrors();
    }
  });

  testWidgets('self view removes every relationship and moderation action',
      (tester) async {
    final user = ProfileFixtures.user(isArtist: true);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: user,
      viewerIsSubject: true,
      phoneMenu: true,
    );

    expect(find.text('Follow'), findsNothing);
    expect(find.text('Message'), findsNothing);
    expect(find.byIcon(Icons.more_horiz), findsNothing);
    expect(find.text('Block user'), findsNothing);
    expect(find.text('Report user'), findsNothing);
  });

  testWidgets('a failed critical read has Retry and no empty invitation',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      phoneMenu: true,
      loadOutcome:
          Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
        const PublicEntityTransientFailure<ProfileCriticalPackage>(
          reason: 'fixture failure',
        ),
      ),
    );

    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.userProfileLoadFailedBody), findsNothing);
    expect(find.byType(ProfilePageBody), findsNothing);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('a failed second read on phone and desktop retries into lists',
      (tester) async {
    const jsonUtf8 = <String, String>{
      'content-type': 'application/json; charset=utf-8',
    };
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final profiles = <({String label, User user})>[
      (
        label: 'artist',
        user: ProfileFixtures.user(isArtist: true, postsCount: 1),
      ),
      (
        label: 'institution',
        user: ProfileFixtures.user(
          isInstitution: true,
          postsCount: 1,
          fieldOfWork: const <String>[],
          yearsActive: 0,
        ),
      ),
      (label: 'person', user: ProfileFixtures.user(postsCount: 1)),
    ];

    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      for (final profile in profiles) {
        // A page keeps its state unless it leaves the tree between profiles.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        ProfilePackageService.clearMemoryCacheForTesting();
        final user = profile.user;
        api.setHttpClient(legacyProfileClient((request) async {
          if (request.url.path == '/api/community/posts') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'data': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'retry-post',
                    'content': 'Retry post',
                    'createdAt': '2026-12-24T12:00:00Z',
                    'authorId': user.id,
                    'authorWallet': user.id,
                    'authorName': user.name,
                  },
                ],
              }),
              200,
              headers: jsonUtf8,
            );
          }
          if (request.url.path.endsWith('/artworks')) {
            final relationship =
                request.url.queryParameters['relationship'] ?? 'authored';
            final title = relationship == 'documented'
                ? 'Retry public art'
                : 'Retry work';
            return http.Response(
              jsonEncode(<String, Object?>{
                'relationship': relationship,
                'data': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'retry-$relationship',
                    'title': title,
                    'relationship': relationship,
                    'artistName': user.name,
                  },
                ],
                'pagination': <String, int>{'total': 1},
              }),
              200,
              headers: jsonUtf8,
            );
          }
          if (request.url.path == '/api/collections') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'data': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'retry-collection',
                    'name': 'Retry collection',
                  },
                ],
              }),
              200,
              headers: jsonUtf8,
            );
          }
          if (request.url.path == '/api/events') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'data': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'retry-event',
                    'title': 'Retry event',
                    'createdBy': user.id,
                  },
                ],
              }),
              200,
              headers: jsonUtf8,
            );
          }
          return http.Response('', 404);
        }));

        await pumpProfileSurface(
          tester,
          surface: surface,
          user: user,
          size: surface == ProfileSurface.mobilePublic
              ? const Size(390, 844)
              : const Size(1440, 900),
          phoneMenu: surface == ProfileSurface.mobilePublic,
          initialExtendedPackageFuture:
              Future<ProfileExtendedPackage?>.value(null),
        );

        expect(
          find.text(l10n.commonDidNotLoad, findRichText: true),
          findsOneWidget,
          reason: '$surface ${profile.label}',
        );
        expect(find.text(l10n.commonRetry), findsOneWidget,
            reason: '$surface ${profile.label}');
        expect(find.text(l10n.userProfileNoPostsTitle), findsNothing,
            reason: '$surface ${profile.label}');
        expect(find.text(l10n.userProfileNoCollectionsTitle), findsNothing,
            reason: '$surface ${profile.label}');
        expect(find.byType(KubusSectionLoading), findsNothing,
            reason: '$surface ${profile.label}');
        expect(find.byType(InlineLoading), findsNothing,
            reason: '$surface ${profile.label}');

        // R76: the opening is tall; on a phone Retry is reached by scrolling.
        await tester.ensureVisible(find.text(l10n.commonRetry));
        await tester.pump();
        await tester.tap(find.text(l10n.commonRetry));
        await tester.pumpAndSettle();

        expect(
          find.text(l10n.commonDidNotLoad, findRichText: true),
          findsNothing,
          reason: '$surface ${profile.label}',
        );
        expect(find.text(l10n.commonRetry), findsNothing,
            reason: '$surface ${profile.label}');
        expect(find.text('Retry post'), findsOneWidget,
            reason: '$surface ${profile.label}');
        // An institution's page leads with its programme and collections.
        expect(find.text('Retry work'),
            user.isInstitution ? findsNothing : findsOneWidget,
            reason: '$surface ${profile.label}');
        expect(find.text('Retry public art'), findsOneWidget,
            reason: '$surface ${profile.label}');
        expect(find.text('Retry collection'), findsOneWidget,
            reason: '$surface ${profile.label}');
        if (user.isArtist || user.isInstitution) {
          expect(find.text('Retry event'), findsOneWidget,
              reason: '$surface ${profile.label}');
        }
        expectNoUnexpectedRenderErrors();
      }
    }
  });

  testWidgets('one failed list keeps its heading beside lists that read',
      (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      ProfilePackageService.clearMemoryCacheForTesting();
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        phoneMenu: surface == ProfileSurface.mobilePublic,
        initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.value(
          ProfileFixtures.extended(
            initialPosts: ProfileFixtures.posts(count: 1),
            artistArtworks: const <Map<String, dynamic>>[
              <String, dynamic>{'id': 'read-work', 'title': 'Read work'},
            ],
            documentedArtworksUnavailable: true,
            artistCollections: const <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'read-collection',
                'name': 'Read collection',
              },
            ],
          ),
        ),
      );

      expect(
        find.text(l10n.commonDidNotLoad, findRichText: true),
        findsOneWidget,
        reason: '$surface',
      );
      expect(find.text(l10n.commonRetry), findsOneWidget, reason: '$surface');
      expect(
        find.textContaining(l10n.profilePublicArtAddedTitle,
            findRichText: true),
        findsOneWidget,
        reason: '$surface keeps the failed list heading',
      );
      expect(find.text('Read work'), findsOneWidget, reason: '$surface');
      expect(find.text('Read collection'), findsOneWidget, reason: '$surface');
      expect(find.textContaining('Mural study number 1'), findsOneWidget,
          reason: '$surface');
      expect(find.byType(KubusSectionLoading), findsNothing,
          reason: '$surface');
      expectNoUnexpectedRenderErrors();
    }
  });

  testWidgets('one Retry reads the gallery and the failed works again',
      (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      ProfilePackageService.clearMemoryCacheForTesting();
      // Only an account with a profile id has a gallery to read.
      final user = ProfileFixtures.user(isArtist: true).copyWith(
        profileId: '7d1f3a52-0c5e-4f0b-9a57-2f1f0c6f7a10',
        walletAddress: ProfileFixtures.wallet,
      );
      var galleryReads = 0;
      api.setHttpClient(MockClient((request) async {
        const headers = <String, String>{
          'content-type': 'application/json; charset=utf-8',
        };
        if (request.url.path.endsWith('/gallery')) {
          galleryReads += 1;
          return galleryReads == 1
              ? http.Response('{"success":false}', 400, headers: headers)
              : http.Response(
                  '{"success":false,"message":"Route not found"}', 404,
                  headers: headers);
        }
        if (request.url.path.endsWith('/artworks')) {
          final relationship =
              request.url.queryParameters['relationship'] ?? 'authored';
          return http.Response(
            jsonEncode(<String, Object?>{
              'relationship': relationship,
              'data': <Map<String, Object?>>[
                if (relationship == 'authored')
                  <String, Object?>{
                    'id': 'retry-work',
                    'title': 'Retry work',
                    'relationship': relationship,
                    'artistName': user.name,
                  },
              ],
              'pagination': <String, int>{
                'total': relationship == 'authored' ? 1 : 0,
              },
            }),
            200,
            headers: headers,
          );
        }
        return http.Response('', 404);
      }));
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: user,
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        phoneMenu: surface == ProfileSurface.mobilePublic,
        authoredArtworksUnavailable: true,
        posts: ProfileFixtures.posts(count: 1),
      );
      expect(galleryReads, 1, reason: '$surface');
      expect(find.text('Retry work'), findsNothing, reason: '$surface');
      final retry = find.text(l10n.commonRetry);
      expect(retry, findsOneWidget, reason: '$surface');
      await tester.ensureVisible(retry);
      await tester.pump();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(galleryReads, 2, reason: '$surface');
      expect(find.text('Retry work'), findsOneWidget, reason: '$surface');
      expectNoUnexpectedRenderErrors();
    }
  });

  testWidgets('a read list of works that holds none says 0', (tester) async {
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      ProfilePackageService.clearMemoryCacheForTesting();
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(
          postsCount: 0,
          followersCount: 0,
          followingCount: 0,
        ).copyWith(walletAddress: ProfileFixtures.wallet),
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        phoneMenu: surface == ProfileSurface.mobilePublic,
        publicStats: const <String, int>{},
      );
      final statistics = find.byType(ProfileFactsStatistics);
      expect(find.descendant(of: statistics, matching: find.text('Works')),
          findsOneWidget,
          reason: '$surface');
      // The posts were read too, and there are none.
      expect(find.descendant(of: statistics, matching: find.text('0')),
          findsNWidgets(2),
          reason: '$surface');
      expectNoUnexpectedRenderErrors();
    }
  });

  testWidgets('unknown figures stay out while available list links remain',
      (tester) async {
    final noCounts = ProfileFixtures.user(
      postsCount: 0,
      followersCount: 0,
      followingCount: 0,
    ).copyWith(walletAddress: ProfileFixtures.wallet);
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      ProfilePackageService.clearMemoryCacheForTesting();
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: noCounts,
        phoneMenu: surface == ProfileSurface.mobilePublic,
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        publicStats: const <String, int>{},
        authoredArtworksUnavailable: true,
      );
      final statistics = find.byType(ProfileFactsStatistics);
      expect(statistics, findsOneWidget, reason: '$surface');
      expect(
        find.descendant(
          of: statistics,
          matching: find.text('Posts'),
        ),
        // Read a moment ago and empty: a known 0.
        findsOneWidget,
        reason: '$surface',
      );
      for (final label in const <String>['Followers', 'Following', 'Works']) {
        expect(
          find.descendant(of: statistics, matching: find.text(label)),
          findsOneWidget,
          reason: '$surface $label is a list link',
        );
      }
      // Only the posts, which were read; no other number is made up.
      expect(find.text('0'), findsOneWidget, reason: '$surface');
      expectNoUnexpectedRenderErrors();
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: noCounts,
      phoneMenu: true,
      publicStats: const <String, int>{'posts': 0},
      authoredArtworksUnavailable: true,
    );
    final statistics = find.byType(ProfileFactsStatistics);
    expect(find.descendant(of: statistics, matching: find.text('Posts')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('profile-fact-value')),
        findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    for (final label in const <String>['Followers', 'Following', 'Works']) {
      expect(
        find.descendant(of: statistics, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('unknown list links invoke the same destinations as figures',
      (tester) async {
    final opened = <String>[];
    void followers() => opened.add('followers');
    void following() => opened.add('following');
    void works() => opened.add('works');
    final user = ProfileFixtures.user();
    final themeProvider = ThemeProvider();
    Widget app(ProfileFacts facts) => MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: themeProvider.darkTheme,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                child: ProfileFactsStatistics(facts: facts),
              ),
            ),
          ),
        );

    ProfileFacts facts({
      int? followersCount,
      int? followingCount,
      int? worksCount,
    }) =>
        ProfileFacts(
          user: user,
          postsCount: null,
          followersCount: followersCount,
          followingCount: followingCount,
          worksCount: worksCount,
          hasPublicWork: false,
          onFollowers: followers,
          onFollowing: following,
          onWorks: works,
        );

    await tester.pumpWidget(app(facts()));
    await tester.pump();
    expect(find.text('0'), findsNothing);
    await tester.tap(find.text('Followers'));
    await tester.tap(find.text('Following'));
    await tester.tap(find.text('Works'));
    expect(opened, <String>['followers', 'following', 'works']);

    await tester.pumpWidget(
      app(facts(followersCount: 11, followingCount: 12, worksCount: 13)),
    );
    await tester.pump();
    final values = find.byKey(const ValueKey<String>('profile-fact-value'));
    expect(values, findsNWidgets(3));
    for (var index = 0; index < 3; index++) {
      await tester.tap(values.at(index));
    }
    expect(
      opened,
      <String>[
        'followers',
        'following',
        'works',
        'followers',
        'following',
        'works',
      ],
    );
  });

  testWidgets('gone and private public profiles use the no-retry gone state',
      (tester) async {
    for (final state in const <String>['gone', 'private']) {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublic,
        phoneMenu: true,
        loadOutcome:
            Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
          const PublicEntityNotFound<ProfileCriticalPackage>(),
        ),
      );
      expect(find.byType(ProfileGoneBody), findsOneWidget, reason: state);
      expect(find.text('Retry'), findsNothing, reason: state);
    }
  });

  testWidgets('manual section order is the visible order for each host',
      (tester) async {
    for (final surface in <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(
          isArtist: true,
          isVerified: true,
          showAchievements: true,
        ),
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        phoneMenu: surface == ProfileSurface.mobilePublic,
        withAchievements: true,
        posts: ProfileFixtures.posts(),
        artistArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'order-work', 'title': 'First work'},
        ],
        documentedArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'order-public-art',
            'title': 'First public wall',
            'relationship': 'documented',
            'artistName': 'Another artist',
          },
        ],
      );
      expect(publicProfileSections, <ProfileSection>[
        ProfileSection.identity,
        ProfileSection.stats,
        ProfileSection.work,
        ProfileSection.publicArt,
        ProfileSection.activity,
        ProfileSection.recognition,
      ]);
      expect(find.byType(ProfilePageBody), findsOneWidget);
      expect(find.byType(ProfileArtworkWallSection), findsNWidgets(2));
      expect(find.byType(ProfilePostsPreviewBlock), findsOneWidget);
      final worksPosition =
          tester.getTopLeft(find.byType(ProfileArtworkWallSection).first);
      final publicArtPosition =
          tester.getTopLeft(find.byType(ProfileArtworkWallSection).last);
      final postsPosition =
          tester.getTopLeft(find.byType(ProfilePostsPreviewBlock));
      int compareReadingOrder(Offset first, Offset second) {
        final verticalOrder = first.dy.compareTo(second.dy);
        return verticalOrder == 0
            ? first.dx.compareTo(second.dx)
            : verticalOrder;
      }

      expect(
          compareReadingOrder(worksPosition, publicArtPosition), lessThan(0));
      if (surface == ProfileSurface.mobilePublic) {
        expect(
            compareReadingOrder(publicArtPosition, postsPosition), lessThan(0));
      } else {
        // R76: on the desktop board "Public art added" stands beside Posts.
        expect(publicArtPosition.dx, greaterThan(postsPosition.dx));
        expect(worksPosition.dy, lessThan(postsPosition.dy));
      }
      expectNoUnexpectedRenderErrors();
    }
  });

  testWidgets('on desktop a post stands on the edge of its heading',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: ProfileFixtures.user(isArtist: true),
      size: const Size(1440, 900),
      posts: ProfileFixtures.posts(),
    );
    // R76: "Posts." stands in the word column, the posts where pictures start.
    final heading = find.byWidgetPredicate(
      (widget) => widget is KubusSquareTitle && widget.title == 'Posts',
    );
    final geometry = ProfileOpeningGeometry.desktop(width: 1440);
    final author = find
        .byKey(ValueKey<String>(
            'community-post-author-${ProfileFixtures.posts().first.id}'))
        .first;
    expect(tester.getTopLeft(heading).dx, closeTo(geometry.plateLeft, 0.5));
    expect(tester.getTopLeft(author).dx, closeTo(geometry.contentLeft, 0.5));
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('verified role names keep the seal with the last name line',
      (tester) async {
    const name = 'Muzej sodobne umetnosti Metelkova';
    final institution = ProfileFixtures.user(
      name: name,
      isInstitution: true,
      isVerified: true,
      fieldOfWork: const <String>[],
      yearsActive: 0,
    );
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: institution,
      phoneMenu: true,
      size: const Size(390, 844),
    );

    expect(find.text('ARTIST'), findsNothing);
    expect(find.text('INSTITUTION'), findsNothing);
    expect(find.byType(ArtistBadge), findsNothing);
    expect(find.byType(InstitutionBadge), findsNothing);
    expect(find.byType(ProfileAvatarMount), findsNothing);
    // R76: the role stands on one line with the handle.
    expect(find.textContaining('\u00b7 Institution'), findsOneWidget);

    final paragraph = tester.renderObject<RenderParagraph>(
      find.byKey(const ValueKey<String>('profile_display_name')),
    );
    final lastWord = name.lastIndexOf('Metelkova');
    final lastLine = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: lastWord, extentOffset: name.length),
    );
    final seal = tester
        .getRect(find.byKey(const ValueKey<String>('profile_verified_seal')))
        .shift(-paragraph.localToGlobal(Offset.zero));
    expect(lastLine, isNotEmpty);
    expect(seal.center.dy, greaterThanOrEqualTo(lastLine.last.top));
    expect(seal.center.dy, lessThanOrEqualTo(lastLine.last.bottom));

    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: institution,
      size: const Size(1440, 900),
    );
    expect(find.text('ARTIST'), findsNothing);
    expect(find.text('INSTITUTION'), findsNothing);
    expect(find.byType(ArtistBadge), findsNothing);
    expect(find.byType(InstitutionBadge), findsNothing);
    expect(find.byType(ProfileAvatarMount), findsNothing);
    // R76: the role stands on one line with the handle.
    expect(find.textContaining('\u00b7 Institution'), findsOneWidget);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('every figure stays on one line at 390 and 320 in both locales',
      (tester) async {
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final width in const <double>[390, 320]) {
        await pumpProfileSurface(
          tester,
          surface: ProfileSurface.mobilePublic,
          user: ProfileFixtures.user(isArtist: true),
          size: Size(width, 900),
          locale: locale,
          phoneMenu: true,
          publicStats: const <String, int>{
            'posts': 47,
            'followers': 1284,
            'following': 312,
            'authoredArtworks': 0,
          },
        );

        final values = find.byKey(
          const ValueKey<String>('profile-fact-value'),
        );
        expect(values, findsNWidgets(4), reason: '$locale at $width');
        for (var index = 0; index < 4; index++) {
          final paragraph = tester.renderObject<RenderParagraph>(
            values.at(index),
          );
          expect(
            <double>{
              for (final box in paragraph.getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: paragraph.text.toPlainText().length,
                ),
              ))
                box.top,
            },
            hasLength(1),
            reason: '$locale at $width figure $index',
          );
          expect(
            paragraph.getMaxIntrinsicWidth(paragraph.size.height),
            lessThanOrEqualTo(paragraph.constraints.maxWidth + 0.5),
            reason: '$locale at $width figure $index',
          );
          final label = tester.renderObject<RenderParagraph>(
            find
                .descendant(
                  of: find
                      .ancestor(
                          of: values.at(index), matching: find.byType(Column))
                      .first,
                  matching: find.byType(RichText),
                )
                .last,
          );
          expect(
            label.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(label.constraints.maxWidth + 0.5),
            reason: '$locale at $width label $index',
          );
        }
        expectNoUnexpectedRenderErrors();
      }
    }
  });

  testWidgets('desktop figures sit 34 below practice lines', (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      user: ProfileFixtures.user(
        bio: '',
        isArtist: true,
        fieldOfWork: const <String>['Mural'],
        yearsActive: 9,
      ),
      size: const Size(1440, 900),
    );

    final practiceBottom = tester
        .getRect(find.byKey(const ValueKey<String>('profile-practice-years')))
        .bottom;
    final figuresTop = tester
        .getRect(find.byKey(const ValueKey<String>('profile-fact-value')).first)
        .top;
    expect(figuresTop - practiceBottom, closeTo(34, 0.5));
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('institution events and collections have a 55 px section gap',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(
        isInstitution: true,
        fieldOfWork: const <String>[],
        yearsActive: 0,
      ),
      phoneMenu: true,
      artistEvents: const <Map<String, dynamic>>[
        <String, dynamic>{'id': 'event-row', 'title': 'Open studio'},
      ],
      artistCollections: const <Map<String, dynamic>>[
        <String, dynamic>{'id': 'collection-row', 'name': 'Studies in place'},
      ],
    );

    final sections = find.byType(ProfileRelationSection);
    expect(sections, findsNWidgets(2));
    final events = tester.getRect(sections.first);
    final collections = tester.getRect(sections.last);
    expect(collections.top - events.bottom, closeTo(55, 0.5));
    expect(find.byType(ProgrammeCoverFallback), findsOneWidget);
    // A collection shows its first work's kind drawing, never a folder.
    expect(find.byType(ArtworkWallDrawing), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.folder,
      ),
      findsNothing,
    );
    expect(find.byIcon(Icons.arrow_forward), findsNothing);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('dual-role profiles keep artist works and institution relations',
      (tester) async {
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true, isInstitution: true),
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        phoneMenu: surface == ProfileSurface.mobilePublic,
        artistArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'dual-work', 'title': 'Dual role artwork'},
        ],
        artistCollections: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'dual-collection', 'name': 'Dual collection'},
        ],
        artistEvents: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'dual-event',
            'title': 'Dual role opening',
            'startsAt': '2026-12-27T18:00:00Z',
          },
        ],
      );

      expect(find.text('Dual role artwork'), findsOneWidget,
          reason: '$surface');
      expect(find.text('Dual collection'), findsOneWidget, reason: '$surface');
      expect(find.text('Dual role opening'), findsOneWidget,
          reason: '$surface');
      expectNoUnexpectedRenderErrors();
    }
  });

  testWidgets('plain public-work profile keeps its public collections',
      (tester) async {
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(),
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        phoneMenu: surface == ProfileSurface.mobilePublic,
        artistArtworks: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'plain-work', 'title': 'Public account work'},
        ],
        artistCollections: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'plain-collection',
            'name': 'Public collection',
          },
        ],
      );

      expect(find.text('Public account work'), findsOneWidget,
          reason: '$surface');
      expect(find.text('Public collection'), findsOneWidget,
          reason: '$surface');
      expectNoUnexpectedRenderErrors();
    }
  });

  testWidgets('desktop hosted profile leaves its only Back to the shell',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      user: ProfileFixtures.user(isArtist: true),
      size: const Size(1440, 900),
    );

    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(
      tester.widget<ProfilePageBody>(find.byType(ProfilePageBody)).railOwnsBack,
      isTrue,
    );
    expect(find.byType(ProfilePageBody), findsOneWidget);
    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pump();
    expect(find.byType(ProfilePageBody), findsNothing);
    expectNoUnexpectedRenderErrors();
  });
}
