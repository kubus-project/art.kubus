import 'package:art_kubus/services/user_action_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    await AccountCacheStore.resetForTesting();
  });

  tearDown(() async {
    AccountSessionFixture.end();
    await AccountCacheStore.resetForTesting();
    AccountIdentity.resetForTesting();
  });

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

  test('unowned legacy action history is discarded at session start', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('user_action_history', ['belongs to nobody']);

    AccountSessionFixture.start(accountId: 'account-a');
    await AccountIdentity.adoptLegacyRecords('account-a');

    expect(prefs.containsKey('user_action_history'), isFalse);
  });

  test('account identity cleanup removes scoped local notification read state',
      () async {
    AccountSessionFixture.start(accountId: 'account-a');
    final scope = AccountCacheScope.capture();
    await AccountCacheStore.write(
      'recent_activity_local_notification_read_v1',
      ['local-one'],
      account: scope.account,
      generation: scope.generation,
      ttl: const Duration(days: 7),
    );
    expect(
      await AccountCacheStore.read(
          'recent_activity_local_notification_read_v1'),
      ['local-one'],
    );

    await AccountIdentity.purgeChangedAccount();

    expect(
      await AccountCacheStore.read(
          'recent_activity_local_notification_read_v1'),
      isNull,
    );
  });
}
