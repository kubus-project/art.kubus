import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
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
    SharedPreferences.setMockInitialValues(<String, Object>{});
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
      child: const DesktopCommunityScreen(),
      size: const Size(1440, 1000),
      profileProvider: profile,
      settle: const Duration(milliseconds: 500),
    );
    FlutterError.onError = previousOnError;
    final context = tester.element(find.byType(DesktopCommunityScreen));
    final l10n = AppLocalizations.of(context)!;
    for (var i = 0;
        i < 30 &&
            find
                .widgetWithText(TextButton, l10n.desktopCommunityFollowButton)
                .evaluate()
                .isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton),
        findsOneWidget,
        reason: '$requestPaths');

    for (var i = 0; i < 30 && !followingStarted.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(followingStarted.isCompleted, isTrue, reason: '$requestPaths');

    final community = Provider.of<CommunityHubProvider>(context, listen: false);
    final previousSession = community.session;
    AccountSessionFixture.start(accountId: 'account-B');
    AccountIdentity.notifyListenersChanged();
    expect(community.session, previousSession + 1);
    releaseFollowing.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton),
        findsOneWidget);
    expect(
        find.widgetWithText(TextButton, l10n.desktopCommunityFollowingButton),
        findsNothing);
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
      child: const DesktopCommunityScreen(),
      size: const Size(1440, 1000),
      profileProvider: profile,
      settle: const Duration(milliseconds: 500),
    );
    FlutterError.onError = previousOnError;
    final context = tester.element(find.byType(DesktopCommunityScreen));
    final l10n = AppLocalizations.of(context)!;
    final followButton =
        find.widgetWithText(TextButton, l10n.desktopCommunityFollowButton);
    for (var i = 0; i < 30 && followButton.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(followButton, findsOneWidget);

    await tester.tap(followButton);
    for (var i = 0; i < 30 && !followStarted.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(followStarted.isCompleted, isTrue);

    final community = Provider.of<CommunityHubProvider>(context, listen: false);
    final previousSession = community.session;
    AccountSessionFixture.start(accountId: 'account-B');
    AccountIdentity.notifyListenersChanged();
    expect(community.session, previousSession + 1);
    releaseFollow.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      find.text(l10n.userProfileNowFollowingToast('Suggested artist')),
      findsNothing,
    );
  });
}
