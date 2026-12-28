import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/utils/auth_google_wallet.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

class _RecordingProfileProvider extends ProfileProvider {
  int authenticatedLoads = 0;
  int walletLoads = 0;
  bool? lastAllowWalletAutoRegister;
  Object? authenticatedError;
  final List<String> authenticatedWallets;

  /// Who is signed in: the account the sign-in answer names.
  final String account;

  _RecordingProfileProvider({
    this.authenticatedWallets = const <String>[''],
    this.account = 'profile-user',
  });

  @override
  UserProfile? get currentUser {
    final index = authenticatedLoads <= 0
        ? 0
        : (authenticatedLoads - 1)
            .clamp(0, authenticatedWallets.length - 1)
            .toInt();
    return UserProfile(
      id: account,
      userId: account,
      walletAddress: authenticatedWallets[index],
      username: 'profile-user',
      displayName: 'Profile User',
      bio: '',
      avatar: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
    );
  }

  @override
  bool get hasHydratedProfile => authenticatedLoads > 0;

  @override
  Future<void> loadAuthenticatedProfile() async {
    authenticatedLoads += 1;
    final error = authenticatedError;
    if (error != null) throw error;
  }

  @override
  Future<void> loadProfile(
    String walletAddress, {
    bool allowWalletAutoRegister = false,
  }) async {
    walletLoads += 1;
    lastAllowWalletAutoRegister = allowWalletAutoRegister;
  }
}

class _NoopSavedItemsProvider extends SavedItemsProvider {
  @override
  Future<void> refreshFromBackend() async {}
}

class _NoopChatProvider extends ChatProvider {
  String? lastWallet;

  @override
  Future<void> setCurrentWallet(
    String wallet, {
    bool Function()? shouldContinue,
  }) async {
    if (shouldContinue?.call() == false) return;
    lastWallet = wallet;
  }
}

class _RecordingWalletProvider extends WalletProvider {
  _RecordingWalletProvider({
    this.failCreate = false,
  }) : super(deferInit: true);

  static const String _createdWallet = 'wallet-created-123';
  final bool failCreate;
  int createWalletCalls = 0;
  int readOnlyIdentityCalls = 0;
  String? _currentWallet;

  @override
  String? get currentWalletAddress => _currentWallet;

  @override
  bool get hasSigner => (_currentWallet ?? '').isNotEmpty;

  @override
  Future<Map<String, String>> createWallet({bool syncBackend = true}) async {
    createWalletCalls += 1;
    if (failCreate) {
      throw Exception('wallet creation failed');
    }
    _currentWallet = _createdWallet;
    return <String, String>{
      'address': _createdWallet,
      'mnemonic': 'test mnemonic',
    };
  }

  @override
  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) async {
    readOnlyIdentityCalls += 1;
    _currentWallet = address;
  }

  @override
  Future<bool> hasPin() async => true;
}

Future<BuildContext> _pumpPostAuthContext(
  WidgetTester tester,
  _RecordingProfileProvider profileProvider, {
  WalletProvider? walletProvider,
  ChatProvider? chatProvider,
}) async {
  late BuildContext buildContext;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>(
          create: (_) => walletProvider ?? WalletProvider(deferInit: true),
        ),
        ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
        ChangeNotifierProvider<SavedItemsProvider>(
          create: (_) => _NoopSavedItemsProvider(),
        ),
        ChangeNotifierProvider<SecurityGateProvider>(
          create: (_) => SecurityGateProvider(),
        ),
        ChangeNotifierProvider<ChatProvider>(
          create: (_) => chatProvider ?? _NoopChatProvider(),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) {
            buildContext = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );
  await tester.pump();
  return buildContext;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues({});
    BackendApiService().resetCredentialStoreForTesting();
  });

  tearDown(() {
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    AccountSessionFixture.end();
  });

  test('returns null when no signer-backed wallet is available', () {
    expect(
      signerBackedGoogleWalletAddress(
        hasSigner: false,
        currentWalletAddress: 'wallet-123',
      ),
      isNull,
    );
  });

  test('returns signer-backed wallet when local signer exists', () {
    expect(
      signerBackedGoogleWalletAddress(
        hasSigner: true,
        currentWalletAddress: ' wallet-123 ',
      ),
      'wallet-123',
    );
  });

  test('treats linked_auth placeholders as non-wallet identities', () {
    expect(
      signerBackedGoogleWalletAddress(
        hasSigner: true,
        currentWalletAddress: 'linked_auth:abc123',
      ),
      isNull,
    );
  });

  test('detects backend wallet requirement for new google accounts', () {
    const error = BackendApiRequestException(
      statusCode: 400,
      path: '/api/auth/login/google',
      body: '{"success":false,"errorCode":"WALLET_REQUIRED_FOR_NEW_ACCOUNT"}',
    );

    expect(isWalletRequiredForNewGoogleAccount(error), isTrue);
  });

  test('ignores unrelated backend errors', () {
    const error = BackendApiRequestException(
      statusCode: 409,
      path: '/api/auth/login/google',
      body: '{"success":false,"errorCode":"EMAIL_ACCOUNT_AMBIGUOUS"}',
    );

    expect(isWalletRequiredForNewGoogleAccount(error), isFalse);
  });

  test('existing google login with no wallet does not provision a wallet',
      () async {
    final api = BackendApiService();
    var walletProvisionCalls = 0;
    String? sentWalletAddress;

    api.setHttpClient(
      MockClient((request) async {
        if (request.url.path != '/api/auth/login/google') {
          return http.Response('Not found', 404);
        }

        final body = request.body;
        final decoded = body.isEmpty
            ? <String, dynamic>{}
            : request.headers['content-type']?.contains('application/json') ==
                    true
                ? Map<String, dynamic>.from(
                    (jsonDecode(body) as Map),
                  )
                : <String, dynamic>{};
        sentWalletAddress = decoded['walletAddress']?.toString();
        return http.Response(
          '{"success":true,"data":{"token":"jwt-token"}}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await loginWithGoogleWalletRecovery(
      api: api,
      googleResult: GoogleAuthResult(
        idToken: 'google-id-token',
        email: 'new-user@example.com',
        displayName: 'New User',
      ),
      walletAddress: null,
      createSignerBackedWallet: () async {
        walletProvisionCalls += 1;
        return 'wallet-created-123';
      },
    );

    expect(result['success'], isTrue);
    expect(sentWalletAddress, isNull);
    expect(walletProvisionCalls, 0);
  });

  test('server auth code login uses code endpoint without id token', () async {
    final api = BackendApiService();
    String? requestPath;
    Map<String, dynamic>? sentBody;

    api.setHttpClient(
      MockClient((request) async {
        requestPath = request.url.path;
        sentBody = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        return http.Response(
          '{"success":true,"data":{"token":"jwt-token"}}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await loginWithGoogleWalletRecovery(
      api: api,
      googleResult: GoogleAuthResult(
        idToken: '',
        serverAuthCode: 'google-server-code',
        email: '',
        displayName: null,
      ),
      walletAddress: null,
      createSignerBackedWallet: () async => 'wallet-created-123',
    );

    expect(result['success'], isTrue);
    expect(requestPath, '/api/auth/login/google/code');
    expect(sentBody?['code'], 'google-server-code');
    expect(sentBody?.containsKey('idToken'), isFalse);
  });

  testWidgets(
      'Google post-auth hydrates authenticated profile instead of wallet profile',
      (tester) async {
    final profileProvider = _RecordingProfileProvider();
    final context = await _pumpPostAuthContext(tester, profileProvider);

    await const PostAuthCoordinator().complete(
      context: context,
      origin: AuthOrigin.google,
      payload: const <String, dynamic>{
        'data': {
          'user': {
            'id': 'google-user-1',
            'email': 'google@example.com',
          },
        },
      },
      modalReauth: true,
      onStageChanged: (_) {},
    );

    expect(profileProvider.authenticatedLoads, 1);
    expect(profileProvider.walletLoads, 0);
  });

  testWidgets('Google profile 404 does not use wallet auto-register fallback',
      (tester) async {
    final profileProvider = _RecordingProfileProvider()
      ..authenticatedError = const BackendApiRequestException(
        statusCode: 404,
        path: '/api/profiles/me',
        body: '{"success":false,"error":"Profile not found"}',
      );
    final context = await _pumpPostAuthContext(tester, profileProvider);

    await const PostAuthCoordinator().complete(
      context: context,
      origin: AuthOrigin.google,
      payload: const <String, dynamic>{
        'data': {
          'user': {
            'id': 'google-user-404',
            'email': 'missing-profile@example.com',
          },
        },
      },
      modalReauth: true,
      onStageChanged: (_) {},
    );

    expect(profileProvider.authenticatedLoads, 1);
    expect(profileProvider.walletLoads, 0);
    expect(profileProvider.lastAllowWalletAutoRegister, isNull);
  });

  testWidgets(
      'a wallet-scoped Google onboarding defers wallet setup to onboarding',
      (tester) async {
    final api = BackendApiService();
    var bindRequests = 0;
    String? boundWallet;

    api.setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/auth/bind-wallet') {
          bindRequests += 1;
          final body =
              Map<String, dynamic>.from(jsonDecode(request.body) as Map);
          boundWallet = body['walletAddress']?.toString();
          return http.Response(
            '{"success":true,"data":{"token":"refreshed-token","user":{"id":"google-user-setup","walletAddress":"wallet-created-123"}}}',
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final walletProvider = _RecordingWalletProvider();
    final profileProvider = _RecordingProfileProvider(
      account: 'google-user-setup',
      authenticatedWallets: const <String>['', 'wallet-created-123'],
    );
    final context = await _pumpPostAuthContext(
      tester,
      profileProvider,
      walletProvider: walletProvider,
    );

    final result = await const PostAuthCoordinator().complete(
      context: context,
      origin: AuthOrigin.googleOnboarding,
      embedded: true,
      payload: const <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'token': 'initial-token',
          'requiresWalletSetup': true,
          'isNewUser': true,
          'user': <String, dynamic>{
            'id': 'google-user-setup',
            'email': 'setup@example.com',
            'walletAddress': null,
          },
        },
      },
      requirements: ProtectedActionRequirements.wallet,
      onStageChanged: (_) {},
    );

    expect(result.completed, isTrue);
    expect(result.onboardingStepId, isNotNull);
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(walletProvider.createWalletCalls, 0);
    expect(bindRequests, 0);
    expect(boundWallet, isNull);
    expect(profileProvider.authenticatedLoads, 1);
    expect(profileProvider.walletLoads, 0);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('jwt_token'), isNot('refreshed-token'));
  });

  testWidgets('an unconfirmed terms receipt is sent again until confirmed',
      (tester) async {
    const firstAccount = 'terms-account-a';
    const otherAccount = 'terms-account-b';
    final api = BackendApiService();
    var termsCalls = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/auth/terms') {
        termsCalls += 1;
        if (termsCalls <= 2) return http.Response('{}', 503);
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'termsAcceptedVersion': '2026-12-24',
              'termsAcceptedAt': '2026-12-25T10:00:00.000Z',
            },
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{}', 404);
    }));

    Future<void> startAccount(String accountId, {required bool isNew}) async {
      AccountSessionFixture.start(accountId: accountId);
      final context = await _pumpPostAuthContext(
        tester,
        _RecordingProfileProvider(account: accountId),
      );
      await const PostAuthCoordinator().complete(
        context: context,
        origin: AuthOrigin.google,
        payload: <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'isNewUser': isNew,
            'user': <String, dynamic>{'id': accountId},
          },
        },
        onStageChanged: (_) {},
      );
    }

    await startAccount(firstAccount, isNew: true);
    expect(termsCalls, 1);
    final prefs = await SharedPreferences.getInstance();
    final pendingKey = AccountIdentity.scopedKey(
      'terms_acceptance_pending_v1',
      accountKey: firstAccount,
    )!;
    expect(prefs.getString(pendingKey), isNotNull,
        reason: 'the unconfirmed receipt stays with account A');

    await startAccount(otherAccount, isNew: false);
    expect(termsCalls, 1,
        reason: 'account A pending terms must not be sent as account B');

    await startAccount(firstAccount, isNew: false);
    expect(termsCalls, 2,
        reason: 'the next start for account A retries its unconfirmed receipt');
    expect(prefs.getString(pendingKey), isNotNull,
        reason: 'a second outage does not lose the acceptance');

    await startAccount(firstAccount, isNew: false);
    expect(termsCalls, 3);
    expect(prefs.containsKey(pendingKey), isFalse);

    await startAccount(firstAccount, isNew: false);
    expect(termsCalls, 3, reason: 'a confirmed acceptance is not sent again');
  });

  testWidgets(
      'wallet-scoped Google onboarding with wallet setup pending returns the onboarding retry route',
      (tester) async {
    final walletProvider = _RecordingWalletProvider(failCreate: true);
    final profileProvider =
        _RecordingProfileProvider(account: 'google-user-setup');
    final context = await _pumpPostAuthContext(
      tester,
      profileProvider,
      walletProvider: walletProvider,
    );

    final result = await const PostAuthCoordinator().complete(
      context: context,
      origin: AuthOrigin.googleOnboarding,
      embedded: true,
      payload: const <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'token': 'initial-token',
          'requiresWalletSetup': true,
          'isNewUser': true,
          'user': <String, dynamic>{
            'id': 'google-user-setup',
            'email': 'setup@example.com',
          },
        },
      },
      requirements: ProtectedActionRequirements.wallet,
      onStageChanged: (_) {},
    );

    expect(result.completed, isTrue);
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(result.routeName, '/onboarding');
    expect(walletProvider.createWalletCalls, 0);
    expect(profileProvider.walletLoads, 0);
  });

  testWidgets(
      'an account-only Google onboarding never asks for a wallet, even when the backend offers one',
      (tester) async {
    final walletProvider = _RecordingWalletProvider();
    final profileProvider =
        _RecordingProfileProvider(account: 'google-user-setup');
    final context = await _pumpPostAuthContext(
      tester,
      profileProvider,
      walletProvider: walletProvider,
    );

    final result = await const PostAuthCoordinator().complete(
      context: context,
      origin: AuthOrigin.googleOnboarding,
      embedded: true,
      payload: const <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'token': 'initial-token',
          'requiresWalletSetup': true,
          'isNewUser': true,
          'user': <String, dynamic>{
            'id': 'google-user-setup',
            'email': 'setup@example.com',
          },
        },
      },
      onStageChanged: (_) {},
    );

    expect(result.completed, isTrue);
    expect(result.onboardingStepId, 'welcome');
    expect(result.isNewAccountJourney, isTrue);
    expect(walletProvider.createWalletCalls, 0);
  });

  testWidgets(
      'Google onboarding existing wallet user does not create duplicate wallet',
      (tester) async {
    final walletProvider = _RecordingWalletProvider();
    final profileProvider = _RecordingProfileProvider(
      account: 'google-user-existing',
      authenticatedWallets: const <String>['wallet-existing-123'],
    );
    final context = await _pumpPostAuthContext(
      tester,
      profileProvider,
      walletProvider: walletProvider,
    );

    final result = await const PostAuthCoordinator().complete(
      context: context,
      origin: AuthOrigin.googleOnboarding,
      embedded: true,
      payload: const <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'token': 'initial-token',
          'requiresWalletSetup': false,
          'isNewUser': false,
          'user': <String, dynamic>{
            'id': 'google-user-existing',
            'email': 'existing@example.com',
            'walletAddress': 'wallet-existing-123',
          },
        },
      },
      walletAddress: 'wallet-existing-123',
      onStageChanged: (_) {},
    );

    expect(result.completed, isTrue);
    expect(walletProvider.createWalletCalls, 0);
    expect(profileProvider.walletLoads, 0);
  });

  testWidgets('Wallet post-auth still allows wallet auto-register',
      (tester) async {
    final profileProvider = _RecordingProfileProvider();
    final context = await _pumpPostAuthContext(tester, profileProvider);

    await const PostAuthCoordinator().complete(
      context: context,
      origin: AuthOrigin.wallet,
      payload: const <String, dynamic>{
        'data': {
          'user': {
            'id': 'wallet-user-1',
            'walletAddress': 'wallet-explicit-1',
          },
        },
      },
      walletAddress: 'wallet-explicit-1',
      modalReauth: true,
      onStageChanged: (_) {},
    );

    expect(profileProvider.authenticatedLoads, 0);
    expect(profileProvider.walletLoads, 1);
    expect(profileProvider.lastAllowWalletAutoRegister, isTrue);
  });

  test('onboarding google code login sends onboarding origin to code endpoint',
      () async {
    final api = BackendApiService();
    String? requestPath;
    Map<String, dynamic>? sentBody;

    api.setHttpClient(
      MockClient((request) async {
        requestPath = request.url.path;
        sentBody = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        return http.Response(
          '{"success":true,"data":{"token":"jwt-token","isNewUser":true}}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await loginWithGoogleWalletRecovery(
      api: api,
      googleResult: GoogleAuthResult(
        idToken: '',
        serverAuthCode: 'google-server-code',
        email: '',
        displayName: null,
      ),
      walletAddress: 'wallet-onboarding-1',
      createSignerBackedWallet: () async => 'wallet-created-123',
      origin: 'onboarding',
    );

    expect(result['success'], isTrue);
    expect(requestPath, '/api/auth/login/google/code');
    expect(sentBody?['origin'], 'onboarding');
    expect(sentBody?['walletAddress'], 'wallet-onboarding-1');
    expect(sentBody?['code'], 'google-server-code');
    expect(sentBody?.containsKey('idToken'), isFalse);
  });

  test('id token login uses id-token endpoint even when auth code exists',
      () async {
    final api = BackendApiService();
    String? requestPath;
    Map<String, dynamic>? sentBody;

    api.setHttpClient(
      MockClient((request) async {
        requestPath = request.url.path;
        sentBody = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        return http.Response(
          '{"success":true,"data":{"token":"jwt-token"}}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await loginWithGoogleWalletRecovery(
      api: api,
      googleResult: GoogleAuthResult(
        idToken: 'google-id-token',
        serverAuthCode: 'google-server-code',
        email: 'id-token-user@example.com',
        displayName: 'ID Token User',
      ),
      walletAddress: null,
      createSignerBackedWallet: () async => 'wallet-created-123',
    );

    expect(result['success'], isTrue);
    expect(requestPath, '/api/auth/login/google');
    expect(sentBody?['idToken'], 'google-id-token');
    expect(sentBody?['origin'], 'signin');
    expect(sentBody?.containsKey('code'), isFalse);
  });

  test('google login fails locally when no credential is returned', () async {
    final api = BackendApiService();

    expect(
      () => loginWithGoogleWalletRecovery(
        api: api,
        googleResult: GoogleAuthResult(
          idToken: '',
          serverAuthCode: '',
          email: '',
          displayName: null,
        ),
        walletAddress: null,
        createSignerBackedWallet: () async => 'wallet-created-123',
      ),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('Google sign-in did not return credentials'),
        ),
      ),
    );
  });

  test(
      'existing google login with linked_auth wallet does not provision a wallet',
      () async {
    final api = BackendApiService();
    var walletProvisionCalls = 0;
    String? sentWalletAddress;

    api.setHttpClient(
      MockClient((request) async {
        final decoded =
            Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        sentWalletAddress = decoded['walletAddress']?.toString();
        return http.Response(
          '{"success":true,"data":{"token":"jwt-token"}}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await loginWithGoogleWalletRecovery(
      api: api,
      googleResult: GoogleAuthResult(
        idToken: 'google-id-token',
        email: 'existing-user@example.com',
        displayName: 'Existing User',
      ),
      walletAddress: 'linked_auth:placeholder',
      createSignerBackedWallet: () async {
        walletProvisionCalls += 1;
        return 'wallet-created-123';
      },
    );

    expect(result['success'], isTrue);
    expect(sentWalletAddress, isNull);
    expect(walletProvisionCalls, 0);
  });

  test('passes real wallet through on the first backend attempt', () async {
    final api = BackendApiService();
    String? sentWalletAddress;

    api.setHttpClient(
      MockClient((request) async {
        final decoded =
            Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        sentWalletAddress = decoded['walletAddress']?.toString();
        return http.Response(
          '{"success":true,"data":{"token":"jwt-token"}}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await loginWithGoogleWalletRecovery(
      api: api,
      googleResult: GoogleAuthResult(
        idToken: 'google-id-token',
        email: 'wallet-user@example.com',
        displayName: 'Wallet User',
      ),
      walletAddress: ' wallet-existing-123 ',
      createSignerBackedWallet: () async => 'wallet-created-123',
    );

    expect(result['success'], isTrue);
    expect(sentWalletAddress, 'wallet-existing-123');
  });

  test('provisions and retries only after backend requires wallet', () async {
    final api = BackendApiService();
    var loginAttempts = 0;
    String? firstWalletAddress;
    String? secondWalletAddress;
    String? firstDisplayName;
    String? secondDisplayName;
    var walletProvisionCalls = 0;

    api.setHttpClient(
      MockClient((request) async {
        if (request.url.path != '/api/auth/login/google') {
          return http.Response('Not found', 404);
        }

        final decoded =
            Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        loginAttempts += 1;
        final walletAddress = decoded['walletAddress']?.toString();
        final displayName = (decoded['displayName'] ?? '').toString();
        if (loginAttempts == 1) {
          firstWalletAddress = walletAddress;
          firstDisplayName = displayName;
          return http.Response(
            '{"success":false,"errorCode":"WALLET_REQUIRED_FOR_NEW_ACCOUNT"}',
            400,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }

        secondWalletAddress = walletAddress;
        secondDisplayName = displayName;
        return http.Response(
          '{"success":true,"data":{"token":"jwt-token"}}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    final result = await loginWithGoogleWalletRecovery(
      api: api,
      googleResult: GoogleAuthResult(
        idToken: 'google-id-token',
        email: 'new-user@example.com',
        displayName: 'New User',
      ),
      walletAddress: null,
      createSignerBackedWallet: () async {
        walletProvisionCalls += 1;
        return 'wallet-created-123';
      },
    );

    expect(result['success'], isTrue);
    expect(loginAttempts, 2);
    expect(firstWalletAddress, isNull);
    expect(secondWalletAddress, 'wallet-created-123');
    expect(firstDisplayName, 'New User');
    expect(secondDisplayName, 'New User');
    expect(walletProvisionCalls, 1);
  });

  test('does not retry google login for non-wallet backend errors', () async {
    final api = BackendApiService();
    var walletProvisionCalls = 0;

    api.setHttpClient(
      MockClient((request) async {
        return http.Response(
          '{"success":false,"errorCode":"GOOGLE_EMAIL_MISSING"}',
          400,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    await expectLater(
      () => loginWithGoogleWalletRecovery(
        api: api,
        googleResult: GoogleAuthResult(
          idToken: 'google-id-token',
          email: 'new-user@example.com',
          displayName: 'New User',
        ),
        walletAddress: null,
        createSignerBackedWallet: () async {
          walletProvisionCalls += 1;
          return 'wallet-created-123';
        },
      ),
      throwsA(isA<BackendApiRequestException>()),
    );
    expect(walletProvisionCalls, 0);
  });

  test('throws if provisioned wallet is empty after wallet requirement',
      () async {
    final api = BackendApiService();

    api.setHttpClient(
      MockClient((request) async {
        return http.Response(
          '{"success":false,"errorCode":"WALLET_REQUIRED_FOR_NEW_ACCOUNT"}',
          400,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    await expectLater(
      () => loginWithGoogleWalletRecovery(
        api: api,
        googleResult: GoogleAuthResult(
          idToken: 'google-id-token',
          email: 'new-user@example.com',
          displayName: 'New User',
        ),
        walletAddress: null,
        createSignerBackedWallet: () async => ' ',
      ),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('Signer-backed wallet provisioning failed'),
        ),
      ),
    );
  });

  test('throws if provisioned wallet is linked_auth after wallet requirement',
      () async {
    final api = BackendApiService();

    api.setHttpClient(
      MockClient((request) async {
        return http.Response(
          '{"success":false,"errorCode":"WALLET_REQUIRED_FOR_NEW_ACCOUNT"}',
          400,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    await expectLater(
      () => loginWithGoogleWalletRecovery(
        api: api,
        googleResult: GoogleAuthResult(
          idToken: 'google-id-token',
          email: 'new-user@example.com',
          displayName: 'New User',
        ),
        walletAddress: null,
        createSignerBackedWallet: () async => 'linked_auth:newplaceholder',
      ),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('Signer-backed wallet provisioning failed'),
        ),
      ),
    );
  });
}
