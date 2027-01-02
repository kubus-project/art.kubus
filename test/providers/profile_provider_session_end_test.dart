import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import '../support/account_session_fixture.dart';

const MethodChannel _secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

Map<String, dynamic> _account() => <String, dynamic>{
      'id': 'user-person',
      'userId': 'user-person',
      'walletAddress': 'WalletAddr111',
      'username': 'person',
      'displayName': 'Person',
      'bio': '',
      'avatar': '',
      'createdAt': '2026-03-31T00:00:00.000Z',
      'updatedAt': '2026-03-31T00:00:00.000Z',
    };

/// Answers the account at once; subclasses hold one call open so a test can end
/// the session while it is still in flight.
class _HeldApi implements ProfileBackendApi {
  @override
  Future<Map<String, dynamic>> getMyProfile() async => _account();

  @override
  Future<Map<String, dynamic>> registerWallet({
    required String walletAddress,
    String? username,
  }) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async =>
      <String, dynamic>{'success': false, 'status': 404};

  @override
  Future<Map<String, dynamic>> saveProfile(
          Map<String, dynamic> profileData) async =>
      Map<String, dynamic>.from(profileData);

  @override
  Future<Map<String, dynamic>> updateProfile(
    String walletAddress,
    Map<String, dynamic> updates,
  ) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> uploadAvatarToProfile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
  }) async =>
      <String, dynamic>{};

  @override
  Future<bool> isFollowing(String walletAddress) async => false;
}

/// Holds the account save open so a test can end the session while the save
/// is still in flight.
class _HeldSaveApi extends _HeldApi {
  final Completer<void> saveStarted = Completer<void>();
  final Completer<Map<String, dynamic>> _save =
      Completer<Map<String, dynamic>>();

  void answerSave(Map<String, dynamic> saved) => _save.complete(saved);

  @override
  Future<Map<String, dynamic>> saveProfile(
    Map<String, dynamic> profileData,
  ) {
    if (!saveStarted.isCompleted) saveStarted.complete();
    return _save.future;
  }
}

class _HeldProfileLoadApi extends _HeldApi {
  final Completer<void> profileStarted = Completer<void>();
  final Completer<Map<String, dynamic>> profileResult =
      Completer<Map<String, dynamic>>();
  int profileCalls = 0;

  @override
  Future<Map<String, dynamic>> getMyProfile() {
    profileCalls++;
    if (!profileStarted.isCompleted) profileStarted.complete();
    return profileResult.future;
  }
}

class _ProfileLoadApi extends _HeldApi {
  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async =>
      _account();
}

class _HeldWalletAddressStore extends InMemorySharedPreferencesStore {
  _HeldWalletAddressStore() : super.empty();

  final Completer<void> walletAddressWriteStarted = Completer<void>();
  final Completer<void> releaseWalletAddressWrite = Completer<void>();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (valueType == 'String' && key == 'flutter.wallet_address') {
      if (!walletAddressWriteStarted.isCompleted) {
        walletAddressWriteStarted.complete();
      }
      await releaseWalletAddressWrite.future;
    }
    return super.setValue(valueType, key, value);
  }
}

/// Every read by a wallet address fails.
class _BrokenWalletApi extends _HeldApi {
  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async =>
      throw http.ClientException('no answer');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, null);
  });

  test('a profile save that finishes after sign-out restores no account state',
      () async {
    final api = _HeldSaveApi();
    final provider = ProfileProvider(apiService: api);
    final save = provider.saveProfile(
      walletAddress: 'WalletAddr111',
      username: 'person',
      reloadStats: false,
    );
    await api.saveStarted.future;

    // Sign-out lands while the save is in flight.
    await BackendApiService().clearAuth();
    provider.signOut();
    api.answerSave(_account());

    expect(await save, isFalse);
    expect(provider.isSignedIn, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('wallet_address'), isNull);
    expect(prefs.getString('username'), isNull);
  });

  test('dispose invalidates profile loading and blocks a later load', () async {
    final api = _HeldProfileLoadApi();
    final provider = ProfileProvider(apiService: api);
    var notifications = 0;
    provider.addListener(() => notifications++);

    final pendingLoad = provider.loadAuthenticatedProfile();
    await api.profileStarted.future;
    provider.dispose();
    final notificationsAtDispose = notifications;
    final userAtDispose = provider.currentUser;
    final loadingAtDispose = provider.isLoading;

    await provider.loadAuthenticatedProfile();
    expect(api.profileCalls, 1);
    api.profileResult.complete(_account());
    await pendingLoad;

    expect(provider.currentUser, same(userAtDispose));
    expect(provider.isLoading, loadingAtDispose);
    expect(notifications, notificationsAtDispose);
    expect(api.profileCalls, 1);
  });

  test('dispose cancels a held profile save without a late state write',
      () async {
    final api = _HeldSaveApi();
    final provider = ProfileProvider(apiService: api);
    final pending = provider.saveProfile(
      walletAddress: 'WalletAddr111',
      username: 'late-person',
      reloadStats: false,
    );
    await api.saveStarted.future;
    var notifications = 0;
    provider.addListener(() => notifications++);
    provider.dispose();
    final userAtDispose = provider.heldProfile;
    final loadingAtDispose = provider.isLoading;
    final notificationsAtDispose = notifications;

    api.answerSave(_account());
    expect(await pending, isFalse);

    expect(provider.heldProfile, same(userAtDispose));
    expect(provider.isLoading, loadingAtDispose);
    expect(notifications, notificationsAtDispose);
  });

  test('a profile load does not notify after sign-out during account prefs',
      () async {
    final store = _HeldWalletAddressStore();
    SharedPreferencesStorePlatform.instance = store;
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(
      MockClient((_) async => http.Response('{}', 404)),
    );
    addTearDown(() => BackendApiService().setHttpClient(http.Client()));

    final provider = ProfileProvider(apiService: _ProfileLoadApi());
    addTearDown(provider.dispose);
    var notifications = 0;
    provider.addListener(() => notifications++);

    final load = provider.loadProfile('WalletAddr111');
    await store.walletAddressWriteStarted.future;
    provider.signOut();
    final notificationsAfterSignOut = notifications;
    store.releaseWalletAddressWrite.complete();
    await load;

    expect(provider.heldProfile, isNull);
    expect(notifications, notificationsAfterSignOut);
  });

  test('a read by the wallet that fails is over, not still on its way (N351)',
      () async {
    final provider = ProfileProvider(apiService: _BrokenWalletApi());
    addTearDown(provider.dispose);
    AccountSessionFixture.start(
      accountId: 'user-person',
      wallet: 'WalletAddr111',
    );
    addTearDown(AccountSessionFixture.end);
    expect(provider.isAccountArriving, isTrue);
    expect(provider.isGuest, isFalse);

    await provider.loadProfile('WalletAddr111');

    expect(provider.isSignedIn, isFalse);
    expect(provider.error, isNotNull);
    expect(provider.isAccountArriving, isFalse);
    // Nobody is a guest while the session lives (N354).
    expect(provider.isAccountUnread, isTrue);
    expect(provider.isGuest, isFalse);

    // The account's own read is what [readAccountAgain] asks for.
    provider.readAccountAgain();
    expect(provider.isAccountArriving, isTrue);
    expect(provider.isAccountUnread, isFalse);
    await pumpEventQueue();
    expect(provider.isAccountUnread, isFalse);
    expect(provider.isGuest, isFalse);
  });

  test('an account that could not be read is a guest once its session ended',
      () async {
    final provider = ProfileProvider(apiService: _BrokenWalletApi());
    addTearDown(provider.dispose);
    AccountSessionFixture.start(
      accountId: 'user-person',
      wallet: 'WalletAddr111',
    );
    addTearDown(AccountSessionFixture.end);
    await provider.loadProfile('WalletAddr111');
    expect(provider.isAccountUnread, isTrue);

    AccountSessionFixture.end();
    expect(provider.isAccountUnread, isFalse);
    expect(provider.isGuest, isTrue);
  });

  test('a failed read of one account says nothing of the next one', () async {
    final provider = ProfileProvider(apiService: _BrokenWalletApi());
    addTearDown(provider.dispose);
    // A guest's wallet: its public profile did not load.
    await provider.loadProfile('WalletAddr111');
    expect(provider.error, isNotNull);

    AccountSessionFixture.start(accountId: 'user-person');
    addTearDown(AccountSessionFixture.end);
    expect(provider.isAccountUnread, isFalse);
    expect(provider.isAccountArriving, isTrue);
  });

  test('a wallet read without a session makes nobody arrive (N351)', () async {
    // A guest with a wallet left on the device: its public profile is read,
    // but nobody is signed in.
    final provider = ProfileProvider(apiService: _HeldApi());
    addTearDown(provider.dispose);
    final read = provider.loadProfile('WalletAddr111');
    expect(provider.isLoading, isTrue);
    expect(provider.isAccountArriving, isFalse);
    expect(provider.isGuest, isTrue);
    await read;
    expect(provider.isGuest, isTrue);
  });

  test('a profile save for a session that stays open persists the account',
      () async {
    // The session stays open: a credential is behind the saved account.
    AccountSessionFixture.start(
      accountId: 'user-person',
      wallet: 'WalletAddr111',
    );
    addTearDown(AccountSessionFixture.end);
    final api = _HeldSaveApi();
    final provider = ProfileProvider(apiService: api);
    final save = provider.saveProfile(
      walletAddress: 'WalletAddr111',
      username: 'person',
      reloadStats: false,
    );
    await api.saveStarted.future;
    api.answerSave(_account());

    expect(await save, isTrue);
    expect(provider.isSignedIn, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('wallet_address'), 'WalletAddr111');
    expect(prefs.getString('username'), 'person');
  });

  test('a notification switch for a new category is stored like the others',
      () async {
    AccountSessionFixture.start(
      accountId: 'user-person',
      wallet: 'WalletAddr111',
    );
    addTearDown(AccountSessionFixture.end);
    final provider = ProfileProvider(apiService: _HeldApi());
    await provider.saveProfile(
      walletAddress: 'WalletAddr111',
      username: 'person',
      reloadStats: false,
    );
    final allOff = NotificationPreferenceSettings.fromJson({
      for (final key in const NotificationPreferenceSettings().toJson().keys)
        key: false,
    });

    await provider.updatePreferences(
      notificationsEnabled: false,
      notificationPreferences: allOff,
    );

    final prefs = await SharedPreferences.getInstance();
    expect({
      for (final key in allOff.toJson().keys)
        key: prefs.getBool('notification_preference_${key}_WalletAddr111'),
    }, allOff.toJson());
  });
}
