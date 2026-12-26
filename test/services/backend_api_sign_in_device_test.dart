import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';

/// Every way of signing in, by the path it posts to.
Map<String, Future<void> Function(BackendApiService)> _signIns() => {
      '/api/auth/login/email': (api) =>
          api.loginWithEmail(email: 'a@example.test', password: 'not-real'),
      '/api/auth/register/email': (api) =>
          api.registerWithEmail(email: 'a@example.test', password: 'not-real'),
      '/api/auth/login/google': (api) => api.loginWithGoogle(idToken: 'x'),
      '/api/auth/login/google/code': (api) => api.loginWithGoogle(code: 'x'),
      '/api/auth/login': (api) => api.loginWithWallet(
          walletAddress: 'sample-wallet', signature: 's', message: 'm'),
      '/api/auth/passkey/login/verify': (api) =>
          api.verifyPasskeyLogin(responsePayload: const {'id': 'sample'}),
      '/api/auth/verify-email': (api) => api.verifyEmail(token: 'sample'),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({});
    DeviceIdentityService.instance = DeviceIdentityService();
  });

  Future<Map<String, dynamic>> send(
      String path, Future<void> Function(BackendApiService) signIn) async {
    Map<String, dynamic>? body;
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == path) {
        body = jsonDecode(request.body) as Map<String, dynamic>;
      }
      return http.Response('{"success":true,"data":{}}', 200,
          headers: {'content-type': 'application/json'});
    }));
    try {
      await signIn(api);
    } catch (_) {
      // Only the request matters here.
    }
    expect(body, isNotNull, reason: 'no request to $path');
    return body!;
  }

  for (final entry in _signIns().entries) {
    test('${entry.key} names the device', () async {
      final body = await send(entry.key, entry.value);
      final device = await DeviceIdentityService.instance.current();

      expect(body['device'], device!.toJson());
      expect((body['device'] as Map).keys, ['id', 'platform']);
    });
  }

  test('the wallet profile bootstrap is no sign-in and names no device',
      () async {
    final body = await send('/api/auth/register',
        (api) => api.registerWallet(walletAddress: 'sample-wallet'));

    expect(body.containsKey('device'), isFalse);
  });

  test('a sign-in goes on without a device when storage fails', () async {
    DeviceIdentityService.instance = DeviceIdentityService(
        preferences: () async => throw StateError('no storage'));

    final body = await send(
        '/api/auth/login/email', _signIns()['/api/auth/login/email']!);

    expect(body.containsKey('device'), isFalse);
    expect(body['email'], 'a@example.test');
  });

  test('the id stays when the session ends', () async {
    final before = await DeviceIdentityService.instance.current();
    await BackendApiService().clearAuth();

    expect((await DeviceIdentityService().current())!.id, before!.id);
  });
}
