import 'package:art_kubus/utils/auth_wallet_result_normalizer.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import '../support/two_factor_answers.dart';
import '../support/account_session_fixture.dart';
import '../helpers/secure_storage_absent.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/testing.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

String _jwtWithWallet(String walletAddress) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(<String, Object?>{
        'walletAddress': walletAddress,
        'sub': 'test-user',
        'exp': (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600,
      })))
      .replaceAll('=', '');
  return 'e30.$payload.';
}

/// A signer whose sign-in the server answers with the second step.
class _SecondStepWallet extends WalletProvider {
  _SecondStepWallet({this.held = false}) : super(deferInit: true);

  /// An earlier attempt already holds the question.
  bool held;
  int signIns = 0;

  @override
  String? get currentWalletAddress => 'wallet-made-up';

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    signIns++;
    held = true;
    return false;
  }

  @override
  TwoFactorRequiredException? takeSecondStepChallenge(String walletAddress) {
    if (!held) return null;
    held = false;
    return TwoFactorRequiredException(
      attempt: AuthAttempt(),
      pendingToken: samplePendingToken,
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      firstFactor: TwoFactorFirstFactor.wallet,
      methods: const {'totp', 'recovery_code'},
      recovery: const <String, dynamic>{},
    );
  }
}

/// The signer signs in by itself, without a second step.
class _DirectSigner extends WalletProvider {
  _DirectSigner() : super(deferInit: true);

  @override
  String? get currentWalletAddress => 'wallet-made-up';

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    await BackendApiService().loginWithWallet(
        walletAddress: 'wallet-made-up', signature: 's', message: 'm');
    return true;
  }

  @override
  TwoFactorRequiredException? takeSecondStepChallenge(String walletAddress) =>
      null;
}

/// The profile answers nobody, before and after the wallet is linked.
class _UnreadProfile extends ProfileProvider {
  @override
  Future<void> loadAuthenticatedProfile() async =>
      throw Exception('temporarily unavailable');
}

class _LinkingSigner extends WalletProvider {
  _LinkingSigner() : super(deferInit: true);

  @override
  bool get canTransact => true;

  @override
  String? get currentWalletAddress => 'wallet-made-up';
}

Widget _buildApp({
  required ConnectWallet child,
}) {
  return ChangeNotifierProvider<WalletProvider>(
    create: (_) => WalletProvider(deferInit: true),
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    ),
  );
}

dynamic _state(WidgetTester tester) {
  return tester.state(find.byType(ConnectWallet)) as dynamic;
}

Map<String, dynamic> _dataUser(Object? payload) {
  final map = payload as Map<String, dynamic>;
  final data = map['data'] as Map<String, dynamic>;
  return data['user'] as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('debugBuildWalletAuthPayload builds standard user payload',
      (tester) async {
    await tester.pumpWidget(
      _buildApp(
        child: const ConnectWallet(embedded: true),
      ),
    );

    final payload = _state(tester).debugBuildWalletAuthPayload(' wallet-1 ');
    expect(_dataUser(payload)['walletAddress'], 'wallet-1');
  });

  testWidgets('debugBuildWalletAuthPayload preserves response data and user',
      (tester) async {
    await tester.pumpWidget(
      _buildApp(
        child: const ConnectWallet(embedded: true),
      ),
    );

    final payload = _state(tester).debugBuildWalletAuthPayload(
      'wallet-2',
      response: const <String, dynamic>{
        'token': 'token-value',
        'data': <String, dynamic>{
          'source': 'backend',
          'user': <String, dynamic>{'id': 'u1'},
        },
      },
      user: const <String, dynamic>{'displayName': 'Artist'},
    ) as Map<String, dynamic>;

    expect(payload['token'], 'token-value');
    expect((payload['data'] as Map<String, dynamic>)['source'], 'backend');
    final user = _dataUser(payload);
    expect(user['id'], 'u1');
    expect(user['displayName'], 'Artist');
    expect(user['walletAddress'], 'wallet-2');
  });

  testWidgets('auth-entry close returns a Map payload', (tester) async {
    Object? completedResult;
    await tester.pumpWidget(
      _buildApp(
        child: ConnectWallet(
          embedded: true,
          telemetryAuthFlow: 'sign_in',
          onFlowComplete: (result) {
            completedResult = result;
          },
        ),
      ),
    );

    expect(_state(tester).debugIsAuthEntryFlow, isTrue);
    _state(tester).debugCloseSuccessfulAuthFlow(walletAddress: 'wallet-3');

    expect(completedResult, isA<Map<String, dynamic>>());
    expect(_dataUser(completedResult)['walletAddress'], 'wallet-3');
  });

  testWidgets('authInline is treated as auth-entry flow', (tester) async {
    Object? completedResult;
    await tester.pumpWidget(
      _buildApp(
        child: ConnectWallet(
          embedded: true,
          authInline: true,
          onFlowComplete: (result) {
            completedResult = result;
          },
        ),
      ),
    );

    expect(_state(tester).debugIsAuthEntryFlow, isTrue);
    _state(tester).debugCloseSuccessfulAuthFlow(walletAddress: 'wallet-4');

    expect(completedResult, isA<Map<String, dynamic>>());
    expect(_dataUser(completedResult)['walletAddress'], 'wallet-4');
  });

  testWidgets(
      'auth-entry connected close with a backend session returns current '
      'wallet payload', (tester) async {
    BackendApiService()
        .setAuthTokenForTesting(_jwtWithWallet('wallet-connected'));
    addTearDown(() => BackendApiService().setAuthTokenForTesting(null));

    Object? completedResult;
    await tester.pumpWidget(
      _buildApp(
        child: ConnectWallet(
          embedded: true,
          authInline: true,
          onFlowComplete: (result) {
            completedResult = result;
          },
        ),
      ),
    );
    Provider.of<WalletProvider>(
      tester.element(find.byType(ConnectWallet)),
      listen: false,
    ).setCurrentWalletAddressForTesting('wallet-connected');

    _state(tester).debugCloseConnectedWalletFlow();
    await tester.pump();

    expect(completedResult, isA<Map<String, dynamic>>());
    expect(_dataUser(completedResult)['walletAddress'], 'wallet-connected');
  });

  testWidgets(
      'auth-entry connected close WITHOUT a backend session never completes '
      'as auth success', (tester) async {
    BackendApiService().setAuthTokenForTesting(null);

    Object? completedResult;
    var completions = 0;
    await tester.pumpWidget(
      _buildApp(
        child: ConnectWallet(
          embedded: true,
          authInline: true,
          onFlowComplete: (result) {
            completions += 1;
            completedResult = result;
          },
        ),
      ),
    );
    Provider.of<WalletProvider>(
      tester.element(find.byType(ConnectWallet)),
      listen: false,
    ).setCurrentWalletAddressForTesting('wallet-connected');

    _state(tester).debugCloseConnectedWalletFlow();
    await tester.pump();
    await tester.pump();

    // A connected signer alone is not authentication: the flow stays open
    // with a retry state instead of handing a success payload to the caller.
    expect(completions, 0);
    expect(completedResult, isNull);
  });

  testWidgets('non-auth success close preserves response behavior',
      (tester) async {
    Object? completedResult;
    const response = <String, dynamic>{'status': 'connected'};
    await tester.pumpWidget(
      _buildApp(
        child: ConnectWallet(
          embedded: true,
          onFlowComplete: (result) {
            completedResult = result;
          },
        ),
      ),
    );

    expect(_state(tester).debugIsAuthEntryFlow, isFalse);
    _state(tester).debugCloseSuccessfulAuthFlow(
      walletAddress: 'wallet-5',
      response: response,
    );

    expect(completedResult, response);
  });

  setUp(() {
    DeviceIdentityService.instance = DeviceIdentityService();
    BackendApiService().resetCredentialStoreForTesting();
  });

  for (final unreadable in [false, true]) {
    testWidgets(
        'linking with an old sign-in confirms once and goes on'
        '${unreadable ? ', also when the profile does not load again' : ''}',
        (tester) async {
      installEmptySecureStorage();
      SharedPreferences.setMockInitialValues({
        'secure_account_email': 'person@example.test',
        'secure_account_status_cache_v1': confirmationStatus(),
      });
      // Even a signer of the account's own wallet is not offered while linking.
      final token = AccountSessionFixture.jwt(
          accountId: 'sample', wallet: 'wallet-made-up');
      var binds = 0;
      BackendApiService()
        ..resetCredentialStoreForTesting()
        ..setAuthTokenForTesting(token)
        ..setHttpClient(MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/auth/bind-wallet') {
            return ++binds == 1
                ? reauthRequired()
                : jsonAnswer(200, {
                    'success': true,
                    'data': {'token': token},
                  });
          }
          if (path == '/api/profiles/me') {
            return jsonAnswer(200, {
              'success': true,
              'data': {'id': 'sample', 'walletAddress': 'wallet-made-up'},
            });
          }
          if (path == '/api/auth/login/email') {
            return jsonAnswer(200, {
              'success': true,
              'data': {
                'token': token,
                'user': {'id': 'sample'},
              },
            });
          }
          return jsonAnswer(404, {'success': false});
        }));
      addTearDown(AccountSessionFixture.end);
      Object? completed;

      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<WalletProvider>(
            create: (_) => _LinkingSigner(),
          ),
          ChangeNotifierProvider<ProfileProvider>(
              create: (_) => unreadable ? _UnreadProfile() : ProfileProvider()),
          ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider()),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: ConnectWallet(
              embedded: true,
              authenticatedAccountLinkingOnly: true,
              onFlowComplete: (result) => completed = result,
            ),
          ),
        ),
      ));
      await tester.pump();

      _state(tester).debugCloseConnectedWalletFlow();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(
          find.text(
              AppLocalizations.of(tester.element(find.byType(ConnectWallet)))!
                  .reauthSheetWalletAction),
          findsNothing);
      await confirmWithPassword(tester);
      await tester.pump(const Duration(seconds: 8));

      expect(binds, 2);
      expect((completed! as Map)['walletAddress'], 'wallet-made-up');
      expect(
          find.text(
              AppLocalizations.of(tester.element(find.byType(ConnectWallet)))!
                  .authWalletSignInFailed),
          findsNothing,
          reason: 'the wallet is linked');
    });
  }

  for (final (held, walletless) in [
    (false, false),
    (true, false),
    (true, true)
  ]) {
    testWidgets(
        'wallet sign-in asks for the code '
        '${held ? 'already held, without signing again' : 'it met'} (walletless: $walletless)',
        (tester) async {
      installEmptySecureStorage();
      SharedPreferences.setMockInitialValues({});
      DeviceIdentityService.instance = DeviceIdentityService();
      final api = BackendApiService()..resetCredentialStoreForTesting();
      api.setAuthTokenForTesting(
          walletless ? AccountSessionFixture.jwt() : null);
      addTearDown(AccountSessionFixture.end);
      final epoch = api.authSessionEpoch;
      final token = _jwtWithWallet('wallet-made-up');
      // The server's own envelope: a message goes with a success.
      api.setHttpClient(MockClient((_) async => jsonAnswer(200, {
            'success': true,
            'message': 'Login successful',
            'data': {
              'token': token,
              'user': {'id': 'test-user'}
            },
          })));
      Object? completed;
      final wallet = _SecondStepWallet(held: held);
      var completions = 0;
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          // The code page carries the entry pages' theme and language controls.
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<LocaleProvider>(
              create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: ConnectWallet(
              embedded: true,
              authInline: true,
              onFlowComplete: (answer) {
                completed = answer;
                completions++;
              },
            ),
          ),
        ),
      ));

      _state(tester).debugCloseConnectedWalletFlow();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
      expect(wallet.signIns, held ? 0 : 1);
      expect(completions, 0);
      await tester.enterText(find.byType(TextField), '123456');
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(completions, 1);
      expect(api.getAuthToken(), token);
      final normalized = await normalizeWalletAuthResult(
          routeResult: completed,
          api: api,
          expectedSessionEpoch: epoch,
          hadAuthBeforeOpen: walletless);
      expect(normalized.isSuccess, isTrue);
      expect(normalized.walletAddress, 'wallet-made-up');
      expect(api.authAccountKey, 'test-user');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(days: 1));
    });
  }

  for (final walletless in [false, true]) {
    testWidgets(
        'a signer that signs in at once is accepted by the page that opened '
        'the flow (walletless: $walletless)', (tester) async {
      installEmptySecureStorage();
      SharedPreferences.setMockInitialValues({});
      DeviceIdentityService.instance = DeviceIdentityService();
      final api = BackendApiService()..resetCredentialStoreForTesting();
      api.setAuthTokenForTesting(
          walletless ? AccountSessionFixture.jwt() : null);
      addTearDown(AccountSessionFixture.end);
      final epoch = api.authSessionEpoch;
      final token = _jwtWithWallet('wallet-made-up');
      api.setHttpClient(MockClient((_) async => jsonAnswer(200, {
            'success': true,
            'message': 'Login successful',
            'data': {
              'token': token,
              'user': {'id': 'test-user'}
            },
          })));
      Object? completed;
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<WalletProvider>(
              create: (_) => _DirectSigner()),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: ConnectWallet(
              embedded: true,
              authInline: true,
              onFlowComplete: (answer) => completed = answer,
            ),
          ),
        ),
      ));

      _state(tester).debugCloseConnectedWalletFlow();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(api.getAuthToken(), token);
      final normalized = await normalizeWalletAuthResult(
          routeResult: completed,
          api: api,
          expectedSessionEpoch: epoch,
          hadAuthBeforeOpen: walletless);
      expect(normalized.reason, isNull);
      expect(normalized.walletAddress, 'wallet-made-up');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(days: 1));
    });
  }
}
