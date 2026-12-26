import 'dart:async';

import 'browser_session_api.dart';
import 'browser_session_lock.dart';

/// Cookie-changing browser-session operations are serialized across tabs.
/// Callers decide what a result means for their in-memory state.
class BrowserSessionController {
  BrowserSessionController({
    required BrowserSessionApi api,
    BrowserSessionLock? lock,
  })  : _api = api,
        _lock = lock ?? createBrowserSessionLock();

  final BrowserSessionApi _api;
  final BrowserSessionLock _lock;
  Future<BrowserSessionResult>? _restoreFlight;

  /// Hold the cookie lock through local storage. A failed commit revokes
  /// inside this lock, before another tab can install its own cookie.
  Future<BrowserSessionResult> issue({
    required String loginToken,
    bool Function()? allowed,
    Future<bool>? retained,
    Future<bool> Function()? prepareIssue,
    Future<void> Function()? onAdopted,
    Future<void> Function(BrowserSessionResult)? onRevoked,
  }) {
    final answer = Completer<BrowserSessionResult>();
    final flight = _guarded(() => _lock.run(() async {
          if (allowed?.call() == false ||
              (prepareIssue != null && !await prepareIssue()) ||
              allowed?.call() == false) {
            return const BrowserSessionResult.unavailable();
          }
          final result = await _api.issue(loginToken: loginToken);
          if (retained != null && result.isSuccess) {
            answer.complete(result);
            if (await retained) {
              await onAdopted?.call();
            } else {
              final revoked = await _guarded(_api.logout);
              await onRevoked?.call(revoked);
            }
          }
          return result;
        }));
    unawaited(flight.then((result) {
      if (!answer.isCompleted) answer.complete(result);
    }));
    return answer.future;
  }

  /// Joins the restore already in flight in this tab, or starts one inside the
  /// cross-tab lock. Never throws.
  Future<BrowserSessionResult> restore({
    bool Function()? allowed,
    Future<bool> Function()? sharedMarkerClear,
    Future<bool> Function()? canRestore,
    Future<void> Function()? afterRestore,
    Future<void> Function(BrowserSessionResult)? afterRefusal,
  }) {
    final existing = _restoreFlight;
    if (existing != null) return existing;
    final answer = Completer<BrowserSessionResult>();
    final operation = _guarded(() => _lock.run(() async {
          if ((sharedMarkerClear != null && !await sharedMarkerClear()) ||
              allowed?.call() == false) {
            return const BrowserSessionResult.unavailable();
          }
          if ((canRestore != null && !await canRestore()) ||
              allowed?.call() == false) {
            return BrowserSessionResult.failure(
                BrowserSessionOutcome.notEligible);
          }
          final result = await _api.restore();
          if (result.isSuccess && afterRestore != null) {
            answer.complete(result);
            await afterRestore();
          } else if (!result.isSuccess && allowed?.call() != false) {
            await afterRefusal?.call(result);
          }
          return result;
        }));
    unawaited(operation.then((result) {
      if (!answer.isCompleted) answer.complete(result);
    }));
    final flight = answer.future;
    _restoreFlight = flight;
    flight.whenComplete(() {
      if (identical(_restoreFlight, flight)) _restoreFlight = null;
    });
    return flight;
  }

  /// Revokes the session family. Never throws.
  Future<BrowserSessionResult> logout({
    bool Function()? allowed,
    Future<bool> Function()? stillOwed,
    Future<void> Function()? beforeLogout,
  }) =>
      _guarded(() => _lock.run(() async {
            if ((stillOwed != null && !await stillOwed()) ||
                allowed?.call() == false) {
              return const BrowserSessionResult.unavailable();
            }
            // Dispatch revocation even when the shared store stalls. Hold
            // the lock for both so a later issue cannot race either write.
            final invalidated = beforeLogout?.call();
            final result = await _guarded(_api.logout);
            await invalidated;
            return result;
          }));

  static Future<BrowserSessionResult> _guarded(
    Future<BrowserSessionResult> Function() call,
  ) async {
    try {
      return await call();
    } catch (_) {
      return const BrowserSessionResult.unavailable();
    }
  }
}
