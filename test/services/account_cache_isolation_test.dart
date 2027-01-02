import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Exercise storage failures at the real preferences platform boundary.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

const accountA = '11111111-1111-4111-8111-111111111111';
const accountB = '22222222-2222-4222-8222-222222222222';
const _secure = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

String token(String account) => 'e30.${base64Url.encode(utf8.encode(jsonEncode({
          'id': account,
          'exp': DateTime.now()
                  .add(const Duration(hours: 1))
                  .millisecondsSinceEpoch ~/
              1000,
        }))).replaceAll('=', '')}.synthetic';

class _Wallet implements WalletProvider {
  int disconnectCalls = 0;

  @override
  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) async {
    disconnectCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FaultStore extends InMemorySharedPreferencesStore {
  _FaultStore({Map<String, Object> initial = const <String, Object>{}})
      : super.withData(initial);
  bool failRead = false;
  bool failWrite = false;
  bool failRemove = false;
  bool holdWrite = false;
  bool holdIdentityRemove = false;
  bool holdSignOutRemove = false;
  final entered = Completer<void>();
  final release = Completer<void>();
  final identityRemoveEntered = Completer<void>();
  final releaseIdentityRemove = Completer<void>();
  final signOutRemoveEntered = Completer<void>();
  final releaseSignOutRemove = Completer<void>();

  @override
  Future<Map<String, Object>> getAll() async {
    if (failRead) throw StateError('synthetic unavailable read');
    return super.getAll();
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key.contains('account_cache_v1.')) {
      if (failWrite) throw StateError('synthetic unavailable write');
      if (holdWrite) {
        holdWrite = false;
        entered.complete();
        await release.future;
      }
    }
    return super.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    // Only a sign-out removes this one: the records purge leaves it alone.
    if (holdSignOutRemove && key == 'flutter.last_inactive_ts') {
      holdSignOutRemove = false;
      signOutRemoveEntered.complete();
      await releaseSignOutRemove.future;
    }
    if (holdIdentityRemove && key == 'flutter.blocked_wallets_v1') {
      holdIdentityRemove = false;
      identityRemoveEntered.complete();
      await releaseIdentityRemove.future;
    }
    if (failRemove && key.contains('account_cache_v1.')) {
      throw StateError('synthetic unavailable deletion');
    }
    return super.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService backend;
  final push = PushNotificationService();

  setUp(() async {
    backend = BackendApiService();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountCacheStore.resetForTesting();
    backend.setAuthTokenForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secure, (_) async => null);
  });

  tearDown(() async {
    await AccountCacheStore.resetForTesting();
    backend.setAuthTokenForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secure, null);
  });

  test('A logout B and fresh providers cannot restore A profile or history',
      () async {
    backend.setAuthTokenForTesting(token(accountA));
    final cache = CacheProvider();
    addTearDown(cache.dispose);
    await cache
        .mergeProfiles(displayNames: {'synthetic-wallet': 'Synthetic A'});
    await cache
        .mergeProfiles(avatars: {'synthetic-wallet': '/synthetic-a.png'});
    UserService.setUsersInCache([
      const User(
          id: 'synthetic-person',
          name: 'Synthetic A',
          username: 'a',
          bio: '',
          followersCount: 0,
          followingCount: 0,
          postsCount: 0,
          isFollowing: false,
          isVerified: false,
          isArtist: false,
          joinedDate: '')
    ]);
    await push.storeInAppNotificationForTesting(
      type: 'comment',
      payload: <String, dynamic>{'commentPreview': 'Synthetic comment'},
    );
    final storedNotification = (await push.getInAppNotifications()).single;
    expect(storedNotification['source'], 'local_notification');
    expect(storedNotification['type'], 'comment');
    expect(storedNotification['payload'],
        <String, dynamic>{'commentPreview': 'Synthetic comment'});
    expect(storedNotification, isNot(contains('title')));
    expect(storedNotification, isNot(contains('body')));
    expect(UserService.getCachedUser('synthetic-person'), isNotNull);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('username', 'Synthetic A');
    await prefs.setString('user_profile', 'Synthetic A profile');

    await SettingsService.logout(
        walletProvider: _Wallet(), backendApi: backend);
    expect(cache.getDisplayName('synthetic-wallet'), isNull);
    expect(cache.getAvatar('synthetic-wallet'), isNull);
    expect(UserService.getCachedUser('synthetic-person'), isNull);
    expect(await push.getInAppNotifications(), isEmpty);
    expect(prefs.getString('username'), isNull);
    expect(prefs.getString('user_profile'), isNull);
    backend.setAuthTokenForTesting(token(accountB));
    final restartedCache = CacheProvider();
    addTearDown(restartedCache.dispose);
    await restartedCache.initialize();
    await UserService.initialize();
    expect(restartedCache.getAvatar('synthetic-wallet'), isNull);
    expect(restartedCache.getDisplayName('synthetic-wallet'), isNull);
    expect(UserService.getCachedUser('synthetic-person'), isNull);
    expect(await push.getInAppNotifications(), isEmpty);
    for (final key in prefs
        .getKeys()
        .where((key) => key.startsWith('account_cache_v1.'))) {
      final record = jsonDecode(prefs.getString(key)!);
      expect(record['owner'], accountB);
      expect(record['data'], isEmpty);
    }
  });

  test(
      'fresh instance restores same account but rejects different account without logout',
      () async {
    await backend.setAuthToken(token(accountA));
    final cache = CacheProvider();
    addTearDown(cache.dispose);
    await cache.mergeProfiles(displayNames: {'person': 'Synthetic A'});
    final restarted = CacheProvider();
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.getDisplayName('person'), 'Synthetic A');
    await backend.setAuthToken(token(accountB));
    expect(cache.getDisplayName('person'), isNull);
    final next = CacheProvider();
    addTearDown(next.dispose);
    await next.initialize();
    expect(next.getDisplayName('person'), isNull);
  });

  test('account takeover waits for the prior identity purge before caching B',
      () async {
    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!store.releaseIdentityRemove.isCompleted) {
        store.releaseIdentityRemove.complete();
      }
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    await backend.setAuthToken(token(accountA));
    await AccountIdentity.adoptLegacyRecords(accountA);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('artwork_view_history_v1.$accountA', 'history-a');
    await prefs.setString(
        'artwork_view_history_v1.guest.local', 'history-guest');
    // The purge only removes keys that exist: the held one must be there.
    await prefs.setString(AccountIdentity.blockedWalletsKey, '[]');
    store.holdIdentityRemove = true;
    final switching = backend.setAuthToken(token(accountB));
    await store.identityRemoveEntered.future
        .timeout(const Duration(seconds: 1));

    expect(backend.authAccountKey, isEmpty,
        reason: 'a direct switch ends A in the same call stack');
    expect(AccountIdentity.accountKey, isEmpty);
    store.releaseIdentityRemove.complete();
    await switching;

    expect(backend.authAccountKey, accountB);
    await prefs.reload();
    expect(prefs.getString('artwork_view_history_v1.$accountA'), isNull);
    expect(prefs.getString('artwork_view_history_v1.guest.local'), isNull);
    await prefs.setString(AccountIdentity.viewHistoryKey, 'history-b');
    await prefs.reload();
    expect(prefs.getString(AccountIdentity.viewHistoryKey), 'history-b');
    await AccountCacheStore.write(
      'user_cache_v1',
      <String, String>{'profile': 'account B'},
      account: accountB,
      generation: AccountCacheStore.generation,
    );
    expect(await AccountCacheStore.read('user_cache_v1'),
        <String, String>{'profile': 'account B'});
  });

  test('a direct switch times out without installing B after a late purge',
      () async {
    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!store.releaseIdentityRemove.isCompleted) {
        store.releaseIdentityRemove.complete();
      }
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    await backend.setAuthToken(token(accountA));
    // The clean-up of unowned old records removes the same key.
    await AccountIdentity.adoptLegacyRecords(accountA);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AccountIdentity.blockedWalletsKey, '[]');
    store.holdIdentityRemove = true;
    final switching = backend.setAuthToken(token(accountB));
    final rejected = expectLater(switching, throwsA(isA<TimeoutException>()));
    await store.identityRemoveEntered.future.timeout(
      const Duration(seconds: 1),
    );
    final cleanup = AccountIdentity.waitForPendingCleanup();

    expect(backend.authAccountKey, isEmpty);
    await Future<void>.delayed(const Duration(seconds: 15));
    await rejected;
    expect(backend.authAccountKey, isEmpty);

    store.releaseIdentityRemove.complete();
    await cleanup;
    expect(backend.authAccountKey, isEmpty,
        reason: 'the timed-out commit cannot install after its purge finishes');
    await backend.setAuthToken(token(accountB));
    expect(backend.authAccountKey, accountB);
  });

  test('startup resumes an interrupted purge before B profile hydration',
      () async {
    AccountIdentity.resetForTesting();
    await AccountCacheStore.resetForTesting();
    final secure = <String, String>{'jwt_token': token(accountB)};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secure, (call) async {
      final arguments = (call.arguments as Map?) ?? const <Object?, Object?>{};
      final key = arguments['key'] as String;
      if (call.method == 'read') return secure[key];
      if (call.method == 'write') {
        secure[key] = arguments['value'] as String;
        return null;
      }
      if (call.method == 'delete') {
        secure.remove(key);
        return null;
      }
      throw StateError('Unexpected secure-storage operation');
    });

    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore(
      initial: <String, Object>{
        'flutter.blocked_wallets_v1': '[]',
        'flutter.private_profile': true,
        'flutter.allow_messages': false,
        'flutter.show_activity_status': false,
        'flutter.show_achievements': false,
        'flutter.showAchievements': false,
        'flutter.share_last_visited_location': true,
        'flutter.show_collection': false,
        'flutter.account_cache_purge_pending_v1': true,
        'flutter.auth_credentials_revoked_v1': false,
      },
    )..holdIdentityRemove = true;
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!store.releaseIdentityRemove.isCompleted) {
        store.releaseIdentityRemove.complete();
      }
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });
    backend.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: false),
    );
    final profile = ProfileProvider();
    addTearDown(profile.dispose);

    final startup = backend.loadAuthToken();
    await store.identityRemoveEntered.future.timeout(
      const Duration(seconds: 1),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(backend.authAccountKey, isEmpty);
    expect(prefs.getBool('private_profile'), isTrue);
    final pendingPreferences = await profile.cachedPreferencesForTesting();
    expect(pendingPreferences.isPrivate, isFalse);
    expect(pendingPreferences.allowMessages, isTrue);
    expect(pendingPreferences.showActivityStatus, isTrue);
    expect(pendingPreferences.showAchievements, isTrue);
    expect(pendingPreferences.shareLastVisitedLocation, isFalse);
    expect(pendingPreferences.showCollection, isTrue);

    store.releaseIdentityRemove.complete();
    await startup;
    expect(backend.authAccountKey, accountB);
    expect(AccountCacheStore.hasPendingPurge(prefs), isFalse);

    final profileRequestStarted = Completer<void>();
    final profileResponse = Completer<http.Response>();
    backend.setHttpClient(MockClient((request) async {
      profileRequestStarted.complete();
      return profileResponse.future;
    }));
    final profileLoading = profile.initialize();
    await profileRequestStarted.future.timeout(const Duration(seconds: 1));
    expect(profile.preferences.isPrivate, isFalse);
    expect(profile.preferences.allowMessages, isTrue);
    expect(profile.preferences.showActivityStatus, isTrue);
    expect(profile.preferences.showAchievements, isTrue);
    expect(profile.preferences.shareLastVisitedLocation, isFalse);
    expect(profile.preferences.showCollection, isTrue);
    profileResponse.complete(http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'id': accountB,
          'userId': accountB,
          'username': 'person-b',
          'displayName': 'Person B',
        },
      }),
      200,
    ));
    await profileLoading;

    await AccountCacheStore.write(
      'user_cache_v1',
      <String, String>{'profile': 'B'},
      account: accountB,
      generation: AccountCacheStore.generation,
    );
    expect(await AccountCacheStore.read('user_cache_v1'),
        <String, String>{'profile': 'B'});
  });

  test('a direct cold email sign-in waits for interrupted records cleanup',
      () async {
    AccountIdentity.resetForTesting();
    await AccountCacheStore.resetForTesting();
    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore(
      initial: <String, Object>{
        'flutter.account_cache_purge_pending_v1': true,
        'flutter.private_profile': true,
        // The purge only removes keys that exist: the held one must be there,
        // or the hold catches the legacy clean-up after B is installed.
        'flutter.blocked_wallets_v1': '[]',
      },
    )..holdIdentityRemove = true;
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    backend.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: false),
    );
    backend.setAuthTokenForTesting(null);
    addTearDown(() {
      if (!store.releaseIdentityRemove.isCompleted) {
        store.releaseIdentityRemove.complete();
      }
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    final bToken = token(accountB);
    backend.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/auth/login/email') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'token': bToken,
              'user': {'id': accountB},
              'authProvider': 'email',
            },
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    }));

    var installed = false;
    final signIn = backend
        .loginWithEmail(email: 'b@example.invalid', password: 'synthetic-pass')
        .then<void>((_) => installed = true);
    await store.identityRemoveEntered.future.timeout(
      const Duration(seconds: 1),
    );
    expect(installed, isFalse);
    expect(backend.authAccountKey, isEmpty);

    store.releaseIdentityRemove.complete();
    await signIn;
    expect(backend.authAccountKey, accountB);
    expect(
      AccountCacheStore.hasPendingPurge(await SharedPreferences.getInstance()),
      isFalse,
    );
    await AccountCacheStore.write(
      'user_cache_v1',
      <String, String>{'profile': 'B'},
      account: accountB,
      generation: AccountCacheStore.generation,
    );
    expect(await AccountCacheStore.read('user_cache_v1'),
        <String, String>{'profile': 'B'});
  });

  test(
      'a failed read of the interrupted mark is asked again at the next sign-in',
      () async {
    AccountIdentity.resetForTesting();
    await AccountCacheStore.resetForTesting();
    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore(
      initial: <String, Object>{
        'flutter.account_cache_purge_pending_v1': true,
      },
    )..failRead = true;
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    await expectLater(
        backend.setAuthToken(token(accountB)), throwsA(isA<StateError>()));
    expect(backend.authAccountKey, isEmpty);

    store.failRead = false;
    await backend.setAuthToken(token(accountB));
    expect(backend.authAccountKey, accountB);
    expect(
      AccountCacheStore.hasPendingPurge(await SharedPreferences.getInstance()),
      isFalse,
    );
  });

  test('logout finishes A purge after its held cache write before B', () async {
    if (!AppConfig.web3Enabled) {
      markTestSkipped(
          'This overlap requires the web3-enabled disconnect path.');
      return;
    }
    AccountIdentity.resetForTesting();
    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!store.release.isCompleted) store.release.complete();
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });
    backend.setAuthTokenForTesting(token(accountA));
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);
    await wallet.setReadOnlyWalletIdentity(
      'So11111111111111111111111111111111111111112',
      loadData: false,
      syncBackend: false,
    );
    store.holdWrite = true;
    final prefs = await SharedPreferences.getInstance();
    final leavingHistory = AccountIdentity.viewHistoryKey;
    for (final (key, value) in <(String, bool)>[
      ('private_profile', true),
      ('allow_messages', false),
      ('show_activity_status', false),
      ('show_achievements', false),
      ('showAchievements', false),
      ('share_last_visited_location', true),
      ('show_collection', false),
    ]) {
      await prefs.setBool(key, value);
    }
    await prefs.setStringList(leavingHistory, <String>['A history']);
    await prefs.setStringList(
      'artwork_view_history_v1.guest.local',
      <String>['guest history'],
    );
    final write = AccountCacheStore.write(
      'held_a',
      <String, String>{'profile': 'A'},
      account: accountA,
      generation: AccountCacheStore.generation,
    );
    await store.entered.future.timeout(const Duration(seconds: 1));

    final disconnect = wallet.disconnectWallet(
      preserveAuthenticatedWallet: false,
    );
    expect(AccountIdentity.cleanupPending, isTrue);
    final logout = SettingsService.logout(
      walletProvider: wallet,
      backendApi: backend,
      endBrowserSession: false,
    );
    backend.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/auth/login/email') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'token': token(accountB),
              'user': {'id': accountB},
              'authProvider': 'email',
            },
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    }));
    var installed = false;
    final signIn = backend
        .loginWithEmail(
          email: 'b@example.invalid',
          password: 'synthetic-pass',
        )
        .then<void>((_) => installed = true);
    expect(backend.authAccountKey, isEmpty);
    expect(installed, isFalse);
    store.release.complete();
    await write;
    await disconnect;
    expect(await logout, isTrue);
    await signIn;
    expect(installed, isTrue);
    expect(backend.authAccountKey, accountB);

    await prefs.reload();
    for (final key in <String>[
      'private_profile',
      'allow_messages',
      'show_activity_status',
      'show_achievements',
      'showAchievements',
      'share_last_visited_location',
      'show_collection',
      leavingHistory,
      'artwork_view_history_v1.guest.local',
    ]) {
      expect(prefs.containsKey(key), isFalse, reason: '$key belongs to A');
    }
    expect(AccountCacheStore.hasPendingPurge(prefs), isFalse);
    expect(await AccountCacheStore.read('held_a'), isNull);
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final bPreferences = await profile.cachedPreferencesForTesting();
    expect(bPreferences.isPrivate, isFalse);
    expect(bPreferences.allowMessages, isTrue);
    expect(bPreferences.showActivityStatus, isTrue);
    expect(bPreferences.showAchievements, isTrue);
    expect(bPreferences.shareLastVisitedLocation, isFalse);
    expect(bPreferences.showCollection, isTrue);
    await AccountCacheStore.write(
      'user_cache_v1',
      <String, String>{'profile': 'B'},
      account: accountB,
      generation: AccountCacheStore.generation,
    );
    expect(await AccountCacheStore.read('user_cache_v1'),
        <String, String>{'profile': 'B'});
  });

  test('clearAuth and logout revoke a stored session before records cleanup',
      () async {
    for (final throughSettings in [false, true]) {
      if (AccountIdentity.cleanupPending) {
        await AccountIdentity.waitForPendingCleanup();
      }
      AccountIdentity.resetForTesting();
      await AccountCacheStore.resetForTesting();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final storedBearer = token(accountA);
      final secure = <String, String>{'jwt_token': storedBearer};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_secure, (call) async {
        final arguments =
            (call.arguments as Map?) ?? const <Object?, Object?>{};
        final key = arguments['key'] as String;
        if (call.method == 'read') return secure[key];
        if (call.method == 'delete') {
          secure.remove(key);
          return null;
        }
        if (call.method == 'write') {
          secure[key] = arguments['value'] as String;
          return null;
        }
        throw StateError('Unexpected secure-storage operation');
      });
      backend.resetCredentialStoreForTesting(
        store: AuthCredentialStore(web: false),
      );
      await backend.loadAuthToken();
      expect(backend.authAccountKey, accountA);
      // Restoring A starts the legacy clean-up, which removes the same key as
      // the purge: it has to be done before the hold below is set.
      await AccountIdentity.adoptLegacyRecords(accountA);

      final prefsStore = _FaultStore(
        initial: <String, Object>{'flutter.blocked_wallets_v1': '[]'},
      )..holdIdentityRemove = true;
      final previousStore = SharedPreferencesStorePlatform.instance;
      SharedPreferencesStorePlatform.instance = prefsStore;
      SharedPreferences.resetStatic();
      addTearDown(() {
        if (!prefsStore.releaseIdentityRemove.isCompleted) {
          prefsStore.releaseIdentityRemove.complete();
        }
        SharedPreferencesStorePlatform.instance = previousStore;
        SharedPreferences.resetStatic();
      });
      AccountIdentity.notifyListenersChanged();
      final recordsCleanup = AccountIdentity.runCleanup(
        AccountCleanupKind.records,
        AccountIdentity.purgeChangedAccount,
      );
      await prefsStore.identityRemoveEntered.future.timeout(
        const Duration(seconds: 1),
      );
      final signOut = throughSettings
          ? SettingsService.logout(
              walletProvider: _Wallet(),
              backendApi: backend,
              endBrowserSession: false,
            )
          : backend.clearAuth();
      final prefs = await SharedPreferences.getInstance();
      await Future<void>.delayed(Duration.zero);
      expect(prefs.getBool(AuthCredentialStore.revokedKey), isTrue);
      expect(backend.authAccountKey, isEmpty);

      final refusedStore = AuthCredentialStore(web: false);
      expect(await refusedStore.readAccess(), isNull);
      final restoredBackend = BackendApiService.forBrowserTabTest()
        ..resetCredentialStoreForTesting(
          store: AuthCredentialStore(web: false),
        );
      expect(AccountIdentity.cleanupPending, isTrue,
          reason: 'the held records work is still running');
      var restored = false;
      final restore =
          restoredBackend.loadAuthToken().then<void>((_) => restored = true);
      await Future<void>.delayed(Duration.zero);
      expect(restored, isFalse);

      final requests = <http.Request>[];
      backend.setHttpClient(MockClient((request) async {
        requests.add(request);
        return http.Response('{"data":{}}', 200);
      }));
      await backend.getMyProfile();
      expect(requests, hasLength(1));
      expect(
        requests.single.headers.keys.any(
          (key) => key.toLowerCase() == 'authorization',
        ),
        isFalse,
      );
      expect(
        requests.single.headers.values.contains('Bearer $storedBearer'),
        isFalse,
      );
      expect(backend.authAccountKey, isEmpty);

      prefsStore.releaseIdentityRemove.complete();
      await recordsCleanup;
      await signOut;
      await restore;
      expect(restoredBackend.authAccountKey, isEmpty);
      expect(secure['jwt_token'], isNull);
      restoredBackend.resetCredentialStoreForTesting(
        store: AuthCredentialStore(web: false),
      );
      await restoredBackend.loadAuthToken();
      expect(restoredBackend.authAccountKey, isEmpty);
    }
  });

  test('logout extends a held records purge and a waiting session follows it',
      () async {
    if (!AppConfig.web3Enabled) {
      markTestSkipped(
          'This overlap requires the web3-enabled disconnect path.');
      return;
    }
    AccountIdentity.resetForTesting();
    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!store.releaseIdentityRemove.isCompleted) {
        store.releaseIdentityRemove.complete();
      }
      if (!store.releaseSignOutRemove.isCompleted) {
        store.releaseSignOutRemove.complete();
      }
      AccountIdentity.resetForTesting();
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    await backend.setAuthToken(token(accountA));
    await AccountIdentity.adoptLegacyRecords(accountA);
    final actualWallet = WalletProvider(deferInit: true);
    addTearDown(actualWallet.dispose);
    await actualWallet.setReadOnlyWalletIdentity(
      'So11111111111111111111111111111111111111112',
      loadData: false,
      syncBackend: false,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_id', accountA);
    await prefs.setString(AccountIdentity.blockedWalletsKey, '[]');
    final leavingHistory = AccountIdentity.viewHistoryKey;
    await prefs.setBool('private_profile', true);
    await prefs.setBool('allow_messages', false);
    await prefs.setBool('show_activity_status', false);
    await prefs.setBool('show_achievements', false);
    await prefs.setBool('showAchievements', false);
    await prefs.setBool('share_last_visited_location', true);
    await prefs.setBool('show_collection', false);
    await prefs.setStringList(leavingHistory, <String>['A history']);
    await prefs.setStringList(
      'artwork_view_history_v1.guest.local',
      <String>['guest history'],
    );
    store.holdIdentityRemove = true;
    store.holdSignOutRemove = true;
    final disconnect = actualWallet.disconnectWallet(
      preserveAuthenticatedWallet: false,
    );
    await store.identityRemoveEntered.future.timeout(
      const Duration(seconds: 1),
    );

    final wallet = _Wallet();
    var disconnectsAtNextSessionStart = 0;
    void onSessionStarted() {
      disconnectsAtNextSessionStart = wallet.disconnectCalls;
    }

    AccountIdentity.addSessionStartListener(onSessionStarted);
    addTearDown(
      () => AccountIdentity.removeSessionStartListener(onSessionStarted),
    );
    var logoutFinished = false;
    final logout = SettingsService.logout(
      walletProvider: wallet,
      backendApi: backend,
      endBrowserSession: false,
    );
    logout.then<void>(
      (_) => logoutFinished = true,
      onError: (Object _, StackTrace __) {
        logoutFinished = true;
      },
    );
    var signInFinished = false;
    final signIn = backend.setAuthToken(token(accountB)).then<void>((_) {
      signInFinished = true;
    });

    expect(logoutFinished, isFalse);
    expect(signInFinished, isFalse);
    expect(wallet.disconnectCalls, 0);
    expect(backend.authAccountKey, isEmpty,
        reason: 'the sign-out ends the session before it waits');
    expect(backend.hasAuthSession, isFalse);

    store.releaseIdentityRemove.complete();
    await store.signOutRemoveEntered.future.timeout(
      const Duration(seconds: 1),
    );
    expect(logoutFinished, isFalse);
    expect(signInFinished, isFalse);
    expect(backend.hasAuthSession, isFalse);
    expect(wallet.disconnectCalls, 1);
    store.releaseSignOutRemove.complete();
    await disconnect;
    expect(await logout, isTrue);
    await signIn;

    expect(wallet.disconnectCalls, 1);
    expect(disconnectsAtNextSessionStart, 1);
    expect(backend.authAccountKey, accountB);
    expect(signInFinished, isTrue);
    await prefs.reload();
    for (final key in <String>[
      'private_profile',
      'allow_messages',
      'show_activity_status',
      'show_achievements',
      'showAchievements',
      'share_last_visited_location',
      'show_collection',
      leavingHistory,
      'artwork_view_history_v1.guest.local',
    ]) {
      expect(prefs.containsKey(key), isFalse, reason: '$key belongs to A');
    }
    expect(AccountCacheStore.hasPendingPurge(prefs), isFalse);
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final bPreferences = await profile.cachedPreferencesForTesting();
    expect(bPreferences.isPrivate, isFalse);
    expect(bPreferences.allowMessages, isTrue);
    expect(bPreferences.showActivityStatus, isTrue);
    expect(bPreferences.showAchievements, isTrue);
    expect(bPreferences.shareLastVisitedLocation, isFalse);
    expect(bPreferences.showCollection, isTrue);
    await AccountCacheStore.write(
      'user_cache_v1',
      <String, String>{'profile': 'B'},
      account: accountB,
      generation: AccountCacheStore.generation,
    );
    expect(await AccountCacheStore.read('user_cache_v1'),
        <String, String>{'profile': 'B'});
  });

  test('clearAuth ends its session before a held records purge is released',
      () async {
    final previousStore = SharedPreferencesStorePlatform.instance;
    final store = _FaultStore();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      if (!store.releaseIdentityRemove.isCompleted) {
        store.releaseIdentityRemove.complete();
      }
      SharedPreferencesStorePlatform.instance = previousStore;
      SharedPreferences.resetStatic();
    });

    await backend.setAuthToken(token(accountA));
    await AccountIdentity.adoptLegacyRecords(accountA);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AccountIdentity.blockedWalletsKey, '[]');
    store.holdIdentityRemove = true;
    AccountIdentity.notifyListenersChanged();
    final recordsCleanup = AccountIdentity.runCleanup(
      AccountCleanupKind.records,
      AccountIdentity.purgeChangedAccount,
    );
    await store.identityRemoveEntered.future.timeout(
      const Duration(seconds: 1),
    );

    final clearing = backend.clearAuth();
    expect(backend.hasAuthSession, isFalse);
    expect(backend.authAccountKey, isEmpty);
    expect(AccountIdentity.accountKey, isEmpty);

    store.releaseIdentityRemove.complete();
    await recordsCleanup;
    await clearing;
  });

  test('a failed cleanup still runs the higher kind and ends its held future',
      () async {
    final started = Completer<void>();
    final release = Completer<void>();
    final laterCleanupRan = Completer<void>();
    final cleanup = AccountIdentity.runCleanup(
      AccountCleanupKind.records,
      () async {
        started.complete();
        await release.future;
        throw StateError('synthetic records cleanup failure');
      },
    );
    Object? cleanupError;
    final settled = cleanup.then<void>(
      (_) {},
      onError: (Object error, StackTrace __) {
        cleanupError = error;
      },
    );
    await started.future;

    final joined = AccountIdentity.runCleanup(
      AccountCleanupKind.session,
      () async {
        laterCleanupRan.complete();
      },
    );
    expect(identical(cleanup, joined), isTrue);

    release.complete();
    await laterCleanupRan.future;
    await settled;
    expect(cleanupError, isA<StateError>());
  });

  test('profile packages isolate memory and persisted restart by account',
      () async {
    const wallet = '4Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTU';
    final package = ProfileCriticalPackage(
      user: const User(
          id: wallet,
          name: 'Synthetic A',
          username: 'a',
          bio: '',
          followersCount: 0,
          followingCount: 0,
          postsCount: 0,
          isFollowing: true,
          isVerified: false,
          joinedDate: ''),
      achievementProgress: const [],
      achievementDefinitions: const [],
      publicStats: const {},
      fetchedAt: DateTime.now(),
      isComplete: true,
    );
    backend.setAuthTokenForTesting(token(accountA));
    ProfilePackageService.setCachedCriticalPackageForTesting(package);
    await AccountCacheStore.write(
        'profile_critical_cache_v3', {wallet: package.toJson()},
        account: accountA, generation: AccountCacheStore.generation);
    ProfilePackageService.clearMemoryCacheForTesting();
    expect(
        (await ProfilePackageService.loadPublicProfileCriticalPackage(wallet))
            ?.user
            .isFollowing,
        isTrue);
    backend.setAuthTokenForTesting(token(accountB));
    expect(ProfilePackageService.getCachedCriticalPackage(wallet), isNull);
    expect(await AccountCacheStore.read('profile_critical_cache_v3'), isNull);
  });

  test('held A participant lookup cannot merge into B cache', () async {
    backend.setAuthTokenForTesting(token(accountA));
    final cache = CacheProvider();
    addTearDown(cache.dispose);
    await cache.initialize();
    final scope = AccountCacheScope.capture();
    final response = Completer<Map<String, String?>>();
    final pending = response.future.then(
        (names) => cache.mergeProfiles(displayNames: names, scope: scope));
    await backend.clearAuth();
    backend.setAuthTokenForTesting(token(accountB));
    await cache.mergeProfiles(displayNames: {'person-b': 'Synthetic B'});
    response.complete({'person-a': 'Synthetic A'});
    await pending;
    expect(cache.getDisplayName('person-a'), isNull);
    expect(cache.getDisplayName('person-b'), 'Synthetic B');
    expect(await AccountCacheStore.read('cache_provider_display_names_v1'),
        {'person-b': 'Synthetic B'});
  });

  test(
      'legacy and expired records never hydrate, guest public cache still works',
      () async {
    SharedPreferences.setMockInitialValues({
      'cache_provider_display_names_v1': jsonEncode({'person': 'unowned'}),
      'in_app_notifications': ['unowned text'],
      'account_cache_v1.cache_provider_avatars_v1': jsonEncode({
        'owner': '',
        'expiresAt': 1,
        'data': {'person': '/expired.png'},
      }),
    });
    final cache = CacheProvider();
    addTearDown(cache.dispose);
    await cache.initialize();
    expect(cache.getDisplayName('person'), isNull);
    expect(cache.getAvatar('person'), isNull);
    expect(await push.getInAppNotifications(), isEmpty);
    await cache.mergeProfiles(displayNames: {'public-person': 'Public name'});
    expect(cache.getDisplayName('public-person'), 'Public name');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('cache_provider_display_names_v1'), isFalse);
    AccountIdentity.notifyListenersChanged();
    await AccountIdentity.runCleanup(
      AccountCleanupKind.records,
      AccountIdentity.purgeChangedAccount,
    );
    expect(prefs.containsKey('in_app_notifications'), isFalse);
  });

  test(
      'delayed A disk write finishes before logout purge and cannot survive restart B',
      () async {
    final store = _FaultStore()..holdWrite = true;
    SharedPreferencesStorePlatform.instance = store;
    backend.setAuthTokenForTesting(token(accountA));
    final write = AccountCacheStore.write('synthetic', {'name': 'A'},
        account: accountA, generation: AccountCacheStore.generation);
    await store.entered.future;
    final logout = backend.clearAuth();
    // B signs in the way the app does it: it waits for A's cleanup (ruling A).
    final signIn = backend.setAuthToken(token(accountB));
    store.release.complete();
    await write;
    await logout;
    await signIn;
    await AccountCacheStore.resetForTesting();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getString('account_cache_v1.synthetic'), isNull);
    expect(await AccountCacheStore.read('synthetic'), isNull);
  });

  test('in-flight A following response cannot populate B relationship cache',
      () async {
    backend.setAuthTokenForTesting(token(accountA));
    final response = Completer<http.Response>();
    final entered = Completer<void>();
    backend.setHttpClient(MockClient((_) {
      entered.complete();
      return response.future;
    }));
    final request =
        UserService.getKnownFollowingUsers(walletAddress: 'synthetic-wallet');
    await entered.future;
    await backend.clearAuth();
    backend.setAuthTokenForTesting(token(accountB));
    response.complete(http.Response(
        jsonEncode({
          'data': [
            {'walletAddress': 'synthetic-followed'}
          ]
        }),
        200));
    expect(await request, isNull);
    expect(await AccountCacheStore.read('following_users_synthetic-wallet'),
        isNull);
  });

  test('failed deletion leaves durable restart fence and B cannot read A bytes',
      () async {
    final store = _FaultStore();
    SharedPreferencesStorePlatform.instance = store;
    backend.setAuthTokenForTesting(token(accountA));
    await AccountCacheStore.write('synthetic', 'A',
        account: accountA, generation: AccountCacheStore.generation);
    store.failRemove = true;
    await backend.clearAuth();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getBool('account_cache_purge_pending_v1'), isTrue);
    await AccountCacheStore.resetForTesting();
    backend.setAuthTokenForTesting(token(accountB));
    expect(await AccountCacheStore.read('synthetic'), isNull);
    await AccountCacheStore.write('synthetic', 'B',
        account: accountB, generation: AccountCacheStore.generation);
    await prefs.reload();
    expect(jsonDecode(prefs.getString('account_cache_v1.synthetic')!)['data'],
        'A');
    store.failRemove = false;
    await AccountCacheStore.purge();
    expect(prefs.getBool('account_cache_purge_pending_v1'), isNull);
  });

  test('read and write errors fail closed without crashing the cache caller',
      () async {
    final store = _FaultStore()..failWrite = true;
    SharedPreferencesStorePlatform.instance = store;
    backend.setAuthTokenForTesting(token(accountA));
    await AccountCacheStore.write('synthetic', 'A',
        account: accountA, generation: AccountCacheStore.generation);
    expect(await AccountCacheStore.read('synthetic'), isNull);
    await AccountCacheStore.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferencesStorePlatform.instance = _FaultStore()..failRead = true;
    expect(await AccountCacheStore.read('synthetic'), isNull);
  });
}
