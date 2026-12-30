import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';

/// A published test phrase: no wallet of a person belongs to it.
const _phrase = 'abandon abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon abandon about';
const _account = 'account-a';
const _otherWallet = 'So11111111111111111111111111111111111111112';

class _Coordinator implements AuthSessionCoordinator {
  final List<AuthFailureContext> failures = [];
  bool resolving = false;

  @override
  bool get isResolving => resolving;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    failures.add(context);
    return const AuthReauthResult(AuthReauthOutcome.notEnabled);
  }

  @override
  Future<AuthReauthResult?> waitForResolution() =>
      resolving ? Completer<AuthReauthResult?>().future : Future.value();

  @override
  void reset() {}
}

String _token(String account, {String? wallet, String? level, int? exp}) =>
    'e30.${base64Url.encode(utf8.encode(jsonEncode({
              'id': account,
              if (wallet != null) 'walletAddress': wallet,
              if (level != null) 'authLevel': level,
              'exp': exp ?? 2100000000,
            }))).replaceAll('=', '')}.test';

/// Which wallet may sign for the session, on the real transport.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final api = BackendApiService();
  late _Coordinator coordinator;
  late WalletProvider wallet;
  late String own;
  late List<String> paths;
  // The account and wallet the login answers with.
  late String loginToken;
  FutureOr<http.Response> Function()? profile;

  http.Response json(Object body) => http.Response(jsonEncode(body), 200);
  http.Response profileOf(String account, String? address) => json({
        'success': true,
        'data': {'userId': account, 'walletAddress': address},
      });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    WalletProvider.resetMnemonicCacheIntentForTesting();
    api
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null)
      ..setPreferredWalletAddress(null)
      ..bindAuthCoordinator(coordinator = _Coordinator());
    final solana = SolanaWalletService();
    final keys = await solana.derivePreferredKeyPair(_phrase);
    solana.setActiveKeyPair(keys.hdKeyPair);
    own = keys.address;
    wallet = WalletProvider(solanaWalletService: solana, deferInit: true)
      ..setCurrentWalletAddressForTesting(own);
    addTearDown(wallet.dispose);
    paths = [];
    profile = null;
    loginToken = _token(_account, wallet: own, level: 'wallet_signed');
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      paths.add(path);
      if (path.endsWith('/api/profiles/me') && profile != null) {
        return profile!();
      }
      if (path.endsWith('/api/auth/challenge')) {
        return json({'message': 'test challenge'});
      }
      if (path.endsWith('/api/auth/login')) return json({'token': loginToken});
      return http.Response('{}', 404);
    }));
  });
  tearDown(() => api
    ..setAuthTokenForTesting(null)
    ..setPreferredWalletAddress(null));

  Iterable<String> signIns() =>
      paths.where((path) => path.contains('/api/auth/'));

  /// The wallet was refused: nothing asked, and the session is as it was.
  void expectSessionLeftAlone(String token) {
    expect(signIns(), isEmpty);
    expect(api.getAuthToken(), token);
    expect(api.preferredWalletForTesting ?? '', isEmpty,
        reason: 'another wallet named here would end the session later');
    expect(coordinator.failures, isEmpty);
  }

  group('a signed-in account', () {
    test('without a wallet is not replaced by a wallet on the device',
        () async {
      final token = _token(_account);
      await api.setAuthToken(token);
      profile = () => profileOf(_account, null);

      expect(
          await wallet.ensureBackendSessionForActiveSigner(walletAddress: own),
          isFalse);
      expectSessionLeftAlone(token);

      // The next request of the account still goes out as the account.
      await api.getMyProfile();
      expect(api.getAuthToken(), token);
    });

    test('with another wallet is not replaced, by token or by profile',
        () async {
      for (final named in [_otherWallet, null]) {
        final token = _token(_account, wallet: named);
        await api.setAuthToken(token);
        profile = () => profileOf(_account, _otherWallet);

        expect(await wallet.ensureBackendSessionForActiveSigner(), isFalse);
        expect(
            await wallet.ensureBackendSessionForActiveSigner(
                allowUnauthenticatedSignIn: true),
            isFalse,
            reason: 'the explicit wallet sign-in is for nobody signed in');
        expectSessionLeftAlone(token);
      }
    });

    test('upgrades with its own wallet, named by the token or the profile',
        () async {
      for (final named in [own, null]) {
        await api.clearAuth();
        paths.clear();
        await api.setAuthToken(_token(_account, wallet: named));
        profile = () => profileOf(_account, own);

        expect(await wallet.ensureBackendSessionForActiveSigner(), isTrue);
        expect(paths.where((path) => path.endsWith('/login')), hasLength(1));
        expect(api.getAuthToken(), loginToken);
      }
    });

    test('is not replaced by the answer for another account', () async {
      final token = _token(_account, wallet: own);
      await api.setAuthToken(token);
      loginToken = _token('account-b', wallet: own, level: 'wallet_signed');

      expect(await wallet.ensureBackendSessionForActiveSigner(), isFalse);
      expect(api.getAuthToken(), token);
    });

    test('whose profile cannot be read is not signed over', () async {
      final token = _token(_account);
      await api.setAuthToken(token);
      for (final answer in <FutureOr<http.Response> Function()>[
        () => throw http.ClientException('offline'),
        () => http.Response('{}', 503),
        () => profileOf('account-b', own),
      ]) {
        profile = answer;
        expect(await api.readAccountWallet(), isNull,
            reason: 'not known is not the same as no wallet');
        expect(await wallet.ensureBackendSessionForActiveSigner(), isFalse);
        expectSessionLeftAlone(token);
      }
    });
  });

  group('without a session', () {
    test('a wallet signs in only when a person asked for it', () async {
      expect(await wallet.ensureBackendSessionForActiveSigner(), isFalse);
      expect(paths, isEmpty);
      expect(api.getAuthToken(), isNull);

      expect(
          await wallet.ensureBackendSessionForActiveSigner(
              allowUnauthenticatedSignIn: true),
          isTrue);
      expect(api.getAuthToken(), loginToken);
    });

    test('a session that ran out does not lock the wallet sign-in', () async {
      await api.setAuthToken(_token(_account, exp: 1000000000));

      expect(
          await wallet.ensureBackendSessionForActiveSigner(
              allowUnauthenticatedSignIn: true),
          isTrue);
      expect(api.getAuthToken(), loginToken);
    });
  });

  group('the account wallet', () {
    test('is empty for an account without one, whatever stands in its place',
        () async {
      await api.setAuthToken(_token(_account));
      for (final value in [null, '', _account, 'person@example.test']) {
        profile = () => profileOf(_account, value);
        expect(await api.readAccountWallet(), isEmpty);
      }
    });

    test('is not waited for while the app is being unlocked', () async {
      await api.setAuthToken(_token(_account));
      coordinator.resolving = true;

      expect(
          await api
              .readAccountWallet()
              .timeout(const Duration(seconds: 1), onTimeout: () => 'waited'),
          isNull);
    });

    test('of an answer that comes after an account change is dropped',
        () async {
      await api.setAuthToken(_token(_account));
      final asked = Completer<void>();
      final answer = Completer<http.Response>();
      profile = () {
        asked.complete();
        return answer.future;
      };
      final read = api.readAccountWallet();
      await asked.future;
      await api.setAuthToken(_token('account-b'));
      answer.complete(profileOf(_account, own));

      expect(await read, isNull);
    });
  });
}
