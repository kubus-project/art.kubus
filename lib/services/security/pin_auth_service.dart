import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../pin_hashing.dart';

abstract class PinKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureStoragePinStore implements PinKeyValueStore {
  SecureStoragePinStore(this._storage);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class PinLockoutPolicy {
  const PinLockoutPolicy({
    this.maxAttempts = 5,
    this.iterations = 120000,
    this.lockoutDurations = const <Duration>[
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 5),
      Duration(minutes: 15),
      Duration(hours: 1),
    ],
  });

  final int maxAttempts;
  final int iterations;
  final List<Duration> lockoutDurations;

  Duration lockoutForStage(int stage) {
    if (stage <= 0) return lockoutDurations.first;
    if (stage >= lockoutDurations.length) return lockoutDurations.last;
    return lockoutDurations[stage];
  }
}

class PinAuthService {
  PinAuthService({
    required PinKeyValueStore store,
    PinLockoutPolicy policy = const PinLockoutPolicy(),
    DateTime Function()? clock,
    Duration operationTimeout = defaultOperationTimeout,
  })  : _store = store,
        _policy = policy,
        _clock = clock ?? DateTime.now,
        _operationTimeout = operationTimeout;

  /// Upper bound for one queued storage action. A hung secure-storage call
  /// fails that action with a [TimeoutException] (callers treat it as an error,
  /// never as "PIN correct" or "no PIN") instead of blocking every later one.
  static const Duration defaultOperationTimeout = Duration(seconds: 10);

  final DateTime Function() _clock;

  final PinKeyValueStore _store;
  final PinLockoutPolicy _policy;
  final Duration _operationTimeout;
  DateTime? _activeOperationDeadline;

  static const String pinHashKey = 'app_pin_hash';
  static const String failedAttemptsKey = 'app_pin_failed_attempts';
  static const String lockoutUntilMsKey = 'app_pin_lockout_until_ms';
  static const String lockoutStageKey = 'app_pin_lockout_stage';
  static const String lockoutWrittenMsKey = 'app_pin_lockout_written_ms';

  Future<String?> _readHash() => _readStorage(pinHashKey);

  Duration _remainingOperationTime() {
    final deadline = _activeOperationDeadline;
    if (deadline == null) return _operationTimeout;
    final remaining = deadline.difference(_clock());
    if (remaining <= Duration.zero) {
      throw TimeoutException('PIN storage operation expired');
    }
    return remaining;
  }

  void _ensureOperationTimeRemains() {
    _remainingOperationTime();
  }

  Future<String?> _readStorage(String key) async {
    const margin = Duration(milliseconds: 1);
    final remaining = _remainingOperationTime();
    final timeout = remaining > margin ? remaining - margin : remaining;
    final value = await _store.read(key).timeout(timeout);
    _ensureOperationTimeRemains();
    return value;
  }

  Future<void> _writeStorage(String key, String value) async {
    _ensureOperationTimeRemains();
    await _store.write(key, value);
  }

  Future<void> _deleteStorage(String key) async {
    _ensureOperationTimeRemains();
    await _store.delete(key);
  }

  Future<bool> hasPin() => _exclusive(() async {
        final stored = await _readHash();
        return stored != null && stored.trim().isNotEmpty;
      });

  Future<void> setPin(
    String pin, {
    Future<void> Function()? afterPersist,
  }) =>
      _exclusive(() async {
        final previous = await _readStorage(pinHashKey);
        final replacing = (previous ?? '').trim().isNotEmpty;
        if (!replacing) await _clearCounters();
        await _writePinHash(pin);
        try {
          await afterPersist?.call();
        } catch (_) {
          if ((previous ?? '').trim().isEmpty) {
            await _deleteStorage(pinHashKey);
          } else {
            await _writeStorage(pinHashKey, previous!);
          }
          rethrow;
        }
        if (replacing) await _clearCounters();
      });

  Future<void> _writePinHash(String pin) async {
    final hash = derivePinHashV1(pin, iterations: _policy.iterations);
    await _writeStorage(pinHashKey, hash.encode());
  }

  Future<void> _setPin(String pin) async {
    await _writePinHash(pin);
    await _clearCounters();
  }

  Future<void> clearPin({Duration? timeout}) => _exclusive(() async {
        await _clearCounters();
        await _deleteStorage(pinHashKey);
      }, timeout: timeout);

  /// Clears the PIN only if the cleanup is still owed when this operation
  /// reaches the head of the storage queue.
  Future<void> clearPinIf(
    Future<bool> Function() shouldClear, {
    required Future<void> Function() afterClear,
    Duration? timeout,
  }) =>
      _exclusive(() async {
        if (!await shouldClear()) return;
        await _deleteStorage(pinHashKey);
        await _clearCounters();
        await afterClear();
      }, timeout: timeout);

  Future<void> _clearCounters() async {
    // Lockout keys go first: if a later delete fails, no lockout can outlive
    // a correct PIN, and the failed-attempt count is what remains to retry.
    await _deleteStorage(lockoutUntilMsKey);
    await _deleteStorage(lockoutWrittenMsKey);
    await _deleteStorage(lockoutStageKey);
    await _deleteStorage(failedAttemptsKey);
  }

  /// Whether [pin] matches the stored hash. Read-only: it never counts as an
  /// attempt and ignores a running lockout, so it can confirm that a change
  /// the app made itself actually landed.
  Future<bool> matchesStoredPin(String pin) => _exclusive(() async {
        final stored = await _readHash();
        return verifyPinAgainstStoredHash(pin, stored).isSuccess;
      });

  /// Verifications, lockout bookkeeping and PIN writes run one at a time, so
  /// parallel calls cannot share a stale attempt counter. The chain is shared
  /// by every instance because they all front the same storage.
  /// Null while nothing is queued.
  static Future<void>? _tail;
  static int _pendingLockoutReads = 0;
  static int _queueGeneration = 0;

  @visibleForTesting
  static Future<void> resetQueueForTesting() {
    // A timed-out platform call cannot be cancelled. Tests release their fake
    // calls in finally; reset the logical queue now so a failed test cannot
    // leave every following case queued behind it.
    _queueGeneration += 1;
    _tail = null;
    _pendingLockoutReads = 0;
    return Future<void>.value();
  }

  bool get hasPendingLockoutRead => _pendingLockoutReads > 0;

  Future<T> _exclusive<T>(
    Future<T> Function() action, {
    Duration? timeout,
    void Function()? onSettled,
  }) {
    final limit = timeout ?? _operationTimeout;
    final deadline = _clock().add(limit);
    final previous = _tail ?? Future<void>.value();
    final done = Completer<void>();
    final operation = previous.then((_) {
      final remaining = deadline.difference(_clock());
      if (remaining <= Duration.zero) {
        throw TimeoutException('PIN storage operation expired in queue');
      }
      _activeOperationDeadline = deadline;
      return Future<T>.sync(action).whenComplete(() {
        if (identical(_activeOperationDeadline, deadline)) {
          _activeOperationDeadline = null;
        }
      });
    });
    final settled = operation.whenComplete(() {
      onSettled?.call();
      if (identical(_tail, done.future)) _tail = null;
      done.complete();
    });
    _tail = done.future;
    return settled.timeout(limit);
  }

  Future<int> getLockoutRemainingSeconds() {
    final generation = _queueGeneration;
    _pendingLockoutReads += 1;
    return _exclusive(
      _lockoutRemaining,
      onSettled: () {
        if (generation == _queueGeneration) _pendingLockoutReads -= 1;
      },
    );
  }

  Future<int> _lockoutRemaining() async {
    final lockoutStr = await _readStorage(lockoutUntilMsKey);
    if (lockoutStr == null) return 0;
    final nowMs = _clock().millisecondsSinceEpoch;
    final untilMs = int.tryParse(lockoutStr);
    if (untilMs == null) {
      // A lockout that cannot be read is still a lockout: fail closed with a
      // fresh one at the current stage instead of treating it as "none".
      final stage =
          int.tryParse(await _readStorage(lockoutStageKey) ?? '') ?? 1;
      final duration = _policy.lockoutForStage((stage - 1).clamp(0, 1000000));
      await _writeLockout(nowMs, nowMs + duration.inMilliseconds);
      return duration.inSeconds;
    }

    var remainingMs = untilMs - nowMs;
    final writtenMs =
        int.tryParse(await _readStorage(lockoutWrittenMsKey) ?? '');
    if (writtenMs != null && nowMs < writtenMs) {
      // The clock is earlier than when the lockout was recorded: it was set
      // back. That never shortens the lockout.
      final full = untilMs - writtenMs;
      if (full > remainingMs) remainingMs = full;
    }
    if (remainingMs <= 0) {
      // Expiry ends the wait, not the escalation: the failed-attempt count and
      // the stage stay, so the next wrong guess locks at the next stage.
      await _deleteStorage(lockoutUntilMsKey);
      await _deleteStorage(lockoutWrittenMsKey);
      return 0;
    }
    return (remainingMs / 1000).ceil();
  }

  Future<void> _writeLockout(int writtenMs, int untilMs) async {
    await _writeStorage(lockoutWrittenMsKey, writtenMs.toString());
    await _writeStorage(lockoutUntilMsKey, untilMs.toString());
  }

  Future<PinVerifyResult> verifyPin(String pin) =>
      _exclusive(() => _verifyPin(pin));

  Future<PinVerifyResult> _verifyPin(String pin) async {
    final remainingLockoutSeconds = await _lockoutRemaining();
    if (remainingLockoutSeconds > 0) {
      return PinVerifyResult(
        PinVerifyOutcome.lockedOut,
        remainingLockoutSeconds: remainingLockoutSeconds,
        remainingAttempts: 0,
        maxAttempts: _policy.maxAttempts,
      );
    }

    final stored = await _readHash();

    // A guess against a recognised hash is counted BEFORE the hash is
    // compared, so the count (and any lockout it triggers) never depends on a
    // write that happens after the compare. A match clears it again below.
    final raw = (stored ?? '').trim();
    final _FailedAttemptPlan? plan = raw.isNotEmpty && _isRecognizedHash(raw)
        ? await _recordFailedAttempt()
        : null;

    final base = verifyPinAgainstStoredHash(pin, stored);

    if (base.isSuccess) {
      await _clearCounters();
      if (base.needsMigration) {
        await _setPin(pin);
      }
      return PinVerifyResult(
        PinVerifyOutcome.success,
        remainingAttempts: _policy.maxAttempts,
        maxAttempts: _policy.maxAttempts,
      );
    }

    if (base.outcome != PinVerifyOutcome.incorrect || plan == null) {
      return PinVerifyResult(
        base.outcome,
        remainingLockoutSeconds: base.remainingLockoutSeconds,
        remainingAttempts: 0,
        maxAttempts: _policy.maxAttempts,
        needsMigration: base.needsMigration,
      );
    }

    if (!plan.lockout) {
      return PinVerifyResult(
        PinVerifyOutcome.incorrect,
        remainingAttempts: plan.remainingAttempts,
        maxAttempts: _policy.maxAttempts,
      );
    }

    final remaining = await _lockoutRemaining();
    return PinVerifyResult(
      PinVerifyOutcome.lockedOut,
      remainingLockoutSeconds: remaining,
      remainingAttempts: 0,
      maxAttempts: _policy.maxAttempts,
    );
  }

  static final RegExp _legacyHashPattern = RegExp(r'^[0-9a-f]{64}$');

  /// Hash formats [verifyPinAgainstStoredHash] can compare. Anything else is
  /// an error, not a wrong guess, so it is never counted.
  static bool _isRecognizedHash(String raw) =>
      PinHashV1.tryParse(raw) != null || _legacyHashPattern.hasMatch(raw);

  /// Persists one failed attempt. Writes the count, and at the limit the
  /// escalated stage and lockout, exactly as a wrong guess always did.
  Future<_FailedAttemptPlan> _recordFailedAttempt() async {
    final failedStr = await _readStorage(failedAttemptsKey);
    var failed = int.tryParse(failedStr ?? '0') ?? 0;
    failed += 1;

    if (failed < _policy.maxAttempts) {
      await _writeStorage(failedAttemptsKey, failed.toString());
      final remainingAttempts =
          (_policy.maxAttempts - failed).clamp(0, _policy.maxAttempts).toInt();
      return _FailedAttemptPlan(
        lockout: false,
        remainingAttempts: remainingAttempts,
      );
    }

    // Lockout: escalate stage.
    final stageStr = await _readStorage(lockoutStageKey);
    final currentStage = int.tryParse(stageStr ?? '0') ?? 0;
    final nextStage = (currentStage + 1).clamp(1, 1000000);
    final duration = _policy.lockoutForStage(nextStage - 1);

    final nowMs = _clock().millisecondsSinceEpoch;
    // One guess short of the limit stays on record, so once this lockout runs
    // out the very next wrong guess locks again at the escalated stage.
    await _writeStorage(
        failedAttemptsKey, (_policy.maxAttempts - 1).toString());
    await _writeStorage(lockoutStageKey, nextStage.toString());
    await _writeLockout(nowMs, nowMs + duration.inMilliseconds);
    return const _FailedAttemptPlan(lockout: true, remainingAttempts: 0);
  }
}

/// Outcome of counting one guess before its hash is compared.
class _FailedAttemptPlan {
  const _FailedAttemptPlan({
    required this.lockout,
    required this.remainingAttempts,
  });

  final bool lockout;
  final int remainingAttempts;
}
