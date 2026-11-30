import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  Future<Map<String, dynamic>?> readInstitutionAnswering(int status) {
    BackendApiService().setHttpClient(
      MockClient((request) async => http.Response('{}', status)),
    );
    return BackendApiService().getInstitution('institution-1');
  }

  test('a 404 and a merged institution\'s 410 both answer null: not found',
      () async {
    expect(await readInstitutionAnswering(404), isNull);
    expect(await readInstitutionAnswering(410), isNull);
  });

  test('any other failure still throws, so the screen offers a retry',
      () async {
    await expectLater(
      readInstitutionAnswering(500),
      throwsA(isA<Exception>()),
    );
  });
}
