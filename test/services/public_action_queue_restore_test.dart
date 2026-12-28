import '../helpers/secure_storage_absent.dart';
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _followTarget = 'synthetic_follow_restore_target';

class _CountingWalletService extends SolanaWalletService {
  int signCalls = 0;

  @override
  bool get hasActiveKeyPair => true;

  @override
  String? get activePublicKey => 'synthetic_stale_signer';

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    signCalls++;
    return base64Encode(utf8.encode('synthetic-signature:$messageBase64'));
  }
}

class _HeldReadCredentialStore extends AuthCredentialStore {
  _HeldReadCredentialStore() : super(web: true);

  final readStarted = Completer<void>();
  final releaseRead = Completer<void>();

  @override
  Future<String?> readAccess() async {
    if (!readStarted.isCompleted) readStarted.complete();
    await releaseRead.future;
    return super.readAccess();
  }
}

String _walletlessAccountToken(String accountId) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(<String, String>{'id': accountId})))
      .replaceAll('=', '');
  return 'synthetic.$payload.synthetic';
}

String? _authorization(http.Request request) {
  for (final entry in request.headers.entries) {
    if (entry.key.toLowerCase() == 'authorization') return entry.value;
  }
  return null;
}

http.Response _successfulFollow() => http.Response(
      jsonEncode(<String, dynamic>{
        'success': true,
        'isFollowing': true,
        'targetWallet': _followTarget,
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;
  late PublicActionOutboxService outbox;
  late _CountingWalletService signer;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService();
    api.setHttpClient(http.Client());
    api.setPreferredWalletAddress(null);
    api.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: true),
    );
    api.setAuthTokenForTesting(null);

    outbox = PublicActionOutboxService();
    await outbox.resetForTesting();
    await PublicFallbackService().resetForTesting();
    signer = _CountingWalletService();
    outbox.bindSigner(
      walletService: signer,
      walletAddressResolver: () => null,
    );
    await outbox.initialize();
  });

  tearDown(() async {
    api.setHttpClient(http.Client());
    api.setPreferredWalletAddress(null);
    api.setAuthTokenForTesting(null);
    api.resetCredentialStoreForTesting();
    await outbox.resetForTesting();
    await PublicFallbackService().resetForTesting();
  });

  test('the first Follow restores and sends as its walletless account',
      () async {
    const accountId = 'synthetic_restore_owner_a';
    final token = _walletlessAccountToken(accountId);
    final store = AuthCredentialStore(web: true);
    expect(await store.saveSession(token, null), isTrue);
    api.resetCredentialStoreForTesting(store: store);
    api.setAuthTokenForTesting(null);

    final requests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      return _successfulFollow();
    }));

    Object? failure;
    dynamic result;
    try {
      result = await api.followUserWithResponse(_followTarget);
    } catch (error) {
      failure = error;
    }

    expect(failure, isNull);
    expect(result, isNotNull);
    if (result != null) {
      expect((result as dynamic).isFollowing, isTrue);
    }
    expect(api.authAccountKey, accountId);
    expect(requests, hasLength(1));
    if (requests.isNotEmpty) {
      expect(requests.single.method, 'POST');
      expect(
        requests.single.url.path,
        '/api/community/follow/$_followTarget',
      );
      expect(_authorization(requests.single), 'Bearer $token');
    }
    expect(signer.signCalls, 0);
  });

  test('an already-loaded walletless account can Follow online without signing',
      () async {
    const accountId = 'synthetic_loaded_owner_b';
    final token = _walletlessAccountToken(accountId);
    api.setAuthTokenForTesting(token);

    final requests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      return _successfulFollow();
    }));

    Object? failure;
    dynamic result;
    try {
      result = await api.followUserWithResponse(_followTarget);
    } catch (error) {
      failure = error;
    }

    expect(failure, isNull);
    expect(result, isNotNull);
    if (result != null) {
      expect((result as dynamic).isFollowing, isTrue);
    }
    expect(api.authAccountKey, accountId);
    expect(requests, hasLength(1));
    if (requests.isNotEmpty) {
      expect(requests.single.method, 'POST');
      expect(
        requests.single.url.path,
        '/api/community/follow/$_followTarget',
      );
      expect(_authorization(requests.single), 'Bearer $token');
    }
    expect(signer.signCalls, 0);
  });

  test('a different account superseding the cold read is never sent', () async {
    final store = _HeldReadCredentialStore();
    expect(
      await store.saveSession(
        _walletlessAccountToken('synthetic_cold_owner_a'),
        null,
      ),
      isTrue,
    );
    api.resetCredentialStoreForTesting(store: store);
    api.setAuthTokenForTesting(null);

    final requests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      return _successfulFollow();
    }));

    final follow = api.followUserWithResponse(_followTarget);
    await store.readStarted.future;
    final supersedingToken =
        _walletlessAccountToken('synthetic_superseding_owner_b');
    api.refreshAuthSessionForTesting(supersedingToken);
    store.releaseRead.complete();

    Object? failure;
    try {
      await follow;
    } catch (error) {
      failure = error;
    }

    expect(failure, isA<StateError>());
    expect(api.authAccountKey, 'synthetic_superseding_owner_b');
    expect(requests, isEmpty);
    expect(signer.signCalls, 0);
  });
}
