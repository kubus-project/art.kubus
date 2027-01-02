import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    await UserService.clearCache();
  });

  test('Viewing another user profile does not fetch self-only achievements',
      () async {
    const myWallet = '4Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTU';
    const otherWallet = '6Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTV';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferenceKeys.walletAddress, myWallet);

    final requests = <http.Request>[];
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requests.add(request);

      if (request.url.path.contains('/api/profiles/')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'walletAddress': otherWallet,
              'username': 'someone',
              'displayName': 'Someone Else',
              'bio': '',
              'createdAt': '2026-05-25T00:00:00.000Z',
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (request.url.path.contains('/api/achievements/user/')) {
        // If we ever hit this in this test, it's a regression.
        return http.Response('Forbidden', 403);
      }

      return http.Response('Not found', 404);
    }));

    final user = await UserService.getUserById(otherWallet, forceRefresh: true);
    expect(user, isNotNull);
    expect(user!.joinedDate, '2026-05-25T00:00:00.000Z');

    expect(
      requests.any((r) => r.url.path.contains('/api/achievements/user/')),
      isFalse,
      reason:
          'Public profile viewing must not call self-only achievements endpoints for other wallets.',
    );
  });

  test('public profile model keeps profile id separate from account id',
      () async {
    const profileId = '10000000-0000-4000-8000-000000000010';
    const accountId = '40000000-0000-4000-8000-000000000010';
    const wallet = '0xABCDEF0123456789abcdef0123456789ABCDEF01';
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/profiles/$profileId') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'id': profileId,
              'profileId': profileId,
              'userId': accountId,
              'walletAddress': wallet,
              'username': 'walletless-author',
              'displayName': 'Walletless Author',
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response('Not found', 404);
    }));

    final user = await UserService.getUserById(
      profileId,
      forceRefresh: true,
      includeAchievements: false,
      includeFollowState: false,
    );

    expect(user?.profileId, profileId);
    expect(user?.userId, accountId);
    expect(user?.id, wallet);
    expect(user?.walletAddress, wallet);
    expect(user?.stableProfileKey, profileId);
  });

  test('blank wallet fields fall through to the stable profile id', () async {
    const profileId = '10000000-0000-4000-8000-000000000011';
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/profiles/$profileId') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'profileId': profileId,
              'userId': '40000000-0000-4000-8000-000000000011',
              'targetWallet': '',
              'walletAddress': '',
              'wallet': '',
              'displayName': 'Walletless Author',
            },
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('Not found', 404);
    }));

    final user = await UserService.getUserById(
      profileId,
      forceRefresh: true,
      includeAchievements: false,
      includeFollowState: false,
    );

    expect(user?.id, profileId);
    expect(user?.profileId, profileId);
    expect(user?.stableProfileKey, profileId);
  });

  test('Viewing own public profile without a session stays anonymous',
      () async {
    const myWallet = '4Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTU';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferenceKeys.walletAddress, myWallet);

    final requests = <http.Request>[];
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requests.add(request);

      if (request.url.path.contains('/api/profiles/')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'walletAddress': myWallet,
              'username': 'me',
              'displayName': 'Me',
              'bio': '',
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (request.url.path.contains('/api/achievements/user/')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'unlocked': <Object?>[],
            'progress': <Object?>[],
            'totalTokens': 0,
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response('Not found', 404);
    }));

    final user = await UserService.getUserById(myWallet, forceRefresh: true);
    expect(user, isNotNull);

    expect(
      requests.any((r) => r.url.path.contains('/api/achievements/user/')),
      isFalse,
      reason: 'A stored wallet alone must not authorize self-only enrichment.',
    );
  });

  test('Public profile follow state skips protected status for stale account',
      () async {
    const myWallet = '4Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTU';
    const otherWallet = '6Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTV';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferenceKeys.walletAddress, myWallet);
    await prefs.setString('following_users', jsonEncode(<String>[otherWallet]));

    final requests = <http.Request>[];
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requests.add(request);

      if (request.url.path.contains('/api/profiles/')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'walletAddress': otherWallet,
              'username': 'someone',
              'displayName': 'Someone Else',
              'bio': '',
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (request.url.path == '/api/community/follow/$otherWallet/status') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'isFollowing': false,
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response('Not found', 404);
    }));

    final user = await UserService.getUserById(otherWallet, forceRefresh: true);

    expect(user, isNotNull);
    expect(user!.isFollowing, isFalse);
    expect(
      requests.any((r) => r.url.path.endsWith('/follow/$otherWallet/status')),
      isFalse,
      reason:
          'A stale wallet without a session must not issue a protected read.',
    );
  });

  test(
      'Public profile follow state hydrates true from backend on fresh session',
      () async {
    const myWallet = '4Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTU';
    const otherWallet = '6Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTV';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferenceKeys.walletAddress, myWallet);
    BackendApiService().setAuthTokenForTesting('test-account-session');

    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.contains('/api/profiles/')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'walletAddress': otherWallet,
              'username': 'someone',
              'displayName': 'Someone Else',
              'bio': '',
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (request.url.path == '/api/community/follow/$otherWallet/status') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'isFollowing': true,
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response('Not found', 404);
    }));

    final user = await UserService.getUserById(otherWallet, forceRefresh: true);

    expect(user, isNotNull);
    expect(user!.isFollowing, isTrue);
  });

  test('Canonical profile UUID resolves to the wallet-backed app profile',
      () async {
    const profileId = '22222222-2222-4222-8222-222222222222';
    const wallet = '6Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTV';
    final requests = <http.Request>[];
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/api/profiles/$profileId') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'id': profileId,
              'profileId': profileId,
              'publicActorId': wallet,
              'walletAddress': wallet,
              'username': 'canonical_artist',
              'displayName': 'Canonical Artist',
              'bio': 'Public profile',
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response('Not found', 404);
    }));

    final user = await UserService.getUserById(
      profileId,
      forceRefresh: true,
      includeAchievements: false,
    );

    expect(user, isNotNull);
    expect(user!.id, wallet);
    expect(user.name, 'Canonical Artist');
    expect(
      requests
          .where((request) => request.url.path.startsWith('/api/profiles/')),
      hasLength(1),
    );
  });

  test('single public profile parsing drops an unverified profile ID',
      () async {
    const profileId = '22222222-2222-4222-8222-222222222223';
    const accountId = '33333333-3333-4333-8333-333333333334';
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/profiles/$profileId') {
        return http.Response('Not found', 404);
      }
      return http.Response(
        jsonEncode(<String, Object?>{
          'data': <String, Object?>{
            'id': profileId,
            'profileId': 'not-an-account-uuid',
            'userId': accountId,
            'username': 'verified_profile',
          },
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    final user = await UserService.getUserById(
      profileId,
      forceRefresh: true,
      includeAchievements: false,
    );

    expect(user, isNotNull);
    expect(user!.profileId, isNull);
    expect(user.userId, accountId);
  });
}
