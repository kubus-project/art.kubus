import 'package:art_kubus/services/security/pin_auth_service.dart';
import 'package:art_kubus/services/pin_hashing.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements PinKeyValueStore {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

class _CounterDeleteFailureStore extends _MemoryStore {
  bool failNextLockoutDelete = false;

  @override
  Future<void> delete(String key) async {
    if (key == PinAuthService.lockoutUntilMsKey && failNextLockoutDelete) {
      failNextLockoutDelete = false;
      throw StateError('synthetic counter deletion failure');
    }
    await super.delete(key);
  }
}

void main() {
  const policy = PinLockoutPolicy(maxAttempts: 3, iterations: 10000);

  setUp(PinAuthService.resetQueueForTesting);
  tearDown(PinAuthService.resetQueueForTesting);

  test('one app PIN is used across builds until it is explicitly changed',
      () async {
    final store = _MemoryStore();
    final service = PinAuthService(store: store, policy: policy);
    await service.setPin('1111');
    expect(await service.hasPin(), isTrue);
    expect((await service.verifyPin('1111')).isSuccess, isTrue);

    // A later install sees the same one lock PIN; it has no phrase-specific PIN.
    final laterService = PinAuthService(store: store, policy: policy);
    expect(await laterService.hasPin(), isTrue);
    expect((await laterService.verifyPin('1111')).isSuccess, isTrue);
    await laterService.setPin('2222');
    expect((await laterService.verifyPin('1111')).isSuccess, isFalse);
    expect((await laterService.verifyPin('2222')).isSuccess, isTrue);

    await laterService.clearPin();
    expect(await laterService.hasPin(), isFalse);
  });

  test('owed cleanup is cancelled before a failed counter reset', () async {
    final store = _CounterDeleteFailureStore();
    final service = PinAuthService(store: store, policy: policy);
    await service.setPin('1111');
    var cleanupOwed = true;
    store.failNextLockoutDelete = true;

    await expectLater(
      service.setPin('2222', afterPersist: () async {
        cleanupOwed = false;
      }),
      throwsA(isA<StateError>()),
    );

    expect(cleanupOwed, isFalse,
        reason: 'the new stored hash owns the cleanup decision already');
    expect(await service.matchesStoredPin('2222'), isTrue);
  });

  test('failed counter deletion leaves a PIN that can be cleared on retry',
      () async {
    final store = _CounterDeleteFailureStore();
    final service = PinAuthService(store: store, policy: policy);
    await service.setPin('1111');
    store.failNextLockoutDelete = true;

    await expectLater(service.clearPin(), throwsA(isA<StateError>()));
    expect(await service.hasPin(), isTrue,
        reason: 'the hash remains until counter cleanup is confirmed');

    await service.clearPin();
    expect(await service.hasPin(), isFalse);
  });

  test('PIN verify tracks attempts and staged lockout', () async {
    final store = _MemoryStore();
    final service = PinAuthService(
      store: store,
      policy: const PinLockoutPolicy(
        maxAttempts: 3,
        iterations: 10000,
        lockoutDurations: <Duration>[
          Duration(seconds: 1),
          Duration(seconds: 2),
        ],
      ),
    );

    await service.setPin('1234');

    final ok = await service.verifyPin('1234');
    expect(ok.isSuccess, isTrue);
    expect(ok.remainingAttempts, 3);
    expect(ok.maxAttempts, 3);

    final attempt1 = await service.verifyPin('0000');
    expect(attempt1.outcome, isNot(PinVerifyOutcome.success));
    expect(attempt1.remainingAttempts, 2);

    final attempt2 = await service.verifyPin('0000');
    expect(attempt2.outcome, isNot(PinVerifyOutcome.success));
    expect(attempt2.remainingAttempts, 1);

    final attempt3 = await service.verifyPin('0000');
    expect(attempt3.outcome, PinVerifyOutcome.lockedOut);
    expect(attempt3.remainingLockoutSeconds, greaterThan(0));
    expect(await store.read(PinAuthService.lockoutStageKey), '1');

    final locked = await service.verifyPin('1234');
    expect(locked.outcome, PinVerifyOutcome.lockedOut);

    // Expire lockout and verify correct PIN resets.
    await store.write(
      PinAuthService.lockoutUntilMsKey,
      DateTime.now()
          .subtract(const Duration(seconds: 1))
          .millisecondsSinceEpoch
          .toString(),
    );
    final afterExpire = await service.verifyPin('1234');
    expect(afterExpire.outcome, PinVerifyOutcome.success);

    // Lock out again and ensure stage escalates.
    final wrongAgain1 = await service.verifyPin('0000');
    final wrongAgain2 = await service.verifyPin('0000');
    final wrongAgain3 = await service.verifyPin('0000');
    expect(wrongAgain1.outcome, PinVerifyOutcome.incorrect);
    expect(wrongAgain2.outcome, PinVerifyOutcome.incorrect);
    expect(wrongAgain3.outcome, PinVerifyOutcome.lockedOut);
    expect(await store.read(PinAuthService.lockoutStageKey), '1');

    await store.write(
      PinAuthService.lockoutUntilMsKey,
      DateTime.now()
          .subtract(const Duration(seconds: 1))
          .millisecondsSinceEpoch
          .toString(),
    );
    await service.verifyPin('0000');
    await service.verifyPin('0000');
    final lockedStage2 = await service.verifyPin('0000');
    expect(lockedStage2.outcome, PinVerifyOutcome.lockedOut);
    expect(await store.read(PinAuthService.lockoutStageKey), '2');
  });
}
