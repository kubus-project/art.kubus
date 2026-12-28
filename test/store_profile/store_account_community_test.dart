import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';
import 'store_profile_test_helpers.dart';

const _account = 'bdbdcb0a-1a1e-4d7b-bf0f-262dd16ff1ac';
const _profile = '2afd6742-2d15-4402-9398-fdcae9f09c91';
const _wallet = 'FixtureWallet1111111111111111111111111111';

class _ChatInitProbe extends ChatProvider {
  final initialWallets = <String?>[];

  @override
  Future<void> initialize({String? initialWallet}) async {
    initialWallets.add(initialWallet);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
  });

  for (final (surface, size) in [
    (ProfileSurface.mobileOwner, const Size(390, 844)),
    (ProfileSurface.desktopOwner, const Size(1440, 1000)),
  ]) {
    storeProfileWidgetTest('$surface requests posts by the signed-in account',
        (tester) async {
      final requests = <Uri>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/community/posts') {
          requests.add(request.url);
          return http.Response(jsonEncode({'success': true, 'data': []}), 200);
        }
        return http.Response('', 404);
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      final profile = ProfileProvider();
      addTearDown(profile.dispose);
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: size,
        user: ProfileFixtures.user(id: _profile).copyWith(userId: _account),
        injectedProfileProvider: profile,
        ownerWalletless: surface == ProfileSurface.mobileOwner,
      );
      expect(profile.currentUser!.accountId, _account);
      expect(requests, isNotEmpty);
      expect(
          requests.every((uri) =>
              uri.queryParameters['authorUserId'] == _account &&
              !uri.queryParameters.containsKey('authorWallet')),
          isTrue);

      final previous = profile.currentUser!;
      requests.clear();
      AccountSessionFixture.start(accountId: _profile);
      profile.setCurrentUser(previous.copyWith(userId: _profile));
      await tester.pump();
      expect(requests, isNotEmpty);
      expect(
          requests
              .every((uri) => uri.queryParameters['authorUserId'] == _profile),
          isTrue);
    });
  }

  storeProfileTest('a linked wallet cannot divert account chat initialization',
      () async {
    AccountSessionFixture.start(accountId: _account);
    addTearDown(AccountSessionFixture.end);
    final chat = _ChatInitProbe();
    addTearDown(chat.dispose);
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    profile.setCurrentUser(UserProfile(
      id: _profile,
      userId: _account,
      walletAddress: _wallet,
      username: 'fixture',
      displayName: 'Fixture',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ));

    chat.bindAuthContext(
      profileProvider: profile,
    );
    profile.setCurrentUser(profile.currentUser!.copyWith(walletAddress: ''));
    chat.bindAuthContext(
      profileProvider: profile,
      walletAddress: '${_wallet}changed',
    );

    expect(chat.initialWallets, [null]);
    expect(chat.currentWalletForTesting, isNull);

    final previous = profile.currentUser!;
    AccountSessionFixture.start(accountId: _profile);
    profile.setCurrentUser(
        previous.copyWith(userId: _profile, walletAddress: _wallet));
    chat.bindAuthContext(profileProvider: profile);
    expect(chat.initialWallets, [null, null]);
    expect(chat.currentWalletForTesting, isNull);
  });

  storeProfileTest('account posts exclude another author with the same wallet',
      () async {
    BackendApiService().setHttpClient(MockClient((request) async {
      expect(request.url.queryParameters['authorUserId'], _account);
      expect(request.url.queryParameters.containsKey('authorWallet'), isFalse);
      return http.Response(
        jsonEncode({
          'success': true,
          'data': [
            {
              'id': 'own-post',
              'content': 'Fixture account post',
              'author': {'userId': _account, 'walletAddress': _wallet},
            },
            {
              'id': 'other-post',
              'content': 'Different fixture account',
              'author': {'userId': _profile, 'walletAddress': _wallet},
            },
          ],
        }),
        200,
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final posts = await CommunityService.loadAccountPosts(_account);
    expect(posts.map((post) => post.id), ['own-post']);
  });
}
