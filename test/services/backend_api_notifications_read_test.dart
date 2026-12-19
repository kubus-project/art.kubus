import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() {
    api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.setHttpClient(MockClient((_) async => http.Response(
          '{"error":"unavailable"}',
          503,
          headers: const {'content-type': 'application/json'},
        )));
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
    api.setHttpClient(createPlatformHttpClient());
  });

  test('legacy notification reads stay empty on failure and strict reads throw',
      () async {
    expect(await api.getNotifications(), isEmpty);
    await expectLater(
      api.getNotificationsOrThrow(),
      throwsA(isA<Exception>()),
    );
  });
}
