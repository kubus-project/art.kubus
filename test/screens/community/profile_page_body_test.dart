import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_section_order.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/presence_api.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:art_kubus/widgets/profile/profile_facts.dart';
import 'package:art_kubus/widgets/profile/profile_desktop_board.dart';
import 'package:art_kubus/widgets/profile/profile_avatar_mount.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:art_kubus/widgets/profile/profile_portrait_photo_visibility.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/widgets/artist_badge.dart';
import 'package:art_kubus/widgets/institution_badge.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/qa_font_loader.dart';
import '../../support/account_session_fixture.dart';
import '../../support/profile_fixtures.dart';
import '../../support/profile_image_http_fixture.dart';
import '../../support/profile_screen_harness.dart';

/// A heading of the desktop board: a slanted word is drawn, not written.
Finder _boardWord(String word) => find.byWidgetPredicate(
    (widget) => widget is ProfileSlantedWord && widget.word == word);

class _PagePresenceApi implements PresenceApi {
  _PagePresenceApi(String wallet) : wallet = wallet.toLowerCase();

  /// Presence is asked and answered in lower case.
  final String wallet;
  final List<List<String>> requestedWallets = <List<String>>[];

  @override
  Future<Map<String, dynamic>> getPresenceBatch(List<String> wallets) async {
    requestedWallets.add(List<String>.unmodifiable(wallets));
    final now = DateTime.now();
    return <String, dynamic>{
      'success': true,
      'data': wallets.contains(wallet)
          ? <Map<String, dynamic>>[
              <String, dynamic>{
                'walletAddress': wallet,
                'exists': true,
                'visible': true,
                'isOnline': true,
                'lastSeenAt': now.toIso8601String(),
                'observedAt': now.toIso8601String(),
              },
            ]
          : <Map<String, dynamic>>[],
    };
  }

  @override
  Future<void> ensureAuthLoaded({String? walletAddress}) async {}

  @override
  Future<Map<String, dynamic>> pingPresence({String? walletAddress}) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> recordPresenceVisit({
    required String type,
    required String id,
    String? walletAddress,
  }) async =>
      <String, dynamic>{'success': true, 'stored': false};
}

void main() {
  // The figures are measured: the family's own faces decide what fits.
  late ProfileImageHttpFixture profileImages;
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    profileImages = ProfileImageHttpFixture();
    await profileImages.prepare();
    profileImages.registerImage(
      'portrait.png',
      await profileImages.imageBytes(width: 128, height: 128),
    );
    profileImages.keepPending('pending.png');
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() async {
    // Without a mock store a cache read waits on a platform channel that only
    // answers in real time, and every later read queues behind it.
    await PublicFallbackService().resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    ProfilePackageService.clearMemoryCacheForTesting();
    api = BackendApiService();
    // The credential queue lives on the shared service; the last test's clock
    // is gone, so a read queued behind it would never end.
    api.resetCredentialStoreForTesting();
    api.setHttpClient(legacyProfileClient());
  });
  tearDown(() async {
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    api.setHttpClient(http.Client());
    await PublicFallbackService().resetForTesting();
  });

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

  for (final (surface, size) in [
    (ProfileSurface.mobilePublic, const Size(390, 844)),
    (ProfileSurface.desktopPublic, const Size(1440, 900)),
  ]) {
    testWidgets('a blocked person is offered Unblock in ${surface.name}',
        (tester) async {
      final blocks = BlockListService()
        ..setReadAccountSetOverrideForTesting(null);
      final user = ProfileFixtures.user(isArtist: true);
      await blocks.blockWallet(user.messageTargetId!);
      addTearDown(() => blocks.setReadAccountSetOverrideForTesting(null));
      await pumpProfileSurface(tester,
          surface: surface,
          user: user,
          size: size,
          phoneMenu: surface == ProfileSurface.mobilePublic);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
      Future<void> openMenu() async {
        await tester.tap(find.byTooltip(l10n.userProfileMoreTooltip).first);
        await tester.pumpAndSettle();
      }

      await openMenu();
      expect(find.text(l10n.userProfileMoreOptionsBlockUser), findsNothing);
      await tester.tap(find.text(l10n.userProfileMoreOptionsUnblockUser));
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsBlockedPeopleUnblocked(user.name)),
          findsOneWidget);
      expect(blocks.currentlyBlocks(wallet: user.messageTargetId), isFalse);

      await openMenu();
      expect(find.text(l10n.userProfileMoreOptionsBlockUser), findsOneWidget);
      expect(find.text(l10n.userProfileMoreOptionsUnblockUser), findsNothing);
    });
  }

  for (final (surface, size) in [
    (ProfileSurface.mobilePublic, const Size(390, 844)),
    (ProfileSurface.mobilePublic, const Size(800, 1024)),
    (ProfileSurface.desktopPublic, const Size(1440, 900)),
  ]) {
    testWidgets(
        'a public profile can copy its link in ${surface.name} at ${size.width}',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: surface,
        // A person with a public address.
        user: ProfileFixtures.user(isArtist: true)
            .copyWith(walletAddress: ProfileFixtures.wallet),
        size: size,
        phoneMenu: surface == ProfileSurface.mobilePublic,
      );
      final l10n =
          AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
      await tester.tap(find.byTooltip(l10n.userProfileMoreTooltip).first);
      await tester.pumpAndSettle();
      expect(find.text(l10n.userProfileMoreOptionsCopyLink), findsOneWidget);
    });
  }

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

  for (final (label, outcome)
      in <(String, PublicEntityLoadOutcome<ProfileCriticalPackage>)>[
    (
      'transient failure',
      const PublicEntityTransientFailure<ProfileCriticalPackage>(
        reason: 'desktop profile test failure',
      ),
    ),
    ('gone', const PublicEntityNotFound<ProfileCriticalPackage>()),
  ]) {
    testWidgets('the real desktop profile uses one shared $label state',
        (tester) async {
      final requests = <String>[];
      api.setHttpClient(legacyProfileClient((request) async {
        requests.add(request.url.path);
        return http.Response(
          '{"success":false,"message":"not found"}',
          404,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }));
      addTearDown(AccountIdentity.resetForTesting);
      final profile = ProfileFixtures.user(id: 'desktop-shared-state-profile');
      final profileProvider = ProfileProvider();
      addTearDown(profileProvider.dispose);
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublicInShellStack,
        user: profile,
        size: const Size(1440, 900),
        injectedProfileProvider: profileProvider,
        loadOutcome:
            Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
          outcome,
        ),
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
      expect(find.byType(ProfilePageBody), findsNothing);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      if (label == 'transient failure') {
        expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
        expect(find.text(l10n.commonRetry), findsOneWidget);
        expect(find.text(l10n.commonOpenMap), findsNothing);
      } else {
        expect(find.text(l10n.commonRetry), findsNothing);
        expect(find.text(l10n.commonOpenMap), findsOneWidget);
        final title = tester.widget<KubusSquareTitle>(
          find.byType(KubusSquareTitle),
        );
        expect(title.title, l10n.goneTitle);

        final currentViewer = ProfileFixtures.user();
        AccountSessionFixture.start(accountId: currentViewer.id);
        addTearDown(AccountSessionFixture.end);
        // The real session start changes the credential; the profile provider
        // publishes the resolved viewer that KubusAccountWatch listens to.
        profileProvider.setCurrentUser(
          UserProfile(
            id: currentViewer.id,
            userId: currentViewer.id,
            walletAddress: currentViewer.id,
            username: currentViewer.username,
            displayName: currentViewer.name,
            bio: currentViewer.bio,
            avatar: currentViewer.profileImageUrl ?? '',
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await pumpProfileFrames(tester, count: 5);
        expect(requests, isNotEmpty,
            reason:
                'the shared gone state retries once when account scope changes');
      }

      await tester.tap(find.byKey(const Key('page_back')));
      await tester.pump();
      expect(find.byType(UnavailableEntityScaffold), findsNothing);
      expectNoUnexpectedRenderErrors();
    });
  }

  for (final (sizeLabel, size, surface)
      in const <(String, Size, ProfileSurface)>[
    ('320 square', Size(320, 320), ProfileSurface.mobilePublicInShellStack),
    ('390 phone', Size(390, 320), ProfileSurface.mobilePublicInShellStack),
    (
      '1440 short desktop',
      Size(1440, 400),
      ProfileSurface.desktopPublicInShellStack
    ),
  ]) {
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final (label, outcome)
          in <(String, PublicEntityLoadOutcome<ProfileCriticalPackage>)>[
        (
          'missing',
          const PublicEntityNotFound<ProfileCriticalPackage>(),
        ),
        (
          'failed',
          const PublicEntityTransientFailure<ProfileCriticalPackage>(
            reason: 'large text retry fixture',
          ),
        ),
      ]) {
        testWidgets(
            'profile $label action stays reachable after drag at $sizeLabel in ${locale.languageCode}',
            (tester) async {
          var retryReads = 0;
          api.setHttpClient(legacyProfileClient((request) async {
            retryReads++;
            return http.Response('{}', 503);
          }));
          final places = <KubusPlace>[];
          final profile = ProfileFixtures.user(id: 'profile-scroll-subject');
          final profileProvider = ProfileProvider();
          addTearDown(profileProvider.dispose);
          await pumpProfileSurface(
            tester,
            surface: surface,
            user: profile,
            size: size,
            locale: locale,
            textScale: 2,
            injectedProfileProvider: profileProvider,
            onOpenPlace: places.add,
            loadOutcome:
                Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
              outcome,
            ),
          );
          await pumpProfileFrames(tester, count: 6);
          final l10n = await AppLocalizations.delegate.load(locale);
          final action = find.text(
            label == 'missing' ? l10n.commonOpenMap : l10n.commonRetry,
          );
          expect(action, findsOneWidget);
          final scrollable = find
              .ancestor(of: action, matching: find.byType(Scrollable))
              .first;
          await tester.dragUntilVisible(
            action,
            scrollable,
            const Offset(0, -80),
          );
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          await tester.tap(action.hitTestable());
          await pumpProfileFrames(tester, count: 8);
          if (label == 'missing') {
            expect(places, contains(KubusPlace.map));
          } else {
            expect(retryReads, greaterThan(0));
          }
          expectNoUnexpectedRenderErrors();
        });
      }
    }
  }

  testWidgets(
      'each real profile puts online beside exactly one visible portrait state',
      (tester) async {
    final previousImageClient = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider =
        () => profileImages.createHttpClient(null);
    try {
      for (final (surface, size) in const <(ProfileSurface, Size)>[
        (ProfileSurface.mobilePublic, Size(390, 844)),
        (ProfileSurface.desktopPublic, Size(1440, 900)),
        (ProfileSurface.mobileOwner, Size(390, 844)),
        (ProfileSurface.desktopOwner, Size(1440, 900)),
      ]) {
        for (final (state, imageUrl) in const <(String, String?)>[
          ('loading', 'https://images.example.test/pending.png'),
          ('failed', 'https://images.example.test/failure.png'),
          ('absent', null),
          ('shown', 'https://images.example.test/portrait.png'),
        ]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await UserService.clearCache();
          final presenceApi = _PagePresenceApi(ProfileFixtures.wallet);
          final presence = PresenceProvider(api: presenceApi);
          try {
            // Presence answers only for the requested wallet; the public id
            // stays distinct so it cannot impersonate a wallet request.
            final publicSurface = surface == ProfileSurface.mobilePublic ||
                surface == ProfileSurface.desktopPublic;
            final user = ProfileFixtures.user(
              profileImageUrl: imageUrl,
              bio: 'A visible profile with current presence.',
            ).copyWith(
              id: publicSurface
                  ? 'public-profile-subject'
                  : ProfileFixtures.wallet,
              walletAddress: ProfileFixtures.wallet,
            );
            await pumpProfileSurface(
              tester,
              surface: surface,
              user: user,
              posts: surface == ProfileSurface.desktopPublic ||
                      surface == ProfileSurface.desktopOwner
                  ? ProfileFixtures.posts(count: 1)
                  : const [],
              size: size,
              phoneMenu: surface == ProfileSurface.mobilePublic,
              presenceProvider: presence,
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 600));
            await pumpProfileFrames(tester, count: 6);
            // The engine decodes a picture in real time; a frame then shows it.
            for (var i = 0; i < 3; i++) {
              await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 20)));
              await tester.pump(const Duration(milliseconds: 100));
            }

            // The portrait's own; the posts below carry portraits as well.
            final indicator = find.descendant(
              of: find.byType(ProfilePortraitPhotoVisibility),
              matching: find.byKey(
                const ValueKey<String>('avatar_presence_indicator'),
              ),
            );
            final lineSquare = find.byKey(
              const ValueKey<String>('profile-online-square'),
            );
            if (state == 'shown') {
              expect(indicator, findsOneWidget, reason: '$surface $state');
              expect(lineSquare, findsNothing, reason: '$surface $state');
            } else {
              expect(indicator, findsNothing, reason: '$surface $state');
              expect(lineSquare, findsOneWidget, reason: '$surface $state');
            }
            expect(find.text('Online'), findsOneWidget,
                reason: '$surface $state');
            expect(
              presenceApi.requestedWallets
                  .any((wallets) => wallets.contains(presenceApi.wallet)),
              isTrue,
              reason: '$surface $state requests the profile wallet',
            );
            if (publicSurface) {
              expect(
                presenceApi.requestedWallets
                    .every((wallets) => !wallets.contains(user.id)),
                isTrue,
                reason:
                    '$surface $state does not request the public profile id',
              );
            } else {
              expect(
                presenceApi.requestedWallets
                    .any((wallets) => wallets.contains(user.id.toLowerCase())),
                isTrue,
                reason: '$surface $state requests the owner wallet',
              );
            }
            expectNoUnexpectedRenderErrors();
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
            presence.dispose();
          }
        }
      }
    } finally {
      debugNetworkImageHttpClientProvider = previousImageClient;
    }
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
        await PublicFallbackService().resetForTesting();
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
          // A 404 for the profile itself would mean it is gone.
          return http.Response(
            '',
            request.url.path.startsWith('/api/profiles/') ? 400 : 404,
          );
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
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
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
        // A 404 for the profile itself would mean it is gone.
        return http.Response(
          '',
          request.url.path.startsWith('/api/profiles/') ? 400 : 404,
        );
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

  testWidgets('actionable profile figures get 44 px targets at either edge',
      (tester) async {
    final handle = tester.ensureSemantics();
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final width in <double>[360, 390]) {
        final opened = <String>[];
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        final firstLabel = locale.languageCode == 'sl' ? 'Sledi' : 'Follows';
        final lastLabel = locale.languageCode == 'sl' ? 'Dela' : 'Works';
        Widget harness(List<ProfileFactValue> items) => MaterialApp(
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: width,
                    child: ProfileFactsStatistics.items(
                      items: items,
                      desktop: false,
                    ),
                  ),
                ),
              ),
            );
        await tester.pumpWidget(harness([
          ProfileFactValue(label: firstLabel, value: 1),
          ProfileFactValue(label: lastLabel, value: 0),
        ]));
        await tester.pump();
        final originalLastTextRight =
            tester.getRect(find.text(lastLabel)).right;

        await tester.pumpWidget(harness([
          ProfileFactValue(
            label: firstLabel,
            value: 1,
            onTap: () => opened.add('first'),
          ),
          ProfileFactValue(
            label: lastLabel,
            value: 0,
            onTap: () => opened.add('last'),
          ),
        ]));
        await tester.pump();

        final first = find.bySemanticsLabel('1 $firstLabel');
        final last = find.bySemanticsLabel('0 $lastLabel');
        final firstRect = tester.getRect(first);
        final lastRect = tester.getRect(last);
        expect(firstRect.width, greaterThanOrEqualTo(44),
            reason: '$locale, $width first');
        expect(lastRect.width, greaterThanOrEqualTo(44),
            reason: '$locale, $width last');
        final lastText = tester.getRect(find.text(lastLabel));
        expect(lastRect.right, closeTo(lastText.right, 1),
            reason: 'the last caption keeps its right edge (whole pixels)');
        expect(lastText.right, closeTo(originalLastTextRight, 0.5),
            reason: 'adding press room does not move the painted caption');

        await tester.tapAt(Offset(firstRect.left + 1, firstRect.center.dy));
        await tester.tapAt(Offset(firstRect.right - 1, firstRect.center.dy));
        await tester.tapAt(Offset(lastRect.left + 1, lastRect.center.dy));
        await tester.tapAt(Offset(lastRect.right - 1, lastRect.center.dy));
        expect(opened, <String>['first', 'first', 'last', 'last'],
            reason: '$locale, $width edges invoke only their own counter');
      }
    }
    handle.dispose();
    tester.view.reset();
  });

  testWidgets('one\'s own page says whom I follow, another\'s whom they do',
      (tester) async {
    for (final own in [true, false]) {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('sl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ProfileFactsStatistics(
              facts: ProfileFacts(
            user: ProfileFixtures.user(),
            isOwn: own,
            postsCount: null,
            followersCount: 2,
            followingCount: 3,
            worksCount: null,
            hasPublicWork: false,
          )),
        ),
      ));
      await tester.pump();
      expect(find.text('Sledim'), own ? findsOneWidget : findsNothing);
      expect(find.text('Sledi'), own ? findsNothing : findsOneWidget);
    }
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
      expect(find.byType(UnavailableEntityScaffold), findsOneWidget,
          reason: state);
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

  for (final width in const <double>[1024, 1280, 1440]) {
    testWidgets(
        'successful empty public posts keep their column beside the collection at ${width.toInt()}',
        (tester) async {
      final geometry = ProfileOpeningGeometry.desktop(width: width);
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        size: Size(width, 4200),
        user: ProfileFixtures.user(postsCount: 0),
        artistCollections: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'empty-post-collection',
            'name': 'Collection after empty posts',
            'artworkCount': 1,
          },
        ],
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ProfilePageBody)),
      )!;
      expect(
        _boardWord(l10n.userProfilePostsTitle),
        findsOneWidget,
      );
      final list = find.ancestor(
        of: find.text('Collection after empty posts'),
        matching: find.byType(ProfileRelationSection),
      );
      expect(list, findsOneWidget);
      // The posts column is there with its word and its short line, and the
      // lists stand beside it on the same line (29 December, point 4).
      expect(
          tester.getRect(list).left, greaterThan(geometry.contentLeft + 100));
      // The first heading of that column starts where the short line does.
      expect(tester.getRect(find.text('Public art added')).top,
          closeTo(tester.getRect(find.text('No posts yet.')).top, 4));
      expect(find.byType(ProfileDesktopBoard), findsOneWidget);
      expectNoUnexpectedRenderErrors();
    });

    testWidgets(
        'successful empty owner posts keep the short sentence at ${width.toInt()}',
        (tester) async {
      final geometry = ProfileOpeningGeometry.desktop(width: width);
      api.setHttpClient(legacyProfileClient((_) async => http.Response(
            jsonEncode(<String, Object?>{
              'data': <Object>[],
              'pagination': <String, Object?>{'total': 0},
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          )));
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        size: Size(width, 4200),
        user: ProfileFixtures.user(postsCount: 0),
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text(l10n.profileNoPostsYetDescription), findsOneWidget);
      expect(
        _boardWord(l10n.userProfilePostsTitle),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.text(l10n.profileNoPostsYetDescription)).left,
        closeTo(geometry.contentLeft, 1),
      );
      expectNoUnexpectedRenderErrors();
    });
  }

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

  testWidgets(
      'owner Posts follows the current read and keeps the empty sentence beside works',
      (tester) async {
    final retryPosts = Completer<http.Response>();
    final owner = ProfileFixtures.user(isArtist: true, postsCount: 0);
    var postReads = 0;
    const jsonUtf8 = <String, String>{
      'content-type': 'application/json; charset=utf-8',
    };
    api.setHttpClient(legacyProfileClient((request) async {
      if (request.url.path == '/api/community/posts') {
        postReads++;
        if (postReads == 1) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'data': <Object>[],
              'pagination': <String, Object?>{'total': 0},
            }),
            200,
            headers: jsonUtf8,
          );
        }
        if (postReads == 2) return retryPosts.future;
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'owner-post-after-retry',
                'content': 'Owner post after Retry',
                'createdAt': '2026-12-24T12:00:00Z',
                'authorId': owner.id,
                'authorWallet': owner.id,
                'authorName': owner.name,
              },
            ],
            'pagination': <String, Object?>{'total': 1},
          }),
          200,
          headers: jsonUtf8,
        );
      }
      if (request.url.path.endsWith('/artworks')) {
        final relationship =
            request.url.queryParameters['relationship'] ?? 'authored';
        return http.Response(
          jsonEncode(<String, Object?>{
            'relationship': relationship,
            'data': relationship == 'authored'
                ? <Map<String, Object?>>[
                    <String, Object?>{
                      'id': 'owner-empty-post-work',
                      'title': 'Owner artwork beside empty posts',
                      'relationship': 'authored',
                      'artistName': 'Owner',
                    },
                  ]
                : <Object>[],
            'pagination': <String, int>{
              'total': relationship == 'authored' ? 1 : 0,
            },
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
                'id': 'owner-empty-post-collection',
                'name': 'Owner collection beside empty posts',
              },
            ],
          }),
          200,
          headers: jsonUtf8,
        );
      }
      if (request.url.path == '/api/events') {
        return http.Response(
          jsonEncode(<String, Object?>{'data': <Object>[]}),
          200,
          headers: jsonUtf8,
        );
      }
      return http.Response(
        jsonEncode(<String, Object?>{'data': <Object>[]}),
        200,
        headers: jsonUtf8,
      );
    }));

    try {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopOwner,
        size: const Size(1440, 4200),
        user: owner,
      );
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ProfileDesktopBoard)),
      )!;
      final postsRetry = find.descendant(
        of: find.byType(ProfilePostsPreviewBlock),
        matching: find.text(l10n.commonRetry),
      );
      expect(postReads, 1);
      expect(find.text('Owner artwork beside empty posts'), findsOneWidget);
      expect(find.text('Owner collection beside empty posts'), findsOneWidget);
      expect(find.text(l10n.profileNoPostsYetDescription), findsOneWidget);
      expect(
        _boardWord(l10n.userProfilePostsTitle),
        findsOneWidget,
      );

      final emptyBlock = tester.widget<ProfilePostsPreviewBlock>(
        find.byType(ProfilePostsPreviewBlock),
      );
      await emptyBlock.onRetry();
      await tester.pump();
      for (var frame = 0; frame < 8 && postReads < 2; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(postReads, 2);
      expect(
        _boardWord(l10n.userProfilePostsTitle),
        findsOneWidget,
      );

      retryPosts.complete(http.Response('{}', 503));
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_boardWord(l10n.userProfilePostsTitle), findsOneWidget);
      expect(postsRetry, findsOneWidget);

      await tester.tap(postsRetry);
      for (var frame = 0; frame < 12 && postReads < 3; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(postReads, 3);
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Owner post after Retry'), findsOneWidget);
      expect(postsRetry, findsNothing);
      expect(tester.takeException(), isNull);
      expectNoUnexpectedRenderErrors();
    } finally {
      if (!retryPosts.isCompleted) {
        retryPosts.complete(http.Response('{}', 503));
      }
    }
  });
}
