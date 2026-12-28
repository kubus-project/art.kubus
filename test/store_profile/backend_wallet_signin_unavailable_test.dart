import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'store_profile_test_helpers.dart';

class _FailOnRequestClient extends http.BaseClient {
  int requestCount = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestCount += 1;
    throw StateError('The test forbids every wallet-auth network request.');
  }
}

void main() {
  storeProfileTest(
      'wallet login and challenge fail unavailable before any HTTP request',
      () async {
    final client = _FailOnRequestClient();
    final api = BackendApiService()..setHttpClient(client);

    final login = api.loginWithWallet(
      walletAddress: 'wallet-not-used',
      signature: 'signature-not-used',
      message: 'message-not-used',
    );
    await expectLater(
      login,
      throwsA(
        isA<BackendApiRequestException>().having(
          (error) => error.body,
          'body',
          contains('unavailable'),
        ),
      ),
    );

    await expectLater(
      api.requestWalletAuthChallenge('wallet-not-used'),
      throwsA(
        isA<BackendApiRequestException>().having(
          (error) => error.body,
          'body',
          contains('unavailable'),
        ),
      ),
    );
    expect(client.requestCount, 0);
  });
}
