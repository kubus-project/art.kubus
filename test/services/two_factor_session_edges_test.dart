import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';

class _Coordinator implements AuthSessionCoordinator {
  final List<AuthFailureContext> failures = [];

  @override
  bool get isResolving => false;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    failures.add(context);
    return const AuthReauthResult(AuthReauthOutcome.notEnabled);
  }

  @override
  Future<AuthReauthResult?> waitForResolution() async => null;

  @override
  void reset() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;
  late _Coordinator coordinator;
  late List<String> paths;
  var lifetime = 300;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    api = BackendApiService()..resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(null);
    coordinator = _Coordinator();
    api.bindAuthCoordinator(coordinator);
    paths = [];
    lifetime = 300;
    api.setHttpClient(MockClient((request) async {
      paths.add(request.url.path);
      return switch (request.url.path) {
        '/api/auth/challenge' => jsonAnswer(200, {
            'success': true,
            'data': {
              'message': 'made-up message',
              'challenge': 'made-up message',
              'nonce': 'n',
              'expiresAt': '2027-01-01T00:00:00Z',
            },
          }),
        '/api/auth/login' => twoFactorChallenge(expiresInSeconds: lifetime),
        '/api/auth/two-factor/recovery-codes' => reauthRequired(),
        _ => jsonAnswer(404, {'success': false}),
      };
    }));
  });
  tearDown(() => api.setAuthTokenForTesting(null));

  test('an old sign-in is not an ended session', () async {
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'sample'));

    await expectLater(api.regenerateTwoFactorRecoveryCodes(code: '123456'),
        throwsA(predicate<Object>(isRecentSignInRequired)));

    expect(coordinator.failures, isEmpty);
  });

  test('signing out forgets the question for the second step', () async {
    const wallet = 'So11111111111111111111111111111111111111112';
    var signed = 0;
    Future<void> attempt() => api
        .ensureSessionForActiveSigner(
          walletAddress: wallet,
          allowUnauthenticatedSignIn: true,
          signMessage: (_) async {
            signed++;
            return 'made-up-signature';
          },
        )
        .then((_) {}, onError: (_) {});

    await attempt();
    await api.clearAuth();
    await attempt();

    expect(signed, 2);
  });

  test('signing out forgets the question the wallet holds', () async {
    const mnemonic = 'abandon abandon abandon abandon abandon abandon abandon '
        'abandon abandon abandon abandon about';
    final solana = SolanaWalletService();
    final derived = await solana.derivePreferredKeyPair(mnemonic);
    solana.setActiveKeyPair(derived.hdKeyPair);
    final provider =
        WalletProvider(solanaWalletService: solana, deferInit: true)
          ..setCurrentWalletAddressForTesting(derived.address);
    addTearDown(provider.dispose);
    await api.askingSecondStep(() =>
        provider.ensureBackendSessionForActiveSigner(
            walletAddress: derived.address, allowUnauthenticatedSignIn: true));
    expect(paths, contains('/api/auth/login'));

    await api.clearAuth();

    expect(provider.takeSecondStepChallenge(derived.address), isNull);
  });

  test('the held question ends with the challenge and asks to sign in again',
      () async {
    const wallet = 'So11111111111111111111111111111111111111112';
    lifetime = 0;
    var signed = 0;
    Future<Object?> attempt() => api
        .ensureSessionForActiveSigner(
          walletAddress: wallet,
          allowUnauthenticatedSignIn: true,
          signMessage: (_) async {
            signed++;
            return 'made-up-signature';
          },
        )
        .then<Object?>((_) => null, onError: (Object error) => error);

    expect(await attempt(), isA<TwoFactorRequiredException>());
    final later = await attempt();
    await attempt();

    expect(later, isNot(isA<TwoFactorRequiredException>()));
    expect('$later', contains('Sign in again'));
    expect(signed, 1, reason: 'nothing is signed again on its own');
    expect(coordinator.failures, hasLength(2),
        reason: 'once for the question, once when it ended');
  });
}
