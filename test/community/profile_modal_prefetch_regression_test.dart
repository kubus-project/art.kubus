import 'dart:convert';

import 'package:art_kubus/screens/community/profile_screen_methods.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/services/backend_api_service.dart';

import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
  });

  test('fetchFollowersForWallet uses cache when fresh', () async {
    const wallet = 'wallet_prefetch_cache_regression';
    var followersCalls = 0;

    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;

      if (path.contains('/api/community/followers/')) {
        followersCalls += 1;
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <Map<String, Object?>>[
              <String, Object?>{
                'walletAddress': 'follower_wallet_1',
                'displayName': 'Follower One',
                'username': 'follower.one',
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (path.contains('/api/community/following/')) {
        return http.Response(
          jsonEncode(<String, Object?>{'data': <Object?>[]}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (path.contains('/api/artworks')) {
        return http.Response(
          jsonEncode(<String, Object?>{'data': <Object?>[]}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response('Not found', 404);
    }));

    final first = await ProfileScreenMethods.fetchFollowersForWallet(
      wallet,
      force: true,
    );
    final second = await ProfileScreenMethods.fetchFollowersForWallet(wallet);

    expect(first, isNotEmpty);
    expect(second, isNotEmpty);
    expect(followersCalls, 1,
        reason:
            'Fresh follower cache should satisfy subsequent reads without refetching.');
  });

  test('follower cache is isolated when the signed-in account changes',
      () async {
    const wallet = 'wallet_prefetch_account_scope';
    final api = BackendApiService();
    final tokenA = AccountSessionFixture.jwt(accountId: 'cache-owner-a');
    final tokenB = AccountSessionFixture.jwt(accountId: 'cache-owner-b');
    final seen = <String?>[];
    api.setAuthTokenForTesting(tokenA);
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.contains('/api/community/followers/')) {
        final auth = request.headers['Authorization'];
        seen.add(auth);
        final userId = auth == 'Bearer $tokenA' ? 'owner-a-row' : 'owner-b-row';
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <Map<String, Object?>>[
              <String, Object?>{
                'walletAddress': userId,
                'displayName': userId,
                'username': userId,
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response('{"data":[]}', 200);
    }));

    final ownerARows = await ProfileScreenMethods.fetchFollowersForWallet(
      wallet,
      force: true,
    );
    api.setAuthTokenForTesting(tokenB);
    final ownerBRows =
        await ProfileScreenMethods.fetchFollowersForWallet(wallet);

    expect(seen, <String?>['Bearer $tokenA', 'Bearer $tokenB']);
    expect(ownerARows.single['username'], 'owner-a-row');
    expect(ownerBRows.single['username'], 'owner-b-row');
  });
}
