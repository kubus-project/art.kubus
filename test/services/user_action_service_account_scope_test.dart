import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/user_action_logger.dart';
import 'package:art_kubus/services/user_action_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('');
    await AccountCacheStore.resetForTesting();
  });

  tearDown(() async {
    AccountIdentity.setAccountKey('');
    await AccountCacheStore.resetForTesting();
  });

  test('late action write from A is not visible after switching to B',
      () async {
    final service = UserActionService();
    AccountIdentity.setAccountKey('action-account-a');

    final pending = service.recordAction(
      UserActionEntry(
        id: 'a-like-1',
        type: 'like',
        title: 'A liked a post',
        timestamp: DateTime.utc(2026, 12, 14),
      ),
    );
    AccountIdentity.setAccountKey('action-account-b');
    AccountIdentity.notifyListenersChanged();
    await pending;

    expect(await service.getRecentActions(), isEmpty);
  });

  test('completed action history stays with its account across switches',
      () async {
    final service = UserActionService();
    AccountIdentity.setAccountKey('action-account-a');
    await service.recordAction(
      UserActionEntry(
        id: 'a-like-2',
        type: 'like',
        title: 'A liked another post',
        timestamp: DateTime.utc(2026, 12, 14),
      ),
    );

    AccountIdentity.setAccountKey('action-account-b');
    AccountIdentity.notifyListenersChanged();
    expect(await service.getRecentActions(), isEmpty);
  });

  test('late post creation activity keeps the request account scope', () async {
    AccountIdentity.setAccountKey('post-owner-a');
    final requestScope = AccountCacheScope.capture();
    AccountIdentity.setAccountKey('post-owner-b');

    await UserActionLogger.logPostCreated(
      postId: 'post-a-1',
      content: 'Created by account A',
      scope: requestScope,
    );

    expect(await UserActionService().getRecentActions(), isEmpty);
  });
}
