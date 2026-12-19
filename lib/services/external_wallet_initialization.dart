/// Package-independent guards for creating the deferred WalletConnect modal.
library;

/// Matches the project ID format required by Reown AppKit 1.8.3.
bool isValidWalletConnectProjectId(String projectId) {
  return RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(projectId.trim());
}

/// Runs a modal build and initialization once, sharing its pending result.
///
/// A failed initialization is sticky for the app run because Reown's modal
/// constructor registers process-wide services before `init` can return an
/// error status. A successful modal may be released after its root navigator
/// is unmounted so a replacement can be initialized safely.
class ExternalWalletInitializationMemo {
  Future<void>? _attempt;
  Object? _failure;
  StackTrace? _failureStack;
  bool _succeeded = false;

  bool get hasFailure => _failure != null;

  Future<void> run(Future<void> Function() buildAndInitialize) {
    final failure = _failure;
    if (failure != null) {
      return Future<void>.error(
        failure,
        _failureStack ?? StackTrace.current,
      );
    }
    return _attempt ??= _run(buildAndInitialize);
  }

  Future<void> _run(Future<void> Function() buildAndInitialize) async {
    try {
      await buildAndInitialize();
      _succeeded = true;
    } catch (error, stackTrace) {
      _failure = error;
      _failureStack = stackTrace;
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  /// Allows a replacement modal only after a previous initialization worked.
  void releaseSuccessfulModal() {
    if (!_succeeded || hasFailure) return;
    _attempt = null;
    _succeeded = false;
  }
}
