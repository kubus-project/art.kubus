import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

const _viewerA = 'synthetic_follow_viewer_a';
const _followTarget = 'synthetic_follow_target';
const _tokenA = 'synthetic-account-token-a';
const _tokenB = 'synthetic-account-token-b';

class _FakeWalletService extends SolanaWalletService {
  @override
  bool get hasActiveKeyPair => true;

  @override
  String? get activePublicKey => _viewerA;

  @override
  Future<String> signMessageBase64(String messageBase64) async =>
      base64Encode(utf8.encode('synthetic-signature:$messageBase64'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;
  late PublicActionOutboxService outbox;
  String? currentViewerWallet;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService();
    outbox = PublicActionOutboxService();
    currentViewerWallet = _viewerA;
    await PublicFallbackService().resetForTesting();
    await outbox.resetForTesting();
    outbox.bindSigner(
      walletService: _FakeWalletService(),
      walletAddressResolver: () => currentViewerWallet,
    );
    await outbox.initialize();
    api.setPreferredWalletAddress(null);
    api.setAuthTokenForTesting(null);
  });

  tearDown(() async {
    api.setHttpClient(http.Client());
    api.setPreferredWalletAddress(null);
    api.setAuthTokenForTesting(null);
    await outbox.resetForTesting();
    await PublicFallbackService().resetForTesting();
  });

  test('queues an offline follow while viewer A still owns the signer',
      () async {
    api.refreshAuthSessionForTesting(
      'synthetic.${base64Url.encode(utf8.encode(jsonEncode(<String, String>{
            'id': '40000000-0000-4000-8000-0000000000a0',
            'walletAddress': _viewerA,
          })))}.synthetic',
    );
    api.setHttpClient(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/community/follow/$_followTarget');
        throw http.ClientException('synthetic offline', request.url);
      }),
    );

    await api.followUserWithResponse(_followTarget);

    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList('public_action_outbox_v1_$_viewerA');
    expect(queue, hasLength(1));
    final record = Map<String, dynamic>.from(
      jsonDecode(queue!.single) as Map,
    );
    expect(record['actionType'], 'follow');
    expect(record['entityType'], 'profile');
    expect(record['entityId'], _followTarget);
    expect(record['walletAddress'], _viewerA);
    expect(record['publicKey'], _viewerA);
  });

  test(
    'does not queue viewer A in walletless viewer B after A request fails offline',
    () async {
      final requestStarted = Completer<http.Request>();
      final failRequest = Completer<void>();
      api.refreshAuthSessionForTesting(_tokenA);
      api.setHttpClient(
        MockClient((request) async {
          requestStarted.complete(request);
          await failRequest.future;
          throw http.ClientException('synthetic offline', request.url);
        }),
      );

      final follow = api.followUserWithResponse(_followTarget);
      final request = await requestStarted.future;
      currentViewerWallet = null;
      api.refreshAuthSessionForTesting(_tokenB);
      failRequest.complete();

      Object? transportFailure;
      try {
        await follow;
      } on http.ClientException catch (error) {
        transportFailure = error;
      } on StateError catch (error) {
        transportFailure = error;
      }

      expect(request.method, 'POST');
      expect(request.url.path, '/api/community/follow/$_followTarget');
      final authorization = request.headers.entries
          .singleWhere(
            (entry) => entry.key.toLowerCase() == 'authorization',
          )
          .value;
      expect(
        authorization,
        'Bearer $_tokenA',
      );

      expect(
        await outbox.hasQueuedFollowForTarget(_followTarget),
        isFalse,
        reason: 'viewer B must not observe viewer A\'s in-flight follow',
      );
      final prefs = await SharedPreferences.getInstance();
      final queuedKeys = prefs
          .getKeys()
          .where((key) => key.startsWith('public_action_outbox_v1_'))
          .toList(growable: false);
      expect(
        queuedKeys,
        isEmpty,
        reason:
            'viewer B is walletless; the retained viewer A signer cannot own this failed request',
      );
      expect(outbox.queuedActionCount, 0);
      expect(
        transportFailure,
        anyOf(isA<http.ClientException>(), isA<StateError>()),
      );
    },
  );

  test('an opaque session cannot reuse the previous wallet to queue', () async {
    api.refreshAuthSessionForTesting(_tokenA);
    api.refreshAuthSessionForTesting(_tokenB);
    var requests = 0;
    api.setHttpClient(
      MockClient((request) async {
        requests++;
        expect(request.headers['authorization'], 'Bearer $_tokenB');
        throw http.ClientException('synthetic offline', request.url);
      }),
    );

    Object? failure;
    try {
      await api.followUserWithResponse(_followTarget);
    } on http.ClientException catch (error) {
      failure = error;
    } on StateError catch (error) {
      failure = error;
    }
    expect(requests, 1);
    expect(await outbox.hasQueuedFollowForTarget(_followTarget), isFalse);
    expect(outbox.queuedActionCount, 0);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('public_action_outbox_v1_$_viewerA'), isNull);
    expect(failure, anyOf(isA<http.ClientException>(), isA<StateError>()));
  });

  group('a follow answered 401', () {
    Future<List<String?>> followThrough(String restoredSession) async {
      final sent = <String?>[];
      api.refreshAuthSessionForTesting(
        AccountSessionFixture.jwt(accountId: 'viewer-a', wallet: _viewerA),
      );
      api.setHttpClient(
        MockClient((request) async {
          if (request.url.path == '/api/community/follow/$_followTarget') {
            sent.add(request.headers['authorization'] ??
                request.headers['Authorization']);
          }
          return sent.length < 2
              ? http.Response('{"success":false}', 401)
              : http.Response('{"success":true,"isFollowing":true}', 200);
        }),
      );
      api.bindAuthCoordinator(
        _RestoreSession(
            () => api.refreshAuthSessionForTesting(restoredSession)),
      );
      try {
        await api.followUserWithResponse(_followTarget);
      } on StateError {
        // The owner of the action is gone.
      }
      return sent;
    }

    test('is not sent again as the account that signs in instead', () async {
      final other = AccountSessionFixture.jwt(accountId: 'viewer-b');
      final sent = await followThrough(other);
      expect(sent, hasLength(1));
      expect(sent, isNot(contains('Bearer $other')));
      expect(outbox.queuedActionCount, 0);
    });

    test('is sent again once for the same account', () async {
      final same = AccountSessionFixture.jwt(
        accountId: 'viewer-a',
        wallet: _viewerA,
        email: 'viewer-a@example.test',
      );
      final sent = await followThrough(same);
      expect(sent, hasLength(2));
      expect(sent.last, 'Bearer $same');
    });
  });
}

class _RestoreSession implements AuthSessionCoordinator {
  _RestoreSession(this._restore);

  final void Function() _restore;

  @override
  bool get isResolving => false;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    _restore();
    return const AuthReauthResult(AuthReauthOutcome.success);
  }

  @override
  Future<AuthReauthResult?> waitForResolution() async => null;

  @override
  void reset() {}
}
