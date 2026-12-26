import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import 'security_gate_provider.dart';
import '../services/auth/two_factor_required.dart';
import '../services/account_passkey_management.dart';
import '../services/backend_api_service.dart';
import '../services/passkey_protection_service.dart';

/// Owns the signed-in account's account-sign-in passkey list.
class AccountPasskeyProvider extends ChangeNotifier {
  AccountPasskeyProvider({
    BackendApiService? api,
    AccountPasskeyManagement? management,
  })  : _api = api,
        _management = management ?? const AccountPasskeyManagement();

  final BackendApiService? _api;
  final AccountPasskeyManagement _management;
  String? _accountId;
  int? _sessionEpoch;
  int _generation = 0;

  /// Counts changes of account, not binds: a renewed bearer of the same
  /// account does not end a change that is under way.
  int _accountChanges = 0;
  int _reads = 0;
  AccountPasskeyStatus? _status;
  bool _supported = false;
  bool _loading = false;
  bool _readFailed = false;
  bool _retryable = false;
  bool _busy = false;
  bool _disposed = false;

  String? get accountId => _accountId;

  /// The list has been read on a device that can hold passkeys. Nothing is
  /// offered on a guess: a server without the feature answers with a failure.
  bool get canManage =>
      _accountId != null && _supported && _status != null && !_readFailed;

  /// A row in Settings: the list, or the failed read that can be tried again.
  bool get isOffered => canManage || (_supported && _retryable);

  /// Null while it is not known whether the account has passkeys.
  bool? get hasPasskeys =>
      _status == null || _loading || _readFailed ? null : passkeyCount > 0;
  bool get isLoading => _loading;
  bool get readFailed => _readFailed;
  bool get isBusy => _busy;
  List<AccountPasskey> get passkeys =>
      _status?.passkeys
          .where((passkey) =>
              passkey.purpose == 'account_sign_in' || passkey.purpose == 'both')
          .toList(growable: false) ??
      const <AccountPasskey>[];
  int get passkeyCount => passkeys.length;

  Future<bool> verifyLocalAction(SecurityGateProvider gate) =>
      _management.verifyLocalAction(gate);

  String friendlyError(Object error, AppLocalizations l10n) =>
      _management.friendlyError(error, l10n);

  void bindAccount({
    required String? accountId,
    required bool isSignedIn,
    required bool hasAccountToken,
    int? sessionEpoch,
  }) {
    final id = (accountId ?? '').trim();
    final next = isSignedIn && hasAccountToken && id.isNotEmpty ? id : null;
    if (next == _accountId && sessionEpoch == _sessionEpoch) return;
    final changed = next != _accountId;
    _generation++;
    _accountId = next;
    _sessionEpoch = sessionEpoch;
    _loading = false;
    _readFailed = _retryable = false;
    if (changed || next == null) {
      _accountChanges++;
      _busy = false;
      _supported = false;
      _status = null;
    }
    if (next == null) {
      _loading = false;
      _notify();
      return;
    }
    final generation = _generation;
    AuthAttempt.announce(() => scheduleMicrotask(() {
          if (!_disposed && generation == _generation) unawaited(refresh());
        }));
  }

  Future<void> retry() => refresh();

  Future<void> refresh() async {
    final accountId = _accountId;
    if (accountId == null) return;
    final generation = _generation;
    if (!_current(accountId, generation)) return;
    final read = ++_reads;
    bool latest() => read == _reads && _current(accountId, generation);
    _loading = true;
    _notify();
    try {
      final supported = await _management.isSupported();
      if (!latest()) return;
      _supported = supported;
      // The list also tells sign-out confirmation what account credentials
      // remain. Read it even when this device cannot create WebAuthn keys.
      final status = await _management.load(_api ?? BackendApiService());
      if (!latest()) return;
      _status = status;
      _readFailed = false;
      _retryable = false;
    } catch (error) {
      if (!latest()) return;
      _status = null;
      _readFailed = true;
      // Only an older server (404) or a switched-off feature says that there
      // are no passkeys here. Any other 503 passes.
      _retryable = !(error is BackendApiRequestException &&
          (error.statusCode == 404 ||
              error.statusCode == 503 &&
                  error.apiCode == 'PASSKEY_FEATURE_DISABLED'));
    }
    _loading = false;
    _notify();
  }

  Future<bool> add(
    String deviceLabel, {
    required Future<bool> Function() verifyLocal,
    Future<bool> Function()? confirmSignIn,
    bool Function()? pageOpen,
  }) async {
    final changes = _accountChanges;
    final attempt = AuthAttempt(
        accountHeld: () =>
            !_disposed &&
            changes == _accountChanges &&
            (pageOpen?.call() ?? true));
    var left = false;
    final ran = await _run(
      verifyLocal: verifyLocal,
      action: () async {
        Future<void> create() =>
            _management.add(_api ?? BackendApiService(), deviceLabel);
        try {
          await attempt.run(create);
        } catch (error) {
          // Too long since the sign-in: confirm once, then create.
          if (!isRecentSignInRequired(error) ||
              !attempt.current ||
              confirmSignIn == null) {
            rethrow;
          }
          // Left without signing in: nothing failed and nothing was made.
          if (!await attempt.run(confirmSignIn)) {
            left = true;
            return;
          }
          await attempt.retry(create);
        } finally {
          attempt.discardProof();
        }
      },
    );
    return ran && !left;
  }

  Future<bool> remove(
    String id, {
    required Future<bool> Function() confirm,
    required Future<bool> Function() verifyLocal,
  }) =>
      _run(
        confirm: confirm,
        verifyLocal: verifyLocal,
        action: () => _management.remove(_api ?? BackendApiService(), id),
      );

  Future<bool> _run({
    Future<bool> Function()? confirm,
    required Future<bool> Function() verifyLocal,
    required Future<void> Function() action,
  }) async {
    final accountId = _accountId;
    final accountChanges = _accountChanges;
    // Judged by the account and a pending switch. The web renews a bearer every
    // few minutes, which advances the API epoch and is still the same account.
    bool stillBound() =>
        accountId != null &&
        accountChanges == _accountChanges &&
        _current(accountId, _generation);

    if (accountId == null || !canManage || _busy || !stillBound()) return false;
    _busy = true;
    _notify();
    try {
      if (confirm != null && (!await confirm() || !stillBound())) return false;
      final verified = await verifyLocal();
      // Checked immediately before the WebAuthn or revoke service call.
      if (!stillBound() || !verified) return false;
      try {
        await action();
      } catch (_) {
        if (!stillBound()) return false;
        rethrow;
      }
      if (!stillBound()) return false;
      await refresh();
      return stillBound();
    } finally {
      // Another account started with its own flag.
      if (accountChanges == _accountChanges) {
        _busy = false;
        _notify();
      }
    }
  }

  bool _current(String accountId, int generation) =>
      !_disposed &&
      _accountId == accountId &&
      _generation == generation &&
      (_api == null ||
          (_api.hasAuthSession &&
              !_api.hasPendingAccountSwitch &&
              _api.authAccountKey == accountId));

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
