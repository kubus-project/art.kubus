import 'package:art_kubus/services/user_action_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
  });

  tearDown(AccountSessionFixture.end);

  test('recent actions stay under their account across a switch', () async {
    final service = UserActionService();
    final now = DateTime.utc(2026, 12, 13);

    AccountSessionFixture.start(accountId: 'account-a');
    await service.recordAction(UserActionEntry(
      id: 'a-save',
      type: 'save',
      title: 'Saved by A',
      timestamp: now,
    ));
    expect(
        (await service.getRecentActions(accountId: 'account-a'))
            .single['title'],
        'Saved by A');

    AccountSessionFixture.start(accountId: 'account-b');
    expect(await service.getRecentActions(accountId: 'account-a'), isEmpty);
    await service.recordAction(UserActionEntry(
      id: 'b-save',
      type: 'save',
      title: 'Saved by B',
      timestamp: now,
    ));
    expect(
        (await service.getRecentActions(accountId: 'account-b'))
            .single['title'],
        'Saved by B');

    AccountSessionFixture.start(accountId: 'account-a');
    expect(
        (await service.getRecentActions(accountId: 'account-a'))
            .single['title'],
        'Saved by A');
  });
}
