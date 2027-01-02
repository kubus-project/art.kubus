import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

PendingActionIntent _press(String owner, {required int minutesAgo}) =>
    PendingActionIntent.create(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: 'artwork-1',
      returnRoute: '/a/artwork-1',
      sourceScreen: 'pending_action_service_test',
      nowUtc: DateTime.now().toUtc().subtract(Duration(minutes: minutesAgo)),
    )!
        .copyWith(capturedByUserId: owner);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('reads a legacy action slot but ignores its unscoped completion flag',
      () async {
    const service = PendingActionService();
    final press = _press('owner-a', minutesAgo: 2);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PendingActionService.storageKey, press.encode());
    await prefs.setBool(
      '${PendingActionService.completedKeyPrefix}${press.identityKey}',
      true,
    );

    expect((await service.read())?.isSameCapture(press), isTrue);
    expect(await service.isCompleted(press), isFalse);
  });

  test('a late receipt for one owner cannot complete another owner press',
      () async {
    const service = PendingActionService();
    final oldPress = _press('owner-a', minutesAgo: 2);
    final currentPress = _press('owner-b', minutesAgo: 1);
    await service.save(currentPress);

    await service.markCompleted(oldPress);

    expect(await service.isCompleted(oldPress), isTrue);
    expect(await service.isCompleted(currentPress), isFalse);
    final stored = await service.read();
    expect(stored?.isSameCapture(currentPress), isTrue);
    expect(stored?.status, PendingActionStatus.captured);
  });

  test('a later press by the same owner has its own completion receipt',
      () async {
    const service = PendingActionService();
    final oldPress = _press('owner-a', minutesAgo: 2);
    final currentPress = _press('owner-a', minutesAgo: 1);
    await service.save(currentPress);

    await service.markCompleted(oldPress);

    expect(await service.isCompleted(oldPress), isTrue);
    expect(await service.isCompleted(currentPress), isFalse);
    final stored = await service.read();
    expect(stored?.isSameCapture(currentPress), isTrue);
    expect(stored?.status, PendingActionStatus.captured);
  });

  test('saving a later same-owner press replaces the earlier done slot',
      () async {
    const service = PendingActionService();
    final oldPress = _press('owner-a', minutesAgo: 2);
    final currentPress = _press('owner-a', minutesAgo: 1);
    await service.save(oldPress);
    await service.markCompleted(oldPress);

    await service.save(currentPress);

    final stored = await service.read();
    expect(stored?.isSameCapture(currentPress), isTrue);
    expect(stored?.status, PendingActionStatus.captured);
    expect(await service.isCompleted(oldPress), isTrue);
    expect(await service.isCompleted(currentPress), isFalse);
  });
}
