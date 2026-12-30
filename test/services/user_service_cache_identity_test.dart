import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/profile_package_mutation_tracker.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Review 5 residual: a walletless account restored from the persisted user
// cache must keep its account identity, otherwise a queued follow falls back
// to the profile UUID and replays against the account-id endpoint.
const _accountUuid = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _profileUuid = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const _wallet = 'So11111111111111111111111111111111111111112';

Map<String, Object?> _entry(Map<String, Object?> extra) => {
      'id': _profileUuid,
      'name': 'City Museum',
      'username': 'citymuseum',
      'bio': '',
      'followersCount': 0,
      'followingCount': 0,
      'postsCount': 0,
      'isFollowing': false,
      'coverImageUrl': null,
      'cachedAt': DateTime.now().millisecondsSinceEpoch,
      ...extra,
    };

/// Seeds the persisted user cache the way the app writes it: through the
/// owner-bound [AccountCacheStore] envelope. A raw `user_cache_v1` value has no
/// trustworthy owner, so the store deliberately purges it instead of hydrating it.
Future<void> _seedUserCache(Map<String, Object?> entries) async {
  SharedPreferences.setMockInitialValues({});
  await AccountCacheStore.write(
    'user_cache_v1',
    entries,
    account: AccountCacheStore.owner,
    generation: AccountCacheStore.generation,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(UserService.clearCache);

  test('a cached walletless account keeps its userId and follows by it',
      () async {
    await _seedUserCache({
      _profileUuid: _entry({'userId': _accountUuid, 'allowsMessages': false}),
    });
    await UserService.initialize();
    final user = UserService.getCachedUser(_profileUuid);
    expect(user, isNotNull);
    expect(user!.userId, _accountUuid);
    expect(user.followTargetId, _accountUuid);
    expect(user.allowsMessages, isFalse);
    expect(user.supportsMessaging, isFalse);
  });

  test('a cached wallet is restored only when it is wallet-shaped', () async {
    await _seedUserCache({
      _profileUuid: _entry({'walletAddress': _wallet}),
      'other': _entry({'id': 'other', 'walletAddress': 'not a wallet'}),
    });
    await UserService.initialize();
    expect(UserService.getCachedUser(_profileUuid)!.messagingWallet, _wallet);
    expect(UserService.getCachedUser('other')!.walletAddress, isNull);
  });

  test('an unowned raw user cache is purged and never hydrated', () async {
    SharedPreferences.setMockInitialValues({
      'user_cache_v1': jsonEncode({
        _profileUuid: _entry({'userId': _accountUuid}),
      }),
    });
    await UserService.initialize();
    expect(UserService.getCachedUser(_profileUuid), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('user_cache_v1'), isFalse);
  });

  test('entries cached before this change still load (legacy defaults)',
      () async {
    await _seedUserCache({_profileUuid: _entry({})});
    await UserService.initialize();
    final user = UserService.getCachedUser(_profileUuid)!;
    expect(user.userId, isNull);
    expect(user.allowsMessages, isTrue);
    expect(user.followTargetId, isNull, reason: 'a UUID id is never a wallet');
  });

  User accountUser(
          {String? userId,
          String? profileId = _profileUuid,
          String? walletAddress,
          bool? allowsMessages,
          String name = 'City Museum',
          int followers = 3,
          bool following = false}) =>
      User(
        id: _profileUuid,
        userId: userId,
        profileId: profileId,
        walletAddress: walletAddress,
        allowsMessages: allowsMessages ?? true,
        allowsMessagesSpecified: allowsMessages != null,
        name: name,
        username: 'citymuseum',
        bio: '',
        followersCount: followers,
        followingCount: 0,
        postsCount: 0,
        isFollowing: following,
        isVerified: false,
        joinedDate: 'Joined recently',
      );

  test('a cold username lookup keeps profile, account and wallet ids',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    BackendApiService().setHttpClient(MockClient((request) async {
      const profile = {
        'id': _profileUuid,
        'profileId': _profileUuid,
        'userId': _accountUuid,
        'walletAddress': _wallet,
        'username': 'citymuseum',
        'displayName': 'City Museum',
      };
      if (request.url.path == '/api/search') {
        return http.Response(
          jsonEncode({
            'success': true,
            'results': {
              'profiles': [profile],
            },
          }),
          200,
        );
      }
      // The found profile is then read whole, by its own id.
      expect(request.url.path, '/api/profiles/$_profileUuid');
      return http.Response(jsonEncode({'success': true, 'data': profile}), 200);
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    final user = await UserService.getUserByUsername(
      'citymuseum',
      includeAchievements: false,
      includeFollowState: false,
    );

    expect(user?.profileId, _profileUuid);
    expect(user?.userId, _accountUuid);
    expect(user?.walletAddress, _wallet);
    final cached = UserService.getCachedUser(_wallet);
    expect(cached?.profileId, _profileUuid);
    expect(cached?.userId, _accountUuid);
    expect(cached?.walletAddress, _wallet);
    await UserService.persistCacheForTesting();
    UserService.clearMemoryCacheForTesting();
    await UserService.initialize();
    final restored = UserService.getCachedUser(_wallet);
    expect(restored?.profileId, _profileUuid);
    expect(restored?.userId, _accountUuid);
    expect(restored?.walletAddress, _wallet);
  });

  test('a media update during profile loading keeps the profile UUID',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    final requestStarted = Completer<void>();
    final response = Completer<http.Response>();
    BackendApiService().setHttpClient(MockClient((request) async {
      expect(request.url.path, '/api/profiles/$_profileUuid');
      requestStarted.complete();
      return response.future;
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    final loading = UserService.getUserById(
      _profileUuid,
      forceRefresh: true,
      includeAchievements: false,
      includeFollowState: false,
    );
    await requestStarted.future.timeout(const Duration(seconds: 1));
    UserService.setUsersInCacheAuthoritative(
      [
        accountUser(
          userId: _accountUuid,
          profileId: _profileUuid,
          walletAddress: _wallet,
        ).copyWith(
          profileImageUrl: 'https://example.test/new-avatar.png',
          coverImageUrl: 'https://example.test/new-cover.png',
        ),
      ],
      sessionEpoch: BackendApiService().authSessionEpoch,
    );
    response.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'id': _profileUuid,
          'profileId': _profileUuid,
          'userId': _accountUuid,
          'walletAddress': _wallet,
          'username': 'citymuseum',
          'displayName': 'City Museum',
          'avatar': 'https://example.test/old-avatar.png',
          'coverImage': 'https://example.test/old-cover.png',
        },
      }),
      200,
    ));

    final user = await loading;
    expect(user?.profileId, _profileUuid);
    expect(user?.userId, _accountUuid);
    expect(user?.walletAddress, _wallet);
    expect(user?.profileImageUrl, 'https://example.test/new-avatar.png');
    expect(user?.coverImageUrl, 'https://example.test/new-cover.png');
  });

  test('an avatar cleared during profile loading stays cleared', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    UserService.setUsersInCacheAuthoritative(
      [
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl: 'https://example.test/old-avatar.png',
          coverImageUrl: 'https://example.test/old-cover.png',
        ),
      ],
      sessionEpoch: BackendApiService().authSessionEpoch,
    );
    final requestStarted = Completer<void>();
    final response = Completer<http.Response>();
    BackendApiService().setHttpClient(MockClient((request) async {
      requestStarted.complete();
      return response.future;
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    final loading = UserService.getUserById(
      _profileUuid,
      forceRefresh: true,
      includeAchievements: false,
      includeFollowState: false,
    );
    await requestStarted.future.timeout(const Duration(seconds: 1));
    UserService.setUsersInCacheAuthoritative(
      [
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          clearProfileImageUrl: true,
          coverImageUrl: 'https://example.test/current-cover.png',
        ),
      ],
      sessionEpoch: BackendApiService().authSessionEpoch,
    );
    response.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'id': _profileUuid,
          'profileId': _profileUuid,
          'userId': _accountUuid,
          'walletAddress': _wallet,
          'username': 'citymuseum',
          'displayName': 'City Museum',
          'avatar': 'https://example.test/old-avatar.png',
          'coverImage': 'https://example.test/old-cover.png',
        },
      }),
      200,
    ));

    final user = await loading;
    final cached = UserService.getCachedUser(_wallet)!;
    expect(user?.profileId, _profileUuid);
    expect(user?.userId, _accountUuid);
    expect(user?.walletAddress, _wallet);
    expect(user?.profileImageUrl, isNull);
    expect(user?.coverImageUrl, 'https://example.test/current-cover.png');
    expect(cached.profileImageUrl, isNull);
    expect(cached.coverImageUrl, 'https://example.test/current-cover.png');
  });

  test('a cover cleared during profile loading stays cleared', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    UserService.setUsersInCacheAuthoritative(
      [
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl: 'https://example.test/old-avatar.png',
          coverImageUrl: 'https://example.test/old-cover.png',
        ),
      ],
      sessionEpoch: BackendApiService().authSessionEpoch,
    );
    final requestStarted = Completer<void>();
    final response = Completer<http.Response>();
    BackendApiService().setHttpClient(MockClient((request) async {
      requestStarted.complete();
      return response.future;
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    final loading = UserService.getUserById(
      _profileUuid,
      forceRefresh: true,
      includeAchievements: false,
      includeFollowState: false,
    );
    await requestStarted.future.timeout(const Duration(seconds: 1));
    UserService.setUsersInCacheAuthoritative(
      [
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl: 'https://example.test/current-avatar.png',
          clearCoverImageUrl: true,
        ),
      ],
      sessionEpoch: BackendApiService().authSessionEpoch,
    );
    response.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'id': _profileUuid,
          'profileId': _profileUuid,
          'userId': _accountUuid,
          'walletAddress': _wallet,
          'username': 'citymuseum',
          'displayName': 'City Museum',
          'avatar': 'https://example.test/old-avatar.png',
          'coverImage': 'https://example.test/old-cover.png',
        },
      }),
      200,
    ));

    final user = await loading;
    final cached = UserService.getCachedUser(_wallet)!;
    expect(user?.profileId, _profileUuid);
    expect(user?.userId, _accountUuid);
    expect(user?.walletAddress, _wallet);
    expect(user?.profileImageUrl, 'https://example.test/current-avatar.png');
    expect(user?.coverImageUrl, isNull);
    expect(cached.profileImageUrl, 'https://example.test/current-avatar.png');
    expect(cached.coverImageUrl, isNull);
  });

  // Review thread 1: partial copies must not erase account identity.
  test(
      'a partial cache write keeps the cached account identity and messaging preference',
      () async {
    SharedPreferences.setMockInitialValues({});
    await UserService.initialize();
    UserService.setUsersInCacheAuthoritative([
      accountUser(
          userId: _accountUuid, walletAddress: _wallet, allowsMessages: false)
    ], sessionEpoch: BackendApiService().authSessionEpoch);
    // A profile-package patch rebuilds the user without identity fields.
    UserService.setUsersInCache([accountUser(name: 'City Museum (renamed)')],
        sessionEpoch: BackendApiService().authSessionEpoch);
    UserService.setUsersInCacheAuthoritative(
        [accountUser(name: 'City Museum (again)')],
        sessionEpoch: BackendApiService().authSessionEpoch);
    final cached = UserService.getCachedUser(_profileUuid)!;
    expect(cached.name, 'City Museum (again)');
    expect(cached.profileId, _profileUuid);
    expect(cached.userId, _accountUuid);
    expect(cached.walletAddress, _wallet);
    expect(cached.allowsMessages, isFalse);
    expect(cached.followTargetId, _accountUuid);
  });

  test('the profile package round-trips account identity', () {
    final package = ProfileCriticalPackage.fromJson({
      'user': {
        'id': _profileUuid,
        'profileId': _profileUuid,
        'name': 'City Museum',
        'username': 'citymuseum',
        'userId': _accountUuid,
        'walletAddress': _wallet,
        'allowsMessages': false,
      },
      'fetchedAt': DateTime.now().toIso8601String(),
    });
    expect(package.user.userId, _accountUuid);
    expect(package.user.profileId, _profileUuid);
    expect(package.user.walletAddress, _wallet);
    expect(package.user.allowsMessages, isFalse);
    final again = ProfileCriticalPackage.fromJson(package.toJson());
    expect(again.user.userId, _accountUuid);
    expect(again.user.profileId, _profileUuid);
    expect(again.user.allowsMessages, isFalse);
  });

  test('batch-first profile results retain all explicit share identities',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    BackendApiService().setHttpClient(MockClient((request) async {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': [
            {
              'profileId': _profileUuid,
              'userId': _accountUuid,
              'walletAddress': _wallet,
              'username': 'citymuseum',
              'displayName': 'City Museum',
            },
          ],
        }),
        200,
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    final users = await UserService.getUsersByWallets(
      <String>[_wallet],
      forceRefresh: true,
    );

    expect(users, hasLength(1));
    expect(users.single.profileId, _profileUuid);
    expect(users.single.userId, _accountUuid);
    expect(users.single.walletAddress, _wallet);
    final cached = UserService.getCachedUser(_wallet)!;
    expect(cached.profileId, _profileUuid);
    expect(cached.userId, _accountUuid);
    expect(cached.walletAddress, _wallet);
  });

  test('the default small batch path retains explicit share identities',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    BackendApiService().setHttpClient(MockClient((request) async {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': [
            {
              'profileId': _profileUuid,
              'userId': _accountUuid,
              'walletAddress': _wallet,
              'username': 'citymuseum',
              'displayName': 'City Museum',
            },
          ],
        }),
        200,
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    final users = await UserService.getUsersByWallets([_wallet]);

    expect(users.single.profileId, _profileUuid);
    expect(users.single.userId, _accountUuid);
    expect(users.single.walletAddress, _wallet);
    final cached = UserService.getCachedUser(_wallet)!;
    expect(cached.profileId, _profileUuid);
    expect(cached.userId, _accountUuid);
    expect(cached.walletAddress, _wallet);
  });

  test('partial identity and message fields merge independently', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    UserService.setUsersInCacheAuthoritative([
      accountUser(
        userId: null,
        profileId: null,
        walletAddress: _wallet,
        allowsMessages: false,
      ).copyWith(id: _wallet),
    ], sessionEpoch: BackendApiService().authSessionEpoch);

    UserService.setUsersInCache([
      User(
        id: _wallet,
        userId: _accountUuid,
        profileId: _profileUuid,
        walletAddress: _wallet,
        allowsMessages: false,
        allowsMessagesSpecified: true,
        name: 'Richer result',
        username: 'citymuseum',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      ),
    ], sessionEpoch: BackendApiService().authSessionEpoch);
    var cached = UserService.getCachedUser(_wallet)!;
    var returned = (await UserService.getUsersByWallets([_wallet])).single;
    expect(cached.profileId, _profileUuid);
    expect(cached.userId, _accountUuid);
    expect(cached.allowsMessages, isFalse);
    expect(returned.profileId, _profileUuid);
    expect(returned.userId, _accountUuid);

    UserService.setUsersInCache([
      User(
        id: _wallet,
        name: 'Name only',
        username: 'citymuseum',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      ),
    ], sessionEpoch: BackendApiService().authSessionEpoch);
    cached = UserService.getCachedUser(_wallet)!;
    returned = (await UserService.getUsersByWallets([_wallet])).single;
    expect(cached.name, 'Name only');
    expect(cached.profileId, _profileUuid);
    expect(cached.userId, _accountUuid);
    expect(cached.walletAddress, _wallet);
    expect(cached.allowsMessages, isFalse);
    expect(returned.profileId, _profileUuid);
    expect(returned.userId, _accountUuid);
    expect(returned.walletAddress, _wallet);
    expect(returned.allowsMessages, isFalse);
  });

  test('batch refresh preserves an opt-out until the API states true',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    UserService.setUsersInCacheAuthoritative([
      accountUser(
        userId: _accountUuid,
        walletAddress: _wallet,
        allowsMessages: false,
      ).copyWith(id: _wallet),
    ], sessionEpoch: BackendApiService().authSessionEpoch);
    Map<String, dynamic> profile = {
      'profileId': _profileUuid,
      'userId': _accountUuid,
      'walletAddress': _wallet,
      'username': 'citymuseum',
    };
    BackendApiService().setHttpClient(MockClient((request) async {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': [profile]
        }),
        200,
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    Future<User> refresh() async =>
        (await UserService.getUsersByWallets([_wallet], forceRefresh: true))
            .single;

    var user = await refresh();
    expect(user.allowsMessages, isFalse,
        reason: 'an absent field retains the cached opt-out');
    expect(user.supportsMessaging, isFalse);

    profile = {
      ...profile,
      'preferences': {'allowMessages': false}
    };
    user = await refresh();
    expect(user.allowsMessages, isFalse,
        reason: 'an explicit false remains an opt-out');

    profile = {
      ...profile,
      'preferences': {'allowMessages': true}
    };
    user = await refresh();
    expect(user.allowsMessages, isTrue,
        reason: 'only the explicit true restores Message eligibility');
    expect(user.supportsMessaging, isTrue);
    expect(UserService.getCachedUser(_wallet)?.allowsMessages, isTrue);
  });

  for (final clearAvatar in [true, false]) {
    test(
        'a batch response cannot restore a ${clearAvatar ? 'cleared avatar' : 'cleared cover'}',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await UserService.initialize();
      UserService.setUsersInCacheAuthoritative([
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl: 'https://example.test/old-avatar.png',
          coverImageUrl: 'https://example.test/old-cover.png',
        ),
      ], sessionEpoch: BackendApiService().authSessionEpoch);
      final requestStarted = Completer<void>();
      final response = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((request) async {
        requestStarted.complete();
        return response.future;
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));

      final loading = UserService.getUsersByWallets(
        [_wallet],
        forceRefresh: true,
      );
      await requestStarted.future.timeout(const Duration(seconds: 1));
      UserService.setUsersInCacheAuthoritative([
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl:
              clearAvatar ? null : 'https://example.test/current-avatar.png',
          coverImageUrl:
              clearAvatar ? 'https://example.test/current-cover.png' : null,
          clearProfileImageUrl: clearAvatar,
          clearCoverImageUrl: !clearAvatar,
        ),
      ], sessionEpoch: BackendApiService().authSessionEpoch);
      response.complete(http.Response(
        jsonEncode({
          'success': true,
          'data': [
            {
              'profileId': _profileUuid,
              'userId': _accountUuid,
              'walletAddress': _wallet,
              'username': 'citymuseum',
              'avatar': 'https://example.test/old-avatar.png',
              'coverImage': 'https://example.test/old-cover.png',
            },
          ],
        }),
        200,
      ));

      final result = (await loading).single;
      final cached = UserService.getCachedUser(_wallet)!;
      expect(result.profileImageUrl,
          clearAvatar ? isNull : 'https://example.test/current-avatar.png');
      expect(result.coverImageUrl,
          clearAvatar ? 'https://example.test/current-cover.png' : isNull);
      expect(cached.profileImageUrl,
          clearAvatar ? isNull : 'https://example.test/current-avatar.png');
      expect(cached.coverImageUrl,
          clearAvatar ? 'https://example.test/current-cover.png' : isNull);
    });
  }

  for (final clearAvatar in [true, false]) {
    test(
        'a default mixed batch returns current cached ${clearAvatar ? 'avatar' : 'cover'} after waiting',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      UserService.clearMemoryCacheForTesting();
      await UserService.initialize();
      const missingWallet = 'So22222222222222222222222222222222222222223';
      UserService.setUsersInCacheAuthoritative([
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl: 'https://example.test/old-avatar.png',
          coverImageUrl: 'https://example.test/old-cover.png',
        ),
      ], sessionEpoch: BackendApiService().authSessionEpoch);
      final batchStarted = Completer<void>();
      final batchResponse = Completer<http.Response>();
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/profiles/batch') {
          batchStarted.complete();
          return batchResponse.future;
        }
        return http.Response('{"success":true,"data":[]}', 200);
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));

      final loading = UserService.getUsersByWallets([_wallet, missingWallet]);
      await batchStarted.future.timeout(const Duration(seconds: 1));
      UserService.setUsersInCacheAuthoritative([
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl:
              clearAvatar ? null : 'https://example.test/current-avatar.png',
          coverImageUrl:
              clearAvatar ? 'https://example.test/current-cover.png' : null,
          clearProfileImageUrl: clearAvatar,
          clearCoverImageUrl: !clearAvatar,
        ),
      ], sessionEpoch: BackendApiService().authSessionEpoch);
      batchResponse.complete(http.Response(
        jsonEncode({
          'success': true,
          'data': [
            {
              'walletAddress': missingWallet,
              'username': 'missingmember',
            },
          ],
        }),
        200,
      ));

      final users = await loading;
      final current = users.firstWhere((user) => user.id == _wallet);
      final cached = UserService.getCachedUser(_wallet)!;
      expect(current.profileImageUrl,
          clearAvatar ? isNull : 'https://example.test/current-avatar.png');
      expect(current.coverImageUrl,
          clearAvatar ? 'https://example.test/current-cover.png' : isNull);
      expect(cached.profileImageUrl,
          clearAvatar ? isNull : 'https://example.test/current-avatar.png');
      expect(cached.coverImageUrl,
          clearAvatar ? 'https://example.test/current-cover.png' : isNull);
    });
  }

  for (final clearAvatar in [true, false]) {
    test(
        'a package rejected after a ${clearAvatar ? 'avatar' : 'cover'} change does not restore media',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      UserService.clearMemoryCacheForTesting();
      ProfilePackageService.clearMemoryCacheForTesting();
      await UserService.initialize();
      final statsStarted = Completer<void>();
      final statsResponse = Completer<http.Response>();
      var profileRequests = 0;
      var statsRequests = 0;
      var avatar = 'https://example.test/old-avatar.png';
      var cover = 'https://example.test/old-cover.png';
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/profiles/$_wallet') {
          profileRequests++;
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'id': _profileUuid,
                'profileId': _profileUuid,
                'userId': _accountUuid,
                'walletAddress': _wallet,
                'username': 'citymuseum',
                'displayName': 'City Museum',
                'avatar': avatar,
                'coverImage': cover,
              },
            }),
            200,
          );
        }
        if (request.url.path.startsWith('/api/stats/user/')) {
          statsRequests++;
          if (statsRequests == 1) {
            statsStarted.complete();
            return statsResponse.future;
          }
          return http.Response(
            '{"success":true,"data":{"counters":{}}}',
            200,
          );
        }
        if (request.url.path.contains('achievement')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'definitions': [],
              'progress': [],
              'unlocked': [],
            }),
            200,
          );
        }
        return http.Response('{"success":true,"data":{}}', 200);
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));

      final loading = ProfilePackageService.loadPublicProfileCriticalOutcome(
        _wallet,
        forceRefresh: true,
        includeFollowState: false,
      );
      await statsStarted.future.timeout(const Duration(seconds: 1));
      final joined = ProfilePackageService.loadPublicProfileCriticalOutcome(
        _wallet,
        forceRefresh: true,
        includeFollowState: false,
      );
      await Future<void>.delayed(Duration.zero);
      expect(profileRequests, 1);
      expect(UserService.getCachedUser(_wallet)?.coverImageUrl,
          'https://example.test/old-cover.png');
      UserService.setUsersInCacheAuthoritative([
        accountUser(userId: _accountUuid, walletAddress: _wallet).copyWith(
          id: _wallet,
          profileImageUrl:
              clearAvatar ? null : 'https://example.test/current-avatar.png',
          coverImageUrl:
              clearAvatar ? 'https://example.test/current-cover.png' : null,
          clearProfileImageUrl: clearAvatar,
          clearCoverImageUrl: !clearAvatar,
        ),
      ], sessionEpoch: BackendApiService().authSessionEpoch);
      ProfilePackageMutationTracker.profileMediaChanged(_wallet);
      avatar = clearAvatar ? '' : 'https://example.test/current-avatar.png';
      cover = clearAvatar ? 'https://example.test/current-cover.png' : '';
      statsResponse.complete(http.Response(
        '{"success":true,"data":{"counters":{}}}',
        200,
      ));

      final outcomes = await Future.wait([loading, joined]);
      expect(outcomes, everyElement(ProfilePackageService.overtaken));
      expect(profileRequests, 1);
      // One load asks for the public counters and for the artwork counters.
      expect(statsRequests, 2);
      final cached = UserService.getCachedUser(_wallet)!;
      expect(cached.profileImageUrl,
          clearAvatar ? isNull : 'https://example.test/current-avatar.png');
      expect(cached.coverImageUrl,
          clearAvatar ? 'https://example.test/current-cover.png' : isNull);

      final retry =
          await ProfilePackageService.loadPublicProfileCriticalOutcome(
        _wallet,
        forceRefresh: true,
        includeFollowState: false,
      );
      expect(retry.valueOrNull?.user.profileImageUrl,
          clearAvatar ? isNull : 'https://example.test/current-avatar.png');
      expect(retry.valueOrNull?.user.coverImageUrl,
          clearAvatar ? 'https://example.test/current-cover.png' : isNull);
      expect(profileRequests, 2);
      expect(statsRequests, 4);
    });
  }

  test('an incomplete cached username is refreshed before returning', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await UserService.initialize();
    UserService.setUsersInCacheAuthoritative(
      [accountUser(profileId: null, userId: null)],
      sessionEpoch: BackendApiService().authSessionEpoch,
    );
    var searches = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      const profile = {
        'profileId': _profileUuid,
        'userId': _accountUuid,
        'walletAddress': _wallet,
        'username': 'citymuseum',
        'displayName': 'City Museum',
      };
      if (request.url.path == '/api/search') {
        searches++;
        return http.Response(
          jsonEncode({
            'success': true,
            'results': {
              'profiles': [profile],
            },
          }),
          200,
        );
      }
      expect(request.url.path, '/api/profiles/$_profileUuid');
      return http.Response(jsonEncode({'success': true, 'data': profile}), 200);
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));

    final user = await UserService.getUserByUsername(
      'citymuseum',
      includeAchievements: false,
      includeFollowState: false,
    );

    expect(searches, 1);
    expect(user?.profileId, _profileUuid);
    expect(user?.userId, _accountUuid);
    expect(user?.walletAddress, _wallet);
  });

  // Review thread 2: account follows reconcile the shared caches like wallet follows.
  test('following by account id reconciles cached copies of that account',
      () async {
    SharedPreferences.setMockInitialValues({});
    await UserService.initialize();
    UserService.setUsersInCacheAuthoritative([
      accountUser(userId: _accountUuid, walletAddress: _wallet, followers: 3)
    ], sessionEpoch: BackendApiService().authSessionEpoch);
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/follow/account/$_accountUuid') {
        return http.Response(
            jsonEncode({
              'success': true,
              'isFollowing': true,
              'changed': true,
              'followCreated': true,
              'targetUserId': _accountUuid,
              'followersCount': 4,
            }),
            200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'success': true}), 200,
          headers: {'content-type': 'application/json'});
    }));
    try {
      final result = await UserService.setFollowStateByUserId(_accountUuid,
          shouldFollow: true);
      expect(result.isFollowing, isTrue);
      final cached = UserService.getCachedUser(_profileUuid)!;
      expect(cached.isFollowing, isTrue);
      expect(cached.followersCount, 4);
      expect(result.targetWallet, _wallet);
    } finally {
      BackendApiService().setHttpClient(createPlatformHttpClient());
    }
  });

  // Review thread (PR 394): a walletless target skipped the profile-package and
  // actor reconciliation entirely, so a cached public profile kept the old
  // follow state and the actor's following count stayed stale.
  test(
      'following a walletless account reconciles its profile package and the actor count',
      () async {
    const actorWallet = 'So22222222222222222222222222222222222222223';
    SharedPreferences.setMockInitialValues({'wallet_address': actorWallet});
    await UserService.initialize();
    final epoch = BackendApiService().authSessionEpoch;
    UserService.setUsersInCacheAuthoritative([
      accountUser(userId: _accountUuid, followers: 3),
      User(
        id: actorWallet,
        name: 'Actor',
        username: 'actor',
        bio: '',
        followersCount: 0,
        followingCount: 1,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: 'Joined recently',
      ),
    ], sessionEpoch: epoch);
    // Real shape: the package is keyed by the PROFILE uuid (User.id) while the
    // follow mutation knows the account only by User.userId.
    final targetUser = accountUser(userId: _accountUuid, followers: 3);
    expect(targetUser.id, _profileUuid);
    expect(targetUser.id, isNot(_accountUuid));
    ProfilePackageService.setCachedPackageForTesting(ProfilePackage.fromParts(
      critical: ProfileCriticalPackage(
        user: targetUser,
        achievementProgress: const [],
        achievementDefinitions: const [],
        publicStats: const <String, int>{'followers': 3},
        fetchedAt: DateTime.now(),
        isComplete: true,
      ),
    ));
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/follow/account/$_accountUuid') {
        return http.Response(
            jsonEncode({
              'success': true,
              'isFollowing': true,
              'changed': true,
              'followCreated': true,
              'targetUserId': _accountUuid,
              'followersCount': 4,
              'actorFollowingCount': 5,
            }),
            200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'success': true}), 200,
          headers: {'content-type': 'application/json'});
    }));
    try {
      final result = await UserService.setFollowStateByUserId(_accountUuid,
          shouldFollow: true);
      expect(result.isFollowing, isTrue);
      expect(result.targetWallet, isEmpty);
      final package =
          ProfilePackageService.getCachedCriticalPackage(_profileUuid)!;
      expect(package.user.isFollowing, isTrue);
      expect(package.user.followersCount, 4);
      expect(
        ProfilePackageService.getCachedCriticalPackage('username:citymuseum'),
        isNull,
      );
      expect(UserService.getCachedUser(actorWallet)!.followingCount, 5);
    } finally {
      BackendApiService().setHttpClient(createPlatformHttpClient());
      ProfilePackageService.clearMemoryCacheForTesting();
    }
  });
}
