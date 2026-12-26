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
    Future<void> Function(BrowserSessionResult)? onRevoked,
  }) {
    final answer = Completer<BrowserSessionResult>();
    final flight = _guarded(() => _lock.run(() async {
          if (allowed?.call() == false) {
            return const BrowserSessionResult.unavailable();
          }
          final result = await _api.issue(loginToken: loginToken);
          if (retained != null && result.isSuccess) {
            answer.complete(result);
            if (!await retained) {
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
  }) {
    final existing = _restoreFlight;
    if (existing != null) return existing;
    final flight = _guarded(() => _lock.run(() async {
          if ((sharedMarkerClear != null && !await sharedMarkerClear()) ||
              allowed?.call() == false) {
            return const BrowserSessionResult.unavailable();
          }
          return _api.restore();
        }));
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
  }) =>
      _guarded(() => _lock.run(() async {
            if ((stillOwed != null && !await stillOwed()) ||
                allowed?.call() == false) {
              return const BrowserSessionResult.unavailable();
            }
            return _api.logout();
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
