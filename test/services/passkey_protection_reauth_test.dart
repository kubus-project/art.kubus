import 'dart:async';

import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/passkey_protection_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/two_factor_answers.dart';

class _Ceremony extends PasskeyProtectionService {
  final prompt = Completer<Map<String, dynamic>>();
  int prompts = 0;

  @override
  Future<bool> supported() async => true;

  @override
  Future<Map<String, dynamic>> create(Map<String, dynamic> options) {
    prompts++;
    return prompt.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('registering a passkey lets the caller ask for a new sign-in', () async {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({});
    final api = BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'sample'))
      ..setHttpClient(MockClient((request) async => reauthRequired()));
    addTearDown(() => api.setAuthTokenForTesting(null));

    await expectLater(_Ceremony().registerAccountPasskey(api: api),
        throwsA(predicate<Object>(isRecentSignInRequired)));
  });

  for (final inPrompt in [false, true]) {
    test('account switch stops enrollment (prompt open $inPrompt)', () async {
      installEmptySecureStorage();
      SharedPreferences.setMockInitialValues({});
      final options = Completer<void>();
      final paths = <String>[];
      final api = BackendApiService()
        ..resetCredentialStoreForTesting()
        ..setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'A'))
        ..setHttpClient(MockClient((request) async {
          paths.add(request.url.path);
          await options.future;
          return jsonAnswer(200, {'data': <String, dynamic>{}});
        }));
      addTearDown(() => api.setAuthTokenForTesting(null));
      final ceremony = _Ceremony();
      final finished = expectLater(
          ceremony.registerAccountPasskey(api: api), throwsA(anything));
      await pumpEventQueue();
      if (inPrompt) options.complete();
      await pumpEventQueue();
      api.refreshAuthSessionForTesting(
          AccountSessionFixture.jwt(accountId: 'B'));
      if (!inPrompt) options.complete();
      ceremony.prompt.complete({'id': 'sample'});
      await finished;
      expect(paths, ['/api/auth/passkey/register/options']);
      expect(ceremony.prompts, inPrompt ? 1 : 0);
    });
  }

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
}
