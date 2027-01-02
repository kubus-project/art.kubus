import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;
  var responseBody = '';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService()..resetCredentialStoreForTesting();
    api.setAuthTokenForTesting('test-token');
    api.setHttpClient(MockClient((_) async => http.Response(
          responseBody,
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        )));
  });

  tearDown(() {
    api.setHttpClient(createPlatformHttpClient());
    api.setAuthTokenForTesting(null);
  });

  test('saved pages reject failure and malformed lists but accept empty',
      () async {
    responseBody = jsonEncode(<String, Object?>{
      'success': false,
      'items': <Object?>[],
    });
    await expectLater(api.getSavedItems(), throwsFormatException);

    responseBody =
        jsonEncode(<String, Object?>{'success': true, 'items': 'bad'});
    await expectLater(api.getSavedItems(), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{'success': true});
    await expectLater(api.getSavedItems(), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{
      'success': true,
      'items': <Object?>[],
    });
    expect((await api.getSavedItems()).items, isEmpty);
  });

  test('claim lists reject failure and malformed lists but accept empty',
      () async {
    responseBody = jsonEncode(<String, Object?>{
      'success': false,
      'claims': <Object?>[],
    });
    await expectLater(
        api.getStreetArtClaims('marker-1'), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{'success': true, 'claims': 12});
    await expectLater(
        api.getStreetArtClaims('marker-1'), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{'success': true});
    await expectLater(
        api.getStreetArtClaims('marker-1'), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{
      'success': true,
      'claims': <Object?>[],
    });
    expect(await api.getStreetArtClaims('marker-1'), isEmpty);
  });

  test('invite lists reject failure and malformed lists but accept empty',
      () async {
    responseBody = jsonEncode(<String, Object?>{
      'success': false,
      'data': <String, Object?>{'invites': <Object?>[]},
    });
    await expectLater(api.listMyCollabInvites(), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{
      'success': true,
      'data': <String, Object?>{'invites': 'bad'},
    });
    await expectLater(api.listMyCollabInvites(), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{
      'success': true,
      'data': <String, Object?>{},
    });
    await expectLater(api.listMyCollabInvites(), throwsFormatException);

    responseBody = jsonEncode(<String, Object?>{
      'success': true,
      'data': <String, Object?>{'invites': <Object?>[]},
    });
    expect(await api.listMyCollabInvites(), isEmpty);
  });
}
