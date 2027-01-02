import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop_owner;
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/profile/profile_people_list.dart';
import 'package:art_kubus/widgets/community/community_subject_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';
import '../support/product_surface_harness.dart';
import 'store_profile_test_helpers.dart';

const _account = 'bdbdcb0a-1a1e-4d7b-bf0f-262dd16ff1ac';
const _profile = '2afd6742-2d15-4402-9398-fdcae9f09c91';
const _wallet = 'FixtureWallet1111111111111111111111111111';

String get _accountToken {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'id': _account,
        'sub': _account,
        'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      })))
      .replaceAll('=', '');
  return 'e30.$payload.';
}

class _ChatInitProbe extends ChatProvider {
  final initialWallets = <String?>[];

  @override
  Future<void> initialize({String? initialWallet}) async {
    initialWallets.add(initialWallet);
  }
}

class _ReloadProbe extends ProfileProvider {
  final reloads = <String>[];

  @override
  Future<void> loadProfile(String walletAddress,
      {bool allowWalletAutoRegister = false}) async {
    reloads.add(walletAddress);
  }

  @override
  Future<void> loadAuthenticatedProfile() async {
    reloads.add('session');
  }
}

class _MemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      values[key];

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values.remove(key);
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

  storeProfileWidgetTest(
      'a linked wallet is neither shown nor reloaded by on the own profile',
      (tester) async {
    BackendApiService()
        .setHttpClient(MockClient((request) async => http.Response('', 404)));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final profile = _ReloadProbe();
    addTearDown(profile.dispose);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopOwner,
      size: const Size(1440, 1000),
      user: ProfileFixtures.user(id: _wallet).copyWith(userId: _account),
      injectedProfileProvider: profile,
    );
    final page = find.byType(desktop_owner.ProfileScreen);
    tester
        .element(page)
        .read<WalletProvider>()
        .setCurrentWalletAddressForTesting(_wallet);
    await tester.pump();
    expect(find.text(WalletUtils.shortAddress(_wallet, start: 6, end: 4)),
        findsNothing);

    profile.reloads.clear();
    unawaited((tester.state(page) as dynamic).refreshProfileAfterEdit()
        as Future<void>);
    await tester.pump();
    expect(profile.reloads, ['session']);
    await tester.pump(const Duration(seconds: 2));
  });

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

  storeProfileTest('unnamed people do not expose a wallet fallback', () {
    final entry = ProfilePersonEntry.fromPayload(
      {'walletAddress': _wallet},
      AppLocalizationsEn(),
    );

    expect(entry.primary, AppLocalizationsEn().commonUnknownArtist);
    expect(entry.primary, isNot(contains(_wallet)));
  });

  storeProfileWidgetTest(
      'the store artwork picker reaches a public work after 50 drafts',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: true),
    );
    final pages = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      final page = request.url.queryParameters['page'] ?? '1';
      pages.add(page);
      final artworks = page == '1'
          ? [
              for (var index = 0; index < 25; index++)
                {
                  'id': 'store-inactive-public-$index',
                  'title': 'Store inactive public $index',
                  'isPublic': true,
                  'isActive': false,
                  'imageUrl': 'https://media.example.test/inactive-$index.jpg',
                },
              for (var index = 0; index < 25; index++)
                {
                  'id': 'store-draft-$index',
                  'title': 'Store draft $index',
                  'isPublic': false,
                  'isActive': true,
                  'imageUrl': 'https://media.example.test/private-$index.jpg',
                },
            ]
          : [
              {
                'id': 'store-public-page-two',
                'title': 'Store public work',
                'isPublic': true,
                'isActive': true,
              },
            ];
      return http.Response(
        jsonEncode({'success': true, 'artworks': artworks}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final profile = UserProfile(
      id: _profile,
      userId: _account,
      walletAddress: '',
      username: 'fixture',
      displayName: 'Fixture',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    CommunitySubjectSelection? selection;
    await pumpProductSurface(
      tester,
      signedInProfile: profile,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            selection = await CommunitySubjectPicker.pick(
              context,
              initialType: 'artwork',
            );
          },
          child: const Text('pick store artwork'),
        ),
      ),
    );

    await tester.tap(find.text('pick store artwork'));
    await tester.pumpAndSettle();
    expect(find.text('Store draft 0'), findsNothing);
    expect(find.textContaining('Store inactive public'), findsNothing);
    await tester.enterText(find.byType(TextField), 'public work');
    await tester.pumpAndSettle();

    expect(pages, ['1', '2']);
    expect(find.text('Store public work'), findsOneWidget);
    expect(find.text('Store draft 0'), findsNothing);
    expect(find.textContaining('Store inactive public'), findsNothing);
    await tester.tap(find.text('Store public work'));
    await tester.pumpAndSettle();
    expect(selection?.preview?.ref.id, 'store-public-page-two');
    expect(find.text('pick store artwork'), findsOneWidget);
  });

  storeProfileTest('walletless account closure keeps its lost-answer receipt',
      () async {
    final api = BackendApiService();
    final secure = _MemorySecureStorage();
    final store = AuthCredentialStore(web: false, secureStorage: secure);
    api.resetCredentialStoreForTesting(store: store);
    api.setAuthTokenForTesting(
      'e30.${base64Url.encode(utf8.encode(jsonEncode({
                'id': _account,
                'sub': _account,
                'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
              }))).replaceAll('=', '')}.',
    );
    final paths = <String>[];
    api.setHttpClient(MockClient((request) async {
      paths.add(request.url.path);
      if (request.url.path.endsWith('/prepare')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'closure': {
              'operationId': '00000000-0000-4000-8000-000000000005',
              'statusToken': 'a' * 64,
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/status')) {
        return http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
      }
      throw TimeoutException('lost DELETE answer');
    }));
    addTearDown(() {
      api.setAuthTokenForTesting(null);
      api.setHttpClient(createPlatformHttpClient());
    });

    await expectLater(api.deleteMyAccount(), throwsA(isA<TimeoutException>()));

    expect(paths, ['/api/auth/account-closure/prepare', '/api/auth/me']);
    expect((await api.loadAccountClosureReceipt())?.accountId, _account);

    api.setAuthTokenForTesting(null);
    api.resetCredentialStoreForTesting(store: store);
    expect((await api.loadAccountClosureReceipt())?.accountId, _account,
        reason:
            'native receipt storage survives reopening after a lost answer');
    await expectLater(api.setAuthToken(_accountToken), throwsStateError);

    final receipt = (await api.loadAccountClosureReceipt())!;
    await expectLater(
      api.getAccountClosureStatus(receipt),
      throwsA(isA<BackendApiRequestException>()),
    );
    expect((await api.loadAccountClosureReceipt())?.accountId, _account);
    await expectLater(
      api.getAccountClosureStatus(receipt, allowNotStarted: true),
      throwsA(isA<AccountClosureNotStartedException>()),
    );
    expect(await api.loadAccountClosureReceipt(), isNull);
    await api.setAuthToken(_accountToken);
    expect(api.getAuthToken(), _accountToken);
  });
}
