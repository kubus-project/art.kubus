import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/passkey_protection_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';

/// The browser ceremony runs on the web alone, so it stands in here.
class _Refused extends PasskeyProtectionService {
  @override
  Future<AccountPasskey> registerAccountPasskey({
    required BackendApiService api,
    String? deviceLabel,
    String purpose = 'account_sign_in',
  }) async =>
      throw const BackendApiRequestException(
          statusCode: 401,
          path: '/api/auth/passkey/register/options',
          body: '{"errorCode":"REAUTH_REQUIRED"}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (step, call) in <(String, Future<Object?> Function())>[
    ('options', () => BackendApiService().getAccountPasskeyRegisterOptions()),
    (
      'verify',
      () => BackendApiService()
          .verifyAccountPasskeyRegister(responsePayload: const {})
    ),
  ]) {
    test('passkey $step: an old sign-in is named and the session stays',
        () async {
      installEmptySecureStorage();
      SharedPreferences.setMockInitialValues({});
      final token = AccountSessionFixture.jwt(accountId: 'sample');
      final api = BackendApiService()
        ..resetCredentialStoreForTesting()
        ..setAuthTokenForTesting(token)
        ..setHttpClient(MockClient((request) async => reauthRequired()));
      addTearDown(() => api.setAuthTokenForTesting(null));

      await expectLater(
          call(), throwsA(predicate<Object>(isRecentSignInRequired)));
      expect(api.getAuthToken(), token);
    });
  }

  test('the combined protection step lets a caller ask for a new sign-in',
      () async {
    await expectLater(
      _Refused().enablePasskeyProtection(
          api: BackendApiService(),
          walletProvider: WalletProvider(deferInit: true)),
      throwsA(predicate<Object>(isRecentSignInRequired)),
    );
  });
}
