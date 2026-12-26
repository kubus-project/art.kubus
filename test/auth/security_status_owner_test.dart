import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

Map<String, dynamic> _status(String email, {bool unverified = false}) => {
      'success': true,
      'data': {
        'user': {'id': 'account-a', 'email': email},
        if (unverified) 'requiresEmailVerification': true,
        'securityStatus': {
          'hasEmail': true,
          'hasPassword': true,
          'email': email,
          'emailVerified': !unverified,
        },
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final BackendApiService api = BackendApiService();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(null);
  });
  tearDown(AccountSessionFixture.end);

  Future<String?> keptEmail() async => (await SharedPreferences.getInstance())
      .getString(PreferenceKeys.secureAccountEmail);

  Future<void> keepForAccountA() async {
    AccountSessionFixture.start(accountId: 'account-a');
    await api.syncSecureAccountStatusFromResponse(_status('a@example.invalid'),
        fetchIfMissing: false);
    expect((await api.getCachedSecureAccountStatus())['email'],
        'a@example.invalid');
  }

  test('an unverified registration keeps nothing as the account\'s', () async {
    await api.syncSecureAccountStatusFromResponse(
        _status('a@example.invalid', unverified: true),
        fetchIfMissing: false);

    expect(await keptEmail(), isNull);
  });

  test('kept details are read by their account only, never by a guest',
      () async {
    await keepForAccountA();

    AccountSessionFixture.start(accountId: 'account-b');
    expect((await api.getCachedSecureAccountStatus())['email'], isNull);
    // The page that asks for the password again must not offer A's address.
    expect(await api.keptAccountEmail(), isNull);

    api.setAuthTokenForTesting(null);
    expect((await api.getCachedSecureAccountStatus())['email'], isNull);
    expect(await api.keptAccountEmail(), isNull);
  });

  test('one owned record supplies the address until a live read replaces it',
      () async {
    await keepForAccountA();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        PreferenceKeys.secureAccountEmail, 'old@example.test');
    expect(await api.keptAccountEmail(), 'a@example.invalid');
    api.setHttpClient(MockClient((_) async => _json({
          'data': {'hasEmail': true, 'email': 'new@example.test'},
        })));
    await api.getAccountSecurityStatus();
    expect(await api.keptAccountEmail(), 'new@example.test');
    AccountSessionFixture.start(accountId: 'account-b');
    expect(await api.keptAccountEmail(), isNull);
  });

  test('a foreign security record cannot acquire the current account id',
      () async {
    AccountSessionFixture.start(accountId: 'account-a');
    final foreign = {
      'accountId': 'account-b',
      'hasEmail': true,
      'email': 'b@example.invalid'
    };
    await api.syncSecureAccountStatusFromResponse({'securityStatus': foreign},
        fetchIfMissing: false);
    expect(await api.keptAccountEmail(), isNull);
    api.setHttpClient(MockClient((_) async => _json({
          'data': {...foreign, 'accountId': 'account-a', 'userId': 'account-b'},
        })));
    await api.getAccountSecurityStatus();
    expect(await api.keptAccountEmail(), isNull);
  });

  test('another account signing in drops them', () async {
    await keepForAccountA();
    api.setAuthTokenForTesting(null);
    api.setHttpClient(MockClient((_) async => _json({
          'success': true,
          'message': 'Login successful',
          'data': {
            'token': AccountSessionFixture.jwt(accountId: 'account-b'),
            'user': {'id': 'account-b'},
          },
        })));

    await api.loginWithWallet(
        walletAddress: 'made-up-wallet', signature: 's', message: 'm');

    expect(api.authAccountKey, 'account-b');
    expect(await keptEmail(), isNull);
  });
}
