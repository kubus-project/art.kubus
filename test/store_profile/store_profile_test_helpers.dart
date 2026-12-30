import 'package:art_kubus/config/config.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/secure_storage_absent.dart';

const _storeProfileSkipReason =
    'Store-profile tests require --dart-define=KUBUS_WEB3_ENABLED=false.';

void storeProfileTest(String description, dynamic Function() body) {
  test(description, () async {
    if (AppConfig.web3Enabled) {
      markTestSkipped(_storeProfileSkipReason);
      return;
    }
    await body();
  });
}

void storeProfileWidgetTest(
  String description,
  WidgetTesterCallback body,
) {
  testWidgets(description, (tester) async {
    if (AppConfig.web3Enabled) {
      markTestSkipped(_storeProfileSkipReason);
      return;
    }
    installEmptySecureStorage();
    await body(tester);
  });
}
