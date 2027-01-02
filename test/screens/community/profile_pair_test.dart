import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/screens/community/profile_screen_methods.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart'
    as mobile_public;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_public;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/profile_fixtures.dart';
import '../../support/profile_screen_harness.dart';
import '../../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('departed visitor failure callbacks do not read State context',
      (tester) async {
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      for (final outcome in <PublicEntityLoadOutcome<ProfileCriticalPackage>>[
        const PublicEntityTransientFailure(),
        const PublicEntityNotFound(),
      ]) {
        final pending =
            Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
        await pumpProfileSurface(
          tester,
          surface: surface,
          size: surface == ProfileSurface.mobilePublic
              ? const Size(390, 844)
              : const Size(1440, 900),
          loadOutcome: pending.future,
        );
        final page = find.byType(surface == ProfileSurface.mobilePublic
            ? mobile_public.UserProfileScreen
            : desktop_public.UserProfileScreen);
        final pageContext = tester.element(page);
        final navigator = Navigator.of(pageContext);
        final pageRoute = ModalRoute.of(pageContext)!;
        unawaited(navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const SizedBox(key: Key('profile-pair-away')),
          ),
        ));
        // A route below a route that is still arriving is not removed yet.
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        // The answer reaches the page, then the page goes in the next frame,
        // before that frame's callbacks run.
        pending.complete(outcome);
        await tester.idle();
        navigator.removeRoute(pageRoute);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$surface $outcome');
        expect(pageContext.mounted, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
  });

  testWidgets('visitor wallet listeners leave repeated profile routes',
      (tester) async {
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
      );
      final pageType = surface == ProfileSurface.mobilePublic
          ? mobile_public.UserProfileScreen
          : desktop_public.UserProfileScreen;
      for (var visit = 0; visit < 2; visit++) {
        final page = find.byType(pageType);
        final pageContext = tester.element(page);
        final navigator = Navigator.of(pageContext);
        final route = ModalRoute.of(pageContext)!;
        final wallet = Provider.of<WalletProvider>(pageContext, listen: false);
        unawaited(navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const SizedBox(key: Key('profile-pair-away')),
          ),
        ));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        navigator.removeRoute(route);
        await tester.pump();
        // The provider keeps listeners of its own, so the proof is that no
        // departed page answers: one that did would log its failed read.
        final logged = <String>[];
        final print = debugPrint;
        debugPrint = (message, {wrapWidth}) => logged.add(message ?? '');
        try {
          // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
          wallet.notifyListeners();
          await tester.pump();
        } finally {
          debugPrint = print;
        }
        expect(
            logged.where((line) => line.contains('on wallet change')), isEmpty,
            reason: '$surface visit $visit');
        if (visit == 0) {
          final profile = ProfileFixtures.user();
          final nextPage = surface == ProfileSurface.mobilePublic
              ? mobile_public.UserProfileScreen(
                  userId: profile.id,
                  initialCriticalPackage:
                      ProfileFixtures.critical(user: profile),
                  initialExtendedPackageFuture:
                      Future<ProfileExtendedPackage?>.value(
                    ProfileFixtures.extended(),
                  ),
                )
              : desktop_public.UserProfileScreen(
                  userId: profile.id,
                  initialCriticalPackage:
                      ProfileFixtures.critical(user: profile),
                  initialExtendedPackageFuture:
                      Future<ProfileExtendedPackage?>.value(
                    ProfileFixtures.extended(),
                  ),
                );
          unawaited(Navigator.of(tester.element(
            find.byKey(const Key('profile-pair-away')),
          )).push<void>(MaterialPageRoute<void>(builder: (_) => nextPage)));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('visitor Works follows a readable publication on both widths',
      (tester) async {
    final api = BackendApiService();
    addTearDown(() => api.setHttpClient(http.Client()));
    const profileId = '10000000-0000-4000-8000-0000000000b1';
    const artworkId = 'published-profile-work';
    final user = ProfileFixtures.user(id: profileId, isArtist: true)
        .copyWith(profileId: profileId);

    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      final galleryReply = Completer<http.Response>();
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/profiles/$profileId') {
          return _profileResponse(profileId, isArtist: true);
        }
        if (request.url.path == '/api/profiles/$profileId/gallery') {
          return galleryReply.future;
        }
        if (request.url.path == '/api/artworks/$artworkId') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'source': 'postgresql',
              'mode': 'current-media',
              'current': true,
              'publicMediaAllowed': true,
              'data': <String, Object?>{
                'id': artworkId,
                'title': 'Published profile work',
                'artist': 'Profile artist',
                'description': 'Public work.',
                'latitude': 46.0,
                'longitude': 14.0,
              },
            }),
            200,
            headers: const <String, String>{'cache-control': 'no-store'},
          );
        }
        return _json(<String, Object?>{'data': const <Object?>[]});
      }));
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        user: user,
        publicStats: const <String, int>{'authoredArtworks': 0},
        artistArtworks: const <Map<String, dynamic>>[],
      );
      final l10n = AppLocalizations.of(tester.element(find.byType(
        surface == ProfileSurface.mobilePublic
            ? mobile_public.UserProfileScreen
            : desktop_public.UserProfileScreen,
      )))!;
      expect(_worksHeading(l10n), findsNothing,
          reason: '$surface waits for its own published gallery');

      galleryReply.complete(_galleryResponse(<String>[artworkId]));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(_worksHeading(l10n), findsOneWidget,
          reason: '$surface shows the readable published work');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('visitor Works ignores the gallery of another page',
      (tester) async {
    const profileId = '10000000-0000-4000-8000-0000000000b2';
    const outerId = '10000000-0000-4000-8000-0000000000b3';
    final user = ProfileFixtures.user(id: profileId, isArtist: true)
        .copyWith(profileId: profileId);

    final api = BackendApiService();
    addTearDown(() => api.setHttpClient(http.Client()));
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      api.setHttpClient(MockClient((request) async {
        return switch (request.url.path) {
          '/api/profiles/$profileId' =>
            _profileResponse(profileId, isArtist: true),
          '/api/profiles/$profileId/gallery' => _galleryResponse(const []),
          '/api/profiles/$outerId/gallery' =>
            _galleryResponse(const ['outer-work']),
          _ => _json(<String, Object?>{'data': const <Object?>[]}),
        };
      }));
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        user: user,
        publicStats: const <String, int>{'authoredArtworks': 0},
        artistArtworks: const <Map<String, dynamic>>[],
        outerGalleryHostId: outerId,
      );
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final pageType = surface == ProfileSurface.mobilePublic
          ? mobile_public.UserProfileScreen
          : desktop_public.UserProfileScreen;
      final l10n = AppLocalizations.of(tester.element(find.byType(pageType)))!;
      expect(find.byType(ProfilePageBody), findsOneWidget, reason: '$surface');
      expect(_worksHeading(l10n), findsNothing, reason: '$surface');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('one pull reads each profile package part once and warms lists',
      (tester) async {
    final api = BackendApiService();
    addTearDown(() => api.setHttpClient(http.Client()));
    const wallet = ProfileFixtures.wallet;

    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublic,
    ]) {
      final requests = <Uri>[];
      api.setHttpClient(MockClient((request) async {
        requests.add(request.url);
        final path = request.url.path;
        if (path == '/api/profiles/$wallet') {
          return _profileResponse(wallet);
        }
        if (path == '/api/stats/user/$wallet') {
          return _json(<String, Object?>{
            'data': <String, Object?>{
              'entityType': 'user',
              'entityId': wallet,
              'scope': 'public',
              'metrics': request.url.queryParameters['metrics']?.split(',') ??
                  const <String>[],
              'counters': <String, int>{
                'posts': 4,
                'followers': 12,
                'following': 5,
                'publicStreetArtAdded': 2,
                'authoredArtworks': 0,
                'documentedArtworks': 0,
              },
            },
          });
        }
        if (path.startsWith('/api/achievements/users/$wallet')) {
          return _json(<String, Object?>{
            'success': true,
            'definitions': const <Object?>[],
            'progress': const <Object?>[],
            'unlocked': const <Object?>[],
            'totalKub8Earned': 0,
          });
        }
        if (path == '/api/community/posts' ||
            path == '/api/community/followers/$wallet' ||
            path == '/api/community/following/$wallet' ||
            path == '/api/artworks' ||
            path.startsWith('/api/profiles/$wallet/artworks') ||
            path.contains('/collections') ||
            path.contains('/events')) {
          return _json(<String, Object?>{'data': const <Object?>[]});
        }
        return http.Response('', 404);
      }));
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1440, 900),
        user: ProfileFixtures.user(),
      );
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      requests.clear();

      final refresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await _pumped(tester, refresh);
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      int count(String path) =>
          requests.where((uri) => uri.path == path).length;
      expect(count('/api/profiles/$wallet'), 1, reason: '$surface critical');
      expect(count('/api/stats/user/$wallet'), 2, reason: '$surface stats');
      expect(
        requests
            .where(
                (uri) => uri.path.startsWith('/api/achievements/users/$wallet'))
            .length,
        1,
        reason: '$surface achievements',
      );
      expect(count('/api/community/posts'), 1, reason: '$surface extended');
      expect(count('/api/community/followers/$wallet'), 1,
          reason: '$surface followers warmed');
      expect(count('/api/community/following/$wallet'), 1,
          reason: '$surface following warmed');
      expect(count('/api/artworks'), 1, reason: '$surface artworks warmed');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('owner refresh stops after held posts outlive the account',
      (tester) async {
    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobileOwner,
      ProfileSurface.desktopOwner,
    ]) {
      for (final failRead in const <bool>[false, true]) {
        final api = BackendApiService();
        final heldPosts = Completer<http.Response>();
        final refreshReadStarted = Completer<void>();
        var postsReads = 0;
        var achievementReads = 0;
        api.setHttpClient(MockClient((request) async {
          if (request.url.path == '/api/community/posts') {
            postsReads += 1;
            if (postsReads == 2) {
              refreshReadStarted.complete();
              return heldPosts.future;
            }
            return http.Response('{"success":true,"data":[]}', 200);
          }
          if (request.url.path.contains('/api/achievements/')) {
            achievementReads += 1;
          }
          return http.Response('', 404);
        }));
        addTearDown(() => api.setHttpClient(http.Client()));
        final profile = ProfileProvider();
        addTearDown(profile.dispose);
        final ownerId = surface == ProfileSurface.mobileOwner
            ? '10000000-0000-4000-8000-000000000091'
            : '10000000-0000-4000-8000-000000000092';
        await pumpProfileSurface(
          tester,
          surface: surface,
          user: ProfileFixtures.user(id: ownerId).copyWith(userId: ownerId),
          injectedProfileProvider: profile,
          ownerWalletless: true,
          size: surface == ProfileSurface.mobileOwner
              ? const Size(390, 844)
              : const Size(1440, 900),
        );

        // The page's own refresh: the indicator's future is lost when the
        // account switch replaces the indicator.
        final refresh = tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh();
        await _pumped(tester, refreshReadStarted.future);
        final previous = profile.currentUser!;
        const nextAccount = '10000000-0000-4000-8000-000000000099';
        AccountSessionFixture.start(accountId: nextAccount);
        profile.setCurrentUser(previous.copyWith(
          id: nextAccount,
          userId: nextAccount,
          walletAddress: '',
        ));
        await tester.pump();
        final achievementReadsBeforeReply = achievementReads;

        if (failRead) {
          heldPosts.completeError(StateError('held owner posts failed'));
        } else {
          heldPosts.complete(http.Response('{"success":true,"data":[]}', 200));
        }
        await _pumped(tester, refresh);
        await tester.pump();

        expect(tester.takeException(), isNull, reason: '$surface $failRead');
        expect(achievementReads, achievementReadsBeforeReply,
            reason: 'the old refresh cannot continue into the next account');
      }
    }
  });

  testWidgets('owner posts publish the latest same and next account reads',
      (tester) async {
    final api = BackendApiService();
    addTearDown(() => api.setHttpClient(http.Client()));
    final started = List<Completer<void>>.generate(
      4,
      (_) => Completer<void>(),
    );
    final replies = List<Completer<http.Response>>.generate(
      4,
      (_) => Completer<http.Response>(),
    );
    var postRead = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/community/posts') {
        return http.Response('', 404);
      }
      final index = postRead++;
      started[index].complete();
      return replies[index].future;
    }));

    addTearDown(AccountSessionFixture.end);
    const firstAccount = '10000000-0000-4000-8000-0000000000a1';
    const secondAccount = '10000000-0000-4000-8000-0000000000b2';
    AccountSessionFixture.start(accountId: firstAccount);
    final profile = ProfileProvider()
      ..setCurrentUser(_ownerProfile(firstAccount));
    final binding = OwnerProfileBinding(
      isMounted: () => true,
      onChanged: () {},
    )..bind(profile);
    final savedItems = _NoopSavedItemsProvider();
    addTearDown(savedItems.dispose);
    expect(binding.scheduleInitialLoad(), isTrue);
    final requests = <Future<void>>[];

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ProfileProvider>.value(value: profile),
          ChangeNotifierProvider<SavedItemsProvider>.value(
            value: savedItems,
          ),
          ChangeNotifierProvider<CommunityInteractionsProvider>(
            create: (_) => CommunityInteractionsProvider(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const Key('profile-pair-owner-read'),
                onPressed: () => requests.add(
                  binding.loadUserPosts(context).then<void>((_) {}),
                ),
                child: const Text('Read owner posts'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('profile-pair-owner-read')));
    await tester.pump();
    await _pumped(tester, started[0].future);
    await tester.tap(find.byKey(const Key('profile-pair-owner-read')));
    await tester.pump();
    await _pumped(tester, started[1].future);

    replies[1].complete(_ownerPostsResponse(firstAccount, 2));
    await _pumped(tester, requests[1]);
    expect(binding.postsReadCount, 2);
    replies[0].complete(_ownerPostsResponse(firstAccount, 1));
    await _pumped(tester, requests[0]);
    expect(binding.postsReadCount, 2,
        reason: 'the older same-owner response cannot replace the newer count');

    await tester.tap(find.byKey(const Key('profile-pair-owner-read')));
    await tester.pump();
    await _pumped(tester, started[2].future);
    AccountSessionFixture.start(accountId: secondAccount);
    profile.setCurrentUser(_ownerProfile(secondAccount));
    expect(binding.updatePostsScope(), isTrue);
    expect(binding.postsReadSucceeded, isFalse);

    await tester.tap(find.byKey(const Key('profile-pair-owner-read')));
    await tester.pump();
    await _pumped(tester, started[3].future);
    replies[3].complete(_ownerPostsResponse(secondAccount, 3));
    await _pumped(tester, requests[3]);
    replies[2].complete(_ownerPostsResponse(firstAccount, 1));
    await _pumped(tester, requests[2]);
    expect(binding.postsReadCount, 3,
        reason: 'the previous owner cannot replace the new account count');
    expect(binding.postsReadSucceeded, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    binding.dispose();
    profile.dispose();
  });

  test('owner binding rejects older forced reads and resets with identity', () {
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);
    AccountIdentity.setAccountKey('profile-pair-owner-A');
    var changes = 0;
    final binding = OwnerProfileBinding(
      isMounted: () => true,
      onChanged: () => changes += 1,
    );
    binding.resetForIdentity(profileConfirmed: true, profileLoading: false);

    expect(binding.beginArtistRead(force: false), isTrue);
    final firstRead = binding.artistDataGeneration;
    expect(binding.beginArtistRead(force: false), isFalse);
    expect(binding.beginArtistRead(force: true), isTrue);
    final secondRead = binding.artistDataGeneration;
    expect(binding.isArtistDataCurrent(firstRead, 'profile-pair-owner-A'),
        isFalse);
    expect(binding.isArtistDataCurrent(secondRead, 'profile-pair-owner-A'),
        isTrue);

    binding.finishArtistRead(firstRead, 'profile-pair-owner-A');
    expect(binding.artistDataLoading, isTrue,
        reason: 'an older finally cannot clear the forced read');

    if (binding.isArtistDataCurrent(secondRead, 'profile-pair-owner-A')) {
      binding.publishCollections(<Map<String, dynamic>>[
        <String, dynamic>{'id': 'current-collection'},
      ]);
    }
    binding.finishArtistRead(secondRead, 'profile-pair-owner-A');
    expect(binding.artistCollections.single['id'], 'current-collection');
    expect(binding.artistDataLoading, isFalse);

    if (binding.isArtistDataCurrent(firstRead, 'profile-pair-owner-A')) {
      binding.publishCollections(<Map<String, dynamic>>[
        <String, dynamic>{'id': 'late-old-collection'},
      ]);
    }
    binding.finishArtistRead(firstRead, 'profile-pair-owner-A');
    expect(binding.artistCollections.single['id'], 'current-collection');
    expect(binding.artistDataLoading, isFalse);

    binding.publishUnexpectedFailure(null);
    expect(binding.artistDataLoaded, isTrue);
    expect(binding.artistAuthorshipUnavailable, isTrue);
    final beforeReset = changes;
    AccountIdentity.setAccountKey('profile-pair-owner-B');
    binding.resetForIdentity(profileConfirmed: true, profileLoading: false);
    expect(changes, beforeReset + 1);
    expect(binding.isArtistDataCurrent(secondRead, 'profile-pair-owner-A'),
        isFalse);
    expect(binding.artistDataLoading, isFalse);
    expect(binding.artistDataLoaded, isFalse);
    expect(binding.artistAuthorshipUnavailable, isFalse);
    expect(binding.artistArtworks, isEmpty);

    expect(binding.beginArtistRead(force: true), isTrue);
    final thirdRead = binding.artistDataGeneration;
    binding.publishUnexpectedFailure(const ProfileArtworkSections(
      authored: <Map<String, dynamic>>[],
      documented: <Map<String, dynamic>>[],
      authoredUnavailable: true,
      documentedUnavailable: false,
    ));
    expect(binding.artistDataLoaded, isTrue);
    expect(binding.artistAuthorshipUnavailable, isTrue,
        reason: 'what the read did not deliver stays unavailable');
    expect(binding.documentedArtworksUnavailable, isFalse);
    binding.finishArtistRead(thirdRead, 'profile-pair-owner-B');
    expect(binding.artistDataLoading, isFalse);
  });

  test('owner work counts preserve unavailable and zero for linked identities',
      () {
    final profile = ProfileProvider();
    addTearDown(profile.dispose);

    expect(
      ProfileScreenMethods.ownerArtworkCount(
        profile,
        'linked-wallet',
        serverTotal: null,
        loadedCount: 0,
      ),
      isNull,
      reason: 'an unavailable linked-wallet count remains unavailable',
    );
    expect(
      ProfileScreenMethods.ownerArtworkCount(
        profile,
        'linked-wallet',
        serverTotal: 0,
        loadedCount: 0,
      ),
      0,
      reason: 'the server-reported zero is a known value',
    );
    expect(
      ProfileScreenMethods.ownerArtworkCount(
        profile,
        '',
        serverTotal: null,
        loadedCount: 2,
      ),
      2,
      reason: 'a walletless owner can use its loaded authored records',
    );
    expect(
      ProfileScreenMethods.ownerArtworkCount(
        profile,
        '',
        serverTotal: null,
        loadedCount: 0,
      ),
      isNull,
      reason: 'an empty walletless result is not proof of a known zero',
    );
  });

  testWidgets('documented wall uses count and profile key fallbacks',
      (tester) async {
    final api = BackendApiService();
    addTearDown(() => api.setHttpClient(http.Client()));
    const linkedWallet = 'profile-pair-linked-wallet';
    const walletlessProfileId = 'profile-pair-walletless-profile';
    const walletlessId = 'profile-pair-walletless-id';
    final profiles = <({User user, String expectedKey})>[
      (
        user: ProfileFixtures.user(id: 'profile-pair-linked-id').copyWith(
          walletAddress: linkedWallet,
          profileId: 'profile-pair-linked-profile',
        ),
        expectedKey: linkedWallet,
      ),
      (
        user: ProfileFixtures.user(id: 'profile-pair-walletless-account')
            .copyWith(profileId: walletlessProfileId),
        expectedKey: walletlessProfileId,
      ),
      (
        user: ProfileFixtures.user(id: walletlessId),
        expectedKey: walletlessId,
      ),
    ];

    for (final scenario in profiles) {
      final requestSeen = Completer<Uri>();
      api.setHttpClient(MockClient((request) async {
        if (!requestSeen.isCompleted) requestSeen.complete(request.url);
        return http.Response('', 404);
      }));
      final controller = ProfilePackageController(
        walletAddress: scenario.user.id,
        initialPackage: ProfilePackage(
          user: scenario.user,
          isComplete: true,
          publicStats: const <String, int>{
            'documentedArtworks': 8,
            'publicStreetArtAdded': 9,
          },
          extended: ProfileExtendedPackage(
            documentedArtworksTotal: 4,
            fetchedAt: DateTime.utc(2027),
          ),
        ),
      );
      final profileProvider = ProfileProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ProfileProvider>.value(
              value: profileProvider,
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => ProfileScreenMethods.documentedWorksWall(
                  context,
                  profile: scenario.user,
                  controller: controller,
                  source: 'profile_pair_test',
                  onRetry: () {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(ProfileScreenMethods.documentedArtworkCount(controller), 4);
      await tester.tap(find.text('View all'));
      await tester.pump();
      final requested = await requestSeen.future;
      expect(requested.path, contains(scenario.expectedKey));

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      profileProvider.dispose();
    }

    final profile = ProfileFixtures.user();
    final packageFallback = ProfilePackageController(
      walletAddress: profile.id,
      initialPackage: ProfilePackage(
        user: profile,
        isComplete: true,
        publicStats: const <String, int>{
          'documentedArtworks': 8,
          'publicStreetArtAdded': 9,
        },
        extended: ProfileExtendedPackage(fetchedAt: DateTime.utc(2027)),
      ),
    );
    expect(ProfileScreenMethods.documentedArtworkCount(packageFallback), 8);
    packageFallback.dispose();

    final publicFallback = ProfilePackageController(
      walletAddress: profile.id,
      initialPackage: ProfilePackage(
        user: profile,
        isComplete: true,
        publicStats: const <String, int>{'publicStreetArtAdded': 9},
        extended: ProfileExtendedPackage(fetchedAt: DateTime.utc(2027)),
      ),
    );
    expect(ProfileScreenMethods.documentedArtworkCount(publicFallback), 9);
    publicFallback.dispose();
  });

  testWidgets('phone and desktop follow sources share settlement notices',
      (tester) async {
    for (final source in const <String>[
      'user_profile',
      'desktop_user_profile',
    ]) {
      for (final scenario in const <String>[
        'success',
        'pending',
        'unauthorized',
        'mismatch',
        'viewer switched',
      ]) {
        AccountIdentity.resetForTesting();
        const actorId = '10000000-0000-4000-8000-000000000081';
        AccountSessionFixture.start(accountId: actorId);
        final profileProvider = ProfileProvider()
          ..setCurrentUser(UserProfile(
            id: actorId,
            userId: actorId,
            walletAddress: '',
            username: 'actor',
            displayName: 'Actor',
            bio: '',
            avatar: '',
            createdAt: DateTime.utc(2027),
            updatedAt: DateTime.utc(2027),
          ));
        final statsProvider = StatsProvider();
        final refreshProvider = AppRefreshProvider();
        final mutationStarted = Completer<void>();
        final releaseMutation = Completer<UserFollowMutationResult>();
        final target = User(
          id: 'follow-target-profile',
          name: 'Follow target',
          username: 'follow.target',
          bio: '',
          followersCount: 2,
          followingCount: 3,
          postsCount: 4,
          isFollowing: false,
          isVerified: false,
          joinedDate: 'Joined 2027',
        );
        final controller = ProfilePackageController(
          walletAddress: target.id,
          initialPackage: ProfilePackage(user: target, isComplete: true),
          followMutation: (target, requested) async {
            if (scenario == 'pending') {
              return UserFollowMutationResult(
                isFollowing: false,
                targetWallet: target.id,
                pending: true,
                requestedIsFollowing: requested,
              );
            }
            if (scenario == 'unauthorized') {
              throw StateError('401');
            }
            if (scenario == 'mismatch') {
              return UserFollowMutationResult(
                isFollowing: false,
                targetWallet: target.id,
                hasCanonicalPayload: true,
                requestedIsFollowing: requested,
              );
            }
            if (scenario == 'viewer switched') {
              if (!mutationStarted.isCompleted) mutationStarted.complete();
              return releaseMutation.future;
            }
            return UserFollowMutationResult(
              isFollowing: requested,
              targetWallet: target.id,
              followersCount: 8,
              hasCanonicalPayload: true,
            );
          },
          // An unreadable follow state keeps the server's refusal.
          followStateResolver: (_) async =>
              scenario == 'unauthorized' ? null : false,
        );
        final api = BackendApiService();
        api.setHttpClient(MockClient((_) async => http.Response('', 404)));
        Future<void>? operation;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<ProfileProvider>.value(
                value: profileProvider,
              ),
              ChangeNotifierProvider<StatsProvider>.value(
                value: statsProvider,
              ),
              ChangeNotifierProvider<AppRefreshProvider>.value(
                value: refreshProvider,
              ),
              ChangeNotifierProvider<ArtworkProvider>(
                create: (_) => ArtworkProvider(),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    key: const Key('profile-pair-follow'),
                    onPressed: () {
                      operation = ProfileScreenMethods.follow(
                        context,
                        controller: controller,
                        requestedId: target.id,
                        sourceScreen: source,
                        isCurrentTarget: (_) => true,
                        setBusy: (_) {},
                      );
                    },
                    child: const Text('Follow'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('profile-pair-follow')));
        await tester.pump();
        if (scenario == 'viewer switched') {
          await mutationStarted.future;
          AccountSessionFixture.start(
            accountId: '10000000-0000-4000-8000-000000000082',
          );
          releaseMutation.complete(
            UserFollowMutationResult(
              isFollowing: true,
              targetWallet: target.id,
              followersCount: 8,
              hasCanonicalPayload: true,
            ),
          );
        }
        await _pumped(tester, operation!);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('profile-pair-follow'))),
        )!;
        if (scenario == 'success') {
          expect(find.byType(SnackBar), findsOneWidget);
          expect(find.text(l10n.userProfileNowFollowingToast(target.name)),
              findsOneWidget);
          expect(
            tester.widget<SnackBar>(find.byType(SnackBar)).duration,
            const Duration(seconds: 3),
          );
        } else if (scenario == 'unauthorized') {
          expect(find.byType(SnackBar), findsOneWidget);
          expect(
              find.text(l10n.userProfileSignInToFollowToast), findsOneWidget);
          expect(
            tester.widget<SnackBar>(find.byType(SnackBar)).duration,
            const Duration(seconds: 4),
          );
        } else if (scenario == 'mismatch') {
          expect(find.byType(SnackBar), findsOneWidget);
          expect(find.text(l10n.userProfileFollowUpdateFailedToast),
              findsOneWidget);
          expect(
            tester.widget<SnackBar>(find.byType(SnackBar)).duration,
            const Duration(seconds: 4),
          );
        } else {
          expect(find.byType(SnackBar), findsNothing, reason: scenario);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        profileProvider.dispose();
        statsProvider.dispose();
        refreshProvider.dispose();
        AccountSessionFixture.end();
        AccountIdentity.resetForTesting();
        api.setHttpClient(http.Client());
      }
    }
  });

  testWidgets('collection and event builders keep their usable rows',
      (tester) async {
    String? openedCollection;
    var retryCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  ProfileScreenMethods.collections(
                    context,
                    entries: const <Map<String, dynamic>>[
                      <String, dynamic>{'id': 'collection-1', 'name': 'Open'},
                      <String, dynamic>{'name': 'Not openable'},
                    ],
                    title: 'Collections',
                    isLoading: false,
                    loadFailed: false,
                    openCollection: (id) => openedCollection = id,
                  ),
                  ProfileScreenMethods.events(
                    context,
                    entries: const <Map<String, dynamic>>[
                      <String, dynamic>{'id': 'event-1', 'title': 'Event'},
                      <String, dynamic>{'title': 'Missing id'},
                    ],
                    title: 'Events',
                    isLoading: false,
                    loadFailed: false,
                  ),
                  ProfileScreenMethods.events(
                    context,
                    entries: const <Map<String, dynamic>>[],
                    title: 'Loading events',
                    isLoading: true,
                    loadFailed: false,
                    onRetry: () => retryCount += 1,
                  ),
                  ProfileScreenMethods.events(
                    context,
                    entries: const <Map<String, dynamic>>[],
                    title: 'Unavailable events',
                    isLoading: false,
                    loadFailed: true,
                    onRetry: () => retryCount += 1,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final sections = tester
        .widgetList<ProfileRelationSection>(find.byType(ProfileRelationSection))
        .toList(growable: false);
    expect(
      sections.map((section) => section.rows.length).toList(),
      <int>[2, 1, 0, 0],
    );
    final collections = sections.first.rows
        .whereType<ProfileCollectionRelationRow>()
        .toList(growable: false);
    expect(collections.first.onOpen, isNotNull);
    expect(collections.last.onOpen, isNull);
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(openedCollection, 'collection-1');
    await tester.tap(find.text('Not openable'));
    await tester.pump();
    expect(openedCollection, 'collection-1',
        reason: 'the row without a collection id has no action');
    final events = sections[1]
        .rows
        .whereType<ProfileEventRelationRow>()
        .toList(growable: false);
    expect(events.single.title, 'Event');
    expect(sections[2].isLoading, isTrue);
    expect(sections[3].loadFailed, isTrue);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retryCount, 1,
        reason: 'Retry is exercised through the visible failed section.');
  });

  test('followers and following caches clone rows and share the TTL boundary',
      () async {
    const wallet = 'profile_pair_cache_wallet';
    final api = BackendApiService();
    var now = DateTime.utc(2027, 1, 2, 12);
    var requests = 0;
    final followersStarted = Completer<void>();
    final followingStarted = Completer<void>();
    final followersReply = Completer<http.Response>();
    final followingReply = Completer<http.Response>();
    final previousClock = ProfileScreenMethods.clockForTesting;
    ProfileScreenMethods.clockForTesting = () => now;
    api.setAuthTokenForTesting(null);
    api.setHttpClient(
      MockClient((request) async {
        requests++;
        if (request.url.path.contains('/following/')) {
          if (!followingStarted.isCompleted) followingStarted.complete();
          return followingReply.future;
        }
        if (!followersStarted.isCompleted) followersStarted.complete();
        return followersReply.future;
      }),
    );
    addTearDown(() {
      ProfileScreenMethods.clockForTesting = previousClock;
      api.setAuthTokenForTesting(null);
      api.setHttpClient(http.Client());
    });

    final followersRead =
        ProfileScreenMethods.fetchFollowersForWallet(wallet, force: true);
    final followingRead =
        ProfileScreenMethods.fetchFollowingForWallet(wallet, force: true);
    await Future.wait<void>([followersStarted.future, followingStarted.future]);
    followersReply.complete(_peopleResponse('Follower person'));
    followingReply.complete(_peopleResponse('Following person'));
    await Future.wait<List<Map<String, dynamic>>>([
      followersRead,
      followingRead,
    ]);

    final followers = ProfileScreenMethods.getCachedFollowers(wallet)!;
    final following = ProfileScreenMethods.getCachedFollowing(wallet)!;
    expect(followers.single['username'], 'Follower person');
    expect(following.single['username'], 'Following person');
    followers.single['username'] = 'changed by caller';
    expect(
      ProfileScreenMethods.getCachedFollowers(wallet)!.single['username'],
      'Follower person',
    );
    following.single['username'] = 'changed following copy';
    expect(
      ProfileScreenMethods.getCachedFollowing(wallet)!.single['username'],
      'Following person',
    );

    Future<void> readBoth() async {
      await ProfileScreenMethods.fetchFollowersForWallet(wallet);
      await ProfileScreenMethods.fetchFollowingForWallet(wallet);
    }

    now = now.add(const Duration(minutes: 2));
    await readBoth();
    expect(requests, 2, reason: 'both lists are still fresh');
    now = now.add(const Duration(microseconds: 1));
    await readBoth();
    expect(requests, 4, reason: 'both lists are read again');
  });
}

/// The word over the works, not the same word beside their count.
Finder _worksHeading(AppLocalizations l10n) => find.byWidgetPredicate(
      (widget) =>
          widget is KubusSquareTitle &&
          widget.title == l10n.exhibitionCreatorWorksStep,
    );

/// Awaits work that only moves while the test pumps frames.
Future<void> _pumped(WidgetTester tester, Future<void> work) async {
  var done = false;
  unawaited(work.whenComplete(() => done = true));
  for (var frame = 0; frame < 60 && !done; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(done, isTrue, reason: 'the awaited work never finished');
}

http.Response _json(Map<String, Object?> payload) => http.Response(
      jsonEncode(payload),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

http.Response _profileResponse(String id, {bool isArtist = false}) =>
    _json(<String, Object?>{
      'data': <String, Object?>{
        'profileId': id,
        'walletAddress': id,
        'username': 'profile.fixture',
        'displayName': 'Profile Fixture',
        'bio': 'Profile fixture.',
        'isArtist': isArtist,
        'isInstitution': false,
        'createdAt': '2026-05-25T00:00:00.000Z',
      },
    });

http.Response _galleryResponse(List<String> artworkIds) => http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'source': 'postgresql',
          'publishedRevision': 1,
          'automatic': true,
          'layout': GalleryLayout(
            mode: GalleryMode.wall,
            artworkOrder: artworkIds,
            artworkSizes: const <String, String>{},
            leadArtworkId: artworkIds.isEmpty ? null : artworkIds.first,
            sectionOrder: const <String>['identity', 'work', 'activity'],
            hiddenSections: const <String>[],
          ).toJson(),
          'items': <Map<String, String>>[
            for (final id in artworkIds)
              <String, String>{'type': 'artwork', 'id': id},
          ],
        },
      }),
      200,
      headers: const <String, String>{
        'content-type': 'application/json',
        'cache-control': 'no-store',
      },
    );

http.Response _peopleResponse(String name) => http.Response(
      jsonEncode(<String, Object?>{
        'data': <Map<String, Object?>>[
          <String, Object?>{
            'walletAddress': name,
            'displayName': name,
            'username': name,
          },
        ],
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

UserProfile _ownerProfile(String accountId) => UserProfile(
      id: 'profile-$accountId',
      userId: accountId,
      walletAddress: '',
      username: 'owner',
      displayName: 'Owner',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2027),
      updatedAt: DateTime.utc(2027),
    );

http.Response _ownerPostsResponse(String accountId, int count) => http.Response(
      jsonEncode(<String, Object?>{
        'data': <Map<String, Object?>>[
          for (var index = 0; index < count; index++)
            <String, Object?>{
              'id': '$accountId-post-$index',
              'userId': accountId,
              'authorUserId': accountId,
              'author': <String, Object?>{
                'id': accountId,
                'userId': accountId,
                'displayName': 'Owner',
              },
              'content': 'Owner post $index',
              'createdAt': '2027-01-02T00:00:00.000Z',
            },
        ],
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

class _NoopSavedItemsProvider extends SavedItemsProvider {
  @override
  Future<void> reconcileVisibleItems(Iterable<SavedItemRecord> items) async {}
}
