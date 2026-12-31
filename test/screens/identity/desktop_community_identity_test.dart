import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_profile;
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/follow_queue_signer.dart';
import '../../support/forced_sign_out_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

/// L3 (and the L4 author preview, which reads the same accessor): the desktop
/// Community composer prompt shows the account avatar and role badge. The
/// compose dialog itself cannot open without a session (the compose gate
/// blocks it), so the prompt is the reachable surface after a forced sign-out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // A block list read left open by an earlier test would hold back the feed.
    BlockListService().setReadAccountSetOverrideForTesting(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Without this a read of the phone's key store never answers.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    AccountIdentity.resetForTesting();
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.setPreferredWalletAddress(null, persist: false);
    api.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: true),
    );
  });

  tearDown(() {
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
  });

  Iterable<KubusIdentityAvatar> avatars() => find
      .byType(KubusIdentityAvatar)
      .evaluate()
      .map((e) => e.widget as KubusIdentityAvatar);

  testWidgets('venue suggestions do not look up an institution as a user',
      (tester) async {
    const venue = '11111111-1234-4123-8123-111111111111';
    const linkedVenue = '22222222-1234-4123-8123-222222222222';
    const linkedUser = '33333333-1234-4123-8123-333333333333';
    const artist = '44444444-1234-4123-8123-444444444444';
    final suggestions = Completer<Future<void>>();
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.path);
      if (request.url.path == '/api/public/home-rails') {
        return http.Response(
            jsonEncode({
              'rails': [
                {
                  'entityType': 'institution',
                  'items': [
                    {
                      'entityType': 'institution',
                      'id': venue,
                      'avatarUrl': '/uploads/test-gallery-logo.png',
                      'logoUrl': '/uploads/test-gallery-logo.png',
                      'title': 'Test Gallery'
                    },
                    {
                      'entityType': 'institution',
                      'id': linkedVenue,
                      'title': 'Test Museum',
                      'avatarUrl': '/uploads/test-manager-upload.png',
                      'profileTargetId': linkedUser
                    },
                  ],
                },
                {
                  'entityType': 'profile',
                  'items': [
                    {
                      'entityType': 'profile',
                      'id': artist,
                      'profileTargetId': artist,
                      'title': 'Test Artist'
                    },
                    {
                      'entityType': 'profile',
                      'id': 'maja_sculptor',
                      'profileTargetId': 'maja_sculptor',
                      'username': 'maja_sculptor',
                      'title': 'Handle Artist'
                    },
                  ],
                },
              ],
            }),
            200);
      }
      return http.Response('{"data":[]}', 404);
    });
    final api = BackendApiService()..setHttpClient(client);
    addTearDown(() {
      api.setHttpClient(http.Client());
      client.close();
    });
    final previous = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: DesktopCommunityScreen(onSuggestionsLoadForTesting: (request) {
        if (!suggestions.isCompleted) suggestions.complete(request);
      }),
      size: const Size(1440, 1000),
      settle: Duration.zero,
    );
    FlutterError.onError = previous;
    final loaded = await suggestions.future;
    await tester.runAsync(() => loaded);
    await tester.pumpAndSettle();
    expect(find.text('Test Gallery'), findsOneWidget);
    expect(find.text('Test Museum'), findsOneWidget);
    expect(requests, isNot(contains('/api/profiles/$venue')));
    expect(requests, isNot(contains('/api/profiles/$linkedUser')));
    expect(requests, isNot(contains('/api/profiles/$artist')),
        reason: 'a profile account UUID is not sent to wallet profile lookup');
    final artistAvatar =
        avatars().singleWhere((a) => a.displayName == 'Test Artist');
    final handleAvatar =
        avatars().singleWhere((a) => a.displayName == 'Handle Artist');
    expect(artistAvatar.wallet, isEmpty,
        reason: 'a profile account UUID is not a wallet');
    expect(handleAvatar.wallet, isEmpty, reason: 'a username is not a wallet');
    for (final id in [venue, linkedVenue]) {
      final portrait = avatars().singleWhere((a) => a.subjectId == id);
      expect(portrait.isInstitution, isTrue);
      expect(portrait.avatarUrl,
          id == venue ? isNull : equals('/uploads/test-manager-upload.png'));
      expect(portrait.wallet, isEmpty);
      expect(portrait.fetchMissingAvatar, isFalse);
      expect(portrait.resolveCachedRoles, isFalse);
      expect(portrait.enableProfileNavigation, isFalse);
    }
    expect(artistAvatar.fetchMissingAvatar, isFalse);

    await tester.tap(find.text('Test Museum'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(desktop_profile.UserProfileScreen), findsOneWidget,
        reason: 'an explicit linked account UUID opens its account profile');
    expect(
      tester
          .widget<desktop_profile.UserProfileScreen>(
            find.byType(desktop_profile.UserProfileScreen),
          )
          .userId,
      linkedUser,
    );
  });

  testWidgets(
      'a visible wallet-only artist uses its valid profile id as wallet',
      (tester) async {
    const walletOnly = '9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM';
    final suggestions = Completer<Future<void>>();
    final client = MockClient((request) async {
      if (request.url.path == '/api/public/home-rails') {
        return http.Response(
          jsonEncode({
            'rails': [
              {
                'entityType': 'profile',
                'items': [
                  {
                    'entityType': 'profile',
                    'id': walletOnly,
                    'profileTargetId': walletOnly,
                    'title': 'Wallet-only Artist',
                  },
                ],
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"data":[]}', 404);
    });
    final api = BackendApiService()..setHttpClient(client);
    addTearDown(() {
      api.setHttpClient(http.Client());
      client.close();
    });

    await pumpProductSurface(
      tester,
      child: DesktopCommunityScreen(onSuggestionsLoadForTesting: (request) {
        if (!suggestions.isCompleted) suggestions.complete(request);
      }),
      size: const Size(1440, 1000),
      settle: Duration.zero,
    );
    final loaded = await suggestions.future;
    await tester.runAsync(() => loaded);
    await tester.pumpAndSettle();

    final walletAvatar =
        avatars().singleWhere((a) => a.displayName == 'Wallet-only Artist');
    expect(walletAvatar.wallet, walletOnly,
        reason: 'a profile-only id is used when it validates as a wallet');
    expect(walletAvatar.subjectId, walletOnly);
  });

  testWidgets('with a live session the composer prompt shows the account',
      (tester) async {
    final prior = FlutterError.onError;
    final owner = qaOwner(isArtist: true);
    await pumpProductSurface(
      tester,
      child: const DesktopCommunityScreen(),
      size: const Size(1440, 1000),
      signedInProfile: owner,
    );
    FlutterError.onError = prior;
    expect(
      avatars().any((a) => a.wallet == owner.walletAddress && a.isArtist),
      isTrue,
      reason: 'composer author avatar carries the account wallet and role',
    );
  });

  testWidgets('after a forced sign-out the composer prompt shows no account',
      (tester) async {
    final prior = FlutterError.onError;
    final held = await loadForcedSignOutProfile(tester);
    await pumpProductSurface(
      tester,
      child: const DesktopCommunityScreen(),
      size: const Size(1440, 1000),
      profileProvider: held,
    );
    FlutterError.onError = prior;
    expect(held.isSignedIn, isFalse);
    expect(avatars().any((a) => a.wallet == forcedSignOutWallet), isFalse,
        reason: 'no held wallet on an avatar');
    expect(avatars().any((a) => a.isArtist), isFalse,
        reason: 'no held role badge');
  });

  testWidgets('late following read cannot repopulate after wallet reset',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': qaOwner().walletAddress,
    });
    final owner = qaOwner(isArtist: true);
    final suggestedWallet = '9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM';
    AccountSessionFixture.start(
      accountId: owner.userId ?? owner.id,
      wallet: owner.walletAddress,
    );
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()..setCurrentUser(owner);
    addTearDown(profile.dispose);
    final followingStarted = Completer<void>();
    final releaseFollowing = Completer<void>();
    final suggestionsRequest = Completer<Future<void>>();
    final followingReadRequest = Completer<Future<void>>();
    final requestPaths = <String>[];
    addTearDown(() {
      if (!releaseFollowing.isCompleted) releaseFollowing.complete();
    });
    final mock = MockClient((request) async {
      requestPaths.add(request.url.path);
      if (request.url.path.startsWith('/api/community/following/')) {
        if (!followingStarted.isCompleted) followingStarted.complete();
        await releaseFollowing.future;
        return http.Response(
          jsonEncode(<String, Object>{
            'data': <Map<String, String>>[
              <String, String>{'walletAddress': suggestedWallet},
            ],
          }),
          200,
        );
      }
      if (request.url.path.contains('/profiles/artists/list')) {
        return http.Response(
          jsonEncode(<String, Object>{
            'data': <Map<String, String>>[
              <String, String>{
                'id': suggestedWallet,
                'walletAddress': suggestedWallet,
                'displayName': 'Suggested artist',
                'username': 'suggested_artist',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"data":[]}', 404);
    });
    final api = BackendApiService()..setHttpClient(mock);
    addTearDown(() {
      api.setHttpClient(http.Client());
      mock.close();
    });
    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: DesktopCommunityScreen(
        onSuggestionsLoadForTesting: (request) {
          if (!suggestionsRequest.isCompleted) {
            suggestionsRequest.complete(request);
          }
        },
        onFollowingReadForTesting: (request) {
          if (!followingReadRequest.isCompleted) {
            followingReadRequest.complete(request);
          }
        },
      ),
      size: const Size(1440, 1000),
      profileProvider: profile,
      settle: Duration.zero,
    );
    FlutterError.onError = previousOnError;
    final suggestionsLoad = await suggestionsRequest.future;
    await tester.runAsync(() => suggestionsLoad);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DesktopCommunityScreen));
    final l10n = AppLocalizations.of(context)!;
    expect(find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton),
        findsOneWidget,
        reason: '$requestPaths');

    final followingRequest = await followingReadRequest.future;
    await tester.runAsync(() => followingStarted.future);

    final community = Provider.of<CommunityHubProvider>(context, listen: false);
    final previousSession = community.session;
    AccountSessionFixture.start(accountId: 'account-B');
    AccountIdentity.notifyListenersChanged();
    expect(community.session, previousSession + 1);
    releaseFollowing.complete();
    await tester.runAsync(() => followingRequest);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton),
        findsOneWidget);
    expect(
        find.widgetWithText(TextButton, l10n.desktopCommunityFollowingButton),
        findsNothing);
    // Let the unrelated wallet-cache startup timeout finish before disposal.
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
  });

  testWidgets('a follow kept through a sign-up shows on its suggestion',
      (tester) async {
    final owner = qaOwner(isArtist: true);
    const suggestedWallet = '9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': owner.walletAddress,
    });
    AccountSessionFixture.start(
      accountId: owner.userId ?? owner.id,
      wallet: owner.walletAddress,
    );
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()..setCurrentUser(owner);
    addTearDown(profile.dispose);
    final suggestionsRequest = Completer<Future<void>>();
    final followingReadRequest = Completer<Future<void>>();
    var followingReads = 0;
    final mock = MockClient((request) async {
      if (request.url.path.startsWith('/api/community/following/')) {
        // The list is refused before and after the follow. (One that was read
        // is stored, and a real follow is added to that store; the stand-in
        // below stores nothing.)
        followingReads += 1;
        return http.Response('{"success":false}', 404);
      }
      if (request.url.path.contains('/profiles/artists/list')) {
        return http.Response(
          jsonEncode(<String, Object>{
            'data': <Map<String, String>>[
              <String, String>{
                'id': suggestedWallet,
                'walletAddress': suggestedWallet,
                'displayName': 'Suggested artist',
                'username': 'suggested_artist',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"data":[]}', 404);
    });
    final api = BackendApiService()..setHttpClient(mock);
    addTearDown(() {
      api.setHttpClient(http.Client());
      mock.close();
    });
    final kept = PendingActionProvider(
      executor: PendingActionExecutor(
        setWalletFollow: (target, {required shouldFollow}) async =>
            UserFollowMutationResult(
          isFollowing: shouldFollow,
          targetWallet: target,
        ),
      ),
    )..bindIdentityOwner(profile);
    addTearDown(kept.dispose);

    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: DesktopCommunityScreen(
        onSuggestionsLoadForTesting: (request) {
          if (!suggestionsRequest.isCompleted) {
            suggestionsRequest.complete(request);
          }
        },
        onFollowingReadForTesting: (request) {
          if (!followingReadRequest.isCompleted) {
            followingReadRequest.complete(request);
          }
        },
      ),
      size: const Size(1440, 1000),
      profileProvider: profile,
      extraProviders: [
        ChangeNotifierProvider<PendingActionProvider>.value(value: kept),
      ],
      settle: Duration.zero,
    );
    FlutterError.onError = previousOnError;
    final suggestionsLoad = await suggestionsRequest.future;
    await tester.runAsync(() => suggestionsLoad);
    final followingRead = await followingReadRequest.future;
    await tester.runAsync(() => followingRead);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DesktopCommunityScreen));
    final l10n = AppLocalizations.of(context)!;
    expect(find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton),
        findsOneWidget);

    final artworks = context.read<ArtworkProvider>();
    final saved = context.read<SavedItemsProvider>();
    await tester.runAsync(() async {
      await kept.capture(PendingActionIntent.create(
        actionType: PendingActionType.follow,
        targetType: PendingActionTargetType.user,
        targetId: suggestedWallet,
        returnRoute: '/community',
        sourceScreen: 'desktop_community_suggestions',
      )!);
      await kept.restore();
      await kept.confirm(artworkProvider: artworks, savedItemsProvider: saved);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(kept.lastSettledResult?.outcome, PendingActionOutcome.completed);
    expect(followingReads, greaterThan(1));
    expect(
        find.widgetWithText(TextButton, l10n.desktopCommunityFollowingButton),
        findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
  });

  testWidgets('late follow completion has no feedback after wallet reset',
      (tester) async {
    final owner = qaOwner(isArtist: true);
    final suggestedWallet = '9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': owner.walletAddress,
    });
    AccountSessionFixture.start(
      accountId: owner.userId ?? owner.id,
      wallet: owner.walletAddress,
    );
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()..setCurrentUser(owner);
    addTearDown(profile.dispose);
    final followStarted = Completer<void>();
    final releaseFollow = Completer<void>();
    final suggestionsRequest = Completer<Future<void>>();
    final followRequest = Completer<Future<void>>();
    addTearDown(() {
      if (!releaseFollow.isCompleted) releaseFollow.complete();
    });
    final mock = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path.contains('/api/community/follow/')) {
        if (!followStarted.isCompleted) followStarted.complete();
        await releaseFollow.future;
        return http.Response(
          '{"success":true,"data":{"isFollowing":true}}',
          200,
        );
      }
      if (request.url.path.startsWith('/api/community/following/')) {
        return http.Response('{"data":[]}', 200);
      }
      if (request.url.path.contains('/profiles/artists/list')) {
        return http.Response(
          jsonEncode(<String, Object>{
            'data': <Map<String, String>>[
              <String, String>{
                'id': suggestedWallet,
                'walletAddress': suggestedWallet,
                'displayName': 'Suggested artist',
                'username': 'suggested_artist',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"data":[]}', 404);
    });
    final api = BackendApiService()..setHttpClient(mock);
    addTearDown(() {
      api.setHttpClient(http.Client());
      mock.close();
    });

    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: DesktopCommunityScreen(
        onSuggestionsLoadForTesting: (request) {
          if (!suggestionsRequest.isCompleted) {
            suggestionsRequest.complete(request);
          }
        },
        onFollowActionForTesting: (request) {
          if (!followRequest.isCompleted) followRequest.complete(request);
        },
      ),
      size: const Size(1440, 1000),
      profileProvider: profile,
      settle: Duration.zero,
    );
    FlutterError.onError = previousOnError;
    final suggestionsLoad = await suggestionsRequest.future;
    await tester.runAsync(() => suggestionsLoad);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DesktopCommunityScreen));
    final l10n = AppLocalizations.of(context)!;
    final followButton =
        find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton);
    expect(followButton, findsOneWidget);

    await tester.tap(followButton);
    final followAction = await followRequest.future;
    await tester.runAsync(() => followStarted.future);

    final community = Provider.of<CommunityHubProvider>(context, listen: false);
    final previousSession = community.session;
    AccountSessionFixture.start(accountId: 'account-B');
    AccountIdentity.notifyListenersChanged();
    expect(community.session, previousSession + 1);
    releaseFollow.complete();
    await tester.runAsync(() => followAction);
    await tester.pumpAndSettle();

    expect(
      find.text(l10n.userProfileNowFollowingToast('Suggested artist')),
      findsNothing,
    );
    // Let the unrelated wallet-cache startup timeout finish before disposal.
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
  });

  testWidgets('an account whose profile is on its way can follow',
      (tester) async {
    const suggestedWallet = '9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM';
    final wallet = qaOwner().walletAddress;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    AccountSessionFixture.start(accountId: 'fixture-owner', wallet: wallet);
    addTearDown(AccountSessionFixture.end);
    final suggestionsRequest = Completer<Future<void>>();
    final followRequest = Completer<Future<void>>();
    final follows = <String>[];
    final mock = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path.contains('/api/community/follow/')) {
        follows.add(request.url.path);
        return http.Response(
            '{"success":true,"data":{"isFollowing":true}}', 200);
      }
      if (request.url.path.contains('/profiles/artists/list')) {
        return http.Response(
          jsonEncode(<String, Object>{
            'data': <Map<String, String>>[
              <String, String>{
                'id': suggestedWallet,
                'walletAddress': suggestedWallet,
                'displayName': 'Suggested artist',
                'username': 'suggested_artist',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"data":[]}', 404);
    });
    final api = BackendApiService()..setHttpClient(mock);
    addTearDown(() {
      api.setHttpClient(http.Client());
      mock.close();
    });

    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: DesktopCommunityScreen(
        onSuggestionsLoadForTesting: (request) {
          if (!suggestionsRequest.isCompleted) {
            suggestionsRequest.complete(request);
          }
        },
        onFollowActionForTesting: (request) {
          if (!followRequest.isCompleted) followRequest.complete(request);
        },
      ),
      size: const Size(1440, 1000),
      profileProvider: profile,
      settle: Duration.zero,
    );
    FlutterError.onError = previousOnError;
    final suggestionsLoad = await suggestionsRequest.future;
    await tester.runAsync(() => suggestionsLoad);
    await tester.pumpAndSettle();
    expect(profile.isSignedIn, isFalse);
    expect(profile.isGuest, isFalse);
    final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopCommunityScreen)))!;

    await tester.tap(
        find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton));
    final followAction = await followRequest.future;
    await tester.runAsync(() => followAction);
    await tester.pump();

    expect(follows, hasLength(1));
    expect(follows.single, endsWith(suggestedWallet));
    // Let the unrelated wallet-cache startup timeout finish before disposal.
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
  });

  for (final readable in <bool>[true, false]) {
    testWidgets(
        'a follow sent while its queue is read does not stay waiting '
        '(status readable: $readable)', (tester) async {
      final owner = qaOwner(isArtist: true);
      const suggestedWallet = '9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM';
      final queueKey = 'public_action_outbox_v1_${owner.walletAddress}';
      SharedPreferences.setMockInitialValues(<String, Object>{
        'wallet_address': owner.walletAddress,
      });
      final preferences = await SharedPreferences.getInstance();
      AccountSessionFixture.start(
        accountId: owner.userId ?? owner.id,
        wallet: owner.walletAddress,
      );
      addTearDown(AccountSessionFixture.end);
      bindFollowQueueSigner(owner.walletAddress);
      final profile = ProfileProvider()..setCurrentUser(owner);
      addTearDown(profile.dispose);
      final suggestionsRequest = Completer<Future<void>>();
      var drainAfter = 0;
      final mock = MockClient((request) async {
        final path = request.url.path;
        if (!readable && path.endsWith('/status')) {
          return http.Response('{"success":false}', 500);
        }
        if (path.startsWith('/api/community/follow/')) {
          return http.Response('{"success":true,"isFollowing":true}', 200);
        }
        if (path.startsWith('/api/community/following/')) {
          return http.Response('{"data":[]}', 200);
        }
        if (path.contains('/profiles/artists/list')) {
          return http.Response(
            jsonEncode(<String, Object>{
              'data': <Map<String, String>>[
                <String, String>{
                  'id': suggestedWallet,
                  'walletAddress': suggestedWallet,
                  'displayName': 'Suggested artist',
                  'username': 'suggested_artist',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{"data":[]}', 404);
      });
      final api = BackendApiService()..setHttpClient(mock);
      addTearDown(() {
        api.setHttpClient(http.Client());
        mock.close();
      });

      // The queued follow is sent [remaining] turns after the press.
      void drain(int remaining) {
        if (remaining > 0) {
          scheduleMicrotask(() => drain(remaining - 1));
          return;
        }
        unawaited(preferences.remove(queueKey));
        PublicActionOutboxService().notifyListeners();
      }

      final previousOnError = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: DesktopCommunityScreen(
          onSuggestionsLoadForTesting: (request) {
            if (!suggestionsRequest.isCompleted) {
              suggestionsRequest.complete(request);
            }
          },
          onFollowActionForTesting: (_) => drain(drainAfter),
        ),
        size: const Size(1440, 1000),
        profileProvider: profile,
        settle: Duration.zero,
      );
      FlutterError.onError = previousOnError;
      final suggestionsLoad = await suggestionsRequest.future;
      await tester.runAsync(() => suggestionsLoad);
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopCommunityScreen)),
      )!;
      final button = find.byWidgetPredicate((widget) {
        final label = widget is TextButton ? widget.child : null;
        return label is Text &&
            (label.data == l10n.desktopCommunityFollowButton ||
                label.data == l10n.desktopCommunityFollowingButton);
      });
      expect(button, findsOneWidget);

      for (; drainAfter < 6; drainAfter += 1) {
        await preferences.setStringList(queueKey, <String>[
          jsonEncode(<String, Object?>{
            'clientActionId': 'fake-suggested-follow',
            'walletAddress': owner.walletAddress,
            'actionType': 'follow',
            'entityType': 'profile',
            'entityId': suggestedWallet,
            'createdAt': '2026-12-20T10:00:00.000Z',
            'payload': <String, Object?>{},
            'signature': 'fake-signature',
            'publicKey': owner.walletAddress,
          }),
        ]);
        // Real time, so the press, the queue read and the drain share one queue
        // of turns and every order of them is reached.
        await tester.runAsync(() async {
          tester.widget<TextButton>(button).onPressed!();
          await Future<void>.delayed(const Duration(milliseconds: 5));
        });
        for (var i = 0; i < 6; i += 1) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        await tester.pump();
        expect(
          tester.widget<TextButton>(button).onPressed,
          isNotNull,
          reason: 'the queue was sent $drainAfter turns after the press',
        );
      }
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  }
}
