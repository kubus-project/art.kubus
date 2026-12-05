import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_profile_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  storeProfileTest(
      'disabled-profile flush preserves signed records without posting',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const walletAddress = 'PreviousBuildWallet11111111111111111111111111';
    const queueKey = 'public_action_outbox_v1_$walletAddress';
    final queuedJson = jsonEncode(<String, dynamic>{
      'clientActionId': 'previous-build-action',
      'walletAddress': walletAddress,
      'actionType': 'like',
      'entityType': 'artwork',
      'entityId': 'artwork-1',
      'createdAt': '2026-12-04T00:00:00.000Z',
      'payload': <String, dynamic>{},
      'signature': 'previous-build-signature',
      'publicKey': walletAddress,
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(queueKey, <String>[queuedJson]);

    var requestCount = 0;
    final outbox = PublicActionOutboxService();
    outbox.bindHttpClient(
      MockClient((request) async {
        requestCount += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'results': <Map<String, dynamic>>[
              <String, dynamic>{
                'clientActionId': 'previous-build-action',
                'status': 'applied',
              },
            ],
          }),
          200,
        );
      }),
    );

    final result = await outbox.flush();

    expect(result.sentCount, 0);
    expect(requestCount, 0);
    expect(prefs.getStringList(queueKey), <String>[queuedJson]);
  });
}
