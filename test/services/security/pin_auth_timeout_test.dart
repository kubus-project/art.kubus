import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:art_kubus/services/pin_hashing.dart';
import 'package:art_kubus/services/security/pin_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements PinKeyValueStore {
  final Map<String, String> values = <String, String>{};
  final List<String> deleteKeys = <String>[];

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    deleteKeys.add(key);
    values.remove(key);
  }
}

/// Holds one lockout read until the caller explicitly releases it.
class _HeldLockoutReadStore extends _MemoryStore {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<String?> read(String key) async {
    if (key == PinAuthService.lockoutUntilMsKey && !release.isCompleted) {
      if (!started.isCompleted) started.complete();
      await release.future;
    }
    return values[key];
  }
}

/// Lets the first [allowedOps] operations finish, then every later one hangs.
class _HangAfterStore extends _MemoryStore {
  _HangAfterStore(this.allowedOps);

  final int allowedOps;
  final Completer<void> release = Completer<void>();
  int _ops = 0;
  final List<String> writeKeys = <String>[];

  Future<T> _gate<T>(T Function() op) {
    _ops += 1;
    if (_ops > allowedOps) return release.future.then((_) => op());
    return Future<T>.value(op());
  }

  @override
  Future<String?> read(String key) => _gate<String?>(() => values[key]);

  @override
  Future<void> write(String key, String value) {
    writeKeys.add(key);
    return _gate<void>(() {
      values[key] = value;
    });
  }
}

/// Holds a PIN hash write so queued reads can be checked after its deadline.
class _HeldPinWriteStore extends _MemoryStore {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  int reads = 0;

  @override
  Future<String?> read(String key) async {
    reads += 1;
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (key == PinAuthService.pinHashKey && !release.isCompleted) {
      if (!started.isCompleted) started.complete();
      await release.future;
    }
    values[key] = value;
  }
}

/// Holds one failed-attempt read until the test releases it after the
/// verification's total deadline.
class _LateFailedCountReadStore extends _MemoryStore {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  bool holdNextCountRead = true;
  final List<String> writeKeys = <String>[];

  @override
  Future<String?> read(String key) async {
    if (key == PinAuthService.failedAttemptsKey && holdNextCountRead) {
      holdNextCountRead = false;
      started.complete();
      await release.future;
    }
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    writeKeys.add(key);
    await super.write(key, value);
  }
}

/// Hangs deletes of one key while leaving every other operation available.
class _DeleteHangStore extends _MemoryStore {
  _DeleteHangStore(this.hangKey);

  final String hangKey;
  final Completer<void> release = Completer<void>();

  @override
  Future<void> delete(String key) {
    deleteKeys.add(key);
    if (key == hangKey) return release.future;
    values.remove(key);
    return Future<void>.value();
  }
}

const _policy = PinLockoutPolicy(
  maxAttempts: 3,
  iterations: 10000,
  lockoutDurations: <Duration>[Duration(seconds: 30)],
);

void main() {
  // Short injected timeout: the production default is 10 seconds.
  const timeout = Duration(milliseconds: 50);

  setUp(PinAuthService.resetQueueForTesting);
  tearDown(PinAuthService.resetQueueForTesting);

  test('an expired queued PIN deletion cannot hit a later PIN', () {
    fakeAsync((async) {
      var now = DateTime.utc(2026, 12, 29);
      final store = _HeldLockoutReadStore();
      final reader = PinAuthService(
        store: store,
        policy: _policy,
        operationTimeout: timeout,
        clock: () => now,
      );
      Object? readError;
      Object? cleanupError;
      final lockoutRead = reader.getLockoutRemainingSeconds();
      unawaited(lockoutRead.then<void>((_) {}, onError: (Object error) {
        readError = error;
      }));
      async.flushMicrotasks();
      try {
        expect(store.started.isCompleted, isTrue);
        final cleanup = PinAuthService(
          store: store,
          policy: _policy,
          operationTimeout: timeout,
          clock: () => now,
        ).clearPin(timeout: timeout);
        unawaited(cleanup.then<void>((_) {}, onError: (Object error) {
          cleanupError = error;
        }));

        now = now.add(timeout);
        async.elapse(timeout);
        async.flushMicrotasks();
        expect(readError, isA<TimeoutException>());
        expect(cleanupError, isA<TimeoutException>());

        final newPin = PinAuthService(
          store: store,
          policy: _policy,
          operationTimeout: timeout,
          clock: () => now,
        );
        var saved = false;
        unawaited(newPin.setPin('5678').then<void>((_) => saved = true));
        async.flushMicrotasks();
        expect(saved, isTrue);
        var matches = false;
        unawaited(newPin.matchesStoredPin('5678').then<void>((value) {
          matches = value;
        }));
        async.flushMicrotasks();
        expect(matches, isTrue);
      } finally {
        // The timed-out platform call itself is not cancellable.
        store.release.complete();
        async.flushMicrotasks();
      }
      expect(store.deleteKeys, isNot(contains(PinAuthService.pinHashKey)));
      expect(store.values.containsKey(PinAuthService.pinHashKey), isTrue);
    });
  });

  test('a timed-out PIN write holds later reads behind its storage call', () {
    fakeAsync((async) {
      // A fixed clock: the time a hash takes on a busy computer is no storage
      // time.
      var now = DateTime.utc(2026, 12, 29);
      final store = _HeldPinWriteStore();
      final writingService = PinAuthService(
        store: store,
        policy: _policy,
        operationTimeout: timeout,
        clock: () => now,
      );
      Object? writeError;
      Object? readError;
      var baselineReads = -1;
      unawaited(writingService
          .setPin('1234')
          .then<void>((_) {}, onError: (Object error) => writeError = error));
      async.flushMicrotasks();
      try {
        expect(store.started.isCompleted, isTrue);
        baselineReads = store.reads;
        expect(baselineReads, 1,
            reason: 'setPin reads the previous hash before it writes');

        unawaited(PinAuthService(
          store: store,
          policy: _policy,
          operationTimeout: timeout,
          clock: () => now,
        )
            .getLockoutRemainingSeconds()
            .then<void>((_) {}, onError: (Object error) => readError = error));
        async.flushMicrotasks();
        expect(store.reads, baselineReads,
            reason: 'the queued lockout read has not reached storage');

        now = now.add(timeout);
        async.elapse(timeout);
        async.flushMicrotasks();
        expect(writeError, isA<TimeoutException>());
        expect(readError, isA<TimeoutException>());
        expect(store.reads, baselineReads,
            reason: 'a read queued behind the held write never starts');
      } finally {
        store.release.complete();
        async.flushMicrotasks();
      }
    });
  });

  test('a late failed-count read cannot write after the queued deadline', () {
    fakeAsync((async) {
      var now = DateTime.utc(2026, 12, 29);
      const operationTimeout = Duration(seconds: 10);
      final blockerStore = _HeldPinWriteStore();
      Object? blockerError;
      var blockerSaved = false;
      unawaited(PinAuthService(
        store: blockerStore,
        policy: _policy,
        operationTimeout: operationTimeout,
        clock: () => now,
      ).setPin('9999').then<void>(
            (_) => blockerSaved = true,
            onError: (Object error) => blockerError = error,
          ));
      async.flushMicrotasks();
      expect(blockerStore.started.isCompleted, isTrue);

      final store = _LateFailedCountReadStore()
        ..values[PinAuthService.pinHashKey] =
            derivePinHashV1('1234', iterations: _policy.iterations).encode();
      Object? verifyError;
      unawaited(PinAuthService(
        store: store,
        policy: _policy,
        operationTimeout: operationTimeout,
        clock: () => now,
      ).verifyPin('0000').then<void>(
            (_) {},
            onError: (Object error) => verifyError = error,
          ));
      async.flushMicrotasks();
      expect(store.started.isCompleted, isFalse,
          reason: 'verification waits for the earlier serialized operation');

      now = now.add(const Duration(seconds: 2));
      async.elapse(const Duration(seconds: 2));
      blockerStore.release.complete();
      async.flushMicrotasks();
      expect(store.started.isCompleted, isTrue);

      now = now.add(const Duration(seconds: 8));
      async.elapse(const Duration(seconds: 8));
      async.flushMicrotasks();
      expect(verifyError, isA<TimeoutException>());
      expect(
        store.writeKeys.where((key) => key == PinAuthService.failedAttemptsKey),
        isEmpty,
      );

      now = now.add(const Duration(seconds: 1));
      async.elapse(const Duration(seconds: 1));
      store.release.complete();
      async.flushMicrotasks();
      expect(blockerError, isNull);
      expect(blockerSaved, isTrue);
      expect(
        store.writeKeys.where((key) => key == PinAuthService.failedAttemptsKey),
        isEmpty,
        reason: 'the expired read continuation cannot record the old guess',
      );

      PinVerifyResult? healthy;
      unawaited(PinAuthService(
        store: store,
        policy: _policy,
        operationTimeout: operationTimeout,
        clock: () => now,
      ).verifyPin('1234').then<void>((result) => healthy = result));
      async.flushMicrotasks();
      expect(healthy?.outcome, PinVerifyOutcome.success);
    });
  });

  test(
      'a wrong guess is counted before the hash compare, so a later hang '
      'cannot drop it', () {
    fakeAsync((async) {
      final now = DateTime.utc(2026, 12, 29);
      final healthy = _MemoryStore();
      var seeded = false;
      unawaited(PinAuthService(store: healthy, policy: _policy)
          .setPin('1234')
          .then<void>((_) => seeded = true));
      async.flushMicrotasks();
      expect(seeded, isTrue);

      // The failed-count write completes; only a later store operation hangs.
      final store = _HangAfterStore(4)..values.addAll(healthy.values);
      final service = PinAuthService(
        store: store,
        policy: _policy,
        operationTimeout: timeout,
        clock: () => now,
      );
      PinVerifyResult? result;
      Object? error;
      try {
        unawaited(service.verifyPin('0000').then<void>(
              (value) => result = value,
              onError: (Object caught) => error = caught,
            ));
        async.flushMicrotasks();
        expect(error, isNull);
        expect(result?.outcome, PinVerifyOutcome.incorrect);
        expect(result?.remainingAttempts, _policy.maxAttempts - 1);
        expect(store.values[PinAuthService.failedAttemptsKey], '1');

        final reread = _MemoryStore()..values.addAll(store.values);
        PinVerifyResult? next;
        unawaited(PinAuthService(store: reread, policy: _policy)
            .verifyPin('0000')
            .then<void>((value) => next = value));
        async.flushMicrotasks();
        expect(next?.remainingAttempts, _policy.maxAttempts - 2);
      } finally {
        store.release.complete();
        async.flushMicrotasks();
      }
    });
  });

  test('a hung failed-count write times out and never reports a wrong PIN', () {
    fakeAsync((async) {
      var now = DateTime.utc(2026, 12, 29);
      final healthy = _MemoryStore();
      var seeded = false;
      unawaited(PinAuthService(store: healthy, policy: _policy)
          .setPin('1234')
          .then<void>((_) => seeded = true));
      async.flushMicrotasks();
      expect(seeded, isTrue);

      // Only the lockout read and both hash/count reads complete; the count
      // write hangs until the test releases it.
      final store = _HangAfterStore(3)..values.addAll(healthy.values);
      final service = PinAuthService(
        store: store,
        policy: _policy,
        operationTimeout: timeout,
        clock: () => now,
      );
      Object? error;
      unawaited(service
          .verifyPin('0000')
          .then<void>((_) {}, onError: (Object caught) => error = caught));
      async.flushMicrotasks();
      try {
        now = now.add(timeout);
        async.elapse(timeout);
        async.flushMicrotasks();
        expect(error, isA<TimeoutException>());
        expect(
          store.writeKeys
              .where((key) => key == PinAuthService.failedAttemptsKey),
          hasLength(1),
        );
        expect(store.values.containsKey(PinAuthService.failedAttemptsKey),
            isFalse);
      } finally {
        store.release.complete();
        async.flushMicrotasks();
      }
    });
  });

  test('the correct PIN resets the failed-attempt count to zero', () {
    fakeAsync((async) {
      final store = _MemoryStore();
      final service = PinAuthService(store: store, policy: _policy);
      PinVerifyResult? firstWrong;
      PinVerifyResult? secondWrong;
      PinVerifyResult? correct;
      PinVerifyResult? again;
      var seeded = false;
      unawaited(service.setPin('1234').then<void>((_) => seeded = true));
      async.flushMicrotasks();
      expect(seeded, isTrue);

      unawaited(service.verifyPin('0000').then<void>((value) {
        firstWrong = value;
      }));
      async.flushMicrotasks();
      unawaited(service.verifyPin('0000').then<void>((value) {
        secondWrong = value;
      }));
      async.flushMicrotasks();
      expect(firstWrong?.outcome, PinVerifyOutcome.incorrect);
      expect(secondWrong?.outcome, PinVerifyOutcome.incorrect);
      expect(store.values[PinAuthService.failedAttemptsKey], '2');

      unawaited(service.verifyPin('1234').then<void>((value) {
        correct = value;
      }));
      async.flushMicrotasks();
      expect(correct?.outcome, PinVerifyOutcome.success);
      expect(
          store.values.containsKey(PinAuthService.failedAttemptsKey), isFalse);

      unawaited(service.verifyPin('0000').then<void>((value) {
        again = value;
      }));
      async.flushMicrotasks();
      expect(again?.remainingAttempts, _policy.maxAttempts - 1);
    });
  });

  test('a correct PIN clears lockout keys even if the count delete hangs', () {
    fakeAsync((async) {
      final healthy = _MemoryStore();
      var seeded = false;
      unawaited(PinAuthService(store: healthy, policy: _policy)
          .setPin('1234')
          .then<void>((_) => seeded = true));
      async.flushMicrotasks();
      expect(seeded, isTrue);
      final store = _DeleteHangStore(PinAuthService.failedAttemptsKey)
        ..values.addAll(healthy.values);
      final now = DateTime.utc(2026, 12, 29);
      final service = PinAuthService(
        store: store,
        policy: _policy,
        operationTimeout: timeout,
        clock: () => now,
      );
      store.values[PinAuthService.failedAttemptsKey] = '0';
      store.values[PinAuthService.lockoutStageKey] = '1';
      Object? error;
      unawaited(service
          .verifyPin('1234')
          .then<void>((_) {}, onError: (Object caught) => error = caught));
      async.flushMicrotasks();

      try {
        async.elapse(timeout);
        async.flushMicrotasks();
        expect(error, isA<TimeoutException>());
        // The stage is cleared before the count, so the hang cannot leave it.
        expect(
            store.values.containsKey(PinAuthService.lockoutStageKey), isFalse);
      } finally {
        store.release.complete();
        async.flushMicrotasks();
      }
    });
  });
}
