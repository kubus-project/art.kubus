import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _viewer = '4Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTU';
const _followed = '6Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTV';
const _other = '5Nd1mYbF7kYgU7kD3bcd1q2w4gS7y8Z9xKLMNPQRSTW';

void _backend({required int status, List<String> following = const []}) {
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.url.path.contains('/api/community/following/')) {
      if (status != 200) return http.Response('upstream down', status);
      return http.Response(
        jsonEncode(<String, Object?>{
          'data': [
            for (final wallet in following) {'walletAddress': wallet},
          ],
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.Response('Not found', 404);
  }));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await AccountCacheStore.resetForTesting();
    AccountIdentity.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{
      PreferenceKeys.walletAddress: _viewer,
    });
    BackendApiService().setAuthTokenForTesting(null);
    await UserService.clearCache();
  });

  tearDown(() async {
    AccountIdentity.resetForTesting();
    await AccountCacheStore.resetForTesting();
  });

  test('backend failure with no cache: following set is unknown, not empty',
      () async {
    _backend(status: 503);
    expect(await UserService.getKnownFollowingUsers(), isNull);
    // Legacy callers keep their empty-list fallback.
    expect(await UserService.getFollowingUsers(), isEmpty);
  });

  test('backend failure with a cached set: the cached set is used', () async {
    _backend(status: 200, following: const [_followed]);
    expect(
      await UserService.getKnownFollowingUsers(),
      [WalletUtils.canonical(_followed)],
    );

    _backend(status: 503);
    expect(
      await UserService.getKnownFollowingUsers(),
      [WalletUtils.canonical(_followed)],
    );
  });

  test('backend success with no follows is an authoritative empty set',
      () async {
    _backend(status: 200);
    expect(await UserService.getKnownFollowingUsers(), isEmpty);
  });

  test('no active wallet: unknown', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _backend(status: 200, following: const [_followed]);
    expect(await UserService.getKnownFollowingUsers(), isNull);
  });

  test('a follow joins the list that is already stored', () async {
    BackendApiService().setAuthTokenForTesting('fixture-access-token');
    _backend(status: 200, following: const [_other]);
    await UserService.getKnownFollowingUsers();
    BackendApiService().setHttpClient(MockClient((request) async =>
        request.method == 'POST'
            ? http.Response('{"success":true,"isFollowing":true}', 200)
            : http.Response('upstream down', 503)));

    await UserService.setFollowState(_followed, shouldFollow: true);

    expect(
      await UserService.getKnownFollowingUsers(),
      [WalletUtils.canonical(_other), WalletUtils.canonical(_followed)],
    );
  });

  test('a late follow mutation cannot save A state into the next account',
      () async {
    AccountIdentity.setAccountKey('follow-mutation-account-A');
    AccountIdentity.notifyListenersChanged();
    BackendApiService().setAuthTokenForTesting('fixture-access-token');
    final requestStarted = Completer<void>();
    final response = Completer<http.Response>();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path ==
              '/api/community/follow/${WalletUtils.canonical(_followed)}') {
        if (!requestStarted.isCompleted) requestStarted.complete();
        return response.future;
      }
      return http.Response('Not found', 404);
    }));

    final mutation = UserService.setFollowState(
      _followed,
      shouldFollow: true,
    );
    await requestStarted.future.timeout(const Duration(seconds: 3));
    AccountIdentity.setAccountKey('follow-mutation-account-B');
    AccountIdentity.notifyListenersChanged();
    response.complete(
      http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'isFollowing': true,
            'targetWallet': WalletUtils.canonical(_followed),
            'changed': false,
            'followCreated': false,
          },
        }),
        200,
        headers: const {'content-type': 'application/json'},
      ),
    );

    final result = await mutation;
    expect(result.pending, isTrue);
    expect(
      await AccountCacheStore.read(
        'following_users_${WalletUtils.canonical(_viewer)}',
      ),
      isNull,
    );
  });

  test('a late account-id follow response cannot reconcile into account B',
      () async {
    const targetAccount = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
    AccountIdentity.setAccountKey('account-id-follow-A');
    BackendApiService().setAuthTokenForTesting('fixture-access-token');
    final requestStarted = Completer<void>();
    final response = Completer<http.Response>();
    final api = BackendApiService()
      ..setHttpClient(MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path ==
                '/api/community/follow/account/$targetAccount') {
          if (!requestStarted.isCompleted) requestStarted.complete();
          return response.future;
        }
        return http.Response('Not found', 404);
      }));

    final mutation = UserService.setFollowStateByUserId(
      targetAccount,
      shouldFollow: true,
    );
    await requestStarted.future.timeout(const Duration(seconds: 3));
    AccountIdentity.setAccountKey('account-id-follow-B');
    AccountIdentity.notifyListenersChanged();
    response.complete(
      http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'isFollowing': true,
            'targetUserId': targetAccount,
            'targetWallet': WalletUtils.canonical(_followed),
            'changed': true,
            'actorFollowingCount': 20,
          },
        }),
        200,
        headers: const {'content-type': 'application/json'},
      ),
    );

    final result = await mutation;
    expect(result.pending, isTrue);
    expect(result.isFollowing, isFalse);
    expect(
      await AccountCacheStore.read(
        'following_users_${WalletUtils.canonical(_viewer)}',
      ),
      isNull,
      reason: 'account A response does not write to account B cache',
    );
    api.setHttpClient(http.Client());
  });

  test('strict follow reconciliation stays unknown for guest or invalid status',
      () async {
    const targetAccount = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.setHttpClient(MockClient((request) async {
      return http.Response('{"success":true}', 200);
    }));

    expect(
      await UserService.fetchAuthoritativeFollowStateByUserId(targetAccount),
      isNull,
    );
    expect(
      await UserService.fetchAuthoritativeFollowState(_followed),
      isNull,
    );
    expect(await api.isFollowing(_followed), isFalse,
        reason: 'general guest reads keep their false contract');

    api.setAuthTokenForTesting('fixture-access-token');
    expect(
      await UserService.fetchAuthoritativeFollowStateByUserId(targetAccount),
      isNull,
      reason: 'a 200 response without a boolean relationship is unknown',
    );
    expect(await UserService.fetchAuthoritativeFollowState(_followed), isNull);
    api.setHttpClient(http.Client());
  });

  test('strict follow reconciliation stays unknown on a status failure',
      () async {
    const targetAccount = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
    final api = BackendApiService();
    api.setAuthTokenForTesting('fixture-access-token');
    api.setHttpClient(MockClient((request) async {
      return http.Response('session unavailable', 401);
    }));

    expect(
      await UserService.fetchAuthoritativeFollowStateByUserId(targetAccount),
      isNull,
    );
    expect(await UserService.fetchAuthoritativeFollowState(_followed), isNull);
    api.setHttpClient(http.Client());
  });
}
